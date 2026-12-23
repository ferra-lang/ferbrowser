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

(điền ở commit 0.4)