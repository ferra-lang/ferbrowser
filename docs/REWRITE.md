# FerBrowser: viết lại từ "webview" thành trình duyệt

Ngày 2026-12-19. FerBrowser tại `main` 854925d. Tài liệu này chỉ là kế hoạch, chưa sửa dòng code nào.

Mã tham chiếu được clone nông (shallow) ra ngoài repo, vào `Desktop/Source/browser-refs/`:

- **Ladybird** 9e2ad18 (2026-12-19), sparse: `Libraries/LibWeb/{HTML,Loader,Page,Painting,DOM,CSS,Layout,Compositor,StorageAPI,IndexedDB}`, `Libraries/{LibWebView,LibIPC,LibCompositing,LibDevTools,LibDatabase}`, `Services`, `UI/Qt`, `Base/res`, `Documentation`. Ở commit này, style và layout của Ladybird đã chuyển sang Rust trong `Libraries/LibWeb/Rust/src/{css,layout}`; thư mục C++ `CSS/`, `DOM/`, `Layout/` giờ chủ yếu là lớp nối FFI. Phần Rust nằm ngoài vùng sparse nên được đọc bằng `git show HEAD:<path>`.
- **Servo** 1c540ca (2026-12-19), sparse: `components/{constellation,paint,shared,servo,net,layout,storage,devtools,default-resources}`, `resources/`, các phần `components/script/*` về event loop, navigation, document, window, history và parser, cùng `ports/servoshell` và `docs`.
- **html5ever** a9c73a6 (2026-12-19), clone nông đầy đủ: `github.com/servo/html5ever` (`html5ever/src/{tokenizer,tree_builder}`, `markup5ever/`). Servo thêm `components/vedro` (backend client storage).
- **Stylo** c8875e6 (2026-12-18), clone nông đầy đủ: `github.com/servo/stylo` (`style/`, `selectors/`).
- **WebRender** e1c924e (2025-10-07), clone nông đầy đủ: `github.com/servo/webrender` (`webrender/`, `webrender_api/`). Repo này cập nhật chậm hơn bản WebRender trong Firefox, nhưng Servo vẫn gọi đúng các API mô tả ở đây (`SV:components/paint/painter.rs:43-51`).
- **Chromium** main d6482c4 (2026-12-19): tài liệu thiết kế trên web, đã liệt kê ở bản trước (multi-process-architecture, process_model_and_site_isolation.md, navigation.md, navigation_concepts.md, session_history.md, frame_trees.md, render_document.md, web.dev/bfcache, RenderingNG, services/network/README.md, inside-browser 1–2). Thêm mã thật, tải từng file từ mirror GitHub `chromium/chromium` vào `browser-refs/chromium-docs/`:
  - `content/browser/back_forward_cache/back_forward_cache_impl.{h,cc}` và `back_forward_cache_can_store_document_result.h`, `content/public/browser/back_forward_cache.h`;
  - `components/download/public/common/download_item{,_impl}.h`, `components/download/internal/common/download_{item,file}_impl.cc`, `content/browser/download/download_manager_impl.cc`, `chrome/browser/download/download_target_determiner.cc`;
  - `chrome/browser/profiles/{README.md,profile.h,profile_manager.h}`, `components/keyed_service/README.md`;
  - `components/download/internal/common/{download_utils,resource_downloader}.cc`, `components/keyed_service/core/{dependency_manager,keyed_service_base_factory,keyed_service_templated_factory}.cc`, `components/keyed_service/content/browser_context_{keyed_service_factory,dependency_manager}.cc`;
  - `content/browser/renderer_host/{render_frame_host_impl,page_lifecycle_state_manager}.cc`, `third_party/blink/renderer/core/{frame/local_frame,frame/local_dom_window,page/page,exported/web_view_impl,loader/document_loader}.cc`.

  Ba trang tài liệu trước đây trả 404 không có bản hiện hành: file bfcache đã chuyển từ `content/browser/renderer_host/` sang `content/browser/back_forward_cache/`, còn download và profile không có tài liệu riêng ngoài README nêu trên. Vì vậy phần này đọc thẳng từ mã.

Đường dẫn viết tắt:
- `LB:` là Ladybird; `LBR:` = `LB:Libraries/LibWeb/Rust/src/`; `LBC:` = `LB:Libraries/LibCompositing/Rust/src/`.
- `SV:` là Servo, `ST:` là Stylo, `WR:` là WebRender, `H5:` là html5ever, `CR:` là Chromium.
- Đường dẫn FerBrowser tính từ gốc repo.

---

## (a) Chẩn đoán: vì sao FerBrowser đang là webview

Mọi trình duyệt thật đều có **một tiến trình chủ tin cậy, sống lâu**: UI + Hub của Ladybird, Constellation của Servo, browser process của Chromium. Tiến trình này giữ tab, lịch sử phiên, quyết định điều hướng, cookie, storage và quyền, và quyết định trang chạy ở tiến trình nào. Renderer chỉ là thứ dùng xong bỏ: chết thì dựng lại, lịch sử vẫn còn. Ladybird chia hai: UI giữ tab và session history (`LB:Libraries/LibWebView/SessionHistory.h:25-26`), lịch sử duyệt web và bookmark (`LB:Documentation/ProcessArchitecture.md:54`); Hub giữ cookie, storage, quyền và chọn tiến trình (`:54`, `:56`). FerBrowser gộp cả hai vào tiến trình browser (luồng UI + luồng Browser). Thiết kế không đổi.

FerBrowser làm ngược lại. Nó chỉ có **một `Page` sống** nằm trong luồng app. Tab và lịch sử chỉ là danh sách chuỗi URL. Mỗi thao tác của người dùng đều phá trang hiện có rồi tải lại từ đầu, giống một webview được nhúng vào khung có thanh tab.

| # | Triệu chứng | Bằng chứng FerBrowser | Trình duyệt thật làm thế nào |
|---|---|---|---|
| 1 | **Một trang sống duy nhất; tab chỉ là chuỗi URL.** Đổi hoặc đóng tab là tải lại, mất trạng thái JS. | `shell-windows/src/main.fer:15-28` (header ghi "One live page at a time … switching tabs reloads"), `:117` `struct Page`, `:130` `struct Shell` (`tab_url/tab_title/tab_scroll: Vec<String>`), `:4825` `let mut page = sh_page_blank(...)` chỉ có một biến, `:2113` và `:2133` ("switching reloads (JS state resets)") | Mỗi tab có trang sống riêng trong renderer riêng: `LB:Documentation/ProcessArchitecture.md:29-31`, `LB:Libraries/LibWebView/HelperProcess.cpp:405` `launch_web_content_process`. Servo giữ `Pipeline` cho mỗi document: `SV:components/constellation/pipeline.rs:25`. |
| 2 | **Lịch sử là mảng URL (tối đa 32 mục/tab).** Back/Forward tải lại qua mạng, mất cuộn, mất form, không có pushState/popstate thật, không có bfcache. | `main.fer:40` `MAX_HIST = 32`, `:2025` `sh_go_back` và `:2041` `sh_go_forward` chỉ dời `hist_pos` rồi gọi lại navigate với `push=false` | Session history là các entry (URL, state, scroll, document state) do tiến trình chủ giữ, "survives WebContent process swaps and crash recovery": `LB:Libraries/LibWebView/SessionHistory.h`, `LB:Libraries/LibWebView/ApplyHistoryStep.cpp:51`. Servo dùng `JointSessionHistory` (`SV:components/constellation/session_history.rs:19`) với `NeedsToReload::No` (l.137), tức document còn sống được kích hoạt lại, kiểu bfcache. |
| 3 | **Điều hướng phá trang cũ ngay từ đầu.** Không có pending navigation hay commit, không Stop được, và tải trang chặn luồng app nên input bị dồn lại. | `main.fer:1824` `sh_navigate_inner`, `:1869` ("the synchronous load blocks the message loop"), `:1873` `*page = sh_page_blank(...)` | Trang cũ ở lại cho đến khi document mới commit hoặc activate: `SV:components/constellation/constellation.rs:6184` `handle_activate_document_msg`, `pending_changes` trong `SV:components/constellation/constellation_webview.rs:43`, `LB:Libraries/LibWebView/CanonicalNavigable.cpp:243` `begin_navigation`. Chromium chạy beforeunload → mạng → chọn process → commit (navigation.md). |
| 4 | **Tải toàn bộ rồi parse toàn bộ.** Không streaming. Script chạy một lượt sau khi parse xong. First paint sớm chỉ là "đã có CSS", vẫn phải chờ HTML về hết. | `src/loader.fer:587` `lod_load_full_into` gọi `net_fetch` lấy trọn body rồi `html_parse(&html)` ở `:620`; `src/parser.fer:423` `html_parse(input: &str)`; `src/tokenizer.fer:241`; `src/webhost.fer:6061` `web_clone_document` đánh số lại node; `src/webhost.fer:5655` `web_run_page` | Từng chunk mạng được đẩy vào parser thành task: `LB:Libraries/LibWeb/HTML/Parser/IncrementalDocumentParser.cpp`, `SV:components/script/dom/servoparser/mod.rs:1633` `process_response_chunk`. Paint đầu tiên không chờ load: Servo đặt `INITIAL_REFLOW_DELAY = 200ms` (`SV:components/script/dom/window/window.rs:248`), Ladybird nhường trang đang tải tối đa 4 ms (`LB:Libraries/LibWeb/HTML/EventLoop/EventLoop.cpp:1741`). |
| 5 | **Không có event loop theo spec.** Timer được bơm 100 ms một lần, mỗi lần 5 task. `requestAnimationFrame` chỉ là một timer. Không có bước "update the rendering", và mỗi thay đổi DOM kéo theo render lại toàn bộ. | `main.fer:4899` (`tick - sh.last_pump_tick >= 100`), `:4905` `web_page_pump(&mut page.wp, 5)`, `:1583` `sh_render_active`; `src/webhost.fer:3820-3830` (kind 3 = rAF), `:3905` `web_pump` | Mỗi lượt event loop: task → microtask checkpoint → update the rendering khi có rendering opportunity: `LB:…/EventLoop.cpp:280` và `:1038`, `SV:components/script/event_loop/script_thread.rs:1129`. Nhịp do VSync hoặc refresh driver quyết định: `LB:Services/Compositor/VSyncScheduler.cpp`, `SV:components/paint/refresh_driver.rs`. |
| 6 | **Không có compositor.** Chrome và trang dùng chung một framebuffer, vẽ trên luồng app. Cuộn phải đợi luồng app rảnh (có tái dùng raster một phần). | `main.fer:1519` `sh_raster_scroll`, `:4937` `sh_frame`, `:5007` spawn luồng app | Renderer gửi display list sang compositor, compositor cuộn bất đồng bộ: `LB:Libraries/LibWeb/Painting/DisplayListRecording.h`, `LB:Libraries/LibWebView/PageBackingStores.cpp` (front và backup shared buffer), `SV:components/paint/webview_renderer.rs:917`, `SV:components/paint/painter.rs:1042`. |
| 7 | **Không cô lập lỗi.** Ferra panic thì cả tiến trình chết, không có unwind. Script dài khóa luồng app tới 60 s. | `src/webhost.fer:5664` ("the whole script phase blocks the UI thread (WM_CLOSE waits up to the 60 s cap)"); ferra `docs/SPEC.md` (panic = exit 101, không unwind) | Renderer chết thì hiện trang báo lỗi tab và respawn, giới hạn 5 lần: `LB:Libraries/LibWebView/ViewImplementation.cpp` (hằng `max_reasonable_crash_count = 5U` ở `:5538`, đếm ở `:5545`, gọi respawn ở `:5554`, hàm respawn ở `:5592`), `LB:UI/Qt/WebContentView.cpp:399-406`. Servo: `SV:…/constellation.rs:3443` `handle_panic_in_webview`. Ladybird còn ping kiểm tra treo: `LB:Libraries/LibWebView/ProcessResponsiveness.cpp`. |
| 8 | **Không có profile thật.** Mỗi lần điều hướng tạo `HttpClient` mới, nên mất pool kết nối và HTTP cache; cookie jar phải chép tay qua từng lần. Profile chỉ bật khi đặt biến môi trường `FERBROWSER_PROFILE`, shell không đặt. Không có localStorage bền. Download là dữ liệu mẫu. Không có quyền và devtools. | `main.fer:1872` `net_jar_copy`, `:1880` `net_client_new()` mỗi lần navigate (số dòng tại 854925d, `main.fer` đã tách ở 1.10), `:4801-4806` ("no download engine yet"); `src/net.fer:1080-1083` (profile opt-in qua env), `:2289` (lưu cả profile sau mỗi fetch); `shell-windows/src/persist.fer` chỉ lưu lịch sử và bookmark | Cookie, storage, quyền, lịch sử và download do tiến trình chủ giữ, lưu SQL: `LB:Libraries/LibWebView/CookieJar.cpp`, `StorageJar.cpp`, `HistoryStore.cpp`, `PermissionManager.cpp`, `FileDownloader.h`. Renderer hỏi cookie qua IPC đồng bộ: `LB:Services/WebContent/WebContentClient.ipc:204-205` (thêm `:206` `did_update_cookie`). Servo giữ trong resource thread: `SV:components/net/resource_thread.rs:212-216`. |

Kết luận: các vấn đề hiệu năng đo được ngày 18/12 (tải trên luồng UI, cuộn vẽ lại cả khung, relayout toàn trang) và lỗi YouTube trắng 9,5 s là **hệ quả** của chẩn đoán 3–6, không phải lỗi riêng lẻ. Vá từng chỗ vẫn chỉ ra một webview nhanh hơn. Phải đổi xương sống trước.

### Style và layout: hiện trạng so với tham chiếu

Đọc lại code tại 854925d thì thấy một phần bản phân tích 18/12 về style **đã lỗi thời**. Commit `862f851` (restyle chỉ các cây con bẩn) và `a04dba7` (bloom tổ tiên, style sharing) đã vào `main`.

| Kỹ thuật | FerBrowser hiện tại | Tham chiếu | Còn thiếu |
|---|---|---|---|
| Parse CSS một lần | Có. `StyleCache` giữ stylesheet đã parse qua nhiều lần render (`src/style.fer:1706`, `:3553` `sty_compute_cached`, test `src/webhost.fer:7718`) | Parse một lần mỗi sheet vào `RuleStore`; sửa một khai báo thì ra rule version mới, giữ nguyên selector (`LBR:css/style/pipeline/rule_store.rs:414`). Stylist chỉ dựng lại khi sheet đổi (`ST:style/stylist.rs:1094`) | Khi sheet đổi, chỉ đánh chỉ mục lại rule đó thay vì dựng lại cả cache, như `RuleIndex::update` (`LBR:css/style/pipeline/rules.rs:2982`) |
| Chỉ mục rule | Có id, class, tag (`style.fer:1726-1728`, `:1849`) | `SelectorMap` gồm root, id, class, local name, attribute, namespace, rare pseudo, rồi universal; chọn bucket hẹp nhất, xét từ phải sang trái; `BucketMatches::Full` bỏ qua bước match đầy đủ (`ST:style/selector_map.rs:143`, `:697-731`, `:745`, `:938`). Ladybird: `RuleIndex`/`FeatureKey` (`LBR:css/style/pipeline/rules.rs:1002`, `LBR:css/style/index.rs:180`) | Bucket attribute và pseudo; cờ "bucket đã đủ để match" |
| Bloom filter tổ tiên | Có, 960 bit mỗi node (`style.fer:1805-1829`) | Counting bloom 4096 ô `u8`, hai hash lấy từ một hash 32 bit, push/pop theo cây (`ST:selectors/bloom.rs:13-19`, `:275-280`; `ST:style/bloom.rs:179`, `:200`, `:294`). Mỗi selector lưu sẵn 4 hash tổ tiên (`ST:selectors/parser.rs:641`); loại nhanh ở `ST:selectors/matching.rs:151`. Ladybird: `AncestorFilter` (`LBR:css/style/pipeline/bloom.rs:305`), `AncestorHashes` (`:59`), `SiblingFilter` (`:411`) | Một filter đếm duy nhất dùng chung, push/pop theo đường đi, thay cho bitset riêng từng node (đỡ bộ nhớ, đỡ chép) |
| Style sharing | Có, chỉ giữa anh em (`style.fer:196`, `share_ok`) | Cache LRU 32 phần tử, chia sẻ cả giữa anh em họ khi cha cùng style, kèm 15 điều kiện kiểm tra và revalidation bằng bit-vector (`ST:style/sharing/mod.rs:96`, `:759`; `ST:style/sharing/checks.rs`). Ladybird: `SharingCache` (`LBR:css/style/pipeline/sharing.rs:257`) | Mở rộng sang anh em họ; thêm bit-vector revalidation |
| Rule tree và rule cache | Không có | `RuleNode` dùng chung đường rule: cùng danh sách rule thì cùng con trỏ (`ST:style/rule_tree/core.rs:100`, `:594`). `RuleCache` lấy kết quả cascade các thuộc tính reset theo rule node (`ST:style/rule_cache.rs:143`, dùng ở `ST:style/properties/cascade.rs:1317`). Ladybird: `MatchedDeclarationsCache` (`LBR:css/style/pipeline/matched_declarations.rs:395`) | Cache "danh sách rule khớp + style cha → style tính xong" |
| Giá trị có kiểu | Một phần. `ComputedStyles` đã là mảng số (`style.fer:54`); khai báo trong sheet vẫn là chuỗi (`src/css.fer:82` `decl_value: Vec<String>`), được chép và kiểm lại mỗi lần cascade (`style.fer:2033`, `:2157`) | Specified và computed value có kiểu (`ST:style/values/computed/mod.rs:651`); Ladybird `StyleValueData` là enum Keyword, Length, Percentage, Calc… (`LBR:css/style_value.rs:1862`) | Parse giá trị một lần lúc nạp sheet thành `(kind, unit, num, str_id)` |
| Chia sẻ struct style | Không. Mỗi node có một hàng trong mọi cột | Style chia thành nhiều struct, mỗi struct trong một `Arc`; con chưa sửa struct nào thì dùng chung với cha (`ST:style/properties/properties.mako.rs:1609`, `:2182`, `:2288-2290`). Ladybird: nhóm style đếm tham chiếu (`LBR:css/computed_values.rs:7`) | Đợt 3 không bắt buộc. Kiểu SoA hiện tại đã rẻ |
| Invalidation khi DOM đổi | Có `sty_restyle(roots)` cho cây con bẩn (`style.fer:3470`), nhưng gốc bẩn do đột biến DOM quyết định, không theo selector | `InvalidationMap` ánh xạ class, id, attribute, state tới đúng selector bị ảnh hưởng; so snapshot cũ và mới, chỉ đánh dấu phần đổi (`ST:style/invalidation/element/invalidation_map.rs:324`, `ST:style/invalidation/element/state_and_attributes.rs:263`). `RestyleHint` có SELF, DESCENDANTS, RECASCADE (`ST:style/invalidation/element/restyle_hints.rs:11`). Ladybird: `LBR:css/style/pipeline/invalidation.rs:969`, `mark_dirty_ancestors` (`LBR:css/style/pipeline/live.rs:2162`) | Bản đồ invalidation; đổi class chỉ restyle các phần tử có selector chứa class đó |
| Mức thiệt hại (damage) | Không có. Restyle xong luôn layout và paint toàn trang (`src/webhost.fer:6178-6180`) | `ServoRestyleDamage` gồm REPAINT, REBUILD_STACKING_CONTEXT, RECALCULATE_OVERFLOW, RELAYOUT; nếu style mới cùng con trỏ với style cũ thì không có damage (`ST:style/servo/restyle_damage.rs:31-63`, `:172`). Ladybird: `InvalidationLevel` gồm Repaint, Relayout, RebuildLayoutTree (`LB:Libraries/LibWeb/CSS/StyleInvalidation.h:15`) | Tính damage cho mỗi node; chỉ đổi màu thì bỏ qua layout |
| Layout từng phần | Không có. `lay_document_images` layout toàn trang mỗi lần render (`src/layout.fer:4629`, gọi ở `webhost.fer:6178`) | Cờ `NeedsLayoutUpdate` lan lên tổ tiên và dừng ở *relayout boundary*, tức box mà kích thước không phụ thuộc cây con, trừ khi có con absolute thoát ra (`LBR:layout/partial_relayout.rs:115`, `:936`). Cây layout chỉ dựng lại danh sách con bị đánh dấu (`LBR:layout/tree_update_marks.rs:56`, `LBR:layout/tree_builder/driver.rs:36`). Có cache theo lần chạy formatting context (`LBR:layout/fc_run_cache.rs:605`). Servo: `can_skip_reflow_request_entirely` (`SV:components/layout/layout_impl.rs:982`) | Cờ bẩn layout, relayout boundary, giữ cây layout giữa các lần render |

Kết luận cho style và layout: **không cần viết lại style**, chỉ bổ sung 4 thứ (invalidation map, damage, rule cache, giá trị có kiểu). **Layout mới là nút cổ chai**: hiện chưa có trạng thái giữ lại giữa hai lần render. Việc này thuộc đợt 3.

### Phần giữ lại (không viết lại)

- **Engine**: `src/{tokenizer,parser,dom,css,style,layout,paint,font*,svg,image,png,jpeg,vp8}.fer`. Riêng `DisplayList` (`src/paint.fer:19`) đã ở dạng struct-of-arrays, tuần tự hóa qua IPC dễ dàng.
- **JS**: `src/js*.fer`, `webhost.fer` và `webdom.fer`, theo nguyên tắc "host-agnostic JS engine" trong `PLAN.md`.
- **Mạng**: `src/{net,http2,hpack,url}.fer`, cùng TLS, `CookieJar` (`net.fer:507`), `HttpCache` (`:824`) và hàm serialize jar/cache (`:3208`, `:3265`).
- **Shell**: phần bootstrap Win32 và trampoline `win_call` (`shell-windows/src/win32.fer`, đã có `win_peek/poke_*`, `CreateMutexA` (`:787`), `WriteFile` (`:784`); `WinApi` không có `ReadFile`, chỉ `win_file_read` tự resolve (`:1583`), còn ReadFile cho IPC resolve trong `ipcwin.fer`, 1.2); code vẽ chrome; các trang nội bộ (`fer://lich-su`, `fer://dau-trang`, `fer://tai-xuong`, `sh_error_page`); `persist.fer`; tìm trong trang; zoom; `sh_raster_scroll`.

---

## (b) Kiến trúc đích

### Tiến trình và luồng

```
ferbrowser.exe (BROWSER, tin cậy, 1 bản)
  ├─ luồng UI      : message loop Win32, blit khung đã hợp thành  (giữ main() hiện tại)
  ├─ luồng Browser : BrowserHost = tab, session history, điều hướng, profile, quyền, download
  │                  (thay sh_app_main; poll IPC của mọi renderer)
  ├─ luồng Compositor (đợt 3): raster DisplayList, cuộn bất đồng bộ, hợp thành chrome + trang
  └─ luồng Network   (đợt 4): một HttpClient chung = pool + cookie + cache + download

ferbrowser.exe --type=renderer (RENDERER, không tin cậy, 1 bản/tab + 1 spare)
  └─ luồng chính: event loop theo spec (task → microtask → update-the-rendering)
                  parser streaming, DOM/CSS/layout/paint, JS; panic → tiến trình chết, tab hiện sad-tab
```

Renderer cùng exe nhưng chạy với cờ `--type=renderer`, giống Chromium. Đợt 1 dùng **một renderer cho mỗi document top-level** (mỗi lần điều hướng khác document thì lấy renderer spare), chưa làm site isolation. Cách này có ba lợi ích:

- trang cũ vẫn sống và tương tác được cho tới khi trang mới commit;
- crash chỉ ảnh hưởng một trang;
- bfcache ở đợt 5 chỉ cần "giữ renderer cũ ở trạng thái đóng băng".

Mẫu tương ứng: spare process trong `LB:Documentation/ProcessArchitecture.md`, `Pipeline` mỗi document ở Servo. Ladybird mặc định tắt spare (`LB:Libraries/LibWebView/Settings.h:133`); Đợt 1 bật spare vì cổng example.com ≤ baseline + 100 ms. Giá là RAM của một renderer rảnh.

### IPC

- **Kênh**: hai anonymous pipe cho mỗi renderer (`CreatePipe`, handle kế thừa, giá trị handle truyền qua dòng lệnh). Ladybird trên Windows làm tương tự: `duplex_pipe` cộng handle broker (`LB:Libraries/LibWebView/Process.cpp:465-470`).
- **Khung**: `[len: u32][kind: i32][payload]`, little-endian; `len` tính cả 8 byte đầu. Kiểu payload: u8, i32, str (i32 n rồi n byte UTF-8). Một ống mỗi renderer nên không cần `tab_id`, `seq`. Ladybird định tuyến theo `Web::PageId` (`LB:Services/WebContent/WebContentServer.ipc:86`). Byte từng message ở 1.1 (`ipc.fer`).
- **Pixel**: dùng shared memory (`CreateFileMappingW`/`MapViewOfFile`), hai buffer front/back luân phiên, không đi qua pipe. Mẫu: `LB:Libraries/LibWebView/PageBackingStores.cpp`. Từ đợt 3, renderer gửi `DisplayList` qua pipe thay cho pixel.
- **Đợi**: đợt 1 không cần luồng đọc riêng. Luồng Browser dùng `PeekNamedPipe` không chặn trong vòng lặp sẵn có (đang `Sleep(8)`). Lý do: kênh của Ferra chỉ chở giá trị một slot và `select` chỉ nhận 2 receiver. Xem mục "Ngôn ngữ Ferra cần gì".

### Bảng module

| Module | Trách nhiệm | File Ferra (mới hoặc đổi) | Tham chiếu |
|---|---|---|---|
| Bootstrap và chọn vai | Đọc `--type`, vào `browser_main` hoặc `renderer_main` | `shell-windows/src/main.fer` (rút gọn) | `LB:Libraries/LibWebView/HelperProcess.cpp:405,592,686`; `SV:components/constellation/event_loop.rs:150` (`-M`) |
| Khởi tạo và quản lý tiến trình | Spawn renderer, giữ spare, phát hiện chết (`WaitForSingleObject`, exit code), kill khi đóng tab, giới hạn crash | `shell-windows/src/proc.fer` | `LB:Libraries/LibWebView/Process.cpp:407`, `ProcessManager.cpp`, `ProcessResponsiveness.cpp`; `SV:components/constellation/process_manager.rs` |
| IPC | Đóng/mở khung, mã hóa từng message, đọc không chặn | `shell-windows/src/ipc.fer` (codec thuần, test được) và `shell-windows/src/ipcwin.fer` (pipe, shm) | `LB:Libraries/LibIPC/Connection.h`, `Services/WebContent/*.ipc`; `SV:components/shared/constellation/from_script_message.rs:676` |
| BrowserHost (vai UI + Hub của LB) | Bảng tab, điều hướng (pending → commit), định tuyến input, sở hữu profile | `shell-windows/src/host.fer` (thay `sh_app_main` và `sh_navigate_inner`) | `LB:Libraries/LibWebView/CanonicalNavigable.cpp:175,243`; `SV:…/constellation.rs:839` `run`, `:4588` `load_url` |
| Session history | Entry (url, title, scroll, state, document_id), bước traverse, pending entry, khôi phục cuộn | `shell-windows/src/history.fer` | `LB:Libraries/LibWebView/SessionHistory.h`, `ApplyHistoryStep.cpp:51`, `CanonicalTraversable.cpp:1141`; `SV:components/constellation/session_history.rs` |
| Renderer main | Vòng lặp renderer: đọc IPC → chạy task → render khi có opportunity → ghi shm | `shell-windows/src/renderer.fer` | `LB:Services/WebContent/PageClient.cpp`, `ConnectionFromClient`; `SV:components/script/event_loop/script_thread.rs` |
| Event loop | Task queue theo nguồn, microtask checkpoint, update the rendering, rAF thật | `src/eventloop.fer` (tách từ `webhost.fer:3820-3905`) | `LB:Libraries/LibWeb/HTML/EventLoop/EventLoop.cpp:280,1038`, `TaskQueue.cpp:82`; `SV:…/script_thread.rs:1129` |
| Parser streaming | Tokenizer giữ trạng thái giữa các chunk, script chặn parser, preload scanner | `src/tokenizer.fer`, `src/parser.fer` (thêm API `*_feed`/`*_finish`) | `LB:Libraries/LibWeb/HTML/Parser/IncrementalDocumentParser.cpp`; `SV:components/script/dom/servoparser/mod.rs:1633` |
| Loader | Nhận body theo chunk, chuyển cho parser, xử lý 204/download/trang lỗi | `src/loader.fer` | `LB:Libraries/LibWebView/NavigationLoader.cpp:293,807`; `LB:Libraries/LibWeb/Loader/ResourceLoader.cpp:500` |
| Compositor (đợt 3) | Raster DisplayList theo tile, cuộn bằng offset, hợp thành chrome | `shell-windows/src/compositor.fer` | `LB:Services/Compositor/*`, `LB:Libraries/LibWeb/Painting/Scrolling.h`; `SV:components/paint/{painter.rs,webview_renderer.rs}` |
| Network service (đợt 4) | Một client chung, cookie đồng bộ, cache, download thật | `shell-windows/src/netsvc.fer` (bọc `src/net.fer`) | `LB:Services/RequestServer`; `SV:components/net/resource_thread.rs`; Chromium `services/network/README.md` |
| Profile | Thư mục `%LOCALAPPDATA%\FerBrowser\Default\`: cookie, cache, localStorage, history, bookmark, settings | `shell-windows/src/profile.fer` (Đợt 1: chỉ đường dẫn, đọc/ghi file, codec `session.txt`, 1.14; `persist.fer` giữ nguyên; renderer đặt `client.profile_dir = ""` nên `net.fer:1080-1083`, `2289-2291` không ghi profile) | `LB:Libraries/LibWebView/{CookieJar,StorageJar,HistoryStore,Settings}.cpp` |
| Quyền | Hỏi hoặc nhớ theo origin, mặc định từ chối | `shell-windows/src/perm.fer` | `LB:Libraries/LibWebView/PermissionManager.cpp`; `SV:components/servo/webview_delegate.rs:1049` |
| Download | Phản hồi `Content-Disposition: attachment` hoặc không render được thì chuyển sang download | `shell-windows/src/download.fer` | `LB:Libraries/LibWebView/FileDownloader.h`, `NavigationLoader.cpp:293` |
| Trang lỗi và crash | Lỗi mạng, sad-tab, "trang không phản hồi" | giữ `sh_error_page`. Không cần `fer://loi-tab`: renderer đã chết nên host vẽ `sh_draw_sad_tab` (`chrome.fer`, 1.15). "Trang không phản hồi" để sau (ponytail 1.15) | `LB:Libraries/LibWebView/ErrorHTML.h`; `SV:components/shared/embedder/resources.rs:158` |
| Devtools (đợt 5) | Console và DOM inspector qua TCP localhost | `shell-windows/src/devtools.fer` | `LB:Documentation/DevTools.md`, `LB:Services/WebContent/DevToolsDebugger.cpp` |

### Ngôn ngữ Ferra cần gì

Đối chiếu với ferra `docs/SPEC.md` tại 1407b25:

| Cần | Hiện trạng Ferra | Đợt 1 xử lý thế nào | Đề xuất cho ngôn ngữ |
|---|---|---|---|
| Tạo tiến trình trên Windows, có argv và pipe | `std::process` chỉ có trên Linux, nhận 1 tham số, không có mảng argv | Gọi `CreateProcessW`, `CreatePipe`, `SetHandleInformation`, `TerminateProcess`, `GetExitCodeProcess`, `PeekNamedPipe` qua `win_call` trong `ipcwin.fer` | `std::process` cho Windows: argv `Vec<String>`, stdin/stdout pipe, `try_wait`, `kill` |
| Bộ nhớ dùng chung | Không có | `CreateFileMappingW`/`MapViewOfFile` qua trampoline; đọc ghi bằng `win_peek/poke_*` | `std::shm` hoặc `std::os::windows` |
| Cô lập lỗi | Panic thoát cả tiến trình (exit 101), không unwind | Chính là lý do tách renderer: browser thấy exit code ≠ 0 thì hiện sad-tab | Chưa cần `catch_unwind` |
| Message dạng struct giữa các luồng | Chỉ giá trị sở hữu, một slot, `Send` | Đợt 1 không cần luồng mới. Từ đợt 3, tuần tự hóa thành `Vec<u8>` rồi gửi qua `mpsc` | Cho struct `Send` đi qua `mpsc` |
| Chờ nhiều nguồn | `select` đúng 2 receiver, không chờ được trên handle | Poll `PeekNamedPipe` trong vòng lặp | `select` N kênh, hoặc `WaitForMultipleObjects` trong std |
| Atomic cho bộ đếm khung trong shm | Chỉ SeqCst, không có `fetch_add`, không có atomic trên địa chỉ thô | Không cần: ống giữ thứ tự, `FramePresented` đi sau khi vẽ xong. Bỏ `CreateEventW`, `SetEvent` | `fetch_add`, `atomic_load/store(addr)` |
| Socket không chặn trên Windows | Có, nhưng mới kiểm chứng cấu trúc | Đợt 4 mới cần | Chạy test thật trên Windows |

Không có hạng mục nào chặn đợt 1: mọi thứ đều đi được qua trampoline Win32 sẵn có.

---

## (c) Lộ trình

Đo bằng các mốc `ferbrowser: mark <tên> at=<unix ms> nav=<n>` (đợt 0 thêm: `nav-start`, `nav-commit`, `first-paint`, `first-contentful-paint`, `load`, `stall`, `input-frame`). `sh_log_t` in ms từ lúc chạy nên không so được giữa hai tiến trình. Máy chuẩn là NITRO V15, bản build thường (ferra 4.11.0 không có bản release). Trang thử đặt ở `tests/pages/` (đợt 0 tạo). Riêng trang mạng thật dùng corpus trong `docs/CORPUS.md`.

### Đợt 0: đo baseline (1–2 ngày)
- Thêm các mốc log và 5 trang thử:
  - `counter.html`: nút đếm, giữ trạng thái JS;
  - `pushstate.html`;
  - `longscript.html`: `while(true)` sau 2 s;
  - `crash.html`: gọi `console.log('__fbCrash')`, shell panic chỉ khi có `--debug-crash`;
  - `slowbody.html`: server cục bộ (`tests/pages/slowserver.fer`, Ferra `std::net`) trả body chậm theo `?ms=N`, mặc định 3000; test Đợt 1 dùng 10000.
- **Cổng**: có bảng baseline cho example.com, Wikipedia "Web_browser", Hacker News và GitHub, gồm thời gian tới khung đầu tiên, tới load, và tổng thời gian UI bị khóa.
- **Baseline đã đo (2026-12-23, `shell-windows\scripts\fb-measure.ps1 -Runs 5`, trung vị, ngoặc là min–max; chi tiết và cách đọc ở `tests/pages/README.md`):**

| Trang | Khung đầu | Load | UI bị khóa (Σ app thread) |
|---|---|---|---|
| example.com | 989 ms (983–1014) | 1075 ms (1062–1120) | 1137 ms |
| Wikipedia "Web_browser" | 3227 ms (3203–3532) | 8917 ms (8788–9443) | 9777 ms |
| Hacker News | 2289 ms (2256–2358) | 3581 ms (3372–3636) | 3644 ms |
| GitHub | 7740 ms (7420–8275) | 18304 ms (18161–19520) | 20790 ms |
| `slowbody.html?ms=3000` | 3278 ms (3259–3284) | 3299 ms (3285–3307) | 3340 ms |
| `wiki-slow?ms=5000` | 6655 ms (6584–6827) | 15671 ms (15525–15723) | 16101 ms |

Luồng UI vẫn trả lời WM_NULL trong ≤ 26 ms ở cả 30 run; chỉ app thread bị khóa, và nó bị khóa suốt lúc điều hướng.

### Đợt 1: tách tiến trình, IPC, điều hướng pending, session history
Spec ở phần (d).

**Cổng**:
- Đổi tab < 50 ms và **không tải lại**. Ở `counter.html`, bấm 3 lần, sang tab khác, quay lại: vẫn là 3.
- Trong lúc tải Wikipedia hoặc `slowbody.html`, đổi, mở, đóng tab và gõ thanh địa chỉ phản hồi < 100 ms. Kéo tab chưa có (`main.fer:4548` tại 854925d chỉ là debounce resize), để sau. Luồng UI và luồng Browser không bị chặn quá 50 ms.
- Trang cũ vẫn hiển thị và cuộn được cho đến `nav-commit`. Esc (Stop) hủy, trang cũ còn nguyên.
- Back/Forward khôi phục vị trí cuộn lệch ≤ 1 px. `history.pushState` rồi Back thì nhận `popstate`, không có request mạng.
- `crash.html` chỉ làm tab đó hiện "Tab này đã gặp sự cố", các tab khác vẫn chạy. Bấm Tải lại thì có renderer mới. Đợt 1 không tự respawn: sad-tab có nút Tải lại. Đếm theo tab; crash cách lần điều hướng > 30 s thì đếm lại; đủ 5 thì chặn Tải lại (1.15).
- Cookie còn sau khi khởi động lại. Thử bằng httpbin.org/cookies/set rồi đóng mở lại. httpbin đặt cookie phiên (K30), nên `cookies.txt` lưu cả cookie phiên (`net_jar_dump(…, true, …)`, 1.13), như LB khi khôi phục phiên (`LB:Libraries/LibWebView/Application.cpp:2894-2898`).
- example.com tới khung đầu tiên ≤ baseline + 100 ms (có renderer spare sẵn).

### Đợt 2: tải streaming và event loop theo spec
- Tokenizer và parser nhận theo chunk. Script parser-blocking, `defer` và `async` chạy đúng thứ tự xen giữa lúc parse. Có preload scanner.

**Hiện trạng FerBrowser.**
- `lod_load_full_into` chờ `net_fetch` tải hết body (`src/loader.fer:587-591`), rồi mới gọi `html_parse(&html)` một lần (`src/loader.fer:620`).
- `html_parse` gọi `tok_tokenize(input)` để tách **toàn bộ** chuỗi thành mảng `Tokens` trước (`src/parser.fer:423-424`, `src/tokenizer.fer:241`), sau đó mới dựng cây.
- Script chỉ chạy sau khi cây đã xong. Thứ tự script lấy theo `lod_script_kind` (`src/loader.fer:459`).
- Chưa có `document.write`.

**Tham chiếu.**
- **html5ever** (`H5:` = `browser-refs/html5ever` a9c73a6):
  - Tokenizer là máy trạng thái giữ state giữa các lần `feed(&BufferQueue)` (`H5:html5ever/src/tokenizer/mod.rs:223`, vòng lặp `run` ở `:359-395`).
  - Hết ký tự giữa chừng một token thì trả `Suspend`, không lỗi (`:701-713`). `BufferQueue::eat` trả `None` khi mẫu bị cắt ngang ranh giới chunk (`H5:markup5ever/util/buffer_queue.rs:188-200`). Lần `feed` sau đọc tiếp đúng chỗ đó.
  - Tokenizer chỉ biết trait `TokenSink` (`H5:html5ever/src/tokenizer/interface.rs:123-128`); tree builder là một sink.
  - Gặp `</script>`, tree builder trả `Script(node)` (`H5:html5ever/src/tree_builder/rules.rs:1021-1025`), lan lên thành `ProcessResult::Script` (`H5:html5ever/src/tokenizer/mod.rs:45-55`). Phần input chưa đọc vẫn nằm trong `BufferQueue`.
- **Servo** dùng html5ever (`SV:components/script/dom/servoparser/mod.rs`):
  - Có hai hàng đợi: `network_input` cho dữ liệu mạng và `script_input` cho `document.write` (`:138`, `:142`). Chunk mạng vào bằng `push_tendril_input_chunk` (`:603-620`).
  - `tokenize` gặp `Script` thì chạy microtask, `prepare` script; nếu còn script chặn parse thì đặt `suspended = true` và trả về (`:743-784`). Trong vòng lặp này còn gọi `reflow_if_reflow_timer_expired` (`:751`): trang hiện dần trong lúc đang parse.
  - `document.write`: nếu đang chờ script thì nối vào `script_input`, không thì tokenize ngay chuỗi đó, phần dư nối vào `script_input` (`:438-482`). Script xong thì `resume_with_pending_parsing_blocking_script` đưa `script_input` lên trước `network_input` (`:407-430`).
  - Preload: một tokenizer phụ đọc cùng chunk chỉ để tìm tài nguyên cần tải trước (`:633-644`).
- **Ladybird** (parser đã chuyển sang Rust):
  - Tokenizer giữ toàn bộ input UTF-16 trong một bộ đệm lớn dần, cộng `current_offset` và `insertion_point` (`LB:Libraries/LibWeb/HTML/Parser/Rust/src/tokenizer.rs:231`, `:243`, `append_input` `:582`).
  - Chưa đóng input mà hết dữ liệu thì dừng, chờ thêm (`can_run_out_at`, `:1128-1136`).
  - `document.write` chèn vào đúng `insertion_point` (`:586-600`). Khi chạy với `stop_at_insertion_point`, tokenizer không đọc quá điểm đó (`:715`).
  - Parser có cờ `parser_pause_flag` và `script_nesting_level` (`LBR:html/parser.rs:1257`, `:1265`). `run` lặp `TreeConstruction::run` và xử lý `ExecuteScript` khi gặp script (`:1645-1700`).
  - Nạp dữ liệu: `IncrementalDocumentParser` giải mã từng chunk rồi gọi `append_to_input_stream` (`LBR:incremental_document_parser.rs:343-359`). Nó chạy parser theo lát thời gian: 6 lát đầu mỗi lát 10 ms để có khung đầu sớm, sau đó 500 ms, mỗi lần tối đa 16 KiB. Hết giờ thì xếp task mới và nhường event loop (`:91-94`, `:405-470`). `pump` không chạy khi parser đang dừng vì script (`:656-680`).
  - Có preload scanner riêng (`LB:Libraries/LibWeb/HTML/Parser/Rust/src/preload_scanner.rs`).

**Kết luận cho FerBrowser đợt 2.**
1. Viết lại `tok_tokenize` thành `tok_feed(t: &mut Tokenizer, chunk: &str) -> TokResult`, với `TokResult` là `NeedMore`, `Script(node)` hoặc `Done`. State, token dở dang và vị trí nằm trong struct `Tokenizer`.
   - Input dùng **một bộ đệm lớn dần cộng offset** kiểu Ladybird, không dùng hàng đợi tendril như html5ever. Lý do: Ferra không có rope/tendril, mà `Vec<u8>` cộng offset là đủ. Bộ đệm được cắt phần đầu khi offset vượt 64 KiB.
   - Có `insertion_point` để làm `document.write`.
2. Tách tokenizer khỏi tree builder: tokenizer phát từng token vào `html_process_token(doc, p, tok)` thay vì trả mảng `Tokens`. Phần lớn `html_start_tag` và `html_end_tag` (`src/parser.fer:258`, `:375`) giữ nguyên; chỉ đổi đầu vào.
3. `</script>` cổ điển, không `async`/`defer`: trả `Script(node)`. Renderer tải script, chạy, rồi gọi `tok_feed` với chuỗi rỗng để chạy tiếp. Chunk mạng tới trong lúc đó chỉ nối thêm vào bộ đệm.
4. `document.write` chèn vào `insertion_point` rồi chạy tokenizer đến điểm đó (theo Ladybird). Có `script_nesting_level` để chặn ghi lồng nhau.
5. Bơm parser theo lát thời gian của Ladybird (10 ms × 6 lát, sau đó lâu hơn), xen với `update the rendering`, để `slowbody.html` qua cổng.
6. Preload scanner: một vòng quét nhẹ trên cùng chunk, chỉ tìm `src`/`href` của script, link stylesheet và img, rồi gửi cho Network tải trước (theo Servo `:633-644`).
- Event loop: task → microtask → update the rendering, tối đa 60 Hz. rAF gọi đúng một lần mỗi khung. Paint đầu tiên không chờ load (tối đa 200 ms như Servo).
- Ping kiểm tra treo: renderer không trả lời trong 5 s thì hiện "Trang không phản hồi", cho chọn Chờ hoặc Đóng.
- **Cổng**:
  - `slowbody.html` hiện nội dung phần đầu khi body còn đang về.
  - Wikipedia "Web_browser" có first-contentful-paint ≤ 800 ms tính từ byte đầu tiên của phản hồi.
  - `setTimeout(0)` trễ < 5 ms. rAF trong 1 s được gọi 55–61 lần.
  - Thứ tự script khớp bộ test `tests/pages/script-order*.html`.
  - YouTube trong 3 s hiện được khung trang (masthead), không còn trắng.

### Đợt 3: compositor, cuộn bất đồng bộ, incremental

**Display list và cây không gian.** Opacity, transform, clip và scroll không còn là lệnh vẽ. Chúng thành nút trong một cây riêng, gửi kèm display list.
- Ladybird: display list là một "tape" nhị phân, mỗi lệnh có header 8 byte (`LBC:display_list/tape.rs:18`; 34 loại lệnh ở `LBC:display_list/commands.rs:20`). Tape được cắt thành chunk đặt tên theo nội dung, nên lần ghi sau dùng lại được chunk không đổi (`LBC:display_list/chunks.rs:9`). Chunk đi qua shared memory (`LBC:ipc_types.rs:70-78`, `LB:Services/Compositor/CompositorWebContentServer.ipc:46`). Kèm theo là `VisualContextTree` với các nút spatial (scroll, sticky, transform), clip và effect (opacity, blend, filter) (`LBC:visual_context/mod.rs:333-358`, `:799`).
- WebRender: `BuiltDisplayList` gồm `items_data` (mã hóa bằng peek-poke, không qua serde) và `spatial_tree` (`WR:webrender_api/src/display_list.rs:117`, `:189`, `:1237`). Layout của Servo gửi nó qua `send_display_list` (`SV:components/layout/layout_impl.rs:1731`, `SV:components/shared/paint/lib.rs:334`).
- FerBrowser: `DisplayList` (`src/paint.fer:19`) đã là struct-of-arrays. Đợt 3 thêm cột `spatial_id`, `clip_id`, `effect_id` cho mỗi lệnh, và ba bảng nút `SpatialNode`, `ClipNode`, `EffectNode`. `alpha` đang là thuộc tính từng lệnh; đợt 3 chuyển nó vào `EffectNode`, nên `opacity` của một nhóm (một layer) sẽ hiển thị đúng.

**Cuộn không cần renderer.** Compositor giữ bản sao cây scroll. Cuộn chỉ đổi offset ở nút scroll, không cần display list mới, rồi báo offset về renderer.
- Ladybird: cây scroll bất đồng bộ (`LBC:scrolling/async_scroll_tree.rs`). Sự kiện chuột đi thẳng vào compositor (`LB:Services/Compositor/CompositorPresentationServer.ipc:9`), offset báo về renderer qua `async_scroll_updates` (`LB:Services/Compositor/CompositorWebContentClient.ipc:13`).
- WebRender: `set_scroll_offsets` thuộc nhóm frame op, không rebuild scene (`WR:webrender/src/render_api.rs:330`, `WR:webrender/src/render_backend.rs:470-475`, `:1422`).
- Servo: compositor gọi `set_scroll_offsets` rồi `generate_frame(APZ)` (`SV:components/paint/painter.rs:788`, `:999`).

**Tile và vùng hỏng (damage).**
- Ladybird raster layer theo tile 1024×512 px thiết bị (`LBC:display_list/tiles.rs:12`), so khung mới với khung đã vẽ để biết vùng hỏng (`LB:Services/Compositor/Rust/src/presenting/damage.rs:7`). Effect có animation được tách layer riêng, tối đa 32 (`LBC:display_list/layers/planning/placing/composited_effects.rs:12`).
- WebRender gắn picture cache theo scroll root (`WR:webrender/src/tile_cache.rs:115`, `:229`). Mỗi tile ghi lại primitive, clip và transform mà nó phụ thuộc, nên cuộn chỉ làm hỏng những tile có transform đổi (`WR:webrender/src/picture.rs:43-49`, `:382`, `:749`). Opacity và filter thành `PictureCompositeMode::Filter` (`WR:webrender/src/picture.rs:4208`, `WR:webrender/src/scene_building.rs:3810`, `:4363`).
- FerBrowser đợt 3 làm bản CPU: tile 256×256 BGRA cho mỗi scroll root, hỏng theo chunk display list đổi hoặc theo transform đổi. Giữ `sh_raster_scroll` làm đường dự phòng.

**Nhịp khung.** Renderer gửi `RequestFrame(max_fps)`, compositor trả `RenderingOpportunity(frame_time)` theo nhịp VSync (`LB:Services/Compositor/CompositorWebContentServer.ipc:132`, `LB:Services/Compositor/CompositorWebContentClient.ipc:12`, `LB:Services/Compositor/VSyncScheduler.h:16`). Trên Windows có thể dùng `DwmFlush` hoặc timer 16 ms.

**Style và layout từng phần** (theo bảng ở phần (a), làm theo thứ tự này):
1. Damage cho từng node khi restyle: 0 = không đổi, 1 = repaint, 2 = overflow, 3 = relayout. Theo `ST:style/servo/restyle_damage.rs:31-63` và `LB:Libraries/LibWeb/CSS/StyleInvalidation.h:15`.
2. Giữ cây layout giữa hai lần render. Thêm cờ `needs_layout` lan lên tổ tiên, dừng ở relayout boundary (`LBR:layout/partial_relayout.rs:115`, `:936`). Chỉ dựng lại danh sách con bị đánh dấu (`LBR:layout/tree_builder/driver.rs:36`).
3. Bản đồ invalidation: class, id, attribute → selector (`ST:style/invalidation/element/invalidation_map.rs:324`, `LBR:css/style/pipeline/invalidation.rs:969`).
4. Parse giá trị CSS một lần thành dạng có kiểu (`LBR:css/style_value.rs:1862`).
5. Rule cache: (rule khớp + style cha) → style tính xong (`ST:style/rule_cache.rs:143`).
6. Thêm bucket attribute vào chỉ mục và đổi bloom sang filter đếm dùng chung (`ST:style/selector_map.rs:153`, `ST:style/bloom.rs:63`).

Song song hóa style (`ST:style/driver.rs:54`, rayon) là tùy chọn, không làm: Ferra chỉ có thread kiểu spawn/join.

- **Cổng**:
  - `longscript.html` (renderer bận vô hạn) vẫn cuộn được 60 fps, chrome không giật.
  - Thêm 1000 `<li>` một lần mất < 16 ms cho restyle, relayout và paint.
  - Cuộn Wikipedia dài liên tục ≥ 55 fps.
  - `opacity:.5` hiển thị đúng.
  - Đổi `color` của 1 phần tử: không chạy layout (đếm bằng log), khung mới < 4 ms.
  - Cuộn thuần: renderer nhận 0 lệnh render, chỉ nhận cập nhật offset.

### Đợt 4: network service, storage, download, profile
- Một `HttpClient` chung trên luồng Network, gồm pool, cache và cookie. Renderer xin tài nguyên qua IPC; `document.cookie` hỏi đồng bộ như `LB:…/WebContentClient.ipc:204`.

**Storage.**
- Ladybird dùng một file SQLite `Ladybird.db` cho cả profile, chế độ WAL (`LB:Libraries/LibWebView/Application.cpp:2838`, `LB:Libraries/LibDatabase/Database.h:96`). Các bảng:
  - `WebStorage(storage_endpoint, storage_key, bottle_key, bottle_value, …)` (`LB:Libraries/LibWebView/StorageJar.cpp:27`);
  - `Cookies` và `PartitionedCookies` (`CookieJar.cpp:68`, `:90`);
  - `History` (`HistoryStore.cpp:156`);
  - `IndexedDBDatabases` và `IndexedDBRecords` (`IndexedDBStore.cpp:20`, `:27`).
- localStorage của Ladybird: lần truy cập đầu, renderer gọi IPC **đồng bộ** `connect_to_storage_area` và nhận về toàn bộ key/value. Từ đó renderer ghi bất đồng bộ vào bản sao cục bộ. Browser đẩy `storage_area_changed` sang các tab khác (`LB:Services/WebContent/WebContentClient.ipc:221-225`, `LB:Services/WebContent/WebContentServer.ipc:198-202`, `LB:Libraries/LibWeb/StorageAPI/StorageAreaMirrorClient.cpp:86`). Hạn mức 5 MiB cho mỗi origin, tính theo byte UTF-8 (`LB:Libraries/LibWebView/StorageJar.cpp:284`).
- Servo tách thành luồng riêng: WebStorage và IndexedDB dùng SQLite (`SV:components/storage/webstorage/engines/sqlite.rs:24`, `SV:components/storage/indexeddb/engines/sqlite.rs:91`); bản riêng tư chỉ giữ trong RAM (`SV:components/storage/storage_thread.rs:48-51`). Cookie lưu `cookie_jar.json` khi thoát (`SV:components/net/resource_thread.rs:216`, `:707-717`).
- Servo `client-storage-v1` (`SV:components/storage/client_storage/mod.rs:62-72`) là registry theo [Storage Standard](https://storage.spec.whatwg.org/). Nó gồm một file SQLite `reg.sqlite` (`SV:components/vedro/vedro/registry.rs:56-57`) với các bảng:
  - `sheds` (local/session);
  - `shelves` (theo origin);
  - `buckets`;
  - `bottles`, có `identifier` là `idb`, `ls`, `opfs` hoặc `cache`;
  - `databases`.

  (`registry.rs:82-145`). Dữ liệu thật của mỗi database nằm ở `bottles/<ký tự cuối của uuid>/<uuid>/` (`registry.rs:467-473`). Hạn mức không lưu trong DB mà theo hằng số của spec (`registry.rs:127`). Nếu không mở được file thì dùng bản trong RAM (`mod.rs:69-72`). Đây là bản đang chuyển dần sang crate `vedro` (`SV:components/vedro/README.md`).
  - FerBrowser không cần lớp shed/shelf/bucket. Một thư mục cho mỗi origin dưới profile là đủ cho localStorage; IndexedDB để sau.
- FerBrowser: Ferra chưa có SQLite. Đợt 4 dùng file log ghi nối (`std::fs::append`), mỗi origin một file `storage/<origin-hash>.log`, dòng là `set|key|value` hoặc `del|key`. Khi mở thì nén lại.
  - Mô hình lấy theo Ladybird: browser giữ dữ liệu; renderer lấy bản chụp đồng bộ lần đầu, sau đó ghi bất đồng bộ.
  - Hạn mức 5 MiB.
  - Cookie theo `net.fer:3208`, ghi ngay khi đổi (không chờ lúc thoát như Servo, vì Ferra panic không chạy được code dọn dẹp).

**Download.** Servo chưa có download (chỉ có `Initiator::Download`, `SV:components/net/fetch/methods.rs:344`). Chromium là mẫu đầy đủ:
- Trạng thái công khai gồm IN_PROGRESS, COMPLETE, CANCELLED, INTERRUPTED (`CR:components/download/public/common/download_item.h:66-80`). Bên trong còn TARGET_PENDING, TARGET_RESOLVED, COMPLETING, RESUMING (`CR:components/download/public/common/download_item_impl.h:485-601`).
- Điều hướng chuyển thành download ở `InterceptNavigation` (`CR:content/browser/download/download_manager_impl.cc:1244-1295`).
- Tên file: `net::GenerateFileName` lấy theo `Content-Disposition`, rồi tên gợi ý, rồi MIME (`CR:chrome/browser/download/download_target_determiner.cc:489-542`). Trùng tên thì thêm số (`CR:components/download/internal/common/download_file_impl.cc:465-475`).
- Đang tải ghi vào `<tên>.crdownload`, xong thì đổi tên (`CR:chrome/browser/download/download_target_determiner.cc:1232`, `CR:components/download/internal/common/download_item_impl.cc:2105`, `:2133`).
- Ghi file trên luồng riêng; tiến độ gửi về mỗi 500 ms (`CR:components/download/internal/common/download_file_impl.cc:42`, `:203`).
- Tải tiếp chỉ khi có ETag hoặc Last-Modified và còn file tạm; tối đa 5 lần tự tải tiếp; validator đổi thì tải lại từ đầu (`CR:components/download/internal/common/download_item_impl.cc:1464-1490`, `:288`, `:1519-1528`).
- Ladybird lưu danh sách download trong bảng `Downloads` của `Ladybird.db` (`LB:Libraries/LibWebView/FileDownloader.h`).

FerBrowser đợt 4 làm: `download.fer` trên luồng Network với 5 trạng thái (Pending, InProgress, Complete, Cancelled, Interrupted); file `.ferdownload`; tải tiếp bằng `Range: bytes=<offset>-` kèm `If-Range: <ETag hoặc Last-Modified>`, chỉ khi có một trong hai validator này; server trả 200 thay vì 206 thì ghi lại từ đầu. Cách Chromium làm:
  - Dựng `Range` ở `CR:components/download/internal/common/download_utils.cc:200-226`.
  - `GetAdditionalRequestHeaders` không gửi `Range` khi thiếu ETag/Last-Modified (`:639-663`). Có validator thì gửi `If-Range` (`:668-680`), nếu không thì `If-Match`/`If-Unmodified-Since` (`:684-693`).
  - Kiểm `Content-Range` của phản hồi 206 (`:442-470`) và `Accept-Ranges` (`:524-535`).

Danh sách download lưu ở `profile/downloads.txt`; `fer://tai-xuong` đọc từ đó.

**Profile.**
- Chromium: `Profile` là một `BrowserContext` với đường dẫn cố định. Incognito là profile OTR dùng chung đường dẫn với profile gốc nhưng không ghi đĩa. Mỗi dịch vụ gắn với profile là một `KeyedService`, tắt theo thứ tự phụ thuộc (`CR:chrome/browser/profiles/profile.h:66-69`, `:84-87`, `:188-191`, `:264-294`; `CR:components/keyed_service/README.md:1-14`). `ProfileManager` nạp profile từ `user_data_dir` và nhớ profile dùng gần nhất (`CR:chrome/browser/profiles/profile_manager.h:56-102`).
- Ladybird: `<data>/Ladybird/Profiles/<id>`, chọn bằng cờ `--profile` (`LB:Libraries/LibWebView/Profile.cpp:19`, `LB:Libraries/LibWebView/Application.cpp:550`).
- FerBrowser: Đợt 1 chỉ có `%LOCALAPPDATA%\FerBrowser\Default\` (theo mục (d)), không có cờ `--profile=`. Nhiều profile (`Profiles\<tên>\`, `--profile=`) để sau, chưa xếp đợt. Cửa sổ ẩn danh dùng một `Profile` có cờ `ephemeral`: cookie và storage chỉ giữ trong RAM, như nhóm private của Servo (`SV:components/storage/storage_thread.rs:32-59`). Mỗi dịch vụ (cookie, storage, history, download, permission) là một struct do `Profile` sở hữu. Đóng profile thì gọi `*_shutdown` theo thứ tự ngược với lúc tạo.
  - Chromium: factory khai báo `DependsOn` (`CR:components/keyed_service/core/keyed_service_base_factory.cc:36`). `DependencyManager` dựng đồ thị phụ thuộc rồi sắp thứ tự tạo (`CR:components/keyed_service/core/dependency_manager.cc:96-113`).
  - Khi hủy, Chromium làm hai pha theo thứ tự ngược: gọi `Shutdown` cho mọi service trước, rồi mới destroy (`:130-135`, `:183-197`). Service chỉ được tạo ở lần gọi đầu tiên (`CR:components/keyed_service/core/keyed_service_templated_factory.cc:114`, `:190`). Mặc định profile ẩn danh không có service; từng factory tự chọn trỏ về profile gốc hay tạo bản riêng (`CR:components/keyed_service/content/browser_context_keyed_service_factory.cc:66-73`).
  - FerBrowser có ít dịch vụ nên dùng thứ tự cố định trong `profile_open` và `profile_close`, không cần đồ thị. Vẫn giữ hai pha như Chromium. `ponytail:` thêm đồ thị khi số dịch vụ vượt khoảng 10.

- Trang `fer://cai-dat`. Quyền theo origin, lưu ở `profile/permissions.txt`, mặc định từ chối (`LB:Libraries/LibWebView/PermissionManager.cpp`).
- **Cổng**:
  - Tab A đặt cookie, tab B thấy ngay ở request kế tiếp.
  - Tải file 100 MB không làm chậm tab khác, có thể hủy, và file khớp SHA-256.
  - localStorage còn sau khi khởi động lại.
  - Mở lại cùng trang lần hai trúng cache, không có request mạng.

### Đợt 5: bfcache, cô lập theo site, devtools
**bfcache.** Kiến trúc đợt 1 (mỗi document một renderer) làm bfcache rẻ: thay vì kill renderer cũ khi commit, browser đóng băng nó.
- Chromium:
  - Mỗi `Entry` giữ một `StoredPage` (RenderFrameHost chính, RenderViewHost, proxy) (`CR:content/browser/back_forward_cache/back_forward_cache_impl.h:168-221`).
  - Mặc định tối đa 6 trang, sống 600 s; trang `no-store` có TTL riêng 3 phút (`CR:content/browser/back_forward_cache/back_forward_cache_impl.cc:81-86`, `:139`, `:471`).
  - Đuổi theo LRU (`:1446-1510`); khi bộ nhớ căng thì thu nhỏ hoặc xóa hết (`back_forward_cache_impl.h:130-147`).
  - Trang chính không vào cache khi: HTTP khác 200, không phải GET, không phải http(s), là trang lỗi, có `Cache-Control: no-store`, hoặc có trang khác cùng BrowsingInstance có thể script nó (trường hợp `opener`) (`:966-1111`).
  - Từng document không vào cache khi: có `unload` handler, chưa xong DOMContentLoaded, hoặc subframe đang điều hướng (`:1135-1155`, `:1209-1249`). Một số tính năng luôn chặn: WebSocket, WebRTC, BroadcastChannel, WebLocks, SharedWorker, request keepalive (`:228-279`).
  - Có hai kiểm tra riêng: `CanStore()` và `CanRestore()`; trang `no-store` có thể vào cache nhưng không được khôi phục (`back_forward_cache_impl.h:115-118`).
  - Khôi phục: `RestoreEntry` tìm theo id của history entry; entry đã bị đuổi thì điều hướng thường (`back_forward_cache_impl.cc:1601-1643`).
- Ladybird không có bfcache (`LB:Libraries/LibWeb/HTML/LocalTraversableNavigable.cpp:331`). Servo có `NeedsToReload::No` (`SV:components/constellation/session_history.rs:137`).
- FerBrowser đợt 5:
  - Tối đa 3 renderer đóng băng (ít hơn mặc định 6 của Chromium vì mỗi renderer là một tiến trình đầy đủ), TTL 600 s, đuổi theo LRU.
  - Renderer báo `BfcacheEligibility` khi commit. Bị chặn khi: có listener `unload`, `no-store`, có `window.opener`, có WebSocket hoặc fetch đang mở, hoặc chưa xong DOMContentLoaded.
  - Đóng băng: gửi `Freeze`; renderer bắn `pagehide(persisted=true)`, dừng timer và rAF, không chạy task nữa.
  - Khôi phục: gửi `Resume`; renderer bắn `pageshow(persisted=true)`.
- Chromium đóng băng và khôi phục như sau:
  - Browser: `PageLifecycleStateManager::SetIsInBackForwardCache` đặt `pagehide_dispatch = kDispatchedPersisted`, rồi gửi `SetPageLifecycleState{is_in_back_forward_cache, is_frozen, pagehide_dispatch, eviction_enabled}` xuống renderer (`CR:content/browser/renderer_host/page_lifecycle_state_manager.cc:113-140`, `:222-244`). Renderer phải ack trong **3 s**, quá hạn thì trang bị đuổi (`:25-27`, `:343-347`). Trạng thái frame chuyển ở `RenderFrameHostImpl::DidEnterBackForwardCache` và `WillLeaveBackForwardCache` (`CR:content/browser/renderer_host/render_frame_host_impl.cc:3098`, `:3193`).
  - Renderer, theo thứ tự trong `WebViewImpl::SetPageLifecycleStateInternal`: bắn `pagehide`, ẩn trang, báo scheduler, bắn `freeze`, rồi `SetPageFrozen(true)` để dừng mọi task (`CR:third_party/blink/renderer/core/exported/web_view_impl.cc:2652`, `:2721`, `:2742`; `freeze` ở `CR:third_party/blink/renderer/core/frame/local_frame.cc:3628-3636`).
  - Khôi phục: đặt lại history index/length, `SetPageFrozen(false)`, hiện trang, rồi bắn `pageshow` persisted kèm thời điểm bắt đầu điều hướng back (`web_view_impl.cc:2750`, `:2763`, `:2777`; `CR:third_party/blink/renderer/core/frame/local_dom_window.cc:1026-1033`).
  - Nếu có JS chạy trên frame đang đóng băng thì trang bị đuổi ngay (`local_frame.cc:1356-1372`).
- FerBrowser làm theo đúng thứ tự này:
  - `Freeze`: renderer bắn `pagehide(persisted)` và `freeze`, dừng timer, rAF và fetch callback, rồi trả `Frozen`.
  - Quá 3 s không nhận `Frozen` thì kill.
  - `Resume{history_index, history_len, nav_start}`: bỏ dừng, bắn `resume`, rồi `pageshow(persisted=true)`.
  - Renderer đang đóng băng mà nhận IPC cần chạy JS (`postMessage`, storage event) thì báo host đuổi trang.

**Devtools.** Cả Ladybird và Servo đều dùng Firefox Remote Debugging Protocol qua TCP, khung `<độ dài>:<JSON>`, nên Firefox `about:debugging` dùng làm giao diện được ngay.
- Ladybird: cổng 6000 (`LB:Libraries/LibDevTools/DevToolsServer.cpp:32-33`, `LB:Libraries/LibDevTools/Connection.cpp:118-134`, `LB:Libraries/LibWebView/Options.h:77`). Server chạy trong browser process, gọi xuống WebContent qua IPC sẵn có (`LB:Libraries/LibWebView/Application.cpp:4979`, `:5508`).
- Servo: cổng 7000 (`SV:components/devtools/lib.rs:124`, `:190-196`; `SV:components/devtools/protocol.rs:85-98`).
- Bộ actor tối thiểu cho console và DOM: Root, Tab, Watcher, Frame, Console, Inspector, Walker, Node, PageStyle (`LB:Libraries/LibDevTools/Actors/`, `LB:Libraries/LibDevTools/DevToolsDelegate.h:40-202`).
- FerBrowser đợt 5: `devtools.fer` trong browser process, lắng nghe `127.0.0.1:6000` qua `std::net`. Thêm message IPC `EvalJs`, `ConsoleMessage`, `GetDomTree`, `DomMutated`.

- Tùy chọn mỗi site một process, giống `TabProcesses` trong `LB:Libraries/LibWebView/Settings.h:99`.
- **Cổng**:
  - Back về trang trong bfcache < 50 ms, giữ trạng thái JS, nhận `pageshow` với `persisted=true`.
  - iframe khác site chạy ở renderer khác.
  - Devtools đọc được `console.log` của tab.

---

## (d) Spec đợt 1

Mục tiêu: đổi xương sống, **không đổi engine**. Renderer vẫn gọi đúng chuỗi hiện tại: `web_page_load_early` → render → `web_page_load_images` → `web_page_load_scripts` → `web_page_pump`, chỉ là chạy trong tiến trình khác. Đợt 2 mới đụng vào parser.

### Danh sách file

| File | Làm gì |
|---|---|
| `shell-windows/src/main.fer` | `main()` đọc command line bằng `std::env::args()` (K25). Có `--type=renderer` thì gọi `renderer::renderer_main`. Không có thì giữ luồng UI hiện tại và spawn `host::host_main` thay cho `sh_app_main` (l.5007). Code vẽ chrome trong `sh_frame` chuyển sang `chrome.fer`. |
| `shell-windows/src/chrome.fer` | Chuyển nguyên phần vẽ thanh tab, thanh địa chỉ, menu, find bar và trang nội bộ từ `main.fer` sang, không đổi logic. Giữ `Shell`: 1.6 chỉ cắt-dán và thêm `pub` (K27). |
| `shell-windows/src/ipc.fer` | Codec khung và message, thuần Ferra, có test round-trip. |
| `shell-windows/src/ipcwin.fer` | `ipc_pipe_pair`, `ipc_write_frame`, `ipc_try_read_frame` (dùng `PeekNamedPipe` rồi `ReadFile`), `shm_create`/`shm_open` (trả tuple, K17), `shm_name`, `shm_cap_for`, `shm_check`, `shm_close`, `shm_put_px`, `shm_copy_rows` (1.3). |
| `shell-windows/src/proc.fer` | `proc_spawn_renderer`, `proc_poll_exit`, `proc_kill`, `ProcTable` (1.4). Spare do host quản lý (`h_spare_ensure`, 1.10). |
| `shell-windows/src/host.fer` | `BrowserHost`, xử lý lệnh từ UI và message từ renderer. |
| `shell-windows/src/history.fer` | `SessionHistory`, thao tác push/replace/traverse. |
| `shell-windows/src/renderer.fer` | `renderer_main`: vòng lặp của renderer. |
| `shell-windows/src/profile.fer` | Đợt 1: chỉ đường dẫn profile, đọc/ghi file (`pf_write` atomic), codec `session.txt` (1.14). `persist.fer` giữ nguyên. Cookie jar do host lưu bằng `net_jar_dump`. |
| `shell-windows/src/win32.fer` (chỉ `win_k32_fn` thành `pub`), `ipcwin.fer` | Không thêm vào `WinApi`: resolve trong `ipcwin.fer` (`IpcApi`; `win_k32_fn` thành `pub`, `win32.fer:1506`). Bỏ `CreateEventW`, `SetEvent`, `GetCommandLineW`. Đã có CloseHandle, WriteFile, WaitForSingleObject, RtlMoveMemory, Sleep (K21). Thêm ReadFile, PeekNamedPipe, CreatePipe, SetHandleInformation, CreateProcessW, TerminateProcess, GetExitCodeProcess, GetStdHandle, CreateJobObjectW, SetInformationJobObject, AssignProcessToJobObject, CreateFileMappingW, OpenFileMappingW, MapViewOfFile, UnmapViewOfFile, VirtualQuery, GetModuleFileNameW, GetCurrentProcessId; hằng `STARTF_USESTDHANDLES` (K23), `CREATE_NO_WINDOW` (K14). |

### Struct

Ferra chỉ cho `Vec` một slot mỗi phần tử, nên danh sách dùng các mảng song song, giống `Shell` hiện tại.

```fer
// history.fer: MỘT SessionHistory phẳng cho mọi tab, do BROWSER giữ (R1, K3).
// Cột dài MAX_TABS * HIST_MAX (HIST_MAX = 32); entry i của tab t ở t * HIST_MAX + i.
pub struct SessionHistory {
    url: Vec<String>,
    title: Vec<String>,
    state: Vec<String>,        // pushState đã tuần tự hóa (JSON), "" nếu không có
    scroll_y: Vec<i32>,
    doc_id: Vec<i32>,          // entry cùng doc_id = điều hướng cùng document (pushState, #hash); 0 = ô trống
    len: Vec<i32>,             // theo tab
    index: Vec<i32>,           // theo tab: entry đang hiển thị
}
pub fn hist_push(h: &mut SessionHistory, t: i32, url: &str, title: &str, state: &str, doc_id: i32) // cắt nhánh forward rồi thêm
pub fn hist_replace(h: &mut SessionHistory, t: i32, url: &str, title: &str, state: &str, doc_id: i32)
pub fn hist_target(h: &SessionHistory, t: i32, delta: i32) -> i32  // -1 nếu ra ngoài
```

Tên `hist_*` có tham số tab; `sh_hist_push` đã có ở `main.fer:1698` (R2) nên không dùng lại tên đó, `sh_hist_target` thành `hist_target`.

Không có `RendererProc` lồng trong `Tab`, và không có `Vec<Tab>`: mọi thứ là cột song song.
- `proc.fer`: `ProcTable` (1.4) giữ theo slot tiến trình `state`, `pid`, `rid`, handle (`hproc`, `to`, `from`, `shm_h`, `shm_addr`), `shm_cap`, khung cuối (`fr_flags`, `fr_w`, `fr_h`, `fr_scroll`, `fr_doc_h`) và bộ đếm ping. Không có `frame_event`.
- `host.fer`: `BrowserHost` giữ cột theo tab (`act`, `pend`, `prev` là slot trong `ProcTable`; `pend_nav`, `pend_kind`, `pend_target`, `pend_doc`, `pend_url`, `load_nav`, `crash_count`, `crashed`, `nav_at`), cộng `spare`, `next_rid`, `next_doc`, `job`, `profile_dir` (1.10).
- `jar`, `hist` và `pt` là biến cục bộ của `host_main`, truyền `&mut`. `nav_id` = `sh.nav_seq`. `crash_count` theo tab.

Kho theo tab: `Vec<Box<Tab>>` (K2) và `Vec<Tab>` (K3) đều đã thử và bị trình biên dịch từ chối. Chốt mảng song song theo `MAX_TABS = 8` như `main.fer:38`.

### Bộ nhớ dùng chung (mỗi renderer)

```
offset 0   : u32 magic 'FBSH', u32 version 1
offset 8   : u32 cap                          // byte mỗi buffer
offset 64  : buffer 0  (cap byte, pixel 32 bit XRGB, khớp DIB hiện tại)
offset 64+cap: buffer 1                       // buffer b ở 64 + b·cap
```

Header chỉ có magic, version, cap. Không có `front`, `seq`, `width`, `height` trong shm: ống giữ thứ tự và `FramePresented` đi sau khi vẽ xong. Buffer đang trình bày nằm ở `FramePresented.flags` bit0; `w`, `h`, `scroll_y`, `doc_h` đi trong `FramePresented` (1.3).

Kích thước cap tính theo viewport lớn nhất (`shm_cap_for`, làm tròn lên bội của 1 MiB). Khi resize lớn hơn mức đó thì tạo mapping mới và gửi `ShmReplaced`. Renderer vẽ vào buffer đang không trình bày rồi gửi `FramePresented`. Không dùng `CreateEventW`, `SetEvent`. Browser chỉ copy từ buffer được `flags` bit0 chỉ ra vào framebuffer chung với chrome (`shm_copy_rows`, `host.fer`).

### Message IPC

Browser gửi renderer:

| kind | Tên | Payload | Mẫu tham chiếu |
|---|---|---|---|
| 2 | `CookieSnapshot` | jar đã serialize (`net.fer:3208`) | — (đợt 4 đổi thành hỏi đồng bộ) |
| 3 | `Navigate` | nav_id, flags (bit0 = theme tối, bit1 = html dựng sẵn thì không tải mạng), restore_y, url, state, html | `SV:from_script_message.rs:128` `LoadData`, `:257` `NavigationHistoryBehavior` |
| 4 | `Stop` | nav_id | Chromium navigation.md (cancel) |
| 5 | `SetViewport` | cw, ch, sc, zoom (viewport và theme đi qua đây và `Navigate.flags`, không có `Init`) | `LB:WebContentServer.ipc:174` |
| 6 | `Input` | loại (mouse/key/char), mods, x, y, key | `LB:WebContentServer.ipc:181-182` |
| 7 | `ScrollTo` | rel, y (wheel đi bằng `ScrollTo` rel) | — |
| 8 | `FindInPage` | text | — |
| 9 | `Ping` | n | `LB:WebContentServer.ipc` `check_responsiveness` |
| 11 | `TraverseSameDoc` | scroll_y, url, state | — |
| 12 | `DumpDom` | path | — |

Bỏ so với bản trước: 1 `Init`; 10 `Shutdown` (kill thẳng); field `referrer`, `kind` (host giữ `pend_kind`), `doc_id_hint` (host cấp `doc_id`), `dir`; `Input` bỏ wheel và button.

Renderer gửi browser:

| kind | Tên | Payload | Mẫu tham chiếu |
|---|---|---|---|
| 101 | `Ready` | pid | — |
| 103 | `NavCommitted` | nav_id, flags (bit0 = trang lỗi), url, title, status | `SV:from_script_message.rs:850` `ActivateDocument` |
| 106 | `TitleChanged` | title | `LB:WebContentClient.ipc:134` |
| 107 | `FramePresented` | flags (bit0 = buffer trình bày), w, h, scroll_y, doc_h | `LB:WebContentClient.ipc:136` `did_first_paint` |
| 108 | `LoadFinished` | nav_id, status | `LB:WebContentClient.ipc:130`, `SV:from_script_message.rs:807` |
| 109 | `RequestNavigate` | url (link, form, `location=`) | `LB:WebContentClient.ipc:105`, `SV:from_script_message.rs:813` `LoadUrl` |
| 110 | `SameDocNav` | kind (`Push`/`Replace`/`Hash`), url, state | `SV:constellation.rs:5821` `notify_history_changed` |
| 111 | `HistoryGo` | delta (từ `history.back()`/`go(n)`) | `SV:constellation.rs:4875` |
| 113 | `CookiesChanged` | ≤ 64 cặp (url, header Set-Cookie), thay "jar delta" | `LB:WebContentClient.ipc:205` `did_set_cookie` |
| 114 | `CursorChanged` | hand, href | — |
| 115 | `Pong` | n | — |
| 117 | `FindResult` | số rect rồi từng rect | — |
| 118 | `ShmReplaced` | tên mapping, cap (đi từ renderer sau khi tạo mapping mới) | — |

Bỏ so với bản trước: 102 `NavResponseStarted` và 104 `NavFailed` (renderer tự dựng trang lỗi, `NavCommitted.flags` bit0); 105 `DownloadRequested` (chưa có download, `main.fer:4801-4806` tại 854925d); 112 `ScrollChanged` (`FramePresented` có `scroll_y`); 116 `OpenNewTab` (engine không mở cửa sổ, `webhost.fer:4839`).

### Luồng điều hướng (cross-document)

1. Người dùng gõ URL, hoặc renderer gửi `RequestNavigate`. Host tạo `nav_id`, lấy `spare` làm `tab.pending` (spawn spare mới cho lần sau), gửi `SetViewport`, `CookieSnapshot`, `Navigate` (1.11 bước 10). `tab.active` **vẫn hiển thị và nhận input**. Thanh tab hiện spinner.
2. Renderer pending tải trang bằng chuỗi hàm hiện tại. Trong lúc tải, nó chỉ chặn chính tiến trình của nó.
3. `NavFailed` thì host hiện trang lỗi, hoặc giữ trang cũ nếu người dùng đã bấm Stop.
   - Ladybird dựng trang lỗi **ngay trong renderer**, làm document của chính URL bị lỗi: thanh địa chỉ vẫn hiện URL đó và Tải lại là thử lại. `load_error_page` điền template `error.html` (`LB:Base/res/ladybird/templates/error.html`; escape HTML cho URL và thông báo). Có hai kiểu: lỗi mạng (nút Thử lại) và lỗi chứng chỉ (nút Quay lại). Không có `LB:Libraries/LibFetch/Loader/GeneratedPagesLoader.cpp` trong refs (không có `Libraries/LibFetch/`; định nghĩa `load_error_page` cũng không thấy). `populate_navigation_error_document` parse chuỗi đó vào document (`LB:Libraries/LibWeb/HTML/LocalNavigable.cpp:1755` là định nghĩa, `:1772` là lời gọi `load_error_page` bên trong; hàm được gọi ở `:1836`). Servo làm tương tự với `neterror.html` (`SV:components/script/dom/servoparser/mod.rs:1570`).
   - FerBrowser làm theo: không cần field `error`: renderer pending tự thấy lỗi mạng, dựng trang lỗi như `main.fer:1889-1906` (tại 854925d), rồi commit URL gốc với `flags` bit0 (1.8 bước 4). Không dùng `fer://loi?…`.
4. `NavCommitted` thì host đổi `tab.active = tab.pending`, renderer cũ thành `prev`, bị kill sau khung đầu của act mới (1.10, 1.11; không có `Shutdown`; đợt 5 sẽ đóng băng thay vì kill), cập nhật `SessionHistory` (push, replace, hoặc dời index nếu là traverse), cập nhật thanh địa chỉ. Tham chiếu: `SV:constellation.rs:6184`, `:5939` `change_session_history`.
5. Back/Forward: host lấy entry đích qua `hist_target`, chạy lại bước 1 với kind `Traverse`, kèm `restore_y` và `state`. Renderer cuộn tới vị trí đó sau `load`. Cùng `doc_id` với entry đang hiển thị (pushState hoặc hash) thì **không** tạo renderer mới và không tạo pending: gửi `TraverseSameDoc` (kind 11) tới act, renderer cuộn và bắn `popstate` (1.12).
6. `Stop` (Esc): kill `tab.pending`, giữ nguyên `tab.active`.

Cổng an toàn chống giả URL: thanh địa chỉ chỉ hiện URL đã commit. URL pending chỉ hiện khi người dùng tự gõ (theo "Visible URL" trong Chromium navigation.md).

### Crash

Phát hiện chết chủ yếu bằng ống gãy (`ipc_try_read_frame` = −1, K29); `proc_poll_exit` (`WaitForSingleObject(h, 0)`) lấy mã thoát (`h_dead_code` chờ tối đa 20 ms). Host xét mọi slot đang sống: act, pend, prev, spare (1.10 vòng, bước 5). Khi renderer chết:

- Renderer `active` chết: `tab.crashed = true`. Hiện sad-tab "Tab này đã gặp sự cố" kèm nút Tải lại (`sh_draw_sad_tab`). Đợt 1 không tự respawn. `crash_count` đếm theo tab; crash cách lần điều hướng (`nav_at`) > 30 s thì đếm lại từ 1; đổi URL thì về 0; đủ 5 (`CRASH_MAX`) thì chặn Tải lại, sad-tab hiện "Tab này gặp sự cố nhiều lần" (1.15). Ladybird: `LB:Libraries/LibWebView/ViewImplementation.cpp:5538-5554`.
- Renderer `pending` chết: coi như `NavFailed` (log `nav-fail`), không tính vào `crash_count` (1.15).
- Lịch sử của tab vẫn còn vì nằm ở browser.

### Vòng lặp renderer (`renderer.fer`)

```
loop {
    while let Some(msg) = ipc_try_read_frame(pipe_in) { handle(msg) }   // Navigate, Input, ...
    web_page_pump(&mut page.wp, 0)                                       // mỗi vòng, khi còn timer chờ (K19)
    if page_dirty && now - last_frame >= 16 { render → shm back buffer → swap → FramePresented }
    if jar_changed { gửi CookiesChanged }
    nếu rảnh: Sleep(4)
}
```

Đợt 1 vẫn bơm timer kiểu cũ, nhưng mỗi vòng thay vì 100 ms một lần (`web_page_pump(&mut wp, 0)`, `webhost.fer:6324`). Event loop theo spec để đợt 2.

### Vòng lặp host (`host.fer`)

Thay thế `sh_app_main` (`main.fer:4745`): đọc lệnh UI bằng PeekMessage như cũ: lệnh tới qua `PostThreadMessage` (`main.fer` gọi `post_thread_message`; tại 854925d là `main.fer:5058-5066`), khối `SH_*` chỉ giữ HWND, TID, framebuffer, cờ (`chrome.fer:19-`; tại 854925d là `main.fer:50-59`); poll IPC và exit của mọi renderer, chuyển input tới `act`, ghép buffer đang trình bày của tab đang hiện vào framebuffer, vẽ chrome bằng `chrome.fer`, rồi `Sleep(8)` khi không có việc (`host.fer`, 1.10).

### Profile (đợt 1)

- `%LOCALAPPDATA%\FerBrowser\Default\` chứa `cookies.txt` (định dạng của `net.fer:3208`, gồm cả cookie phiên), `state.txt` (`persist.fer`, giữ nguyên) và `session.txt` (tab cùng `SessionHistory`, để khôi phục phiên).
- `Default\` tạo bằng `win32::win_mkdir` từng cấp (`pf_write`), vì `std::fs::create_dir_all` luôn lỗi trên Windows (K31; `main.fer:1789` tại 854925d đang hỏng lặng lẽ). Di trú: đọc `FerBrowser\state.txt` cũ khi `Default\state.txt` chưa có.
- Host merge `CookiesChanged` vào `jar` rồi lưu, debounce 1 s. Renderer đặt `client.jar` từ `CookieSnapshot`. Lần điều hướng sau trong cùng tab nhận snapshot mới, nên bỏ cả `net_jar_copy` ở `main.fer:1872` và `client.jar = prev_jar` ở `:1882` (tại 854925d). Jar có trần `NET_JAR_MAX = 1000` vì renderer không tin được (R7, 1.13).
- `ponytail:` cookie giữa hai tab cùng mở chỉ nhất quán ở lần điều hướng kế tiếp. Đợt 4 chuyển sang hỏi đồng bộ qua network service.

### Test bắt buộc của đợt 1

- `ipc.fer`: test round-trip cho từng message (`ferra test` chạy cả trên Windows, K4; test ipc, history, session chạy ngay trên máy dev).
- `history.fer`: push, cắt nhánh forward, replace, target ngoài biên.
- Kịch bản tay (ghi vào `tests/pages/README.md`): toàn bộ cổng của đợt 1 ở phần (c). Renderer tìm `cacert.pem` cạnh exe rồi ở thư mục hiện tại (`main.fer:282-293` tại 854925d; nay `chrome.fer:206-212`), nên test tay phải chép file này vào `shell-windows\target\` (1.16).

### Ngoài phạm vi đợt 1

Parser streaming, event loop theo spec, compositor và DisplayList qua IPC, network service, bfcache, site isolation, devtools, sandbox (restricted token như `LB:Services/RendererSandboxWindows.cpp`).

Job object `KILL_ON_JOB_CLOSE` thì **dùng ngay Đợt 1** để dọn renderer khi browser chết (K22, `proc_job_new`).
