# tests/pages — trang thử Đợt 0

Server cục bộ (`slowserver.fer`, task 0.3) chạy từ gốc repo: `tests\pages\slowserver.exe` (cổng 18765). Các lệnh dưới đây chạy ẩn (`--bg`, PostMessage), không lấy focus.

Lệnh mẫu: `powershell -File shell-windows\scripts\drive-bg.ps1 -Work <tmp> -Exe shell-windows\target -Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:400,300;dump:x"`

## Đồng hồ (`unix_now_millis`)

Đo 23/12/2026, máy NITRO V15 lúc rảnh, probe `clock.fer` quay 1,5 s, 5 lần: `d1` (bước 1 ms) 1129–1216, `d2_9` 142–185, `d10plus` = 0, bước lớn nhất 2–3 ms. Bước < 10 ms nên không cần median bắt buộc; script đo vẫn lấy median n = 5.

## 5 trang

| Trang | URL | Bước drive-bg | Kỳ vọng Đợt 0 (đo thật 23/12/2026) | Kỳ vọng Đợt 1 |
|---|---|---|---|---|
| counter | `/counter.html` | `wait:3000;click:400,300` ×3 `;dump:c3` | Click 3 lần: title `count=3` (đạt). Chuyển tab rồi quay lại: chưa kiểm. **Lưu ý engine:** nút `width:100%` không nhận click (hit-test trượt), nên trang dùng `width:90%` | Vẫn `count=3`, không có `nav-start` mới |
| pushstate | `/pushstate.html` | `wait:3000;click:400,300;dump:p1` | Click: title `pushed=1` (đạt). Back: **chưa kiểm được**, trong `--bg` nút Back (24,62) không nhận chuột (xuống chuột không đặt `press_ui`, thả ra `id=0`; nút địa chỉ (300,62) vẫn nhận). Chưa kết luận pushState có tạo entry hay không | Back: title `pop state=null url=http://127.0.0.1:18765/pushstate.html`, slowserver không có request mới |
| longscript | `/longscript.html` | `wait:40000` | Luồng app khóa: `mark stall ms=60363`, rồi engine tự cắt: `console: Uncaught in timer: RangeError: Script step limit exceeded`. Trong lúc quay RAM tăng tới ~6,7 GB working set; một lần chạy khác kết thúc bằng `out of memory` trong `run.err` | Chỉ renderer tab đó treo. Đổi tab, gõ địa chỉ vẫn < 100 ms. Đóng tab giết renderer |
| crash (`?auto`, `--debug-crash`) | `/crash.html?auto` | `--debug-crash`, `wait:5000` | Cả trình duyệt thoát mã 101 sau 0,94 s, `run.err`: `ferbrowser: debug crash`. Bấm nút Crash cũng vậy. Không có cờ: `console: __fbCrash`, tiến trình còn sống | Tab đó hiện "Tab này đã gặp sự cố", tab khác vẫn chạy, Tải lại có renderer mới |
| slowbody (`?ms=3000`) | `/slowbody.html?ms=3000` | `wait:6000` | Luồng app khóa tới khi body về hết: `stall ms=3368`, `nav-commit` sau `nav-start` 3240 ms | Trang cũ hiển thị và cuộn được tới `nav-commit`; Esc hủy |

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