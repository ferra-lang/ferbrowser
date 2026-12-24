# tests/pages — trang thử Đợt 0

Server cục bộ (`slowserver.fer`, task 0.3) chạy từ gốc repo: `tests\pages\slowserver.exe` (cổng 18765). Các lệnh dưới đây chạy ẩn (`--bg`, PostMessage), không lấy focus.

Lệnh mẫu: `powershell -File shell-windows\scripts\drive-bg.ps1 -Work <tmp> -Exe shell-windows\target -Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:400,300;dump:x"`

## Đồng hồ (`unix_now_millis`)

Đo 23/12/2026, máy NITRO V15 lúc rảnh, probe `clock.fer` quay 1,5 s, 5 lần: `d1` (bước 1 ms) 1129–1216, `d2_9` 142–185, `d10plus` = 0, bước lớn nhất 2–3 ms. Bước < 10 ms nên không cần median bắt buộc; script đo vẫn lấy median n = 5.

Đo lại 23/12/2026 19:46 (đang giữ khóa build, không có trình duyệt chạy; PLAN 1.16 rủi ro 1), cùng probe, 3 lần:
- Ferra `unix_now_millis()`: d1 = 1196 / 1219 / 1177, d2_9 = 151 / 140 / 161, d10plus = 0, bước lớn nhất 3 ms.
- PowerShell 5.1 `[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()` (đồng hồ của `Send-Mark` trong drive-bg): d1 = 1173 / 1186 / 1238, d2_9 = 154 / 157 / 131, d10plus = 1 / 0 / 0, bước lớn nhất 14 / 2 / 2 ms (một lần trượt 14 ms trong 3 lượt).
- **Bước đồng hồ = 1 ms (≤ 3 ms thường, thỉnh thoảng một cú 14 ms phía PowerShell).** `lat` lệch ≤ 3 ms, không cần hiệu chỉnh; cổng vẫn lấy median 3 lần.

## 5 trang

| Trang | URL | Bước drive-bg | Kỳ vọng Đợt 0 (đo thật 23/12/2026) | Đo Đợt 1 (24/12/2026) |
|---|---|---|---|---|
| counter | `/counter.html` | `wait:3000;click:400,300` ×3 `;dump:c3` | Click 3 lần: title `count=3` (đạt). Chuyển tab rồi quay lại: chưa kiểm. **Lưu ý engine:** nút `width:100%` không nhận click (hit-test trượt), nên trang dùng `width:90%` | Đạt: "+" mở tab (`tabs=2`), đổi về tab 1 vẫn `count=3`, 0 `nav-start` sau `up:68,24`, 1 `GET`; `lat` 34 ms |
| pushstate | `/pushstate.html` | `wait:3000;click:400,300;dump:p1` | Click: title `pushed=1` (đạt). Back: **chưa kiểm được**, trong `--bg` nút Back (24,62) không nhận chuột (xuống chuột không đặt `press_ui`, thả ra `id=0`; nút địa chỉ (300,62) vẫn nhận). Chưa kết luận pushState có tạo entry hay không | Back **nay kiểm được** (1.12): p2 `pop state=null url=http://127.0.0.1:18765/pushstate.html`, p3 (Forward) `pop state={"k":1} url=…?step=1`, slowserver 1 `GET`, 1 `nav-start`; Back/Forward khác document khôi phục cuộn lệch 0 px |
| longscript | `/longscript.html` | `wait:40000` | Luồng app khóa: `mark stall ms=60363`, rồi engine tự cắt: `console: Uncaught in timer: RangeError: Script step limit exceeded`. Trong lúc quay RAM tăng tới ~6,7 GB working set; một lần chạy khác kết thúc bằng `out of memory` trong `run.err` | Đạt: chỉ renderer treo; `lat` đổi tab / gõ địa chỉ / đóng tab 34–35 ms; đóng tab giết renderer (`procs` 4 → 3); working set 165 MB |
| crash (`?auto`, `--debug-crash`) | `/crash.html?auto` | `--debug-crash`, `wait:5000` | Cả trình duyệt thoát mã 101 sau 0,94 s, `run.err`: `ferbrowser: debug crash`. Bấm nút Crash cũng vậy. Không có cờ: `console: __fbCrash`, tiến trình còn sống | Đạt: tab crash hiện sad-tab, tab khác (`count=4`) vẫn chạy, Tải lại tạo renderer mới (rid 3…7), lần 5 `crash-limit` |
| slowbody (`?ms=3000`) | `/slowbody.html?ms=3000` | `wait:6000` | Luồng app khóa tới khi body về hết: `stall ms=3368`, `nav-commit` sau `nav-start` 3240 ms | Đạt (đo với `ms=10000`, cổng 165; chưa đo riêng `?ms=3000`): trang cũ nhận click lúc pending (`count=2`), 2 lần cuộn +72 trước `nav-commit`, Esc → `nav-cancel`, trang cũ còn `count=3`. Không đạt: `stall_max` 232–280 ms quanh `nav-start` (164B) |

## Tọa độ (`--scale=100`, cửa sổ ≥ 1100 px, ≤ 4 tab)

Tính từ `theme.fer` và `sh_hit` (`main.fer`). Đã dùng được: địa chỉ (300, 62), giữa viewport (400, 300) và (632, 295). Chưa kiểm lại bằng `dump:`: tab i (68 + 240·i, 24), đóng tab i (226 + 240·i, 24), tab mới (28 + 240·n, 24), Reload (96, 62), Forward (60, 62). Back (24, 62): xem hàng pushstate.

## Baseline Đợt 0 (task 0.4)

Đo ngày 2026-12-23, `ferra build --target windows-x86_64` (không release) trên main 8cd1d79 + mốc 0.1/0.2, mạng của máy đo (không ghi loại đường truyền), máy 15,3 GB. Lệnh: `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir shell-windows\target -Url <url> -Runs 5` (Wikipedia và wiki-slow thêm `-Seconds 60`, còn lại 30 s; `--bg --scale=100 --nav-delay=2000`). Mốc tính từ nav-start. Số trong ngoặc là min–max của 5 lần. 0/30 run thiếu mốc (đủ nav-start, first-paint, first-contentful-paint, load).

| Trang | Khung đầu (first-paint) | FCP | Load | Σ app-thread bị chặn (trung vị) | Chặn dài nhất | UI probe max | n | Kỳ vọng Đợt 0 |
|---|---|---|---|---|---|---|---|---|
| example.com | 989 ms (983–1014) | 990 ms | 1075 ms (1062–1120) | 1137 ms | 1180 ms | 26 ms | 5 | = baseline (Đợt 0 chỉ đo) |
| en.wikipedia.org/wiki/Web_browser | 3227 ms (3203–3532) | 3232 ms | 8917 ms (8788–9443) | 9777 ms | 10322 ms | 26 ms | 5 | = baseline |
| news.ycombinator.com | 2289 ms (2256–2358) | 2292 ms | 3581 ms (3372–3636) | 3644 ms | 3700 ms | 24 ms | 5 | = baseline |
| github.com | 7740 ms (7420–8275) | 7742 ms | 18304 ms (18161–19520) | 20790 ms | 22010 ms | 25 ms | 5 | = baseline |
| slowserver `slowbody.html?ms=3000` | 3278 ms (3259–3284) | 3280 ms | 3299 ms (3285–3307) | 3340 ms | 3353 ms | 18 ms | 5 | = baseline (khung đầu ≈ 3 s: vẫn chờ hết body) |
| slowserver `wiki-slow?ms=5000` | 6655 ms (6584–6827) | 6661 ms | 15671 ms (15525–15723) | 16101 ms | 16200 ms | 18 ms | 5 | = baseline |

Ghi chú đọc số:
- Σ chặn ≥ Load ở mọi hàng và bằng đúng một lần stall liền (Σ = chặn dài nhất ở hầu hết run): app thread bị chặn suốt lúc điều hướng, kéo dài tới sau load (github +2,5 s, Wikipedia +0,9 s). Đó là cái các đợt sau phải giảm.
- UI probe (WM_NULL) luôn 17–26 ms: luồng UI vẫn phản hồi, chỉ app thread bị chặn.
- Khung đầu của slowbody ≈ 3,28 s dù chỉ có 3 s trễ: trang không vẽ gì trước khi body về hết.
- Mạng: Wikipedia/HN/GitHub dao động giữa 5 lần ≤ 15% (github first-paint 7420–8275 = 11%); không chạm ngưỡng 30% nên giữ n=5. Hai hàng slowserver là localhost, ổn định ±3%.
- Đồng hồ bước (`unix_now_millis`) tối đa 2–3 ms, không có bước ≥ 10 ms nên dùng trực tiếp, không cần trung vị theo bước.
- Số liệu mạng thật chỉ có giá trị so sánh trong cùng ngày/cùng đường truyền; hàng slowserver là mốc cổng đáng tin hơn.
## Kịch bản cổng Đợt 1

Nguồn: `docs/PLAN.md` "Cổng của đợt" (REWRITE:163-169) và 1.16. Cột **Đợt 0** đo ngày 23/12/2026 trên `%TEMP%\fb-base0` (exe Đợt 0 + `cacert.pem`), `ferra` build không release, máy NITRO V15 15,3 GB, drive-bg `-Boot 3000`, chạy ẩn `--bg`. Cột **Đợt 1** đo ngày 24/12/2026 (00:15–01:17, giờ máy) trên `main` f230999 (đủ 1.10–1.15), `ferra build --target windows-x86_64` không release, cùng máy, cùng khóa build. Mỗi cổng chạy 4 lần: lần 0 là warm-up, **bỏ số**; median của 3 lần sau (1–3). Bản Đợt 0 (`%TEMP%\fb-base0`) chạy lại cùng ngày, xen kẽ từng lần với bản mới (ghi ở dòng "hôm nay" dưới mỗi bảng). Mọi số `lat`/`ms` là mili giây. Bước đồng hồ 1 ms (≤ 3 ms thường; xem mục Đồng hồ), nên `lat` lệch ≤ 3 ms. Số lưu ở `%TEMP%\gate<…>\` (run.log, `<tên>.txt`).

### Kết quả chấm 24/12/2026 (median 3 lần, sau warm-up)

| Cổng | Kết quả | Số đo chính (Đợt 1; Đợt 0 hôm nay) |
|---|---|---|
| 163 đổi tab < 50 ms, không tải lại | **Đạt** | `lat up:68,24` 34 (35); `up:308,24` 34 (37); 0 `nav-start` sau `up:68,24`; 1 `GET /counter.html` |
| 164A thao tác tab/địa chỉ < 100 ms khi tải | **Đạt** | 6 `lat` 33–44 (Đợt 0: 7224–9164); 0 `stall` Browser; 0 `nav-commit` slowbody |
| 164B Browser và UI không bị chặn > 50 ms | **Không đạt** | 6/9 lần có `stall_max` ≠ 0 hoặc `probe_max` > 50 (median chỉ đạt ở wiki-slow); stall còn 62–328 ms, so với 9–17 s ở Đợt 0 (xem bảng) |
| 164C renderer treo | **Đạt** | 3 `lat` 34–35; `procs` 4 → 3; working set 165 MB (Đợt 0: 1,3 GB, `lat` none) |
| 165A Esc hủy, trang cũ nguyên | **Đạt** | `pend` count=2, `nav-cancel`, 0 `nav-commit`/`nav-start` sau Esc, `stop` count=3 |
| 165B cuộn khi pending | **Đạt** | 2 dòng cuộn (665 → 737, +72) trước `nav-commit`; `lat key:34` 33, `wheel` 64 |
| 166A same-document | **Đạt** | p1/p2/p3 đúng; 1 `GET`, 1 `nav-start` |
| 166B Back/Forward khác document | **Đạt** | 4 `nav-start`; \\|N1−M1\\| = 0, \\|N2−M2\\| = 0 |
| 167 crash chỉ hỏng tab đó | **Đạt** | 5 `renderer-exit code=101` + `crash-limit`; pixel (179,74,31) / (213,218,225) |
| 168 cookie sau khởi động lại | **Đạt** | `close`, Kill và httpbin đều 4/4 (Đợt 0: 0/4) |
| 169 example.com ≤ baseline + 100 ms, spare | **Đạt** | `fp` +44 (xuôi), +28 (ngược); `renderer-ready` trước `nav-start`, `procs n=3` |

`ferra test`: gốc repo **221 passed, 0 failed** (24 phút), `shell-windows` **43 passed, 0 failed** (292 s), cả hai exit 0.

Lưu ý đọc số: (1) `fb-measure.ps1` in `load=NA` cho bản Đợt 1 vì dòng `mark load` của renderer mang tiền tố `ferbrowser[r1]:`, không phải `ferbrowser:`; `fp`/`stall`/`probe` không bị ảnh hưởng. (2) `probe_max` hôm nay ở **cả bản Đợt 0** là 125–526 ms (23/12 chỉ 17–49), nên `probe_max` hôm nay nhiễu; số của bản mới nên so với bản cũ cùng ngày, không so với 23/12.

### Chuẩn bị chung

```powershell
# từ gốc repo. Build slowserver 1 lần: ferra build tests/pages/slowserver.fer --target windows-x86_64
. tests\pages\gate-lib.ps1                       # Get-GateLock, Release-GateLock, Stop-All, Start-Slow, Run-Gate
$Exe = "$PWD\shell-windows\target"                # Đợt 1; bản Đợt 0: "$env:TEMP\fb-base0"
Get-GateLock; if (-not $HAVELOCK) { return }      # khóa build chung, giữ trọn 3 lần của MỘT cổng rồi trả
try { Stop-All; Start-Slow; <3 lần Run-Gate của cổng> } finally { Stop-All; Release-GateLock }
```

- `Run-Gate <tên> "<Url kèm cờ>" "<Steps>" [-Lad dir]` gọi `drive-bg.ps1 -Exe $Exe -Work $env:TEMP\<tên> -Boot 3000` rồi in `sent/lat/dumped/procs/closed`, số tiến trình `ferbrowser` còn lại (`left=` phải 0) và các dòng `GET` của slowserver. `T0=` in ra là mốc để lọc `slow.log` (`at` ≥ T0). Slowserver bật lại mỗi cổng (`Start-Slow` xóa `slow.log`).
- Khóa: `ferra-lang\.ferra-build.lock`, `owner` = `qa-gate`. `Get-GateLock` mkdir lỗi thì chờ 60 s thử lại, hết lượt thì `HAVELOCK=$false`; luôn kiểm cờ này (một lượt đo 23/12 19:11 đã chạy khi không có khóa vì bản đầu của hàm trả cả chữ lẫn `$false`, bị đọc là đúng; số đo đó bị loại).
- `drive-bg.ps1` không cần sửa thêm cho 7 cổng: đã có `-Lad`, `wheel`, `close`, `procs`, `lat`. `dump:` ghi thêm `cur.bmp.html` (DOM) cho cổng 168 httpbin.
- Chrome sau khi bấm vào trang: ở Đợt 0 mọi lần bấm chrome (tab, "+", ô địa chỉ, Back) **sau** một lần bấm vào viewport đều không có tác dụng (xem "Phát hiện Đợt 0"). Kịch bản dưới giữ đúng bước của PLAN nhưng thêm `dump:` kiểm tra tại đó để nếu hiện tượng còn ở Đợt 1 thì cổng trượt có tên, không "đạt rỗng".
- Cổng 164B, 168 httpbin, 169 dùng mạng thật: ghi giờ đo, đo bản cũ xen kẽ bản mới cùng ngày.

### Cổng 163: đổi tab < 50 ms, không tải lại (`counter.html`)

```powershell
Run-Gate gate163 "--scale=100 http://127.0.0.1:18765/counter.html" "wait:3000;click:400,300;click:400,300;click:400,300;click:268,24;wait:3000;dump:new;click:68,24;wait:500;dump:back;click:308,24;wait:500"
```
(PLAN có `click:268,24;wait:3000;click:68,24`; thêm `dump:new` để thấy "Tab mới" thật sự mở.)
- Từ `675310e`: mỗi `dump:` in thêm `tabs=<n> active=<i> navs=<số nav-start>`. `navs` tăng sau một bước nghĩa là bước đó tải lại. Đúng: `dumped new … tabs=2 active=1`, `dumped back … tabs=2 active=0`. Lỗi bấm chrome sau khi bấm trang (`WM_MOUSELEAVE` giả xóa `press_ui`) đã sửa ở commit này.
- **"Không tải lại": chưa đạt, thuộc 1.10** (`h_switch_tab`, PLAN :951). Trước 1.10, `sh_switch_tab` cố ý tải lại: `navs` 2→3, thêm 1 `GET /counter.html`.
- Thấy: `dumped new title=[Tab mới…]`; `dumped back title=[count=3…]`; `lat up:68,24` và `lat up:308,24`; trong `run.log` không `mark nav-start` nào có `at` > `sent up:68,24`; `slow.log` đúng 1 dòng `GET /counter.html`.
- Ngưỡng (PLAN :163): `lat up:68,24` < 50 và `lat up:308,24` < 50; không tải lại.

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| `lat up:68,24` | 35 | 38 | 37 | **37** | 33 | 34 | 35 | **34** |
| `lat up:308,24` | 36 | 36 | 36 | **36** | 33 | 35 | 34 | **34** |
| `lat down:68,24` | 38 | 37 | 37 | 37 | 27 | 32 | 32 | 32 |
| `dumped back title` | count=3 | count=3 | count=3 | 3/3 | count=3 | count=3 | count=3 | 3/3 |
| `nav-start` sau `up:68,24` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | **0** |
| `GET /counter.html` | 1 | 1 | 1 | 1 | 1 | 1 | 1 | **1** |
| `dumped new` = "Tab mới" | không (count=3) | không | không | **0/3** | có (tabs=2 active=1) | có | có | **3/3** |

Đợt 1: **đạt** (< 50 ms, không tải lại). Chrome sau khi bấm trang nay hoạt động ("+" mở tab, đổi về tab 1 giữ `count=3`, `navs=2` chỉ gồm `about:home` của "+"). Hôm nay bản Đợt 0 (xen kẽ): `up:68,24` 35 / 37 / 35, `up:308,24` 37 / 36 / 37, và "+" vẫn không mở tab (`tabs=?`, `navs=1`). Log: `%TEMP%\g163-{old,new}-{0..3}`.

Đợt 0: số `lat` hợp lệ nhưng **cổng chưa đo được hành vi đổi tab**: sau 3 lần bấm trang, "+" (268,24) không mở tab (không có `nav-start about:home`; thử thêm chờ 500 ms, bấm 2 lần, bấm ô địa chỉ trước: vẫn không), nên `back` = `count=3` chỉ vì không đổi gì. Biến thể "+ trước, chưa bấm trang" (`wait:3000;click:268,24;wait:1500;click:68,24;wait:500;dump:t0;click:308,24;wait:500;dump:t1;click:68,24;wait:500;dump:t0b;click:308,24;wait:500`, 3 lần): `lat up:268,24` 42/41/35, `lat up:68,24` (lần 1) 36/35/38 (median 36), (lần 2) 36/39/40, `lat up:308,24` 36/37/38 và 36/36/39; có `nav-start` mới + `GET /counter.html` thứ 2 (= **tải lại khi đổi về tab 1**) ở 1/3 lần (lần 3, `nav=3`; tới hết lần 3 cũng có `nav=4 about:home`); 2/3 lần tiêu đề cửa sổ vẫn "Tab mới" sau khi bấm tab 1 (đổi tab không hiệu lực), ảnh `cur.bmp` chỉ thấy 1 tab. Kết luận baseline: độ trễ bấm chrome ≈ 36 ms (ổn định 33–40 ms ở mọi lần; chưa giải thích được nguồn); chưa có số "đổi tab có tải lại" ổn định.

### Cổng 164: thao tác tab và ô địa chỉ < 100 ms trong lúc tải; Browser và UI không bị chặn > 50 ms

**A. `slowbody.html`** (tải 10 s, đổi/mở/đóng tab, gõ địa chỉ):
```powershell
Run-Gate gate164a "--scale=100 http://127.0.0.1:18765/counter.html" "wait:3000;click:268,24;wait:500;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;click:68,24;wait:300;click:308,24;wait:300;click:300,62;char:abc;wait:300;click:508,24;wait:500;click:466,24;wait:12000"
```
- Thấy: sáu dòng `lat` (`up:68,24`, `up:308,24`, `up:300,62`, `char:abc`, `up:508,24`, `up:466,24`); `run.log`: `mark nav-start … slowbody` rồi **không** `mark nav-commit … slowbody` (tab đóng khi pending); không `mark stall` (không `[r…]`) có `at` ∈ [`at` của `nav-start … slowbody`, +12000].
- Ngưỡng: mỗi `lat` < 100; không stall của luồng Browser; không `nav-commit` slowbody.

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| `lat up:68,24` | 9183 | 9195 | 9168 | **9183** | 34 | 34 | 34 | **34** |
| `lat up:308,24` | 8777 | 8793 | 8761 | **8777** | 35 | 34 | 34 | **34** |
| `lat up:300,62` | 8370 | 8388 | 8354 | **8370** | 33 | 34 | 34 | **34** |
| `lat char:abc` | 8369 | 8387 | 8354 | **8369** | 32 | 34 | 33 | **33** |
| `lat up:508,24` | 7872 | 7892 | 7856 | **7872** | 44 | 44 | 44 | **44** |
| `lat up:466,24` | 7277 | 7282 | 7248 | **7277** | 33 | 33 | 33 | **33** |
| `mark stall` Browser trong cửa sổ nav slowbody (ms) | 10263 | 10272 | 10246 | **10263** | không | không | không | **0/3** |
| `nav-commit … slowbody` | có | có | có | 3/3 | không | không | không | **0/3** |

Đợt 1: **đạt** (mọi `lat` < 100, không stall Browser, tab đóng khi pending không commit). Hôm nay bản Đợt 0: `up:68,24` 9149 / 9178 / 9164 … `up:466,24` 7224 / 7266 / 7212; `stall` 10224 / 10261 / 10230; `nav-commit` 3/3. Log: `%TEMP%\g164a-{old,new}-{0..3}`.

Đợt 0: luồng app khóa suốt ~10,3 s của body, mọi input xếp hàng và chỉ được vẽ sau khi tải xong (`lat` = thời gian còn lại của lần tải); đóng tab không hủy được lần tải (vẫn `nav-commit`). Không đạt cả 3 ngưỡng, đúng kỳ vọng baseline.

**B. UI và Browser khi tải thật** (`fb-measure.ps1 -Dir $Exe -Runs 3 [-Seconds 60] -Url <url>`; đạt khi mọi `RUN` có `stall_max=0` và `probe_max` ≤ 50):

| Trang | Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|---|
| `slowbody.html?ms=10000` (30 s) | `stall_max` | 10317 | 10311 | 10323 | **10317** | 232 | 280 | 0 | **232** |
| | `probe_max` | 437 | 49 | 20 | **49** | 361 | 374 | 344 | **361** |
| `wiki-slow?ms=5000` (60 s) | `stall_max` | 17057 | 17033 | 16558 | **17033** | 293 | 0 | 0 | **0** |
| | `probe_max` | 20 | 28 | 18 | **20** | 388 | 18 | 25 | **25** |
| `https://en.wikipedia.org/wiki/Web_browser` (60 s, mạng thật, đo 23/12 19:38–19:39) | `stall_max` | 9119 | 9179 | 9077 | **9119** | 62 | 0 | 328 | **62** |
| | `probe_max` | 17 | 17 | 18 | **17** | 138 | 17 | 406 | **138** |

Đợt 1 (24/12, Wikipedia qua mạng thật): **không đạt** theo câu chữ cổng ("mọi dòng `RUN` có `stall_max=0` và `probe_max` ≤ 50"): 6/9 lần có `stall_max` ≠ 0 hoặc `probe_max` > 50 (3 lần đạt: lần 2 và 3 của wiki-slow, lần 2 của Wikipedia). Theo median: `stall_max` chỉ đạt ở wiki-slow; `probe_max` chỉ đạt ở wiki-slow. Stall còn lại nhỏ (62–328 ms, so với 9–17 s ở Đợt 0) và nằm sát `nav-start` cạnh dòng `renderer-ready rid=2` (nghi `CreateProcessW` của spare, hàng "CreateProcessW làm mark stall" ở bảng rủi ro PLAN; chưa thử cách lùi nào, không sửa code). Hôm nay bản Đợt 0 (xen kẽ): slowbody `stall_max` 10300 / 10571 / 10402, `probe_max` 513 / 526 / 437; wiki-slow 16894 / 15332 / 15176 và 391 / 368 / 441; Wikipedia 8923 / 8985 / 8801 và 125 / 390 / 454, nên `probe_max` ≤ 50 cũng không đạt ở bản cũ hôm nay (máy nhiễu). `fp` (Đợt 1 / Đợt 0 hôm nay): slowbody 10282 / 10288 / 10286 vs 10247 / 10264 / 10249; wiki-slow 6627 / 6533 / 6521 vs 6482 / 6441 / 6478; Wikipedia 2944 / 3025 / 2945 vs 2963 / 3006 / 2914. Log: `%TEMP%\fbm-{sb,ws,wp}-{old,new}-{0..3}` (lần 0 warm-up). Một lượt đầu tôi chạy hỏng vì vòng đo tắt slowserver giữa lượt; đã loại, đo lại.

Đợt 0 (`fp` đi kèm: slowbody 10246/10254/10253; wiki-slow 7041/6909/6792; Wikipedia 3030/3076/3039). `probe_max` 437 ở lần chạy đầu của lượt slowbody (một lần, chưa rõ nguyên nhân; các lần còn lại của cổng 164B ≤ 49). Một lượt Wikipedia khác (19:11, `stall_max` 9798/9845/9963) bị loại vì chạy khi không giữ khóa.

**C. `longscript.html`** (renderer treo; Đợt 0 treo cả trình duyệt, chạy kèm `tests\pages\ws-watch.ps1 -Exe $Exe -Seconds 25 -CapMB 2048` trong một job để ngắt ở 2 GB):
```powershell
Run-Gate gate164c "--scale=100 http://127.0.0.1:18765/counter.html" "wait:3000;click:268,24;wait:500;char:http://127.0.0.1:18765/longscript.html;key:13;wait:4000;click:68,24;wait:300;click:300,62;char:abc;wait:300;procs;click:466,24;wait:1000;procs"
```
- Thấy: `lat up:68,24`, `lat char:abc`, `lat up:466,24`; hai dòng `procs n=`; không `mark stall` của luồng Browser sau `nav-start … longscript`.
- Ngưỡng: ba `lat` < 100; `procs` lần 2 = lần 1 − 1.

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| `lat up:68,24` | none | none | none | **none** (không có khung nào) | 33 | 35 | 35 | **35** |
| `lat char:abc` | none | none | none | **none** | 32 | 34 | 35 | **34** |
| `lat up:466,24` | none | none | none | **none** | 34 | 36 | 34 | **34** |
| `procs` lần 1 → lần 2 | 1 → 1 | 1 → 1 | 1 → 1 | 1 → 1 | 4 → 3 | 4 → 3 | 4 → 3 | **4 → 3** |
| `mark stall` Browser sau `nav-start … longscript` | | | | | 0 | 0 | 0 | **0/3** |
| Working set cao nhất trong 22 s (`ws-watch`, cap 2048) | không ghi | 1329 MB | 1348 MB | ~1,3 GB (không chạm 2 GB) | 166 | 165 | 162 | **165 MB** |

Đợt 1: **đạt**. Đóng tab giết renderer treo (4 → 3 tiến trình); renderer treo không tăng RAM (165 MB, `while(true){}` không cấp phát). Hôm nay bản Đợt 0: `lat` none ở cả 3 lần, `procs` 1 → 1, working set cao nhất 1259 / 1365 / 1236 MB, không chạm cap. Log: `%TEMP%\g164c-{old,new}-{0..3}`.

Đợt 0: luồng app kẹt trong `while(true){}` (sau 2 s), không còn khung nào; không có dòng `mark stall` nào trong log tới lúc Kill. Lần 2 và 3 chạy lại vì lượt đầu của chúng hỏng do slowserver bị tắt giữa lượt (trang "Không kết nối được tới máy chủ"); lần 1 không ghi working set (chỉ 2 lần sau).

### Cổng 165: trang cũ hiển thị và cuộn được tới `nav-commit`; Esc hủy (trang cũ nguyên vẹn)

**A, Stop**:
```powershell
Run-Gate gate165a "--scale=100 http://127.0.0.1:18765/counter.html" "wait:3000;click:400,300;click:300,62;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;click:400,300;dump:pend;key:27;wait:10000;click:400,300;dump:stop"
```
- Thấy: `dumped pend title=[count=2…]`; `mark nav-cancel` cùng `nav=` với `nav-start … slowbody`, sau `sent key:27`; không `nav-commit … slowbody`; không `nav-start` nào sau `sent key:27`; `dumped stop title=[count=3…]`; `slow.log` có `GET /slowbody.html?ms=10000` và đúng 1 `GET /counter.html`.
- Ngưỡng: các điều kiện trên đều đúng.

| Số đo | Đợt 0 | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|
| A | **N/A Đợt 0** | đạt | đạt | đạt | **3/3** |

Đợt 1: **đạt** 3/3. Mỗi lần: `dumped pend title=[count=2…]`; `nav-cancel nav=2` (cùng `nav=` với `nav-start … slowbody`) sau `sent key:27`; 0 `nav-commit … slowbody`; 0 `nav-start` sau Esc; `dumped stop title=[count=3…]`; `slow.log` đúng 1 `GET /counter.html` và 1 `GET /slowbody.html?ms=10000`. Log: `%TEMP%\g165a-new-{0..3}`.

N/A Đợt 0: bản cũ không có `nav-cancel`/Esc-hủy. Hơn nữa kịch bản này không chạy tới `slowbody` trên Đợt 0: sau lần bấm trang, bấm ô địa chỉ (300,62) vô hiệu, `char` không vào ô, không có `GET /slowbody.html` (2 lần thử). Đợt 1 phải thấy `GET /slowbody.html`, nếu không là hiện tượng chrome-sau-viewport còn tồn tại.

**B, cuộn khi pending** (ô địa chỉ bấm trước, không bấm trang nên chạy được ở Đợt 0):
```powershell
Run-Gate gate165b "--scale=100 http://127.0.0.1:18765/pushstate.html" "wait:3000;click:300,62;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;key:34;wait:500;wheel:-120;wait:12000"
```
- Thấy: giữa `nav-start … slowbody` và `nav-commit … slowbody` có ≥ 2 dòng `ferbrowser: scroll y=`, dòng sau = dòng trước + 72; `lat key:34` và `lat wheel:-120`.
- Ngưỡng: ≥ 2 dòng cuộn trước commit, mỗi lần +72; hai `lat` < 100. Nếu 1.5 chuyển renderer sang log riêng: `at` của `input-frame` đầu sau `sent key:34` < `at` của `nav-commit … slowbody`.

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| `lat key:34` | 9307 | 9275 | 9295 | **9295** | 32 | 33 | 34 | **33** |
| `lat wheel:-120` | 8794 | 8762 | 8793 | **8793** | 64 | 65 | 33 | **64** |
| dòng `scroll y=` trước `nav-commit` | 0 | 0 | 0 | 0 | 2 | 2 | 2 | **2** |
| `scroll y=` | 665 → 737 (+72, sau commit) | 665 → 737 | 665 → 737 | | 665 → 737 (+72, trước commit) | 665 → 737 | 665 → 737 | |

Đợt 1: **đạt** (≥ 2 dòng cuộn trước `nav-commit`, +72, hai `lat` < 100). Hôm nay bản Đợt 0: `key:34` 9290 / 9251 / 9274, `wheel` 8777 / 8735 / 8770, 0 dòng cuộn trước commit. Log: `%TEMP%\g165b-{old,new}-{0..3}`.

Đợt 0: PageDown và wheel xếp hàng tới sau `nav-commit` (giữa `nav-start` 1798030103332 và `nav-commit` 1798030113496 không có dòng cuộn), tức trang cũ **không** cuộn được lúc pending; wheel −120 = +72 px đúng.

### Cổng 166: Back/Forward khôi phục cuộn lệch ≤ 1 px; `pushState` rồi Back nhận `popstate`, không request mạng

**A, same-document**:
```powershell
Run-Gate gate166a "--scale=100 http://127.0.0.1:18765/pushstate.html" "wait:3000;click:400,300;wait:300;dump:p1;click:24,62;wait:500;dump:p2;click:60,62;wait:500;dump:p3"
```
- Thấy: `dumped p1 title=[pushed=1…]`; `dumped p2 title=[pop state=null url=http://127.0.0.1:18765/pushstate.html…]`; `dumped p3 title=[pop state={"k":1} url=http://127.0.0.1:18765/pushstate.html?step=1…]`; `slow.log` đúng 1 `GET /pushstate.html`; `run.log` đúng 1 `mark nav-start`.
- Ngưỡng: tiêu đề p1/p2/p3 đúng như trên; 1 request, 1 `nav-start`.

**B, khác document, cả Back và Forward**:
```powershell
Run-Gate gate166b "--scale=100 http://127.0.0.1:18765/pushstate.html" "wait:3000;key:34;key:34;wait:500;click:300,62;char:http://127.0.0.1:18765/pushstate.html?b=1;key:13;wait:2000;key:34;key:34;key:34;wait:500;click:24,62;wait:2000;click:60,62;wait:2000"
```
- Thấy: đúng 4 dòng `mark nav-start` (#1 tải đầu, #2 `?b=1`, #3 Back, #4 Forward). N1 = `scroll y=` cuối cùng trước #2, N2 = `scroll y=` cuối cùng trước #3; `ferbrowser[r…]: mark restore` có `nav=` của #3 là `want=N1 got=M1`, của #4 là `want=N2 got=M2`.
- Ngưỡng: |N1 − M1| ≤ 1 và |N2 − M2| ≤ 1.

| Số đo | Đợt 0 | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|
| A: p2, p3, `GET`, `nav-start` | **N/A Đợt 0** | đúng, 1, 1 | đúng, 1, 1 | đúng, 1, 1 | **3/3** |
| B: \|N1−M1\|, \|N2−M2\| | **N/A Đợt 0** | 0, 0 | 0, 0 | 0, 0 | **0, 0** |

Đợt 1: **đạt** cả A và B. A: p1 `pushed=1`, p2 `pop state=null url=…/pushstate.html`, p3 `pop state={"k":1} url=…?step=1`, 1 `GET /pushstate.html`, 1 `nav-start`. B: đúng 4 `nav-start`; N1 = 1330, `mark restore nav=3 want=1330 got=1330`; N2 = 1995, `mark restore nav=4 want=1995 got=1995`. Mỗi `nav` có 2 dòng `restore` (cả hai khớp); ở một lần chạy, dòng `restore` bị xen vào dòng khác (`nav=fb: frame_ms=3`), do hai luồng cùng ghi stdout. Log: `%TEMP%\g166{a,b}-new-{0..3}`.

N/A Đợt 0: Back (24,62) không phản hồi trong `--bg` (đã ghi ở hàng pushstate), thử lại 23/12 19:47: p1 = p2 = p3 = `pushed=1`, không `nav-start` mới. Bản cũ cũng không có `mark restore`. Cả A và B bấm chrome sau khi bấm trang / gõ phím, nên Đợt 1 phải đạt ngay ở p2.

### Cổng 167: crash chỉ hỏng tab đó; Tải lại cho renderer mới; 5 lần thì ngừng (`crash.html?auto`, `counter.html`)

```powershell
Run-Gate gate167 "--scale=100 --theme=light --debug-crash http://127.0.0.1:18765/counter.html" "wait:3000;click:400,300;click:400,300;click:400,300;click:268,24;wait:1000;char:http://127.0.0.1:18765/crash.html?auto;key:13;wait:3000;dump:sad1;click:68,24;wait:500;click:400,300;wait:300;dump:c4;click:308,24;wait:300;click:100,202;wait:3000;click:100,202;wait:3000;click:100,202;wait:3000;click:100,202;wait:3000;dump:sad5;click:100,202;wait:1000"
$b = [Drawing.Bitmap]::FromFile("$env:TEMP\gate167\sad1.png"); $b.GetPixel(50,188); $b.Dispose()   # (179,74,31); sad5.png: (213,218,225)
```
- Thấy: 5 dòng `renderer-exit … code=101 tab=1 count=1…5`, `rid` khác nhau (cho phép ≤ 1 dòng `code=-1`), không `tab=0`; sau mỗi `sent down:100,202` (trừ lần cuối) có `mark nav-start … crash.html?auto`; sau lần cuối có `crash-limit tab=1` và không còn `nav-start`; `dumped c4 title=[count=4…]`.
- Ngưỡng: các điều kiện trên; điểm (50,188) của `sad1.png` = (179,74,31), của `sad5.png` = (213,218,225). Cần `-Lad` nếu có `--persist` (không có ở lệnh này).

| Số đo | Đợt 0 | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|
| `renderer-exit` / `crash-limit` / pixel | **N/A Đợt 0** | 5 × code=101, limit, (179,74,31) / (213,218,225) | như l1 | như l1 | **3/3** |

Đợt 1: **đạt** 3/3. 5 dòng `renderer-exit code=101 tab=1 count=1…5` với `rid` 3…7, 0 `code=-1`, 0 `tab=0`; sau mỗi `sent down:100,202` trừ lần cuối có `nav-start … crash.html?auto`; `crash-limit tab=1` sau lần 5 và không còn `nav-start`; `dumped c4 title=[count=4…]`; điểm (50,188): `sad1.png` = (179,74,31), `sad5.png` = (213,218,225). Log: `%TEMP%\g167-new-{0..3}`.

N/A Đợt 0: không có renderer riêng, không có `renderer-exit`/`crash-limit`/sad-tab. `--debug-crash` ở bản cũ làm cả trình duyệt thoát mã 101 (hàng crash ở bảng 5 trang). Lượt thử 23/12 19:47 không tới được `crash.html` (chrome vô hiệu sau lần bấm trang), `dumped sad1 title=[count=1…]`.

### Cổng 168: cookie còn sau khởi động lại

**Cục bộ (chấm cổng)**, mỗi lần xóa `$L = $env:TEMP\gate168`, tạo `$L\FerBrowser` (Đợt 0 không tự tạo, K31):
```powershell
$L = "$env:TEMP\gate168"; Remove-Item -Recurse -Force $L -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force "$L\FerBrowser" | Out-Null
Run-Gate gate168a "--scale=100 --persist http://127.0.0.1:18765/cookie" "wait:3000;close" -Lad $L
Get-Content "$L\FerBrowser\Default\cookies.txt"
Run-Gate gate168b "--scale=100 --persist http://127.0.0.1:18765/echo-cookie" "wait:3000;dump:g;close" -Lad $L
```
- Thấy: lượt 1 `closed exit=True` và `cookies.txt` có `fbtest`; lượt 2 `run.log` có `profile dir=… cookies=1`, `dumped g title=[cookie=[fbtest=1]…]`, `slow.log` có `GET /echo-cookie cookie=[fbtest=1]` và chỉ 1 `GET /cookie` từ T0 lượt 1.
- Bị Kill: lượt 1 thay `close` bằng `wait:1500` (drive-bg Kill ở `finally`), lưu theo `jar_due` 1 s; còn lại như trên.
- Ngưỡng (PLAN :168): cookie còn sau khởi động lại ở cả `close` và Kill.

**httpbin (đúng câu chữ của cổng, mạng thật)**:
```powershell
$L = "$env:TEMP\gate168h"; Remove-Item -Recurse -Force $L -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force "$L\FerBrowser" | Out-Null
Run-Gate gate168ha "--scale=100 --persist https://httpbin.org/cookies/set?fbtest=1" "wait:6000;close" -Lad $L
Run-Gate gate168hb "--scale=100 --persist https://httpbin.org/cookies" "wait:6000;dump:h;close" -Lad $L
Select-String fbtest "$env:TEMP\gate168hb\cur.bmp.html"
```
- Thấy: `cookies.txt` có dòng `httpbin.org` với `fbtest`; `$W\cur.bmp.html` của lượt 2 có `fbtest`.

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| cục bộ: `cookies.txt` có `fbtest` | không | không | không | **0/3** | có | có | có | **3/3** |
| cục bộ: `dumped g` | `cookie=[]` | `cookie=[]` | `cookie=[]` | 0/3 | `cookie=[fbtest=1]` | như l1 | như l1 | **3/3** |
| cục bộ: `run.log` `profile dir=… cookies=1` | không có dòng | | | 0/3 | có | có | có | **3/3** |
| cục bộ: `closed exit=True ms=` | 63 | 64 | 80 | 64 | 82 | 66 | 63 | 66 |
| httpbin: `cur.bmp.html` có `fbtest` (Đợt 0: 23/12 19:44:44–19:46:01) | không (`{"cookies": {}}`) | không | không | **0/3** | có | có | có | **3/3** |
| bị Kill (cục bộ): `cookies.txt` + `cookie=[fbtest=1]` | chưa đo (không có `cookies.txt` nào) | | | | có | có | có | **3/3** |

Đợt 1 (24/12; httpbin có mạng và trả lời): **đạt** ở `close`, Kill và httpbin, mỗi cái 3/3 sau warm-up (4/4 kể cả warm-up). `slow.log`: mỗi vòng đúng 1 `GET /cookie`, rồi `GET /echo-cookie cookie=[fbtest=1]`. `cookies.txt` cục bộ: `fbtest\t1\t127.0.0.1\t/\t1\t0\t<hết hạn 24 h>`; httpbin: `fbtest\t1\thttpbin.org\t/\t1\t1\t0` (cookie phiên). Hôm nay bản Đợt 0 chạy lại: 0/4 ở cả ba (`cookies.txt` rỗng, `cookie=[]`, không có `profile dir`). Log: `%TEMP%\g168{a,b}{local,kill}-*`, `%TEMP%\g168h{a,b}-*`. | | |

Đợt 0: `--persist` + `-Lad` chỉ ghi `FerBrowser\state.txt`, không có `Default\cookies.txt`; cookie không sang lượt sau. `close` (WM_CLOSE) chạy được ở Đợt 0, exit sạch ≤ 80 ms.

### Cổng 169: example.com tới khung đầu ≤ baseline + 100 ms, có spare sẵn

```powershell
powershell -File shell-windows\scripts\fb-measure.ps1 -Dir "$env:TEMP\fb-base0" -Url https://example.com/ -Runs 3        # rồi -Dir "$PWD\shell-windows\target"; lặp ngược (mới trước)
Run-Gate gate169 "--scale=100 --nav-delay=2000 https://example.com/" "wait:8000;procs"                                   # spare, chỉ Đợt 1
```
- Thấy: dòng `SUMMARY … fp_med=` (`fp` = `first-paint` − `nav-start`); spare: `mark renderer-ready … rid=R` đầu tiên có `at` < `at` của `nav-start … example.com`, có `ferbrowser[rR]: mark load … nav=<nav của example.com>`, `procs n=3`.
- Ngưỡng: `fp_med` Đợt 1 ≤ `fp_med` Đợt 0 + 100, ở cả hai lượt (xuôi và ngược).

| Số đo | Đợt 0 l1 | l2 | l3 | median | Đợt 1 l1 | l2 | l3 | median |
|---|---|---|---|---|---|---|---|---|
| `fp` lượt A (Đợt 0: 23/12 18:55; Đợt 1: 24/12, cũ trước mới sau) | 966 | 967 | 950 | **966** | 969 | 971 | 976 | **971** |
| `fp` lượt B (Đợt 0: 23/12 19:38; Đợt 1: 24/12, mới trước cũ sau) | 937 | 958 | 1005 | **958** | 969 | 957 | 1002 | **969** |
| `fp` Đợt 0 chạy lại cùng ngày, lượt A / lượt B | | | | | 946 / 927 / 915 | | | **927** |
| | | | | | 950 / 928 / 941 | | | **941** |
| `fcp` A / B (median) | 968 / 963 | | | | | | | |
| `load` A / B (median) | 1342 / 1059 | | | | | | | |
| `stall_max` A / B | 1432 / 1179 | | | | | | | |
| `probe_max` A / B | 387 / 28 | | | | | | | |
| spare: `renderer-ready` trước `nav-start`, `procs n=3` | **N/A Đợt 0** | | | | có, 3 | có, 3 | có, 3 | **3/3** |

Đợt 1: **đạt**. So cùng ngày: lượt A `fp_med` 971 ≤ 927 + 100 = 1027 (chênh +44); lượt B 969 ≤ 941 + 100 = 1041 (+28). Cũng đạt nếu so với baseline 23/12 (966/958 + 100). Spare (`g169-1..3`): `renderer-ready rid=1` đến ~1,9 s **trước** `nav-start … example.com`, có `ferbrowser[r1]: mark load nav=1`, `procs n=3` (cả 4 lần kể cả warm-up). `renderer-ready ms=` 83–103 (< 500, ngưỡng PLAN). Log: `%TEMP%\fbm-ex{A,B}-{old,new}-{0..3}`, `%TEMP%\g169-{0..3}`. Lưu ý: `stall_max` của bản mới ở `fb-measure` vẫn có lúc 234–359 ms (3/8 lần), trùng mẫu hình stall ở 164B; `probe_max` 328–487 ở cả bản cũ lẫn mới hôm nay. | | |

Baseline bắt buộc: `fp_med` = **966** (lượt A) và **958** (lượt B), gộp 6 lần: 937, 950, 958, 966, 967, 1005 → median **962 ms**, nên ngưỡng Đợt 1 ≈ 1062 ms theo cách gộp, hoặc A + 100 = 1066 / B + 100 = 1058 theo từng lượt. Lượt A có `probe_max` 387 ms (lần chạy đầu của lượt; chưa rõ nguyên nhân, cùng kiểu với 164B slowbody). Lượt thứ ba (19:11, 1009/1029/1066) bị loại vì chạy khi không giữ khóa. N/A spare: Đợt 0 một tiến trình, không có `renderer-ready`.

### Phát hiện Đợt 0 (cho Tech Lead)

- Trong `--bg` ở bản Đợt 0, mọi lần bấm chrome **sau một lần bấm vào viewport** (tab, "+", ô địa chỉ, Back) không có tác dụng; bấm chrome trước, hoặc chỉ gõ phím/wheel thì chạy. Trùng triệu chứng "Back không nhận chuột" của hàng pushstate. Ảnh hưởng 163, 165A, 166, 167 (cả bốn bấm trang trước khi bấm chrome). Chưa tìm nguyên nhân (không đụng `src/`).
- `lat` trên input chrome bình thường ≈ 36 ms (nhịp khung UI) ở Đợt 0; ngưỡng 50 ms của 163 chỉ chừa ~14 ms.
