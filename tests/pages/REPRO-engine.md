# REPRO-engine — tái hiện 4 lỗi engine (không sửa code)

Đo 23/12/2026 trên exe baseline Đợt 0 (`%TEMP%\fb-base0\ferbrowser.exe`), `--bg --scale=100`, cửa sổ viewport 1252 px, chạy ẩn qua `shell-windows/scripts/drive-bg.ps1`. Server: `slowserver` (cổng 18765, root `tests/pages`). Tọa độ trong bảng là tọa độ cửa sổ (viewport = y − 84).

| # | Mục | Tái hiện? | Kết quả |
|---|---|---|---|
| 1 | pushState → Back | Có (Back không làm gì) | Alt+Left sau pushState: không tải lại, không `popstate`, title giữ `pushed=1`, URL thanh địa chỉ không đổi |
| 2 | `width:100%` hit-test trượt | Có, có điều kiện | Nút tràn ngang quá viewport và là phần tử cuối: click rơi vào `BODY`, trừ dải ≥ x=1245 |
| 3 | `longscript.html` đẩy RAM | Có | Working Set tăng ~350 MB/s từ giây 3, chạm 2097 MB lúc t=9 s → kill |
| 4 | `background: inherit/initial/unset` | Có (một phần) | 8/12 ô đạt. Màu nền đúng; `background-image` sai ở 4 ô: B inherit, C inherit/initial/unset |

## 1. pushState rồi Back (`pushstate.html`)

Lệnh: `drive-bg.ps1 -Exe %TEMP%\fb-base0 -Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;dump:p0;click:400,300;wait:1000;dump:p1;sys:37;wait:3000;dump:p2;sys:37;wait:2000;dump:p3;close"`

| Bước | Title | `GET /pushstate.html` (slowserver) |
|---|---|---|
| tải trang | `pushstate` | 1 |
| click (tạo pushState `?step=1`) | `pushed=1` | 1 |
| `sys:37` (Alt+Left) lần 1 | `pushed=1` (không đổi) | 1 |
| `sys:37` lần 2 | `pushed=1` | 1 |

- Tải lại: không (GET = 1 xuyên suốt). `popstate`: không (title không thành `pop state=...`). Thanh địa chỉ vẫn `.../pushstate.html`, **không có `?step=1`**: pushState không cập nhật URL hiển thị. Nút Back xám (ảnh `repro-img/pushstate-after-back.png`).
- Đối chứng cùng cách chạy: `backctl.html` (link → pushstate.html) rồi `sys:37`: title `backctl` → `pushstate` → `backctl`, GET `/backctl.html` ×2 và `/pushstate.html` ×1. Vậy `sys:37` có hoạt động; Back thường tải lại trang (GET mới, không có cache/bfcache), còn Back sau pushState là no-op.
- Baseline Đợt 0 cho cổng 166: Back sau pushState = không đổi gì, 0 GET mới, 0 `popstate`. Kỳ vọng Đợt 1: `pop state=null url=http://127.0.0.1:18765/pushstate.html`, 0 GET mới.
- Ghi chú phụ: không đo `history.state`/`location.href` sau click vì trang chỉ ghi title `pushed=`; URL thanh địa chỉ là cái quan sát được.

## 2. Nút `width:100%` hit-test trượt (`btn100.html`)

Trang: một `<button>` `display:block`, `?w=<width>&h=<height>&nop=1` (`nop=1` bỏ đoạn `<p>` sau nút). Listener bắt (capture) ở `document` ghi `target`, listener trực tiếp trên nút đếm `direct`. Mọi ca dưới đây: click bằng `drive-bg.ps1`, tọa độ nằm trong hộp nút.

Hộp nút `width:100%` = rect 8..1258 (rộng 1250, viewport 1252 + margin 8): nút to hơn vùng body (1236) 14 px; `width:1250px` ra hộp 1264, suy ra padding/border cộng ngoài `width` (content-box; Chrome mặc định border-box cho button, hộp sẽ là 1236).

| Ca | Hộp nút | Click | Kết quả |
|---|---|---|---|
| `100%`, cao 200, **có `<p>` sau** | 8..1258 | giữa (632,192), trái (12,192), phải (1245,192), (1255,192), trên (632,94), dưới (632,290) | **trúng `BUTTON`** (direct tăng). Ngoại lệ (1255,192): không có click nào (x ≥ 1252 là thanh cuộn) |
| `100%`, cao 400, **không `<p>`** | 8..1258 | (400,300), (632,295), (12,300), (1000..1244, 300) | **trượt: `target=BODY`, `direct=0`** (12 điểm thử) |
| cùng ca trên | | **(1245,300), (1245,100), (1245,490)** | trúng `BUTTON` |
| `100%`, cao 2000, không `<p>` | | (400,300) trượt `BODY`; (1245,300) trúng | giống trên |
| `90%` (rộng 1126), không `<p>` | 8..1134 | giữa (400,300), (1100,300) | trúng (đạt) |
| `1222px` (hộp 1236, mép phải 1244), không `<p>` | | (400,300), (1100,300) | trúng (đạt) |
| `1232px` (hộp 1246, mép phải 1254), không `<p>` | | (400,300), (1100,300) | **trượt `BODY`** |
| `1232px` (hộp 1246), **có `<p>`** | | (400,300), (1100,300) | trúng (đạt) |

Kết luận đo: trượt khi **hộp nút rộng hơn vùng nội dung (mép phải > 1252 ≈ viewport) và nút là phần tử cuối trong body**; khi có phần tử theo sau, hoặc nút vừa trong viewport (≤ 1236 rộng), hit-test đúng. Chỉ dải x ≥ 1245 (≈ 8 px mép phải, ngay chỗ nút tràn) ăn. Giả thuyết (chưa kiểm vì không sửa engine): hit-test dùng hộp cắt theo vùng body/overflow thay vì hộp border của nút. Ảnh: `repro-img/btn100-miss.png`.
- Ghi chú phụ (lỗi khác, thấy khi đo): `MouseEvent.clientX/clientY` là `undefined` trong sự kiện `click` ở mọi ca.
- `counter.html` ghi chú cũ "width:100% không nhận click" khớp ca "100%, cao 400, không `<p>`" (cùng cấu trúc, button là con duy nhất).

## 3. `longscript.html` đẩy RAM

Lệnh: `ws-watch.ps1 -Exe %TEMP%\fb-base0 -Seconds 100 -CapMB 2048` (lấy mẫu tổng Working Set của tiến trình `fb-base0\ferbrowser.exe` mỗi 1 s, kill khi > 2048 MB) chạy song song `drive-bg.ps1 ... -Url "--scale=100 http://127.0.0.1:18765/longscript.html" -Boot 500 -Steps "wait:60000;procs;close"`.

| t (s) | procs | Working Set (MB) |
|---|---|---|
| 1–2 | 1 | 46–47 (đứng yên) |
| 3 | 1 | 196 (script bắt đầu vòng lặp, `setTimeout` 2000 ms) |
| 4 | 1 | 550 |
| 5 | 1 | 955 |
| 6 | 1 | 1230 |
| 7 | 1 | 1585 |
| 8 | 1 | 1945 |
| 9 | 1 | 2097 → **KILLED** |

- Bắt đầu tăng ngay sau mốc 2 s của `setTimeout` (t≈3 s). Dạng tăng: **tuyến tính ~350 MB/s**, không bão hòa trong 9 s (chưa thấy trần); một tiến trình duy nhất (`--bg` chạy engine cùng tiến trình, không tách renderer). Với tốc độ này 15 GB RAM cạn trong ~45 s.
- Lần chạy đầu (watcher lỗi do đường dẫn có dấu cách nên **không có giới hạn**, 75 s): trình duyệt tự thoát, `run.err` = `out of memory`, `procs n=0`. Máy không bị treo nhưng đó là rủi ro: **bắt buộc chạy `ws-watch.ps1`** cho mục này.
- Khớp ghi chú Đợt 0 (`README.md`): working set ~6,7 GB trước khi `Script step limit exceeded`. Cap 2 GB cắt sớm hơn, nên không lặp lại được đoạn đó.

## 4. `background: inherit|initial|unset` (`bginherit.html`)

Ba hàng, 3 giá trị mỗi hàng; A = cha chỉ có `background-color` đỏ (có và không có `.pre` background-color xanh trước), B = cha có `background-image` (SVG sọc xanh/vàng) + màu đỏ, C = con tự có `background-image` rồi shorthand ghi đè. Kỳ vọng (Chrome): `inherit` lấy cả màu lẫn ảnh của cha; `initial`/`unset` trong suốt, không ảnh (`background` không kế thừa nên `unset` = `initial`).

| Ca | Kỳ vọng | Thực tế Đợt 0 |
|---|---|---|
| A inherit (±pre) | đỏ | đỏ |
| A initial / unset (±pre) | trong suốt (nền trắng), xanh `.pre` bị ghi đè | trắng |
| B inherit | đỏ (cha chỉ vẽ ảnh ở dải 20 px đầu, con lấy cả ảnh → sọc xanh/vàng lặp trong con) | **đỏ, không có ảnh sọc** |
| B initial / unset | trong suốt, không ảnh | trắng |
| C inherit (cha không có ảnh, con có ảnh riêng) | không ảnh (lấy của cha: không có) | **vẫn có sọc xanh/vàng** |
| C initial / unset | không ảnh | **vẫn có sọc xanh/vàng** |

Quan sát đúng bảng: A (6 ca) đạt; **B inherit sai** (không kế thừa `background-image` của cha), **C 3 ca sai** (shorthand `inherit|initial|unset` không xóa `background-image` đã đặt từ trước; chỉ đặt lại `background-color`). Tức `background-color` được xử lý, `background-image` thì không: đúng giả thuyết trong brief. Ảnh: `repro-img/bginherit.png`.
- Tổng: 8/12 ô đạt (A ×6, B initial, B unset); sai ở B inherit, C inherit, C initial, C unset.
- Ghi chú chưa chắc: ảnh nền của cha (B) trong ảnh chụp chỉ hiện ở dải 20 px đầu (đúng, vì cha cao 20 px); con inherit không hiện sọc, nên kết luận B inherit sai chắc chắn theo ảnh.

## Cách chạy lại

1. Lấy khóa build (`.ferra-build.lock`, owner `qa-repro`), chạy `%TEMP%\fbw0-slowserver.exe --port=18765 --root=tests/pages` từ gốc repo.
2. `drive-bg.ps1` với `-Exe %TEMP%\fb-base0` như lệnh trên; riêng `longscript.html` chạy kèm `ws-watch.ps1` (cap 2 GB).
3. Dừng server, kill `ferbrowser`, trả khóa.
