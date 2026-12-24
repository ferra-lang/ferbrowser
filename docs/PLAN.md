# FerBrowser: kế hoạch thi công tổng (đợt 0–5 và đợt F)

Viết 22–23/12/2026 theo `docs/REWRITE.md` ở commit `aade22d`, đối chiếu Ladybird 9e2ad18 và Servo 1c540ca. Giờ tính cho 1 người đã quen code.

| Đợt | Nội dung | Giờ | Đường găng |
|---|---|---|---|
| 0 | Đo baseline | 15 | — |
| 1 | Tách process, IPC, điều hướng pending, session history | 136 | 82 (cả đợt 0+1) |
| 2 | Tải streaming, event loop theo spec | 167 | 68 |
| 3 | Compositor, cuộn bất đồng bộ, style/layout incremental | 273 | 102 |
| 4 | Network service, cookie chung, cache, download, localStorage, quyền | 127 | 52 |
| 5 | bfcache, cô lập theo site, devtools | 149 (119 lõi + 30 tùy chọn) | 52 |
| F | Sửa ngôn ngữ Ferra cần cho các đợt trên | 104 (79 lõi + 25 tùy chọn) | — |
| J | Engine JS: mảng đặc, bảng băm thuộc tính, bytecode VM, async thật (chạy song song đợt 2–5) | 308 | 216 |
| **Tổng** | | **1279** (lõi ≈ 1224) | |

Mỗi đợt theo cùng khung: mục tiêu, hiện trạng code, task (phụ thuộc, giờ, file, thiết kế, bước, tham chiếu, test, xong khi, rủi ro), đường găng, cổng, rủi ro, sửa REWRITE.md. Các mục "Sửa REWRITE.md" ở cuối mỗi đợt chưa áp vào file.


---

# Kế hoạch thi công Đợt 0 (đo baseline) và Đợt 1 (tách tiến trình, IPC, điều hướng pending, session history)

- Repo: `C:\Users\Nitro V 15\Desktop\Source\ferra-lang\ferbrowser`, main = `aade22d` (kiểm bằng `git rev-parse --short HEAD`). Khi lập kế hoạch không sửa code, không build trong repo. Mọi thử nghiệm chạy trong `%TEMP%\fbprobe01`, ngoài repo.
- Spec: `docs/REWRITE.md` phần (c) dòng 146-169 và phần (d) dòng 353-524. Đã đọc lại nguyên văn.
- Viết tắt: `main.fer`, `win32.fer`, `persist.fer`, `pages.fer`, `pagedata.fer`, `theme.fer` là `shell-windows/src/…`. `webhost.fer`, `webdom.fer`, `jsbuiltin3.fer`, `net.fer`, `js.fer`, `jshost.fer`, `paint.fer`, `bytes.fer` là `src/…`. `SPEC` là `ferra-lang/ferra/docs/SPEC.md`. `LB:` là `browser-refs/ladybird/`, `SV:` là `browser-refs/servo/components/`.
- Giờ tính cho 1 người đã quen code. **Đợt 0: 15 giờ. Đợt 1: 136 giờ. Tổng: 151 giờ.**

## Đã kiểm thật trên máy này

| # | Kiểm gì | Kết quả | Hệ quả cho kế hoạch |
|---|---|---|---|
| K1 | `ferra --version`, `ferra --help` | `ferra 4.11.0`. Không có cờ release. Build Windows: `ferra build <file.fer> --target windows-x86_64` ra `<stem>.exe` cạnh file nguồn | "bản release" ở REWRITE:148 không có; đo bằng bản build thường |
| K2 | `Vec<Box<Tab>>` (project tạm) | Lỗi: "type Box<Tab> is not supported in codegen v0.1 (Phase 5a supports Box<i32> and Box<bool> only)" | Không dùng được |
| K3 | `Vec<Tab>` với `Tab` là struct | Lỗi: "Phase 7 supports Vec<i32>, Vec<bool> and Vec<String> only; v1.1 adds Vec<f64>/Vec<f32>; v4.11 adds Vec<(String, V)> ..." | Tab và tiến trình dùng cột song song, giống `Shell.tab_url` |
| K4 | `ferra test` trên Windows (project tạm `tproj`) | 3 test pass, in `test tproj::ipc::ipc_u32_roundtrip ... ok`. Exit 0 khi xanh, 1 khi đỏ. Test khai báo bằng `#[test]` (mẫu `persist.fer:148-149`) | Test ipc/history/session chạy ngay trên máy này. SPEC:794-797 ("Linux x86-64 only") đã cũ |
| K5 | Project nhiều module | `mod chrome; mod host;` trong main.fer. host.fer đọc/ghi field của `chrome::Shell` (field không cần `pub`), dùng `chrome::CHROME_K`, `std::thread::spawn(host::host_main, 41)`: chạy đúng | Tách `chrome.fer`, `host.fer`, `renderer.fer` được |
| K6 | Codec i32 little-endian trên `Vec<u8>` | Ghép thành i64 rồi trừ 2^32 thì đúng mọi biên. Ghép thẳng i32 cho ra 4294967295 thay vì −1 | Mẫu cho `ipc.fer` (1.1) |
| K7 | Bẫy cú pháp | Literal i32 `-2147483648` lỗi, viết `-2147483647 - 1`. Arm `match` có `continue` lỗi "`match` arms have different types", dùng biến cờ. `Vec<String>` không có `.clone()`, chép bằng vòng lặp (phần tử thì `.clone()` được) | Áp cho mọi task |
| K8 | HTTP server bằng `std::net` của Ferra trên Windows (`%TEMP%\fbprobe01\slowsrv\srv2.fer`) | `TcpListener::bind("127.0.0.1:18766")`, mỗi kết nối một `std::thread::spawn`. Chunked 6 phần × 500 ms: TTFB 1.5 ms, tổng 3.04 s. Request song song trả trong 1.1 ms. Không hiện hộp thoại firewall | slowserver viết bằng Ferra (0.3) |
| K9 | `std::fs::read_to_string` | Đọc fixture 423504 byte được. Thiếu file thì lỗi "cannot open file" | Server phục vụ fixture |
| K10 | Chuỗi, panic | `"Tiêu đề".len()` = 11 (tính byte). `panic!` thoát mã 101 | Độ dài chuỗi trên dây tính byte. Crash debug cho mã 101 |
| K11 | `CreatePipe` (P/Invoke từ PowerShell) | nSize = 1048576: ghi được đủ 1048576 byte rồi mới chặn. nSize 0 hoặc 4096: chặn ở khoảng 64 KiB | `ipc_pipe_pair` dùng nSize 1048576 |
| K12 | `PeekNamedPipe` | `TotalBytesAvail` tính cả phần `WriteFile` bên kia đang chặn | Đọc không chặn: Peek thấy đủ `len` byte (len tính cả 8 byte đầu, 1.1) rồi mới `ReadFile` |
| K13 | `CreateProcessW` với bInheritHandles = TRUE, flags 0, `STARTUPINFOW.cb` = 104 | Tiến trình con ghi chung stdout (run.log) với cha | Log renderer vào chung file (R3) |
| K14 | Subsystem PE | Exe do `ferra build` sinh và `ferbrowser.exe` đã cài đều là console (3), khớp `shell-windows/README.md:149-150` | Spawn renderer phải có `CREATE_NO_WINDOW` (0x08000000), không thì mỗi renderer bật một cửa sổ console |
| K15 | Layout `STARTUPINFOW` x64 | cb@0, dwFlags@60, hStdInput@80, hStdOutput@88, hStdError@96, cỡ 104 | Dùng trong `proc.fer` |
| K16 | Magic shm `'FBSH'` | Little-endian = 0x48534246 = 1213416006 | `SHM_MAGIC` |
| K17 | Hàm trả tuple, gọi khác module (đọc code) | `main.fer:1596` `let (canvas0, page_h0) = ferbrowser::webhost::web_page_render_parts(...)` | `ipc_pipe_pair`, `shm_create` trả tuple, không cần struct |
| K18 | `web_page_from_html` có chạy script và `load` không (đọc code) | `webhost.fer:5888-5892` gọi `web_page_from_html_client` (5896-5918), hàm này gọi `web_run_page` ở 5903; `load` bắn ở 5740 | Trang nội bộ và trang lỗi cũng có mốc `load`. `nofire=1` chỉ là dự phòng |
| K19 | `web_pump` với budget > 0 (đọc code) | `webhost.fer:3905-3960`: timer sớm nhất quá deadline thì thoát (3952-3954); chưa tới hạn thì `std::thread::sleep` (3955-3959) | Renderer gọi `web_page_pump(&mut wp, 0)` mỗi vòng: chỉ chạy timer đã tới hạn, không ngủ trong pump |
| K20 | `win_call` nhận tối đa mấy đối số (đọc code) | `win32.fer:321-334`: tối đa 12 | `CreateProcessW` (10), `CreateFileMappingW` (6), `PeekNamedPipe` (6) gọi qua `win_call(f, &args)` |
| K21 | `GetProcAddress(kernel32, …)` (P/Invoke) và `WinApi` (đọc code) | Ra địa chỉ khác 0 cho `RtlMoveMemory`, `PeekNamedPipe`, `CreateJobObjectW`, `OpenFileMappingW`, `VirtualQuery`, `GetModuleFileNameW`. `WinApi` đã có `close_handle` (`win32.fer:783`), `write_file` (784), `wait_single` (788), `rtl_move_memory` (791; bootstrap bắt buộc có, 1161-1166). Không có ReadFile (`win_file_read` tự resolve ở 1583). Mỗi luồng tự gọi `win_bootstrap()` (`main.fer:4746`) | Dùng lại `api.write_file`, `api.wait_single`, `api.close_handle`, `api.rtl_move_memory`. Hàm còn thiếu resolve từ kernel32 bằng `win_k32_fn`. Không cần ntdll |
| K22 | `CreateProcessW(0, cmd, 0, 0, FALSE, CREATE_NO_WINDOW, 0, 0, si[104], pi[24])` rồi job (P/Invoke) | pid ở @16 đúng (PING.EXE); hProcess @0 dùng được. `SetInformationJobObject(job, 9, buf, 144)` = TRUE; với 140 thì lỗi 24 (ERROR_BAD_LENGTH). LimitFlags @16 = 0x2000: đóng handle job thì con thoát trong ≤ 500 ms (mã thoát 0). Gán job được dù PowerShell đã nằm trong job khác | Layout `PROCESS_INFORMATION` và job trong 1.4 đã đúng |
| K23 | Kế thừa stdout khi có `CREATE_NO_WINDOW` (cha chạy bằng `Start-Process -RedirectStandardOutput`, như `drive-bg.ps1:24`) | bInheritHandles = TRUE, không có `STARTF_USESTDHANDLES`: dòng của con **không** vào file log. Có `STARTF_USESTDHANDLES` (0x100 @60), hStdOutput @88 = `GetStdHandle(-11)`, hStdError @96 = `GetStdHandle(-12)`: dòng của con vào đúng file. Handle stdout của cha có cờ kế thừa = 1 | `proc_spawn_renderer` luôn đặt `STARTF_USESTDHANDLES` khi `GetStdHandle` trả giá trị khác 0 và −1 |
| K24 | Shared memory có tên giữa hai tiến trình (P/Invoke) | Cha: `CreateFileMappingW(-1, 0, PAGE_READWRITE 4, 0, 64 + 2·1048576, "Local\FerBrowser-<pid>-2")`, `MapViewOfFile(h, FILE_MAP_WRITE 2, 0, 0, 0)`, ghi magic/version/cap. Con (powershell khác): `OpenFileMappingW(FILE_MAP_READ 4, 0, cùng tên)` + map: đọc đúng magic 1213416006 và cap. Có hay không tiền tố `Local\` đều mở được. `VirtualQuery(addr, mbi, 48)` trả 48; BaseAddress @0 = địa chỉ view; RegionSize @24 = 2101248 (cỡ làm tròn lên trang 4 KiB) | Header shm và `shm_check` (1.3) dùng được như thiết kế |
| K25 | `std::env::args()` khi dòng lệnh là `"<exe có dấu cách>" --type=renderer --ipc-in=1234 … "--dump=C:\a b\c.bmp" …?q=a"b` (`%TEMP%\fbprobe01\args\args.fer`) | arg0 = đường dẫn exe không có ngoặc kép; các cờ tách đúng; cờ có dấu cách trong ngoặc kép giữ nguyên; dấu `"` lẻ trong URL bị nuốt (`a"b` thành `ab`, quy tắc MSVC) | Renderer đọc cờ bằng `std::env::args()`. URL không bao giờ đi qua dòng lệnh renderer (đi qua `Navigate`) |
| K26 | Mẹo asm của `win_words_addr` (`win32.fer:186-199`) áp cho `Vec<u8>`, `Vec<u32>`; tốc độ chép 512 KiB (`%TEMP%\fbprobe01\vaddr\vaddr.fer`, `vaddr8.fer`) | Mỗi phần tử `Vec<u8>` và `Vec<u32>` nằm trong một ô 8 byte (byte i ở `addr + 8·i`), nên không có vùng byte liền để `WriteFile`/`RtlMoveMemory` thẳng. `poke_u8` 524288 byte vào `Vec<i64>`: 0,8–1,2 ms. `peek_u8` + `push` 524288 byte vào `Vec<u8>`: 3,1–3,8 ms | `ipc_write_frame`/`ipc_try_read_frame` chép từng byte qua scratch `win_words` (≤ 5 ms cho khung 512 KiB). Renderer ghi pixel vào shm bằng `win_poke_u32` từng điểm |
| K27 | Tên trần giữa các module cùng package (project tạm `%TEMP%\fbprobe01\bare`) | main.fer có `mod chrome;` gọi `sh_new()`, dùng `CHROME_K`, kiểu `Shell` và literal `Shell { a: 5, v: v2 }` định nghĩa ở chrome.fer, không cần tiền tố: chạy đúng khi item là `pub`. Thiếu `pub`: lỗi "`bare::chrome::Shell` is private to module `chrome`; mark it `pub` to use it from another module". chrome.fer gọi ngược `pub fn` của main.fer cũng được. SPEC:501: hai module cùng package trùng tên trần thì lời gọi mơ hồ | Tách chrome.fer (1.6) chỉ là cắt-dán và thêm `pub`; chỗ gọi trong main.fer giữ nguyên. R2 (tên duy nhất) là bắt buộc |
| K28 | Hàm 12 tham số: 6 tham chiếu struct (`&mut`/`&`) + i32, `&str`, i32, i32, `&str`, i64 (`%TEMP%\fbprobe01\params\params.fer`, build Windows) | Chạy đúng. Gán scalar `a.n = …` qua tham số `&mut` một cấp giữ được. Push vào cột Vec qua `&mut` giữ được | Chữ ký `h_navigate(sh, hs, pt, x, hist, jar, t, raw, kind, target)` (10 tham số, 1.11) dùng được. Không cần gom tham số vào struct |
| K29 | Đọc ống sau khi bên ghi đã đóng (P/Invoke: `CreatePipe` nSize 1048576, `WriteFile` 2 × 12 byte, `CloseHandle` đầu ghi) | `PeekNamedPipe` vẫn TRUE, avail = 24; `ReadFile` đọc đủ 24 byte. Ống đã rỗng thì Peek trả FALSE, `GetLastError` = 109 (ERROR_BROKEN_PIPE) | Khung renderer ghi trước khi chết không mất. Kind −1 chỉ ra khi đã đọc hết. Thấy `proc_poll_exit ≠ -1` thì đọc nốt tới kind −1 rồi mới `h_proc_dead` (1.10, 1.15) |
| K30 | `curl.exe -si "https://httpbin.org/cookies/set?fbtest=1"` | `HTTP/1.1 302 Found`, `location: /cookies`, `set-cookie: fbtest=1; Secure; Path=/`. Không có Expires/Max-Age: cookie phiên, chỉ gửi qua https | Gate REWRITE:168 cần lưu cả cookie phiên: `cookies.txt` ghi bằng `net_jar_dump(jar, true, …)` (1.13, 1.14). `net_jar_serialize` bỏ cookie phiên (net.fer:3216) |
| K31 | `std::fs::create_dir_all` trên Windows (`%TEMP%\fbprobe01\cda\cda.fer`, `cda2.fer`, `cda3.fer`; nguồn `ferra/src/elf.rs:13942-13962`, bảng import PE `elf.rs:214-262` không có `CreateDirectory*`) | Luôn `Err("cannot create directory")`: đường dẫn lồng, một cấp hay tương đối đều vậy. `write` vào thư mục chưa có thì lỗi "cannot open file" | profile.fer tạo thư mục bằng `win32::win_mkdir` (`win32.fer:1569-1577`, `CreateDirectoryW` một cấp, chưa ai gọi). `main.fer:1789` đang hỏng lặng lẽ: `state.txt` lưu được chỉ vì `shell-windows/packaging/install.ps1:9-10` đã tạo `%LOCALAPPDATA%\FerBrowser`. `net.fer:3365` cũng vậy |
| K32 | `std::time::unix_now_millis()` trên Windows (`ferra/src/ir.rs:16206-16222`, `elf.rs:13852-13871`; probe `%TEMP%\fbprobe01\clock\clock.fer` quay 1,5 s) và `[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()` của PowerShell 5.1 | Cả hai đọc `GetSystemTimeAsFileTime`. Lúc đo: Ferra 1372 bước, 1245 bước 1 ms, lớn nhất 3 ms. PowerShell: bước 1 ms × 1248, 2 ms × 109, lớn nhất 18 ms (một lần) | Mốc `mark` và dòng `sent at=` của drive-bg so trực tiếp được. Độ phân giải theo nhịp ngắt hệ thống: có thể 15,6 ms khi không tiến trình nào xin timer 1 ms (chưa kiểm). Giữ median n = 5 |
| K33 | Hằng `pub const` qua package (`xlib::net::NET_X`, 2 package `%TEMP%\fbprobe01\xconst`), `&str == "abc"`; bản chạy được của `pf_parent`, `pf_session_encode`, `pf_session_decode` cùng history/persist tối thiểu (`%TEMP%\fbprobe01\sess`, `ferra test pf_`) | In `a=1000 b=1001 eq=true`. `ferra test pf_`: 3 passed (`pf_session_roundtrip`, `pf_session_bad_input`, `pf_parent_cases`). Tuple return, `if` biểu thức, `&mut *h` truyền tiếp, `f[0] == "t"` trên `Vec<String>` đều chạy | Host dùng `ferbrowser::net::NET_JAR_MAX` được. Code ở 1.14 chép thẳng được; chỉ đổi `bytes::` thành `ferbrowser::bytes::` và `bytes::net_split_char` thành `ferbrowser::net::net_split_char` |
| K34 | Đổi `$env:LOCALAPPDATA` trong phiên PowerShell 5.1 rồi `Start-Process cmd.exe "/c echo %LOCALAPPDATA%" -RedirectStandardOutput … -Wait` (`%TEMP%\fbprobe01\ladtest`) | Con in đúng thư mục tạm. Trả lại giá trị cũ ngay sau đó thì phiên về như trước. `$env:TEMP` của phiên ở dạng 8.3 (`C:\Users\NITROV~1\…`). `%LOCALAPPDATA%\FerBrowser\Default` hiện chưa có | `-Lad` của drive-bg (1.16) đổi chỗ profile mà không đụng `%LOCALAPPDATA%\FerBrowser` thật. `main.fer:1720` đọc biến này bằng `win_env_w` |

## Chưa kiểm (thử ở task ghi bên cạnh; đã có cách lùi)

| Điều chưa kiểm | Thử ở | Cách lùi |
|---|---|---|
| `win32::win_bootstrap()` chạy được trong harness `ferra test` | 1.2 | Test phần Win32 bằng selftest `--selftest-ipc` trong exe (1.5) |
| Thời gian biên dịch harness test của shell-windows (main.fer 5174 dòng) | 1.1 | Lọc theo tên `ferra test ipc_`. Vẫn chậm thì thử ipc.fer trong project tạm |
| Dòng log hai tiến trình xen giữa dòng | 1.5 | Renderer ghi file riêng `run-r<rid>.log` cạnh exe |
| Thời gian boot và bộ nhớ của một renderer | 1.5 | Điều kiện dừng ở cuối Đợt 1 |
| Renderer `println!` khi stdout của browser là console thật (chạy bằng double-click, không redirect) | 1.4 | Không đặt `STARTF_USESTDHANDLES` khi `GetStdHandle` trả 0/−1; renderer ghi vào console ẩn của chính nó |
| Engine: listener `click` trên `<button>` có chạy qua `web_page_click`; `location.href`, `textContent`, `JSON.stringify(e.state)` | 0.2 | Listener trên `document`; báo kết quả bằng `document.title` |
| `web_pump` có cắt `while(true)` của timer theo deadline không | 0.2 | Ghi đúng hành vi đo được vào cột kỳ vọng |
| Độ phân giải `std::time::unix_now_millis()` khi không tiến trình nào xin timer 1 ms (K32 đo lúc máy đang bận) | 0.1 | Bước nhảy ≥ 10 ms thì ghi vào README và luôn dùng median n = 5 |
| Thời gian ghi pixel vào shm bằng `win_poke_u32` từng điểm (ước theo K26: khoảng 2 ms/Mpx) | 1.5 (selftest in `px_ms=`) | > 8 ms/khung thì gói 2 px vào một i64 trong scratch `win_words` như `main.fer:2963-2966`, rồi một `RtlMoveMemory` |
| Gọi `js_json_stringify_value`, `js_json_parse_value` (`jsbuiltin3.fer:804`, `552`) và `web_dispatch_event` (`webdom.fer:977`) từ Ferra khi không có script nào đang chạy (1.12 dùng cách này) | 1.12 | Dựng chuỗi JS rồi chạy bằng `js_run` (`jshost.fer:35`): `var e = new Event('popstate'); e.state = JSON.parse(<state đã escape>); window.dispatchEvent(e)` |

## Quy tắc chung cho mọi task

- **R1. Không gán scalar qua field lồng.** Ferra ghi `a.b.x = v` vào bản sao nên mất giá trị (`webhost.fer:480-485` ghi rõ: cột Vec là handle heap nên push và gán phần tử qua đường lồng thì được). `net.fer:677-684` là mẫu đi qua `&mut` từng cấp một. Struct nằm trong struct khác chỉ chứa cột `Vec`. Scalar để ở struct ngoài cùng. Cần đổi scalar lồng thì gọi hàm nhận `&mut` cấp trong, như `web_host_set_string(&mut page.vm.host, 3, ...)` ở `webhost.fer:6278-6284`.
- **R2. Tên hàm duy nhất trong cả shell.** Hàm chuyển file giữ tên `sh_*`. Hàm mới: host `h_*`, renderer `r_*`, lịch sử `hist_*`, IPC `ipc_*`, shared memory `shm_*`, tiến trình `proc_*`, profile `pf_*`. `pages.fer` đã dùng `pg_*`.
- **R3. Log.** Mỗi dòng log là đúng một `println!`. Tiến trình browser in `ferbrowser: …` như cũ. Dòng mới viết trong renderer.fer in `ferbrowser[r<rid>]: …`. Hàm dùng chung chạy trong renderer (`sh_log_t`, `sh_print_console`, log `scroll` của `sh_scroll_to`) vẫn in `ferbrowser: …`. ponytail: hai tiến trình lẫn tiền tố ở các dòng đó. Nâng cấp: field `log_tag` trong `Shell`.
- **R4. Mốc đo.** Định dạng cố định: `ferbrowser: mark <tên> at=<unix ms> nav=<n> <thêm>` (renderer: `ferbrowser[r<rid>]: mark …`). Script đo chỉ đọc dòng `mark`. `sh_log_t` (`main.fer:388-396`) giữ nguyên cho log cũ.
- **R5. Đồng hồ.** Mốc dùng `std::time::unix_now_millis()` để so được giữa hai tiến trình và với script. Hẹn giờ dùng `tick` = `win32::win_call0(sh.api.get_tick_count64)` như `main.fer:4871`.
- **R6. Module con không gọi ngược main.fer.** Đây là quy ước cho dễ đọc, không phải giới hạn của Ferra (K27). Chiều gọi: main → host, renderer → chrome, ipc, ipcwin, proc, history, profile, pages, theme, persist, win32. Struct dựng trong module định nghĩa nó (hàm `*_new`).
- **R7. Ranh giới tin cậy.** Message từ renderer là dữ liệu không tin. Host kiểm theo cột "Browser kiểm" ở 1.1 trước khi dùng. Sai định dạng hoặc vượt giới hạn: kill renderer đó như crash, log `ferbrowser: ipc-bad rid= kind=`. Sai vai trò hoặc `nav_id` cũ (chạy đua bình thường, ví dụ khung tới từ proc vừa bị thay): bỏ qua, không kill.
- **R8. Không thêm thư viện.** Chỉ dùng std của Ferra, `win_call` và hàm sẵn có trong engine (`ferbrowser::bytes::byt_push_str` ở `bytes.fer:16`, `byt_to_string` ở `bytes.fer:49`).

## Chỗ đặt session history

- Ladybird giữ session history ở tiến trình UI để nó sống qua đổi hoặc crash tiến trình WebContent (`LB:Libraries/LibWebView/SessionHistory.h:25-26`). Hub chỉ giữ cookie, storage, quyền, font. Lịch sử duyệt web và bookmark thuộc UI (`LB:Documentation/ProcessArchitecture.md:54`). Servo để `JointSessionHistory` trong constellation (`SV:constellation/session_history.rs:19`).
- FerBrowser Đợt 1: tiến trình browser là `ferbrowser.exe` không có `--type`. Nó có luồng UI (`main()`, cửa sổ, blit) và luồng Browser (`host::host_main`, thay `sh_app_main`). `SessionHistory` là biến cục bộ `hist` của `host::host_main` trong luồng Browser, không lồng trong `BrowserHost` (R1). Luồng UI không đụng tới lịch sử.
- Renderer không giữ lịch sử. Nó chỉ báo lên `SameDocNav` và `HistoryGo`, rồi nhận xuống `Navigate` hoặc `TraverseSameDoc`.
- Cùng chỗ đó: cookie jar (biến cục bộ `jar` của `host_main`), lịch sử duyệt web và bookmark (`Shell.hl_*`, `Shell.bookmarks`), `session.txt`.
- Không để ở luồng UI vì luồng UI chỉ chạy vòng message và blit (`main.fer:4974-5160`); mọi trạng thái khác vốn ở luồng app. Hai luồng cùng tiến trình nên lịch sử vẫn sống khi renderer chết, đúng ý của LB.

---

## Đợt 0: Đo baseline

### Mục tiêu và phạm vi
- Thêm mốc log `nav-start`, `nav-commit`, `first-paint`, `first-contentful-paint`, `load`, `stall`, `input-frame`.
- Thêm 5 trang thử, server cục bộ `slowserver`, script đo `fb-measure.ps1`. Ra bảng baseline cho 4 trang mạng và 2 trang cục bộ.
- Không đổi hành vi tải trang. Chỉ thêm log, cờ dòng lệnh và một field trên `JsVm`.
- Ngoài phạm vi: tối ưu, đo bộ nhớ, đo trên máy khác.

### Hiện trạng code liên quan

| Chỗ | File:dòng (đã mở) | Đang làm gì |
|---|---|---|
| Log thời gian | `main.fer:388-396` `sh_log_t` | In `ferbrowser: t=<ms từ lúc chạy> <nhãn>` |
| Điều hướng | `main.fer:1824` `sh_navigate_inner` | Đồng bộ. 1833-1853 ba nhánh fer:// trả sớm; 1856 log; 1870 vẽ khung "Loading"; 1873 xóa trang; 1883-1888 `load_early`; 1957 `doc-css-done`; 1960 `tab_url = final_url`; 1976 khung đầu; 1978 ảnh; 1983 `load_scripts(PUMP_MS)`; 1992 status |
| Xuất khung | `main.fer:3109-3129` `sh_frame` | Lock SH_LOCK, `sh_compose`, ghi SH_FB_ADDR/W/H (3117-3120), tăng SH_SEQ (3121-3122), unlock 3123-3125 |
| Vòng luồng app | `main.fer:4834-4952` | Drain message (4838-4867), `tick` (4871), pump mỗi 100 ms với budget 5 ms (4899-4934), dirty thì `sh_frame` và in `frame_ms=` (4935-4944), Sleep(8) khi không có message (4949-4951) |
| Cờ dòng lệnh | `main.fer:4777-4811` | `--theme=`, `--persist`, `--dump=`, `--bg`, `--scale=125/150` (4798-4800), `--demo-downloads`. Cờ lạ thành URL (4807-4808) |
| Điều hướng đầu | `main.fer:4828` | `sh_navigate(start_url)` ngay khi khởi động |
| Persist khi test | `main.fer:4813` | `persist_on = want_persist \|\| (!bg && dump rỗng)` nên `--bg` không đụng state.txt |
| Sự kiện load | `webhost.fer:5737-5747` | `web_fire(&mut *vm, -2, "load", ...)` ở 5740, rồi `web_pump` ở 5747 |
| Console | `main.fer:1689` `sh_print_console`, gọi ở 2006, 2309, 4909 | In `ferbrowser: console: …` |
| JsVm | `js.fer:292` `console_buf`, khởi tạo 446, literal 557-558 | Field một cấp của VM |
| Script lái | `shell-windows/scripts/drive-bg.ps1` (41 dòng) | `-Exe` là thư mục chứa ferbrowser.exe. Chạy `--bg --dump=<Work>\cur.bmp <Url>` (Url nối thô, nên truyền cờ qua `-Url` được). Bước `click:x,y`, `char:`, `key:`, `wait:`, `dump:` |
| Script đo | `ferra-lang/fb-measure.ps1` (ngoài repo, 63 dòng) | Probe WM_NULL bằng `SendMessageTimeout`, `IsHungAppWindow`, resize, 12 lần wheel sau `first-paint`. Không có `--bg` nên đụng state.txt người dùng |
| Corpus | `docs/CORPUS.md:18-23` | example.com, Wikipedia Web_browser, HN, github.com |
| Test | `tests/` chỉ có `fixtures/` | Chưa có `tests/pages/` |

### Danh sách task

#### 0.1 Mốc log và cờ đo
- **Phụ thuộc:** không
- **Ước lượng:** 4 giờ
- **File:**
  - sửa `main.fer`: struct `Shell` (130-221) và literal trong `sh_shell_new` (258); hàm mới dưới `sh_log_t` (sau 396); `sh_navigate_inner` (sau 1853, sau 1961, trước 1992); `sh_frame` (sau 3125); `sh_handle_message` (đầu thân hàm, trước 4516); args trong `sh_app_main` (4777-4811), 4828, đầu vòng 4834, sau 4871.
  - sửa `persist.fer:64`: `fn ps_parse_num` thành `pub fn`.
  - sửa `js.fer` (292, 446, 557-558) và `webhost.fer` (sau 5740; hàm mới cạnh 6263).
- **Thiết kế:**
  ```ferra
  // Shell (main.fer:130-221), thêm. Khởi tạo trong sh_shell_new: 0 / false / String::from("").
  nav_seq: i32,          // tăng ở mỗi nav-start, in trong mọi mark
  fp_wait: bool,         // chờ khung đầu sau nav-commit
  fcp_wait: bool,        // chờ khung đầu có chữ hoặc ảnh
  last_iter: i64,        // unix ms ở đầu vòng app lần trước
  input_at: i64,         // unix ms lúc nhận input đầu tiên chưa có khung; 0 = không có
  nav_due: i64,          // tick hẹn điều hướng đầu (--nav-delay); 0 = không
  nav_due_url: String,
  debug_crash: bool,     // --debug-crash (dùng ở 0.2)

  fn sh_mark_at(sh: &Shell, label: &str, at: i64, extra: &str) {
      println!("ferbrowser: mark {} at={} nav={} {}", label, at, sh.nav_seq, extra);
  }
  fn sh_mark(sh: &Shell, label: &str, extra: &str) {
      sh_mark_at(sh, label, std::time::unix_now_millis(), extra);
  }
  // true khi display list có chữ (kind 1) hoặc ảnh (kind 2), paint.fer:19-35.
  fn sh_has_content(page: &Page) -> bool

  // js.fer, struct JsVm: thêm
  load_fired_ms: i64,    // 0 = chưa bắn load
  // webhost.fer, cạnh 6263:
  pub fn web_page_load_fired_ms(page: &WebPage) -> i64 { return page.vm.load_fired_ms; }
  ```
  ponytail: `sh_has_content` không xét phần tử có nằm trong viewport. Nâng cấp: lọc theo `y < scroll + vp_h`.

  | Mốc | Chỗ đặt | `at` | Phần thêm |
  |---|---|---|---|
  | `nav-start` | `sh_navigate_inner` sau 1853 (đã qua 3 nhánh fer:// trả sớm), trước 1854. Tăng `sh.nav_seq` trước khi in | now | `url=<url>` |
  | `nav-commit` | sau 1961 (`tab_url` đã gán; nhánh mạng, lỗi, nội bộ đều qua 1957). Đặt `fp_wait = true; fcp_wait = true` | now | `url=<final_url>` |
  | `first-paint` | `sh_frame` sau 3125 (đã publish, đã unlock), khi `fp_wait`; rồi `fp_wait = false` | now | |
  | `first-contentful-paint` | `sh_frame` sau 3125, khi `fcp_wait && sh_has_content(page)`; rồi `fcp_wait = false` | now | |
  | `load` | trước 1992 | `web_page_load_fired_ms(&page.wp)`; bằng 0 thì now | `nofire=1` khi bằng 0 |
  | `stall` | đầu vòng 4834, chỉ in khi `now - last_iter > 50` | `last_iter` | `ms=<now - last_iter>` |
  | `input-frame` | `sh_frame` sau 3125, khi `input_at > 0`; rồi `input_at = 0` | now | `in=<input_at> ms=<now - input_at>` |

  Cờ mới (thêm nhánh trước `else` ở 4807):
  - `--scale=100`: gộp vào nhánh 4798-4800 (`sc_force = true`, `sc = 100`).
  - `--nav-delay=<ms>`: `nav_delay = persist::ps_parse_num(&byt_substr(&args[ai], 12, args[ai].len()))`.
  - `--debug-crash`: `sh.debug_crash = true`.
- **Các bước:**
  1. Đồng hồ đã đo một lần khi lập kế hoạch (K32): bước 1 ms. Trên máy đo, chạy lại probe cùng kiểu `%TEMP%\fbprobe01\clock\clock.fer` (quay 1,5 s quanh `unix_now_millis()`, đếm bước 1 ms, 2-9 ms, ≥ 10 ms, bước lớn nhất) ở thư mục tạm ngoài repo, lúc không mở trình duyệt hay trình phát nhạc. Ghi kết quả vào `tests/pages/README.md` (0.2).
  2. Thêm `load_fired_ms` vào `JsVm` (khai báo cạnh `js.fer:292`, `let` cạnh 446, literal 557-558 thêm `load_fired_ms: 0`). Thêm `vm.load_fired_ms = std::time::unix_now_millis();` ngay sau `webhost.fer:5740` (`vm` là `&mut JsVm`, field một cấp nên ghi được, R1). Thêm `web_page_load_fired_ms`.
  3. Thêm 8 field `Shell` và khởi tạo.
  4. Thêm `sh_mark_at`, `sh_mark`, `sh_has_content` sau 396.
  5. Đặt mốc theo bảng. Gán `sh.last_iter = now` trước 4828 để lần điều hướng đầu cũng sinh `stall`.
  6. `input_at`: đầu `sh_handle_message`, nếu `input_at == 0` và message là 513, 514, 256, 260, 258 hoặc 522 (LBUTTONDOWN, LBUTTONUP, KEYDOWN, SYSKEYDOWN, CHAR, MOUSEWHEEL) thì gán now. ponytail: đây là lúc luồng app nhận, trễ hơn lúc luồng UI nhận. Nâng cấp: UI ghi tick vào vùng `shared`.
  7. Thêm 3 cờ. Ở 4828: nếu `nav_delay > 0` thì `sh.nav_due = tick + nav_delay; sh.nav_due_url = start_url.clone();` và không gọi `sh_navigate`. Sau 4871: `if sh.nav_due > 0 && tick >= sh.nav_due { sh.nav_due = 0; let u = sh.nav_due_url.clone(); sh_navigate(&mut sh, &mut page, &font, &u, true); }`.
  8. Build: `cd shell-windows; ferra build --target windows-x86_64` (theo `shell-windows/README.md:18-23`).
- **Tham chiếu:** REWRITE:148 (tên mốc). `LB:Services/WebContent/WebContentClient.ipc:136` (`did_first_paint` có cờ `is_contentful`).
- **Test:**
  - `cd shell-windows; ferra test` vẫn xanh (có `ps_roundtrip`, `persist.fer:148-149`). `ferra test` ở gốc repo vẫn xanh (đã sửa js.fer, webhost.fer).
  - Tay: `powershell -File shell-windows\scripts\drive-bg.ps1 -Work <tmp> -Exe <repo>\shell-windows\target -Url "--scale=100 --nav-delay=1500 https://example.com/" -Steps "wait:6000"`. Kỳ vọng `<tmp>\run.log` có `mark nav-start`, `nav-commit`, `first-paint`, `first-contentful-paint`, `load`, cùng `nav=1`, `at` không giảm theo đúng thứ tự đó, và ít nhất một `mark stall`.
  - Tay: thêm `;click:400,300;wait:500` vào `-Steps`. Kỳ vọng có `mark input-frame ... ms=<n>`.
- **Xong khi:** 3 lần chạy liền đều có đủ 5 mốc tải cùng `nav=1`; `nav-start` trễ ≥ 1500 ms so với dòng `first navigate`; hai bộ test xanh.
- **Rủi ro:** đồng hồ thô (K32, chưa kiểm lúc máy rảnh) thì lùi như bảng "Chưa kiểm". Trang nội bộ và trang lỗi cũng bắn load (K18); `nofire=1` chỉ xuất hiện khi trang bị cắt trước bước 5740.

#### 0.2 Năm trang thử và `--debug-crash`
- **Phụ thuộc:** 0.1 (field `debug_crash`). Chạy thử cần 0.3.
- **Ước lượng:** 4 giờ
- **File:** tạo `tests/pages/counter.html`, `pushstate.html`, `longscript.html`, `crash.html`, `slowbody.html`, `tests/pages/README.md`. Sửa `main.fer:1689` `sh_print_console` và 3 chỗ gọi 2006, 2309, 4909.
- **Thiết kế:**
  - `counter.html`: `<button id="b" style="display:block;width:100%;height:400px;font-size:48px">0</button>` và
    ```js
    var n = 0, b = document.getElementById('b');
    b.addEventListener('click', function () { n = n + 1; b.textContent = '' + n; document.title = 'count=' + n; });
    ```
  - `pushstate.html`: nút cao 400 px, `<div style="height:4000px">` để cuộn được, và
    ```js
    var k = 0;
    document.getElementById('b').addEventListener('click', function () {
      k = k + 1; history.pushState({k: k}, '', '?step=' + k); document.title = 'pushed=' + k;
    });
    window.addEventListener('popstate', function (e) {
      document.title = 'pop state=' + JSON.stringify(e.state) + ' url=' + location.href;
    });
    ```
  - `longscript.html`: `setTimeout(function () { document.title = 'spinning'; while (true) {} }, 2000);` (đúng REWRITE:154) và một đoạn chữ.
  - `crash.html`: nút "Crash", click thì `console.log('__fbCrash')`. Nếu `location.href.indexOf('?auto') >= 0` thì `setTimeout(function () { console.log('__fbCrash'); }, 500)`.
  - `slowbody.html`: 40 đoạn `<p>Đoạn N …</p>`. File tĩnh; server (0.3) trả chậm theo `?ms=`.
  - `fn sh_print_console(page: &mut Page, crash_ok: bool)`: trong vòng in, `if crash_ok && ferbrowser::css::css_find(&line, "__fbCrash", 0) >= 0 { panic!("ferbrowser: debug crash"); }`. Ba chỗ gọi truyền `sh.debug_crash`.
  - ponytail: REWRITE:155 muốn "gọi native gây panic". Ở đây dùng chuỗi console đặc biệt, không thêm hàm JS mới, chỉ có hiệu lực khi có `--debug-crash`. Nâng cấp: hàm native riêng khi có cơ chế đăng ký builtin cho shell.
  - `tests/pages/README.md`: cách chạy slowserver, kết quả đồng hồ (0.1 bước 1), bảng 5 trang (cột: Trang, URL, Bước drive-bg, Kỳ vọng Đợt 0, Kỳ vọng Đợt 1), bảng tọa độ, bảng baseline (0.4).
  - Tọa độ với `--scale=100`, cửa sổ rộng ≥ 1100 px, ≤ 4 tab. Tính từ `theme.fer:6-17` (TAB_TOP 8, TAB_ITEM_H 32, TAB_MAX_W 240, TOOL_H 44, CHROME_H 84) và `sh_hit` (`main.fer:2350`). Phải kiểm lại bằng bước `dump:` trước khi dùng: tab i ở (68 + 240·i, 24); nút đóng tab i ở (226 + 240·i, 24); nút tab mới khi có n tab ở (28 + 240·n, 24); Back (24, 62); Forward (60, 62); Reload (96, 62); ô địa chỉ (300, 62); giữa viewport (400, 300).

  | Trang | Kỳ vọng Đợt 0 (ghi theo lần chạy thật) | Kỳ vọng Đợt 1 |
  |---|---|---|
  | counter | Click 3 lần: title `count=3`. Sang tab mới rồi quay lại: trang tải lại, số về 0 | Vẫn `count=3`, không có `nav-start` mới |
  | pushstate | Click: title `pushed=1`. Back về trang trước pushstate.html vì pushState không tạo entry | Back: title `pop state=null url=http://127.0.0.1:18765/pushstate.html`, slowserver không có request mới |
  | longscript | Sau 2 s: luồng app khóa (`mark stall` lớn), hoặc engine tự cắt vòng lặp. Ghi đúng cái đo được | Chỉ renderer tab đó treo. Đổi tab, gõ địa chỉ vẫn < 100 ms. Đóng tab giết renderer |
  | crash (`?auto`, có `--debug-crash`) | Cả trình duyệt thoát mã 101 | Tab đó hiện "Tab này đã gặp sự cố", tab khác vẫn chạy, Tải lại có renderer mới |
  | slowbody (`?ms=3000`) | Luồng app khóa tới khi body về hết (`stall` khoảng 3000 ms) | Trang cũ hiển thị và cuộn được tới `nav-commit`; Esc hủy |
- **Các bước:**
  1. Viết 5 trang.
  2. Sửa `sh_print_console` và 3 chỗ gọi.
  3. Chạy từng trang qua slowserver bằng drive-bg. API engine nào không chạy thì đổi theo cách lùi ở bảng "Chưa kiểm" và ghi vào README. Không sửa engine ở Đợt 0.
  4. Điền cột "Kỳ vọng Đợt 0" bằng kết quả thật.
- **Tham chiếu:** REWRITE:150-156.
- **Test (tay, slowserver đang chạy):**
  - `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:4000;click:400,300;click:400,300;click:400,300;dump:c3"`: dòng `dumped c3 title=[...]` chứa `count=3`.
  - `-Url "--scale=100 --debug-crash http://127.0.0.1:18765/crash.html?auto" -Steps "wait:5000"`: `run.err` có `ferbrowser: debug crash`, tiến trình đã thoát trước bước Kill.
  - Như trên nhưng không có `--debug-crash`: `run.log` có `console: __fbCrash`, tiến trình còn sống.
- **Xong khi:** README đủ 5 hàng, cột Đợt 0 điền số đo thật; crash chỉ xảy ra khi có cờ.
- **Rủi ro:** engine thiếu API thì sửa trang, không sửa engine.

#### 0.3 Server cục bộ `slowserver.fer`
- **Phụ thuộc:** không
- **Ước lượng:** 3 giờ
- **File:** tạo `tests/pages/slowserver.fer`. Sửa `.gitignore` (hiện có `/target`, `examples/*/target`) thêm `tests/pages/*.exe`.
- **Thiết kế:** một file, chỉ dùng std. Khung lấy từ mẫu đã chạy `%TEMP%\fbprobe01\slowsrv\srv2.fer`.
  - Bind `127.0.0.1:18765` (đổi bằng `--port=`). Thư mục gốc `--root=`, mặc định `tests/pages`; chạy từ gốc repo.
  - `fn main()`: bind, vòng `accept` rồi `std::thread::spawn(sv_handle, stream)`.
  - `fn sv_handle(stream: TcpStream) -> i32`: `read_up_to(8192)`, `String::from_utf8`, dòng đầu `GET <path> HTTP/1.1`, tách query, lấy header `Cookie:`.
  - `fn sv_hex(n: i32) -> String`: độ dài chunk dạng hex.

  | Path | Trả về |
  |---|---|
  | `/<tên>.html`, tên chỉ gồm `[a-z0-9-]` | file `<root>/<tên>.html`, có `Content-Length` |
  | `/slowbody.html?ms=N` | header ngay; body chunked 10 phần cách đều N ms (mặc định 3000, kẹp 0..60000) |
  | `/wiki` | `tests/fixtures/wikipedia-web-browser.html` một lần |
  | `/wiki-slow?ms=N` | cùng fixture, chunked 20 phần trong N ms (mặc định 5000) |
  | `/cookie` | `Set-Cookie: fbtest=1; Max-Age=86400; Path=/` và trang ngắn |
  | `/echo-cookie` | `<title>cookie=[<Cookie>]</title>` và `<p id="c">` cùng nội dung: header Cookie của request (escape `<`, `>`, `&`). Title để drive-bg đọc được qua `dumped … title=[…]` |
  | còn lại (kể cả tên có `.`, `/`, `\`) | 404 |

  Header chung: `HTTP/1.1 200 OK`, `Content-Type: text/html; charset=utf-8`, `Connection: close`, `Cache-Control: no-store`. Log mỗi request: `slowserver: at=<unix ms> GET <path> cookie=[<cookie>]`.
  Build: `ferra build tests/pages/slowserver.fer --target windows-x86_64` ra `tests/pages/slowserver.exe` (K1). Chạy: `tests\pages\slowserver.exe` từ gốc repo.
- **Các bước:** 1. Chép khung bind/accept/spawn/read/chunked từ srv2.fer. 2. Route và kiểm tên file. 3. Cookie. 4. Build, chạy, test bằng `curl.exe` (trong PowerShell 5.1 `curl` là alias, phải gõ `curl.exe`).
- **Tham chiếu:** REWRITE:156. SPEC:564 (`std::net` chỉ nhận IPv4 literal hoặc "localhost", lỗi là thông điệp cố định).
- **Test (tay):**
  - `curl.exe -s -o NUL -w "%{time_starttransfer} %{time_total}" "http://127.0.0.1:18765/slowbody.html?ms=3000"`: TTFB < 0.05 s, tổng 3.0–3.3 s.
  - Chạy lệnh trên song song với `/counter.html`: counter xong < 0.05 s.
  - `curl.exe --path-as-is http://127.0.0.1:18765/../README.md`: 404.
  - `curl.exe -i http://127.0.0.1:18765/cookie` có `Set-Cookie: fbtest=1`. `curl.exe -H "Cookie: fbtest=1" http://127.0.0.1:18765/echo-cookie`: body chứa `fbtest=1`.
  - 100 request liên tiếp vào `/counter.html`: server vẫn sống.
- **Xong khi:** các lệnh trên đúng kỳ vọng.
- **Rủi ro:** `std::net` lỗi chỉ có thông điệp cố định nên log thô. Lùi: PowerShell `System.Net.HttpListener` với `SendChunked` (chưa kiểm).

#### 0.4 Script đo và bảng baseline
- **Phụ thuộc:** 0.1, 0.2 (file slowbody.html), 0.3
- **Ước lượng:** 4 giờ
- **File:** tạo `shell-windows/scripts/fb-measure.ps1` (chép từ `ferra-lang/fb-measure.ps1`, đang nằm ngoài repo). Bảng baseline ghi vào `tests/pages/README.md`.
- **Thiết kế:**
  - Tham số cũ: `-Dir` (thư mục chứa ferbrowser.exe), `-Url`, `-Seconds` (25). Tham số mới: `-Runs` (mặc định 5), `-NavDelay` (mặc định 2000, thành `--nav-delay=`), `-Extra` (mặc định `--bg --scale=100`; `--bg` tắt persist theo `main.fer:4813` nên không đụng state.txt).
  - Mỗi run giữ nguyên phần probe của script cũ (WM_NULL qua `SendMessageTimeout` SMTO_ABORTIFHUNG 3000 ms, `IsHungAppWindow`, wheel sau `first-paint`). Đọc `run.log`, parse `^ferbrowser(\[r\d+\])?: mark (\S+) at=(\d+) nav=(\d+)(.*)$`.
  - Lấy `nav-start` đầu tiên có `url=` bắt đầu bằng `-Url`, gọi là T0, số nav là N. Tính `fp = first-paint − T0`, `fcp`, `load` (cùng N). `stall_sum` = tổng `ms=` của các `stall` không có `[r…]` và có `at` trong [T0, load + 2000]. `stall_max`. `probe_max` = độ trễ WM_NULL lớn nhất.
  - In mỗi run: `RUN i fp= fcp= load= stall_sum= stall_max= probe_max=`. Cuối: `SUMMARY url= n= fp_med= fp_min= fp_max= fcp_med= load_med= stall_sum_med= stall_max= probe_max=`.
  - Bảng baseline: hàng example.com, Wikipedia Web_browser (`-Seconds 60`), news.ycombinator.com, github.com, `http://127.0.0.1:18765/slowbody.html?ms=3000`, `http://127.0.0.1:18765/wiki-slow?ms=5000`. Cột: first-paint, FCP, load (median và min–max), Σ khóa luồng app (median), khóa lớn nhất, probe UI lớn nhất, n, ngày, mạng.
- **Các bước:** 1. Chép script vào repo. 2. Thêm tham số, parse, tóm tắt. 3. Chạy 6 hàng × 5 lần. 4. Điền bảng.
- **Tham chiếu:** `docs/CORPUS.md:18-23`. REWRITE:157.
- **Test:** `-Runs 1` với example.com in 1 dòng `RUN` đủ cột và 1 dòng `SUMMARY`. URL tới cổng đóng (`http://127.0.0.1:1/`) vẫn in `RUN` (trang lỗi dựng bằng `web_page_from_html` nên vẫn có `load`, K18), script không treo.
- **Xong khi:** README có 6 hàng, mỗi hàng n = 5, mọi run đủ mốc.
- **Rủi ro:** mạng dao động. Ghi min–max và đo lại baseline cùng ngày ngay trước khi chấm cổng Đợt 1 (1.16).

### Thứ tự làm và đường găng
- 0.1 và 0.3 song song. Sau đó 0.2, rồi 0.4.
- Đường găng: 0.1 (4) → 0.2 (4) → 0.4 (4) = 12 giờ. 0.3 (3) chạy song song.
- Tổng: 15 giờ.

### Cổng của đợt
- REWRITE:157: có bảng baseline cho example.com, Wikipedia "Web_browser", Hacker News, GitHub, gồm thời gian tới khung đầu, tới load, và tổng thời gian UI bị khóa.
- Cách đo: chạy slowserver, rồi `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir shell-windows\target -Url <url> -Runs 5` cho từng hàng. "Khung đầu" = `first-paint − nav-start`. "Load" = `load − nav-start`. "UI bị khóa" = Σ `mark stall` của luồng app trong [nav-start, load + 2 s]; probe WM_NULL của luồng cửa sổ ghi cột riêng.
- Ngưỡng đạt: đủ 6 hàng; mỗi hàng 5 run đủ 4 mốc (`nav-start`, `first-paint`, `first-contentful-paint`, `load`); 5 trang có cột "Kỳ vọng Đợt 0" điền từ lần chạy thật; `ferra test` xanh ở gốc repo và ở `shell-windows`.

### Rủi ro lớn và điều kiện dừng
- Mốc làm đổi thứ tự hoặc độ trễ tải: dừng, chỉ giữ `println!`.
- Đồng hồ thô (bước ≥ 10 ms): dùng median, ghi giới hạn vào README.
- Mạng thật dao động > 30% giữa các run: tăng lên n = 10 hoặc lấy `/wiki` cục bộ làm chuẩn chính.

---

## Đợt 1: Tách tiến trình, IPC, điều hướng pending, session history

### Mục tiêu và phạm vi
- Một exe, hai vai. Không có `--type`: tiến trình browser (luồng UI như cũ + luồng Browser `host::host_main`). Có `--type=renderer`: renderer, không cửa sổ.
- Mỗi tab một renderer, thêm 1 renderer spare. Browser giữ tab, session history, cookie jar, lịch sử duyệt web, bookmark, profile. Renderer giữ DOM, JS, layout, raster.
- Điều hướng pending: trang cũ còn hiển thị, cuộn được tới khi trang mới commit. Esc/Stop hủy. Back/Forward khôi phục cuộn. `pushState` + `popstate` không tải lại. Renderer crash chỉ hỏng tab đó. Cookie và phiên còn sau khởi động lại.
- Engine không đổi cách tải (vẫn đồng bộ, nhưng chỉ chặn renderer). Chỉ thêm vài hàm nhỏ ở `webhost.fer`, `js.fer`, `net.fer` (1.12, 1.13).
- Ngoài phạm vi: REWRITE:524 (streaming, sandbox, GPU…), download thật, `target=_blank`/OpenNewTab, kéo tab, nhiều cửa sổ, site isolation, giới hạn số renderer sống.

### Hiện trạng code liên quan

| Chỗ | File:dòng (đã mở) | Đang làm gì |
|---|---|---|
| Luồng UI | `main.fer:4974-5174` | Bootstrap, `sh_shell_new(api, false)` (4994), tạo cửa sổ, khối shared (5001-5006), spawn `sh_app_main` (5007). Chuyển message qua `PostThreadMessage` (`sh_forwarded` 4963-4972, vòng 5049-5097). Blit khi SH_SEQ đổi (5140-5144). Sleep(4) (5157-5159). Chờ SH_QUIT tối đa 3 s (5167-5171) |
| Khối shared | `main.fer:50-59` | SH_HWND, SH_TID, SH_HAND, SH_SEQ, SH_FB_ADDR/W/H, SH_LOCK, SH_QUIT, SH_CLOSE |
| Luồng app | `main.fer:4745-4958` | `sh_shell_new(api, true)` (4755), font (4761-4763), poke SH_TID (4776), args (4777-4811), một `Page` duy nhất (4825), vòng (4834-4952) |
| Page | `main.fer:117-128`, `223-256` | `wp, cs, lay, dl, canvas, page_h, px` (vp_w × vp_h XRGB), `px_scroll, mutations, focus` |
| Tab + lịch sử | `main.fer:139-147`, `258-278`, `1698-1715`, `2025-2136` | Cột song song MAX_TABS. `hist` phẳng `t*MAX_HIST+i`. Đóng tab và đổi tab gọi `sh_navigate` nên tải lại (2112-2117, 2133-2135) |
| Điều hướng | `main.fer:1814-2022` | Đồng bộ. fer:// (1833-1853). Chép jar (1872), xóa trang (1873). `load_early` (1883-1888). Lỗi (1889-1906). Nội bộ (1930-1956). Commit (1959-1972). Ảnh, script (1973-1991). Status (1992-2005). Điều hướng do trang (2010-2022) |
| Compose, xuất khung | `main.fer:2936-3045`, `3109-3129`, `3051-3059` | 2941-2942 khung + chrome; 2943-2988 chép `page.px`; 2989-3044 find, scrollbar (`page.page_h` ở 2997-3002), status, dl, menu. `sh_frame` ghi SH_FB_* (3117-3122). `sh_blit` đọc (3059) |
| Back/Forward bật tắt | `main.fer:2849-2855` | `can_back`/`can_fwd` từ `hist_pos`/`hist_len`. Nút 32 vẽ "stop" khi `sh.loading` (2855) |
| Kích thước | `main.fer:3339-3350`, `3354-3419` | `vp_w`/`vp_h` là px vật lý |
| Input | `main.fer:4508-4735`, `4112-4200`, `4202-4413`, `4461-4503` | Tọa độ logic (4560). Click viewport ngay lúc LBUTTONDOWN (4611 → 4191-4197). Esc chỉ đóng dl/menu/addr/find (4299, 4313, 4348, 4369). Enter trong ô nhập của trang (4356-4367). Nút 32 luôn tải lại (4135-4137) |
| Link, click | `main.fer:2242-2338` | `sh_link_at`, `sh_follow_link` ("#" chưa cuộn, 2256-2262), `sh_viewport_click` |
| Find | `main.fer:3449-3520` | `sh_find_run` đọc `page.dl`, `page.cs`, font. `sh_find_goto` cuộn |
| Raster | `main.fer:1447-1643` | `sh_raster`, `sh_raster_scroll`, `sh_render_active` |
| Trang nội bộ, trang lỗi | `main.fer:1024-1271`; `pages.fer:210-257` | HTML dựng từ Shell (theme, icon) |
| History API | `webhost.fer:1527-1529`, `2987-3010` | back/forward/go trả undefined. pushState/replaceState đổi URL và state, không kiểm origin |
| Cookie | `net.fer:507-529`, `584-675`, `681-684`, `689`, `2889`, `3208`, `3236`; `webdom.fer:2851` → `webhost.fer:876-878` | Jar nằm trong từng HttpClient. Shell chép jar qua mỗi lần điều hướng (main.fer:1872, 1882) |
| State | `main.fer:1719-1792`, `4813-4816` | `%LOCALAPPDATA%\FerBrowser\state.txt` |
| Win32 | `win32.fer:321-334`, `774-791`, `998`, `1506-1513`, `1516`, `1580-1619` | `win_call` ≤ 12 đối số. WinApi có CloseHandle, WriteFile, WaitForSingleObject, RtlMoveMemory (K21); không có ReadFile, CreatePipe, CreateProcessW, file mapping. `win_k32_fn`, `win_utf16_to_string` đang private |
| Script phase | `webhost.fer:5655-5756` | Chặn tới 10 s/trang, 60 s với trang chỉ có script (5656-5658, 5666-5672) |
| Pump | `webhost.fer:3905-3960`, `6263` | K19 |

### Danh sách task

#### 1.1 `ipc.fer`: khung và codec từng message
- **Phụ thuộc:** không
- **Ước lượng:** 10 giờ
- **File:** tạo `shell-windows/src/ipc.fer` (thuần Ferra, không Win32, để `ferra test` chạy được). Thêm `mod ipc;` sau `main.fer:35`.
- **Thiết kế:**
  - Khung: byte 0-3 `len` (u32 LE, tổng độ dài khung kể cả 8 byte đầu, 8 ≤ len ≤ `IPC_MAX_FRAME`); byte 4-7 `kind` (i32 LE); payload từ byte 8.
  - Kiểu trong payload: `u8` (1 byte); `i32` (4 byte LE, bù hai, ghép theo K6); `str` (i32 `n` rồi `n` byte UTF-8; 0 ≤ n ≤ max; ghi bằng `byt_push_str`).
  - Ví dụ `Ping{7}`: `0C 00 00 00 | 09 00 00 00 | 07 00 00 00`.
  ```ferra
  pub const IPC_HDR: i32 = 8;
  pub const IPC_MAX_FRAME: i32 = 1048576;   // = nSize của CreatePipe (K11)
  pub const IPC_MAX_URL: i32 = 8192;
  pub const IPC_MAX_TITLE: i32 = 1024;
  pub const IPC_MAX_STATUS: i32 = 256;
  pub const IPC_MAX_STATE: i32 = 65536;
  pub const IPC_MAX_HTML: i32 = 524288;
  pub const IPC_MAX_JAR: i32 = 262144;
  pub const IPC_MAX_HEADER: i32 = 4096;
  pub const IPC_MAX_COOKIES: i32 = 64;      // cặp / khung; 64 × 12296 < 1 MiB
  pub const IPC_MAX_FIND: i32 = 2000;       // = FIND_MAX main.fer:110
  pub const IPC_MAX_PATH: i32 = 1024;
  pub const SHM_MAX_CAP: i32 = 67108864;    // byte / buffer

  pub struct IpcIn { b: Vec<u8>, pos: i32, bad: bool, kind: i32 }  // kind 0 = chưa có, -1 = ống gãy, -2 = len sai

  pub fn ipc_begin(kind: i32) -> Vec<u8>              // 8 byte đầu, len tạm 0
  pub fn ipc_put_u8(b: &mut Vec<u8>, v: i32)
  pub fn ipc_put_i32(b: &mut Vec<u8>, v: i32)
  pub fn ipc_put_str(b: &mut Vec<u8>, s: &str)
  pub fn ipc_end(b: &mut Vec<u8>)                     // vá len ở byte 0-3
  pub fn ipc_in(frame: Vec<u8>) -> IpcIn              // đọc kind, pos = 8; len ≠ b.len() thì bad
  pub fn ipc_status(kind: i32) -> IpcIn               // IpcIn rỗng mang kind 0/-1/-2 (cho ipcwin)
  pub fn ipc_get_u8(r: &mut IpcIn) -> i32
  pub fn ipc_get_i32(r: &mut IpcIn) -> i32
  pub fn ipc_get_str(r: &mut IpcIn, max: i32) -> String   // n < 0, n > max, vượt cuối: bad, trả ""
  pub fn ipc_done(r: &IpcIn) -> bool                  // !bad && pos == b.len()
  ```
  - Mỗi message có một `ipc_enc_<tên>(...) -> Vec<u8>` (gọi begin, put theo bảng, end). Message ≥ 3 trường có decoder dựng struct ngay trong ipc.fer (R6): `NavigateMsg`, `InputMsg`, `CommitMsg`, `FrameMsg` với `ipc_dec_navigate/input/commit/frame(r: &mut IpcIn) -> ...`. Message còn lại đọc thẳng bằng `ipc_get_*` theo đúng thứ tự bảng rồi `ipc_done`.

  Browser → renderer:

  | kind | Tên | Payload theo thứ tự | Ghi chú |
  |---|---|---|---|
  | 2 | CookieSnapshot | str text (≤ IPC_MAX_JAR) | `h_jar_text(jar)` = `net_jar_dump(jar, true, IPC_MAX_JAR)`, gồm cookie phiên (1.13). Gửi trước Navigate |
  | 3 | Navigate | i32 nav_id; u8 flags (bit0 theme tối, bit1 gọi `web_page_load_finish(0)` sau from_html); i32 restore_y (−1 = không); str url (≤ 8192); str state (≤ 65536, "" = null); str html (≤ 524288, "" = tải mạng) | Một lần mỗi đời renderer. html do browser dựng cho trang nội bộ |
  | 4 | Stop | i32 nav_id | Chỉ có tác dụng sau commit, giữa các pha (1.8) |
  | 5 | SetViewport | i32 cw; i32 ch (client px vật lý); i32 sc (100/125/150); i32 zoom (25..500) | Renderer gán rồi gọi `chrome::sh_set_dims` |
  | 6 | Input | u8 typ (1 click, 3 move, 5 key, 6 char); u8 mods (bit0 Shift, bit1 Ctrl, bit2 Alt); i32 x; i32 y (px logic, gốc là góc trên-trái viewport, như `sh_link_at` dùng ở 4663-4668); i32 key (VK khi typ 5; code point khi typ 6, 8 = xóa lùi) | Browser chỉ gửi key 13 |
  | 7 | ScrollTo | u8 rel (0 tuyệt đối, 1 cộng thêm vào vị trí hiện tại của renderer); i32 y (px logic của trang) | Renderer kẹp như `sh_scroll_to` (2144-2151). Host không cập nhật lạc quan; `tab_scroll` chỉ lấy từ `FramePresented` |
  | 8 | FindInPage | str text (≤ 1024, "" = xóa) | |
  | 9 | Ping | i32 n | |
  | 11 | TraverseSameDoc | i32 scroll_y (−1 = giữ); str url; str state | Mới (1.12) |
  | 12 | DumpDom | str path (≤ 1024) | Chỉ khi có `--dump=` (thay `main.fer:4876`) |

  Renderer → browser. Browser kiểm cột cuối (R7). Sai định dạng hoặc vượt giới hạn: kill renderer như crash, log `ferbrowser: ipc-bad rid= kind=`. Sai vai trò (proc không phải act/pending của tab) hoặc `nav_id` cũ: bỏ qua.

  | kind | Tên | Payload theo thứ tự | Browser kiểm |
  |---|---|---|---|
  | 101 | Ready | i32 pid | pid == `pt.pid[slot]` |
  | 103 | NavCommitted | i32 nav_id; u8 flags (bit0 trang lỗi); str url (≤ 8192); str title (≤ 1024); str status (≤ 256) | proc là pending của tab; nav_id == `pend_nav[t]` |
  | 106 | TitleChanged | str title (≤ 1024) | proc là act |
  | 107 | FramePresented | u8 flags (bit0 buffer 0/1, bit1 có chữ hoặc ảnh); i32 w; i32 h (px vật lý); i32 scroll_y; i32 doc_h (px logic) | proc là act; 1 ≤ w, h ≤ 16384; w·h·4 ≤ `shm_cap`; 0 ≤ scroll_y ≤ doc_h. Payload 17 byte |
  | 108 | LoadFinished | i32 nav_id; str status (≤ 256, "" = giữ) | nav_id == `load_nav[t]` |
  | 109 | RequestNavigate | str url (≤ 8192) | `h_nav_allowed` (1.11) |
  | 110 | SameDocNav | u8 kind (1 push, 2 replace); str url; str state (≤ 65536) | cùng origin với URL đang commit |
  | 111 | HistoryGo | i32 delta (−32..32; 0 = tải lại) | |
  | 113 | CookiesChanged | i32 n (0..64); n lần: str url (≤ 8192), str header (≤ 4096) | proc là act, pend hoặc prev của tab (vai 1, 2, 3, xem 1.10); url `url_parse` có `valid == 1`, scheme `http`/`https` (cặp sai thì bỏ cặp đó); `net_jar_store` tự kiểm thuộc tính Domain (net.fer:617-620) (1.13) |
  | 114 | CursorChanged | u8 hand (0/1); str href (≤ 8192) | |
  | 115 | Pong | i32 n | |
  | 117 | FindResult | i32 n (0..2000); n lần: i32 x, y, w, h (px logic × 100) | Mới |
  | 118 | ShmReplaced | str name (≤ 64); i32 cap (1..SHM_MAX_CAP) | name bắt đầu bằng `Local\FerBrowser-<pid của proc>-` (1.3) |

  - Bỏ so với REWRITE: 1 Init, 10 Shutdown, 102, 104, 105, 112, 116; field `referrer`, `kind`, `doc_id_hint`, `dir` (xem "Sửa REWRITE.md").
  - Điều tiết (`proc_send`, 1.4): `unacked` = byte đã gửi mà renderer chưa xác nhận đã đọc. Renderer đọc khung theo thứ tự, nên khi nó trả Pong thì mọi byte gửi trước Ping tương ứng đã được đọc. > 65536 và chưa có Ping treo thì gửi `Ping` trước. > 262144 thì bỏ khung "bỏ được" (Input move, ScrollTo). `unacked + len + 12 > 1048576` thì bỏ mọi khung, log `ferbrowser: ipc-drop rid= kind=`. Vì vậy dữ liệu chưa đọc trong ống không vượt 1 MiB (K11) và browser không bao giờ chặn ở WriteFile.
- **Các bước:** 1. Hằng, `IpcIn`, put/get (K6, K7). 2. Encoder 23 message. 3. Bốn decoder. 4. Test.
- **Tham chiếu:** `LB:Services/WebContent/WebContentServer.ipc:174` (set_viewport), `:181-182` (key_event, mouse_event); `LB:Services/WebContent/WebContentClient.ipc:105` (did_request_navigation_start), `:130` (did_finish_loading), `:134` (did_change_title), `:136` (did_first_paint có `is_contentful`), `:204-206` (cookie). `SV:shared/constellation/from_script_message.rs:128`, `:257`, `:807`, `:813`, `:850`.
- **Test (`cd shell-windows; ferra test`):** `ipc_i32_edges` (0, 1, −1, 2147483647, `-2147483647 - 1` → như cũ); `ipc_str_utf8` ("Tiêu đề" → n = 11, đọc lại bằng nhau); `ipc_header` (`ipc_enc_ping(7)` → đúng 12 byte ví dụ trên); `ipc_rt_navigate` (html 10 KB), `ipc_rt_input`, `ipc_rt_commit`, `ipc_rt_frame`, `ipc_rt_cookies` (3 cặp), `ipc_rt_find_result` (2 hình), `ipc_rt_same_doc`, `ipc_rt_shm`: mã hóa rồi giải → bằng nhau, `ipc_done` true; `ipc_truncated` (cắt 1 byte → `ipc_done` false); `ipc_len_mismatch` (len ≠ cỡ thật → bad); `ipc_str_negative_len` (n = −1 → "" và bad); `ipc_str_over_max` (url n = 8193 → bad); `ipc_trailing_bytes` (thừa 1 byte → `ipc_done` false).
- **Xong khi:** 16 test xanh; mọi kind trong hai bảng có encoder.
- **Rủi ro:** `byt_to_string` với byte UTF-8 hỏng chưa kiểm. Browser coi chuỗi là dữ liệu mờ, chỉ so sánh và hiển thị, nên không ảnh hưởng an toàn.

#### 1.2 `ipcwin.fer`: ống và đọc/ghi khung
- **Phụ thuộc:** 1.1
- **Ước lượng:** 6 giờ
- **File:** tạo `shell-windows/src/ipcwin.fer`. Sửa `win32.fer:1506` (`fn win_k32_fn` thành `pub fn`) và `win32.fer:1516` (`fn win_utf16_to_string` thành `pub fn`). Thêm `mod ipcwin;` vào main.fer.
- **Thiết kế:**
  ```ferra
  pub const IPC_PIPE_SIZE: i64 = 1048576;   // nSize của CreatePipe (K11)

  // Biến cục bộ ở host_main / renderer_main, không lồng trong struct khác (R1).
  pub struct IpcApi {
      // chép từ WinApi (K21)
      write_file: i64, wait_single: i64, close_handle: i64, rtl_move: i64, sleep: i64,
      // resolve bằng win32::win_k32_fn
      read_file: i64, peek_pipe: i64, create_pipe: i64, set_handle_info: i64,
      create_process: i64, terminate_process: i64, exit_code: i64, get_std_handle: i64,
      create_job: i64, set_job_info: i64, assign_job: i64,
      create_mapping: i64, open_mapping: i64, map_view: i64, unmap_view: i64, virtual_query: i64,
      module_file_name: i64, current_pid: i64,
      rbuf: Vec<i64>,   // win_words_new(IPC_MAX_FRAME + 8), cấp một lần (win_words không grow, win32.fer:186-199)
      wbuf: Vec<i64>,   // như trên
      sc: Vec<i64>,     // win_words_new(4096): out-param, STARTUPINFOW, PROCESS_INFORMATION, MBI, chuỗi UTF-16
  }
  pub fn ipc_api(api: &win32::WinApi) -> IpcApi
  pub fn ipc_api_missing(x: &IpcApi) -> String                       // "" hoặc tên hàm đầu tiên resolve ra 0
  pub fn ipc_pipe_pair(x: &mut IpcApi) -> (i64, i64)                 // (đầu đọc, đầu ghi), (0, 0) khi lỗi (K17)
  pub fn ipc_set_inherit(x: &IpcApi, h: i64, on: bool) -> bool       // SetHandleInformation(h, 1, on ? 1 : 0)
  pub fn ipc_write_frame(x: &mut IpcApi, h: i64, frame: &Vec<u8>) -> bool   // false = ống gãy
  pub fn ipc_try_read_frame(x: &mut IpcApi, h: i64) -> ipc::IpcIn    // kind 0 chưa đủ khung, -1 ống gãy, -2 len sai
  pub fn ipc_close(x: &IpcApi, h: i64)
  pub fn ipc_exe_path(x: &mut IpcApi) -> String                      // GetModuleFileNameW(0, buf, 1024)
  pub fn ipc_pid(x: &IpcApi) -> i32                                  // GetCurrentProcessId
  ```
- **Các bước:**
  1. Đổi hai hàm của win32.fer sang `pub`.
  2. `ipc_api`: resolve 18 tên kernel32 bằng `win_k32_fn` (ReadFile, PeekNamedPipe, CreatePipe, SetHandleInformation, CreateProcessW, TerminateProcess, GetExitCodeProcess, GetStdHandle, CreateJobObjectW, SetInformationJobObject, AssignProcessToJobObject, CreateFileMappingW, OpenFileMappingW, MapViewOfFile, UnmapViewOfFile, VirtualQuery, GetModuleFileNameW, GetCurrentProcessId). `win_k32_fn` gọi LoadLibrary mỗi lần (`win32.fer:1506-1513`) nên chỉ gọi lúc khởi động.
  3. `ipc_pipe_pair`: `CreatePipe(sc, sc + 8, 0, IPC_PIPE_SIZE)` (`win_call4`). Đọc hai handle bằng `win_peek_u64`. lpPipeAttributes = 0 nên hai đầu mặc định không kế thừa.
  4. `ipc_write_frame`: `n = frame.len()`, `n > IPC_MAX_FRAME` thì false. `win_poke_u8(addr + i, frame[i] as i32)` cho mọi i (K26). Rồi lặp `WriteFile(h, addr + done, n - done, sc, 0)` (`win_call5`) tới khi đủ. Trả 0 thì false.
  5. `ipc_try_read_frame`: `win_call(peek_pipe, [h, addr, 8, sc, sc + 8, 0])` (6 đối số, K20). Trả 0 thì kind −1. avail = `win_peek_u32(sc + 8)` < 8 thì kind 0. `len = win_peek_u32(addr)`; len < 8 hoặc > IPC_MAX_FRAME thì kind −2. avail < len thì kind 0 (K12). Đủ thì lặp `ReadFile(h, addr + got, len - got, sc, 0)` tới khi got = len (trả 0 thì kind −1). Chép `win_peek_u8(addr + i) as u8` vào `Vec<u8>` (K26) rồi `ipc::ipc_in(v)`.
  6. `ipc_exe_path`: như `win_exe_dir` (`win32.fer:478-503`) nhưng dùng bản W và `win_utf16_to_string`, để đường dẫn có chữ Unicode vẫn đúng.
- **Tham chiếu:** `win32.fer:1553-1567` (`win_env_w`: mẫu `win_k32_fn` + `win_words_put_wstr` + `win_utf16_to_string`). `win32.fer:1580-1619` (`win_file_read`: mẫu ReadFile).
- **Test:** `#[test] fn ipcwin_pipe_roundtrip()` trong ipcwin.fer: bootstrap, `ipc_pipe_pair`; ghi `ipc_enc_ping(7)` rồi đọc: kind 9, `ipc_get_i32` = 7, `ipc_done`. Ghi 3 khung liền: đọc ra đúng thứ tự. Ghi khung `Navigate` có html 500000 byte: đọc ra bằng nhau. Chỉ ghi 4 byte đầu của một khung: kind 0. Ghi khung có len = 4: kind −2. Đóng đầu ghi: kind −1. Nếu `win_bootstrap` không chạy trong harness (bảng "Chưa kiểm") thì chuyển nguyên các bước vào `--selftest-ipc` (1.5).
- **Xong khi:** test trên xanh. Khung 512 KiB đi một vòng ghi + đọc ≤ 5 ms (đo ở selftest 1.5 bước `ipc`, in `ipc_ms=`).
- **Rủi ro:** WriteFile chặn khi ống đầy. Điều tiết ở `proc_send` (1.4) giữ dữ liệu chưa đọc ≤ 1 MiB. Ống gãy giữa khung thì kind −1, xử lý như renderer chết.

#### 1.3 Shared memory cho khung hình
- **Phụ thuộc:** 1.2
- **Ước lượng:** 6 giờ
- **File:** sửa `ipcwin.fer` (thêm các hàm `shm_*`).
- **Thiết kế:**
  ```ferra
  pub const SHM_MAGIC: i32 = 1213416006;   // 'FBSH' (K16)
  pub const SHM_VERSION: i32 = 1;
  pub const SHM_HDR: i64 = 64;
  // Header: @0 u32 magic, @4 u32 version, @8 u32 cap (byte mỗi buffer). Buffer b (0/1) ở SHM_HDR + b·cap.
  // Pixel XRGB 32 bit như page.px (main.fer:124). Hàng liền nhau, stride = w·4.
  pub fn shm_name(pid: i32, gen: i32) -> String                    // "Local\FerBrowser-<pid>-<gen>"
  pub fn shm_cap_for(w: i32, h: i32) -> i32                         // w·h·4 làm tròn lên bội 1048576; > SHM_MAX_CAP thì -1
  pub fn shm_create(x: &mut IpcApi, name: &str, cap: i32) -> (i64, i64)   // (hmap, addr), ghi header; (0, 0) khi lỗi
  pub fn shm_open(x: &mut IpcApi, name: &str) -> (i64, i64)               // chỉ đọc
  pub fn shm_check(x: &mut IpcApi, addr: i64, cap: i32) -> bool           // magic, version, cap khớp; 64 + 2·cap ≤ RegionSize
  pub fn shm_close(x: &IpcApi, hmap: i64, addr: i64)                      // UnmapViewOfFile + CloseHandle
  pub fn shm_put_px(addr: i64, cap: i32, buf: i32, px: &Vec<u32>, w: i32, h: i32) -> bool  // false khi w·h·4 > cap
  pub fn shm_copy_rows(x: &IpcApi, src: i64, w: i32, h: i32,
                       dst: i64, dst_w: i32, dst_y0: i32, max_w: i32, max_h: i32)
  ```
  - Bỏ `front`, `seq`, `SetEvent` và `width/height/scroll_y/doc_h` trong header của REWRITE. Các số đó đi trong `FramePresented`. Browser chép ngay khi xử lý `FramePresented` và lúc compose, từ buffer ghi trong cờ.
  - Renderer luân phiên buffer: lần present sau ghi vào buffer kia. ponytail: không có ack. Nếu browser chậm hơn 2 lần present (≥ 32 ms) thì có thể rách hình một khung; bộ nhớ vẫn an toàn vì browser giữ handle mapping riêng. Nâng cấp: message `FrameAck`, renderer không ghi lại buffer chưa được ack.
- **Các bước:**
  1. `shm_create`: `win_call(create_mapping, [-1, 0, 4, 0, 64 + 2·cap, tên UTF-16])` (PAGE_READWRITE 4, 6 đối số). `MapViewOfFile(h, 2, 0, 0, 0)` (FILE_MAP_WRITE). Ghi header bằng `win_poke_u32`.
  2. `shm_open`: `OpenFileMappingW(4, 0, tên)` (FILE_MAP_READ) rồi `MapViewOfFile(h, 4, 0, 0, 0)`.
  3. `shm_check`: `VirtualQuery(addr, sc, 48)`, RegionSize ở @24 (K24). Đúng khi magic, version, cap trong header bằng cap đã báo và `64 + 2·cap ≤ RegionSize`. Đây là chặn chính của R7: renderer báo cap sai thì browser không đọc ra ngoài mapping.
  4. `shm_put_px`: `win_poke_u32(addr + 64 + buf·cap + 4·i, px[i] as i32)` cho mọi i < w·h (K26). ponytail: khoảng 2 ms/Mpx (ước theo K26, đo ở selftest). Nâng cấp: gói 2 px vào một i64 trong scratch `win_words` như `main.fer:2963-2966`, rồi một `RtlMoveMemory`.
  5. `shm_copy_rows`: với y < min(h, max_h): `RtlMoveMemory(dst + ((dst_y0 + y)·dst_w)·4, src + y·w·4, min(w, max_w)·4)` (`win_call3(x.rtl_move, …)`). `dst` là `win32::win_words_addr(&mut sh.fb)` như `main.fer:3116-3117`.
- **Tham chiếu:** `main.fer:2948-2988` (chép `page.px` vào `sh.fb`, phần còn thiếu tô trắng 16777215). `main.fer:468-475` (`sh_fb_resize`: `sh.fb` là `win_words_new(w·h·4)`, vùng nhớ liền).
- **Test:** `#[test] fn shm_roundtrip()` (cùng điều kiện bootstrap như 1.2): `shm_create(shm_name(pid, 1), 1048576)`; `shm_put_px` mẫu 16×16 vào buffer 1; `shm_open` cùng tên; `shm_check(addr, 1048576)` = true; `shm_check(addr, 1048577)` = false; điểm (3, 5) đọc qua view thứ hai đúng giá trị. `shm_cap_for(1920, 1080)` = 8388608. `shm_cap_for(5000, 5000)` = −1.
- **Xong khi:** test xanh. Selftest in `px_ms=` cho 1280×720 ≤ 8 ms.
- **Rủi ro:** màn hình 4K: 2 × 33 MB mỗi renderer, 9 renderer thì khoảng 600 MB bộ nhớ cam kết. Nâng cấp: một buffer + `FrameAck`, hoặc chỉ giữ shm cho tab đang hiện.

#### 1.4 `proc.fer`: spawn, kill, poll, job
- **Phụ thuộc:** 1.2
- **Ước lượng:** 8 giờ
- **File:** tạo `shell-windows/src/proc.fer`. Thêm `mod proc;` vào main.fer.
- **Thiết kế:**
  ```ferra
  pub const MAX_PROCS: i32 = 32;       // 8 tab × (act + pend + prev) + spare, còn dư
  pub const PS_FREE: i32 = 0;
  pub const PS_STARTING: i32 = 1;      // đã spawn, chưa Ready
  pub const PS_READY: i32 = 2;
  pub const CREATE_NO_WINDOW: i64 = 134217728;   // 0x08000000 (K14, K22)
  pub const STARTF_USESTDHANDLES: i32 = 256;     // 0x100 (K23)
  pub const JOB_KILL_ON_CLOSE: i32 = 8192;       // 0x2000 (K22)

  // Thay struct RendererProc của REWRITE bằng cột (K2, K3). Chỉ có cột Vec.
  // Là biến cục bộ `pt` của host_main (R1). Không có cột tab: host tra vai trò bằng h_role_of (1.10).
  pub struct ProcTable {
      state: Vec<i32>, pid: Vec<i32>, rid: Vec<i32>,
      fr_flags: Vec<i32>, fr_w: Vec<i32>, fr_h: Vec<i32>, fr_scroll: Vec<i32>, fr_doc_h: Vec<i32>,
      shm_cap: Vec<i32>,
      hproc: Vec<i64>, to: Vec<i64>, from: Vec<i64>, shm_h: Vec<i64>, shm_addr: Vec<i64>, born: Vec<i64>,
      tx_total: Vec<i64>,   // byte đã ghi vào ống `to` từ lúc spawn
      tx_acked: Vec<i64>,   // tx_total tại Ping đã được Pong
      ping_at: Vec<i64>,    // tx_total ngay sau Ping đang treo; 0 = không có Ping treo
      shm_name: Vec<String>,
  }
  pub fn proc_table_new() -> ProcTable                       // đủ MAX_PROCS ô, tất cả PS_FREE
  pub fn proc_job_new(x: &mut ipcwin::IpcApi) -> i64         // 0 khi lỗi
  pub fn proc_spawn_renderer(x: &mut ipcwin::IpcApi, pt: &mut ProcTable, job: i64,
                             exe: &str, rid: i32, extra: &str) -> i32   // slot, -1 khi lỗi
  pub fn proc_poll_exit(x: &mut ipcwin::IpcApi, pt: &ProcTable, slot: i32) -> i64  // -1 còn sống, khác: mã thoát
  pub fn proc_kill(x: &mut ipcwin::IpcApi, pt: &mut ProcTable, slot: i32)          // dùng cả cho proc đã chết
  pub fn proc_send(x: &mut ipcwin::IpcApi, pt: &mut ProcTable, slot: i32, frame: &Vec<u8>,
                   droppable: bool) -> bool                  // false chỉ khi ống gãy; khung bị bỏ vẫn trả true
  pub fn proc_on_pong(pt: &mut ProcTable, slot: i32)         // tx_acked = ping_at; ping_at = 0
  pub fn proc_find_pid(pt: &ProcTable, pid: i32) -> i32
  ```
- **Các bước:**
  1. `proc_job_new`: `CreateJobObjectW(0, 0)`. Buffer 144 byte toàn 0, LimitFlags ở @16 = 0x2000. `SetInformationJobObject(job, 9, buf, 144)` (K22). Lỗi thì log `ferbrowser: job-fail` và trả 0; khi đó host tự kill mọi proc lúc thoát.
  2. `proc_spawn_renderer`:
     1. Lấy ô PS_FREE đầu tiên; hết ô thì log `proc-table-full`, trả −1.
     2. `(r1, w1) = ipc_pipe_pair` (browser → renderer). `(r2, w2) = ipc_pipe_pair` (renderer → browser). `ipc_set_inherit(r1, true)`, `ipc_set_inherit(w2, true)`.
     3. `cmd = format!("\"{}\" --type=renderer --ipc-in={} --ipc-out={} --rid={}{}", exe, r1, w2, rid, extra)`. `extra` là `""` hoặc `" --debug-crash"`. Ghi bằng `win_words_put_wstr` vào buffer `win_words_new(8192)` (CreateProcessW cần buffer ghi được).
     4. STARTUPINFOW 104 byte, cb @0 = 104 (K15). `GetStdHandle(-11)` khác 0 và −1 thì dwFlags @60 = 0x100, hStdOutput @88, hStdError @96 = `GetStdHandle(-12)` (K23).
     5. `win_call(create_process, [0, cmd, 0, 0, 1, CREATE_NO_WINDOW, 0, 0, si, pi])` (10 đối số, K20). Lỗi thì đóng 4 đầu ống, log `spawn-fail`, trả −1.
     6. hProcess @0, hThread @8, pid @16 (K22). `AssignProcessToJobObject(job, hproc)` khi job ≠ 0. Đóng hThread, r1, w2.
     7. Điền ô: PS_STARTING, pid, rid, hproc, to = w1, from = r2, born = tick, còn lại 0 hoặc "". Log `ferbrowser: spawn rid=<rid> pid=<pid> slot=<s> ms=<thời gian gọi CreateProcessW>`.
  3. `proc_poll_exit`: `WaitForSingleObject(hproc, 0) == 0` thì `GetExitCodeProcess(hproc, sc)`. Mã 101 là panic (K10); bị job kill thì mã 0 (K22).
  4. `proc_kill`: `TerminateProcess(hproc, 1)`, đóng hproc, to, from; `shm_close` khi `shm_addr ≠ 0`; ô về PS_FREE, xóa các cột.
  5. `proc_send`, theo thứ tự:
     ```ferra
     let un = pt.tx_total[slot] - pt.tx_acked[slot];
     let n = frame.len() as i64;
     if droppable && un > 262144 { return true; }                 // Input move, ScrollTo
     if un + n + 12 > ipcwin::IPC_PIPE_SIZE { println!("ferbrowser: ipc-drop rid={} kind={}", ...); return true; }
     if un > 65536 && pt.ping_at[slot] == 0 {                     // 12 = cỡ khung Ping
         if !ipcwin::ipc_write_frame(x, pt.to[slot], &ipc::ipc_enc_ping(pt.rid[slot])) { return false; }
         pt.tx_total[slot] = pt.tx_total[slot] + 12; pt.ping_at[slot] = pt.tx_total[slot];
     }
     if !ipcwin::ipc_write_frame(x, pt.to[slot], frame) { return false; }
     pt.tx_total[slot] = pt.tx_total[slot] + n;
     return true;
     ```
     `ProcTable` là biến cục bộ của host, gán phần tử cột qua `&mut` một cấp nên giữ được (R1). Host gọi `proc_on_pong` khi nhận Pong. Vì renderer đọc khung theo thứ tự, lúc nó trả Pong thì mọi byte tới hết Ping đã được đọc, nên `tx_acked = ping_at` là chính xác.
  - ponytail: không dùng `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`. Chỉ luồng Browser spawn, tuần tự, và đóng đầu ống của con ngay sau spawn, nên con chỉ kế thừa đúng hai đầu ống (cộng stdout/stderr). Nâng cấp khi có luồng thứ hai cũng spawn.
- **Tham chiếu:** `LB:Libraries/LibWebView/ViewImplementation.cpp:5538` (ngưỡng crash, dùng ở 1.15). Spawn của LB qua `Process::spawn` + socket (chưa kiểm dòng; không áp dụng cho Windows).
- **Test:** `#[test] fn proc_table_slots()`: bảng mới có 32 ô PS_FREE, `proc_find_pid` trả −1. `#[test] fn proc_ack_math()`: gán tay `tx_total = 100000`, `ping_at = 70000`, gọi `proc_on_pong` → `tx_acked = 70000`, `ping_at = 0`. Spawn/kill/job chạy trong selftest (1.5).
- **Xong khi:** selftest: spawn → Ready ≤ 2 s; `proc_kill` → `proc_poll_exit` ≠ −1 trong ≤ 1 s; 50 vòng spawn/Ready/kill không để lại tiến trình (`Get-Process ferbrowser` chỉ còn 1); đóng handle job thì mọi renderer thoát trong ≤ 1 s.
- **Rủi ro:** rò handle. Đo `(Get-Process -Id <pid browser>).HandleCount` trước và sau 50 vòng, lệch ≤ 10. Antivirus làm spawn chậm thì spare (1.10) che phần đó.

#### 1.5 Renderer khung và `--selftest-ipc`
- **Phụ thuộc:** 1.1, 1.2, 1.3, 1.4
- **Ước lượng:** 6 giờ
- **File:** tạo `shell-windows/src/renderer.fer` (khung). Thêm `pub fn proc_selftest()` vào `proc.fer`. Sửa đầu `main()` (`main.fer:4974`, trước dòng println đầu tiên ở 4978). Thêm `mod renderer;`.
- **Thiết kế:**
  ```ferra
  // main.fer, đầu main(): quét cờ trước mọi println của browser.
  let args = std::env::args();
  let mut ai = 1;
  while ai < args.len() {
      if args[ai] == "--type=renderer" { renderer::renderer_main(&args); return; }
      if args[ai] == "--selftest-ipc" { proc::proc_selftest(); return; }
      ai += 1;
  }

  // renderer.fer
  pub fn renderer_main(args: &Vec<String>)
  // Cờ: --ipc-in=<handle> --ipc-out=<handle> --rid=<n> [--debug-crash]. Số đọc bằng persist::ps_parse_num (đã pub ở 0.1).
  ```
  - Vòng của khung renderer: đọc khung (`ipc_try_read_frame` trên `ipc-in`); kind −1 thì `return` (tiến trình thoát); Ping{n} thì gửi Pong{n}; kind khác thì bỏ qua (1.8 thêm). Không có khung thì `Sleep(4)` (`win_call1(x.sleep, 4)`).
  - Khởi động: `win_bootstrap()`; lỗi thì in `ferbrowser[r<rid>]: bootstrap failed` rồi `return`. `ipc_api`; thiếu hàm thì in tên rồi `return`. Gửi `Ready{pid}`. In `ferbrowser[r<rid>]: renderer-ready boot_ms=<từ đầu main>`.
  - Host in `ferbrowser: mark renderer-ready at=<now> nav=0 rid=<rid> ms=<now − born>` khi nhận Ready (1.10). Selftest in cùng số.
  - `proc_selftest()` in từng bước, cuối cùng `selftest ok` hoặc `selftest FAIL <bước>`. Không dùng mã thoát: `std::process::exit` chỉ có trên Linux (SPEC:522).
    1. `ready`: spawn rid 1, chờ Ready ≤ 5 s, in `ready ms=`.
    2. `ping`: Ping{7} → Pong{7} ≤ 5 s.
    3. `ipc`: trong cùng tiến trình, một cặp ống, ghi rồi đọc khung Navigate có html 500000 byte, in `ipc_ms=`.
    4. `px`: `shm_create` cho 1280×720, `shm_put_px` 921600 điểm, in `px_ms=`.
    5. `kill`: `proc_kill`, `proc_poll_exit` ≠ −1 trong ≤ 1 s.
    6. `pipe`: spawn rid 2, chờ Ready, đóng `to`; renderer phải thoát trong ≤ 2 s.
    7. `cycle`: 50 vòng spawn/Ready/kill, in `spawn_ready_ms_avg=` và lệch HandleCount.
    8. `job`: spawn rid 3, đóng handle job, renderer thoát trong ≤ 1 s.
- **Các bước:** 1. Sửa `main()`. 2. Khung renderer. 3. `proc_selftest`. 4. Build, chạy `shell-windows\target\ferbrowser.exe --selftest-ipc > st.log`.
- **Tham chiếu:** `main.fer:4974-4987` (thứ tự println và bootstrap của browser). `main.fer:4745-4754` (luồng app tự gọi `win_bootstrap`).
- **Test:** chạy selftest như trên; `st.log` có `selftest ok`. Chạy `ferbrowser.exe` không cờ: hành vi như trước (chưa spawn renderer nào ở task này).
- **Xong khi:** `selftest ok` 3 lần liền; `ready ms` ≤ 500; `ipc_ms` ≤ 5; `px_ms` ≤ 8.
- **Rủi ro:** `win_bootstrap` dò export bằng PE (`win32.fer:998` trở đi) nên tốn thời gian boot. Đo `boot_ms` ở bước này, đo lại ở 1.8 khi renderer nạp thêm font, icon, chứng chỉ gốc. `win_bootstrap` tự in `ferbrowser: bootstrap: …` (`win32.fer:1000`, `1006`, `1013`, `1101`, `1360`), không có `[r<rid>]`, nên mỗi renderer thêm khoảng 7 dòng như của browser vào log chung. Chấp nhận: script đo chỉ đọc dòng `mark` (R4).

#### 1.6 Tách `chrome.fer` khỏi `main.fer`
- **Phụ thuộc:** không. Làm sau Đợt 0 để không đụng các chỗ 0.1, 0.2 vừa sửa.
- **Ước lượng:** 6 giờ
- **File:** tạo `shell-windows/src/chrome.fer`. Sửa `main.fer`: thêm `mod chrome;` sau dòng 35, cắt các khối dưới đây.
- **Thiết kế:**
  - Chỉ cắt-dán và thêm `pub`. Không đổi tên, không sửa thân hàm. Chỗ gọi trong main.fer giữ tên trần (K27). Đường dẫn `win32::…`, `theme::…`, `persist::…`, `pages::…`, `ferbrowser::…` trong thân hàm giữ nguyên (module anh em, K5). main.fer không có `use` nào (dòng 1-37 chỉ có chú thích và `mod`).
  - Đã kiểm trên `aade22d`: main.fer có 155 hàm. 116 hàm "MOVE" không gọi hàm "STAY" nào và không đụng `Page` (quét thân từng hàm bằng grep, chỉ gặp chữ "page" trong chú thích của `sh_normalize_input`). Danh sách đủ ở `%TEMP%\fbprobe01\split.txt` (dòng `MOVE|STAY <dòng> <tên>`).
  - Chuyển sang chrome.fer, thêm `pub`:
    - 59 hằng ở `main.fer:38-114`.
    - `struct Shell` (130-221), `struct FetchRes` (1064-1069). Field không cần `pub` (K5). Literal `Shell {` trong `sh_shell_new` đi cùng hàm.
    - 116 hàm MOVE (số là dòng ở `aade22d`):
      - Khung, tiện ích (15): `sh_shell_new:258`, `sh_log_t:390`, `sh_starts_with:398`, `sh_apply_theme:416`, `sh_i32_string:431`, `sh_sx:435`, `sh_ez:440`, `sh_lvw:445`, `sh_lvh:449`, `sh_clamp:453`, `sh_wall_now:1210`, `sh_lw:1368`, `sh_lh:1372`, `sh_scale:1378`, `sh_ends_with:3850`.
      - Vẽ (28): `sh_fb_resize:468`, `sh_px:477`, `sh_blend_px:490`, `sh_fill_rect_p:517`, `sh_fill_rect:552`, `sh_rect:565`, `sh_line_p:579`, `sh_line:614`, `sh_cov:623`, `sh_corner:635`, `sh_rrect_p:658`, `sh_rrect:678`, `sh_rring:688`, `sh_hex_val:693`, `sh_icons_load:704`, `sh_icon:748`, `sh_spinner:780`, `sh_text_w:808`, `sh_metric:823`, `sh_text_p:838`, `sh_text:950`, `sh_fit:971`, `sh_tail_fit:1000`, `sh_gdi_prefill:1494`, `sh_mix:2501`, `sh_shadow_p:2518`, `sh_shadow:2542`, `sh_mul_px:3568`.
      - Trang nội bộ (14): `sh_escape_html:1024`, `sh_about_html:1043`, `sh_error_html:1047`, `sh_normalize_input:1072`, `sh_page_vars:1117`, `sh_is_newtab:1133`, `sh_newtab_html:1137`, `sh_icon_data_url:1167`, `sh_side_icon:1227`, `sh_hist_vars:1233`, `sh_history_html:1240`, `sh_bookmarks_html:1249`, `sh_error_page:1258`, `sh_fetch_local:1271`.
      - Lịch sử, state (7): `sh_hist_push:1698`, `sh_state_path:1719`, `sh_state_load:1727`, `sh_state_save:1765`, `sh_hlog_add:1795`, `sh_is_bookmarked:2470`, `sh_toggle_bookmark:2481`.
      - Chrome, menu (19): `sh_tab_w:2342`, `sh_hit:2350`, `sh_draw_url:2421`, `sh_tool_btn:2459`, `sh_menu_div:2550`, `sh_menu_y:2558`, `sh_menu_h:2578`, `sh_menu_x:2582`, `sh_menu_top:2586`, `sh_menu_enabled:2590`, `sh_menu_row_on:2594`, `sh_menu_row_of:2598`, `sh_menu_hit:2608`, `sh_menu_label:2649`, `sh_menu_key:2664`, `sh_menu_icon:2675`, `sh_draw_menu:2690`, `sh_compose_chrome:2786`, `sh_addr_backspace:4415`.
      - Cửa sổ (9): `sh_blit:3051`, `sh_dump:3136`, `sh_update_window_title:3183`, `sh_arg_bg:3222`, `sh_create_window:3234`, `sh_set_dims:3339`, `sh_dpi_scale:3354`, `sh_read_client:3384`, `sh_focus_addr:3423`.
      - Find bar (7): `sh_find_close:3438`, `sh_find_bx:3534`, `sh_find_by:3538`, `sh_find_hit:3543`, `sh_draw_find_marks:3585`, `sh_find_btn:3612`, `sh_draw_find:3625`.
      - Tải xuống (17): `sh_dl_add:3672`, `sh_dl_active:3680`, `sh_dl_pct:3693`, `sh_dl_rows:3710`, `sh_dl_row_h:3715`, `sh_dl_list_h:3719`, `sh_dl_h:3733`, `sh_dl_x:3737`, `sh_dl_y:3741`, `sh_dl_row_y:3745`, `sh_dl_hit:3755`, `sh_fmt_size:3787`, `sh_dl_info:3801`, `sh_dl_icon:3836`, `sh_dl_activate:3858`, `sh_dl_ring:3886`, `sh_draw_dl:3920`.
    - `sh_mark_at`, `sh_mark` (0.1).
  - Ở lại main.fer: `struct Page` (117-128), `sh_has_content` (0.1) và 39 hàm STAY: `sh_page_blank:223`, `sh_raster:1447`, `sh_raster_scroll:1519`, `sh_render_active:1583`, `sh_load_status:1645`, `sh_print_console:1689`, `sh_navigate:1814`, `sh_navigate_inner:1824`, `sh_go_back:2025`, `sh_go_forward:2041`, `sh_new_tab:2057`, `sh_close_tab:2081`, `sh_switch_tab:2121`, `sh_scroll_to:2138`, `sh_element_ancestor:2167`, `sh_node_at:2183`, `sh_ancestor_href:2222`, `sh_link_at:2242`, `sh_follow_link:2250`, `sh_viewport_click:2290`, `sh_compose:2936`, `sh_frame:3109`, `sh_dpi_poll:3367`, `sh_apply_resize:3402`, `sh_find_run:3449`, `sh_find_open:3492`, `sh_find_goto:3501`, `sh_find_click:3520`, `sh_zoom_set:4012`, `sh_zoom_step:4032`, `sh_menu_activate:4075`, `sh_on_click:4112`, `sh_on_key:4202`, `sh_find_char:4436`, `sh_on_char:4461`, `sh_handle_message:4508`, `sh_app_main:4745`, `sh_forwarded:4963`, `main:4974`. 1.8 chuyển 12 hàm trong số này sang renderer.fer. 1.10 thay 24 hàm bằng host.fer và xóa `sh_app_main`.
  - Hai hàm mới trong chrome.fer, tách từ hàm STAY để host dùng ở 1.10:
    ```ferra
    // Thân = main.fer:2989-3044 (find marks, thanh cuộn, status, find bar, tải xuống, menu).
    // Đầu hàm thêm `let t = sh.active; let lvh = sh_lvh(&*sh);` (thay 2943, 2947).
    // `page.page_h` ở 2997-3002 đổi thành `doc_h`. Đoạn này không dùng field nào khác của Page.
    pub fn sh_compose_over(sh: &mut Shell, font: &ferbrowser::font::Font, doc_h: i32)

    // Thân = main.fer:1933-1941: fer://lich-su (sh_history_html cần &mut), fer://dau-trang, sh_fetch_local.
    pub fn sh_fetch_internal(sh: &mut Shell, url: &str) -> FetchRes
    ```
    `sh_compose` giữ 2941-2988 rồi gọi `sh_compose_over(&mut *sh, font, page.page_h)`. `sh_navigate_inner` giữ `is_hist`, `is_bm` (1933-1934, còn dùng ở 1953) và thay 1935-1941 bằng `let r = sh_fetch_internal(&mut *sh, &url);`.
- **Các bước:**
  1. Trên HEAD sau Đợt 0, sinh lại danh sách: `grep -n "^fn \|^pub fn " shell-windows/src/main.fer`. Tên phải khớp đủ danh sách trên (số dòng lệch vì Đợt 0). Quét lại "MOVE không gọi STAY": với từng hàm MOVE, grep tên các hàm STAY + `(` trong thân; phải ra rỗng.
  2. Cắt từ dưới lên (dòng lớn trước) để số dòng phía trên không lệch. Dán vào chrome.fer theo nhóm.
  3. Thêm `pub` cho từng item. Build `cd shell-windows; ferra build --target windows-x86_64`. Lỗi "is private to module `chrome`" chỉ đúng item quên `pub` (K27).
  4. Tách `sh_compose_over`, `sh_fetch_internal`.
  5. `ferra test`, chạy tay.
- **Tham chiếu:** K5, K27. SPEC:501 (trùng tên trần giữa module là mơ hồ; ở đây chỉ di chuyển nên không có trùng).
- **Test:**
  - `cd shell-windows; ferra test` xanh.
  - Tay, cùng lệnh trước và sau khi tách: drive-bg counter 3 click (0.2) và `https://example.com/`. Kỳ vọng cùng tập dòng `mark` (chỉ khác `at`), cùng `dumped … title=[…]`. Không so byte ảnh (caret nháy).
- **Xong khi:** main.fer còn `mod`, `Page`, `sh_has_content` và 39 hàm STAY, không còn hằng. chrome.fer có 120 `pub fn` (116 + `sh_mark_at`, `sh_mark`, `sh_compose_over`, `sh_fetch_internal`). Hai test trên đạt.
- **Rủi ro:** diff lớn nhưng chỉ là di chuyển. Review bằng cách so tổng số dòng hai file với main.fer cũ. Lùi: tách 2 lần (hằng + Shell + vẽ trước, phần còn lại sau).

#### 1.7 `history.fer`: session history theo tab
- **Phụ thuộc:** không
- **Ước lượng:** 5 giờ
- **File:** tạo `shell-windows/src/history.fer`. Thêm `mod history;`.
- **Thiết kế:**
  ```ferra
  pub const HIST_MAX: i32 = 32;   // = MAX_HIST (main.fer:40)

  // Biến cục bộ `hist` của host_main (R1). Entry i của tab t ở chỉ số phẳng t*HIST_MAX + i.
  pub struct SessionHistory {
      url: Vec<String>, title: Vec<String>,
      state: Vec<String>,    // JSON của history.state; "" = null
      scroll_y: Vec<i32>,    // px logic, cập nhật từ FramePresented
      doc_id: Vec<i32>,      // cùng doc_id = cùng document (pushState); 0 = ô trống
      len: Vec<i32>,         // theo tab
      index: Vec<i32>,       // theo tab, entry hiện tại
  }
  pub fn hist_new(tabs: i32) -> SessionHistory     // cột phẳng tabs*HIST_MAX ô rỗng; len, index = 0
  pub fn hist_at(t: i32, i: i32) -> i32            // t*HIST_MAX + i
  pub fn hist_push(h: &mut SessionHistory, t: i32, url: &str, title: &str, state: &str, doc_id: i32)
  pub fn hist_replace(h: &mut SessionHistory, t: i32, url: &str, title: &str, state: &str, doc_id: i32)
  pub fn hist_target(h: &SessionHistory, t: i32, delta: i32) -> i32   // index + delta; ngoài [0, len) thì -1
  pub fn hist_go(h: &mut SessionHistory, t: i32, i: i32)
  pub fn hist_set_scroll(h: &mut SessionHistory, t: i32, y: i32)      // entry hiện tại
  pub fn hist_set_title(h: &mut SessionHistory, t: i32, title: &str)  // entry hiện tại
  pub fn hist_clear_tab(h: &mut SessionHistory, t: i32)
  pub fn hist_tab_remove(h: &mut SessionHistory, t: i32, count: i32)  // dời tab t+1..count-1 lên một ô
  ```
  - `hist_push` giữ luật của `sh_hist_push` (`main.fer:1698-1715`): bỏ các entry sau `index`; đầy (len == HIST_MAX) thì dời trái một ô; thêm vào cuối với scroll 0; `index = len - 1`.
  - `hist_replace`: len 0 thì như push. Không thì ghi đè entry hiện tại; doc_id khác doc_id cũ thì scroll về 0.
  - `hist_tab_remove` chép như vòng dời cột của `sh_close_tab` (`main.fer:2092-2104`), rồi `hist_clear_tab(count - 1)`.
  - Khác bản cũ: `hist_pos` cũ bắt đầu −1 (`main.fer:2071-2072`). Ở đây len 0, index 0. Host chép `len`, `index` của từng tab vào `sh.hist_len`, `sh.hist_pos` trước mỗi lần compose (`h_sync_view`, 1.10), nên `main.fer:2850-2851` (`can_back = hist_pos > 0`, `can_fwd = hist_pos < hist_len - 1`) vẫn đúng: len 0 thì cả hai false.
  - Đổi tên so với REWRITE:384-386: tiền tố `hist_*` vì `sh_hist_push` đã có ở chrome.fer (R2, SPEC:501). Mọi hàm nhận thêm tham số tab `t`.
  - `Shell.hist` (145, khởi tạo 262, literal 310) và `sh_hist_push` bị xóa ở 1.10, khi không còn ai gọi.
- **Các bước:** 1. Struct, `hist_new`, `hist_at`. 2. Các hàm còn lại. 3. Test.
- **Tham chiếu:** `LB:Libraries/LibWebView/SessionHistory.h:25-26`. `main.fer:1698-1715`, `2092-2104`.
- **Test (`cd shell-windows; ferra test hist_`):**
  - `hist_push_basic`: push a, b, c vào tab 0 → len 3, index 2, `url[hist_at(0, 1)]` = "b".
  - `hist_cuts_forward`: push a, b, c; `hist_go(0, 0)`; push d → len 2, entry 1 = "d".
  - `hist_replace_keeps_doc`: push a (doc 1), `hist_set_scroll(300)`; replace "a?x" doc 1 → scroll 300; replace "b" doc 2 → scroll 0.
  - `hist_target_bounds`: len 3, index 1: delta −1 → 0, +1 → 2, −2 → −1, +2 → −1, 0 → 1.
  - `hist_full_shifts`: push u0..u32 (33 lần) → len 32, entry 0 = "u1", index 31.
  - `hist_tab_remove`: tab 0 "a", tab 1 "b", tab 2 "c"; `hist_tab_remove(h, 1, 3)` → tab 1 là "c", tab 2 len 0.
  - `hist_scroll_title`: `hist_set_scroll`, `hist_set_title` chỉ đổi entry hiện tại.
- **Xong khi:** 7 test xanh.
- **Rủi ro:** thấp. Logic thuần, không Win32.

#### 1.8 Renderer: tải trang, vẽ, gửi khung
- **Phụ thuộc:** 1.5, 1.6
- **Ước lượng:** 13 giờ
- **File:** sửa `renderer.fer`, `proc.fer` (selftest). Chuyển từ main.fer sang renderer.fer, thêm `pub`: `struct Page` (117-128), `sh_has_content` (0.1) và 12 hàm STAY: `sh_page_blank:223`, `sh_raster:1447`, `sh_raster_scroll:1519`, `sh_render_active:1583`, `sh_load_status:1645`, `sh_print_console:1689`, `sh_scroll_to:2138`, `sh_element_ancestor:2167`, `sh_node_at:2183`, `sh_ancestor_href:2222`, `sh_link_at:2242`, `sh_find_run:3449`. `sh_app_main` cũ vẫn gọi được chúng bằng tên trần (K27) tới khi bị xóa ở 1.10.
- **Thiết kế:**
  - Renderer dùng lại `chrome::Shell` làm trạng thái vẽ: `sh_shell_new(api, true)` (tham số thứ hai là `load_ca`, `main.fer:258`; renderer cần chứng chỉ gốc), `tab_count` 1, `active` 0. Font như `main.fer:4761-4763` (`fnt_load_ext`, `fnt_ext_set_gdi`, `sh_gdi_prefill`). Icon (`sh_icons_load`, 4764) chỉ nạp ngay trước lần đầu dựng trang lỗi, khi `sh.ico_key.len() == 0` (field ở 158): `sh_error_page` cần icon (`sh_icon_data_url` ở 1262). ponytail: Shell mang nhiều field thừa (tab strip, menu, tải xuống). Nâng cấp: struct `RState` riêng.
  - Trạng thái renderer, biến cục bộ `rv` của `renderer_main` (ngoài cùng, scalar được, R1):
    ```ferra
    struct RView {
        rid: i32, pid: i32, nav_id: i32, restore_y: i32,
        shm_gen: i32, shm_cap: i32, buf: i32,
        inp: i64, outp: i64, shm_h: i64, shm_addr: i64, last_present: i64,
        committed: bool, stop: bool, crash_ok: bool, dirty: bool, dead: bool,
        user_scrolled: bool, hand: bool,
        last_title: String, last_href: String, jar_text: String,
    }
    fn r_mark(rv: &RView, label: &str, extra: &str)    // ferbrowser[r<rid>]: mark <label> at=<now> nav=<nav_id> <extra> (R4)
    fn r_send(x: &mut ipcwin::IpcApi, rv: &mut RView, frame: &Vec<u8>)   // ghi ra outp; gãy thì rv.dead = true
    fn r_present(x: &mut ipcwin::IpcApi, rv: &mut RView, sh: &mut Shell, page: &Page)
    fn r_after_js(x: &mut ipcwin::IpcApi, rv: &mut RView, sh: &mut Shell, page: &mut Page, font: &ferbrowser::font::Font)
    fn r_drain(x: &mut ipcwin::IpcApi, rv: &mut RView, sh: &mut Shell, page: &mut Page, font: &ferbrowser::font::Font)
    fn r_navigate(x: &mut ipcwin::IpcApi, rv: &mut RView, sh: &mut Shell, page: &mut Page, font: &ferbrowser::font::Font, m: &ipc::NavigateMsg)
    fn r_on_frame(x: &mut ipcwin::IpcApi, rv: &mut RView, sh: &mut Shell, page: &mut Page, font: &ferbrowser::font::Font, r: &mut ipc::IpcIn)
    ```
  - Renderer được phép chặn ở `WriteFile` khi browser đọc chậm. Không có vòng chờ chéo: browser không bao giờ chặn khi ghi (điều tiết 1.4).
  - `r_on_frame` theo kind:

    | kind | Xử lý |
    |---|---|
    | 2 CookieSnapshot | `rv.jar_text = text` |
    | 3 Navigate | `rv.nav_id == 0`: `r_navigate`. Không thì log `ferbrowser[r<rid>]: second-navigate`, bỏ qua (mỗi document một renderer) |
    | 4 Stop | nav_id khớp: `rv.stop = true` |
    | 5 SetViewport | `sh.cw`, `sh.ch`, `sh.sc`, `sh.zoom` = payload; `sh_set_dims(&mut sh)` (`main.fer:3339-3350` tính `vp_w`, `vp_h` từ `cw`, `ch`, `sc`). Đã commit thì vẽ lại (1.9) |
    | 6 Input, 7 ScrollTo, 8 FindInPage | 1.9 |
    | 9 Ping | gửi `Pong{n}` |
    | 11 TraverseSameDoc | 1.12 |
    | 12 DumpDom | `std::fs::write(path, web_page_serialize(&page.wp))`, như `main.fer:1986-1989` và `4872-4877` |
    | khác | log `ferbrowser[r<rid>]: ipc-unknown kind=`, bỏ qua |

  - `r_navigate(m)`, chép thứ tự từ `sh_navigate_inner` và bỏ phần chrome:
    1. `rv.nav_id = m.nav_id; rv.restore_y = m.restore_y`.
    2. `sh.theme_mode = m.flags & 1` (0 sáng, 1 tối) rồi `sh_apply_theme` (`main.fer:416-429`). Theme chỉ ảnh hưởng trang lỗi do renderer dựng.
    3. `m.html ≠ ""` (trang nội bộ, host đã dựng): `page.wp = web_page_from_html(&m.html, &m.url, sh_lw as f64, sh_lh as f64, PUMP_MS)` như `main.fer:1946-1952`. `flags` bit1 thì `web_page_load_finish(&mut page.wp, 0)` (1953-1955). `base_status = "built-in page"`. `final_url = m.url`.
    4. `m.html == ""` (mạng): như `main.fer:1879-1928`. Jar dựng từ snapshot: `let mut jar = net_jar_new(); net_jar_load(&mut jar, &rv.jar_text, true, NET_JAR_MAX); net_jar_set_log(&mut jar, true); client.jar = jar; client.profile_dir = String::from("");` (gán cả field một lần như 1882, R1; hàm jar ở 1.13; `profile_dir` rỗng để renderer không ghi profile khi có `FERBROWSER_PROFILE`, net.fer:1080-1083, 2289-2291). Lỗi: như 1889-1906 (`sh_error_page(&*sh, &url, &detail)`, `from_html`, `load_finish(0)`), URL là URL gốc, `flags` bit0 = 1. Thành công: `final_url`, `base_status` như 1907-1928.
    5. `sh.tab_url[0] = final_url; sh.tab_scroll[0] = 0`. `m.state ≠ ""` thì `web_page_set_history(&mut page.wp, &final_url, &m.state)` (1.12).
    6. `sh_render_active` (ghi `sh.tab_title[0]`, 1628-1633). Gửi `NavCommitted{nav_id, flags, final_url, sh.tab_title[0], base_status}`. `rv.committed = true`. `rv.last_title = tab_title[0]`.
    7. `restore_y ≥ 0`: `sh_scroll_to(restore_y)`, `r_mark("restore", "want=<restore_y> got=<tab_scroll[0]>")`.
    8. `r_present`, `r_after_js`, `r_drain`.
    9. Chỉ nhánh mạng, mỗi pha kiểm `rv.stop` và `rv.dead` trước: `web_page_load_images` → render → `r_present` → `r_after_js` → `r_drain` → `web_page_load_scripts(PUMP_MS)` → render → `restore_y ≥ 0 && !user_scrolled` thì cuộn lại và mark `restore` lần nữa → `r_present` → `r_after_js`.
    10. Mốc `load`: `at = web_page_load_fired_ms(&page.wp)` (0.1); 0 thì now và thêm `nofire=1`.
    11. Gửi `LoadFinished{nav_id, status}`: `status = sh_load_status(&page, &base_status)`, hoặc `"Stopped"` khi `rv.stop` (chuỗi trạng thái hiện có đều tiếng Anh, ví dụ `"Loading "` ở 1857).
  - Mốc: host phát `nav-start`, `nav-commit`, `first-paint`, `first-contentful-paint`, `input-frame`, `stall`, `renderer-ready`, `nav-cancel`. Renderer phát `restore`, `load` (cùng `nav=` vì `nav_id = sh.nav_seq` của host, 1.11).
  - `r_after_js`, gọi sau mọi chỗ JS có thể đã chạy (sau `from_html`, sau từng pha, sau pump, sau input). Thứ tự:
    1. `sh_print_console(&mut page, rv.crash_ok)` (0.2).
    2. Cookie: `web_page_take_cookie_log` → `CookiesChanged` theo lô ≤ 64 cặp (1.13).
    3. History: `web_page_take_history_ops` → `SameDocNav` / `HistoryGo` (1.12).
    4. `web_page_take_nav_url` ≠ "" → `RequestNavigate{url}` (thay `main.fer:2010-2022`; host giới hạn độ sâu, 1.10).
    5. `web_page_mutations(&page.wp) ≠ page.mutations` → `sh_render_active`, `rv.dirty = true` (như 4899-4934). ponytail: bỏ status "JavaScript updated the page". Nâng cấp: message `StatusChanged`.
    6. `sh.tab_title[0] ≠ rv.last_title` → `TitleChanged`, cập nhật `last_title`.
  - Vòng chính sau `Ready`:
    ```ferra
    loop {
        let mut n = 0;
        while n < 64 {
            let mut r = ipcwin::ipc_try_read_frame(&mut x, rv.inp);
            if r.kind == 0 { break; }
            if r.kind < 0 { return; }                    // -1 ống gãy, -2 len sai: browser đã đi, thoát
            r_on_frame(&mut x, &mut rv, &mut sh, &mut page, &font, &mut r);
            n += 1;
        }
        if rv.dead { return; }
        if rv.committed && ferbrowser::webhost::web_page_pending_timers(&page.wp) > 0 {
            ferbrowser::webhost::web_page_pump(&mut page.wp, 0);   // K19: chỉ timer đã tới hạn
            r_after_js(&mut x, &mut rv, &mut sh, &mut page, &font);
        }
        let now = std::time::unix_now_millis();
        if rv.dirty && now - rv.last_present >= 16 { r_present(&mut x, &mut rv, &mut sh, &page); }
        if n == 0 { let _s = win32::win_call1(x.sleep, 4); }
    }
    ```
  - `r_present`: chưa commit thì return. `need = shm_cap_for(sh.vp_w, sh.vp_h)`; −1 thì log `present-too-big`, return. `rv.shm_cap < need`: `shm_gen += 1`, `shm_create(x, &shm_name(pid, shm_gen), need)`, gửi `ShmReplaced{name, need}`, rồi mới `shm_close` mapping cũ (browser giữ handle riêng nên an toàn), `rv.buf = 0`. `shm_put_px(addr, cap, rv.buf, &page.px, vp_w, vp_h)`. Gửi `FramePresented{flags, vp_w, vp_h, sh.tab_scroll[0], page.page_h}` với `flags = rv.buf + if sh_has_content(&page) { 2 } else { 0 }`. `rv.buf = 1 - rv.buf; rv.dirty = false; rv.last_present = now`.
  - `r_drain` (giữa các pha tải): đọc tối đa 64 khung. Xử lý Ping, Stop, SetViewport, ScrollTo như `r_on_frame`. Input và FindInPage trong lúc tải bị bỏ. ponytail: bỏ input khi renderer đang tải (bản cũ còn khóa cả trình duyệt). Nâng cấp: hàng đợi input xử lý sau pha.
- **Các bước:**
  1. Chuyển `Page` và 13 hàm sang renderer.fer, build, chạy luồng cũ như trước.
  2. `RView`, `r_mark`, `r_send`, khởi động (Shell, font).
  3. `r_on_frame` cho 2, 3, 4, 5, 9, 12. `r_navigate`. `r_present`. `r_after_js` (bước 2, 3 để trống tới 1.12, 1.13).
  4. Thêm 3 bước selftest. Build, chạy.
- **Tham chiếu:** REWRITE:353 (giữ chuỗi `load_early` → render → `load_images` → `load_scripts` → pump). `main.fer:1879-1991`, `4899-4934`. `LB:Libraries/LibWeb/HTML/LocalNavigable.cpp:1755`, `:1772` (trang lỗi dựng trong renderer).
- **Test:** `proc_selftest` thêm 3 bước, mỗi bước spawn renderer mới, gửi `SetViewport{1280, 720, 100, 100}`, `CookieSnapshot{""}`, `Navigate`:
  - `nav`: `https://example.com/`. Kỳ vọng: `NavCommitted` có title "Example Domain"; ít nhất một `FramePresented` có bit1 = 1 và `doc_h > 0`; `LoadFinished` ≤ 15 s.
  - `nav-err`: `http://127.0.0.1:1/`. Kỳ vọng: `NavCommitted` có bit0 = 1, url đúng URL gốc.
  - `nav-html`: html `<title>t</title><p>x</p>`, flags bit1. Kỳ vọng: title "t", `LoadFinished`.
  - Selftest in `boot_ms=` (từ spawn tới Ready) và Working Set của renderer sau `nav` (`GetProcessMemoryInfo` chưa có trong IpcApi; đo tay bằng `(Get-Process -Id <pid>).WorkingSet64` trong lúc selftest chờ 5 s ở cuối bước `nav`).
- **Xong khi:** 3 bước selftest pass 3 lần liền; `boot_ms` ≤ 500; Working Set ≤ 200 MB.
- **Rủi ro:** nạp chứng chỉ gốc (`load_ca`) và font làm boot chậm. Lùi: nạp CA lười khi gặp https đầu tiên; spare (1.10) che thời gian boot.

#### 1.9 Renderer: input, cuộn, find
- **Phụ thuộc:** 1.8. Song song với 1.10. Phía host của bảng dưới được viết trong 1.10.
- **Ước lượng:** 8 giờ
- **File:** sửa `renderer.fer`. Không xóa bản cũ trong main.fer (1.10 xóa).
- **Thiết kế:**
  - Hai hàm chép từ main.fer, đổi "gọi navigate" thành "trả URL":
    ```ferra
    // Chép sh_follow_link (main.fer:2250-2283). "#…" trả "" (ponytail như 2256-2262: chưa cuộn tới anchor;
    // nâng cấp: tìm id rồi sh_scroll_to). Có scheme (dấu ':' trước '/') trả href. Còn lại resolve theo tab_url[0].
    fn r_link_target(sh: &Shell, href: &str) -> String
    // Chép sh_viewport_click (main.fer:2290-2338). Trả URL cần điều hướng, "" nếu không có.
    // Chỗ gọi sh_follow_link(href) thành `return r_link_target(&*sh, &href)`; chỗ gọi sh_navigate(nav) thành `return nav`.
    // Nhánh mutations (2326-2334): render, rv.dirty, bỏ status.
    fn r_viewport_click(sh: &mut Shell, page: &mut Page, font: &ferbrowser::font::Font, x: i32, y: i32) -> String
    ```
  - Renderer nhận (chỉ xử lý khi `rv.committed`; trong lúc tải xem `r_drain`, 1.8):

    | Message | Xử lý | Chép từ |
    |---|---|---|
    | Input typ 1 (click) | `u = r_viewport_click(x, y)`; `r_after_js`; `u ≠ ""` thì `RequestNavigate{u}` | `main.fer:2290-2338` |
    | Input typ 3 (move) | `href = sh_link_at(&sh, &page, x, y)`; `(href ≠ "") ≠ rv.hand` hoặc `href ≠ rv.last_href` thì `CursorChanged{hand, href}` | `main.fer:4662-4668` |
    | Input typ 5, key 13 | `page.focus ≥ 0`: `web_page_enter` như 4356-4366, rồi `r_after_js` (lo `take_nav_url` và vẽ lại) | `main.fer:4356-4366` |
    | Input typ 6 | `page.focus ≥ 0`: `web_page_input_edit(&mut page.wp, page.focus, if key == 8 { -1 } else { key })`, `sh_render_active`, `rv.dirty = true`, `r_after_js` | `main.fer:4465-4470` |
    | ScrollTo{rel, y} | `target = if rel == 1 { sh.tab_scroll[0] + y } else { y }`; `sh_scroll_to` (tự kẹp); `rv.user_scrolled = true`; `rv.dirty = true` | `main.fer:2138-2163` |
    | SetViewport đổi zoom | giữ vị trí tương đối: `old_h`, `old_scroll`, render, `target = old_scroll * page_h / old_h`, `sh_scroll_to` | `main.fer:4017-4024` |
    | SetViewport còn lại | `sh_set_dims`, `sh_render_active`, `rv.dirty = true` | |
    | FindInPage{text} | `sh.find_q = text`; `sh_find_run(&mut sh, &page, &font)`; gửi `FindResult{n, (find_x[i]·100) as i32, …}`, n ≤ 2000. text "" thì n = 0 | `main.fer:3449-3490` |

  - Host gửi (viết trong h_* ở 1.10). Tọa độ là px logic, gốc ở góc trên-trái viewport:

    | Sự kiện host | Điều kiện (giữ như cũ) | Gửi tới act của tab đang hiện | Thay chỗ |
    |---|---|---|---|
    | Click viewport | như `sh_on_click` tới 4191 | Input 1 (x, y − CHROME_H) | `main.fer:4191-4197` |
    | Di chuột trong viewport | throttle 40 ms (4659), vùng như 4662 | Input 3, `droppable` = true | `main.fer:4663-4668`. Ngoài viewport: `hover_href` về "" và poke SH_HAND như 4683-4690 |
    | Enter | `!addr_focus && !find_open && !menu_open` | Input 5 key 13 | `main.fer:4356-4366` (host không biết `page.focus`, renderer kiểm) |
    | WM_CHAR | `!addr_focus`, không find/menu, ký tự lọc như 4465 | Input 6 | `main.fer:4465-4470` |
    | PageDown, Space / PageUp | như 4384-4407 | ScrollTo rel +(lhv − 48) / −(lhv − 48) | `main.fer:4384-4407` |
    | Mũi tên xuống / lên | | ScrollTo rel +48 / −48 | |
    | Home / End | | ScrollTo abs 0 / abs 2147483647 (renderer kẹp) | |
    | Lăn chuột (không Ctrl, không trên panel tải xuống) | như 4694-4708 | ScrollTo rel −delta·72/120·100/zoom, `droppable` = true | `main.fer:4709-4715` |
    | Click thanh cuộn | như 4162-4189, dùng `fr_doc_h`, `fr_scroll` thay `page.page_h`, `tab_scroll` | ScrollTo rel ±(lh − 48) | `main.fer:4162-4189` |

  - Find phía host: `h_find_open` (như 3492-3498) và `h_find_char` (như 4436-4459) gửi `FindInPage{sh.find_q}`. `h_find_char` đặt `hs.find_jump = true` (bản cũ gọi `sh_find_goto(0)` sau khi gõ). Nhận `FindResult` (act, tab đang hiện, `find_open`): `sh.find_x/y/w/h` = giá trị / 100.0, `find_cur = 0`, dirty; `find_jump` thì `h_find_goto(0)` và `find_jump = false`. `h_find_goto(k)` như 3501-3518: `k` mod n; `y = find_y[k] as i32`; `y < scroll + 8 || y + 24 > scroll + vph` thì ScrollTo abs `y − vph/3`. `h_find_click` như 3520-3532 (40 lùi, 41 tới, 42 đóng). Enter/Shift+Enter trong find như 4373-4379. Space khi find mở không cuộn (4380-4382).
- **Các bước:** 1. `r_link_target`, `r_viewport_click`. 2. Bảng renderer. 3. Selftest thêm bước. 4. Chạy tay sau khi 1.10 xong.
- **Tham chiếu:** `LB:Services/WebContent/WebContentServer.ipc:181-182` (key_event, mouse_event).
- **Test:**
  - Selftest thêm bước `input`: renderer với html `<a href="http://x.test/">link</a>` (bit1): Input 3 lên vị trí chữ → `CursorChanged` hand 1; Input 1 → `RequestNavigate{http://x.test/}`. Bước `find`: html có 3 chữ "ferra", `FindInPage{ferra}` → `FindResult` n = 3. Bước `scroll`: html cao 4000 px, ScrollTo abs 500 → `FramePresented` có `scroll_y` 500; ScrollTo abs 2147483647 → `scroll_y = doc_h − vp_h` (logic).
  - Tay (sau 1.10): counter (`click:400,300` 3 lần → `count=3`); ô nhập trên trang nhận chữ (`char:abc`); wheel cuộn; Ctrl+F gõ chữ thì nhảy tới kết quả.
- **Xong khi:** selftest `input`, `find`, `scroll` pass; 4 kiểm tra tay đạt.
- **Rủi ro:** tọa độ lệch khi `sc ≠ 100`. Mọi tọa độ trên dây là px logic, renderer tự nhân `sc` và zoom như code cũ. Kiểm thêm một lần với `--scale=150`.

#### 1.10 `host.fer`: luồng Browser
- **Phụ thuộc:** 1.6, 1.7, 1.8
- **Ước lượng:** 14 giờ
- **File:** tạo `shell-windows/src/host.fer`. Sửa `main.fer:5007` thành `let app = std::thread::spawn(host::host_main, shared_addr);`. Xóa `sh_app_main` và 24 hàm STAY ở bảng dưới, `Shell.hist` (145, 262, 310), `sh_hist_push`. Sau task này main.fer chỉ còn các dòng `mod`, `sh_forwarded`, `main`.
- **Thiết kế:**
  ```ferra
  pub const NAV_NORMAL: i32 = 0;     // push entry mới
  pub const NAV_REPLACE: i32 = 1;
  pub const NAV_RELOAD: i32 = 2;     // giữ entry và doc_id
  pub const NAV_TRAVERSE: i32 = 3;   // Back/Forward/khôi phục phiên tới entry pend_target
  pub const CRASH_MAX: i32 = 5;      // LB:Libraries/LibWebView/ViewImplementation.cpp:5538

  // Biến cục bộ `hs` của host_main (ngoài cùng, scalar được, R1). Cột theo tab, MAX_TABS phần tử.
  pub struct BrowserHost {
      act: Vec<i32>, pend: Vec<i32>, prev: Vec<i32>,   // slot trong ProcTable, -1 = không có
      pend_nav: Vec<i32>, pend_kind: Vec<i32>, pend_target: Vec<i32>, pend_doc: Vec<i32>,
      load_nav: Vec<i32>,      // nav_id đã commit, chưa LoadFinished; 0 = xong
      crash_count: Vec<i32>,
      auto_nav: Vec<i32>,      // số RequestNavigate liên tiếp trong lúc tải (giới hạn 5 như main.fer:2013)
      nav_at: Vec<i64>,        // tick lúc nav-start, cho load_ms
      pend_url: Vec<String>,
      crashed: Vec<bool>,
      spare: i32, spare_fail: i32, next_rid: i32, next_doc: i32, fp_nav: i32,   // fp_nav: nav_id cho mốc first-paint (1.11)
      find_jump: bool,
      job: i64, session_due: i64, jar_due: i64, spin_at: i64,   // hẹn lưu (0 = không); spin_at: lần vẽ spinner cuối
      exe: String, extra: String, profile_dir: String,
  }
  pub fn host_main(shared: i64) -> i32
  fn h_role_of(hs: &BrowserHost, tabs: i32, slot: i32) -> (i32, i32)   // (tab, vai): 1 act, 2 pend, 3 prev, 4 spare (tab -1), 0 không
  fn h_spare_ensure(hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi)
  fn h_on_frame(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi,
                hist: &mut SessionHistory, jar: &mut CookieJar, slot: i32, r: &mut IpcIn) -> bool   // false = ipc-bad
  fn h_proc_dead(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi, slot: i32, code: i64)
  fn h_sync_view(sh: &mut Shell, hs: &BrowserHost, pt: &ProcTable, hist: &SessionHistory)
  fn h_compose(sh: &mut Shell, hs: &BrowserHost, pt: &ProcTable, x: &IpcApi, font: &ferbrowser::font::Font)
  fn h_frame(sh: &mut Shell, hs: &BrowserHost, pt: &ProcTable, x: &IpcApi, hist: &SessionHistory, font: &ferbrowser::font::Font)
  ```
  - Mọi `h_*` nhận chung bộ `(sh, hs, pt, x, hist, jar)`, thêm `font` khi vẽ. Chữ ký 11-12 tham số chạy được (K28). `hist`, `jar`, `pt`, `x` là biến cục bộ của `host_main`, không lồng trong `BrowserHost` (R1).
  - Không có cột `doc_id` riêng: document hiện tại là `hist.doc_id[hist_at(t, hist.index[t])]`.
  - Khởi động, theo `main.fer:4745-4834`:
    1. `win_bootstrap`, lỗi thì như 4745-4754. `sh_shell_new(api, false)` (host không tải mạng, không cần CA). Font và icon như 4761-4764 (chrome cần cả hai). PeekMessage, poke SH_TID như 4767-4776.
    2. Args như 4777-4811, thêm: `--debug-crash` → `hs.extra = " --debug-crash"`; nhánh URL đặt `url_given = true`.
    3. `x = ipc_api(&sh.api)`; `ipc_api_missing(&x) ≠ ""` thì `eprintln!`, poke SH_QUIT, return 1.
    4. `pt = proc_table_new()`, `hs.job = proc_job_new(&mut x)`, `hs.exe = ipc_exe_path(&mut x)`, `hist = hist_new(MAX_TABS)`, `jar = net_jar_new()`, profile và state (1.14), `sh_dpi_scale`, `sh_set_dims`, `sh_apply_theme` như 4813-4824.
    5. `h_spare_ensure`, `h_frame` (khung chrome trống), rồi khôi phục phiên (1.14) hoặc `h_navigate(0, start_url, NAV_NORMAL, -1)`. Có `--nav-delay` thì đặt `nav_due` thay cho gọi ngay (0.1 bước 7, 1.11).
  - Vòng, theo `main.fer:4834-4952`:
    1. `now` (unix ms); `now − sh.last_iter > 50` thì mark `stall` (0.1); `last_iter = now`.
    2. SH_CLOSE thì `break` (4835-4837).
    3. Drain PeekMessage → `h_handle_message` (như 4838-4867).
    4. `tick` (4871).
    5. Với mỗi slot có `state ≠ PS_FREE`: đọc ≤ 64 khung bằng `ipc_try_read_frame`. kind 0 thì thôi; −1 thì `h_proc_dead(slot, h_dead_code(x, pt, slot))` (1.15); −2 hoặc `h_on_frame` trả false thì log `ferbrowser: ipc-bad rid= kind=` rồi `h_proc_dead(slot, 1)` (R7). Không gặp −1 mà `proc_poll_exit ≠ -1` thì đọc nốt khung còn trong ống (≤ 256 khung, dừng khi kind ≤ 0) rồi mới `h_proc_dead(slot, code)`. Lý do: khung ghi ngay trước khi chết (`NavCommitted`, `CookiesChanged`) vẫn nằm trong ống và đọc được (K29).
    6. `dump_due` (4872-4877): `sh_dump`, rồi `DumpDom{dump + ".html"}` tới act của tab đang hiện.
    7. `h_dpi_poll`; resize chờ ≥ 90 ms rồi `h_apply_resize` (4878-4885, chép `sh_apply_resize` 3402-3419): `sh_set_dims`, `SetViewport` tới act và pend của mọi tab, `find_open` thì `FindInPage` lại với `find_jump = false`.
    8. Theme `mode 2` mỗi 1 s (4886-4891; chỉ đổi chrome, trang không vẽ lại, như cũ). Caret 530 ms (4892-4898).
    9. `persist_dirty` → lưu state (4945-4948). `session_due`, `jar_due` tới hạn → lưu (1.13, 1.14).
    10. `sh.dirty` → `h_frame`, giữ log `frame_ms=` và `sh_update_window_title` (thay 4935-4944).
    11. Không có message và không đọc được khung nào thì `Sleep(4)` (REWRITE:508).
    12. Sau vòng: lưu state, session, jar (1.14), `proc_kill` mọi slot còn sống, poke SH_QUIT (như 4953-4957), return 0.
  - `h_on_frame`, kiểm theo cột "Browser kiểm" ở 1.1 (R7). `(t, role) = h_role_of(...)`:

    | kind | Vai nhận | Xử lý |
    |---|---|---|
    | 101 Ready | mọi vai | pid ≠ `pt.pid[slot]` thì bad. `PS_READY`; mark `renderer-ready rid= ms=<now − born>`; vai 4 thì `spare_fail = 0` |
    | 103 NavCommitted | 2 và nav_id == `pend_nav[t]` | `h_commit` (1.11) |
    | 106 TitleChanged | 1 | `tab_title[t]` (rỗng thì URL, như 1628-1633), `hist_set_title`; t đang hiện thì `sh_update_window_title`; dirty |
    | 107 FramePresented | 1, 3 | kiểm w, h, `w·h·4 ≤ shm_cap`, `shm_addr ≠ 0`, `0 ≤ scroll_y ≤ doc_h`; sai thì bad. Lưu `fr_*`. Vai 1: `hist_set_scroll(t, scroll_y)`; `prev[t] ≥ 0` thì `proc_kill(prev)`, `prev[t] = -1` (khung đầu của trang mới đã có). t đang hiện thì dirty |
    | 108 LoadFinished | 1 và nav_id == `load_nav[t]` | 1.11 |
    | 109 RequestNavigate | 1 | 1.11: `h_nav_allowed`, tối đa 5 lần liên tiếp trong lúc tải (như `depth < 5` ở 2013), trong lúc tải thì REPLACE |
    | 110 SameDocNav, 111 HistoryGo | 1 | 1.12 |
    | 113 CookiesChanged | 1, 2, 3 | 1.13 |
    | 114 CursorChanged | 1, t đang hiện | `sh.hover_href = href`, poke SH_HAND như 4683-4690 |
    | 115 Pong | mọi vai | `proc_on_pong` |
    | 117 FindResult | 1, t đang hiện, `find_open` | 1.9 |
    | 118 ShmReplaced | 1, 2, 3 | tên phải bắt đầu `Local\FerBrowser-<pt.pid[slot]>-`, `1 ≤ cap ≤ SHM_MAX_CAP`; `shm_close` mapping cũ, `shm_open`, `shm_check`; sai thì bad. Lưu `shm_h/addr/cap/name`, `fr_w = 0` |
    | khác, hoặc vai sai mà không ghi ở trên | | kind lạ: bad. Vai sai hoặc nav_id cũ: bỏ qua |

  - `h_proc_dead(slot, code)` theo vai:
    - 1 act: `crashed[t] = true`, `crash_count[t] += 1` (đếm lại từ 1 khi `tick − nav_at[t] > 30000`; thay timer 1 s của `LB:ViewImplementation.cpp:146-150` vì ở đây không tự respawn, 1.15), log `ferbrowser: renderer-exit rid= code= tab= count=`, `act[t] = -1`, `load_nav[t] = 0`. `prev[t] ≥ 0` thì `proc_kill(prev[t])`, `prev[t] = -1` (không hiện lại trang cũ dưới sad-tab). Không tự respawn (1.15). pend của tab (nếu có) vẫn chạy tiếp và có thể commit đè.
    - 2 pend: log `ferbrowser: nav-fail rid= tab= url=<pend_url>`, `pend[t] = -1`, status "Navigation failed" khi t đang hiện, `sh.addr = tab_url[t]`. Trang cũ giữ nguyên. Không tính crash.
    - 3 prev: `prev[t] = -1`.
    - 4 spare: `spare = -1`, `spare_fail += 1`, `h_spare_ensure` (chỉ spawn khi `spare_fail < 3`; tới 3 thì log `spare-off` một lần).
    - Cuối cùng `proc_kill(slot)` (đóng handle, `shm_close`, ô về PS_FREE). Dirty.
  - `h_spare_ensure`: `spare < 0 && spare_fail < 3` thì `proc_spawn_renderer(x, pt, job, exe, next_rid, extra)`, `next_rid += 1`. −1 thì `spare_fail += 1`.
  - `h_sync_view` (đầu `h_frame`): mọi tab `sh.hist_len[t] = hist.len[t]`, `sh.hist_pos[t] = hist.index[t]`, `sh.tab_scroll[t] = fr_scroll[act[t]]` khi `act[t] ≥ 0`. `sh.loading = pend[a] ≥ 0 || load_nav[a] ≠ 0` với `a = sh.active` (nút 32 vẽ stop/reload theo nó, 2855).
  - `h_compose` (thay `sh_compose`):
    1. `sh_fb_resize(sh.cw, sh.ch)`, `sh_compose_chrome` (như 2941-2942). `cy0 = sh_sx(CHROME_H)`.
    2. `src = act[a]` nếu `act[a] ≥ 0 && fr_w[act[a]] > 0`; không thì `prev[a]` nếu `prev[a] ≥ 0 && fr_w[prev[a]] > 0`; không thì −1.
    3. `src ≥ 0`: `fr_w ≠ vp_w` hoặc `fr_h ≠ vp_h` thì tô trắng viewport trước (như 2979-2988). Rồi `shm_copy_rows(x, shm_addr[src] + 64 + (fr_flags[src] & 1)·shm_cap[src], fr_w, fr_h, win_words_addr(&mut sh.fb), sh.fb_w, cy0, vp_w, vp_h)`. `sh.fb` là vùng XRGB 32 bit liền (2 điểm một word, 2964-2966).
    4. `crashed[a]` và `act[a] < 0`: `sh_draw_sad_tab` (1.15). Còn lại (chưa có khung): tô trắng như 2979-2988.
    5. `sh_compose_over(font, doc_h)` với `doc_h = fr_doc_h[src]` hoặc 0.
  - `h_frame`: chép `sh_frame` (3109-3129), gọi `h_sync_view` + `h_compose`. Sau unlock: mốc `first-paint` (nav = `hs.fp_nav`, 1.11) khi `fp_wait` và `src == act` (đã commit); `first-contentful-paint` khi `fcp_wait` và `fr_flags[src]` bit1; `input-frame` khi `input_at > 0` (0.1).
  - Bảng chuyển 24 hàm STAY còn lại:

    | Cũ | Mới | Khác bản cũ |
    |---|---|---|
    | `sh_navigate:1814`, `sh_navigate_inner:1824` | `h_navigate` | 1.11 |
    | `sh_go_back:2025`, `sh_go_forward:2041` | `h_go(delta)` | 1.12 |
    | `sh_new_tab:2057` | `h_new_tab` | Giới hạn 8 (2063). Reset cột tab, `hist_clear_tab`, `h_navigate(NORMAL)`. Trang tab mới: kiểm `sh_is_newtab(url)` trên tham số, không trên `tab_url[t]` như 2075 (giờ chỉ gán lúc commit); sau `h_navigate` gọi `sh_focus_addr` rồi `sh.addr = ""` (`h_navigate` bước 11 đã đặt `addr = url`, `addr_focus = false`; `sh_focus_addr` 3423-3431 cũng đọc `tab_url`) |
    | `sh_close_tab:2081` | `h_close_tab` | `proc_kill` act/pend/prev của tab. Dời cột `Shell` (2092-2104), cột `BrowserHost`, `hist_tab_remove`. Tab mới hiện **không tải lại** (bỏ 2112-2117) |
    | `sh_switch_tab:2121` | `h_switch_tab` | **Không tải lại** (bỏ 2133-2135). Tab có `hist.len[t] > 0` mà chưa có act, chưa crash, không pend (tab khôi phục lười, 1.14) thì `h_navigate(t, "", NAV_TRAVERSE, hist.index[t])` |
    | `sh_follow_link:2250`, `sh_viewport_click:2290` | (renderer, 1.9) | Host chỉ gửi Input |
    | `sh_compose:2936`, `sh_frame:3109` | `h_compose`, `h_frame` | Ở trên |
    | `sh_dpi_poll:3367`, `sh_apply_resize:3402` | `h_dpi_poll`, `h_apply_resize` | Gửi `SetViewport` thay vì vẽ lại trang |
    | `sh_find_open:3492`, `sh_find_goto:3501`, `sh_find_click:3520`, `sh_find_char:4436` | `h_find_open`, `h_find_goto`, `h_find_click`, `h_find_char` | 1.9 |
    | `sh_zoom_set:4012`, `sh_zoom_step:4032` | `h_zoom_set`, `h_zoom_step` | `sh.zoom`, `persist_dirty`, `SetViewport` tới act (renderer giữ vị trí tương đối), `FindInPage` lại khi find mở |
    | `sh_menu_activate:4075` | `h_menu_activate` | Mục nào gọi `sh_navigate` thì gọi `h_navigate(NORMAL)` |
    | `sh_on_click:4112` | `h_on_click` | Nút 30 `h_go(-1)`, 31 `h_go(1)`, 32 `loading` thì `h_stop` (1.11) còn không thì `RELOAD` (4131-4137). Viewport, thanh cuộn theo 1.9. Nút Tải lại của sad-tab (1.15) |
    | `sh_on_key:4202` | `h_on_key` | Esc (1.11), Enter, phím cuộn (1.9). Ctrl+R (4272-4276) và F5 (4408-4410) thành `RELOAD`. Alt+Home (4282-4286) thành `h_navigate(NORMAL)` |
    | `sh_on_char:4461` | `h_on_char` | Ô địa chỉ, find như cũ; trang thì Input 6 (1.9) |
    | `sh_handle_message:4508` | `h_handle_message` | Phần chrome giữ nguyên. Phần trang theo 1.9 |

  - Status theo tab: `load_ms = tick − nav_at[t]`. Chỉ ghi `sh.status` khi t đang hiện. ponytail: đổi tab không khôi phục status của tab đó. Nâng cấp: cột `status` trong `BrowserHost`.
- **Các bước:**
  1. Struct, hằng, `h_role_of`, `h_spare_ensure`, `h_proc_dead`.
  2. `host_main`: khởi động và vòng. Bật bằng sửa 5007.
  3. `h_on_frame` cho 101, 106, 107, 114, 115, 118. `h_sync_view`, `h_compose`, `h_frame`.
  4. `h_navigate` tối thiểu (NORMAL, không spare) để thấy trang. Rồi 1.11.
  5. Chuyển 24 hàm theo bảng. Xóa bản cũ. Build, chạy tay.
- **Tham chiếu:** REWRITE:473, :508. `main.fer:4745-4957`, `3109-3129`, `2936-3044`. `SV:constellation/constellation.rs:6184-6195` (đổi pipeline khi commit).
- **Test (tay, drive-bg, slowserver đang chạy):**
  - `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:4000;click:400,300;click:400,300;click:400,300;click:268,24;wait:3000;click:68,24;wait:500;dump:back"` (tab mới khi có 1 tab ở `28 + 240·1`, tab 0 ở 68): `dumped back title=[…count=3…]`; giữa `click:68,24` và `dump` không có `mark nav-start` mới.
  - `https://example.com/`: đủ mốc `nav-start`, `nav-commit`, `first-paint`, `load`; `Get-Process ferbrowser` đếm 3 (browser, act, spare).
  - Đóng cửa sổ bằng `close` (1.16): mọi tiến trình `ferbrowser` biến mất sau ≤ 2 s.
- **Xong khi:** 3 kiểm tra trên đạt; `ferra test` xanh; main.fer chỉ còn `mod`, `sh_forwarded`, `main`.
- **Rủi ro:** task lớn nhất của đợt. Lùi: giữ luồng cũ sau cờ `--single` tới hết 1.11 (xóa ở cuối 1.11) để so hành vi. Tọa độ nút (0.2) phải kiểm lại bằng `dump:`.

#### 1.11 Điều hướng: pending, commit, Stop
- **Phụ thuộc:** 1.10
- **Ước lượng:** 12 giờ
- **File:** sửa `host.fer`. Sửa `chrome.fer`: `sh_hlog_add(sh, url)` thành `sh_hlog_add(sh, url, title)`; dòng 1807 cũ lấy `tab_title[sh.active]`, sai khi tab nền commit. Tạo `tests/pages/nav.html`.
- **Thiết kế:**
  ```ferra
  fn h_mark(label: &str, nav: i32, extra: &str)   // đúng định dạng R4, nhưng nav do người gọi đưa (sh.nav_seq là của lần nav mới nhất, có thể ở tab khác)
  fn h_navigate(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi,
                hist: &mut SessionHistory, jar: &mut CookieJar, t: i32, raw: &str, kind: i32, target: i32)
  fn h_commit(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi,
              hist: &mut SessionHistory, t: i32, m: &ipc::CommitMsg)
  fn h_stop(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi, t: i32)
  fn h_nav_allowed(sh: &Shell, t: i32, url: &str) -> bool
  ```
  - `target` là chỉ số entry đích cho RELOAD và TRAVERSE, −1 cho NORMAL và REPLACE. Khi `target ≥ 0`, `url`, `restore_y`, `state`, `doc` lấy từ entry `e = hist_at(t, target)`, bỏ qua `raw`. Đổi so với chữ ký 11 tham số (`restore_y, state`) ghi ở K28: nơi gọi không phải tự đọc `hist`, và `pend_target` có nguồn.
  - Nơi gọi:

    | Nơi gọi | kind | target |
    |---|---|---|
    | Enter ở ô địa chỉ (4345-4347), menu (4074-4108), Alt+Home (4282-4286), tab mới, khởi động, `nav_due` | NORMAL | −1 |
    | F5 (4408-4410), Ctrl+R (4272-4276), nút 32 khi không tải (4135-4137), nút Tải lại của sad-tab (1.15), `HistoryGo{0}` | RELOAD | `hist.index[t]`. `hist.len[t] == 0` thì không làm gì |
    | Back/Forward khác document (1.12), tab khôi phục lười (1.10, `h_switch_tab`), khôi phục phiên (1.14) | TRAVERSE | entry đích |
    | `RequestNavigate`, `fer://xoa-lich-su` | xem dưới | −1 |

  - `h_navigate`, theo thứ tự:
    1. `target < 0`: `url = sh_normalize_input(raw)` (1832), `restore_y = -1`, `state = ""`, `doc = 0`. `target ≥ 0`: lấy từ entry như trên.
    2. Ba nhánh trả sớm như 1833-1853. `fer://xoa-lich-su`: xóa `hl_*`, `persist_dirty = true`, rồi `h_navigate(t, "fer://lich-su", NAV_REPLACE, -1)` (bản cũ `push = false` ở 1851).
    3. `kind == NAV_NORMAL && url == sh.tab_url[t]` thì `kind = NAV_REPLACE` (`LB:Libraries/LibWeb/HTML/LocalNavigable.cpp:2024-2031`).
    4. `url ≠ sh.tab_url[t]` thì `crash_count[t] = 0`. `crashed[t] && crash_count[t] ≥ CRASH_MAX` thì log `ferbrowser: crash-limit tab=<t>`, return (1.15).
    5. Không phải `http://`, `https://`: `r = sh_fetch_internal(sh, &url)`; `r.url ≠ ""` thì `url = r.url`; `html = r.html`. `html.len() > IPC_MAX_HTML` thì `html = sh_error_html("Page too large", "Internal pages are limited to 512 KiB.")`. `fin` (flags bit1) khi url là `fer://lich-su` hoặc `fer://dau-trang` (như 1953-1955). Còn lại `html = ""`. ponytail: host đọc `file://` và dựng mọi trang nội bộ, tối đa 512 KiB. Nâng cấp: renderer tự đọc `file://`.
    6. `sh.nav_seq += 1; nav_id = sh.nav_seq`. `h_mark("nav-start", nav_id, "url=<url>")`. `auto_nav[t] = 0`. `nav_at[t] = tick`.
    7. `pend[t] ≥ 0`: `h_mark("nav-cancel", pend_nav[t], "url=<pend_url[t]>")`, `proc_kill(pend[t])`. Điều hướng mới luôn thay điều hướng đang chờ.
    8. `slot = hs.spare; hs.spare = -1`. `slot < 0` thì `proc_spawn_renderer(x, pt, hs.job, &hs.exe, hs.next_rid, &hs.extra)`, `next_rid += 1`. Vẫn < 0: log `ferbrowser: nav-fail tab=<t> url=<url> spawn`, status "Navigation failed" khi t đang hiện, return.
    9. `pend[t] = slot; pend_nav[t] = nav_id; pend_kind[t] = kind; pend_target[t] = target; pend_doc[t] = doc; pend_url[t] = url`. `h_spare_ensure` (spare mới cho lần sau).
    10. `proc_send` lần lượt `SetViewport{sh.cw, sh.ch, sh.sc, sh.zoom}`, `CookieSnapshot{h_jar_text(jar)}` (1.13; trước khi có 1.13 gửi ""), `Navigate{nav_id, flags, restore_y, url, state, html}` với `flags = (if sh.th.dark { 1 } else { 0 }) + (if fin { 2 } else { 0 })` (`dark` ở `theme.fer:49`). Slot đang `PS_STARTING` vẫn gửi được: khung nằm trong ống tới khi renderer đọc. `proc_send` trả false thì `h_proc_dead(slot, 1)` (vai 2 → nav-fail), return.
    11. t đang hiện: như 1854-1867, bỏ 1860 (`loading` do `h_sync_view` tính) và 1863 (thay bằng `nav_at`): `menu_open = false`, `sh_find_close`, `println!("ferbrowser: load {}", url)`, status `"Loading <url> ..."`, `load_err = false`, `load_pct = 10`, `addr = url`, `addr_focus = false`, `addr_select_all = false`. Dirty. Không vẽ giữa chừng như 1870 (bản cũ vẽ vì sắp chặn). `act[t]` vẫn hiển thị và nhận input.
  - `h_commit` (NavCommitted, vai 2, `m.nav_id == pend_nav[t]`):
    1. `kind = pend_kind[t]`, `doc = pend_doc[t]`, `tg = pend_target[t]`.
    2. RELOAD, TRAVERSE: `tg ≥ hist.len[t]` hoặc `hist.doc_id[hist_at(t, tg)] ≠ doc` (lịch sử đã đổi trong lúc chờ, ví dụ pushState cắt nhánh) thì `kind = NAV_NORMAL`. Không thì `hist_go(t, tg)` rồi `hist_replace(t, m.url, m.title, <state của entry>, doc)`: cùng doc nên giữ `scroll_y`.
    3. NORMAL: `doc = next_doc; next_doc += 1; hist_push(t, m.url, m.title, "", doc)`. REPLACE: như vậy với `hist_replace`.
    4. `prev[t] ≥ 0` thì `proc_kill(prev[t])`. `prev[t] = act[t]; act[t] = pend[t]; pend[t] = -1; load_nav[t] = m.nav_id; crashed[t] = false`. `prev` bị kill khi act mới có khung đầu (1.10, kind 107).
    5. `tab_url[t] = m.url`. `tab_title[t] = m.title`, rỗng thì URL (như 1628-1633).
    6. `h_mark("nav-commit", m.nav_id, "url=<m.url>")`.
    7. t đang hiện: `fp_wait = true; fcp_wait = true; hs.fp_nav = m.nav_id` (`h_frame` in `first-paint`, `first-contentful-paint` bằng `h_mark(…, hs.fp_nav, "")`). `load_pct = 45`. `load_err = (m.flags & 1) == 1` (status bar và ô địa chỉ đọc nó ở 2869, 3022). `!addr_focus` thì `addr = m.url`, `addr_select_all = false` (người dùng đang gõ thì không ghi đè). `hover_href = ""`. `sh_update_window_title`. Dirty.
    8. Lịch sử duyệt web, điều kiện như 1970: `kind ≤ NAV_REPLACE`, bit0 = 0, URL không bắt đầu `fer://`, `about:`, không phải trang tab mới, thì `sh_hlog_add(sh, &m.url, &tab_title[t])`.
  - `LoadFinished` (vai 1, `nav_id == load_nav[t]`): `load_nav[t] = 0`. t đang hiện: `status ≠ ""` thì `sh.status = status`; `load_pct = 100`; `load_ms = if status == "Stopped" { 0 } else { tick - nav_at[t] }` (status bar hiện `sh.status` khi `load_ms ≤ 0`, 3022-3023); `println!("ferbrowser: status {} ({} ms)")` như 1996-2000; `sh_update_window_title`. Luôn in `ferbrowser: navigate <tab_url> title=<tab_title>` như 2001-2005 (drive-bg lọc dòng này). Dirty.
  - `RequestNavigate` (vai 1):
    1. `u = sh_normalize_input(url)`. `!h_nav_allowed(sh, t, &u)` thì log `ferbrowser: nav-blocked tab=<t> url=<u>`, return.
    2. `loading = load_nav[t] ≠ 0`. `c = if loading { auto_nav[t] + 1 } else { 0 }`. `c > 5` thì log `ferbrowser: auto-nav-limit tab=<t>`, return. Cho phép 5 lần tự điều hướng liên tiếp, như `depth < 5` ở 2013.
    3. `kind = if loading { NAV_REPLACE } else { NAV_NORMAL }`: trang chưa tải xong tự điều hướng thì thay entry, không đẩy (`LB:Libraries/LibWeb/HTML/Location.cpp:109-113`). Tránh bẫy nút Back. Bản cũ đẩy (`push = true` ở 2019).
    4. Giữ `a0 = sh.addr`, `f0 = sh.addr_focus`. `h_navigate(t, &u, kind, -1)`. `auto_nav[t] = c`. t đang hiện thì `sh.addr = a0; sh.addr_focus = f0`: điều hướng do trang khởi xướng không hiện URL pending (REWRITE:482). `h_commit` ghi URL thật khi commit.
  - `h_nav_allowed(sh, t, url)`:
    - `http://`, `https://`, `about:blank`: true.
    - `fer://`, `about:`: chỉ khi `sh.tab_url[t]` bắt đầu bằng `fer://` hoặc `about:`. Trang nội bộ cần gọi nhau: `fer://xoa-lich-su` (`pages.fer:405`), `fer://search` ở trang tab mới (`pagedata.fer:4`), `fer://lich-su`, `fer://dau-trang`, `fer://tai-xuong` ở thanh bên (`pagedata.fer:12`).
    - `file:`: chỉ khi `tab_url[t]` bắt đầu bằng `file:`.
    - Còn lại (`data:`, `javascript:`, scheme lạ): false.
    - Bản cũ không chặn gì (2010-2022). Trang web gán `location = "fer://xoa-lich-su"` là xóa được lịch sử duyệt web.
  - `h_stop(t)`:
    1. `pend[t] ≥ 0`: `h_mark("nav-cancel", pend_nav[t], "url=<pend_url[t]>")`, `proc_kill(pend[t])`, `pend[t] = -1`. t đang hiện thì `addr = tab_url[t]`.
    2. `load_nav[t] ≠ 0 && act[t] ≥ 0`: gửi `Stop{load_nav[t]}`. Renderer dừng ở pha kế và gửi `LoadFinished{"Stopped"}` (1.8 bước 9, 11).
    3. t đang hiện: status "Stopped", `load_ms = 0`. Dirty.
    - Gọi từ: Esc trong `h_on_key`, chèn ngay trước 4384, tức sau các nhánh Esc của tải xuống (4299), menu (4313), ô địa chỉ (4348), find (4369): `sh.loading` thì `h_stop(sh.active)`, return true. Nút 32 khi `sh.loading` (nút đang vẽ "stop", 2855).
  - Spinner tab (2814-2815) quay theo `tick / 110`. Vòng host: `pend[a] ≥ 0 || load_nav[a] ≠ 0` và `tick − hs.spin_at ≥ 110` thì dirty, `spin_at = tick`. Bản cũ không cần vì tải chặn cả vòng.
  - `--nav-delay` (0.1 bước 7) chuyển vào vòng host sau `tick`: tới hạn thì `h_navigate(sh.active, nav_due_url, NAV_NORMAL, -1)`.
  - `fp_nav`, `spin_at` cho hai việc trên đã có trong `BrowserHost` (1.10).
  - `tests/pages/nav.html`:
    ```html
    <a href="fer://xoa-lich-su" style="display:block;height:400px;font-size:48px">guard</a>
    <script>var u = location.href; if (u.indexOf('?r') >= 0) { location.href = u + 'r'; }</script>
    ```
- **Các bước:**
  1. `h_mark`, `h_nav_allowed`. `h_navigate` cho NORMAL, REPLACE (thay bản tối thiểu ở 1.10 bước 4).
  2. `h_commit`, `LoadFinished`, `RequestNavigate`. `sh_hlog_add` thêm tham số.
  3. RELOAD cho F5, Ctrl+R, nút 32. Chặn `crash-limit`.
  4. `h_stop`, Esc, nút 32 khi tải. Spinner, `nav_due`.
  5. Xóa luồng cũ `--single` (1.10, Rủi ro).
- **Tham chiếu:** REWRITE:473-482. `main.fer:1814-2023`. `LB:Libraries/LibWeb/HTML/LocalNavigable.cpp:2024-2036`, `LB:Libraries/LibWeb/HTML/Location.cpp:109-113`. `SV:constellation/constellation.rs:6184-6195` (`handle_activate_document_msg`: pending change thành document hiện hành).
- **Test (tay, slowserver đang chạy, `-Boot 3000`):**
  - Stop: `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:2000;click:300,62;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1500;key:27;wait:10000;dump:stop"`. Kỳ vọng: `mark nav-start … url=http://127.0.0.1:18765/slowbody.html?ms=10000`, rồi `mark nav-cancel` cùng `nav=`, không có `mark nav-commit` nào với URL đó; `stop.png` vẫn là counter; slowserver có log request slowbody.
  - Cuộn khi pending: như trên với `pushstate.html` (cao 4000 px), thay `key:27` bằng `key:34` (PageDown) và `wait:12000`. Kỳ vọng: dòng `ferbrowser: scroll y=` nằm trước `mark nav-commit … slowbody`.
  - Chặn: `nav.html`, `click:400,300`. Kỳ vọng `ferbrowser: nav-blocked`, không có `nav-start` với `fer://`.
  - Giới hạn và REPLACE: `nav.html?r`. Kỳ vọng 6 dòng `mark nav-commit` (`?r` tới `?rrrrrr`), một dòng `auto-nav-limit`. Sau đó `click:24,62` (Back) không sinh `nav-start` (cả chuỗi chỉ có 1 entry).
- **Xong khi:** 4 kiểm tra trên đạt 3 lần liền; 1.10 test counter vẫn đạt; `ferra test` xanh.
- **Rủi ro:** chạy đua commit với Stop. Thứ tự ống bảo đảm: Stop kill pend thì `NavCommitted` tới sau là vai sai, bị bỏ (R7). `Stop` tới renderer sau khi nó đã gửi `LoadFinished` thì nav_id cũ, renderer bỏ.

#### 1.12 Back/Forward và same-document
- **Phụ thuộc:** 1.7, 1.8, 1.11. Phần engine (bước 1, 2) không phụ thuộc gì, làm lúc nào cũng được.
- **Ước lượng:** 12 giờ
- **File:** sửa `src/webhost.fer` (struct `WebHost` 31, literal 324-326, native history 2987-3010, hàm mới cạnh `web_page_take_nav_url` 6278, test cạnh 6589). Sửa `src/jsbuiltin3.fer` (2 hàm mới ngay sau `js_nat_json`, 478). Sửa `renderer.fer`, `host.fer`.
- **Thiết kế:**
  - Engine giữ một hàng đợi thao tác lịch sử, renderer lấy ra sau mỗi lần JS chạy, như `nav_url` hiện nay. `WebHost` thêm `hops: Vec<String>`. Mỗi op là 4 chuỗi liền nhau: kind (`"1"` push, `"2"` replace, `"3"` go), delta, url, state JSON. Literal: thêm `let v_hops: Vec<String> = Vec::new();` trước 326 (cạnh 324-325) và `hops: v_hops,`. Cột Vec là heap handle nên push qua `vm.host` giữ được (R1, `webhost.fer:480-485`).
    ```ferra
    // jsbuiltin3.fer, sau js_nat_json
    pub fn js_json_text(vm: &mut JsVm, v: &JsVal) -> String   // chép 519-525: holder, replacer js_undef(), gap "". Ném thì trả "" và để nguyên vm.flow
    pub fn js_json_value(vm: &mut JsVm, text: &str) -> JsVal  // chép 482-487. Lỗi trả js_null(), không ném
    // webhost.fer
    fn web_host_take_hops(host: &mut WebHost) -> Vec<String>  // chép từng phần tử rồi truncate(0), mẫu js_console_drain (jshost.fer:118-127)
    pub fn web_page_take_history_ops(page: &mut WebPage) -> Vec<String>
    pub fn web_page_set_history(page: &mut WebPage, url: &str, state: &str)
    pub fn web_page_popstate(page: &mut WebPage)
    ```
  - Sửa 2988-2991 (`back` 134, `forward` 135, `go` 136; mã ở 1527-1529). Xóa comment "No session history stack in this stage.":
    - 134: push op `"3", "-1", "", ""`. 135: `"3", "1", "", ""`.
    - 136: `a = js_arg_at(&mut *vm, base, 0, argc)`; `delta = if a.k == 3 { a.n as i32 } else { 0 }`. `delta < -32 || delta > 32` thì bỏ. Không thì push `"3", "<delta>", "", ""`. `go()` không tham số là `go(0)`, tức tải lại.
    - Cả ba vẫn trả `js_undef()` ngay. Traverse chạy bất đồng bộ như spec.
  - Sửa 2992-3008 (`pushState` 137, `replaceState` 138):
    1. Đầu nhánh, sau `let state = …` (2993): `json = if state.k == 5 { js_json_text(&mut *vm, &state) } else { String::from("") }`. `vm.flow == JS_F_THROW` thì return `js_undef()` ngay, chưa đổi gì. Spec ném `DataCloneError`; ở đây ném lỗi của stringify (ví dụ vòng tham chiếu).
    2. Giữ nguyên 2994-3006.
    3. Trước `return js_undef()` (3007): push op `if code == 137 { "1" } else { "2" }`, `"0"`, `vm.host.url.clone()`, `json`. Đọc URL sau `web_host_set_string` (3004) nên đã resolve. Không có tham số url thì là URL hiện tại.
  - `web_page_set_history(page, url, state)`:
    1. `web_host_set_string(&mut page.vm.host, 1, String::from(url))`. Tham số `value` là `String` sở hữu (556).
    2. `state ≠ ""`: `v = js_json_value(&mut page.vm, state)`. `v.k == 5` thì `web_host_set_i32(&mut page.vm.host, 45, v.o)` và `web_root(&mut page.vm, v.o)` như 2995-2996. Còn lại (kể cả `state == ""`) thì field 45 = −1.
  - `web_page_popstate(page)`:
    1. `ev = web_make_event(&mut page.vm, "popstate", false, false, true)` (`webdom.fer:913`).
    2. `st = if page.vm.host.history_state >= 0 { js_objv(page.vm.host.history_state) } else { js_null() }`. `web_value(&mut page.vm, ev, "state", &st)` (929).
    3. `web_dispatch_event(&mut page.vm, -2, ev)`: −2 là window (`webdom.fer:748-751`, 975-976).
    4. `web_drain_microtasks`, `web_mo_deliver`, `web_drain_microtasks` như 6198-6200. Không gọi `web_pump(250)` như 6201: renderer bơm timer ở vòng của nó (1.8).
  - Thứ tự khi traverse cùng document theo `LB:Libraries/LibWeb/DOM/Document.cpp:7205-7226`: đổi URL (7208), bắn `popstate` (7216-7222), khôi phục trạng thái đã lưu (7224-7226), tức cuộn.
  - ponytail: state lưu bằng JSON thay structured clone (`LB:Libraries/LibWeb/HTML/History.cpp:75` dùng `StorageSerializationRecord`). Mất Date, Map, undefined. State không phải object thì thành null, như 2994-2999 hiện nay. Nâng cấp: codec structured clone riêng trong `ipc.fer`.
  - ponytail: `history.length` vẫn trả 1 (`webdom.fer:1648-1650`). Nâng cấp: message B→R `SetHistoryLength{n}` gửi sau mỗi thay đổi `hist.len`.
  - ponytail: `base_url` (field 2) không đổi theo pushState. URL tương đối sau pushState vẫn resolve theo document gốc, như hiện nay (`web_resolve` dùng `base_url`, 1091). Nâng cấp: field 2 theo field 1 khi trang không có `<base>`.
  - ponytail fragment: `location.hash = …` (setter 127, `webdom.fer:2643-2666`) chỉ đổi `host.url` tại chỗ. Không tạo entry, không bắn `hashchange`, không báo host. `location.href = '#x'` và link `#x` đi qua `nav_url` thành `RequestNavigate`, tức điều hướng khác document; link `#` trong trang do renderer xử lý ở 1.9. Nâng cấp: host thấy URL chỉ khác fragment thì xử lý như SameDocNav push (`LB:Services/WebContent/WebContentServer.ipc:129` `navigate_to_a_fragment`).
  - Renderer (`renderer.fer`):
    - `r_after_js` bước 3: `ops = web_page_take_history_ops(&mut page.wp)`. Hơn 64 op (256 chuỗi) thì chỉ gửi 64 op cuối và log `ferbrowser[r<rid>]: hist-ops-dropped n=<số op bỏ>`. Mỗi op:
      - kind `"1"`, `"2"`: url dài hơn IPC_MAX_URL thì bỏ op. state dài hơn IPC_MAX_STATE thì state = "". Gửi `SameDocNav{kind, url, state}` (kind 1 hoặc 2). `sh.tab_url[0] = url` (link tương đối ở 1.9 resolve theo nó).
      - kind `"3"`: gửi `HistoryGo{net_parse_int(delta)}` (`net.fer:316`, pub).
    - `TraverseSameDoc{scroll_y, url, state}`, ở `r_on_frame` (dòng 11 của bảng 1.8) và ở `r_drain` (host đã dời index, renderer không được bỏ). Chỉ khi `rv.committed`:
      1. `web_page_set_history(&mut page.wp, &m.url, &m.state)`. `sh.tab_url[0] = m.url`.
      2. `web_page_popstate(&mut page.wp)`. `r_after_js` (listener có thể đổi title, gọi pushState tiếp).
      3. `m.scroll_y ≥ 0`: `sh_scroll_to(sh, page, font, m.scroll_y)` (chữ ký ở `main.fer:2138-2143`), `r_mark("restore", "want=<scroll_y> got=<sh.tab_scroll[0]>")`.
      4. `rv.dirty = true`.
  - Host (`host.fer`):
    ```ferra
    fn h_url_rewritable(cur: &str, target: &str) -> bool
    fn h_go(sh: &mut Shell, hs: &mut BrowserHost, pt: &mut ProcTable, x: &mut IpcApi,
            hist: &mut SessionHistory, jar: &mut CookieJar, t: i32, delta: i32)
    ```
    - `h_url_rewritable` theo luật "can have its URL rewritten" mà LB dùng ở `LB:Libraries/LibWebView/WebContentPage.cpp:3747-3768`: `url_parse` cả hai; `valid ≠ 1` thì false. Khác `scheme`, `host` hoặc `url_effective_port` (`url.fer:41-46`) thì false. `http`, `https` thì true. `file` thì phải cùng `path`. Scheme khác thì phải cùng `path` và `query`.
    - `SameDocNav` (vai 1):
      1. `!h_url_rewritable(&sh.tab_url[t], &m.url)` thì log `ferbrowser: samedoc-reject tab=<t> url=<m.url>`, bỏ qua. Không kill renderer: LB cũng chỉ từ chối thao tác (`WebContentPage.cpp:3778-3786`). Lệch giữa URL engine và `tab_url` chỉ làm entry thiếu, không hại.
      2. `doc = hist.doc_id[hist_at(t, hist.index[t])]`. kind 1: `hist_push(t, url, tab_title[t], state, doc)`. kind 2: `hist_replace(t, url, tab_title[t], state, doc)` (cùng doc nên giữ scroll, 1.7).
      3. `tab_url[t] = url`. t đang hiện và `!sh.addr_focus` thì `sh.addr = url`. Không ghi `hl_*` (lịch sử duyệt web chỉ ghi khi commit, 1.11 bước 8). `h_touch_session(sh, hs)` (1.14). Dirty.
    - `HistoryGo` (vai 1): `h_go(t, m.delta)`.
    - `h_go(t, delta)`:
      1. `delta == 0`: `hist.len[t] > 0` thì `h_navigate(t, "", NAV_RELOAD, hist.index[t])`. Return.
      2. `i = hist_target(t, delta)`. `i < 0`: t đang hiện thì status "No earlier page in this tab" (delta < 0) hoặc "No later page in this tab", như `main.fer:2032`, `2048`. Dirty, return.
      3. `pend[t] ≥ 0`: hủy như `h_stop` bước 1 (`nav-cancel`, `proc_kill`, `pend[t] = -1`).
      4. `e = hist_at(t, i)`, `cur = hist_at(t, hist.index[t])`. `hist.doc_id[e] == hist.doc_id[cur] && act[t] ≥ 0 && !crashed[t]`: cùng document.
         - `hist_go(t, i)`. `tab_url[t] = url[e]`; `tab_title[t] = title[e]`, rỗng thì URL. t đang hiện: `!addr_focus` thì `addr = url[e]`; `sh_update_window_title`.
         - `proc_send(act[t], TraverseSameDoc{scroll_y[e], url[e], state[e]})`. Trả false thì `h_proc_dead(act[t], 1)`.
         - Log `ferbrowser: traverse same-doc tab=<t> index=<i> url=<url[e]>`. `h_touch_session(sh, hs)` (1.14). Dirty.
      5. Khác document: `h_navigate(t, "", NAV_TRAVERSE, i)`. `h_commit` mới gọi `hist_go` (1.11 bước 2). Entry giữ `doc_id`, `state` và `scroll_y` làm `restore_y`.
    - Nơi gọi `h_go`: nút 30 (`h_go(-1)`), 31 (`h_go(1)`) thay `main.fer:4131-4134`; Alt+Left (`main.fer:4278-4281`) và Alt+Right (`4287-4290`) trong `h_on_key`; `HistoryGo`. Xóa `sh_go_back` (2025-2039), `sh_go_forward` (2041-2055) nếu 1.10 chưa xóa.
- **Các bước:**
  1. `js_json_text`, `js_json_value`. Field `hops`, sửa native 134-138, `web_page_take_history_ops`.
  2. `web_page_set_history`, `web_page_popstate`. Test engine.
  3. Renderer: `r_after_js` bước 3, `TraverseSameDoc` ở `r_on_frame` và `r_drain`.
  4. Host: `h_url_rewritable`, `SameDocNav`, `HistoryGo`, `h_go`. Nối nút 30, 31, Alt+Left, Alt+Right.
  5. Chạy test tay.
- **Tham chiếu:** REWRITE:166, :479. `webhost.fer:2987-3010`, `6193-6202`, `6278-6284`. `webdom.fer:1647-1653`, `2638-2668`. `LB:Libraries/LibWeb/DOM/Document.cpp:7205-7226`. `LB:Libraries/LibWebView/WebContentPage.cpp:3747-3786`. `LB:Services/WebContent/WebContentClient.ipc:354` (`request_history_operation`: WebContent xin tiến trình UI làm thao tác lịch sử), `:253` (`did_save_session_history_entry_state`: renderer đẩy trạng thái entry, ở đây là `scroll_y` của FramePresented). `SV:components/shared/constellation/from_script_message.rs:833-837` (`TraverseHistory`, `PushHistoryState`, `ReplaceHistoryState`: script gửi cho constellation, nơi giữ lịch sử).
- **Test:**
  - `#[test] fn web_history_ops()` trong webhost.fer, chạy `ferra test web_history_ops` ở gốc repo:
    ```ferra
    let mut page = web_test_page("<body></body>");     // URL https://example.test/page?x=1#frag (6473-6477)
    assert_eq!(web_test_eval(&mut page, "history.pushState({k: 1}, '', '/a'); history.replaceState(null, '', '/b'); history.back(); history.go(2); 'ok'"), "ok");
    let ops = web_page_take_history_ops(&mut page);
    assert_eq!(ops.len(), 16);
    // [0]="1" [2]="https://example.test/a" [3]="{\"k\":1}"; [4]="2" [6]="https://example.test/b" [7]="";
    // [8]="3" [9]="-1"; [12]="3" [13]="2"
    assert_eq!(web_page_take_history_ops(&mut page).len(), 0);
    web_test_eval(&mut page, "window.addEventListener('popstate', function (e) { window.__p = JSON.stringify(e.state) + ' ' + location.href; }); 'ok'");
    web_page_set_history(&mut page, "https://example.test/z", "{\"k\":2}");
    web_page_popstate(&mut page);
    assert_eq!(web_test_eval(&mut page, "window.__p"), "{\"k\":2} https://example.test/z");
    assert_eq!(web_test_eval(&mut page, "JSON.stringify(history.state)"), "{\"k\":2}");
    web_page_set_history(&mut page, "https://example.test/y", "");
    web_page_popstate(&mut page);
    assert_eq!(web_test_eval(&mut page, "window.__p"), "null https://example.test/y");
    ```
    `'/a'` resolve như test 6589-6600 (`'/next'` thành `https://example.test/next`). `location.href` đọc `vm.host.url` (`webdom.fer:1638`). Chuỗi trả về không có dấu nháy như 6598-6599.
  - Tay (drive-bg `-Boot 3000`, slowserver đang chạy):
    - Same-doc: `-Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;click:400,300;wait:300;dump:p1;click:24,62;wait:500;dump:p2;click:60,62;wait:500;dump:p3"`. Kỳ vọng: `dumped p1 title=[pushed=1…]`; `dumped p2 title=[pop state=null url=http://127.0.0.1:18765/pushstate.html…]`; `dumped p3 title=[pop state={"k":1} url=http://127.0.0.1:18765/pushstate.html?step=1…]` (`'?step=1'` resolve giữ path như `url.fer:477-478`). Log slowserver chỉ 1 dòng `GET /pushstate.html`. `run.log` có 2 dòng `traverse same-doc` và 1 dòng `mark nav-start`.
    - Khác document: `-Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;key:34;key:34;wait:500;click:300,62;char:http://127.0.0.1:18765/counter.html;key:13;wait:2000;click:24,62;wait:2000;dump:back"`. N = số ở dòng `ferbrowser: scroll y=N` cuối cùng trước `mark nav-start … counter.html`. Kỳ vọng: sau Back có `mark nav-start … pushstate.html` mới và `ferbrowser[r…]: mark restore … want=N got=M` với `|N − M| ≤ 1`.
- **Xong khi:** `web_history_ops` xanh; 2 kiểm tra tay đạt 3 lần liền; test của 1.11 vẫn đạt.
- **Rủi ro:**
  - `FramePresented` cũ còn trong ống, tới sau `hist_go`, ghi tạm scroll sai vào entry mới. Khung sau `TraverseSameDoc` sửa lại vì renderer luôn vẽ lại (bước 4). ponytail: không có số thứ tự. Nâng cấp: `FramePresented` mang `hist_seq`, host bỏ khung có seq cũ.
  - Engine chưa chạy được `JSON.stringify` trong native (gọi lồng): đã có cách lùi ở bảng "Chưa kiểm" (hàng 1.12).
  - State lớn hơn 64 KiB bị bỏ thành null (renderer cắt). Trang lưu state lớn sẽ thấy `null` khi Back.

#### 1.13 Cookie qua browser
- **Phụ thuộc:** 1.1, 1.8, 1.10. Bước 1 (engine) không phụ thuộc gì và phải xong trước 1.8 bước 3, vì `r_navigate` gọi `net_jar_load`, `net_jar_set_log`.
- **Ước lượng:** 8 giờ
- **File:** sửa `src/net.fer` (struct `CookieJar` 507-515, `net_jar_new` 517-529, `net_jar_store` 584-675, hàm mới ngay sau `net_client_jar_store` 681-684, `net_jar_serialize` 3208-3232, `net_jar_deserialize` 3234-3263, test mới sau `net_jar_copy_keeps_cookies` 3436-3443). Sửa `src/webhost.fer` (hàm mới sau `web_net_jar_store` 876-879 và sau `web_page_take_nav_url` 6278-6284). Sửa `ipc.fer`, `renderer.fer`, `host.fer`. Tạo `tests/pages/jscookie.html`.
- **Thiết kế:**
  - Jar thật nằm ở browser: biến cục bộ `jar` của `host_main` (1.10). Renderer giữ bản chép từ `CookieSnapshot` và dùng cho mọi request của nó. Mỗi lần renderer lưu cookie thì jar ghi thêm một cặp (url, header) vào log: Set-Cookie của mọi hop trong chuỗi redirect (`net.fer:2885-2892`, `url` là URL của từng hop) và `document.cookie = …` (`webdom.fer:2846-2851` → `webhost.fer:876-879` → `net.fer:681-684`). Sau mỗi lượt JS, renderer gửi log thành `CookiesChanged`. Host chạy lại `net_jar_store` với đúng cặp đó, nên jar host ra cùng kết quả với jar renderer. Cùng hướng LB: WebContent báo `did_set_cookie(…, URL::URL url, ParsedCookie cookie, …)` (`LB:Services/WebContent/WebContentClient.ipc:205`), jar ở tiến trình UI.
  - net.fer:
    ```ferra
    pub const NET_JAR_MAX: i32 = 1000;   // mục mỗi jar

    // CookieJar thêm 3 cột. Chỉ cột Vec: push/truncate qua đường lồng vẫn giữ (R1).
    //   log_on: Vec<i32>        có phần tử = đang ghi log
    //   log_url: Vec<String>    url_to_string(url) của từng lần store
    //   log_header: Vec<String> header nguyên văn
    pub fn net_jar_set_log(jar: &mut CookieJar, on: bool)               // log_on.truncate(0); on thì push(1)
    pub fn net_jar_take_log(jar: &mut CookieJar) -> Vec<String>          // url, header xen kẽ. Chép rồi truncate(0) cả hai cột (mẫu jshost.fer:118-127)
    pub fn net_client_take_jar_log(client: &mut HttpClient) -> Vec<String>  // một hop, mẫu 681-684
    fn net_jar_line(jar: &CookieJar, i: i32) -> String                   // thân 3217-3226, gồm '\n' cuối
    pub fn net_jar_dump(jar: &CookieJar, all: bool, max_bytes: i32) -> String
    pub fn net_jar_load(jar: &mut CookieJar, text: &str, all: bool, max_n: i32) -> i32
    ```
    - `net_jar_new`: thêm 3 `let` cùng kiểu 518-524 và 3 field vào literal 525-528.
    - Đầu `net_jar_store`, trước 585: `if jar.log_on.len() > 0 && jar.log_url.len() < 256 { jar.log_url.push(url_to_string(url)); jar.log_header.push(String::from(header)); }`. Log cả header sẽ bị từ chối ở dưới (Domain sai...): host chạy cùng luật nên cũng từ chối. `url_to_string` gọi trần như `net.fer:1420`.
    - Trần jar, ngay trước khối push 668-674: `if (jar.name.len() as i32) >= NET_JAR_MAX` (ép kiểu như `persist.fer:89`) thì tìm ô chết đầu tiên `k` (`expires[k] != 0 && expires[k] <= now`, cùng điều kiện 654). Có thì ghi đè 7 cột ở `k` như 662-665 (thêm `name`, `domain`, `path`) rồi return. Không có thì return, bỏ cookie mới. ponytail: không trần theo domain, không đuổi cookie cũ. Nâng cấp: cột thời điểm tạo, đuổi cũ nhất, trần theo domain (Đợt 4).
    - `net_jar_dump`: mở đầu `"ferbrowser-cookies 1\n"` (21 byte, như 3210). Giữ mục có `name.len() > 0 && (expires > now || (all && expires == 0))`. `line = net_jar_line(jar, i)`; `(out.len() as i32) + (line.len() as i32) > max_bytes` thì dừng vòng. ponytail: snapshot quá `IPC_MAX_JAR` (256 KiB) bị cắt, mất các mục cuối (mới nhất). Nâng cấp: snapshot lọc theo site, hoặc renderer hỏi cookie theo request như LB `WebContentClient.ipc:204` (`did_request_cookie`).
    - `net_jar_load`: chép thân 3236-3261, đổi 3248 thành `if expires > now || (all && expires == 0)` và điều kiện vòng 3242 thành `loaded < max_n`. Push thẳng vào cột, không qua `net_jar_store`, nên không ghi log.
    - `net_jar_serialize`: giữ vòng và trần `NET_PROFILE_MAX_COOKIES` (3213), thay 3217-3226 bằng `out.push_str(&net_jar_line(jar, i));`. `net_jar_deserialize`: thân thành `return net_jar_load(jar, text, false, NET_PROFILE_MAX_COOKIES);`. Hành vi cũ giữ nguyên, test `net_profile_persistence_round_trip` (3544-3582) phải còn xanh.
    - Không thêm cột HttpOnly (jar hiện không có). `document.cookie` vẫn đọc được cookie HttpOnly như trước.
  - webhost.fer: `fn web_host_take_cookie_log(host: &mut WebHost) -> Vec<String>` (= `net_client_take_jar_log(&mut host.client)`, sau 876-879) và `pub fn web_page_take_cookie_log(page: &mut WebPage) -> Vec<String>` (= `web_host_take_cookie_log(&mut page.vm.host)`, sau 6278-6284). Mỗi hàm một hop, như `web_page_take_nav_url`.
  - ipc.fer: `pub fn ipc_enc_cookies_changed(pairs: &Vec<String>, from: i32, n: i32) -> Vec<u8>`: ghi `n`, rồi các cặp `pairs[2·from + 2·j]`, `pairs[2·from + 2·j + 1]` với j < n (url, header xen kẽ như log). Đây là chữ ký encoder kind 113 mà 1.1 tạo.
  - Renderer, `r_after_js` bước 2:
    1. `log = web_page_take_cookie_log(&mut page.wp)`. `log.len() >= 512` (đầy 256 cặp, có thể đã mất cặp) thì log `ferbrowser[r<rid>]: cookie-log-full`.
    2. Lọc vào `ok`: bỏ cặp có url dài hơn `IPC_MAX_URL` hoặc header dài hơn `IPC_MAX_HEADER`, đếm và log `ferbrowser[r<rid>]: cookie-dropped n=<k>`.
    3. Gửi theo lô ≤ `IPC_MAX_COOKIES` cặp: `r_send(ipc_enc_cookies_changed(&ok, from, n))`.
    - Bước 2 chạy trước bước 4 (`RequestNavigate`). Ống giữ thứ tự, nên cookie script vừa đặt (kiểu SG_SS, comment `net.fer:686-688`) tới host trước yêu cầu điều hướng, và renderer mới nhận snapshot có cookie đó.
    - Jar renderer dựng ở 1.8 bước 4 (`net_jar_load(…, true, NET_JAR_MAX)` + `net_jar_set_log(&mut jar, true)`). Chỗ chép jar cũ (`main.fer:1872` `net_jar_copy`, `1882` `client.jar = prev_jar`) không còn: 1.8 đã thay khối 1879-1928 khi chuyển sang renderer. Hàm `net_jar_copy` giữ lại vì test 3436-3443 còn gọi.
  - Host:
    ```ferra
    fn h_jar_text(jar: &CookieJar) -> String   // ferbrowser::net::net_jar_dump(jar, true, IPC_MAX_JAR)
    fn h_cookies_changed(sh: &Shell, hs: &mut BrowserHost, jar: &mut CookieJar, r: &mut IpcIn) -> bool   // false = ipc-bad
    ```
    - `h_cookies_changed` (kind 113, vai 1, 2, 3 theo bảng 1.10):
      1. `n = ipc_get_i32(r)`. `n < 0 || n > IPC_MAX_COOKIES` thì return false.
      2. Đọc đủ n cặp vào `pairs` bằng `ipc_get_str(r, IPC_MAX_URL)`, `ipc_get_str(r, IPC_MAX_HEADER)`. `!ipc_done(r)` thì return false. Chưa lưu gì trước khi khung được kiểm hết.
      3. Mỗi cặp: `u = ferbrowser::url::url_parse(&pairs[2i])`. `u.valid == 1` và `u.scheme` là `http` hoặc `https` thì `ferbrowser::net::net_jar_store(&mut *jar, &u, &pairs[2i + 1])`, `stored = true`. Còn lại bỏ cặp đó (bảng 1.1, kind 113).
      4. `stored && hs.jar_due == 0` thì `hs.jar_due = tick + 1000` (`tick = win32::win_call0(sh.api.get_tick_count64)`, mẫu `main.fer:1749`). Jar host không bật log. Return true.
    - `h_navigate` bước 10 (1.11) gửi `CookieSnapshot{h_jar_text(jar)}` thay cho "".
    - Lưu `cookies.txt` khi `jar_due` tới hạn và lúc thoát: 1.14.
    - ponytail: host tin URL renderer gửi. LB cũng nhận URL từ WebContent (`WebContentClient.ipc:205`). Nâng cấp khi có site isolation: chỉ nhận cặp có URL cùng site với `tab_url[t]` hoặc `pend_url[t]`.
    - ponytail: mọi renderer nhận cả jar. Tab khác chỉ thấy cookie mới ở lần điều hướng sau (REWRITE:514).
  - `tests/pages/jscookie.html`: `<title>js</title><script>document.cookie = 'js=1; Path=/';</script>`.
- **Các bước:**
  1. net.fer: 3 cột log, `NET_JAR_MAX` và trần, `net_jar_set_log`, `net_jar_take_log`, `net_client_take_jar_log`, `net_jar_line`, `net_jar_dump`, `net_jar_load`. Sửa serialize/deserialize. 3 test mới.
  2. webhost.fer: 2 hàm lấy log.
  3. `ipc_enc_cookies_changed` (nếu 1.1 chưa viết đúng chữ ký này). Renderer `r_after_js` bước 2.
  4. Host: `h_jar_text`, `h_cookies_changed`, nối kind 113 trong `h_on_frame`, snapshot thật trong `h_navigate`.
  5. `jscookie.html`, chạy test tay.
- **Tham chiếu:** REWRITE:513-514. `LB:Services/WebContent/WebContentClient.ipc:204-206`. `LB:Libraries/LibWebView/CookieJar.cpp:160-197` (nạp cả jar khi mở, đồng bộ DB theo timer), `:28` (timer 30 s; ở đây 1 s). `net.fer:584-675`, `2885-2892`, `3208-3263`. `webdom.fer:2846-2851`. `webhost.fer:876-879`, `6278-6284`. `jshost.fer:118-127`.
- **Test:**
  - `ferra test net_` ở gốc repo. 3 test mới:
    ```ferra
    #[test]
    fn net_jar_dump_all() {
        let mut jar = net_jar_new();
        let url = url_parse("https://a.test/");
        net_jar_store(&mut jar, &url, "s=1; Path=/");                  // cookie phiên
        net_jar_store(&mut jar, &url, "p=2; Path=/; Max-Age=3600");
        let all = net_jar_dump(&jar, true, 2147483647);
        let mut j2 = net_jar_new();
        assert_eq!(net_jar_load(&mut j2, &all, true, NET_JAR_MAX), 2);
        let h = net_jar_header(&j2, &url);
        assert!(css_find(&h, "s=1", 0) >= 0);
        assert!(css_find(&h, "p=2", 0) >= 0);
        let mut j3 = net_jar_new();
        assert_eq!(net_jar_load(&mut j3, &all, false, NET_JAR_MAX), 1);
        let mut j4 = net_jar_new();
        assert_eq!(net_jar_deserialize(&mut j4, &net_jar_serialize(&jar)), 1);
        assert_eq!(net_jar_dump(&jar, true, 21).len(), 21);              // chỉ dòng đầu
    }

    #[test]
    fn net_jar_log_take() {
        let mut jar = net_jar_new();
        let url = url_parse("https://a.test/x");
        net_jar_store(&mut jar, &url, "a=1");                           // log tắt
        assert_eq!(net_jar_take_log(&mut jar).len(), 0);
        net_jar_set_log(&mut jar, true);
        net_jar_store(&mut jar, &url, "b=2; Path=/");
        net_jar_store(&mut jar, &url, "c=3; Domain=other.test");        // bị từ chối nhưng vẫn vào log
        let log = net_jar_take_log(&mut jar);
        assert_eq!(log.len(), 4);
        assert_eq!(url_parse(&log[0].clone()).host, "a.test");
        assert_eq!(log[1].clone(), "b=2; Path=/");
        assert_eq!(net_jar_take_log(&mut jar).len(), 0);
        let mut host = net_jar_new();                                   // host chạy lại log
        net_jar_store(&mut host, &url_parse(&log[0].clone()), &log[1].clone());
        net_jar_store(&mut host, &url_parse(&log[2].clone()), &log[3].clone());
        let h = net_jar_header(&host, &url);
        assert!(css_find(&h, "b=2", 0) >= 0);
        assert!(css_find(&h, "c=3", 0) < 0);
    }

    #[test]
    fn net_jar_cap() {
        let mut jar = net_jar_new();
        let url = url_parse("https://a.test/");
        let mut i = 0;
        while i < 1001 {
            net_jar_store(&mut jar, &url, &format!("x{}=1", i));
            i += 1;
        }
        assert_eq!(jar.name.len(), 1000);
        net_jar_store(&mut jar, &url, "x0=; Max-Age=0");                // ô 0 thành ô chết
        net_jar_store(&mut jar, &url, "new=1");
        assert_eq!(jar.name.len(), 1000);
        assert!(css_find(&net_jar_header(&jar, &url), "new=1", 0) >= 0);
    }
    ```
    Cùng lúc `net_cookies_round_trip` (3411), `net_jar_copy_keeps_cookies` (3436), `net_profile_persistence_round_trip` (3544) phải xanh.
  - Tay (drive-bg `-Boot 3000`, slowserver đang chạy): `-Url "--scale=100 http://127.0.0.1:18765/cookie" -Steps "wait:3000;click:300,62;char:http://127.0.0.1:18765/jscookie.html;key:13;wait:2000;click:268,24;wait:1000;char:http://127.0.0.1:18765/echo-cookie;key:13;wait:2000;dump:ck"`. Kỳ vọng: `dumped ck title=[cookie=[fbtest=1; js=1] – FerBrowser]` (thứ tự theo jar), log slowserver `GET /echo-cookie cookie=[fbtest=1; js=1]`. Tab 1 là renderer khác, nên cookie của nó đi đường renderer → host → snapshot.
- **Xong khi:** 3 test mới và 3 test cũ xanh; test tay đạt 3 lần liền; `grep -rn "net_jar_copy" shell-windows/src` ra rỗng.
- **Rủi ro:**
  - Giữa 1.10 và 1.13, snapshot là "": đăng nhập mất giữa các trang. Làm 1.13 ngay sau 1.10.
  - pend bị Stop hoặc kill trước khi gửi log: mất cookie response đó đặt. Trang lỗi sau redirect: renderer bỏ client khi dựng trang lỗi (1.8 bước 4), mất cookie của các hop trước.
  - Snapshot dump cả jar ở mỗi lần điều hướng: 1000 mục cỡ 200 KB. Đo bằng `ipc_ms` (selftest 1.5, bước `ipc`). Vượt 5 ms thì lọc snapshot theo site của URL đích.
  - Vòng tìm `idx` (643-653) là O(n). Jar đầy 1000 mục thì mỗi Set-Cookie mới tốn tới 1000 lần so 3 chuỗi, và `net_jar_cap` tốn cỡ 500 nghìn lần (chưa đo thời gian). Nếu chậm: so `name` trước, chỉ `clone` khi trùng tên.

#### 1.14 `profile.fer` và `session.txt`
- **Phụ thuộc:** 1.7 (history.fer), 1.10, 1.11, 1.13. Test tay cần `-Lad` và bước `close` của drive-bg (1.16 bước 1).
- **Ước lượng:** 8 giờ
- **File:** tạo `shell-windows/src/profile.fer`; thêm `mod profile;` ngay sau `mod persist;` (`main.fer:35`). Sửa `chrome.fer` (3 hàm state chuyển sang ở 1.6, gốc `main.fer:1717-1792`), `persist.fer` (chú thích dòng 2; `fn ps_clean` dòng 32 thành `pub fn`), `host.fer`.
- **Thiết kế:**
  - Profile là thư mục `%LOCALAPPDATA%\FerBrowser\Default\` (REWRITE:512), gồm 3 file:

    | File | Nội dung | Ghi khi |
    |---|---|---|
    | `state.txt` | Như cũ, định dạng `persist.fer:5-9` | `persist_dirty` (như `main.fer:4945-4948`) và lúc thoát |
    | `cookies.txt` | `net_jar_dump(&jar, true, 2147483647)`: định dạng `net.fer:3208`, gồm cả cookie phiên | `jar_due` tới hạn (1.13 đặt `tick + 1000`) và lúc thoát |
    | `session.txt` | Tab và `SessionHistory`, định dạng ở dưới | `session_due` tới hạn và lúc thoát |

  - Chỉ luồng Browser đọc, ghi profile. Renderer không có profile (1.8 bước 4: `client.profile_dir = ""`).
  - Thư mục tạo bằng `win32::win_mkdir` (`win32.fer:1569-1577`), hai cấp: `FerBrowser` rồi `Default`. Không dùng `std::fs::create_dir_all` vì nó luôn lỗi trên Windows (K31). `main.fer:1789` hiện hỏng lặng lẽ, chỉ chạy được vì `shell-windows/packaging/install.ps1:9-10` đã tạo sẵn thư mục.
  - `profile.fer` (tiền tố `pf_`, R2; không gọi ngược main hay host, R6):
    ```ferra
    // profile — %LOCALAPPDATA%\FerBrowser\Default\: state.txt, cookies.txt, session.txt.
    pub fn pf_dir(api: &win32::WinApi) -> String {
        let base = win32::win_env_w(api, "LOCALAPPDATA");
        if base.len() == 0 { return String::from(""); }
        return format!("{}\\FerBrowser\\Default", base);
    }

    pub fn pf_parent(dir: &str) -> String {
        let mut i = (dir.len() as i32) - 1;
        while i >= 0 && (dir[i] as i32) != 92 { i -= 1; }
        if i <= 0 { return String::from(""); }
        return ferbrowser::bytes::byt_substr(dir, 0, i);
    }

    pub fn pf_read(api: &win32::WinApi, dir: &str, file: &str) -> String {
        if dir.len() == 0 { return String::from(""); }
        let data = win32::win_file_read(api, &format!("{}\\{}", dir, file));
        return ferbrowser::bytes::byt_to_string(&data);
    }

    pub fn pf_write(api: &win32::WinApi, dir: &str, file: &str, data: &str) -> bool {
        if dir.len() == 0 { return false; }
        win32::win_mkdir(api, &pf_parent(dir));
        win32::win_mkdir(api, dir);
        return win32::win_file_write_atomic(api, &format!("{}\\{}", dir, file), data);
    }

    pub fn pf_session_encode(h: &history::SessionHistory, tabs: i32, active: i32) -> String {
        let mut out = String::from("FBSESSION 1\n");
        let mut a = 0;
        let mut k = 0;
        let mut t = 0;
        while t < tabs {
            if h.len[t] > 0 {
                if t == active { a = k; }
                k += 1;
            }
            t += 1;
        }
        out.push_str(&format!("active\t{}\n", a));
        t = 0;
        while t < tabs {
            if h.len[t] > 0 {
                out.push_str(&format!("t\t{}\n", h.index[t]));
                let mut i = 0;
                while i < h.len[t] {
                    let e = history::hist_at(t, i);
                    let st = if h.state[e].len() > 4096 { String::from("") } else { persist::ps_clean(&h.state[e]) };
                    out.push_str(&format!("e\t{}\t{}\t{}\t{}\t{}\n", h.scroll_y[e], h.doc_id[e],
                        persist::ps_clean(&h.url[e]), persist::ps_clean(&h.title[e]), st));
                    i += 1;
                }
            }
            t += 1;
        }
        return out;
    }

    // Kết thúc một tab đang đọc: đặt index; trả 1 nếu tab có entry.
    fn pf_close_tab(h: &mut history::SessionHistory, t: i32, want: i32) -> i32 {
        if h.len[t] == 0 { return 0; }
        let mut w = want;
        if w < 0 || w >= h.len[t] { w = h.len[t] - 1; }
        history::hist_go(&mut *h, t, w);
        return 1;
    }

    // h phải mới (mọi len = 0). Trả (số tab, tab active).
    pub fn pf_session_decode(text: &str, h: &mut history::SessionHistory) -> (i32, i32) {
        if text.len() < 12 || ferbrowser::bytes::byt_substr(text, 0, 12) != "FBSESSION 1\n" { return (0, 0); }
        let maxt = h.len.len() as i32;
        let mut n = 0;
        let mut cur = -1;
        let mut want = 0;
        let mut act: i64 = 0;
        let mut start = 12;
        let mut i = 12;
        while i <= text.len() {
            if i == text.len() || (text[i] as i32) == 10 {
                let mut end = i;
                if end > start && (text[end - 1] as i32) == 13 { end -= 1; }
                let f = ferbrowser::net::net_split_char(&ferbrowser::bytes::byt_substr(text, start, end), 9);
                if f.len() == 2 && f[0] == "active" {
                    act = persist::ps_parse_num(&f[1]);
                } else if f.len() == 2 && f[0] == "t" {
                    if cur >= 0 { n += pf_close_tab(&mut *h, cur, want); }
                    cur = if n < maxt { n } else { -1 };
                    want = persist::ps_parse_num(&f[1]) as i32;
                } else if f.len() == 6 && f[0] == "e" && cur >= 0 && h.len[cur] < history::HIST_MAX {
                    let sc = persist::ps_parse_num(&f[1]);
                    let d = persist::ps_parse_num(&f[2]);
                    if sc >= 0 && sc <= 1000000000 && d >= 1 && d <= 1000000000 && f[3].len() > 0 && f[3].len() <= 8192 {
                        let st = if f[5].len() <= 4096 { f[5].clone() } else { String::from("") };
                        history::hist_push(&mut *h, cur, &f[3], &f[4], &st, d as i32);
                        history::hist_set_scroll(&mut *h, cur, sc as i32);
                    }
                }
                start = i + 1;
            }
            i += 1;
        }
        if cur >= 0 { n += pf_close_tab(&mut *h, cur, want); }
        let mut a = act as i32;
        if act < 0 || act >= (n as i64) { a = 0; }
        return (n, a);
    }
    ```
    - Bản chạy được của `pf_parent` và hai hàm codec (cùng 3 test ở mục Test) đã qua `ferra test pf_` trong project tạm `%TEMP%\fbprobe01\sess` (K33). Khác bản đó đúng 2 chỗ: `bytes::byt_substr` thành `ferbrowser::bytes::byt_substr` (`bytes.fer:119`), `bytes::net_split_char` thành `ferbrowser::net::net_split_char` (`net.fer:728`).
    - `pf_write` gọi `win_mkdir` ở mỗi lần ghi. Thư mục có rồi thì CreateDirectoryW chỉ báo lỗi, không hại gì (`win_mkdir` không trả kết quả, `win32.fer:1569-1577`).
  - `session.txt` (một dòng mỗi bản ghi, trường cách nhau bằng TAB):
    ```
    FBSESSION 1
    active <TAB> <thứ tự tab active trong file>
    t <TAB> <index>
    e <TAB> <scroll_y> <TAB> <doc_id> <TAB> <url> <TAB> <title> <TAB> <state>
    ```
    - Ghi: mỗi tab có `hist.len[t] > 0` thành một dòng `t` và `len` dòng `e`, theo thứ tự entry. `url`, `title`, `state` qua `ps_clean` (TAB, CR, LF thành dấu cách, `persist.fer:31-45`). `state` dài hơn 4096 byte thì ghi rỗng (= null). ponytail: tab chưa có entry (đang tải lần đầu) bị bỏ, `active` đánh lại theo thứ tự trong file. Nâng cấp: ghi tab đó với một `e` là `pend_url`.
    - Đọc: header sai thì bỏ cả file. Dòng lạ, số sai, `doc_id < 1`, url rỗng hoặc dài hơn 8192: bỏ dòng. Dòng `e` trước dòng `t` đầu tiên: bỏ. Quá `MAX_TABS` tab (độ dài cột `hist.len`) hoặc quá `HIST_MAX` entry: bỏ phần thừa. `index` ngoài `[0, len)` thì lấy entry cuối. `active` ngoài `[0, n)` thì 0. CR cuối dòng bị bỏ (file sửa tay bằng Notepad).
    - Cỡ tệ nhất: 8 tab × 32 entry × (url 8192 + title 1024 + state 4096) ≈ 3,4 MiB, dưới trần 16 MiB của `win_file_read` (`win32.fer:1579`).
  - chrome.fer (3 hàm chuyển sang ở 1.6):
    - Xóa `sh_state_path` (gốc `main.fer:1719-1725`).
    - `pub fn sh_state_load(sh: &mut Shell, text: &str, cli_theme: bool)`: thay 1728-1736 bằng `if text.len() == 0 { return; }` và `let st = persist::ps_decode(text);`. Giữ nguyên 1737-1760.
    - `sh_state_save` thành `pub fn sh_state_text(sh: &Shell) -> String`: giữ 1773-1787, thêm `return persist::ps_encode(&st);`. Bỏ 1766-1772 (kiểm `persist_on`, đường dẫn) và 1788-1791 (`create_dir_all`, ghi file, log `state save ok=`).
    - `persist.fer:2` sửa thành `// One text file, %LOCALAPPDATA%\FerBrowser\Default\state.txt (no registry), written`.
  - host.fer:
    ```ferra
    fn h_save(sh: &Shell, hs: &BrowserHost, file: &str, text: &str) {
        if !sh.persist_on { return; }
        let t0 = std::time::unix_now_millis();
        let ok = profile::pf_write(&sh.api, &hs.profile_dir, file, text);
        println!("ferbrowser: profile save file={} ok={} ms={}", file, ok, std::time::unix_now_millis() - t0);
    }

    // Hẹn lưu session.txt, nhiều nhất 1 lần mỗi giây.
    fn h_touch_session(sh: &Shell, hs: &mut BrowserHost) {
        if hs.session_due == 0 { hs.session_due = win32::win_call0(sh.api.get_tick_count64) + 1000; }
    }
    ```
    - Dòng `profile save` thay `state save ok=` (`main.fer:1791`). Đã grep: không script nào đọc chuỗi cũ.
    - Gọi `h_touch_session` ở: `h_commit` (sau bước 5), `SameDocNav` và `h_go` cùng document (1.12, đã ghi), `h_new_tab`, `h_close_tab`, `h_switch_tab`, `TitleChanged` (106). ponytail: cuộn không hẹn lưu, chỉ ghi theo các lần trên và lúc thoát; bị Kill thì mất vị trí cuộn từ lần lưu cuối. Nâng cấp: hẹn 5 s khi `scroll_y` đổi.
  - Khởi động, `host_main` bước 4 (thay `main.fer:4812-4816`; `sh.persist_on` tính như 4813, nên `--bg`/`--dump` không có `--persist` thì không đọc, không ghi gì):
    ```ferra
    if sh.persist_on {
        hs.profile_dir = profile::pf_dir(&sh.api);
        if hs.profile_dir.len() == 0 { sh.persist_on = false; }
    }
    if sh.persist_on {
        let mut st = profile::pf_read(&sh.api, &hs.profile_dir, "state.txt");
        if st.len() == 0 {
            st = profile::pf_read(&sh.api, &profile::pf_parent(&hs.profile_dir), "state.txt");   // di trú từ bản cũ
        }
        sh_state_load(&mut sh, &st, cli_theme);
        let ck = profile::pf_read(&sh.api, &hs.profile_dir, "cookies.txt");
        let nc = ferbrowser::net::net_jar_load(&mut jar, &ck, true, ferbrowser::net::NET_JAR_MAX);
        println!("ferbrowser: profile dir={} cookies={}", hs.profile_dir, nc);
    }
    ```
  - Khôi phục phiên, `host_main` bước 5:
    1. `sh.persist_on` thì `let (n, a) = profile::pf_session_decode(&profile::pf_read(&sh.api, &hs.profile_dir, "session.txt"), &mut hist);`. Không persist thì n = 0.
    2. n > 0: `sh.tab_count = n; sh.active = a;`. Mỗi t < n: `e = hist_at(t, hist.index[t])`, `tab_url[t] = hist.url[e]`, `tab_title[t] = hist.title[e]` (rỗng thì URL, như `main.fer:1628-1633`). `hs.next_doc` = `doc_id` lớn nhất trong mọi entry + 1, để `doc_id` mới không trùng entry cũ. `sh.addr = tab_url[a]`. Log `ferbrowser: session restore tabs=<n> active=<a>`.
    3. n > 0 và không có URL trên dòng lệnh (`!url_given`): `h_navigate(…, a, "", NAV_TRAVERSE, hist.index[a])`. Tab khác nạp lười khi được chọn (`h_switch_tab`, 1.10).
    4. n > 0 và `url_given`: `sh.tab_count < MAX_TABS` thì `h_new_tab(start_url)`, không thì `h_navigate(…, sh.active, start_url, NAV_NORMAL, -1)`.
    5. n == 0: `h_navigate(…, 0, start_url, NAV_NORMAL, -1)`. `--nav-delay` chỉ áp ở nhánh này.
  - Vòng `host_main` bước 9 (thay `main.fer:4945-4948`):
    - `sh.persist_dirty`: `= false`, `h_save(&sh, &hs, "state.txt", &sh_state_text(&sh))`.
    - `hs.session_due > 0 && tick >= hs.session_due`: `= 0`, `h_save(&sh, &hs, "session.txt", &profile::pf_session_encode(&hist, sh.tab_count, sh.active))`.
    - `hs.jar_due > 0 && tick >= hs.jar_due`: `= 0`, `h_save(&sh, &hs, "cookies.txt", &ferbrowser::net::net_jar_dump(&jar, true, 2147483647))`.
  - Thoát, bước 12 (thay `main.fer:4953-4954`): ghi cả 3 file như trên rồi mới `proc_kill` và poke `SH_QUIT`. Luồng UI chờ tối đa 3 s (`main.fer:5165-5171`).
  - ponytail: di trú chỉ đọc `FerBrowser\state.txt` cũ khi `Default\state.txt` chưa có; không xóa file cũ. Nâng cấp: xóa sau lần ghi `Default\state.txt` đầu tiên thành công.
  - ponytail: cookie phiên sống qua khởi động lại (cổng REWRITE:168 cần vậy: httpbin đặt cookie phiên, K30). LB cũng giữ cookie phiên khi khôi phục phiên (`LB:Libraries/LibWebView/Application.cpp:2890-2898`), chỉ bỏ khi không khôi phục (`LB:Libraries/LibWebView/CookieJar.cpp:962-975`). Nâng cấp: khi có tùy chọn tắt khôi phục phiên thì nạp `all = false`.
  - ponytail: không khóa profile. Hai cửa sổ FerBrowser cùng mở thì file ghi sau đè file ghi trước. LB kiểm `might_share_profile` (`Application.cpp:2888`). Nâng cấp: mutex tên `Local\FerBrowser-Default` qua `create_mutex` (CreateMutexA, đã có ở `win32.fer:787`); cửa sổ thứ hai chạy không persist.
  - Profile nằm trong thư mục cài, nên `shell-windows/packaging/uninstall.ps1:3-4` xóa cả profile, giống `state.txt` hiện nay. Giữ nguyên.
- **Các bước:**
  1. `profile.fer`: `pf_dir`, `pf_parent`, `pf_read`, `pf_write`. `mod profile;` trong main.fer.
  2. chrome.fer: `sh_state_load(text)`, `sh_state_text`, xóa `sh_state_path`. persist.fer: `pub fn ps_clean`, chú thích dòng 2.
  3. Codec `pf_session_encode`, `pf_session_decode` và 3 test. Chạy `ferra test pf_`.
  4. host.fer: `hs.profile_dir`, nạp lúc khởi động, `h_save`, `h_touch_session` và 7 chỗ gọi, vòng bước 9, bước 12.
  5. Khôi phục phiên (bước 5 của `host_main`).
  6. Test tay.
- **Tham chiếu:** REWRITE:510-514, :298. `LB:Libraries/LibWebView/Application.cpp:2888-2898`, `LB:Libraries/LibWebView/CookieJar.cpp:962-975`. `main.fer:1628-1633`, `1717-1792`, `4812-4816`, `4945-4957`, `5165-5171`. `persist.fer:5-9`, `31-45`, `64-79`, `112-132`. `win32.fer:1553-1567`, `1569-1577`, `1579-1614`, `1619-1660`. `net.fer:728`, `3208`. `shell-windows/packaging/install.ps1:9-10`, `shell-windows/packaging/uninstall.ps1:3-4`. K30, K31, K33.
- **Test:**
  - `cd shell-windows; ferra test pf_`. 3 test (trong `profile.fer`):
    ```ferra
    #[test]
    fn pf_session_roundtrip() {
        let mut h = history::hist_new(8);
        history::hist_push(&mut h, 0, "http://a/1", "A1", "", 1);
        history::hist_push(&mut h, 0, "http://a/2", "A2", "{\"k\":1}", 1);
        history::hist_set_scroll(&mut h, 0, 300);
        history::hist_go(&mut h, 0, 0);
        history::hist_push(&mut h, 2, "http://b/", "B\tx", "", 2);   // tab 1 rỗng: bị bỏ
        let text = pf_session_encode(&h, 3, 2);
        let mut g = history::hist_new(8);
        let (n, a) = pf_session_decode(&text, &mut g);
        assert_eq!(n, 2);
        assert_eq!(a, 1);
        assert_eq!(g.len[0], 2);
        assert_eq!(g.index[0], 0);
        assert_eq!(g.url[history::hist_at(0, 1)].clone(), "http://a/2");
        assert_eq!(g.state[history::hist_at(0, 1)].clone(), "{\"k\":1}");
        assert_eq!(g.scroll_y[history::hist_at(0, 1)], 300);
        assert_eq!(g.title[history::hist_at(1, 0)].clone(), "B x");
        assert_eq!(g.doc_id[history::hist_at(1, 0)], 2);
    }

    #[test]
    fn pf_session_bad_input() {
        let mut h = history::hist_new(8);
        let (n0, a0) = pf_session_decode("", &mut h);
        assert_eq!(n0, 0);
        assert_eq!(a0, 0);
        let (n1, a1) = pf_session_decode("FBSESSION 2\nt\t0\ne\t0\t1\thttp://x/\tx\t\n", &mut h);
        assert_eq!(n1, 0);
        assert_eq!(a1, 0);
        let txt = "FBSESSION 1\nactive\t7\ne\t0\t1\thttp://early/\t\t\nt\t99\ne\tx\t1\thttp://bad/\t\t\ne\t5\t1\thttp://ok/\tok\t\ne\t0\t0\thttp://nodoc/\t\t\ne\t0\t2\thttp://ok2/\t\t\nt\t0\ne\t0\t3\thttp://c/\t\t\n";
        let mut g = history::hist_new(8);
        let (n2, a2) = pf_session_decode(txt, &mut g);
        assert_eq!(n2, 2);
        assert_eq!(a2, 0);
        assert_eq!(g.len[0], 2);
        assert_eq!(g.index[0], 1);
        assert_eq!(g.url[history::hist_at(0, 0)].clone(), "http://ok/");
        assert_eq!(g.scroll_y[history::hist_at(0, 0)], 5);
        assert_eq!(g.len[1], 1);
        let mut many = String::from("FBSESSION 1\n");
        let mut i = 0;
        while i < 9 {
            many.push_str(&format!("t\t0\ne\t0\t1\thttp://t{}/\t\t\n", i));
            i += 1;
        }
        let mut m = history::hist_new(8);
        let (n3, a3) = pf_session_decode(&many, &mut m);
        assert_eq!(n3, 8);
        assert_eq!(a3, 0);
        assert_eq!(m.url[history::hist_at(7, 0)].clone(), "http://t7/");
    }

    #[test]
    fn pf_parent_cases() {
        assert_eq!(pf_parent("a\\b\\c"), "a\\b");
        assert_eq!(pf_parent("abc"), "");
    }
    ```
  - Tay: drive-bg theo quy ước 1.16 (từ gốc repo, `-Exe "$PWD\shell-windows\target"`, slowserver đang chạy), luôn có `-Lad` để không đụng profile thật. Trước mỗi lượt xóa `$env:TEMP\fb114`.
    - Lần 1: `-Work "$env:TEMP\fbw114a" -Lad "$env:TEMP\fb114" -Boot 3000 -Url "--scale=100 --persist http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:268,24;wait:500;char:http://127.0.0.1:18765/pushstate.html;key:13;wait:2000;key:34;wait:500;close"`. Kỳ vọng: `$env:TEMP\fb114\FerBrowser\Default\session.txt` có `active<TAB>1`, 2 dòng `t`, dòng `e` của pushstate có scroll N > 0. `run.log` có `profile save file=session.txt ok=true`. drive-bg in `closed exit=True`.
    - Lần 2: `-Work "$env:TEMP\fbw114b" -Lad "$env:TEMP\fb114" -Boot 3000 -Url "--scale=100 --persist" -Steps "wait:3000;dump:s1;click:68,24;wait:2000;dump:s2;close"`. Kỳ vọng: `session restore tabs=2 active=1`; `dumped s1 title=[…pushstate…]`; dòng `ferbrowser[r…]: mark restore` cuối của tab đó có `want=N got=M`, |N − M| ≤ 1; dòng `GET /counter.html` đầu tiên của slowserver trong lần 2 có `at=` ≥ `at=` của `sent up:68,24` (tab 0 nạp lười); `dumped s2 title=[…counter.html…]`.
    - Bị Kill: như lần 1 nhưng bỏ `;key:34;wait:500;close` và thêm `;wait:1500` (drive-bg Kill ở finally). `session.txt` vẫn có 2 dòng `t`.
    - Di trú: xóa `$env:TEMP\fb114m`, rồi `[void](New-Item -ItemType Directory -Force "$env:TEMP\fb114m\FerBrowser"); [IO.File]::WriteAllText("$env:TEMP\fb114m\FerBrowser\state.txt", "FBSTATE 1" + [char]10 + "bm http://127.0.0.1:18765/counter.html" + [char]10)`. Chạy `-Work "$env:TEMP\fbw114m" -Lad "$env:TEMP\fb114m" -Boot 3000 -Url "--scale=100 --persist http://127.0.0.1:18765/counter.html" -Steps "wait:3000;close"`. Kỳ vọng: `$env:TEMP\fb114m\FerBrowser\Default\state.txt` có dòng `bm http://127.0.0.1:18765/counter.html`.
- **Xong khi:** 3 test `pf_` xanh và `ferra test` của shell-windows xanh (gồm `ps_roundtrip`, `persist.fer:148-149`); 3 lần chạy tay (lần 1, lần 2, Kill) đạt 3 lượt liền; di trú đạt; chạy drive-bg không `--persist` thì `run.log` không có dòng `profile`; `grep -rn create_dir_all shell-windows/src` ra rỗng.
- **Rủi ro:**
  - Ghi đồng bộ trên luồng Browser. `win_file_write_atomic` gọi FlushFileBuffers (`win32.fer:1619-1660`), ổ chậm có thể mất vài chục ms và sinh `mark stall`. Xem `ms=` của `profile save`. Quá 50 ms thì lùi: thêm cờ bỏ flush cho `session.txt` và `cookies.txt` (chỉ mất file khi mất điện), hoặc ghi ở luồng riêng.
  - `win_file_write_atomic` poke từng byte. Session tệ nhất 3,4 MiB có thể chậm (chưa đo). `ms=` lớn thì hạ trần url/state khi ghi.
  - Bị Kill (không qua `close`): mất tối đa 1 s thay đổi phiên, cookie và vị trí cuộn từ lần lưu cuối.
  - `session.txt` hỏng: mất phiên, không crash (test `pf_session_bad_input`).
  - Hai cửa sổ cùng profile ghi đè nhau (ponytail ở trên).

#### 1.15 Crash và sad-tab
- **Phụ thuộc:** 1.10, 1.11. Test cần `crash.html` và `--debug-crash` (0.2), drive-bg 1.16 bước 1.
- **Ước lượng:** 6 giờ
- **File:** sửa `chrome.fer` (thêm `sh_draw_sad_tab`). Sửa `host.fer`: thêm `h_dead_code`; `h_proc_dead` vai 1 (đã viết ở 1.10) thêm status; `h_compose` bước 4; `h_on_click`.
- **Thiết kế:**
  - Bản cũ: một tiến trình, `panic!` ở đâu cũng làm cả trình duyệt thoát mã 101 (K10, bảng 0.2 dòng crash).
  - Phát hiện: vòng host bước 5 (1.10). `ipc_try_read_frame` trả −1 nghĩa là ống gãy: renderer đã đóng đầu ghi, thường là vì chết. Peek trả FALSE khi ống rỗng và bên ghi đã đóng (K29). Con chỉ giữ đúng hai đầu ống của nó (1.4 bước 2.6, ponytail), nên ống gãy ngay khi con chết. Không dùng Ping/Pong để dò: Ping/Pong chỉ để điều tiết (1.4).
  - Mã thoát: ống gãy có thể tới trước khi handle tiến trình signal. Chờ tối đa 20 ms, chỉ khi crash:
    ```ferra
    // host.fer
    fn h_dead_code(x: &mut IpcApi, pt: &ProcTable, slot: i32) -> i64 {
        let c = proc_poll_exit(&mut *x, pt, slot);
        if c != -1 { return c; }
        let _w = win32::win_call2(x.wait_single, pt.hproc[slot], 20);
        return proc_poll_exit(&mut *x, pt, slot);   // vẫn -1 thì log code=-1; proc_kill dọn
    }
    ```
  - Vẽ, trong `chrome.fer` (cạnh `sh_fill_rect:552`, `sh_rrect:678`, `sh_text_w:808`, `sh_text:950`; tọa độ logic như `main.fer:2979-2988`):
    ```ferra
    pub fn sh_draw_sad_tab(sh: &mut Shell, font: &ferbrowser::font::Font, many: bool) {
        let lvw = sh_lvw(&*sh);
        let lvh = sh_lvh(&*sh);
        let bg = sh.th.page;
        let fg = sh.th.text;
        sh_fill_rect(&mut *sh, 0, theme::CHROME_H, lvw, lvh, bg);
        let msg = if many { String::from("Tab này gặp sự cố nhiều lần") } else { String::from("Tab này đã gặp sự cố") };
        let _m = sh_text(&mut *sh, font, 40, theme::CHROME_H + 60, &msg, theme::fs_panel(), theme::W_SEMI, fg);
        let btn = if many { sh.th.border } else { sh.th.accent };
        let lc = if many { sh.th.text2 } else { sh.th.on_accent };
        sh_rrect(&mut *sh, 40, theme::CHROME_H + 100, 120, 36, theme::R_BTN, btn, false);
        let tw = sh_text_w(font, "Tải lại", theme::fs_panel(), theme::W_MED);
        let _t = sh_text(&mut *sh, font, 40 + (120 - tw) / 2, theme::CHROME_H + 123, "Tải lại", theme::fs_panel(), theme::W_MED, lc);
    }
    ```
    Nút: x 40..160, y `CHROME_H + 100`..`CHROME_H + 136` (184..220 khi `CHROME_H` = 84, `theme.fer:15`). Cỡ chữ như nút của trang (`theme.fer:42`), đậm như tiêu đề panel (`main.fer:3938`). `many` thì nút xám (`border`), bấm không làm gì.
  - `h_proc_dead` vai 1 (1.10) thêm: t đang hiện thì `sh.status = "Tab crashed"`, `load_pct = 100`, `load_ms = 0` (status bar không còn "Loading …").
  - `h_compose` bước 4 (1.10): `src < 0 && hs.crashed[a] && hs.act[a] < 0` thì `sh_draw_sad_tab(&mut *sh, font, hs.crash_count[a] >= CRASH_MAX)`. Lớp phủ (menu, find, tải xuống) vẽ sau ở bước 5 nên vẫn dùng được.
  - `h_on_click`: tọa độ chuột đặt tên `cx`, `cy` (`x` đã là `IpcApi`, 1.10). Chèn sau phần bỏ focus ô địa chỉ (`main.fer:4156-4161`), trước nhánh viewport (`4162`):
    ```ferra
    let a = sh.active;
    if hs.crashed[a] && hs.act[a] < 0 && cy >= theme::CHROME_H && cy < sh.win_h - theme::STATUS_H {
        if cx >= 40 && cx < 160 && cy >= theme::CHROME_H + 100 && cy < theme::CHROME_H + 136 && hist.len[a] > 0 {
            let ti = hist.index[a];
            h_navigate(&mut *sh, &mut *hs, &mut *pt, &mut *x, &mut *hist, &mut *jar, a, "", NAV_RELOAD, ti);
        }
        return true;   // click khác trên sad-tab: bỏ, không gửi Input
    }
    ```
    Click viewport tới từ `WM_LBUTTONDOWN` (`main.fer:4603-4614`, gọi ở 4611). `h_navigate` bước 4 (1.11) tự chặn khi `crash_count ≥ CRASH_MAX` và in `ferbrowser: crash-limit tab=<t>`. F5, Ctrl+R đi cùng đường RELOAD nên cùng luật.
  - Luật đếm (đã ở 1.10, 1.11, nhắc lại một chỗ): act chết thì `crash_count[t] += 1`; crash cách `nav_at[t]` hơn 30 s thì đếm lại từ 1. `h_navigate` tới URL khác `tab_url[t]` thì về 0. `h_commit` đặt `crashed[t] = false`, không xóa `crash_count`. pend chết là nav-fail, không tính (REWRITE:489). Không tự respawn: chỉ người dùng bấm Tải lại (hoặc F5, Ctrl+R, Back/Forward) mới spawn. `h_switch_tab` không tự tải tab `crashed` (1.10).
  - So với LB: LB luôn respawn WebContent ngay (`ViewImplementation.cpp:5554`, hàm ở 5592), rồi hoặc tự khôi phục trang, hoặc hiện overlay chờ người dùng (`5577-5583`). LB chỉ đếm crash ở chế độ tự khôi phục (`5540-5547`), ngưỡng 5 (`5538`), timer 1 s xóa bộ đếm (`146-150`). Ở đây luôn là kiểu overlay, nên dùng cửa sổ 30 s thay timer 1 s.
  - ponytail: tab chạm ngưỡng thì khóa tới khi người dùng gõ URL khác (hoặc mở tab mới). Nâng cấp: mở khóa sau 30 s.
  - ponytail: renderer treo (vòng lặp JS vô hạn) không thành sad-tab, chỉ tab đó đứng. Đóng tab giết nó (1.10). Nâng cấp: `ping_at` treo quá 10 s thì hiện "Trang không phản hồi" kèm nút dừng (REWRITE:125).
- **Các bước:**
  1. `sh_draw_sad_tab` trong chrome.fer. `h_dead_code`, nối vào vòng bước 5.
  2. `h_compose` bước 4, status trong `h_proc_dead`.
  3. Nút Tải lại trong `h_on_click`. Kiểm F5 trên sad-tab.
  4. Chạy test 3 lần liền.
- **Tham chiếu:** REWRITE:484-490, :167. `LB:Libraries/LibWebView/ViewImplementation.cpp:146-150`, `5538-5547`, `5554`, `5577-5583`, `5592`. `main.fer:445-451`, `552`, `678`, `808-813`, `950-959`, `2979-2988`, `3938`, `4155-4162`, `4603-4614`. `theme.fer:15`, `34`, `41-46`, `48-66`, `86-98`. K10, K29.
- **Test (tay, drive-bg theo quy ước 1.16, slowserver đang chạy):**
  - `-Work "$env:TEMP\fbw115" -Boot 3000 -Url "--scale=100 --theme=light --debug-crash http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:400,300;click:400,300;click:400,300;click:268,24;wait:1000;char:http://127.0.0.1:18765/crash.html?auto;key:13;wait:3000;dump:sad1;click:68,24;wait:500;click:400,300;wait:300;dump:c4;click:308,24;wait:300;click:100,202;wait:3000;click:100,202;wait:3000;click:100,202;wait:3000;click:100,202;wait:3000;dump:sad5;click:100,202;wait:1000"`.
  - Kỳ vọng ở `run.log`:
    - 5 dòng `ferbrowser: renderer-exit rid=… code=101 tab=1 count=1` … `count=5`, `rid` khác nhau. Không dòng `renderer-exit` nào có `tab=0`.
    - Click viewport xử lý ở `WM_LBUTTONDOWN`, nên so với dòng `sent down:`. Sau mỗi `sent down:100,202` (trừ lần cuối) có `mark nav-start … url=http://127.0.0.1:18765/crash.html?auto` với `at` lớn hơn.
    - Sau `sent down:100,202` cuối: `ferbrowser: crash-limit tab=1`, không còn `mark nav-start`.
    - `dumped c4 title=[…count=4…]`: tab 0 vẫn chạy. Không `mark nav-start` nào có `at` giữa `sent up:68,24` và `sent down:308,24` (đổi tab không tải lại; dòng `dumped` không có `at`).
    - `run.err` có `ferbrowser: debug crash`.
  - Kỳ vọng ở ảnh: `sad1.png` có chữ "Tab này đã gặp sự cố"; `sad5.png` có chữ "Tab này gặp sự cố nhiều lần". Đọc màu nút:
    `Add-Type -AssemblyName System.Drawing; $b = [Drawing.Bitmap]::FromFile("$env:TEMP\fbw115\sad1.png"); $b.GetPixel(50,188); $b.Dispose()`
    `sad1.png` cho R 179, G 74, B 31 (`accent` #B34A1F, `theme.fer:95`). `sad5.png` cho R 213, G 218, B 225 (`border` #D5DAE1, `theme.fer:92`).
- **Xong khi:** test trên đạt 3 lần liền; test 1.10 (counter) vẫn đạt; `ferra test` xanh.
- **Rủi ro:**
  - `h_dead_code` chờ 20 ms trên luồng Browser, chỉ khi có crash. Chấp nhận.
  - Tiến trình chưa kịp thoát sau 20 ms thì log `code=-1`. Vẫn tính crash. Test chấp nhận `code=-1` tối đa 1/5 dòng; nhiều hơn thì tăng lên 50 ms.
  - Renderer crash trước `NavCommitted` (pend) thì thành nav-fail, sad-tab không hiện, trang cũ giữ nguyên. Đúng REWRITE:489.

#### 1.16 Đo cổng Đợt 1
- **Phụ thuộc:** bước 1 (drive-bg) không phụ thuộc gì, làm trước test của 1.10. Bước 2-4 sau 1.1-1.15 và sau Đợt 0 (bảng baseline, `fb-measure.ps1`).
- **Ước lượng:** 8 giờ
- **File:** sửa `shell-windows/scripts/drive-bg.ps1` (dòng 4, quanh 24, 32-35, thêm 3 bước sau 36, thêm một khối trước 40). Sửa `tests/pages/README.md`: cột "Kỳ vọng Đợt 1" ghi theo số đo thật, thêm mục "Kịch bản cổng Đợt 1" (REWRITE:520).
- **Thiết kế:**
  - Quy ước chạy cho mọi test tay của Đợt 1:
    - Build: `cd shell-windows; ferra build --target windows-x86_64` ra `shell-windows\target\ferbrowser.exe` (`shell-windows/README.md:18-23`). `target/` đã bị ignore (`shell-windows/.gitignore:1`).
    - Chép một lần `%LOCALAPPDATA%\FerBrowser\cacert.pem` vào `shell-windows\target\`, để cùng bộ CA với bản cài. Trình duyệt tìm `cacert.pem` cạnh exe, rồi ở thư mục hiện tại (`main.fer:282-293`). drive-bg chạy exe với thư mục làm việc là `-Exe` (`drive-bg.ps1:24`).
    - Chạy từ gốc repo: `powershell -File shell-windows\scripts\drive-bg.ps1 -Exe "$PWD\shell-windows\target" -Work <thư mục tạm mới> -Boot 3000 -Url "<cờ> <url>" -Steps "<bước>"`. Mặc định `-Boot` là 20000 (`drive-bg.ps1:4`); bước đầu luôn là `wait:` nên 3000 là đủ.
    - slowserver (0.3) đang chạy. Không có FerBrowser nào khác đang chạy: drive-bg tìm cửa sổ theo class (`drive-bg.ps1:17-18`), và các phép đếm `Get-Process ferbrowser` dưới đây cần máy sạch.
    - Có `--persist` thì luôn có `-Lad <thư mục tạm>` (K34).
    - Trước khi bắt đầu 1.10: chép `ferbrowser.exe` bản cuối Đợt 0 và `cacert.pem` vào `%TEMP%\fb-base0`. Cổng 169 so với bản này.
  - drive-bg, phần thêm (giữ nguyên phần còn lại):
    ```powershell
    # dòng 4: thêm tham số cuối
    param([Parameter(Mandatory=$true)][string]$Work,[string]$Exe="$env:LOCALAPPDATA\FerBrowser",[string]$Url,[string]$Steps,[int]$Boot=20000,[string]$Lad="")
    # trước dòng 24
    function Get-Ms { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $sent = New-Object System.Collections.ArrayList
    function Send-Mark([string]$v) { $t = Get-Ms; [void]$sent.Add([pscustomobject]@{ v = $v; t = $t }); "sent $v at=$t" }
    if ($Lad) { [void](New-Item -ItemType Directory -Force $Lad); $oldLad = $env:LOCALAPPDATA; $env:LOCALAPPDATA = $Lad }
    # ngay sau dòng 24: tiến trình con đã chép môi trường, trả lại cho phiên
    if ($Lad) { $env:LOCALAPPDATA = $oldLad }
    ```
    Giá trị mặc định của `$Exe` tính lúc bind tham số, trước khi đổi biến, nên vẫn là thư mục cài.

    | Bước | Thay đổi |
    |---|---|
    | `click:x,y` (32-33) | `Send-Mark "down:$v"` ngay trước PostMessage 0x201; `Send-Mark "up:$v"` ngay trước 0x202 |
    | `char:s` (34) | `Send-Mark "char:$v"` trước ký tự đầu |
    | `key:n` (35) | `Send-Mark "key:$v"` trước 0x100 |
    | `wheel:d` (mới) | `Send-Mark "wheel:$v"; [void][D8]::PostMessageW($h,0x20A,[IntPtr]([int64]((([int]$v) -band 0xFFFF) * 65536)),[IntPtr]0x00200020)` |
    | `close` (mới, chỉ đặt cuối) | `$t = Get-Ms; [void][D8]::PostMessageW($h,0x10,[IntPtr]::Zero,[IntPtr]::Zero); "closed exit=$($p.WaitForExit(5000)) ms=$((Get-Ms) - $t)"` |
    | `procs` (mới) | `"procs n=$(@(Get-Process ferbrowser -ErrorAction SilentlyContinue).Count)"`. Đếm mọi `ferbrowser.exe` trên máy, nên cần máy sạch (quy ước trên) |

    - `wheel`: delta nằm ở word cao của wParam, có dấu (`win32.fer:306-317`). −120 cho wParam 0xFF880000, đúng giá trị `ferra-lang/fb-measure.ps1:53` gửi. Nhánh `main.fer:4694-4716` không đọc lParam. Ở zoom 100, −120 cuộn xuống 72 px (1.9: ScrollTo rel −delta·72/120·100/zoom).
    - `close`: WM_CLOSE vào nhánh `main.fer:5042`. UI chờ luồng Browser tối đa 3 s (5165-5171) rồi in `ferbrowser: exit` (5172). `finally` Kill giữ nguyên; tiến trình đã thoát thì lỗi bị bỏ qua (`drive-bg.ps1:41`).
  - Độ trễ input, thêm trước dòng 40:
    ```powershell
    $fr = @(Get-Content "$Work\run.log" | Select-String '^ferbrowser: mark input-frame at=(\d+)' | ForEach-Object { [int64]$_.Matches[0].Groups[1].Value })
    foreach ($s in $sent) {
      $f = $fr | Where-Object { $_ -ge $s.t } | Select-Object -First 1
      if ($f) { "lat $($s.v) ms=$($f - $s.t)" } else { "lat $($s.v) none" }
    }
    ```
    - `lat` = từ lúc gửi tới khung đầu tiên luồng Browser publish sau đó (mốc `input-frame`, 0.1; host phát ở 1.10). Hai bên đọc cùng đồng hồ `GetSystemTimeAsFileTime` (K32), nên so `at` trực tiếp, không cần trừ hao.
    - So theo `at`, không theo `in=`: `input_at` giữ input **đầu tiên** chưa có khung (0.1). Nếu nhấn chuột không sinh khung, khung của lúc nhả mang `in=` của lúc nhấn và sẽ không khớp với dòng `up`.
    - Chrome xử lý click ở `WM_LBUTTONUP` (`main.fer:4616-4640`), viewport ở `WM_LBUTTONDOWN` (4603-4614). Cổng đổi, đóng, mở tab và ô địa chỉ đọc `lat up:`; click vào trang đọc `lat down:`.
    - ponytail: khung của input trước, publish sau lúc gửi input này, cũng được tính (lat thấp hơn thật, tối đa một khung). Input không đổi gì trên màn hình thì lat lấy khung kế tiếp (cao hơn thật, an toàn). Chưa tính thời gian luồng UI blit. Nâng cấp: `input-frame` in số thứ tự input cuối đã xử lý.
  - `tests/pages/README.md`, mục "Kịch bản cổng Đợt 1": mỗi cổng một mục gồm lệnh, dòng log cần thấy, ngưỡng (chép từ "Cổng của đợt" bên dưới) và kết quả 3 lần chạy (ngày, số đo).
- **Các bước:**
  1. drive-bg: `-Lad`, `Send-Mark`, `wheel`, `close`, `procs`, khối `lat`. Chạy test dưới đây trên bản Đợt 0 (mốc `input-frame` đã có từ 0.1).
  2. Trước khi chấm: build mới, chép `cacert.pem`. Đo lại baseline cùng ngày bằng `%TEMP%\fb-base0` (0.4, Rủi ro).
  3. Chạy 7 cổng theo "Cổng của đợt", mỗi cổng 3 lần liền.
  4. Ghi README: cột "Kỳ vọng Đợt 1" của bảng 5 trang (0.2) và mục kịch bản.
- **Tham chiếu:** REWRITE:163-169, :520. `drive-bg.ps1:1-41`. `ferra-lang/fb-measure.ps1:53`. `main.fer:282-293`, `1720`, `4603-4640`, `4694-4716`, `5042`, `5165-5172`. `win32.fer:306-317`. K32, K34.
- **Test:**
  - `-Work "$env:TEMP\fbw116" -Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;procs;wheel:-120;wait:500;close"`. Kỳ vọng: `run.log` có `ferbrowser: scroll y=72` (`main.fer:2157`); stdout có `procs n=1` (bản Đợt 0 một tiến trình), `sent wheel:-120 at=…`, `lat wheel:-120 ms=<số>`, `closed exit=True`.
  - `-Lad`: tạo trước `$env:TEMP\fb116\FerBrowser` (bản Đợt 0 không tự tạo được, `main.fer:1789`, K31). Chạy lại lệnh trên, thêm `-Lad "$env:TEMP\fb116"` và cờ `--persist` trước URL. Kỳ vọng: `run.log` có `ferbrowser: state save ok=true` (`main.fer:1791`); có `$env:TEMP\fb116\FerBrowser\state.txt`; `LastWriteTime` của `%LOCALAPPDATA%\FerBrowser\state.txt` không đổi; `Test-Path "$env:LOCALAPPDATA\FerBrowser\Default"` vẫn là `False`.
- **Xong khi:** test trên đạt; 7 cổng đạt 3 lần liền; README điền đủ; `ferra test` xanh ở gốc repo và ở `shell-windows`.
- **Rủi ro:**
  - Đồng hồ thô hơn lúc đo K32 (bước ≥ 10 ms) thì `lat` lệch một bước. Lấy median của 3 lần, ghi bước đồng hồ vào README.
  - Mạng thật dao động (cổng 164 với Wikipedia, cổng 168 với httpbin, cổng 169): đo bản cũ và bản mới xen kẽ, cùng ngày.

### Thứ tự làm và đường găng
- Phụ thuộc cứng: 1.1 → 1.2 → {1.3, 1.4} → 1.5 → 1.8 → 1.10 → 1.11 → {1.12, 1.14, 1.15} → 1.16 bước 2-4.
- Làm sớm, ngoài đường găng:
  - 1.7: không phụ thuộc gì. 1.6: ngay sau Đợt 0.
  - 1.13 bước 1-2 (engine): phải xong trước 1.8 bước 3. 1.13 bước 3-5: ngay sau 1.10 (1.13, Rủi ro).
  - 1.12 bước 1-2 (engine), 1.14 bước 1-3 (profile.fer, codec; cần 1.6, 1.7): làm lúc rảnh.
  - 1.16 bước 1 (drive-bg): trước test của 1.10. 1.9: song song với 1.10, xong trước test của 1.10 (test bấm vào trang).
- Giờ của phần tách: 1.12 bước 1-2 khoảng 5, bước 3-5 khoảng 7. 1.13 bước 1-2 khoảng 4, bước 3-5 khoảng 4. 1.14 bước 1-3 khoảng 4, bước 4-6 khoảng 4. 1.16 bước 1 khoảng 2, bước 2-4 khoảng 6.
- Đường găng (đủ người, đã kéo sớm như trên): 1.1 (10) → 1.2 (6) → 1.4 (8) → 1.5 (6) → 1.8 (13) → 1.10 (14) → 1.11 (12) → 1.12 bước 3-5 (7) → 1.16 bước 2-4 (6) = **82 giờ**. Không kéo sớm thì 89 giờ.
- Một người: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.13 bước 1-2, 1.8, 1.9, 1.16 bước 1, 1.10, 1.13 bước 3-5, 1.11, 1.12, 1.14, 1.15, 1.16 bước 2-4. 136 giờ.
- Hai người (giờ tính từ đầu Đợt 1):

  | Người | Việc [bắt đầu, xong] |
  |---|---|
  | A | 1.1 [0,10], 1.2 [10,16], 1.4 [16,24], 1.5 [24,30], 1.8 [30,43], 1.10 [43,57], 1.11 [57,69], 1.12 bước 3-5 [69,76], 1.16 bước 2-4 [79,85] |
  | B | 1.7 [0,5], 1.6 [5,11], 1.13 bước 1-2 [11,15], 1.3 [16,22], 1.12 bước 1-2 [22,27], 1.14 bước 1-3 [27,31], 1.16 bước 1 [31,33], 1.9 [43,51], 1.13 bước 3-5 [57,61], 1.14 bước 4-6 [69,73], 1.15 [73,79] |

  - Lịch khoảng 85 giờ. B rảnh ở [15,16], [33,43], [51,57], [61,69]: review code của A, kiểm tọa độ nút bằng `dump:` (1.10, Rủi ro), ghi README.
  - [57,61]: A và B cùng sửa host.fer (1.11 và 1.13 bước 4). Chia theo hàm, merge mỗi ngày.
- Tổng Đợt 1: 136 giờ công. Cả hai đợt: 151 giờ công.

### Cổng của đợt
Chép từ REWRITE:163-169. Mỗi cổng: lệnh, trang thử, dòng log cần thấy, ngưỡng. Lệnh drive-bg phải đạt 3 lần liền. fb-measure chạy một lần với `-Runs` ghi bên cạnh. Median ghi vào README (1.16 bước 4).

- Chuẩn bị chung (theo quy ước 1.16):
  - Build `shell-windows\target\ferbrowser.exe`, chép `cacert.pem`. Không FerBrowser nào khác đang chạy.
  - Bật slowserver một lần, log ra file: `Start-Process "$PWD\tests\pages\slowserver.exe" -WorkingDirectory $PWD -WindowStyle Hidden -RedirectStandardOutput "$env:TEMP\slow.log"`.
  - Mỗi lần chạy drive-bg (từ gốc repo):
    ```powershell
    $W = "$env:TEMP\<tên>"; Remove-Item -Recurse -Force $W, "$W.txt" -ErrorAction SilentlyContinue
    $t0 = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    powershell -File shell-windows\scripts\drive-bg.ps1 -Exe "$PWD\shell-windows\target" -Work $W -Boot 3000 <-Lad> -Url "<Url>" -Steps "<Steps>" | Tee-Object "$W.txt"
    Start-Sleep 2; @(Get-Process ferbrowser -ErrorAction SilentlyContinue).Count   # phải là 0 (job object, K22)
    ```
  - Đọc: `$W.txt` (dòng `sent`, `lat`, `dumped`, `procs`, `closed`); `$W\run.log` (`mark`, `scroll y=`, `renderer-exit`); `slow.log`, chỉ dòng có `at=` ≥ `$t0`. "Sau X" nghĩa là `at` lớn hơn `at` của X. Dòng không có `at` thì so thứ tự dòng trong cùng file.
  - "Luồng Browser bị chặn" = dòng `ferbrowser: mark stall` (không có `[r…]`). "Luồng UI bị chặn" = `probe_max` của fb-measure.

- **:163 Đổi tab < 50 ms, không tải lại.** Trang `counter.html`.
  - `$W = "$env:TEMP\gate163"`, `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:400,300;click:400,300;click:400,300;click:268,24;wait:3000;click:68,24;wait:500;dump:back;click:308,24;wait:500"`.
  - Đạt: `dumped back title=[count=3…]`; `lat up:68,24` và `lat up:308,24` < 50; không `mark nav-start` nào sau `sent up:68,24`; `slow.log` đúng 1 dòng `GET /counter.html`.
- **:164 Thao tác tab và thanh địa chỉ < 100 ms trong lúc tải; Browser và UI không bị chặn quá 50 ms.** Kéo tab chưa có (xem "Sửa REWRITE.md"), nên đo đổi, mở, đóng tab và gõ địa chỉ.
  - A, `slowbody.html`: `$W = "$env:TEMP\gate164a"`, `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:268,24;wait:500;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;click:68,24;wait:300;click:308,24;wait:300;click:300,62;char:abc;wait:300;click:508,24;wait:500;click:466,24;wait:12000"`. Đạt: `lat` của `up:68,24`, `up:308,24`, `up:300,62`, `char:abc`, `up:508,24`, `up:466,24` đều < 100; không `mark stall` của luồng Browser có `at` trong [`at` của `nav-start … slowbody`, +12000]; không có `mark nav-commit … slowbody` (tab bị đóng khi còn pending).
  - B, UI và Browser khi tải thật: `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir "$PWD\shell-windows\target" -Runs 3 -Url <url>` với `http://127.0.0.1:18765/slowbody.html?ms=10000`, `http://127.0.0.1:18765/wiki-slow?ms=5000`, `https://en.wikipedia.org/wiki/Web_browser` (thêm `-Seconds 60`). Đạt: mọi dòng `RUN` có `stall_max=0` và `probe_max` ≤ 50.
  - C, `longscript.html` (renderer treo): `$W = "$env:TEMP\gate164c"`, `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:268,24;wait:500;char:http://127.0.0.1:18765/longscript.html;key:13;wait:4000;click:68,24;wait:300;click:300,62;char:abc;wait:300;procs;click:466,24;wait:1000;procs"`. Đạt: `lat up:68,24`, `lat char:abc`, `lat up:466,24` < 100; số ở dòng `procs` thứ hai bằng dòng thứ nhất trừ 1 (đóng tab giết renderer treo); không `mark stall` của luồng Browser sau `nav-start … longscript`.
- **:165 Trang cũ hiển thị và cuộn được tới `nav-commit`; Esc hủy, trang cũ còn nguyên.**
  - A, Stop: `$W = "$env:TEMP\gate165a"`, `-Url "--scale=100 http://127.0.0.1:18765/counter.html" -Steps "wait:3000;click:400,300;click:300,62;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;click:400,300;dump:pend;key:27;wait:10000;click:400,300;dump:stop"`. Đạt: `dumped pend title=[count=2…]` (trang cũ nhận click khi pending); `mark nav-cancel` cùng `nav=` với `nav-start … slowbody`, sau `sent key:27`; không `nav-commit … slowbody`; không `mark nav-start` nào sau `sent key:27`; `dumped stop title=[count=3…]`; `slow.log` có `GET /slowbody.html?ms=10000` và đúng 1 dòng `GET /counter.html`.
  - B, cuộn khi pending: `$W = "$env:TEMP\gate165b"`, `-Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;click:300,62;char:http://127.0.0.1:18765/slowbody.html?ms=10000;key:13;wait:1000;key:34;wait:500;wheel:-120;wait:12000"`. Đạt: giữa `nav-start … slowbody` và `nav-commit … slowbody` có ≥ 2 dòng `ferbrowser: scroll y=`, dòng sau bằng dòng trước + 72 (wheel −120 ở zoom 100, 1.16); `lat key:34` và `lat wheel:-120` < 100. Nếu 1.5 phải chuyển renderer sang log riêng (`run-r<rid>.log`, bảng "Chưa kiểm") thì thay bằng: `at` của `input-frame` đầu tiên sau `sent key:34` nhỏ hơn `at` của `nav-commit … slowbody`.
- **:166 Back/Forward khôi phục cuộn lệch ≤ 1 px; `pushState` rồi Back nhận `popstate`, không request mạng.**
  - A, same-document: đúng lệnh "Same-doc" ở test tay 1.12, `$W = "$env:TEMP\gate166a"`. Đạt: `dumped p1 title=[pushed=1…]`; `dumped p2 title=[pop state=null url=http://127.0.0.1:18765/pushstate.html…]`; `dumped p3 title=[pop state={"k":1} url=http://127.0.0.1:18765/pushstate.html?step=1…]`; `slow.log` đúng 1 dòng `GET /pushstate.html`; `run.log` đúng 1 dòng `mark nav-start`.
  - B, khác document, cả Back và Forward: `$W = "$env:TEMP\gate166b"`, `-Url "--scale=100 http://127.0.0.1:18765/pushstate.html" -Steps "wait:3000;key:34;key:34;wait:500;click:300,62;char:http://127.0.0.1:18765/pushstate.html?b=1;key:13;wait:2000;key:34;key:34;key:34;wait:500;click:24,62;wait:2000;click:60,62;wait:2000"`. Đạt: đúng 4 dòng `mark nav-start` (#1 tải đầu, #2 `?b=1`, #3 Back, #4 Forward). N1 = `scroll y=` cuối cùng trước #2; N2 = `scroll y=` cuối cùng trước #3. Dòng `ferbrowser[r…]: mark restore` có `nav=` của #3 là `want=N1 got=M1`, của #4 là `want=N2 got=M2`; |N1 − M1| ≤ 1 và |N2 − M2| ≤ 1.
- **:167 Crash chỉ hỏng tab đó; Tải lại cho renderer mới; 5 lần thì ngừng.** Trang `crash.html?auto` và `counter.html`.
  - Đúng lệnh test tay 1.15, `$W = "$env:TEMP\gate167"`, `-Url "--scale=100 --theme=light --debug-crash http://127.0.0.1:18765/counter.html"`.
  - Đạt: 5 dòng `renderer-exit … code=101 tab=1 count=1` … `count=5`, `rid` khác nhau (cho phép ≤ 1 dòng `code=-1`), không dòng nào `tab=0`; sau mỗi `sent down:100,202` trừ lần cuối có `mark nav-start … crash.html?auto`; sau lần cuối có `crash-limit tab=1` và không còn `nav-start`; `dumped c4 title=[count=4…]`; điểm (50,188) của `sad1.png` là (179,74,31), của `sad5.png` là (213,218,225).
- **:168 Cookie còn sau khởi động lại.**
  - Cục bộ (chấm cổng): xóa `$env:TEMP\gate168`. Lượt 1: `$W = "$env:TEMP\gate168a"`, `-Lad "$env:TEMP\gate168" -Url "--scale=100 --persist http://127.0.0.1:18765/cookie" -Steps "wait:3000;close"`. Đạt: `closed exit=True`; `$env:TEMP\gate168\FerBrowser\Default\cookies.txt` có `fbtest`.
  - Lượt 2: `$W = "$env:TEMP\gate168b"`, cùng `-Lad`, `-Url "--scale=100 --persist http://127.0.0.1:18765/echo-cookie" -Steps "wait:3000;dump:g;close"`. Đạt: `run.log` có `profile dir=… cookies=1`; `dumped g title=[cookie=[fbtest=1]…]`; `slow.log` có `GET /echo-cookie cookie=[fbtest=1]`; tính từ `$t0` của lượt 1 chỉ có 1 dòng `GET /cookie`. Dòng cuối chứng minh cookie đến từ `cookies.txt`: tab `/cookie` khôi phục ở lượt 2 nạp lười, không tải lại (1.14, khôi phục phiên mục 4).
  - Bị Kill: như trên, nhưng lượt 1 thay `close` bằng `wait:1500` (drive-bg Kill ở `finally`). Đạt như trên (lưu theo `jar_due` 1 s, 1.13).
  - httpbin, đúng câu chữ của cổng (chạy khi có mạng; httpbin trả lời thì phải đạt): xóa `$env:TEMP\gate168h`. Lượt 1: `$W = "$env:TEMP\gate168ha"`, `-Lad "$env:TEMP\gate168h" -Url "--scale=100 --persist https://httpbin.org/cookies/set?fbtest=1" -Steps "wait:6000;close"`. Đạt: `cookies.txt` có dòng `httpbin.org` với `fbtest` (cookie phiên, K30). Lượt 2: `$W = "$env:TEMP\gate168hb"`, `-Url "--scale=100 --persist https://httpbin.org/cookies" -Steps "wait:6000;dump:h;close"`. Đạt: `$W\cur.bmp.html` có `fbtest` (DOM dump cạnh ảnh, `main.fer:4872-4876`; Đợt 1 qua `DumpDom`, 1.10 vòng bước 6).
- **:169 example.com tới khung đầu ≤ baseline + 100 ms, có spare sẵn.**
  - `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir "$env:TEMP\fb-base0" -Url https://example.com/ -Runs 5`, rồi cùng lệnh với `-Dir "$PWD\shell-windows\target"`. Lặp lại theo thứ tự ngược (mới trước, cũ sau).
  - Đạt: ở cả hai lượt, `fp_med` của bản mới ≤ `fp_med` của bản Đợt 0 + 100. `fp` = `first-paint − nav-start` (0.4). `-NavDelay` mặc định 2000 cho spare 2 s để sẵn sàng.
  - Xác nhận spare: `$W = "$env:TEMP\gate169"`, `-Url "--scale=100 --nav-delay=2000 https://example.com/" -Steps "wait:8000;procs"`. Đạt: dòng `mark renderer-ready … rid=R` đầu tiên có `at` nhỏ hơn `at` của `nav-start … example.com`; có `ferbrowser[rR]: mark load … nav=<nav của example.com>`; `procs n=3` (browser, act, spare mới).
- Chung: `ferra test` xanh ở gốc repo và ở `shell-windows` (REWRITE:518-519). `tests/pages/README.md` có mục "Kịch bản cổng Đợt 1": lệnh, ngưỡng, kết quả 3 lần (REWRITE:520).

### Rủi ro lớn và điều kiện dừng

| Dấu hiệu | Đo ở | Cách lùi | Dừng, báo người giao khi |
|---|---|---|---|
| Renderer khởi động chậm: `ms=` của `renderer-ready` > 500 | `run.log` (1.5), `boot_ms` (1.8) | Nạp CA lười (1.8, Rủi ro). Spare che phần còn lại | > 2000 ms. Cân nhắc một renderer chung cho mọi tab, vẫn tách khỏi browser |
| Renderer tốn RAM: Working Set > 200 MB | `(Get-Process -Id <pid>).WorkingSet64` (1.8) | Nạp CA lười. Cần nữa thì tắt spare (bỏ gọi `h_spare_ensure`); cổng 169 khi đó chịu thêm thời gian boot | > 400 MB. Như trên |
| `ipc_ms` > 5 | selftest 1.5 | html đi qua shm; snapshot jar lọc theo site của URL đích (1.13, Rủi ro) | > 20 ms |
| `px_ms` > 8 | selftest 1.5 | Gói 2 px vào một i64 (1.3 bước 4) | — |
| `CreateProcessW` làm `mark stall` > 50 ms | `run.log` quanh `nav-start` | Spawn spare sau 1 s rảnh. Còn stall thì spawn ở luồng riêng | Còn stall sau cả hai cách |
| `ipc-drop` khi duyệt bình thường | `run.log` | Tăng `IPC_PIPE_SIZE` (cỡ khác 1 MiB chưa kiểm) | Còn drop sau khi tăng: xem lại điều tiết (1.4) |
| Rách hình thấy bằng mắt | `dump:` | `FrameAck` (ponytail 1.3) | — |
| `frame_ms=` > 2 lần Đợt 0 | `run.log` | Xem `shm_copy_rows` (1.3 bước 5) | — |
| Ghi profile > 50 ms | `ms=` của `profile save` | Bỏ flush cho `session.txt`, `cookies.txt` (1.14, Rủi ro) | — |
| Cổng 169 trượt > 300 ms | fb-measure | — | Dừng ngay. Đo từng đoạn: spawn, Ready, Navigate, khung đầu |
| 1.10 làm sai hành vi cũ | test 1.10 | Giữ luồng cũ sau `--single` tới hết 1.11 | — |
| Tách chrome.fer vỡ build | build | Chuyển từng nhóm hàm, build sau mỗi nhóm (1.6) | — |
| Antivirus quét exe con | `renderer-ready ms=` | Spare che. Ghi số đo vào README | — |
| Đồng hồ thô | K32, README | Median 3 lần (1.16) | — |
| Màn hình 4K: 2 × 33 MB mỗi renderer | — | Chấp nhận ở Đợt 1 (1.3, Rủi ro) | — |

### Sửa REWRITE.md

| Dòng | Sai hoặc thiếu | Sửa thành |
|---|---|---|
| :30 | Gộp vai Hub với vai UI. Ở LB, UI giữ session history (`LB:Libraries/LibWebView/SessionHistory.h:25-26`), lịch sử duyệt web và bookmark (`LB:Documentation/ProcessArchitecture.md:54`). Hub giữ cookie, storage, IndexedDB, blob URL, quyền, font (`:54`), ghi navigable/document và chọn tiến trình (`:56`) | "Ladybird chia hai: UI giữ tab và session history; Hub giữ cookie, storage, quyền và chọn tiến trình. FerBrowser gộp cả hai vào tiến trình browser (luồng UI + luồng Browser)." Thiết kế không đổi |
| :114 | "BrowserHost (Hub)" | "BrowserHost (vai UI + Hub của LB)" |
| :42, :488 | `ViewImplementation.cpp:5476` là dòng đầu hàm `handle_web_content_process_crash` | Hằng `max_reasonable_crash_count = 5U` ở `:5538`, đếm ở `:5545`, gọi respawn ở `:5554`, hàm respawn ở `:5592` |
| :167, :488 | "từ lần thứ 5 thì không tự respawn" | Đợt 1 không tự respawn. Sad-tab có nút Tải lại. Đếm theo tab; crash cách lần điều hướng > 30 s thì đếm lại; đủ 5 thì chặn Tải lại (1.15) |
| :43 | `:1879 net_client_new()` | `main.fer:1880`. `WebContentClient.ipc:204-205` đúng (brief ghi 200-202 là sai); thêm `:206` `did_update_cookie` |
| :71 | "đã có … `ReadFile`" | WinApi không có ReadFile; chỉ `win_file_read` tự resolve (`win32.fer:1583`). `CreateMutexA` (787), `WriteFile` (784) có. ReadFile resolve trong `ipcwin.fer` (1.2) |
| :98 | Thiếu: LB mặc định tắt spare (`LB:Libraries/LibWebView/Settings.h:133`) | Thêm: Đợt 1 bật spare vì cổng :169; giá là RAM của một renderer rảnh |
| :122, :367 | `profile.fer` "gom `persist.fer` và `net_client_*_profile`" | Đợt 1: `profile.fer` chỉ có đường dẫn, đọc/ghi file, codec `session.txt` (1.14). `persist.fer` giữ nguyên. Renderer đặt `client.profile_dir = ""` nên `net.fer:1080-1083`, `2289-2291` không ghi profile |
| :125 | `fer://loi-tab` | Không cần: renderer đã chết nên host vẽ `sh_draw_sad_tab` (chrome.fer, 1.15). "Trang không phản hồi" để sau (ponytail 1.15) |
| :134 | "qua `win_call` trong `win32.fer`" | "qua `win_call` trong `ipcwin.fer`" |
| :139, :423-431 | Event + `front` + `seq` + kích thước trong header shm | Không cần: ống giữ thứ tự, `FramePresented` đi sau khi vẽ xong. Header chỉ magic, version, cap; buffer b ở 64 + b·cap; buffer trình bày ở `FramePresented.flags` bit0; w, h, scroll_y, doc_h trong `FramePresented` (1.3). Bỏ `CreateEventW`, `SetEvent` |
| :148 | "chạy bản release"; đo bằng `sh_log_t` | ferra 4.11.0 không có bản release (K1). `sh_log_t` in ms từ lúc chạy (`main.fer:388-396`), không so được giữa hai tiến trình. Dùng `mark … at=<unix ms>` (R4, 0.1) |
| :155 | `crash.html` "gọi native gây panic" | Chưa có native cho trang gọi. Trang gọi `console.log('__fbCrash')`; shell panic khi có `--debug-crash` (0.2) |
| :156 | Server cục bộ chưa định | `tests/pages/slowserver.fer` bằng Ferra `std::net` (0.3, K8); `?ms=N`, mặc định 3000, test Đợt 1 dùng 10000 |
| :164 | "kéo/đóng tab" | Kéo tab chưa có (`main.fer:4548` chỉ là debounce resize). Cổng đo đổi, mở, đóng tab và gõ địa chỉ. Kéo tab để sau |
| :168 | Không nói cookie phiên | httpbin đặt cookie phiên (K30). Ghi rõ: `cookies.txt` lưu cả cookie phiên (`net_jar_dump(…, true, …)`, 1.13), như LB khi khôi phục phiên (`LB:Libraries/LibWebView/Application.cpp:2894-2898`) |
| :298 | `Profiles\<tên>\` và `--profile=`, lệch với :512 (`Default\`) | Đợt 1 theo :512, không có `--profile=` |
| :359 | `GetCommandLineW` | `std::env::args()` (K25) |
| :360 | "Đầu vào là `TabStrip`" | Giữ `Shell`. 1.6 chỉ cắt-dán và thêm `pub` (K27) |
| :362 | `shm_map` | Gộp vào `shm_create`/`shm_open` (trả tuple, K17). Thêm `shm_name`, `shm_cap_for`, `shm_check`, `shm_close`, `shm_put_px`, `shm_copy_rows` (1.3) |
| :363 | "quản lý spare" trong proc.fer | Spare do host quản lý (`h_spare_ensure`, 1.10). proc.fer có `ProcTable` (1.4) |
| :368 | Thêm vào `win32.fer`; có `CreateEventW`, `SetEvent`, `GetCommandLineW` | Resolve trong `ipcwin.fer` (`IpcApi`; `win_k32_fn` thành `pub`, `win32.fer:1506`), không thêm vào `WinApi`. Bỏ 3 hàm đó. Đã có CloseHandle, WriteFile, WaitForSingleObject, RtlMoveMemory, Sleep (K21). Thêm ReadFile, PeekNamedPipe, CreatePipe, SetHandleInformation, CreateProcessW, TerminateProcess, GetExitCodeProcess, GetStdHandle, CreateJobObjectW, SetInformationJobObject, AssignProcessToJobObject, CreateFileMappingW, OpenFileMappingW, MapViewOfFile, UnmapViewOfFile, VirtualQuery, GetModuleFileNameW, GetCurrentProcessId; hằng `STARTF_USESTDHANDLES` (K23), `CREATE_NO_WINDOW` (K14) |
| :376-386 | Một `SessionHistory` cho mỗi `Tab`; tên `sh_hist_*` | Một `SessionHistory` phẳng cho mọi tab (R1, K3): cột dài `MAX_TABS·HIST_MAX` (HIST_MAX 32), entry `t·HIST_MAX + i`, `len`/`index` theo tab (1.7). Tên `hist_*` có tham số tab (`sh_hist_push` đã có ở `main.fer:1698`, R2). `sh_hist_target` → `hist_target` |
| :389-416 | `RendererProc` lồng trong `Tab`, `Tab` trong `Vec` | Cột song song: `ProcTable` (1.4) và cột tab trong `BrowserHost` (`act`, `pend`, `prev` là slot, 1.10). `jar`, `hist`, `pt` là biến cục bộ của `host_main`. `nav_id` = `sh.nav_seq`. Bỏ `frame_event`. `crash_count` theo tab |
| :419 | "dùng `Vec<Box<Tab>>` nếu trình biên dịch nhận" | Đã thử: `Vec<Box<Tab>>` (K2) và `Vec<Tab>` (K3) đều bị từ chối. Chốt mảng song song theo `MAX_TABS` |
| :433-469 | Thiếu định dạng khung | Khung: u32 len (cả 8 byte đầu), i32 kind, payload; kiểu u8, i32, str. Byte từng message ở 1.1 |
| :437-469 | Bảng message | Bỏ 1 `Init` (viewport qua 5, theme qua `Navigate.flags`), 10 `Shutdown` (kill thẳng), 102, 104 `NavFailed` (renderer tự dựng trang lỗi, `NavCommitted.flags` bit0), 105 (chưa có download, `main.fer:4801-4806`), 112 (`FramePresented` có `scroll_y`), 116 (engine không mở cửa sổ, `webhost.fer:4839`). Bỏ field `referrer`, `kind` (host giữ `pend_kind`), `doc_id_hint` (host cấp `doc_id`), `dir`. Thêm 11 `TraverseSameDoc`, 12 `DumpDom`, 117 `FindResult`, 118 `ShmReplaced` (:431 có nhắc, bảng thiếu). Navigate thêm `flags`, `html`. `SetViewport` = cw, ch, sc, zoom. `Input` bỏ wheel, button (wheel đi bằng `ScrollTo` rel). `ScrollTo` thêm `rel`. 113 `CookiesChanged` = ≤ 64 cặp url + header Set-Cookie, thay "jar delta" |
| :473 | Gửi `Init`, `CookieSnapshot`, `Navigate` | Gửi `SetViewport`, `CookieSnapshot`, `Navigate` (1.11 bước 10) |
| :476 | `LB:Libraries/LibFetch/Loader/GeneratedPagesLoader.cpp:19-59` | Không có trong refs (không có `Libraries/LibFetch/`; định nghĩa `load_error_page` cũng không thấy). Template ở `LB:Base/res/ladybird/templates/error.html`. `LocalNavigable.cpp:1755` là định nghĩa `populate_navigation_error_document`, `:1772` là lời gọi `load_error_page` bên trong, hàm được gọi ở `:1836` |
| :477 | `Navigate{url, error}` | Không cần field `error`: renderer tự thấy lỗi mạng, dựng trang lỗi như `main.fer:1889-1906`, commit URL gốc với `flags` bit0 (1.8 bước 4) |
| :478 | Gửi `Shutdown` rồi kill renderer cũ | Không có `Shutdown`. Renderer cũ thành `prev`, bị kill sau khung đầu của act mới (1.10, 1.11) |
| :479 | `sh_hist_target`; "chạy lại bước 1" cho cùng `doc_id` | `hist_target`. Cùng `doc_id` thì gửi `TraverseSameDoc` (kind 11) tới act, không tạo pending (1.12) |
| :486 | Chỉ `proc_poll_exit` cho `active` và `pending` | Phát hiện chết chủ yếu bằng ống gãy (`ipc_try_read_frame` = −1, K29). `proc_poll_exit` lấy mã thoát. Xét mọi slot đang sống: act, pend, prev, spare (1.10 vòng bước 5) |
| :489 | Pending chết = `NavFailed` | Giữ, thêm: không tính vào `crash_count` (1.15) |
| :497, :500 | `budget_ms = 8`, `Sleep(1)` | `web_page_pump(&mut wp, 0)` mỗi vòng (K19, `webhost.fer:3955-3959`); rảnh thì `Sleep(4)`, khớp :508 |
| :508 | "đọc lệnh UI từ khối shared (`SH_*`)" | Lệnh UI tới qua `PostThreadMessage` (`main.fer:5058-5066`); khối `SH_*` chỉ giữ HWND, TID, framebuffer, cờ (`main.fer:50-59`). Host đọc bằng PeekMessage như cũ (1.10 vòng bước 3) |
| :512 | Thiếu cách tạo thư mục và di trú | `Default\` tạo bằng `win32::win_mkdir` từng cấp, vì `std::fs::create_dir_all` luôn lỗi trên Windows (K31; `main.fer:1789` đang hỏng lặng lẽ). Đọc `FerBrowser\state.txt` cũ khi `Default\state.txt` chưa có. `cookies.txt` gồm cả cookie phiên |
| :513 | Chỉ bỏ `net_jar_copy` ở `main.fer:1872` | Bỏ cả `1872` và `1882` (`client.jar = prev_jar`). Thêm trần `NET_JAR_MAX = 1000` cho jar, vì renderer không tin được (R7, 1.13) |
| :518 | "chạy được trên Linux" | `ferra test` chạy cả trên Windows (K4). Test ipc, history, session chạy ngay trên máy dev |
| :524 | Job object nằm trong mục ngoài phạm vi | Job object `KILL_ON_JOB_CLOSE` dùng ngay Đợt 1 để dọn renderer khi browser chết (K22). Sandbox (restricted token) vẫn ngoài phạm vi |
| (c), (d) | Thiếu: renderer cần `cacert.pem` | Renderer tìm `cacert.pem` cạnh exe rồi ở thư mục hiện tại (`main.fer:282-293`). Test tay phải chép file này vào `shell-windows\target\` (1.16) |

---

## Đợt 2: tải streaming và event loop theo spec

### Mục tiêu và phạm vi
- Renderer (tiến trình riêng từ đợt 1) nhận HTML theo chunk từ luồng mạng. Parse dần theo lát 8 ms. Vẽ khung đầu trước `load`.
- Script parser-blocking, `defer`, `async`, module, script động và `document.write` chạy đúng thứ tự spec, xen giữa lúc parse. Có preload scanner.
- Event loop theo spec trong `src/eventloop.fer`: hàng task theo nguồn, microtask checkpoint, update the rendering, rAF đúng một lần mỗi khung, timer độ phân giải 0.1 ms có clamp lồng nhau 4 ms.
- Mạng streaming: HTTP/1.1 (content-length, chunked, đọc tới khi đóng), gzip, HTTP/2. Chạy trên 5 luồng worker trong renderer. Hủy theo nav id. Ping mỗi 1 s; 5 s không trả lời thì hiện "Trang không phản hồi" (Chờ/Đóng).
- Ngoài phạm vi: fetch/XHR (giữ đường hiện có, đợt 4); `document.open` thật; đổi charset khi meta nằm sau 1024 byte đầu; layout/paint tăng dần (đợt 3); Brotli; preload ảnh; `postMessage` thật; MutationObserver cho node do parser chèn; giải mã ảnh ngoài luồng; HTTP cache dùng chung giữa các worker. FerOS chỉ cần build và chạy đường cũ.

### Hiện trạng code liên quan

Repo `ferbrowser` ở `aade22d`. Mọi dòng dưới đây đã mở xem. File của đợt 1 (`shell-windows/src/renderer.fer`, `host.fer`, `ipc.fer`, file chrome) chưa có trong repo: **chưa kiểm**.

| Chỗ | File:dòng | Đang làm gì | Đợt 2 đụng thế nào |
|---|---|---|---|
| Tải trang cũ | `src/loader.fer:587-793` `lod_load_full_into` (lấy body 587-591, `html_parse` 620) | Tải hết body rồi parse một lần | Giữ cho đường cũ. Đường mới là `DocLoad` (2.12) |
| Phân loại script | `src/loader.fer:459-490` `lod_script_kind(doc: &Document, node: i32) -> i32` | 0 classic, 1 defer, 2 async, 3 bỏ, 4 module, 5 importmap, 6 async module. Inline module có `async` bị xếp 4 (sai spec) | Sửa nhánh module (2.14) |
| Helper loader private | `loader.fer:172` `lod_fetch_css` (stats = [fetched, failed, bytes, mixed_blocked], 175), `:320` `lod_data_url_bytes`, `:366` `lod_pick_src` | Dùng nội bộ | Đổi thành `pub` |
| Charset | `loader.fer:96` `lod_sniff_charset(body: &Vec<u8>) -> String`, `:127-137` `lod_document_text` | Chọn charset trên cả body | `TextDec` dùng lại (2.8) |
| Tokenizer | `src/tokenizer.fer:241-489` `tok_tokenize`; tiền xử lý CR/NUL 242-259; `Tokens` 16-25; `tok_push` 48; `tok_flush_text` 76-84; `tok_scan_raw` 101-127; `tok_parse_attrs` 133-239 (trả -1 khi hết chuỗi) | Quét một lượt cả chuỗi, biến cục bộ | Thành máy quét tiếp được (2.9) |
| Entity | `src/entities.fer:787` `ent_decode(s: &str, i: i32, in_attr: bool, out: &mut Vec<u8>) -> i32` | Giải entity tại `i` | Gọi lại; tokenizer chặn cắt giữa entity |
| Tree builder | `src/parser.fer:37-43` `HtmlParser`; `:423-501` `html_parse` (vòng 436-497, `html_ensure_body` cuối); `:258` `html_start_tag`, `:375` `html_end_tag`, `:164` `html_ensure_body`, `:45` `html_current` | Dựng cây từ mảng `Tokens` | Tách `html_process_token` (2.10) |
| Gộp text | `parser.fer:241-256` `html_insert_text` | Gộp vào text node liền trước | Nhờ đó tách text token giữa chunk vẫn ra một node |
| Đọc socket | `src/net.fer:1321-1360` `net_read_all_plain`, `:1362` `net_read_all_tls`; gọi ở `:2097`, `:2245` | Đọc tới khi `net_response_complete` (431-455) đúng. Hàm này quét lại cả buffer mỗi lần đọc: O(n²) | Thêm `NetSink` (2.5) |
| Parse header/chunked | `net.fer:189-247` `net_parse_response` (header 192-226), `:250` `net_find_header_end_from`, `:347` `net_decode_chunked` | Parse một lần trên raw đủ | Tách `net_parse_head`; thêm `NetChunkDec` (2.3) |
| Fetch | `net.fer:2816-2968` `net_fetch_url` (url_str 2832, cache 2839-2846, prefetch 2853-2860, retry 2866-2878, cookie 2882-2892, gzip 2940-2961, lưu cache 2962-2964) | Trả `HttpResponse` đủ body | Gắn sink theo hop; bỏ gunzip khi đã stream |
| Client | `net.fer:965-1011` `HttpClient` (`h2_pool_tx/rx` 1010-1011); `:1031` `net_client_new` (kênh 1036-1038, literal 1040-1071); `:1109` `net_client_blank` (literal 1114-1145); `:1089` `net_client_set_context(client, referer, origin, dest, mode, no_cookies, mixed_guard)` | Mỗi lần điều hướng một client | Thêm field `sink` |
| Response | `net.fer:73-88` `HttpResponse`; `:127` `net_header`; `:139` `net_headers_all(resp, name) -> Vec<String>`; `:3002` `net_body_text`; `:3024` `net_decode_bytes` | | Dùng lại |
| Cookie | `net.fer:507-515` `CookieJar`; `:584` `net_jar_store`; `:689` `net_jar_copy`; `:3208` `net_jar_serialize`; `:3236` `net_jar_deserialize` (gộp vào jar) | | Đồng bộ jar renderer ↔ worker |
| Prefetch h2 | `net.fer:2730` `net_prefetch(client, urls)` | Ghép nhiều URL https trên một kết nối h2 | Dùng cho lô job (2.7) |
| HTTP/2 | `src/http2.fer:1084` `h2_request` (lỗi sớm 1088-1092, vòng nhận 1216-1219, kết thúc 1220-1243+); `:128-142` `H2Exchange`; `:672` `h2_pump_one`; gọi từ `net.fer:1742-1758` `net_h2_exchange` | Chạy hết một request rồi mới trả | Tách start/step/finish (2.6) |
| gzip | `ferra-lang/gzip/src/lib.fer:255-260` `Inflater`; `:266` `inf_bits` (hết input đặt `err` ở 274-276); `:594` `inf_run`; `:811` `parse_header`; `:883` `decompress`; `:1232` `compress` | Chỉ giải cả khối | Thêm `GzStream` (2.4) |
| WebHost | `src/webhost.fer:31` `WebHost` (`doc` 33, `client` 34, `current_script` 44); `:231` `web_host_new`, literal duy nhất 326; `:486` `web_host_set_i32` (mã ở comment 478: 1 ready_state, 3 current_script, 7 scripts_skipped, 44 next_timer) | | Thêm `ld: DocLoad`, `ev: EvLoop`, `tm_nest` |
| Đồng hồ | `webhost.fer:883-885` `web_now_ms` = `monotonic_nanos() / 1000000` | Độ phân giải 1 ms | 0.1 ms (2.11) |
| Timer | `webhost.fer:3822-3825` (kind: 0 timeout, 1 interval, 2 XHR, 3 rAF, 4 observer), `:3827-3850` `web_schedule`, `:3852` `web_clear_timer`, `:3867` `web_timer_args`, `:3883` `web_drain_microtasks`, `:3905-4048` `web_pump` (worker 3914-3925, quét 3926-3946, sleep 3955-3959, thân timer 3961-4043), `:4050` `web_pending_timers` | Bơm theo budget, không có nesting | Chuyển sang `eventloop.fer` (2.11) |
| rAF | `webhost.fer:4751-4782` | rAF là timer kind 3 | Chạy trong update the rendering (2.18) |
| Chạy script | `webhost.fer:5442-5545` `web_execute_script(vm, node)`; `:5556-5579` `web_body_is_script_shell`; `:5582-5605` `web_exec_traced` (cap deadline) | Tự tải src đồng bộ rồi chạy | Tách phần chạy từ source (2.14) |
| Pha script cũ | `webhost.fer:5655-5756` `web_run_page` | Chạy mọi script sau parse. `readystatechange` "interactive" bắn **sau** defer (sai spec) | Giữ cho đường cũ |
| Link/script động | `webhost.fer:5762-5794` `web_load_link_sheet` (fetch đồng bộ, load/error 5779-5790); `:5827-5861` `web_on_inserted` | Tải đồng bộ trên luồng renderer | ev_mode → job (2.14, 2.16) |
| WebPage | `webhost.fer:5865-5885` `WebPage`; `:6033-6108` `web_page_load_opts`; `:6172-6191` `web_page_render_parts`; `:6263-6265` `web_page_pump` | | Thêm commit, on_frame, outbox |
| document.write | `src/webdom.fer:3498-3530` (open 3531-3533, close 3534-3536 no-op) | Chèn vào **cuối** parent của `current_script` vì script chạy sau parse | Chèn tại insertion point (2.15) |
| Khác ở webdom | `webdom.fer:833` `web_register_inline_handlers(vm, root)`; `:1155` `web_fire(vm, target, ev_type, …)`; `:2235-2236` getter `async` (mã 197), chưa có setter | | Dùng lại / thêm setter |
| Ảnh | `src/image.fer:87` `img_arena_decode(images, node, data) -> DecodedImage` | | Gọi khi job ảnh xong |
| Display list | `src/paint.fer:19-35` `DisplayList` (kind 0 rect, 1 text, 2 placeholder, 3 marker, 4 line) | | Thêm `pai_is_contentful` (2.19) |
| Sheet theo vị trí | `src/style.fer:3533-3542`, `:3590-3605` | Sheet ngoài tra theo id `<link>`, cascade theo vị trí tài liệu | Thứ tự sheet về không quan trọng |
| Codec | `src/bytes.fer` (235 dòng; `byt_to_string` 49, test 212-235) | Không có put/get số | Thêm codec (2.2) |
| Module | `src/lib.fer:123-125` (`mod webhost;` `mod webdom;` `mod jstest;`). webhost/webdom không có `use`: namespace phẳng | | Thêm `mod eventloop;` |
| Shell cũ | `shell-windows/src/main.fer:218` `ca_pem`; `:281-295` lấy ROOT store; `:390-396` `sh_log_t`; `:1880-1881` client mới mỗi lần điều hướng; `:3543` `sh_find_hit`; `:3625` `sh_draw_find`; `:4899-4906` pump | Đợt 1 chuyển sang host/renderer | Mẫu cho overlay (2.20) |
| FerOS | `scripts/feros-amalgamate.py:53` `MODS`; `:70-74` đổi tên gzip; `:120-131` rewrite kênh trong net; `:280-314` stub `H2PoolChan` | Không có mpsc | Thêm `eventloop`, stub kênh sink |
| Fixture | `tests/fixtures/` (có `wikipedia-web-browser.html` 423504 byte, `malformed.html`, `entities.html`) | Chưa có `tests/pages/` | Thêm server + 5 trang (2.21) |

Trả lời câu hỏi trong đề: `src/net.fer` **chưa có API streaming**. Cả hai vòng đọc đọc tới hết rồi mới trả. Chunked và gzip chỉ giải trên body đủ. h2 chỉ trả khi stream xong. Task 2.3–2.6 thêm phần này.

### Danh sách task

**Quy ước chung cho mọi task.**
1. **Wrapper một cấp.** Hàm nào đổi độ dài Vec (push, clear, truncate…) chỉ nhận `&mut x.field` một cấp từ tham số của nó. Ví dụ: `web_parse_slice(vm)` → `web_host_parse_one(&mut vm.host)` → `ld_parse_one(&mut host.ld, &mut host.doc)` → `tok_next(&mut ld.tz, …)`. Trong tokenizer gọi `tok_clear(&mut t.toks)`, không viết `t.toks.kinds.clear()`. Lý do: lỗi codegen place lồng (`webhost.fer:608-610`, `:795-798`). Đọc lồng (`&ld.tz.toks`) thì được. Một `&` và một `&mut` khác field có tiền lệ (`webhost.fer:594-599`). Hai `&mut` khác field qua tham số `&mut`: đã chạy thử, được (2.1). Vẫn giữ quy ước này.
2. **Không `Vec<Vec<u8>>`.** Byte đi theo frame phẳng `Vec<u8>`. Chuỗi dùng `Vec<String>`. Bảng dùng nhiều Vec song song (kiểu `Tokens`, `Document`).
3. **Luồng và kênh chỉ ở `shell-windows/src/`.** Lõi `src/` không gọi `async`/`spawn`. Lõi chỉ ghi frame qua `Sender` do shell gắn vào (`NetSink`), và gom việc cần gửi vào `ld.outbox`.
4. **ev_mode.** Đường mới bật bằng `host.ev.on`. Khi `false`, mọi thứ chạy như cũ: `web_page_load_opts` (webhost.fer:6033), `web_run_page` (5655), `web_page_from_html` (5888), FerOS, toàn bộ test hiện có.
5. **Field String** cần đưa vào hàm nhận `&str` thì `.clone()` ra biến cục bộ trước.
6. **Thời gian** chỉ lấy qua `web_now_ms()` (sau 2.11: 0.1 ms).
7. **Test.** `ferra test` chạy được trên Windows, ở gốc repo và ở `shell-windows/` (plan-dot01 K4; SPEC ghi "Linux only" là cũ). Thêm: `ferra check`, `shell-windows/build.sh`, kịch bản tay ở `tests/pages/` qua `slowserver` và `drive-bg.ps1`/`fb-measure.ps1` của đợt 0.
8. Tên hàm của file đợt 1 lấy theo REWRITE.md:373-416, 433-469, 492-508. Đều **chưa kiểm**.
9. **Mốc đo** theo R4, R5 của plan-dot01: host in `ferbrowser: mark <tên> at=<unix ms> nav=<n>`, renderer in `ferbrowser[r<rid>]: mark <tên> at=<unix ms> nav=<n>`; `at` = `std::time::unix_now_millis()` lấy lúc sự kiện xảy ra. Renderer tự in, không qua IPC (stdout chung với host, plan-dot01 K13). Mỗi mốc chỉ in ở một chỗ.

#### 2.1 Spike Ferra: TLS nhiều luồng, timeBeginPeriod
- **Phụ thuộc:** không
- **Ước lượng:** 2 giờ
- **File:** `shell-windows/src/win32.fer`: thêm `win_time_period_1` và test của nó (giữ lại). `shell-windows/src/main.fer`: một `#[test]` tạm cho điểm 1, xóa sau khi ghi kết quả vào bảng Ferra của REWRITE.md mục (b). Test của shell dùng được `ferbrowser::net` vì `shell-windows/ferra.toml` khai báo `ferbrowser = { path = ".." }`.
- **Thiết kế:** Đã chạy thử khi lập kế hoạch (2026-12-23, ferra 4.11.0, build windows-x86_64, chương trình tạm ngoài repo). Kết quả dùng luôn, không làm lại:
  - `async fn w(job_rx: Receiver<Vec<u8>>, out_tx: Sender<Vec<u8>>, ctl_rx: Receiver<i32>, id: i32) -> i32` gọi 5 lần: chạy, 5 worker cùng trả frame. Worker tạo trong một hàm init vẫn chạy sau khi hàm đó trả về. `loop { match job_rx.recv() { Some(f) => {…} None => { return id; } } }` biên dịch được.
  - `try_recv()` trên `Receiver<Vec<u8>>` trả `Option<Vec<u8>>`. `recv()` trả `None` khi mọi Sender đã drop và kênh đã rút hết.
  - `Vec<u8>` 65536 byte qua kênh: đủ và đúng. `unbounded_channel()` cho `Vec<u8>` và `i32`: chạy. Hàm trả tuple 4 phần tử `(Sender<Vec<u8>>, Receiver<Vec<u8>>, Sender<i32>, Receiver<i32>)`: chạy.
  - **`Vec<Sender<Vec<u8>>>` không biên dịch**: `codegen: type Vec<Sender<Vec<int>>> is not supported in codegen v0.1 (Phase 7 supports Vec<i32>, Vec<bool> and Vec<String> only; v1.1 adds Vec<f64> / Vec<f32>; v4.11 adds Vec<(String, V)> …)`. Vì vậy 2.7 dùng 5 field có tên và hàm chọn bằng `if`, giống `h2_slot0..h2_slot3` ở `net.fer:1006-1009`. Cách này đã chạy.
  - `f(&mut t.h.a, &mut t.h.b)` với `t` là tham số `&mut`, a và b là Vec, push trong `f`: độ dài đúng. Vẫn giữ quy ước 1, vì lỗi ở `webhost.fer:608-610` là dạng khác, chưa tái hiện.
  - Không có hàm `drop` ("unknown function"). Muốn đóng Sender thì để nó ra khỏi scope.
  - `std::thread::sleep(1)` × 200 = 3112 ms, tức 15.6 ms một lần.
  Còn 2 điểm chưa kiểm:
  1. `#[test] fn spike_tls_two_workers()` (tạm): 2 `async fn` worker, mỗi worker gọi `ferbrowser::net::net_fetch_url` https 20 lần (example.com, en.wikipedia.org), trả số lần có status 200 qua kênh. Không panic, đủ 40.
  2. `pub fn win_time_period_1(api: &WinApi) -> bool` (giữ lại cho 2.18), theo mẫu `win_k32_fn` (win32.fer:1506-1513) và `win_root_certs_pem` (430-442): `win_words_new(64)`; `win_call1(api.load_library, win_words_put_cstr(&mut sc, 0, "winmm.dll"))`; `win_resolve(api, &mut sc, winmm, "timeBeginPeriod")` (965); `win_call1(f, 1)` (364); trả `true` khi kết quả là 0 (TIMERR_NOERROR). Test `win_time_period_sleep1`: `win_bootstrap()` (998), gọi hàm, đo 200 lần `std::thread::sleep(1)` bằng `std::time::monotonic_nanos()`, trung bình < 2 ms.
- **Các bước:** 1. viết `win_time_period_1` và 2 test; 2. `cd shell-windows; ferra test` (chạy được trên Windows, plan-dot01 K4); 3. ghi kết quả cùng các điểm đã kiểm ở trên; 4. chốt số worker cho 2.7; xóa test tạm.
- **Tham chiếu:** ferra `docs/SPEC.md:546` (`try_send`, `try_recv`, `select`, `unbounded_channel`), `:551` (async fn = luồng OS chạy ngay, tham số single-slot Send), `:555-557` (kênh; struct chứa handle không được qua luồng); ferra `V4.0.md:1025-1033` (`spawn` một tham số; async nhiều tham số); `V1.3.md:1099-1100` (handle kênh qua `spawn`).
- **Test:** chính là 2 test trên. `win_bootstrap()` trong binary test chưa kiểm. Không chạy thì bỏ test 2, thay bằng một dòng `ferbrowser: sleep1_avg=<ms>` in một lần lúc renderer khởi động.
- **Xong khi:** 2 điểm có kết quả ghi lại. Đã chốt số worker cho 2.7.
- **Rủi ro:** (1) TLS lỗi khi đa luồng → một worker mạng duy nhất (`LOD_SUB_WORKERS = 0`), mất song song. (2) `timeBeginPeriod` không có tác dụng → vòng renderer (2.18) không ngủ khi việc gần nhất tới hạn trong < 16 ms, chỉ `std::thread::sleep(0)`. `ponytail:` tốn CPU khi có timer dày; nâng cấp: waitable timer độ phân giải cao.

#### 2.2 Codec frame nhị phân
- **Phụ thuộc:** không
- **Ước lượng:** 4 giờ
- **File:** sửa `src/bytes.fer` (thêm sau `byt_all_ws` 200, test cạnh 212-235). Hằng frame ở `src/net.fer` (cạnh hằng 70-71).
- **Thiết kế:**
  ```
  pub fn byt_put_u8(b: &mut Vec<u8>, v: i32)
  pub fn byt_put_u32(b: &mut Vec<u8>, v: i32)            // little-endian, 0..2^31-1
  pub fn byt_put_str(b: &mut Vec<u8>, s: &str)           // u32 độ dài + byte UTF-8
  pub fn byt_put_bytes(b: &mut Vec<u8>, src: &Vec<u8>, from: i32, to: i32)  // u32 độ dài + byte
  pub struct ByteRd { pos: i32, ok: bool }               // ok = false khi đọc quá cuối
  pub fn byt_rd_new() -> ByteRd
  pub fn byt_rd_u8(r: &mut ByteRd, b: &Vec<u8>) -> i32
  pub fn byt_rd_u32(r: &mut ByteRd, b: &Vec<u8>) -> i32
  pub fn byt_rd_str(r: &mut ByteRd, b: &Vec<u8>) -> String
  pub fn byt_rd_bytes(r: &mut ByteRd, b: &Vec<u8>, out: &mut Vec<u8>)
  ```
  Frame worker ↔ renderer (cùng tiến trình, qua kênh). Byte đầu là mã:

  | Mã | Tên | Chiều | Payload theo thứ tự |
  |---|---|---|---|
  | 1 | `NETF_HEAD` | worker → renderer | u32 nav, u32 idx, u32 status, str final_url, str content_type |
  | 2 | `NETF_BODY` | worker → renderer | u32 nav, u32 idx, bytes data (≤ 65536) |
  | 3 | `NETF_DONE` | worker → renderer | u32 nav, u32 idx, u32 status (0 = lỗi), str final_url, str error, str content_type, str alpn, u32 redirects, bytes body |
  | 4 | `NETF_COOKIE` | worker → renderer | u32 nav, u32 idx, str url, str set_cookie |
  | 10 | `NETJ_FETCH` | renderer → worker | u32 nav, u32 idx, u8 dest (0 document, 1 script, 2 style, 3 image), u8 flags (bit0 stream, bit1 no_cookies, bit2 mixed_guard, bit3 có jar), str url, str referer, str origin, str mode, str jar |
  | 11 | `NETJ_CONFIG` | renderer → worker | str ca_pem |
  | 12 | `NETJ_BATCH` | renderer → worker | u32 n, rồi n lần thân `NETJ_FETCH` (không có byte mã) |

  `body` của `NETF_DONE`: document → rỗng (đã gửi qua BODY); script/style → text UTF-8 đã giải charset; image → byte thô. `idx` 0 luôn là document.
- **Các bước:** 1. viết put; 2. viết rd (kiểm biên, đặt `ok = false`, trả 0 hoặc ""); 3. thêm hằng `NETF_*`, `NETJ_*` (pub const i32) vào net.fer; 4. test.
- **Tham chiếu:** REWRITE.md:137 (tuần tự hóa thành `Vec<u8>` rồi gửi qua mpsc).
- **Test:** `byt_codec_roundtrip`: put u8 255, u32 0/1/2147483647, str "", str "Tiếng Việt", bytes 0..255 → đọc lại khớp, `ok == true`; đọc thêm một u32 → 0 và `ok == false`.
- **Xong khi:** test qua; `ferra check` lõi sạch.
- **Rủi ro:** thấp. Nếu `ipc.fer` của đợt 1 đã có hàm tương tự thì chuyển hẳn về `bytes.fer` và cho `ipc.fer` gọi lại (một bản duy nhất).

#### 2.3 Bộ giải chunked theo luồng
- **Phụ thuộc:** không
- **Ước lượng:** 5 giờ
- **File:** `src/net.fer`, thêm sau `net_decode_chunked` (347).
- **Thiết kế:**
  ```
  pub struct NetChunkDec { state: i32, left: i32, line: Vec<u8> }
  // state: 0 đọc dòng size, 1 đọc data (còn left byte), 2 chờ CRLF sau data,
  //        3 trailer, 4 xong, -1 lỗi
  pub const NET_CHUNK_LINE_MAX: i32 = 1024;
  pub fn net_chunk_new() -> NetChunkDec
  pub fn net_chunk_feed(d: &mut NetChunkDec, inp: &Vec<u8>, from: i32, out: &mut Vec<u8>) -> i32
  // trả 1 = xong, 0 = cần thêm, -1 = lỗi. Byte sau khi xong bị bỏ qua.
  ```
  Dòng size: hex tới ';' hoặc khoảng trắng; dài quá 1024 hoặc size > 0x7FFFFFFF → lỗi. Chấp nhận LF trần. Size 0 → trailer; dòng rỗng trong trailer → xong.
- **Các bước:** 1. struct + new; 2. vòng theo state, chép data bằng `push` từng byte (như code hiện có); 3. test.
- **Tham chiếu:** `net.fer:347` `net_decode_chunked` làm chuẩn so sánh.
- **Test:** `net_chunk_every_split`: đầu vào `"5\r\nhello\r\n6;x=1\r\n world\r\n0\r\nT: 1\r\n\r\n"`; với mọi k: feed `[0,k)` rồi `[k,n)` → out = "hello world", lần cuối trả 1, khớp `net_decode_chunked`. `net_chunk_bad_hex`: "zz\r\n" → -1. `net_chunk_lf_only`: "3\nabc\n0\n\n" → "abc", 1.
- **Xong khi:** 3 test qua.
- **Rủi ro:** chunk-ext lạ: bỏ qua mọi thứ sau ';'.

#### 2.4 gzip theo luồng
- **Phụ thuộc:** không
- **Ước lượng:** 10 giờ
- **File:** `ferra-lang/gzip/src/lib.fer` (gói anh em, không nằm trong ferbrowser):
  - `Inflater` (255-260) thêm `eof: bool`. Đặt `inf.eof = true` ở mọi chỗ `err = true` do hết input: `inf_bits` 274-276, `inf_decode_slow` (khối 388-390), `inf_run` stored 606-607 và 616-617. Grep thêm `data.len()` trong `inf_decode`/`inf_block` khi làm. Sửa mọi literal `Inflater {`.
  - Tách thân vòng `inf_run` (594-796) thành `fn inf_one_block(inf: &mut Inflater, data: &[u8], out: &mut Vec<u8>, member_start: i32) -> bool` (true = block cuối). `inf_run` gọi lại nó; hành vi không đổi.
  - Thêm `GzStream`. Đổi `struct Inflater` thành `pub struct` nếu Ferra không cho kiểu private trong struct pub (chưa kiểm luật này).
  - `scripts/feros-amalgamate.py:70-74`: thêm đổi tên `inf_one_block` → `gz_inf_one_block`.
- **Thiết kế:**
  ```
  pub const GZ_MAX_MATCH: i32 = 258;
  pub struct GzStream {
      inf: Inflater,
      data: Vec<u8>,     // mọi byte nén đã nhận
      out: Vec<u8>,      // mọi byte đã giải (cần cho back-reference)
      stage: i32,        // 0 header, 1 block, 2 trailer, 3 xong, -1 lỗi
      emitted: i32,      // out[0..emitted] đã trả cho người gọi
      ck_pos: i32, ck_bitbuf: u32, ck_bitcnt: i32, ck_out: i32,   // checkpoint đầu block
  }
  pub fn gzs_new() -> GzStream
  pub fn gzs_feed(st: &mut GzStream, data: &Vec<u8>, from: i32, out: &mut Vec<u8>) -> i32
  pub fn gzs_finish(st: &mut GzStream, out: &mut Vec<u8>) -> i32
  // trả 0 cần thêm, 1 xong, -1 lỗi; out nhận thêm phần mới giải
  ```
  Thuật toán `gzs_feed`:
  1. Nối `data[from..]` vào `st.data`.
  2. Stage 0: đủ 3 byte mà khác `1F 8B 08` → -1 ngay. Gọi `parse_header(&st.data, 0)` (811). Chưa đủ: nếu `data.len() < 65536` trả 0, ngược lại -1. Đủ: `inf.pos` = cuối header, stage 1.
  3. Stage 1, lặp: lưu checkpoint (pos, bitbuf, bitcnt, out.len()). Gọi `inf_one_block`.
     - Thành công: block cuối → stage 2; không thì lặp tiếp.
     - `err && eof` (hết input giữa block): phát an toàn tới `max(ck_out, out.len() - GZ_MAX_MATCH)`. Lý do: khi hết input, `inf_bits` trả 0 nên có thể còn **một** match rác (≤ 258 byte) ở cuối. Rồi khôi phục checkpoint, `out.truncate(ck_out)`, xóa `err`/`eof`, trả 0. Lần sau giải lại block này từ đầu; byte ra giống hệt nên chỉ phát `out[emitted..]`.
     - `err && !eof` → stage -1, trả -1.
  4. Stage 2: căn byte (`inf_align`, 497), cần 8 byte trailer. Kiểm như `decompress` (883-) đang kiểm. Xong → stage 3, phát phần còn lại, trả 1.
  5. Sau mỗi bước, phát `out[emitted..]` vào `out` của người gọi, cập nhật `emitted`.
  `gzs_finish`: stage 3 → 1; còn lại → -1 (body cụt; phần đã phát vẫn đúng).
  `ponytail:` giữ cả `data` và `out` trong bộ nhớ (trần 32 MiB của `MAX_OUTPUT`/`NET_MAX_BODY`), giải lại block dở từ đầu mỗi chunk, chỉ một member. Nâng cấp: inflater máy trạng thái kiểu zlib, cửa sổ 32 KiB.
- **Các bước:** 1. thêm `eof`; 2. tách `inf_one_block`, chạy test gzip cũ; 3. viết `GzStream`; 4. test; 5. sửa map FerOS.
- **Tham chiếu:** gzip `lib.fer:255-296` (`Inflater`, `inf_bits`), `:594-640` (`inf_run`), `:811`, `:883`, `:1232`.
- **Test** (`ferra test` trong gói gzip): `gzs_matches_decompress`: dữ liệu 8 KB cắt cỡ 1 và 7; dữ liệu 300 KB (HTML lặp có biến thể) cắt cỡ 1000 và 65536; `z = compress(&data)`; feed lần lượt → nối out = data, lần cuối trả 1. `gzs_bad_magic`: `[0x1F, 0x8C, 0x08]` → -1. `gzs_truncated`: bỏ 10 byte cuối của z → `gzs_finish` trả -1, out là tiền tố của data. Test gzip cũ trong `net.fer:3449`, `:3461` vẫn qua.
- **Xong khi:** các test trên qua. Giải `wikipedia-web-browser.html` đã nén, cắt 16 KiB, tổng < 20 ms, bản build thường (ferra không có cờ release, plan-dot01 K1).
- **Rủi ro:** block lớn + chunk nhỏ → giải lại nhiều lần, chậm. Lùi: chỉ thử giải khi đã gom thêm ≥ 32 KiB kể từ lần thử trước (trừ khi `gzs_finish`).

#### 2.5 `NetSink`: đọc body HTTP/1.1 theo chunk
- **Phụ thuộc:** 2.2, 2.3, 2.4
- **Ước lượng:** 8 giờ
- **File:** `src/net.fer`: struct mới cạnh `HttpClient` (965-1011); thêm field `sink` vào `HttpClient` và hai literal (1040-1071, 1114-1145); tách `net_parse_head` từ `net_parse_response` (192-226); sửa `net_read_all_plain` (1321-1360), `net_read_all_tls` (1362) và hai chỗ gọi (2097, 2245); sửa `net_fetch_url` (2832, 2866-2878, 2940-2961, 2962-2964). `scripts/feros-amalgamate.py` (rewrite 120-131, stub cạnh 280-314).
- **Thiết kế:**
  ```
  pub struct NetSink {
      on: bool,              // true chỉ trong worker (sau net_sink_attach)
      nav: i32, idx: i32,
      stream_body: bool,     // gửi BODY dần (chỉ job document)
      no_cookies: bool,
      state: i32,            // 0 chờ header, 1 đọc body, 2 xong, 3 không theo dõi (3xx có Location, 304, 204, HEAD)
      did_stream: bool,      // đã gửi HEAD của hop cuối
      hend: i32,             // byte đầu body trong raw; -1 = chưa thấy
      seen: i32,             // raw[0..seen] đã xử lý
      chunked: bool, gzip: bool, clen: i32, got: i32,   // clen -1 = đọc tới khi đóng
      cd: NetChunkDec, gz: gzip::GzStream,
      tmp: Vec<u8>, gzo: Vec<u8>,
      url: String,
      tx: Sender<Vec<u8>>, ctl: Receiver<i32>,
      min_nav: i32,          // job có nav < min_nav là đã hủy
  }
  pub fn net_sink_new() -> NetSink          // kênh giả channel(1), on = false; không bao giờ send
  pub fn net_sink_attach(s: &mut NetSink, tx: Sender<Vec<u8>>, ctl: Receiver<i32>)
  pub fn net_sink_begin(s: &mut NetSink, nav: i32, idx: i32, stream_body: bool, no_cookies: bool)
  pub fn net_sink_reset_hop(s: &mut NetSink, url: &str)   // về state 0; giữ did_stream
  pub fn net_sink_feed(s: &mut NetSink, raw: &Vec<u8>) -> bool   // true = body đủ
  pub fn net_sink_end(s: &mut NetSink)                    // đọc tới đóng: chốt gzip, state 2
  pub fn net_sink_poll_cancel(s: &mut NetSink) -> bool    // chỗ DUY NHẤT gọi ctl.try_recv
  pub fn net_sink_emit(s: &mut NetSink, frame: Vec<u8>)   // chỗ DUY NHẤT gọi tx.send
  fn net_parse_head(raw: &Vec<u8>, hend: i32, resp: &mut HttpResponse) -> i32
  ```
  `net_sink_feed`:
  1. State 0: tìm CRLFCRLF bằng `net_find_header_end_from(raw, max(0, seen - 3))` (250). Chưa thấy → `seen = raw.len()`, trả false. Thấy → `net_parse_head` vào `HttpResponse` cục bộ. 1xx (trừ 101) → bỏ head đó, tìm tiếp.
  2. Gửi `NETF_COOKIE` cho từng giá trị `net_headers_all(&r, "set-cookie")` (139), ở **mọi** hop, trừ khi `no_cookies`.
  3. 3xx có `location`, 304, 204 → state 3, trả false (để `net_response_complete` cũ quyết).
  4. Còn lại: `chunked` khi `transfer-encoding` chứa "chunked"; `clen` từ `content-length` hoặc -1; `gzip = stream_body && content-encoding == "gzip"`. Nếu `stream_body`: gửi `NETF_HEAD(nav, idx, status, url, content-type)`, `did_stream = true`. State 1.
  5. State 1: phần mới `raw[max(seen, hend)..]` → chunked thì `net_chunk_feed` vào `tmp`, không thì chép (cắt theo `clen`). Nếu `stream_body`: gzip thì `gzs_feed` vào `gzo` rồi gửi `gzo`, không thì gửi `tmp`. `NETF_BODY` tối đa 65536 byte/frame. `tmp`/`gzo` `clear()` sau mỗi lần. Job không stream vẫn giải chunked để biết lúc xong (bỏ O(n²)), nhưng không gunzip.
  6. Xong (chunk dec trả 1, hoặc `got == clen`) → `gzs_finish` nếu gzip, state 2, trả true. Lỗi giải → state 3 (đường cũ báo lỗi).
  Vòng đọc (cả plain và tls), chỗ gọi tính `let cap = net_body_cap(&*client);` trước rồi truyền `&mut client.sink`:
  ```
  if sink.on {
      if net_sink_poll_cancel(&mut *sink) { return Err(String::from("cancelled")); }
      if net_sink_feed(&mut *sink, &buf) { break; }
      if sink.state == 1 { continue; }
  }
  if net_response_complete(...) { break; }     // giữ nguyên
  ...
  // sau vòng: if sink.on { net_sink_end(&mut *sink); }
  ```
  `net_fetch_url`: sau `url_str` (2832) gọi `net_sink_reset_hop` khi `client.sink.on`; retry (2866-2878) thêm điều kiện `!client.sink.did_stream` (đã stream một phần thì trả lỗi, không thử lại); khối gzip (2940-2961) và lưu cache (2962-2964) bỏ qua khi `did_stream`, đồng thời `resp.body.truncate(0)`.
  FerOS: theo mẫu `H2PoolChan` (`feros-amalgamate.py:120-131`, `:280-314`), đổi kiểu `Sender<Vec<u8>>`/`Receiver<i32>` của sink thành stub `NetSinkChan`; thân `net_sink_emit` thành no-op, `net_sink_poll_cancel` trả false; dòng tạo kênh giả trong `net_sink_new` → `net_sink_chan_new()`.
- **Các bước:** 1. struct + new/attach/begin/reset; 2. tách `net_parse_head`, `net_parse_response` gọi lại nó; 3. feed/end/emit/poll; 4. sửa hai vòng đọc và hai chỗ gọi; 5. sửa `net_fetch_url`; 6. FerOS; 7. test.
- **Tham chiếu:** `SV:components/script/dom/servoparser/mod.rs:603-621` (`push_tendril_input_chunk` nối chunk mạng vào `network_input`), `:1633-1658` (`process_response_chunk`); `LB:Libraries/LibWeb/HTML/Parser/IncrementalDocumentParser.cpp:52-67` (nhận chunk).
- **Test** (`ferra test`, net.fer, kênh thật `channel(64)` + attach, drain sau mỗi lần feed):
  - `net_sink_stream_chunked_gzip`: body HTML 50 KB, `z = gzip::compress`, raw = header (`Set-Cookie: a=1`, `Transfer-Encoding: chunked`, `Content-Encoding: gzip`, `Content-Type: text/html`) + z chia chunk 4000 byte. Begin(nav 7, idx 0, stream). Feed raw tăng dần theo bước 1, 13, 4096 → `true` đúng ở byte cuối. Frame nhận: COOKIE "a=1", HEAD 200 "text/html", các BODY nối lại = body gốc.
  - `net_sink_content_length`: không gzip, `Content-Length` → BODY nối = body, xong đúng lúc.
  - `net_sink_redirect`: 302 + `Location` + `Set-Cookie` → có COOKIE, không HEAD, state 3.
  - `net_sink_cancel`: gửi 8 vào ctl → `net_sink_poll_cancel` trả true với nav 7.
- **Xong khi:** 4 test qua; test net cũ qua; đường cũ không đổi khi `sink.on == false`; FerOS build được.
- **Rủi ro:** `&mut stream` và `&mut client.sink` cùng lúc (2.1 điểm 6). Lùi: đưa sink ra ngoài `HttpClient`, thêm `net_fetch_url_sink(client, url, sink)`. Server trả `Content-Length` sai → tin `net_response_complete` khi đóng kết nối.

#### 2.6 HTTP/2 theo bước
- **Phụ thuộc:** 2.5
- **Ước lượng:** 6 giờ
- **File:** `src/http2.fer:1084-1243+` (`h2_request`), `:128-142` (`H2Exchange`); `src/net.fer:1742-1758` (`net_h2_exchange`).
- **Thiết kế:** chép nguyên kiểu tham số của `h2_request` (1084) khi tách:
  ```
  pub fn h2_request_start(<tham số như h2_request>) -> H2Exchange   // = 1084 tới hết gửi DATA (~1215); lỗi sớm 1088-1092 ghi vào exch.start_err
  pub fn h2_request_step(conn: <như h2_request>, exch: &mut H2Exchange) -> bool   // = một vòng 1216-1219; true = xong hoặc lỗi
  pub fn h2_request_finish(conn: <như h2_request>, exch: &mut H2Exchange) -> H2Response   // = 1220-hết
  // h2_request = start; while !step {}; finish   (hành vi y cũ)
  fn net_sink_h2(s: &mut NetSink, exch: &H2Exchange)   // net.fer
  ```
  `H2Exchange` thêm `start_err: String`; sửa mọi literal `H2Exchange {` (grep khi làm). `net_sink_h2`: khi exch đã có header (tên field trong 128-142 chưa kiểm) và `s.state == 0` → COOKIE, HEAD như 2.5 bước 2-4 (không chunked); BODY từ phần mới của `exch.body`, qua `gzs_feed` nếu gzip; exch xong → state 2. `net_h2_exchange`: vòng `while !h2_request_step(...) { net_sink_h2(...); if net_sink_poll_cancel(...) { bỏ kết nối, không trả về pool; trả lỗi "cancelled" } }`.
- **Các bước:** 1. tách 3 hàm, chạy test h2 cũ; 2. `net_sink_h2`; 3. sửa `net_h2_exchange`.
- **Tham chiếu:** `http2.fer:672` `h2_pump_one`.
- **Test:** test h2 cũ qua (h2_request ghép lại). Tay: worker tải `https://en.wikipedia.org/wiki/Web_browser` (h2), log số frame BODY > 1.
- **Xong khi:** test cũ qua; trang h2 hiện dần trong renderer.
- **Rủi ro:** `net_prefetch` (2730) đi đường khác không qua sink → `lod_job_run` gửi DONE đủ body (đúng cho tài nguyên con). Hủy giữa chừng làm hỏng trạng thái kết nối → luôn bỏ kết nối đó.

#### 2.7 Luồng worker mạng và lịch job
- **Phụ thuộc:** 2.1, 2.2, 2.5
- **Ước lượng:** 10 giờ
- **File:** `shell-windows/src/renderer.fer` (đợt 1, chưa kiểm): `rn_net_worker`, khởi tạo, chuyển outbox, nhận frame. `src/loader.fer`: `lod_job_run`, `lod_job_one`, `lod_doc_job_frame`, `ld_job_add`, `ld_flush_jobs`; `lod_fetch_css` (172) đổi `pub`.
- **Thiết kế:**
  Shell:
  ```
  const RN_WORKERS: i32 = 5;                 // W0 = document, W1..W4 = tài nguyên con
  const RN_NET_FRAMES_PER_TURN: i32 = 64;
  async fn rn_net_worker(job_rx: Receiver<Vec<u8>>, out_tx: Sender<Vec<u8>>,
                         ctl_rx: Receiver<i32>, id: i32) -> i32 {
      let mut client = ferbrowser::net::net_client_new();
      ferbrowser::net::net_sink_attach(&mut client.sink, out_tx, ctl_rx);
      loop {
          match job_rx.recv() {
              Some(f) => { ferbrowser::loader::lod_job_run(&mut client, &f); }
              None => { return id; }
          }
      }
  }
  // state renderer (đợt 1) thêm. Vec<Sender<…>> không biên dịch (2.1), nên dùng field có tên:
  //   wk_tx0 … wk_tx4: Sender<Vec<u8>>, wk_ctl0 … wk_ctl4: Sender<i32>, net_rx: Receiver<Vec<u8>>, pend_nav: i32
  fn rn_wk_chan() -> (Sender<Vec<u8>>, Receiver<Vec<u8>>, Sender<i32>, Receiver<i32>)   // 2 unbounded_channel()
  fn rn_wk_send(rn: &<state>, w: i32, f: Vec<u8>) {
      if w == 0 { rn.wk_tx0.send(f); } else if w == 1 { rn.wk_tx1.send(f); } else if w == 2 { rn.wk_tx2.send(f); }
      else if w == 3 { rn.wk_tx3.send(f); } else { rn.wk_tx4.send(f); }
  }
  fn rn_wk_cancel(rn: &<state>, w: i32, nav: i32)    // như trên, với wk_ctl0 … wk_ctl4
  ```
  Khởi tạo: `net_rx` = `channel(256)` (có backpressure; renderer không bao giờ chờ worker nên không kẹt). Năm dòng `let (t0, r0, c0, k0) = rn_wk_chan(); let _f0 = rn_net_worker(r0, out_tx.clone(), k0, 0);` … tới w = 4; gán `t*`/`c*` vào field. Gửi `NETJ_CONFIG(ca_pem)` cho từng w. `ca_pem` lấy như `main.fer:281-295` hoặc từ Init của đợt 1 (chưa kiểm).
  Lõi:
  ```
  pub const LOD_SUB_WORKERS: i32 = 4;
  pub const JOB_BATCH_MAX: i32 = 16;
  pub fn lod_doc_job_frame(nav: i32, url: &str, referer: &str, jar: &str) -> Vec<u8>  // FETCH dest 0, flags stream|có jar, mode "navigate"
  pub fn lod_job_run(client: &mut HttpClient, f: &Vec<u8>)
  fn lod_job_one(client: &mut HttpClient, f: &Vec<u8>, r: &mut ByteRd)
  pub fn ld_job_add(ld: &mut DocLoad, dest: i32, node: i32, url: &str) -> i32   // trả idx
  pub fn ld_flush_jobs(ld: &mut DocLoad, jar_text: &str, referer: &str, origin: &str, mixed_guard: bool)
  fn ld_job_worker(url: &str) -> i32    // 1 + (hash origin % LOD_SUB_WORKERS)
  ```
  `lod_job_run`: CONFIG → `client.ca_pem = …`. FETCH → `lod_job_one`. BATCH → đọc n job; nếu n > 1 thì `net_prefetch(client, &urls)` (2730) để ghép h2; rồi `lod_job_one` từng job.
  `lod_job_one`:
  1. Đọc trường. `net_sink_poll_cancel`; nav < `min_nav` → gửi DONE lỗi "cancelled" (renderer cần DONE để trừ `wk_left`), trả về.
  2. bit3 → `client.jar = net_jar_new(); net_jar_deserialize(&mut client.jar, &jar)` (3236).
  3. `net_sink_begin(...)`. Style → `lod_fetch_css(client, &url, 0, &mut seen, &mut stats, &referer)` (tự đặt context "style", "no-cors"; lỗi khi `stats[0] == 0`). Còn lại → `net_client_set_context(client, referer, origin, dest_str, mode, no_cookies, mixed_guard)` với dest_str "document"/"script"/"image", rồi `net_fetch_url`, rồi `net_client_clear_context`.
  4. `net_sink_end`. Nếu không đi qua vòng đọc (cache hit, prefetch, 304; `sink.state == 0`) và `!resp.from_cache` → gửi COOKIE từ `net_headers_all(&resp, "set-cookie")`. `ponytail:` cookie của các hop redirect trong đường prefetch bị mất.
  5. Document mà `!did_stream` (cache, 304, lỗi sớm) → gửi HEAD + BODY từ `resp.body` (đã gunzip).
  6. Gửi DONE (body theo bảng 2.2; script dùng `net_body_text` 3002).
  Renderer xếp lịch (trong `DocLoad`, 2.12): bảng job song song `jb_dest, jb_node, jb_state (0 xếp, 1 đã gửi, 2 xong, 3 bỏ), jb_wk, jb_url, jb_text, jb_status`; idx 0 = document. `ld_flush_jobs`: với mỗi w ≥ 1 có `wk_left[w] == 0`, lấy tối đa 16 job đang xếp của w, cùng dest, script/style trước ảnh; ghi `NETJ_FETCH` (1 job) hoặc `NETJ_BATCH` vào `outbox`; `wk_left[w] = n`. DONE có nav khớp → `wk_left[w] -= 1`. Jar: `net_jar_serialize(&host.client.jar)` (3208) một lần mỗi lượt flush; khác `jar_txt[w]` thì gửi kèm (bit3) và lưu lại.
  Bản ghi outbox: `[u8 worker][u32 len][frame]` (như 2.12). Shell: `web_page_take_outbox(page) -> Vec<u8>`, tách từng bản ghi rồi `rn_wk_send(rn, w, frame)`.
  Hủy: Navigate(nav) → `rn_wk_cancel(rn, w, nav)` với w = 0..4; Stop(nav) → `rn_wk_cancel(rn, w, nav + 1)`. Frame có nav khác trang hiện tại bị bỏ, trừ COOKIE (cookie thuộc profile, luôn lưu).
  `ponytail:` mỗi worker một HTTP cache và pool riêng; Navigate hủy cả tài nguyên con đang tải của trang cũ. Nâng cấp: Network process kiểu RequestServer của Ladybird.
- **Các bước:** 1. `lod_job_run`/`lod_job_one`/`lod_doc_job_frame`; 2. bảng job + `ld_flush_jobs`; 3. shell: worker, khởi tạo, chuyển outbox, đọc ≤ 64 frame mỗi lượt; 4. hủy theo nav.
- **Tham chiếu:** `net.fer:2730` (`net_prefetch`), `:1089-1100`; `loader.fer:172-200` (`lod_fetch_css` tự đặt context); `webhost.fer:5779-5790` (đường link hiện tại).
- **Test:** `lod_job_frame_roundtrip` (dựng FETCH/BATCH rồi đọc lại). `ld_flush_batches`: 20 ảnh cùng origin + 2 script → outbox có script trước, lô ảnh ≤ 16, không giao thêm cho w khi `wk_left[w] > 0`. Tay: mở `https://en.wikipedia.org/wiki/Web_browser` → log số job gửi và số DONE của mỗi worker; hai số bằng nhau, ảnh hiện đủ. Bấm link khác khi trang còn tải.
- **Xong khi:** 2 test qua; Wikipedia tải đủ ảnh, số job gửi = số DONE ở mỗi worker; Navigate giữa chừng không để frame cũ lọt vào trang mới.
- **Rủi ro:** jar ghi đè lẫn nhau (worker vừa nhận cookie, renderer gửi jar cũ hơn) → mất cookie tạm thời tới lần đồng bộ sau. Chấp nhận; ghi `ponytail:`.

#### 2.8 `TextDec`: giải charset theo chunk
- **Phụ thuộc:** không
- **Ước lượng:** 4 giờ
- **File:** `src/loader.fer`, cạnh `lod_document_text` (127).
- **Thiết kế:**
  ```
  pub struct TextDec { mode: i32, charset: String, pend: Vec<u8>, bom_done: bool }
  // mode: 0 chưa quyết, 1 utf-8, 2 một byte, 3 đệm cả body
  pub fn tdec_new(content_type: &str) -> TextDec
  pub fn tdec_feed(d: &mut TextDec, b: &Vec<u8>, from: i32, to: i32) -> String
  pub fn tdec_finish(d: &mut TextDec) -> String
  ```
  Quyết charset theo thứ tự: BOM (EF BB BF → utf-8; FE FF / FF FE → mode 3), charset trong content-type (tách như `lod_document_text`), `lod_sniff_charset(&pend)` (96) khi đã có 1024 byte hoặc khi finish, mặc định như `lod_document_text` 127-137. UTF-8: giữ ≤ 3 byte đuôi chưa trọn ký tự trong `pend`; phần trọn đi qua `byt_to_string` (bytes.fer:49, byte sai thành U+FFFD). Một byte (windows-125x, iso-8859-x, koi8-x): `net_decode_bytes(&part, &charset)` (net.fer:3024) từng chunk. Charset nhiều byte khác → mode 3, giải một lần ở `tdec_finish`.
  `ponytail:` meta charset sau 1024 byte đầu bị bỏ qua (spec cũng chỉ prescan 1024 byte); không reparse. Mode 3 không streaming.
- **Các bước:** 1. struct + quyết charset; 2. nhánh utf-8 tìm ranh giới ký tự; 3. nhánh một byte; 4. test.
- **Tham chiếu:** `SV:…/servoparser/mod.rs:1633-1658` (sniff trước khi nạp document).
- **Test:** `tdec_utf8_every_split`: byte của "Tiếng Việt ẞ 😀", mọi điểm cắt k → `feed[0,k) + feed[k,n) + finish` = chuỗi gốc. `tdec_meta_1252`: `<meta charset=windows-1252>` + byte 0xE9 chia 2 chunk → có "é". `tdec_bom_utf8`: BOM bị bỏ, phần sau đúng.
- **Xong khi:** 3 test qua.
- **Rủi ro:** thấp.

#### 2.9 Tokenizer giữ state giữa các chunk
- **Phụ thuộc:** không
- **Ước lượng:** 16 giờ
- **File:** `src/tokenizer.fer`: thân `tok_tokenize` (241-489) chuyển vào `tok_step`; thêm tham số `end` cho `tok_scan_raw` (101) và `tok_parse_attrs` (133); `tok_tokenize` thành wrapper; bỏ comment cũ ở 80 ("Vec has no clear/truncate in 4.9.0", Ferra 4.10 đã có).
- **Thiết kế:**
  State phải lưu (đã đọc hết `tok_tokenize`):

  | State hiện tại | Nằm ở | Field mới trong `TokStream` |
  |---|---|---|
  | Chuỗi đã chuẩn hóa CR, CRLF, NUL | biến cục bộ, 242-259 | `buf: String`. Chuẩn hóa trong `tok_feed`/`tok_write` |
  | CR ở cuối chunk, chưa biết LF có theo sau không | không có | `cr_pending: bool`: chunk sau mở đầu bằng LF thì bỏ LF đó |
  | Vị trí quét `i` | biến cục bộ của vòng chính | `pos: i32` |
  | Text đang gom | đệm text, `tok_flush_text` 76-84 | `text: Vec<u8>` |
  | Đang ở raw text/RCDATA (script, style, title, textarea…) | gọi `tok_scan_raw` ngay, 317-323 | `in_raw: bool`, `raw_name: String`, `raw_decode: bool` (RCDATA thì giải entity), `raw_start: i32` |
  | `<plaintext>`: phần còn lại là text | 311-316 | `plaintext: bool` |
  | Chỗ tìm tiếp dấu kết thúc (`-->`, `</name`, `>`) | không có | `scan_from: i32` |
  | Insertion point (document.write) | không có | `ip: Vec<i32>`, ngăn xếp theo script lồng |
  | Đã hết input mạng | ngầm: hết chuỗi | `closed: bool` |
  | Token ra | `Tokens` 16-25 | `toks: Tokens`, `next_tok: i32` |
  | Thuộc tính đang parse, self-closing | cục bộ trong `tok_parse_attrs` 133-239 | Không lưu. Thẻ chưa có `>` thì parse lại từ `<` |
  | Entity đang giải | trong `ent_decode` (entities.fer:787) | Không lưu. `&` chưa đủ thì dừng trước `&` |

  ```
  pub const TOK_NEED_MORE: i32 = -1;
  pub const TOK_EOF: i32 = -2;
  pub const TOK_REBASE_AT: i32 = 65536;
  pub struct TokStream {
      buf: String, cr_pending: bool, pos: i32, text: Vec<u8>,
      in_raw: bool, raw_name: String, raw_decode: bool, raw_start: i32,
      plaintext: bool, scan_from: i32, ip: Vec<i32>, closed: bool,
      toks: Tokens, next_tok: i32,
  }
  pub fn tok_stream_new() -> TokStream
  pub fn tok_feed(t: &mut TokStream, s: &str)        // chuẩn hóa rồi nối vào buf
  pub fn tok_close(t: &mut TokStream)                // closed = true
  pub fn tok_write(t: &mut TokStream, s: &str)       // chèn tại ip đỉnh (2.15)
  pub fn tok_ip_push(t: &mut TokStream)              // push pos
  pub fn tok_ip_pop(t: &mut TokStream)
  pub fn tok_next(t: &mut TokStream, stop_at_ip: bool) -> i32
  //   trả chỉ số token trong t.toks, hoặc TOK_NEED_MORE / TOK_EOF.
  //   Token i chỉ hợp lệ tới lần gọi tok_next sau (lần sau sẽ tok_clear khi next_tok == số token).
  fn tok_step(t: &mut TokStream, end: i32, at_eof: bool) -> i32   // quét một cấu trúc; số token đã push, hoặc NEED_MORE/EOF
  pub fn tok_rebase(t: &mut TokStream)               // pos > TOK_REBASE_AT và ip rỗng: buf = buf[pos..], trừ pos/scan_from/raw_start
  pub fn tok_clear(toks: &mut Tokens)                // clear 8 Vec của Tokens
  pub fn tok_append(dst: &mut Tokens, src: &Tokens, i: i32)   // chép một token (cả attr) bằng tok_push/tok_add_attr
  pub fn tok_tokenize(html: &str) -> Tokens          // giữ chữ ký: new, feed, close, lặp tok_next + tok_append
  ```
  `tok_next`: `end` = ip đỉnh nếu `stop_at_ip` và ip khác rỗng, không thì `buf.len()`. `at_eof = closed && end == buf.len() && !(stop_at_ip && ip khác rỗng)`.
  Điểm dừng chờ thêm dữ liệu (chỉ khi `!at_eof`; khi `at_eof` giữ đúng hành vi cũ ở cuối chuỗi):
  1. `&` + chuỗi `[A-Za-z0-9#]` chạm `end`, dài ≤ 32 → dừng trước `&`.
  2. `<` là byte cuối → dừng.
  3. `</` chưa có `>` → dừng ở `<`.
  4. `<!` còn < 9 byte và chưa có `>` (chưa phân biệt được `<!--`, `<!DOCTYPE`, bogus) → dừng ở `<`.
  5. Start tag chưa có `>` → dừng ở `<`, `scan_from = end`. Lần sau chỉ parse lại khi tìm thấy `>` từ `scan_from` (thẻ chứa data: URL lớn không bị parse lại mỗi chunk).
  6. Comment chưa có `-->`/`--!>` → dừng ở `<`, `scan_from = max(start + 4, end - 3)`.
  7. Doctype, bogus comment, `<?` chưa có `>` → dừng ở `<`, `scan_from = end`.
  8. Raw text chưa có `</name` + (`>`, `/` hoặc khoảng trắng) → giữ `in_raw`, `scan_from = max(raw_start, end - len(name) - 3)`. Script/style chỉ phát khi đủ.
  9. Plaintext → phát text dần tới `end`.
  Khi dừng: text đang gom có ký tự không phải khoảng trắng thì phát token text; toàn khoảng trắng thì giữ lại. Lý do: tree builder bỏ text toàn khoảng trắng trước `<body>` (parser.fer:451-488); tách "  hello" thành "  " + "hello" sẽ làm mất khoảng trắng. Text bị tách sau body được `html_insert_text` (241-256) gộp lại.
  UTF-8 cắt giữa ký tự: không xử lý ở đây. `TextDec` (2.8) chỉ đưa ký tự trọn.
- **Các bước:**
  1. Struct, `tok_stream_new`, `tok_feed` (chép chuẩn hóa từ 242-259, thêm `cr_pending`), `tok_close`.
  2. Chuyển thân vòng chính vào `tok_step`. Biến cục bộ thành field. Mọi chỗ so với độ dài chuỗi đổi thành `end`.
  3. Thêm tham số `end` cho `tok_scan_raw`, `tok_parse_attrs`; trả -1 khi chạm `end` (đã có sẵn kiểu trả -1 khi hết chuỗi).
  4. Thêm 9 điểm dừng.
  5. `tok_next`, `tok_clear`, `tok_append`, `tok_tokenize` mới.
  6. `tok_ip_push/pop`, `tok_write` (luật dời vị trí ở 2.15), `tok_rebase`.
  7. Test.
- **Tham chiếu:** `LBR:tokenizer.rs:228-248` (state giữ giữa các lần chạy), `:577-580` (`is_insertion_point_reached`), `:582-584` (`append_input`), `:586-604` (`insert_input_at_insertion_point`); `H5:…/buffer_queue.rs:51,188,247` (hàng chunk), `H5:…/char_ref/mod.rs:29` (entity giữ qua chunk); `SV:…/servoparser/mod.rs:603-621`.
- **Test:**
  - 6 test cũ (tokenizer.fer:508-561) qua, không sửa.
  - Helper test `tok_dump(t: &Tokens) -> String` (gộp text liền kề).
  - `tok_stream_every_split`: chuỗi mẫu có doctype, comment, `<script>if(a<b){}</script>`, `<title>a &amp; b</title>`, attr có nháy và `&amp;`, `&notit;`, CRLF, NUL, `<plaintext>`. Với mọi k: feed `[0,k)`, gọi `tok_next` tới NEED_MORE, feed `[k,n)`, close, gọi tới EOF → `tok_dump` bằng `tok_dump(&tok_tokenize(s))`.
  - `tok_stream_three_way`: chuỗi ≤ 60 byte, mọi cặp điểm cắt (k1, k2) → như trên.
  - `tok_crlf_split`: "a\r" + "\nb" → một text "a\nb".
  - `tok_entity_split`: "a &am" + "p; b" → text "a & b".
  - `tok_write_at_ip`: buf `<script>x</script>TAIL`; sau end tag gọi `tok_ip_push`; `tok_write("<p id=sp")`; `tok_next(true)` → NEED_MORE; `tok_write("lit>x</p>")`; `tok_next(true)` → start p (id="split"), text "x", end p, NEED_MORE; `tok_ip_pop`; tiếp → text "TAIL".
  - Fixture Wikipedia cắt 16 KiB so với một lần: chỉ làm nếu `ferra test` đọc được file (chưa kiểm). Không thì chạy tay bằng chương trình nhỏ.
- **Xong khi:** mọi test qua. Test parser cũ (parser.fer:504-682) qua. `html_parse` trên `tests/fixtures/wikipedia-web-browser.html` chậm hơn bản cũ ≤ 10% (bản build thường, đo tay 5 lần).
- **Rủi ro:** lệch token ở trường hợp hiếm. Lùi: tại NEED_MORE chỉ phát text khi đã gom > 4 KiB. Nếu vượt 24 giờ: xem điều kiện dừng.

#### 2.10 Tree builder nhận từng token
- **Phụ thuộc:** 2.9
- **Ước lượng:** 6 giờ
- **File:** `src/parser.fer`: `HtmlParser` (37-43), thân vòng `html_parse` (437-496) chuyển vào `html_process_token`; `html_parse` (423-501) viết lại bằng đường mới.
- **Thiết kế:**
  ```
  pub const PARSE_CONT: i32 = 0;
  pub const PARSE_SCRIPT: i32 = 1;
  // HtmlParser thêm: saw_doctype: bool (đang là biến cục bộ ở 434), pending_node: i32 (-1)
  pub fn html_parser_new() -> HtmlParser                       // literal 427-433 + 2 field mới
  pub fn html_process_token(doc: &mut Document, p: &mut HtmlParser, toks: &Tokens, i: i32) -> i32
  pub fn html_finish(doc: &mut Document, p: &mut HtmlParser)   // let e = tok_new(); html_ensure_body(doc, p, &e, -1)
  ```
  End tag `script`: nếu `doc.names[html_current(doc, p)] == "script"` thì nhớ node đó, gọi `html_end_tag` như cũ, đặt `p.pending_node`, trả `PARSE_SCRIPT`. Mọi token khác trả `PARSE_CONT`.
  `html_parse` mới: `tok_stream_new`, `tok_feed`, `tok_close`, `html_parser_new`; lặp `tok_next(&mut t, false)` tới EOF, gọi `html_process_token(&mut doc, &mut p, &t.toks, i)` (bỏ qua `PARSE_SCRIPT`); `html_finish`.
- **Các bước:** 1. thêm field + `html_parser_new`; 2. chuyển thân vòng; 3. nhánh script; 4. viết lại `html_parse`; 5. test.
- **Tham chiếu:** `H5:…/interface.rs:123` (`TokenSink`), `:128` (`process_token`); `H5:…/tree_builder/rules.rs:1021-1025` (end tag script → `ProcessResult::Script(node)`); `LBR:parser.rs:5851-5864` (`RunResult`); `SV:…/servoparser/mod.rs:746-786` (vòng tokenize dừng ở script).
- **Test:** test parser cũ 504-682 qua. `html_process_token_script_pause`: `<p>a<script>x=1</script>b` → đúng một lần `PARSE_SCRIPT`, `pending_node` là phần tử script, cây cuối giống `html_parse`.
- **Xong khi:** test qua; `lod_load_full_into` (620) không đổi kết quả trên `tests/fixtures/*.html` (so `web_page_serialize` trước/sau, chạy tay).
- **Rủi ro:** thấp. `html_ensure_body` có thể đọc `toks` dù tok = -1 (chưa kiểm). Nếu có thì truyền `Tokens` rỗng là an toàn.

#### 2.11 `src/eventloop.fer`: task, microtask, timer theo spec
- **Phụ thuộc:** không
- **Ước lượng:** 12 giờ
- **File:** tạo `src/eventloop.fer`. Chuyển nguyên `webhost.fer:3822-4050` sang (comment kind 3822-3825, `web_schedule` 3827-3850, `web_clear_timer` 3852, `web_timer_args` 3867, `web_drain_microtasks` 3883, `web_pump` 3905-4048, `web_pending_timers` 4050). Tên giữ nguyên; namespace lõi phẳng nên nơi gọi không đổi. Tách `web_run_timer` từ thân timer 3961-4043. `src/lib.fer`: thêm `mod eventloop;` sau dòng 124. `scripts/feros-amalgamate.py:53`: thêm `eventloop` vào `MODS`. `WebHost` (31) thêm `ev: EvLoop`, `tm_nest: Vec<i32>`; literal 326 thêm `ev: ev_new(), tm_nest: Vec::new()`; `web_host_push_i32` (612) thêm mã 56 → `tm_nest`. `web_now_ms` (883-885).
- **Thiết kế:**
  ```
  pub const EVK_PARSE: i32 = 1;    // a: -
  pub const EVK_SCRIPT: i32 = 2;   // a: node script
  pub const EVK_FIRE: i32 = 3;     // a: target, b: 1 = bubbles, name: kiểu event
  pub const EVK_END: i32 = 4;      // "the end", chạy theo ld.end_stage
  pub struct EvLoop {
      on: bool,
      q_kind: Vec<i32>, q_a: Vec<i32>, q_b: Vec<i32>, q_name: Vec<String>, q_head: i32,   // hàng chung (networking + DOM manipulation)
      t_slot: Vec<i32>, t_head: i32,                                                        // hàng timer
      rr: i32,                 // luân phiên 2 hàng
      in_timer: bool, cur_nest: i32,
  }
  pub fn ev_new() -> EvLoop
  pub fn ev_push(ev: &mut EvLoop, kind: i32, a: i32, b: i32, name: &str)
  pub fn web_ev_push(vm: &mut JsVm, kind: i32, a: i32, b: i32, name: &str)   // vm → web_host_ev_push(&mut vm.host, …) → ev_push(&mut host.ev, …)
  pub fn ev_checkpoint(vm: &mut JsVm)              // web_drain_microtasks; web_mo_deliver (3727); web_drain_microtasks
  pub fn ev_turn(vm: &mut JsVm, deadline_ms: f64) -> i32   // số task đã chạy
  pub fn ev_has_work(vm: &JsVm) -> bool
  pub fn ev_next_due_ms(vm: &JsVm) -> f64          // hạn timer gần nhất (trừ rAF); không có thì 1e18
  pub fn web_run_timer(vm: &mut JsVm, slot: i32, ts: f64)
  ```
  `ev_turn`, lặp:
  1. Gom timer tới hạn (tm_active 1, kind khác 3, hạn ≤ now) vào `t_slot`, sắp theo (hạn, slot), đặt tm_active = 2 ("đã xếp").
  2. Chọn hàng: `rr == 0` và hàng chung có việc → hàng chung; không thì hàng timer; không thì hàng chung; hết việc thì dừng. Đảo `rr`.
  3. Chạy: `EVK_PARSE` → `web_parse_slice` (2.13); `EVK_SCRIPT` → `web_run_ready_script` (2.14); `EVK_FIRE` → `web_fire(vm, a, name, b == 1, false)` (webdom.fer:1155); `EVK_END` → `web_the_end_step` (2.14); timer → nếu tm_active vẫn là 2 thì `in_timer = true; cur_nest = tm_nest[slot]; web_run_timer(...); in_timer = false`, không thì bỏ (đã `clearTimeout`).
  4. `ev_checkpoint(vm)` sau mỗi task.
  5. Dừng khi `web_now_ms() >= deadline_ms`.
  `web_schedule`: `nest = if ev.in_timer { ev.cur_nest } else { 0 }`; `if nest > 5 && timeout < 4 { timeout = 4 }`; timer mới có `tm_nest = nest + 1`. Interval lặp lại: tính lại như trên trong task timer, nên nest tăng mỗi lần.
  `web_now_ms`: đổi sang f64 = `monotonic_nanos()` / 1e6, làm tròn xuống 0.1 ms (giới hạn độ phân giải như trình duyệt khác). Nếu kiểu trả về hiện không phải f64 thì grep `web_now_ms` và sửa chỗ gọi.
  ev_mode (`host.ev.on`): `web_pump` chỉ gọi `ev_checkpoint` (timer chỉ chạy qua `ev_turn`); `web_page_pump` (6263-6265) gọi `ev_turn(now + budget)`. rAF (kind 3) không bị quét, chạy ở 2.18.
  Mỗi task JS chạy với hạn như `web_exec_traced` (5582-5605): 5 s; trang vỏ script (`web_body_is_script_shell` 5556-5579) 60 s.
  `ponytail:` 2 hàng (chung + timer) luân phiên; input xử lý ở đầu vòng renderer. Nâng cấp: hàng riêng cho input và ưu tiên, như `Task::Source` của Ladybird.
  Ghi chú: `ev_push` phải đi qua wrapper một cấp (quy ước 1), không viết `vm.host.ev.q_kind.push(…)`.
- **Các bước:** 1. tạo file, chuyển code, build lại không đổi hành vi; 2. `EvLoop`, field WebHost, mã 56; 3. `web_run_timer`; 4. `ev_turn`/`ev_checkpoint`/`ev_has_work`/`ev_next_due_ms`; 5. clamp; 6. `web_now_ms`; 7. nhánh ev_mode của `web_pump`, `web_page_pump`; 8. FerOS; 9. test.
- **Tham chiếu:** `LB:Libraries/LibWeb/HTML/EventLoop/EventLoop.cpp:277-279` (`run_one_turn`), `:1036-1037` (`update_the_rendering`), `:1951-1953` (microtask checkpoint); `LB:…/EventLoop/TaskQueue.cpp:82`; `LB:…/EventLoop/Task.h:35-46` (`Source`); `SV:…/timers.rs:978-984` (clamp lồng nhau).
- **Test** (`ferra test`, trang dựng bằng `web_page_from_html`, bật `ev.on`, đọc kết quả qua `web_page_title` 6157):
  - `ev_order_basic`: script `setTimeout(()=>L.push('a'),0); Promise.resolve().then(()=>L.push('p'))`, listener sự kiện "x" push 'b'; test gọi `web_ev_push(EVK_FIRE, document, "x")` rồi `ev_turn` → "p,b,a".
  - `ev_timer_clamp`: chuỗi setTimeout(0) lồng 8 tầng → timer thứ 7 có `tm_nest` 7 và hạn − lúc tạo ≥ 4.0; timer 1-6 hạn − lúc tạo < 1.
  - `ev_clear_queued`: hai setTimeout(0); cái đầu `clearTimeout` cái sau (cả hai đã vào `t_slot` cùng lượt) → chỉ 'a'.
  - `ev_interval`: setInterval 10 ms, tự xóa sau 3 lần → đếm 3.
  - Test timer cũ (6625-6627) và `web_run_page_restores_step_limit_after_deadline` (7928) qua khi `ev.on = false`.
- **Xong khi:** test qua; `ferra check` lõi và shell sạch; FerOS amalgamate chạy.
- **Rủi ro:** lỗi place lồng khi chuyển code → giữ đúng các wrapper hiện có (795-848). Đổi kiểu `web_now_ms` lan rộng → giữ hàm cũ, thêm `web_now_f()` cho timer và `performance.now`.

#### 2.12 `DocLoad`: commit sớm và parse theo chunk mạng
- **Phụ thuộc:** 2.2, 2.8, 2.10, 2.11 (bước nối shell cần 2.7; trước đó test bằng frame dựng tay)
- **Ước lượng:** 12 giờ
- **File:** `src/loader.fer`: `DocLoad`, `ld_new`, `ld_parse_one`, đọc frame. `src/webhost.fer`: field `ld` trong `WebHost` (literal 326), `web_page_commit`, `web_page_on_frame`, `web_parse_slice`, `web_scan_new`, `web_page_take_outbox`, `web_page_take_marks`, `web_page_stop`. `shell-windows/src/renderer.fer` (đợt 1, chưa kiểm): xử lý Navigate/Stop và frame.
- **Thiết kế:**
  ```
  pub struct DocLoad {
      nav: i32, url: String,
      dec: TextDec, tz: TokStream, hp: HtmlParser,
      nest: i32,                 // script nesting level
      blocking: i32,             // pending parsing-blocking script, -1 = không
      parse_done: bool, net_done: bool, parse_queued: bool,
      seen: i32,                 // node [0, seen) đã quét
      jb_dest: Vec<i32>, jb_node: Vec<i32>, jb_state: Vec<i32>, jb_wk: Vec<i32>,
      jb_url: Vec<String>, jb_text: Vec<String>, jb_status: Vec<i32>,    // idx 0 = document
      wk_left: Vec<i32>, jar_txt: Vec<String>, outbox: Vec<u8>,
      defer: Vec<i32>, async_set: Vec<i32>, inorder: Vec<i32>, noforce: Vec<i32>,
      css_block: i32, blockers: i32, end_stage: i32,
      pre: TokStream, pre_on: bool,
      t_commit: f64, painted: bool, fcp: bool,
      marks: Vec<String>,        // "<tên> at=<unix ms>", ghi ngay lúc xảy ra bằng std::time::unix_now_millis() (R5).
  }
  pub fn ld_new() -> DocLoad
  pub fn ld_parse_one(ld: &mut DocLoad, doc: &mut Document, stop_at_ip: bool) -> i32
  //   tok_next(&mut ld.tz, …) rồi html_process_token(doc, &mut ld.hp, &ld.tz.toks, i)
  //   trả PARSE_CONT, PARSE_SCRIPT, TOK_NEED_MORE hoặc TOK_EOF (EOF thì html_finish)
  pub fn lod_frame_head(f: &Vec<u8>) -> (i32, i32, i32)          // (kind, nav, idx)
  pub fn lod_frame_head_info(f: &Vec<u8>) -> (i32, String, String)   // HEAD: (status, final_url, content_type)
  pub fn lod_frame_done_info(f: &Vec<u8>) -> (i32, String)        // DONE: (status, error)
  pub fn lod_is_html(ct: &str) -> bool    // "text/html", "application/xhtml+xml", "" → true
  pub fn web_page_commit(nav: i32, final_url: &str, ct: &str, vw: f64, vh: f64,
                         old: &WebPage, ca_pem: &str) -> WebPage
  pub fn web_page_on_frame(page: &mut WebPage, f: &Vec<u8>) -> i32   // bit0 = jar đổi
  pub fn web_parse_slice(vm: &mut JsVm)
  pub fn web_scan_new(vm: &mut JsVm)
  pub fn web_page_take_outbox(page: &mut WebPage) -> Vec<u8>     // bản ghi [u8 worker][u32 len][frame]
  pub fn web_page_take_marks(page: &mut WebPage) -> Vec<String>    // lấy rồi xóa; renderer in theo quy ước 9
  pub fn web_page_stop(page: &mut WebPage)
  ```
  `web_page_commit`: dựng `WebPage` như `web_page_from_html_client` (5896) nhưng doc rỗng, không chạy `web_run_page`. `web_install(&mut page.vm, final_url, vw, vh)` (1357). Client: `net_client_new()`, gán `ca_pem`, jar = `net_jar_copy(&old.vm.host.client.jar)` (net.fer:689). `host.ev.on = true`. ready_state = loading (mã 1). `ld.nav`, `ld.url`, `ld.dec = tdec_new(ct)`, `ld.t_commit = web_now_ms()`, mark "nav-commit".
  Shell, khi nhận IPC 3 Navigate(nav_id, url, …):
  1. `rn_wk_cancel(rn, w, nav_id)` với w = 0..4 (hủy job cũ).
  2. URL không phải http/https (about:, data:, file:) → đường cũ của đợt 1. Hết.
  3. `pend_nav = nav_id`; gửi `lod_doc_job_frame(nav_id, url, referrer, net_jar_serialize(&jar))` vào W0.
  Shell, mỗi frame từ `net_rx` (≤ 64 mỗi lượt):
  1. `lod_frame_head`. COOKIE thì luôn lưu vào jar trang hiện tại (`web_net_jar_store`, webhost.fer:876-879) và bật cờ CookiesChanged.
  2. idx 0, nav == `pend_nav`, HEAD → in mốc "resp-first-byte" (quy ước 9); IPC 102 NavResponseStarted. Là HTML → `page = web_page_commit(…)`, IPC 103 NavCommitted. Không phải HTML → hủy (`rn_wk_cancel(rn, 0, nav + 1)`), chạy đường cũ. `ponytail:` tài liệu không phải HTML tải hai lần; nâng cấp: dựng document ảnh/text từ chính BODY.
  3. idx 0, nav == `pend_nav`, DONE trước HEAD → IPC 104 NavFailed(nav, error).
  4. nav == `page.vm.host.ld.nav` → `web_page_on_frame`. nav khác → bỏ.
  `web_page_on_frame`:
  - BODY idx 0: `tdec_feed` → `tok_feed(ld.tz)`; `pre_on` thì cũng feed `ld.pre` và quét (2.17); chưa `parse_queued` thì đẩy `EVK_PARSE`.
  - DONE idx 0: `tdec_finish` → feed phần cuối; `tok_close`; `net_done = true`; đẩy `EVK_PARSE` nếu chưa có. status 0 sau commit → console lỗi, coi như hết input (`ponytail:` trang cụt vẫn hiện phần đã có).
  - DONE idx > 0: `wk_left[jb_wk[idx]] -= 1`; theo dest: script (2.14), style và ảnh (2.16).
  - COOKIE: như bước 1 ở trên (trả bit0).
  `web_parse_slice` gọi `ld_parse_one` qua wrapper (quy ước 1) cho tới khi NEED_MORE, EOF, `PARSE_SCRIPT` (2.14) hoặc hết lát (2.13). Cuối lát: `web_scan_new`; có node mới thì `web_bump_mutation` (1106) một lần; `tok_rebase`.
  `web_scan_new`: với node trong `[ld.seen, số node)`: có thuộc tính `on*` → phần một-node của `web_register_inline_handlers` (webdom.fer:833; hàm hiện đi cả cây con nên tách `web_register_inline_handlers_one`; chưa kiểm hàm có gọi hai lần an toàn không); `<link>`, `<img>` → 2.16; `<base href>` đầu tiên → cập nhật base như `web_install` 1360-1373. Rồi `ld.seen = số node`.
  `web_page_stop` (IPC 4 Stop): job đang xếp → state 3; `tok_close`; `net_done = true`. Shell gọi `rn_wk_cancel(rn, w, nav + 1)` với w = 0..4. `ponytail:` không làm "abort a document" đầy đủ.
- **Các bước:** 1. struct + `ld_new` + field WebHost; 2. đọc frame; 3. `web_page_commit`; 4. `web_page_on_frame` (chưa có job con); 5. `web_parse_slice`, `web_scan_new`; 6. outbox/marks/stop; 7. nối shell; 8. test.
- **Tham chiếu:** `LB:Libraries/LibWeb/HTML/Parser/IncrementalDocumentParser.cpp:52-67` (nhận chunk, nạp parser); `SV:…/servoparser/mod.rs:603-621`, `:1633-1658`.
- **Test:** `ld_stream_fake_frames`: frame dựng tay HEAD, BODY ×3 (cắt giữa thẻ và giữa ký tự UTF-8), DONE; `web_page_commit` + `web_page_on_frame` + `ev_turn` tới hết việc → `web_page_serialize` (6153) bằng `web_page_from_html` của cả chuỗi (HTML không script). `ld_head_script_no_body`: `<head><script>document.title = document.body ? 'has-body' : 'no-body'</script>` → "no-body" (đường cũ cho "has-body").
- **Xong khi:** test qua; trong renderer, `http://127.0.0.1:18765/wiki-slow?ms=5000` (slowserver của đợt 0, 20 phần trong 5 s) hiện dần; `at` của `mark nav-commit` < `at` của dòng `slowserver: … GET /wiki-slow` + 1000.
- **Rủi ro:** `web_install` giả định doc đã có `<html>`/`<body>` (chưa kiểm). Lùi: chèn `<html><head></head><body></body>` rỗng rồi để tree builder dùng lại (cần `HtmlParser` nhận cây có sẵn; +4 giờ).

#### 2.13 Bơm parser theo lát thời gian
- **Phụ thuộc:** 2.12
- **Ước lượng:** 3 giờ
- **File:** `src/webhost.fer`: `web_parse_slice` (2.12).
- **Thiết kế:** `pub const PARSE_SLICE_MS: f64 = 8.0;`. Kiểm giờ mỗi 64 token. Hết lát → đẩy lại `EVK_PARSE` (giữ `parse_queued`), trả về để timer, input và khung hình chen vào. NEED_MORE → `parse_queued = false` (BODY sau sẽ đẩy lại). EOF → `parse_done = true`, mark "parse-end" (chỉ log), đẩy `EVK_END`. `PARSE_SCRIPT` → 2.14; `blocking >= 0` → dừng, không đẩy lại.
  `ponytail:` một hằng 8 ms cho mọi trang. Nâng cấp: lát động theo thời gian khung còn lại.
- **Các bước:** 1. thêm đo giờ và đẩy lại; 2. xử lý EOF; 3. test.
- **Tham chiếu:** `LB:…/IncrementalDocumentParser.cpp:69-74` (mỗi chunk là một task `Networking`); `LB:…/EventLoop.cpp:1737-1743` (nhả sau 4 ms); `SV:…/servoparser/mod.rs:751` (reflow giữa lúc tokenize).
- **Test:** `parse_slice_yields`: script đầu trang đặt `setTimeout(()=>{document.title = document.getElementsByTagName('p').length < 50000 ? 'mid' : 'end'}, 0)`, sau đó 50000 `<p>x</p>` trong một BODY → title "mid".
- **Xong khi:** test qua; trên Wikipedia, thời gian dài nhất của một task parse (log debug) ≤ 12 ms.
- **Rủi ro:** một token rất đắt (`<style>` lớn kích style) vượt lát. Chấp nhận.

#### 2.14 Thứ tự script và "the end"
- **Phụ thuộc:** 2.12
- **Ước lượng:** 14 giờ
- **File:** `src/loader.fer:459-490` (`lod_script_kind`); `src/webhost.fer`: tách `web_execute_script` (5442-5545), sửa `web_on_inserted` (5827-5861), thêm hàm lịch script và "the end"; `src/webdom.fer`: setter `async` (getter ở 2235-2236, mã 197).
- **Thiết kế:**
  Sửa `lod_script_kind`: inline `type=module` có `async` → 6 (hiện trả 4).
  ```
  pub fn web_execute_script_source(vm: &mut JsVm, node: i32, code: &str, from_src: bool)   // phần "chạy" của web_execute_script
  pub fn web_script_load_failed(vm: &mut JsVm, node: i32, msg: &str)   // nhánh lỗi tải: tăng mã 6, bắn error
  pub fn web_on_parser_script(vm: &mut JsVm, node: i32)    // gọi khi ld_parse_one trả PARSE_SCRIPT
  pub fn web_run_parser_script(vm: &mut JsVm, node: i32)   // nest, ip, checkpoint, chạy
  pub fn web_run_ready_script(vm: &mut JsVm, node: i32)    // task EVK_SCRIPT
  pub fn web_the_end_step(vm: &mut JsVm)                   // task EVK_END
  fn ld_script_ready(ld: &DocLoad, node: i32) -> bool      // job DONE, hoặc inline/data:/module
  ```
  `web_on_parser_script(node)` theo `lod_script_kind`:
  - 3 (bỏ) → tăng mã 7 (scripts_skipped).
  - 5 (importmap) → chạy ngay.
  - 1 (defer classic), 4 (module) → thêm vào `defer`; defer classic có src thì `ld_job_add(dest 1)`.
  - 2 (async classic), 6 (async module) → thêm vào `async_set`; classic có src thì job, module thì đẩy `EVK_SCRIPT` ngay.
  - 0 có src http(s) → job; `blocking = node`.
  - 0 có src data: → `blocking = node`, coi như đã sẵn sàng (mã từ `lod_data_url_bytes`), đẩy `EVK_SCRIPT`.
  - 0 inline: `css_block > 0` → `blocking = node`; không thì `web_run_parser_script` ngay trong lát parse.
  `web_run_parser_script`: `nest += 1`; `tok_ip_push`; nếu `nest == 1` thì `ev_checkpoint` trước khi chạy; lưu current_script cũ, đặt mã 3 = node; chạy (job lỗi → `web_script_load_failed`; có text job → `web_execute_script_source(…, true)` rồi bắn `load`; inline → `web_execute_script`); trả current_script cũ; `tok_ip_pop`; `nest -= 1`; `nest == 0` → `ev_checkpoint`. Hạn chạy như `web_exec_traced`.
  `web_run_ready_script(node)`:
  - `node == blocking`: chưa sẵn sàng hoặc `css_block > 0` thì thôi (DONE sau sẽ đẩy lại). Sẵn sàng: `web_run_parser_script`, `blocking = -1`, tắt `pre_on`, đẩy `EVK_PARSE`.
  - trong `async_set`: chạy (không đụng ip, nên document.write bị bỏ qua, 2.15), xóa khỏi set; `end_stage == 3` thì đẩy `EVK_END`.
  - `inorder`: chạy lần lượt từ đầu danh sách khi phần tử đầu sẵn sàng.
  DONE của job script: lưu `jb_text`, `jb_status`; node là `blocking`, thuộc `async_set` hoặc đầu `inorder` → đẩy `EVK_SCRIPT`; thuộc `defer` và `end_stage == 1` → đẩy `EVK_END`.
  Script động (`web_on_inserted`, chỉ khi ev_mode): có src → job; node nằm trong `noforce` (đã đặt `async = false`) → `inorder`, không thì `async_set`. Inline động vẫn chạy ngay như cũ. Script động làm trễ `load` vì nằm trong `async_set`/`inorder`.
  Setter `async` (webdom, mã 197): true → thêm attr `async`; false → bỏ attr và thêm node vào `ld.noforce`. Vị trí bảng setter trong webdom chưa kiểm (tìm theo mã của thuộc tính có setter như `src`). `ponytail:` getter vẫn chỉ đọc attr; spec trả true cho script động chưa đặt `async`.
  `web_the_end_step` theo `end_stage`:
  - 0: ready_state = interactive, bắn `readystatechange` trên document (như `web_run_page` 5655-5756 đang bắn) → stage 1.
  - 1: đầu `defer` sẵn sàng và `css_block == 0` → chạy (module qua `web_execute_script`, classic qua `web_execute_script_source`), lấy ra, đẩy lại `EVK_END` (mỗi script một task). Chưa sẵn sàng → chờ. Rỗng → stage 2.
  - 2: bắn `DOMContentLoaded` (bubbles) trên document; mark "dcl" → stage 3, đẩy `EVK_END`.
  - 3: chờ `async_set`, `inorder` rỗng và `blockers == 0`. Rồi: ảnh nền CSS (đoạn 6008-6020) chạy đồng bộ như cũ (`ponytail:` ≤ 8 ảnh, chặn luồng renderer; nâng cấp: job ảnh có khóa URL, cách lưu ảnh nền chưa kiểm); `web_load_print_sheets` (5795); ready_state = complete + `readystatechange`; `web_fire(vm, -2, "load", false, false)` như `web_run_page`; mark "load" → stage 4.
- **Các bước:** 1. sửa `lod_script_kind` + test; 2. tách `web_execute_script_source`, `web_script_load_failed`, chạy test cũ; 3. `web_on_parser_script`, `web_run_parser_script`; 4. `web_run_ready_script`, xử lý DONE; 5. script động + setter; 6. the end; 7. test.
- **Tham chiếu:** `SV:…/servoparser/mod.rs:764-766` (checkpoint khi execution stack rỗng), `:768-775` (tăng nest, chạy, giảm), `:777-780` (có blocking thì dừng); `LBR:parser.rs:761-770`; `H5:…/tree_builder/rules.rs:1021-1025`.
- **Test** (`ferra test`, frame dựng tay, script dùng data: URL):
  - `lod_script_kind_inline_async_module`: `<script type=module async>` inline → 6.
  - `sched_order_basic`: blocking A, inline B, defer F, inline module G, async E, blocking C, inline D ghi readyState; listener readystatechange/DOMContentLoaded/load → dãy bỏ E là "A,B,C,D:loading,rsc:interactive,F,G,DCL:interactive,rsc:complete,load:complete"; E sau B, trước "rsc:complete".
  - `sched_css_blocks_inline`: link stylesheet có job chưa DONE → inline sau nó chưa chạy; đưa DONE style bằng tay → inline chạy, thấy style mới.
  - `sched_dynamic_async_false`: hai script động `async=false` E1, E2; đưa DONE của E2 trước → thứ tự chạy "E1,E2".
  - Test cũ của `web_run_page` qua (ev tắt).
- **Xong khi:** test qua; trang 1, 3, 4 ở 2.21 PASS.
- **Rủi ro:** tách `web_execute_script` làm đổi đường cũ → chạy toàn bộ test webhost sau bước 2. Module tải import đồng bộ lúc chạy (`ponytail:`; nâng cấp: job cho cả cây import).

#### 2.15 `document.write` tại insertion point
- **Phụ thuộc:** 2.14
- **Ước lượng:** 10 giờ
- **File:** `src/webdom.fer:3498-3530` (write/writeln); `src/tokenizer.fer` (`tok_write`, 2.9); `src/webhost.fer` (`web_doc_write`).
- **Thiết kế:**
  ```
  pub fn web_doc_write(vm: &mut JsVm, s: &str)   // nhánh ev_mode của write; writeln = s + "\n"
  pub const DOCWRITE_NEST_MAX: i32 = 20;
  ```
  Ev tắt: giữ code 3498-3530.
  Ev bật:
  1. `ld.tz.ip` rỗng (insertion point undefined: script async, timer, handler sau khi parse) → bỏ qua, ghi console "document.write bị bỏ qua: không có insertion point". `ponytail:` spec gọi `document.open()` (xóa trang); Chrome cũng bỏ qua với script async ngoài. Nâng cấp: làm `document.open` ở đợt sau.
  2. `ld.nest > DOCWRITE_NEST_MAX` → bỏ qua, console.
  3. `tok_write(&mut ld.tz, s)` (qua wrapper). Luật dời vị trí: ip đỉnh += len; ip khác trong ngăn xếp nếu ≥ at thì += len; `pos`, `scan_from`, `raw_start` chỉ dời nếu > at (để text vừa chèn được quét). Chuỗi chèn chuẩn hóa CR/NUL như `tok_feed`.
  4. `ld.blocking < 0` → parse lồng: lặp `ld_parse_one(…, stop_at_ip = true)` tới NEED_MORE. Gặp `PARSE_SCRIPT` → `web_on_parser_script` (inline chạy ngay, lồng qua `web_run_parser_script`); có `blocking >= 0` → dừng parse lồng, trả về cho script đang chạy. `ld.blocking >= 0` → chỉ chèn, không parse.
  5. Sau parse lồng: `web_scan_new`, `web_bump_mutation`.
  `open`/`close` (3531-3536): giữ no-op.
- **Các bước:** 1. luật dời vị trí trong `tok_write` + test 2.9; 2. `web_doc_write`; 3. nối nhánh ev_mode ở webdom; 4. test.
- **Tham chiếu:** `LBR:tokenizer.rs:577-580`, `:586-604`; `SV:…/servoparser/mod.rs:437-482` (write), `:407-431`.
- **Test** (`ferra test`, dòng chảy frame dựng tay):
  - `docwrite_position`: `<script>document.write('<p id=w1></p>')</script><span id=s1></span><script>document.title = document.getElementById('w1').nextElementSibling.id</script>` → "s1" (đường cũ chèn cuối parent nên khác).
  - `docwrite_split_tag`: `document.write('<p id=sp'); document.write('lit>x</p>')` → có `#split`.
  - `docwrite_nested_inline`: write `<script>L.push("inner")<\/script>` rồi `L.push("outer-end")` → "inner,outer-end".
  - `docwrite_external`: write `<script src="data:text/javascript,L.push('X')"><\/script>`, rồi `L.push('after-write')`; script sau `L.push('next')` → "after-write,X,next".
  - `docwrite_no_ip`: `setTimeout(()=>document.write('zzz'),0)` → body không có "zzz", console có cảnh báo.
- **Xong khi:** test qua; trang 2 ở 2.21 PASS.
- **Rủi ro:** quảng cáo kiểu cũ write lồng nhiều tầng → giới hạn 20 tầng. Script chèn qua write mà job lỗi → coi như script lỗi (bắn `error`), parser chạy tiếp.

#### 2.16 Stylesheet và ảnh qua job
- **Phụ thuộc:** 2.14
- **Ước lượng:** 8 giờ
- **File:** `src/webhost.fer`: nhánh `<link>`/`<img>` của `web_scan_new` (2.12), xử lý DONE dest 2/3 trong `web_page_on_frame`, nhánh link ev_mode trong `web_on_inserted` (5827-5861) thay cho `web_load_link_sheet` đồng bộ (5762-5794), giải ảnh `data:` trong `web_page_take_outbox`. `src/loader.fer`: `lod_pick_src` (366) và `lod_data_url_bytes` (320) đổi `pub`; `lod_sheet_candidate` (236) đổi `pub` nếu chưa.
- **Thiết kế:**
  `DocLoad` thêm `jb_blk: Vec<i32>` (1 = job này đang tính trong `css_block`) và `node_job: Vec<i32>` (node → idx job, -1; nới dài theo số node).
  ```
  fn web_link_job(vm: &mut JsVm, node: i32, parser_inserted: bool)
  fn web_img_job(vm: &mut JsVm, node: i32)
  fn web_page_on_style_done(page: &mut WebPage, idx: i32, status: i32, text: &str)
  fn web_page_on_image_done(page: &mut WebPage, idx: i32, status: i32, body: &Vec<u8>)
  fn web_page_scan_imgs(page: &mut WebPage)    // tìm <img> do script chèn
  ```
  Link: lọc như `lod_sheet_candidate` (236). Job dest 2, `blockers += 1`. Parser chèn → `css_block += 1`, `jb_blk = 1`. `ponytail:` mọi sheet do parser chèn vừa chặn script vừa chặn render; nâng cấp: tách "render-blocking" theo vị trí trong `<head>`.
  DONE style: status 200 → làm như webhost.fer:5779-5790: `web_host_push_i32(&mut vm.host, 1, node)`, `web_host_push_string(&mut vm.host, 2, text)`, `web_bump_mutation`; rồi đẩy `EVK_FIRE` "load". Lỗi → `EVK_FIRE` "error". Sau đó `blockers -= 1`; `jb_blk == 1` → `css_block -= 1`. `css_block == 0`: `blocking >= 0` → đẩy `EVK_SCRIPT`; `end_stage == 1` → đẩy `EVK_END`. `blockers == 0` và `end_stage == 3` → đẩy `EVK_END`. Sheet về theo thứ tự nào cũng được: cascade xếp theo vị trí `<link>` trong tài liệu (style.fer:3533-3542, 3590-3605).
  Img: `lod_pick_src(&src, &srcset)` → rỗng thì thôi; resolve theo base của trang; trang https + ảnh http → bỏ (như đường cũ); vượt `lod_image_cap(&client)` (75) → bỏ. `data:` → job dest 3 giữ ở state 0, không gửi worker; `web_page_take_outbox` giải tại chỗ bằng `lod_data_url_bytes` + `img_arena_decode(&mut page.images, node, &bytes)` (image.fer:87, như `web_page_load_images` 5972-6024 đang gọi). Còn lại → job dest 3, `blockers += 1`.
  DONE ảnh: status 200 và `img_arena_decode` thành công → `EVK_FIRE` "load", không thì "error"; `web_host_set_i32(…, 10, 0)` (lay_valid) để layout lại; `blockers -= 1`; kiểm `end_stage == 3` như trên.
  Ảnh do script chèn: mỗi lần `web_page_update_rendering` (2.18) thấy `web_page_mutations` (6271) đổi → `web_page_scan_imgs` quét mọi `<img>` có `node_job == -1`. `ponytail:` quét O(số node) mỗi khung có mutation; nâng cấp: hook chèn node trong webdom.
  Link do script chèn (`web_on_inserted`, ev_mode) → `web_link_job(vm, node, false)`.
- **Các bước:** 1. đổi `pub` ở loader; 2. link job + DONE style; 3. img job + DONE ảnh + `data:`; 4. link động; 5. quét ảnh do script chèn; 6. test.
- **Tham chiếu:** `webhost.fer:5779-5790`; `loader.fer:403-456` (`lod_image_one`, lọc ảnh hiện tại).
- **Test** (`ferra test`, frame dựng tay):
  - `css_job_applies`: `<link rel=stylesheet href=http://x/a.css onload="document.title='l'"><div id=t></div>` → outbox có job dest 2; đưa DONE "#t{display:none}" → `web_computed_style` (4962) của #t là none, title "l".
  - `img_job_decodes`: `<img src=http://x/a.png onload="document.title='ok'">` → job dest 3; đưa DONE với byte PNG 1×1 → title "ok".
  - `img_data_url_local`: `<img src="data:image/png;base64,…">` → không có job trong outbox, ảnh đã giải sau `web_page_take_outbox`.
  - `load_waits_blockers`: `load` chưa bắn khi job ảnh chưa DONE; bắn sau khi DONE.
- **Xong khi:** test qua; trang 4 ở 2.21 PASS; Wikipedia hiện đủ ảnh.
- **Rủi ro:** `@import` lồng làm job style lâu (`lod_fetch_css` tải tuần tự, sâu tối đa 3). Chấp nhận.

#### 2.17 Preload scanner
- **Phụ thuộc:** 2.14
- **Ước lượng:** 6 giờ
- **File:** `src/loader.fer`: `ld_pre_start`, `ld_pre_scan`, `ld_find_job`; gọi từ 2.14 (khi đặt `blocking`) và 2.12 (BODY khi `pre_on`).
- **Thiết kế:**
  ```
  pub fn ld_pre_start(ld: &mut DocLoad)             // ld.pre = tok_stream_new(); tok_feed(&mut ld.pre, &ld.tz.buf[ld.tz.pos..]); pre_on = true
  pub fn ld_pre_scan(ld: &mut DocLoad, base: &str)  // tok_next(&mut ld.pre, false) tới NEED_MORE, tạo job đầu cơ
  pub fn ld_find_job(ld: &DocLoad, url: &str, dest: i32) -> i32   // idx hoặc -1
  ```
  `ld_pre_scan` chỉ xem start tag:
  - `script` có `src`, không phải module, không `nomodule` → job dest 1, node -1.
  - `link rel=stylesheet` (không `alternate`), `link rel=preload as=script|style` → job dest 1/2, node -1. Không tăng `css_block`.
  - `base href` đầu tiên → base cho các URL sau.
  - Trong `template` (đếm độ sâu) → bỏ. `noscript` → bỏ nội dung.
  - `img` → bỏ (`ponytail:` chưa preload ảnh; nâng cấp: job dest 3 node -1, ưu tiên thấp).
  `ld_job_add` (2.7) gọi `ld_find_job` trước: thấy job node -1 cùng URL và dest → gán node, dùng lại (kể cả đã DONE).
  Script chặn chạy xong (2.14) → `pre_on = false`. Lần chặn sau quét lại từ `tz.pos`; trùng URL được `ld_find_job` lọc.
  `document.write` không làm hỏng gì: job đầu cơ thừa chỉ tốn một lần tải.
- **Các bước:** 1. `ld_find_job` + sửa `ld_job_add`; 2. `ld_pre_start`, `ld_pre_scan`; 3. nối 2.12/2.14; 4. test.
- **Tham chiếu:** `LBR:preload_scanner.rs:101, 115, 167-202` (start tag: base 196, script 198, link 200, img 202), `:209`, `:218-228`, `:238`, `:256`, `:371-413`, `:433`; `SV:…/servoparser/mod.rs:623-642` (`push_bytes_input_chunk` + prefetch).
- **Test:** `pre_scan_finds`: `<script src=http://x/a.js></script><link rel=stylesheet href=b.css><script src=c.js></script><template><script src=t.js></script></template><base href=http://y/><script src=d.js></script><img src=i.png>`, chưa có DONE của a.js → outbox có a.js, b.css, c.js, `http://y/d.js`; không có t.js, i.png. Đưa DONE a.js → parser tới c.js không tạo job mới.
- **Xong khi:** test qua; trang 1 ở 2.21: log slowserver có dòng `GET /js?ms=0&log=C` và `GET /js?ms=0&log=F` với `at` < `at` của `GET /js?ms=300&log=A` + 300 (A còn đang chờ).
- **Rủi ro:** base đầu cơ khác base thật (có `<base>` do script chèn) → job thừa. Chấp nhận.

#### 2.18 Update the rendering, rAF, vòng renderer
- **Phụ thuộc:** 2.11 (phần frame mạng của vòng nối khi 2.12 xong)
- **Ước lượng:** 8 giờ
- **File:** `src/webhost.fer`: `WebPage` (5865-5885) thêm `fr_last: f64`, `fr_cost: f64`, `fr_mut: i32` (sửa mọi literal `WebPage {`); hàm mới bên dưới; rAF (4751-4782) giữ cách đăng ký (timer kind 3). `shell-windows/src/renderer.fer` (đợt 1, chưa kiểm): vòng chính. `shell-windows/src/win32.fer`: `win_time_period_1` (2.1 điểm 2).
- **Thiết kế:**
  ```
  pub const FRAME_MS: f64 = 16.667;
  pub fn web_page_render_due(page: &WebPage, now: f64) -> bool
  pub fn web_page_update_rendering(page: &mut WebPage, now: f64)
  ```
  `web_page_render_due` đúng khi đủ cả 3:
  1. `now - fr_last >= FRAME_MS`. Đang tải (ev bật, chưa `parse_done`): `>= max(FRAME_MS, 4 * fr_cost)`. `ponytail:` layout lại toàn trang mỗi khung tới đợt 3, nên giãn khung khi đang tải.
  2. Có việc: `web_page_mutations` (6271) khác `fr_mut`, hoặc lay_valid == 0, hoặc còn rAF chờ, hoặc scroll đổi (state đợt 1).
  3. Ev bật: `css_block == 0` và (doc đã có body hoặc `parse_done`).
  `web_page_update_rendering`: lấy ảnh chụp các slot rAF đang chờ (theo thứ tự đăng ký), đặt tm_active = 0 trước khi gọi (rAF gọi trong callback sang khung sau); `ts = now - start_ms` dùng chung cho cả khung; mỗi callback `web_run_timer(vm, slot, ts)` rồi `ev_checkpoint`. Sau đó `web_page_scan_imgs` nếu mutation đổi (2.16). Style/layout/paint do shell gọi `web_page_render_parts` (6172-6191) như cũ.
  Vòng renderer (thay vòng REWRITE.md:498-502):
  ```
  timeBeginPeriod(1)                                  // đầu renderer_main
  loop {
    1. Đọc hết IPC từ host. Ping(n) → Pong(n) ngay. Navigate/Stop như 2.12; input như đợt 1.
    2. try_recv ≤ RN_NET_FRAMES_PER_TURN frame mạng (2.12).
    3. web_page_take_outbox → gửi worker (2.7).
    4. now = web_now_ms(); render_due → update_rendering → render_parts → trình bày (2.19) → FramePresented(107); fr_last = now, fr_cost = thời gian render, fr_mut = mutations.
    5. ev_turn(&mut page.vm, max(now + 1, min(now + 8, fr_last + FRAME_MS)))
    6. web_page_take_marks → mỗi phần tử `println!("ferbrowser[r{}]: mark {} nav={}", rid, m, nav)` (quy ước 9); có phần tử bắt đầu bằng "load " → LoadFinished(108); jar đổi → CookiesChanged(113).
    7. Không có IPC, frame, khung, task tới hạn → Sleep(1).
  }
  ```
  Không có `timeBeginPeriod(1)`, `Sleep(1)` của Windows ngủ ~15.6 ms (đo khi lập kế hoạch: `std::thread::sleep(1)` × 200 = 3112 ms), làm hỏng cổng setTimeout < 5 ms.
- **Các bước:** 1. field `WebPage`; 2. `web_page_render_due`; 3. `web_page_update_rendering`; 4. vòng renderer; 5. `timeBeginPeriod`; 6. test.
- **Tham chiếu:** `LB:…/EventLoop.cpp:1036-1037` (`update_the_rendering`); REWRITE.md:498-502.
- **Test:** `raf_same_ts_next_frame` (`ferra test`): script đăng ký rAF a, b; a đăng ký c. `web_page_update_rendering(now=100)` → a, b cùng ts, c chưa chạy; `(now=117)` → c chạy, ts khác. `render_due_rules`: không mutation, không rAF → false; có mutation sau 16.7 ms → true; `css_block > 0` → false. Tay: trang 5 ở 2.21.
- **Xong khi:** test qua; renderer rảnh dùng < 2% CPU (Task Manager); trang 5 PASS phần rAF.
- **Rủi ro:** `timeBeginPeriod(1)` tốn pin. Chấp nhận cho renderer đang hiện; tab ẩn để đợt sau.

#### 2.19 First paint không chờ load, mốc đo, FCP
- **Phụ thuộc:** 2.18, 2.12
- **Ước lượng:** 5 giờ
- **File:** `src/paint.fer` (sau `pai_new_list`, 37); `src/webhost.fer` (`web_page_frame_done`); `shell-windows/src/renderer.fer` (đợt 1, chưa kiểm); chỗ host in mốc (đợt 0 đặt ở `main.fer`, bảng mốc của plan-dot01 0.1; đợt 1 có thể đã dời, chưa kiểm).
- **Thiết kế:**
  Không thêm IPC. Renderer in mốc thẳng ra stdout theo quy ước 9 (plan-dot01 R4, R5; stdout chung với host theo K13). `nav=` là `nav_id` của Navigate (3). Host phải in `nav-start` với cùng số đó, vì `fb-measure.ps1` ghép mốc theo `nav=` (plan-dot01 0.4). Đợt 1 đánh số khác thì sửa ở đợt 1 (chưa kiểm).
  Mốc renderer in: `resp-first-byte`, `nav-commit` (2.12), `first-paint`, `first-contentful-paint` (ở đây), `dcl`, `load` (2.14). Host của đợt 0 cũng in `nav-commit`, `first-paint`, `first-contentful-paint`, `load`. Tab đi đường ev_mode thì host thôi in 4 mốc đó, để mỗi mốc chỉ in một chỗ. Host vẫn in `nav-start`, `stall`, `input-frame`.
  ```
  pub fn pai_is_contentful(dl: &DisplayList) -> bool   // có kind 1 (text) hoặc kind 2 (placeholder ảnh), paint.fer:20
  pub fn web_page_frame_done(page: &mut WebPage, contentful: bool) -> bool   // trả false = đang giữ, không trình bày
  ```
  Luật contentful giống `sh_has_content` của đợt 0 (plan-dot01 0.1), để số đo so được với baseline.
  Paint holding: chưa trình bày lần nào cho nav này, khung chưa contentful và `now - t_commit < 500` → bỏ bước raster/present, host vẫn giữ khung trang cũ. Trình bày lần đầu → mốc `first-paint`. Lần đầu contentful → `first-contentful-paint`. Không có điều kiện nào chờ `load`.
  `ponytail:` FCP tính text và ảnh (cả placeholder), chưa tính canvas/SVG/ảnh nền, chưa xét viewport. Nâng cấp: lọc theo viewport như ponytail của plan-dot01 0.1.
- **Các bước:** 1. `pai_is_contentful` + test; 2. `web_page_frame_done` ghi mốc vào `ld.marks`; 3. renderer in mốc (bước 6 ở vòng 2.18); 4. tìm chỗ host in mốc (`grep -n "mark" shell-windows/src/*.fer`), tắt 4 mốc trên khi tab dùng ev_mode.
- **Tham chiếu:** `CR:…/document_loader.cc:3469-3483` (paint holding 500 ms); `SV:…/window.rs:246-248` (`INITIAL_REFLOW_DELAY` 200 ms: chỉ là trễ reflow đầu, không phải trần first paint).
- **Test:** `pai_contentful_rules`: list chỉ có rect → false; thêm text "a" → true; chỉ có kind 2 → true. Tay: `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir shell-windows\target -Url "http://127.0.0.1:18765/slowbody.html?ms=3000" -Runs 1` (cổng 211).
- **Xong khi:** test qua. `run.log` của Wikipedia có `nav-start` (host) và đủ 6 mốc renderer, cùng `nav=`, mỗi tên đúng 1 lần. `at` không giảm theo chuỗi `nav-start, resp-first-byte, nav-commit, first-paint, first-contentful-paint` và `nav-commit, dcl, load`. Cổng 211 đạt.
- **Rủi ro:** nếu đợt 1 vẽ thẳng vào framebuffer chia sẻ (như `SH_FB_ADDR`, main.fer:3059), "giữ khung" phải bỏ cả bước vẽ chứ không chỉ bỏ FramePresented. Khi đó: đang giữ thì chỉ dựng DisplayList, chưa raster.

#### 2.20 Ping 5 s và UI "Trang không phản hồi"
- **Phụ thuộc:** không (cần IPC của đợt 1)
- **Ước lượng:** 8 giờ
- **File:** `shell-windows/src/host.fer` và file chrome của đợt 1 (chưa kiểm): ping, field `Tab`, overlay. `renderer.fer`: trả Pong ở bước 1 của vòng (2.18). Mẫu vẽ/hit: `sh_draw_find` (main.fer:3625), `sh_find_hit` (main.fer:3543). Hit id 90, 91 đang trống.
- **Thiết kế:**
  ```
  const PING_INTERVAL_MS: i32 = 1000;
  const HUNG_AFTER_MS: i32 = 5000;
  const HUNG_WAIT_MS: i32 = 5000;
  // Tab thêm: ping_n: i32, pong_n: i32, ping_sent_ms: f64, hung: bool, hung_wait_until: f64
  ```
  Mỗi vòng host, với tab có renderer sống:
  - `pong_n == ping_n` và đã quá 1000 ms từ `ping_sent_ms` → `ping_n += 1`, gửi IPC 9 Ping(ping_n), `ping_sent_ms = now`.
  - `pong_n < ping_n`, quá 5000 ms, `now >= hung_wait_until`, chưa `hung` → `hung = true`, in mốc `hung` (quy ước 9, `nav=` của tab), vẽ lại.
  - Pong(n) (115) → `pong_n = n`; đang `hung` thì tắt, in mốc `unhung`, vẽ lại.
  Overlay (chỉ tab đang hiện): làm mờ vùng nội dung; hộp giữa có "Trang không phản hồi", dòng "Trang này đang bận. Bạn có thể chờ hoặc đóng trang.", nút "Chờ" (hit 90) và "Đóng" (hit 91). Đang hiện overlay thì không chuyển input vào renderer.
  "Chờ" → `hung = false`, `hung_wait_until = now + 5000`. "Đóng" → `TerminateProcess` renderer → luồng crash của đợt 1.
  Nếu đợt 1 dùng chung một renderer cho nhiều tab: chuyển 5 field sang `RendererProc`, overlay hiện ở mọi tab của nó.
- **Các bước:** 1. field + ping/pong; 2. overlay vẽ + hit; 3. Chờ/Đóng; 4. thử tay.
- **Tham chiếu:** `LB:…/ProcessResponsiveness.h:17-21`, `:27` (Ladybird đợi 30 s; ta dùng 5 s theo REWRITE.md:209), `LB:…/ProcessResponsiveness.cpp:59-62`, `:77-92`.
- **Test** (tay, trang tạo ở 2.21, mở qua slowserver):
  - `hang.html`: body không có phần tử hiện, chỉ `<script>var s = 'x'; for (var i = 0; i < 20; i++) s = s + s; var n = 0; for (;;) { n += s.indexOf('y'); }</script>` → overlay hiện sau 5–7 s. "Chờ" → ẩn, ≥ 5 s sau hiện lại. "Đóng" → tab chuyển sang trạng thái crash của đợt 1.
    Vì sao trang này: body rỗng nên là trang vỏ script (`web_body_is_script_shell`, webhost.fer:5556-5579), hạn 60 s (`web_run_page`, webhost.fer:5668-5669; ev_mode giữ hạn này, 2.11). Mỗi vòng quét chuỗi 1 MiB trong code native nên tốn ít step; giới hạn 200000000 step (jsinterp.fer:23; đặt lại ở webhost.fer:5601, 5753) không tới trước 60 s. Không dùng `longscript.html` của đợt 0: trang có chữ nên hạn chỉ 5 s, trùng ngưỡng treo 5 s, kết quả chập chờn.
  - `busy3s.html`: `<p>x</p><script>var s = 'x'; for (var i = 0; i < 20; i++) s = s + s; var t = Date.now(); while (Date.now() - t < 3000) { s.indexOf('y'); } document.title = 'busy3s';</script>` → không hiện overlay; title cuối là `busy3s` (đặt sau vòng lặp) chứng tỏ script chạy hết, không bị cắt.
- **Xong khi:** hai kịch bản trên đúng. `run.log` của `hang.html` có `mark hung` với `at` − `at` của `nav-start` trong 5000–8000; của `busy3s.html` không có `mark hung`.
- **Rủi ro:** host bận vẽ làm trễ ping → báo treo nhầm. Đo bằng giờ gửi thật, không bằng số vòng.

#### 2.21 Mở rộng slowserver, 5 trang script-order, đo cổng
- **Phụ thuộc:** tất cả. Phần server và trang chỉ cần `slowserver` của đợt 0 nên làm sớm được.
- **Ước lượng:** 10 giờ
- **File:** sửa `tests/pages/slowserver.fer` (plan-dot01 0.3 tạo; file chưa có nên tên hàm dưới đây là đề xuất, theo code thật khi đó). Sửa `shell-windows/scripts/fb-measure.ps1` (plan-dot01 0.4 tạo). Tạo `tests/pages/script-order-basic.html`, `script-order-write.html`, `script-order-dynamic.html`, `script-order-css.html`, `script-order-eventloop.html`, `hang.html`, `busy3s.html`. Ghi số đo vào `tests/pages/README.md` (đợt 0 tạo).
- **Thiết kế:**
  Không viết server mới. Thêm vào `slowserver` (cổng 18765, một luồng mỗi kết nối nên request chậm không chặn request khác):
  - `fn sv_unescape(s: &str) -> String`: `%XX` → byte, `+` → dấu cách.
  - `fn sv_param(query: &str, key: &str) -> String`: giá trị đã unescape, không có thì `""`.
  - Hàm ghi header nhận thêm Content-Type (đợt 0 cố định `text/html; charset=utf-8`).
  - Route mới, đặt trước nhánh 404:
    - `/js?ms=N&log=X[&body=JS]` → ngủ N ms (kẹp 0..60000 như `/slowbody.html`), `text/javascript; charset=utf-8`, thân = `body` nếu có, không thì `log('X')`.
    - `/css?ms=N&body=CSS` → ngủ N ms, `text/css; charset=utf-8`, thân = `body`.
  - Dòng log in cả query: `slowserver: at=<unix ms> GET /js?ms=300&log=A cookie=[]`. 2.17 dùng `at` này.
  Dùng lại route của đợt 0: `/<tên>.html` (tên trang mới đều hợp `[a-z0-9-]`), `/slowbody.html?ms=N`, `/wiki-slow?ms=N`.
  `ponytail:` không có route gzip cục bộ. Gzip luồng đã có test đơn vị (2.4, 2.5) và chạy thật qua Wikipedia. Thêm route `gz=1` khi cần tái hiện lỗi gzip cục bộ.
  `fb-measure.ps1`: thêm cột `fcp_fb = first-contentful-paint − resp-first-byte` (cùng `nav=`) vào dòng `RUN`, và `fcp_fb_med` vào dòng `SUMMARY`. Cổng :212 cần cột này.
  Đọc title bằng `drive-bg.ps1 … -Steps "wait:<ms>;dump:<n>"`: dòng `dumped <n> title=[…]` (plan-dot01 0.2; đợt 1 phải giữ bước `dump:`, chưa kiểm). Không thêm log title ở host.
  Mỗi trang: `L = []`, `log(s)`; kiểm xong đặt `document.title = 'PASS <tên>'` hoặc `'FAIL: ' + L.join(',')`.

  | Trang | Nội dung | Kỳ vọng |
  |---|---|---|
  | `script-order-basic.html` | Head: listener `readystatechange`/`DOMContentLoaded`/`load`; A `<script src="/js?ms=300&log=A">`; B inline; F `defer src="/js?ms=0&log=F"`; G inline `type=module`; E `async src="/js?ms=800&log=E"`; C `src="/js?ms=0&log=C"`. Body: D inline `log('D:'+document.readyState)` | Bỏ E: `A,B,C,D:loading,rsc:interactive,F,G,DCL:interactive,rsc:complete,load:complete`. E sau C, trước `rsc:complete` |
  | `script-order-write.html` | (1) write `<p id=w1></p>`, sau đó `<span id=s1>`, kiểm `w1.nextElementSibling.id == 's1'`; (2) write `<script src="/js?ms=200&log=X"><\/script>` rồi `log('after-write')`, script sau `log('next')`; (3) write `<script>log("inner")<\/script>` rồi `log('outer-end')`; (4) write `<p id=sp` rồi `lit>x</p>`, kiểm `#split`; (5) `async src="/js?ms=50&body=…"` gọi write rồi log có/không thấy phần tử | `W1ok,after-write,X,next,inner,outer-end,split-ok`; `aw-ignored` ở bất kỳ đâu trước `load` |
  | `script-order-dynamic.html` | D1 `/js?ms=300&log=D1`, D2 `/js?ms=0&log=D2` chèn động; E1 (300 ms), E2 (0 ms) chèn động với `async = false`; S5 động có `onload` log `s5-onload`, thân `log('S5')`; I: script inline động, sau `appendChild` gọi `log('after-I')` | D2 trước D1; E1 trước E2; `S5,s5-onload` liền nhau; `I,after-I` liền nhau; tất cả trước `load` |
  | `script-order-css.html` | Head: `<link rel=stylesheet href="/css?ms=500&body=%23t{display:none}">`. Body: `<div id=t>t</div>`, inline kiểm `getComputedStyle(t).display` | `css-ok` (= `none`) |
  | `script-order-eventloop.html` | (1) `setTimeout(T,0)`, `Promise.then(P)`, `queueMicrotask(Q)`, `log('S')`; (2) chuỗi 10 `setTimeout(f,0)` lồng, đo khoảng cách bằng `performance.now()`; (3) đếm rAF trong 1 s sau `load`; (4) hai rAF đăng ký cùng khung; (5) rAF đăng ký trong callback rAF; (6) `setInterval` 100 ms trong 1 s | (1) `S,P,Q,T`; (2) trung vị 6 khoảng đầu < 5 ms, khoảng 7–10 đều ≥ 3.9 ms; (3) 55–61; (4) cùng timestamp; (5) timestamp lớn hơn; (6) 9–11 lần |

- **Các bước:** 1. `sv_unescape`, `sv_param`, route `/js`, `/css`, log có query; build lại `slowserver.exe`; 2. 5 trang; 3. `hang.html`, `busy3s.html` (nội dung ở 2.20); 4. cột `fcp_fb` trong `fb-measure.ps1`; 5. chạy cổng (mục dưới), ghi số đo vào `tests/pages/README.md` và mô tả PR.
- **Tham chiếu:** REWRITE.md:148 (mốc, máy đo, `tests/pages/`), `:210-215` (cổng); plan-dot01 0.3 (route, log), 0.4 (`fb-measure.ps1`).
- **Test:** `curl.exe -s "http://127.0.0.1:18765/css?ms=0&body=%23t%7Bdisplay:none%7D"` in `#t{display:none}`. `curl.exe -s -o NUL -w "%{time_total}" "http://127.0.0.1:18765/js?ms=300&log=A"` từ 0.3 tới 0.4 s. Với trang: thử trên Chrome trước, qua cùng slowserver; 5 trang phải PASS trên Chrome (kiểm kỳ vọng đúng spec), rồi mới chạy trên FerBrowser.
- **Xong khi:** đủ cổng ở mục dưới.
- **Rủi ro:** đo thời gian bị nhiễu → mỗi phép đo chạy 5 lần lấy trung vị.

### Thứ tự làm và đường găng
Tổng: **167 giờ** (1 người).

| Task | Giờ | Phụ thuộc |
|---|---|---|
| 2.1 | 2 | — |
| 2.2 | 4 | — |
| 2.3 | 5 | — |
| 2.4 | 10 | — |
| 2.5 | 8 | 2.2, 2.3, 2.4 |
| 2.6 | 6 | 2.5 |
| 2.7 | 10 | 2.1, 2.2, 2.5 |
| 2.8 | 4 | — |
| 2.9 | 16 | — |
| 2.10 | 6 | 2.9 |
| 2.11 | 12 | — |
| 2.12 | 12 | 2.2, 2.8, 2.10, 2.11 (+2.7 cho bước nối shell) |
| 2.13 | 3 | 2.12 |
| 2.14 | 14 | 2.12 |
| 2.15 | 10 | 2.14 |
| 2.16 | 8 | 2.14 |
| 2.17 | 6 | 2.14 |
| 2.18 | 8 | 2.11 |
| 2.19 | 5 | 2.18, 2.12 |
| 2.20 | 8 | — (đợt 1) |
| 2.21 | 10 | tất cả (bước 1–4 chỉ cần slowserver của đợt 0) |

Đường găng: 2.9 → 2.10 → 2.12 → 2.14 → 2.15 → 2.21 = 16 + 6 + 12 + 14 + 10 + 10 = **68 giờ**. Nhánh mạng 2.4 → 2.5 → 2.7 (28 giờ) phải xong trước bước nối shell của 2.12. Theo hai làn dưới, 2.7 xong ở giờ 43; bước nối shell là bước 7 của 2.12, rơi vào giờ 43–46.

Hai người, hai làn:
- **Làn A (parser, DOM, script):** 2.9 (0–16), 2.10 (16–22), 2.11 (22–34), 2.12 (34–46), 2.13 (46–49), 2.14 (49–63), 2.15 (63–73), 2.17 (73–79).
- **Làn B (mạng, shell):** 2.1 (0–2), 2.2 (2–6), 2.8 (6–10), 2.3 (10–15), 2.4 (15–25), 2.5 (25–33), 2.7 (33–43), 2.6 (43–49), 2.18 (49–57), 2.20 (57–65), 2.19 (65–70), 2.16 (70–78).
- Cuối: 2.21 (79–89). Bước 1–4 của 2.21 (route slowserver, trang, `fb-measure`) không chờ ai, làn nào rảnh trước thì làm sớm.
- Lịch ≈ **89 giờ** với 2 người.

### Cổng của đợt

| Cổng (REWRITE.md) | Cách đo | Ngưỡng |
|---|---|---|
| :211 trang body chậm hiện phần đầu trước khi tải xong | Chạy `tests\pages\slowserver.exe` (đợt 0). `powershell -File shell-windows\scripts\fb-measure.ps1 -Dir shell-windows\target -Url "http://127.0.0.1:18765/slowbody.html?ms=3000" -Runs 5`. Bản build thường (plan-dot01 K1: ferra không có cờ release) | dòng `SUMMARY`: `fcp_med` < 1000 ms và `load_med` ≥ 2700 ms (body về 10 phần trong 3000 ms). Tức có chữ trên màn hình khi body còn đang về |
| :212 Wikipedia FCP ≤ 800 ms tính từ byte đầu | Máy NITRO V15. `fb-measure.ps1 … -Url "https://en.wikipedia.org/wiki/Web_browser" -Runs 5 -Seconds 60` (mỗi run một tiến trình mới) | `fcp_fb_med` ≤ 800 ms (cột thêm ở 2.21). Thêm bản cục bộ ổn định: `-Url "http://127.0.0.1:18765/wiki-slow?ms=2000"`, cùng ngưỡng |
| :213 setTimeout(0) < 5 ms, rAF 55–61/s | `powershell -File shell-windows\scripts\drive-bg.ps1 -Work <tmp> -Exe shell-windows\target -Url "--scale=100 http://127.0.0.1:18765/script-order-eventloop.html" -Steps "wait:6000;dump:t"`, 5 lần | cả 5 lần in `dumped t title=[PASS script-order-eventloop]` (trang tự kiểm các ngưỡng, 2.21) |
| :214 script-order*.html | như trên cho từng trang trong 5 trang của 2.21 | đủ 5 dòng `dumped t title=[PASS <tên>]`; cả 5 trang cũng PASS trên Chrome qua cùng slowserver |
| :215 YouTube masthead ≤ 3 s | `fb-measure.ps1 … -Url "https://www.youtube.com/" -Runs 3`; thêm 1 lần `drive-bg.ps1 … -Url "--scale=100 https://www.youtube.com/" -Steps "wait:3000;dump:yt"` (đếm từ lúc mở tiến trình nên khắt hơn) | `fcp_med` ≤ 3000 ms; ảnh của bước `dump:yt` có logo và ô tìm kiếm (xem bằng mắt) |
| Thêm: không hồi quy | `ferra test` ở gốc repo, ở `shell-windows/` và ở `ferra-lang/gzip/` (chạy được trên Windows, plan-dot01 K4); `ferra check` + `shell-windows/build.sh`; chạy `scripts/feros-amalgamate.py` rồi build FerOS (cần Python, máy lập kế hoạch chưa có; lệnh build FerOS chưa kiểm); `scripts/corpus.sh` theo `docs/CORPUS.md` (cách chạy chưa kiểm) | test xanh; build được; corpus không trang nào tệ hơn `aade22d` |
| Thêm: trang treo | `drive-bg.ps1 … -Url "--scale=100 http://127.0.0.1:18765/hang.html" -Steps "wait:9000;dump:h"`; `busy3s.html` với `-Steps "wait:8000;dump:b"` | hang: `run.log` có `mark hung`, `at` − `at` của `nav-start` trong 5000–8000 ms; ảnh `dump:h` có overlay. busy3s: không có `mark hung`; `dumped b title=[busy3s]` |

### Rủi ro lớn và điều kiện dừng
- **Lỗi codegen place lồng** gặp ở chỗ mới. Theo quy ước 1; gặp lỗi mới thì tách hàm và thêm test hồi quy.
- **Layout lại toàn trang mỗi khung** khi đang tải (layout tăng dần là đợt 3). Trang lớn có thể 50–100 ms/khung. Đã giãn khung theo chi phí (2.18). Khung đầu nhỏ nên FCP vẫn đạt.
- **TLS nhiều luồng** chưa kiểm (2.1 điểm 1). Luồng `async`, kênh `Vec<u8>`, `try_recv`, 5 worker thì đã chạy thử trên máy này. Lùi: 1 worker mạng.
- **Bộ nhớ:** 5 worker × trần body 32 MiB, `GzStream` giữ cả byte nén và byte giải. Tệ nhất vài trăm MiB. Chấp nhận, ghi `ponytail:`.
- **document.write nặng** (quảng cáo cũ). Giới hạn 20 tầng; write ngoài insertion point bị bỏ.

Điều kiện dừng (báo người giao, lập lại kế hoạch):
1. Spike 2.1: TLS không chạy trong luồng worker, kể cả khi chỉ có 1 worker. Khi đó mạng phải ở lại luồng renderer, mất streaming khi đang chạy script.
2. Tokenizer streaming (2.9) phá test cũ/corpus mà không sửa được, hoặc vượt 24 giờ (+50%). Phương án thay: mỗi chunk tokenize lại từ ranh giới thẻ an toàn cuối cùng (O(n²) nhưng ít code).
3. Sau 2.21, một cổng thời gian trượt quá 2 lần ngưỡng. Khi đó đưa layout tăng dần của đợt 3 lên trước.

### Sửa REWRITE.md

| Dòng | Sai/thiếu | Sửa thành |
|---|---|---|
| 40, 117 | `webhost.fer:3820…` / "tách từ `webhost.fer:3820-3905`" cắt giữa `web_pump` | Vùng tách là `webhost.fer:3822-4050`: kind 3822-3825, `web_schedule` 3827-3850, `web_clear_timer` 3852, `web_timer_args` 3867, `web_drain_microtasks` 3883, `web_pump` 3905-4048, `web_pending_timers` 4050 |
| 117 | `EventLoop.cpp:280,1038` | `EventLoop.cpp:277-279` (`run_one_turn`), `:1036-1037` (`update_the_rendering`) |
| 118 | "thêm API `*_feed`/`*_finish`" | Tên cụ thể: `tok_feed`/`tok_close`/`tok_next`/`tok_write`, `html_process_token`/`html_finish` |
| 137 | "Đợt 1 không cần luồng mới. Từ đợt 3, tuần tự hóa thành `Vec<u8>`…" | Đợt 2 đã cần luồng: 5 worker mạng trong renderer, frame `Vec<u8>` qua mpsc (2.2, 2.7). Codec nằm ở `src/bytes.fer` để lõi và `ipc.fer` dùng chung. Thêm vào cột "Hiện trạng Ferra" (đã thử với ferra 4.11.0): `async fn` nhiều tham số chạy được; `Vec<Sender<T>>` không biên dịch, nên nhiều kênh dùng field có tên (`wk_tx0`…`wk_tx4`, như `h2_slot0..3` ở `net.fer:1006-1009`); không có hàm `drop` |
| 148 | Danh sách mốc thiếu; đo bằng `sh_log_t`; "bản release" | Thêm `resp-first-byte`, `dcl`. Định dạng mốc theo plan-dot01 R4, R5: `ferbrowser: mark <tên> at=<unix ms> nav=<n>`, renderer `ferbrowser[r<rid>]: mark …`. Renderer tự in mốc của nó (stdout chung, plan-dot01 K13), không cần IPC. Ferra không có cờ release (plan-dot01 K1): đo bằng bản build thường |
| 177 | Hiện trạng thiếu | Thêm: inline module có `async` bị xếp 4 thay vì 6 (`loader.fer:459-490`); `readystatechange` "interactive" bắn sau defer (`webhost.fer:5655-5756`) |
| 178 | "Chưa có `document.write`." | Đã có ở `webdom.fer:3498-3530`, chèn vào cuối parent của `current_script` (hoặc body/html) qua `web_parse_fragment`; `open`/`close` no-op 3531-3536. Đợt 2 viết lại theo insertion point |
| 189 | `:438-482`, `:407-430` | `:437-482`, `:407-431` |
| 190 | `:633-644` | `:633-642`, nằm trong `push_bytes_input_chunk` 623-642 |
| 195 | `LBR:html/parser.rs:1257,1265`, `:1645-1700` không có | File thật `Libraries/LibWeb/HTML/Parser/Rust/src/parser.rs`: 403-412, 690 (`run`), 761-770, 5851-5864 (`RunResult`), 5988-6011 |
| 196 | `LBR:incremental_document_parser.rs:343-359`, `:91-94`, `:405-470` không có; "6 lát 10 ms … 500 ms, 16 KiB" không kiểm được | Dùng `LB:Libraries/LibWeb/HTML/Parser/IncrementalDocumentParser.cpp:52-67` (nhận chunk), `:69-74` (task `Networking`). Lát parse 8 ms (`PARSE_SLICE_MS`), tham chiếu `EventLoop.cpp:1737-1743` |
| 200, 204 | `tok_feed(t, chunk) -> TokResult` NeedMore/Script(node)/Done; `tok_feed` chuỗi rỗng = hết | Tokenizer không biết node. `tok_feed` chỉ nối input; `tok_next(t, stop_at_ip) -> i32` trả chỉ số token hoặc `TOK_NEED_MORE`/`TOK_EOF`; "Script" do tree builder trả (`PARSE_SCRIPT`, như `H5:…/rules.rs:1021-1025`); hết input gọi `tok_close` |
| 201 | `Vec<u8>` + offset, cắt khi > 64 KiB | `buf: String` + byte offset (dùng lại các hàm quét `&str` và `ent_decode`); `tok_rebase` khi `pos` > 65536 và không có insertion point |
| 203 | `html_process_token(doc, p, tok)` | `html_process_token(doc, p, toks, i)`: token nằm trong các Vec song song của `Tokens` (tokenizer.fer:16-25) |
| 206 | Số lát lấy từ Ladybird không kiểm được | 8 ms, kiểm giờ mỗi 64 token (2.13) |
| 207 | Preload cả `img`, `:633-644` | Ảnh hoãn (`ponytail:`); dòng đúng là 633-642 |
| 208 | "Paint đầu tiên không chờ load (tối đa 200 ms như Servo)" | 200 ms của Servo là `INITIAL_REFLOW_DELAY` (`window.rs:246-248`), không phải trần first paint. Kế hoạch: vẽ khi tới khung (16.7 ms; khi đang tải giãn theo chi phí) + paint holding 500 ms (`CR:document_loader.cc:3469-3483`) |
| 372 | "Ferra chỉ cho `Vec` một slot mỗi phần tử" | Đúng, và cụ thể hơn: `Vec<Sender<T>>` cũng không được (lỗi codegen, đã thử). Danh sách handle dùng field có tên |
| 498-502 | Vòng renderer chỉ có render + cookie + `Sleep(1)` | Vòng như 2.18: IPC (Ping trả ngay) → frame mạng → outbox → render khi tới khung → `ev_turn` → marks. `Sleep(1)` cần `timeBeginPeriod(1)` ở đầu renderer, không thì ngủ ~15.6 ms và hỏng cổng setTimeout |
| Mục Đợt 2 (171-215) | Thiếu hiện trạng | Thêm: `net.fer` chưa streaming (1321-1360, 1362; `net_response_complete` O(n²) 431-455); gzip là gói anh em `ferra-lang/gzip`, cần API luồng; FerOS cần stub kênh và thêm `eventloop` vào `MODS` (`feros-amalgamate.py:53`); script/CSS động tải đồng bộ (`webhost.fer:5827-5861`, `5762-5794`); base từ `<base>` chỉ tính lúc `web_install` (1360-1373); stylesheet phải chặn script; rAF là timer kind 3 (4751-4782); `web_now_ms` 1 ms (883-885); thiếu setter `async` (getter `webdom.fer:2235-2236`); `postMessage` no-op (4864-4866), để ngoài phạm vi |

---

## Đợt 3: compositor, cuộn bất đồng bộ, style/layout incremental

### Mục tiêu và phạm vi

- Renderer không gửi bitmap nữa. Nó gửi `DisplayList` đã chia chunk theo nội dung, kèm ba bảng `SpatialNode`, `ClipNode`, `EffectNode`, qua shared memory riêng cho compositor.
- Luồng compositor trong browser (`shell-windows/src/compositor.fer`) raster theo tile 256×256, hợp thành với chrome, tự blit. Cuộn bằng wheel đi thẳng vào compositor. Renderer chỉ nhận offset. Fixed và sticky do compositor dời. Nhịp khung là `RequestFrame` / `RenderingOpportunity`. `opacity` vẽ theo nhóm.
- Renderer làm style/layout/paint từng phần theo 6 bước ở REWRITE.md :236-242: damage theo node, giữ cây layout + `needs_layout` + relayout boundary, invalidation map, giá trị CSS có kiểu, rule cache, bucket attribute + counting bloom.
- **Ngoài phạm vi:** GPU; transform 2D/3D (không có kind transform trong `SpatialNode`); animation chạy trên compositor; pinch-zoom; thanh cuộn cho scroller lồng; bàn phím cuộn scroller lồng; filter/blend (chỉ có multiply cho dấu tìm kiếm); layout từng phần cho flex, table, float, absolute (các ca này rơi về layout toàn trang); song song hóa style.
- **Giả định:** đợt 1–2 đã xong đúng REWRITE.md: có `proc.fer`, `ipc.fer`, `ipcwin.fer`, `host.fer`, `renderer.fer`, `chrome.fer` trong `shell-windows/src/`, và `src/eventloop.fer` (REWRITE.md :111-127, :355-366, :436-469, :492-508). Các file này chưa có ở `aade22d`. Mọi chỗ trỏ vào chúng dùng tên theo REWRITE, còn dòng ghi "chưa kiểm". Dòng của `main.fer` là ở `aade22d`; sau đợt 1 một phần đã sang `chrome.fer`/`host.fer`, nên tìm theo tên hàm.
- Đọc mã `LBR:` bằng `git -C browser-refs/ladybird show HEAD:Libraries/LibWeb/Rust/src/<đường dẫn>` vì nằm ngoài sparse checkout. Ví dụ `layout/partial_relayout.rs:115` là `node_is_partial_relayout_boundary`.

### Hiện trạng code liên quan

| Chỗ | file:dòng (đã mở kiểm) | Đang làm gì | Đợt 3 đổi gì (task) |
|---|---|---|---|
| `DisplayList` | `src/paint.fer:19-35` | SoA 14 cột: kind, x, y, w, h, color, node, text, clip_x/y/w/h, alpha, radius, extra. Kind 0 rect, 1 text, 2 placeholder, 3 marker, 4 line, 5 bg image | Thêm `spatial_id`, `clip_id`, `effect_id`, 3 bảng, dải item theo box, cột font, cột resource (3.2, 3.3); cột `wc_*`, `box_plo/phi`, `propagated`, `dead`, `gen` (3.22) |
| `pai_new_list`, `Clip`, `pai_push` | `paint.fer:37-58`, `:60-62`, `:64-82` | Push 13 tham số | `pai_push` đọc `cur_sp/cur_cl/cur_ef`, giữ nguyên chữ ký (3.2) |
| `pai_build` | `paint.fer:106-114` | `pai_build(doc, cs, lay) -> DisplayList`, clip gốc {-100000,-100000,200000,400000} | Tạo sp0, sp1, ef0 trước khi walk (3.2) |
| `pai_walk` | `paint.fer:116-284` | :118 bỏ qua depth>300 hoặc kind 9; :124-127 `box_alpha = alpha*cs.opacity[node]`; :134-145 shadow, nền, ảnh nền, viền; :147-160 `child_clip` = padding box; :162-166 placeholder; :168-216 run (nền kind 0, chữ kind 1 với `extra` = deco, gạch kind 4 ở :200-211); :218-235 marker; :236-260 chia con thành thường / float / positioned; :262-278 sắp theo z-index | Thêm nút spatial/clip/effect, ghi dải item mỗi box (3.2); bỏ nhân alpha cho block có effect (3.17) |
| Raster bằng CPU | `paint.fer:436-443` (Framebuffer, 1 px/slot), `pai_fill_rect` :488, `pai_glyph` :638, `pai_text` :753-772 (đọc font_size/weight/family/style từ `cs`), `pai_raster_packed_images` :817-891, `pai_marker_shape` :893, `pai_inline_svg` :946, `pai_placeholder` :996-1058, `pai_bg_image` :1063 (đọc tới :1075, phần sau chưa kiểm), `pai_image` :1137-1150; test :1204-1290 | Vẽ thẳng từ DL + `cs` + `doc` | Dùng lại trong `dlraster.fer`; DL phải tự đủ, không cần `cs` (3.3, 3.5) |
| Nướng thuộc tính inline vào run | `src/layout.fer:1092-1103` (`lay_add_run`), `:1162-1173` (nền :1164-1166, deco :1168-1172, alpha :1173) | Nền, gạch chân, alpha của phần tử inline ghi vào run lúc layout | Đổi các thuộc tính này của inline thì damage 3 (3.19); opacity inline giữ theo run (3.17) |
| `Layout` | `layout.fer:39-116` (flow_bottom :64, run_lo/hi :65-66, mk_lo/hi :67-68; có parent, first_child, last_child, next_sibling, cx/cy/cw/ch) | SoA box, có liên kết cây | Thêm `node_box`, `needs_layout`, `in_*`, `mk_of`, `dead_boxes`, `img_n`, `font_gen`, `mut_seen` (3.19, 3.20) |
| `lay_block` | `layout.fer:2060-2063` | 16 tham số; `border_y` là đỉnh border-box | Relayout gọi lại với input đã lưu (3.20) |
| `lay_flow` gọi con | `layout.fer:1899-1916` | Tính `border_y` theo collapse margin, gọi `lay_block(... child, box_id, cx, cw, child_cb_h, border_y, 0, -1.0, -1.0, float_floor, cb_box, depth + 1)`, rồi `cursor = flow_bottom`, `prev_mb = eff_mb` | Lưu input ngay sau lời gọi :1912-1914 (:1915 `cursor = flow_bottom`, :1916 `prev_mb`) (3.20) |
| Relative / sticky | `layout.fer:2216-2231` (:2217 `position == 1 \|\| position == 4`) | Sticky bị coi như relative | Bỏ `== 4` (3.15) |
| Dời theo dải arena | `layout.fer:244`, `:250`, `:302-312`; dùng dải ở :2210-2214, :2644, :4490 | `lay_shift_range`, `lay_shift_box` | Thêm `lay_shift_tree` đi theo liên kết (3.20) |
| `lay_new_box`, `lay_process_abs`, `lay_document_images`, `lay_box_for_node` | `layout.fer:207-234`, `:4514`, `:4629` (`lay_document_images(doc, cs, font, vw, vh, images) -> Layout`, luôn `lay_new`), `:4665` | Layout toàn trang mỗi lần | `lay_update` giữ cây (3.20, 3.21) |
| `ComputedStyles` | `src/style.fer`: visibility :56, color :57, background_color :58, position :114, overflow_x/y :117-118, opacity :119, text_decoration :120, offset_* :122-133, z_index :149, border_radius :150, box_shadow :167, bg_image :168 | Mảng số theo node | Thêm vân tay và damage (3.19) |
| Bloom | `style.fer:1805` (chú thích), hằng :1808-1809, `sty_key_hash` :1812, `sty_bloom_set` :1822, `sty_bloom_has` :1829-1836 | Bitset riêng mỗi node | Counting bloom dùng chung (3.26) |
| Chỉ mục rule | `StyleCache` :1706-1752, `sty_idx_bucket` :1850-1872, `sty_index_rule` :1875-1949, `sty_cache_entry` :1997 (`sty_value_ok` :2033) | Bucket id, class, tag | Thêm bucket attribute (3.26) |
| `sty_visit_chain` | `style.fer:2072-2168` (:2157 `best_val[pid] = ...decl_value[di].clone()`) | Chép chuỗi giá trị cho mỗi khai báo thắng | Lưu chỉ số `di` (3.24) |
| `sty_resolve_element` | `style.fer:2307-2585`: cấp phát :2433-2443, chép bloom :2455-2474, duyệt chuỗi :2476-2518, hints :2520, inline :2522-2544, custom :2546-2564, var :2566-2583, compute :2585 | Mỗi phần tử cấp phát lại, parse lại | `StyWin`, rule cache, bloom đếm (3.24-3.26) |
| Restyle | `sty_copy_node` :3139, `sty_walk` :3337-3398 (chia sẻ style với anh em qua `sty_share_donor` :3261, chép bloom của donor :3357-3363), `sty_bloom_node` :3403, `sty_restyle(doc, cs, roots, vw, vh, cache)` :3470-3532 (cấp phát bloom :3476-3481), `sty_compute_cached` :3553 | Restyle theo gốc bẩn | Damage, invalidation, bloom (3.19, 3.23, 3.26) |
| Chỉ mục CSS | `src/css.fer`: loại selector :34-46, `decl_value: Vec<String>` :82, khóa rule :2374-2394 (id > class > tag), push :2412-2413 | Khai báo là chuỗi | Cột có kiểu (3.24), khóa attr (3.26) |
| Đột biến DOM | `src/webhost.fer`: `web_bump_mutation` :1106-1109, `web_host_dirty` :1115-1126 (bỏ trùng :1118, reset khi ≥ 4096 :1121-1124), `web_mark_dirty` :1152-1215, `web_mark_attr_mutation` :1218-1222, `web_sync_style_into` :1227-1257 (nhánh full :1249-1253: `fresh = sty_compute_cached(...)`, `*cs = fresh`) | Log gốc bẩn `dirty_log` (−1 = cả trang). childList chỉ xoá không ghi gốc nào (:1175-1183); characterData chỉ ghi khi có selector nhìn anh em (:1195-1205); attributes luôn restyle cả cây con (:1184-1194). **Lỗi:** bỏ trùng :1118 so với entry cuối kể cả khi entry đó đã được sync, nên lần đổi thứ hai cùng một node (vd. `h1.style.color` đổi 2 lần) không restyle | Damage, sửa bỏ trùng bằng `dirty_seen`, invalidation (3.19, 3.23) |
| Render | `webhost.fer:6172-6187` `web_page_render_parts(page, font, vw, vh, cs, lay, dl) -> (i64, i32)`: style :6177, layout :6178, `pai_build` :6180 | Luôn layout và paint toàn trang | Chọn none / partial / full (3.19-3.22) |
| API cuộn trong JS | Bảng tên: `webhost.fer:1472` (scrollTop=208, scrollLeft=209), `:1474` (getBoundingClientRect=34, scrollIntoView=35, scrollTo/scroll/scrollBy=73), `:1628` (scrollX=95, scrollY=96), `:1762` (window scrollTo/scroll/scrollBy=73); xử lý: `webhost.fer:4864-4866` (73 no-op), `src/webdom.fer:1807-1808` (95/96 trả 0), `:2266-2267` (208/209 trả 0), `:3314-3318` (34 → `web_node_rect`, toạ độ tài liệu), `:3319-3320` (35/73 no-op); `web_node_rect` :1191 | Cuộn trong JS không làm gì | Cuộn thật qua compositor (3.14) |
| Ghi đột biến | `webdom.fer:256-261` `web_record_mutation(vm, rec_type, target, added, removed, attr, old_value)` có nhận tên attr và giá trị cũ nhưng :261 gọi `web_mark_dirty` không kèm; `web_mark_attr_mutation(vm, node)` (webhost.fer:1218) được gọi không kèm tên ở webdom.fer:2782, :3249 | Mất tên attr nên mọi đổi attr đều restyle | Truyền tên và giá trị cũ (3.19, 3.23) |
| Hint trình bày | `style.fer:2253` `sty_apply_hints`, gọi ở :2520; đọc attr `align`, `bgcolor`, `cellpadding`, `nowrap`, `width` | | Vào invalidation map (3.23) |
| Box layout | `layout.fer:41` `node`, `:42` `kind` (0 block, 1 anon, 2 flex, 3 table, 4 row, 5 cell, 6 atomic, 9 dead), `:55-56` `eff_mt`/`eff_mb`, `:114-115` `float_count`/`abs_count` (đếm cả trang); `lay_flow` :1851-1854; `lay_block(lay, doc, cs, font, node, parent_box, cb_x, cb_w, cb_h, border_y, mode, forced_cw, forced_ch, float_floor, cb_box, depth) -> i32` :2060-2063 | | Input lưu và điều kiện relayout (3.20, 3.21) |
| Shell (UI + vẽ) | `shell-windows/src/main.fer`: offset SH_* :44-59 (SH_HWND 0 … SH_CLOSE 72, byte); WM_MOUSEWHEEL 522 :88; `sh_log_t` :390; `sh_ez` :440-442; `sh_lvw`/`sh_lvh` :445-451; `sh_lh` :1372-1374; `sh_raster` :1447 (tới :1490); `sh_raster_scroll` :1519; `sh_render_active` :1583; `sh_scroll_to` :2138-2163 (gọi từ :3515, :4024, :4174, :4181, :4387-4407, :4710); `sh_node_at` :2183-2219; `sh_compose` :2936-3045 (thanh cuộn :2992-3006, status :3007-3035, overlay :3036-3044); `sh_blit` :3051-3103; `sh_frame` :3109-3129; `sh_dump` :3136; tìm kiếm đọc `page.dl` :3462-3477; `sh_draw_find_marks` :3585-3610; wheel :4694-4717; `sh_app_main` :4745; luồng UI :5000-5185 (:5001 `win_words_new(256)`, :5007 spawn, WM_PAINT :5033-5040, chuyển input :5049-5067, blit theo SH_SEQ :5140-5144, `Sleep(4)` :5157-5159) | Một luồng vẽ cả trang lẫn chrome | Tách chrome và compositor (3.10-3.14, 3.18) |
| Win32 | `shell-windows/src/win32.fer`: peek/poke :64-118; `win_words_new(nbytes)` :171 (tham số là **byte**); `win_words_addr(&mut Vec<i64>)` :186 (địa chỉ phần tử 0 của mọi Vec<i64>); `win_call0..5` :359-400; `win_lock`/`win_unlock` :416/:422; `WinApi` :772 (`rtl_move_memory` :791); `win_require` :978-992; module :1082-1087; binding :1155-1210; `win_resolve` :1346-1351 | Đã có tên hàm trong bảng binding: `GetCurrentThreadId` :1159, `WaitForSingleObject` :1177, `PostThreadMessageA` :1201, `PeekMessageW` :1231, `GetDC` :1261, `ReleaseDC` :1267, `SetDIBitsToDevice` :1357. Chưa có `DwmFlush`, `timeBeginPeriod`, `MsgWaitForMultipleObjects`, `ScreenToClient`, `CreateFileMappingW`, `CreateEventW`, `SetEvent` (đợt 1 thêm `CreateFileMappingW`/`MapViewOfFile` cho `shm_create`; hai event chưa kiểm) | 3.9 |
| Hằng chrome | `shell-windows/src/theme.fer`: CHROME_H 84 :15, STATUS_H 24 :20, SCROLL_W 12 :22 | | Dùng trong compose và đo pixel |
| Font, ảnh, DOM | `src/font.fer`: `fnt_gdi_get` :459 (−1 = glyph đang chờ), `fnt_face` :531; `src/image.fer`: `Images` :38-46; `src/dom.fer`: `dom_add_node` :78-91 (id chỉ tăng) | | Tile chờ glyph (3.5); khóa node ổn định (3.4) |
| Đo | `shell-windows/scripts/drive-bg.ps1`: tham số :4 (-Work -Exe -Url -Steps -Boot), chạy exe :24 (`--bg --dump=... $Url`, stdout → `run.log`), vòng bước :30-39 (click :32-33, char :34, key :35, wait :36, dump :37-38), chờ khởi động `-Boot` mặc định 20000 ms ở :29 | Không có wheel, đọc pixel, chờ log | 3.1 |
| Trang thử | `tests/fixtures/wikipedia-web-browser.html` có; `tests/pages/` do đợt 0 tạo (REWRITE :147-154, có `longscript.html`) | | 3.1 |
| Gõ phím vào input | `webhost.fer:6238-6248` | `web_set_control_value` :6239; textarea → `web_set_text_content` :6242; còn lại `web_dom_set_attr(..., "value", ...)` :6244, không vào `dirty_log`; fire `input` :6246 | Sau :6244 gọi `web_mark_attr_mutation(&mut page.vm, node, "value", "")` (3.19) |
| Bảng glyph hệ thống | `src/font.fer:213-232` (header word 0-4, word 5-15 trống), `fnt_ext_attach` :260-268, `fnt_ext_reset` :290-302, `fnt_ext_pending` :323-328, `fnt_gkey` :331-334, `fnt_ext_put` :411 (giảm pending :428-430), `fnt_ext_add` :445-455 | Tra hụt thì thêm entry chờ, dùng atlas tạm; host điền rồi chạy lại layout | Word 5 = thế hệ advance, `fnt_ext_gen` (3.19) |
| Vòng render lại | `shell-windows/src/main.fer:1606-1624` (trong `sh_render_active` :1583) | Còn `fnt_ext_pending > 0` thì `sf_fill_pending` rồi gọi lại `web_page_render_parts`, tối đa 3 lượt | Lượt lại chỉ layout khi `font_gen` đổi (3.19). Sau đợt 1 nằm trong renderer, chưa kiểm |
| Layout cho JS | `webdom.fer:1168-1187` `web_ensure_layout`: `web_host_sync_lay_style` :1179, `lay_document` toàn trang :1181-1182, `web_host_set_lay` :1184 | getBoundingClientRect, offset* layout lại cả trang sau mỗi đột biến | Giữ nguyên, `ponytail:` (3.20) |
| File đợt 1–2 | `proc.fer`, `ipc.fer`, `ipcwin.fer`, `host.fer`, `renderer.fer`, `chrome.fer`, `src/eventloop.fer` | Chưa có ở `aade22d`, chưa kiểm | Sửa theo tên hàm REWRITE |

### Danh sách task

Quy ước chung cho mọi task:
- Toạ độ trong DL và trong định dạng byte là toạ độ tài liệu (CSS px), chưa nhân zoom. `s = ez/100` chỉ áp lúc raster.
- Màu i64 = r·2^24 + g·2^16 + b·2^8 + a.
- `fx(v) = (v*64.0).round()` (fixed 1/64 px, 32 bit có dấu).
- `pack(lo, hi) = hi*4294967296 + (lo & 4294967295)`. Đọc `lo` có dấu bằng `dlb_lo`, không dấu bằng `dlb_lo_u`.
- Không dùng cộng tràn: mọi hash dùng phép mod số nguyên tố.
- Mỗi task chỉ xong khi `ferra test` toàn repo vẫn xanh.

#### 3.1 Đo đạc: cờ, mốc log, trang thử, script
- **Phụ thuộc:** không. Cần `tests/pages/` của đợt 0, `renderer.fer` và `proc.fer` của đợt 1.
- **Ước lượng:** 8 giờ
- **File:**
  - sửa `shell-windows/scripts/drive-bg.ps1` (:4 param, :24 chạy exe, :30-39 vòng bước);
  - tạo `shell-windows/scripts/logstat.ps1`;
  - sửa `src/webhost.fer:6172-6187` (`web_page_render_parts`) và struct `WebPage` (:5865-5885);
  - sửa `renderer.fer` (in log), `proc.fer` (chép cờ, stdout), chỗ đọc args (main.fer:4783 ở aade22d; sau đợt 1 là `main()`);
  - tạo `tests/pages/{li1000,opacity,color-change,sticky,fixed,nested-scroll}.html`; sửa `tests/pages/longscript.html`.
- **Thiết kế:**
  - Cờ dòng lệnh. Browser đọc; `proc.fer` chép sang renderer những cờ có dấu (r):
    - `--perf-log=1` (r): log mỗi giây và mỗi lượt render. `=2`: thêm log từng khung compositor.
    - `--autoscroll=<px>`: compositor tự cuộn root `px` CSS px mỗi khung, đổi chiều ở hai đầu.
    - `--no-compositor` (r): đường FBSH cũ.
    - `--comp-ui-blit`: compositor không tự blit, luồng UI blit.
    - `--verify-layout` (r) cho 3.21, `--style-verify` (r) cho 3.24.
  - Struct mới trong `src/webhost.fer`, gắn vào `WebPage` thành trường `stats`:
    ```
    pub struct PassStats {
        restyled: i32, damage: i32,
        layout_kind: i32,      // 0 none, 1 partial, 2 full
        layout_units: i32, paint_kind: i32, chunks_sent: i32,
        style_ms: f64, layout_ms: f64, paint_ms: f64, encode_ms: f64,
    }
    ```
    `web_page_render_parts` đo bằng `std::time::monotonic_nanos()` quanh :6177, :6178, :6180. `encode_ms` và `chunks_sent` do renderer ghi (3.8).
  - Dòng log. Số thực in 2 chữ số thập phân. Dòng của renderer có tiền tố `r<pid> `.
    - `dpi sc=<dpi %> ez=<ez> page_x=<px> page_y=<px> vw=<css> vh=<css>`: browser in lúc khởi động và khi đổi DPI/zoom/cỡ cửa sổ. `ez` = zoom hiệu dụng (`sh_ez`, main.fer:440-442); `page_x/y` = góc trên trái vùng trang theo px client; `vw/vh` = cỡ vùng trang theo CSS px = `sh_lvw·100/zoom`, `sh_lvh·100/zoom` (`sh_lvw`/`sh_lvh` main.fer:445-451 trả px logic ở zoom 100%; `zoom` main.fer:168).
    - `render-pass restyled= damage= layout=none|partial|full layout_units= paint=none|partial|full chunks_sent= style_ms= layout_ms= paint_ms= encode_ms= total_ms=`. `damage` = `cs.dmg_max` của lượt (3.19). `total_ms` = từ đầu `web_page_render_parts` tới lúc encode xong (style + layout + paint + encode).
    - `layout-run kind=partial|full units= boxes= ms=`: mỗi lần layout thật sự chạy.
    - `rx 1s k11= k12= k13= pipe_input= render_pass=`: renderer, mỗi giây, đếm message 11/12/13 nhận, Input qua pipe, số lượt render.
    - `comp fps= worst_ms= late= tiles= raster_ms= compose_ms= blit_ms= dl= chrome_lag_ms= pacing=dwm|timer`: compositor, mỗi giây. `late` = số khung có dt > 25 ms. `dl` = số 118 nhận. `chrome_lag_ms` = max trong giây của (lúc blit khung đầu tiên có `SH_CHROME_SEQ` mới − `SH_CHROME_T`, 3.10); 0 nếu giây đó không có chrome mới.
    - `comp frame id= dt_ms= raster_ms= compose_ms= blit_ms= tiles=`: chỉ khi `--perf-log=2`.
    - `browser 1s worst_loop_ms=`: luồng host.
  - `logstat.ps1 -Log <file>[,<file>...] -Match <regex> -Field <tên> [-SkipFirst N] [-Under X]` (`-Log` là `[string[]]`, bỏ N dòng đầu của từng file rồi gộp): lấy dòng khớp, bỏ N dòng đầu, rút số sau `<tên>=`, in `n sum avg min max p50 p95` và `under=<số giá trị < X>`.
  - `drive-bg.ps1`:
    - thêm `[string]$Extra` vào param :4, nối vào ArgumentList ở :24 trước `$Url`;
    - thêm `[switch]$NoBg`: bỏ `--bg` khỏi :24, chạy cửa sổ thật để đo `pacing=dwm`;
    - đổi toạ độ trang sang client: lấy dòng `dpi` cuối trong run.log; `dev = (page_x + cssx·ez/100, page_y + cssy·ez/100)`. Bước `click` cũ (:32-33) vẫn nhận px client;
    - bước `wheel:<nấc>[@cssx,cssy]`: `PostMessageW(h, 0x20A, wparam, lparam)`, `wparam = ((nấc*120) -band 0xFFFF) -shl 16`, `lparam` = toạ độ màn hình của điểm `dev`, đổi bằng `ClientToScreen` (thêm DllImport và struct POINT). Mặc định là giữa vùng trang;
    - bước `pclick:<cssx>,<cssy>`: như `click` nhưng nhận toạ độ trang;
    - bước `pixel:<cssx>,<cssy>`: đọc ảnh `<tên>.png` của bước `dump:<tên>` gần nhất tại `dev` bằng `System.Drawing.Bitmap.GetPixel`; in `pixel <cssx>,<cssy> = r,g,b`. Luôn dùng sau một bước `dump:<tên>` (bước dump chờ 1500 ms, lưu `<tên>.png`, in `dumped <tên> title=[...]`, :37-38);
    - bước `cmpimg:<a>,<b>`: so `$Work\<a>.png` với `$Work\<b>.png`. Thêm `public static string Cmp(string a, string b)` vào lớp `D8` (:10-20; Add-Type thêm `-ReferencedAssemblies System.Drawing`), dùng `LockBits` 32bpp, đếm pixel lệch > 2 ở kênh bất kỳ; khác cỡ thì in `cmpimg size-mismatch`. In `cmpimg diff=<n> total=<n> pct=<x.xx>`. Ảnh `<a>` có thể từ lần chạy trước cùng `-Work` (:22 chỉ xoá `cur.bmp`, `run.log`);
    - bước `waitlog:<regex>[:ms]`: đọc lại run.log mỗi 100 ms tới khi khớp hoặc hết `ms` (mặc định 10000); in `waitlog ok` hoặc `waitlog timeout`.
  - Trang thử, mọi trang có `body{margin:0}`:
    - `li1000.html`: `<ul>` có 20 `<li>`, 30 rule CSS (class, attr, con cháu). `setTimeout(..., 1000)` tạo 1000 `<li class=item>`, mỗi cái chứa chữ `item N`, trong một `DocumentFragment`, append một lần. Lượt render sau đó có `restyled` ≥ 2000 vì đếm cả nút chữ.
    - `opacity.html`: `div` đỏ 300×300 `opacity:.5` ở (0,0); con `position:absolute` xanh dương 200×200 ở (0,0).
    - `color-change.html`: bản chép `tests/fixtures/wikipedia-web-browser.html`, thêm script cuối: sau 2 s, đổi `style.color` của `h1` 10 lần, cách nhau 500 ms.
    - `sticky.html`: header `position:sticky;top:0;height:40px;background:#ccccff`, trang cao 5 màn hình.
    - `fixed.html`: thanh `position:fixed;bottom:0;height:40px;background:#ffcccc`, trang cao 5 màn hình.
    - `nested-scroll.html`: hộp 200×300 `overflow:auto` ở (0,0) chứa 50 dòng cao 20 px (`div`, `margin:0`); `onclick` dòng thứ i (đếm từ 0) đặt `document.title = '' + i`.
    - `longscript.html`: giữ script, thêm 300 `<p>` để trang cao ≥ 5 màn hình.
- **Các bước:**
  1. Đọc cờ. `proc.fer` nối các cờ (r) vào dòng lệnh renderer.
  2. Khi có `--perf-log`, `proc.fer` cho renderer kế thừa stdout của browser (`STARTF_USESTDHANDLES`, `hStdOutput = GetStdHandle(-11)`), để mọi dòng vào chung `run.log`. (proc.fer chưa kiểm.)
  3. Thêm `PassStats`, đo trong `web_page_render_parts`; renderer in `render-pass`.
  4. Bộ đếm `rx 1s` trong vòng lặp renderer; `browser 1s` trong vòng lặp host.
  5. Sửa `drive-bg.ps1`, viết `logstat.ps1`.
  6. Tạo 6 trang, sửa `longscript.html`. Ghi lệnh đo của từng cổng vào `tests/pages/README.md`.
- **Tham chiếu:** `LB:Services/Compositor/Rust/src/presenting/pacing.rs:41-54` (cách đếm khung trễ).
- **Test:** tay:
  - `drive-bg.ps1 -Work C:\t\m -Url <li1000> -Extra "--perf-log=1" -Steps "waitlog:render-pass restyled=\d{4}:15000"` in `waitlog ok`;
  - `logstat.ps1` trên file mẫu 5 dòng `x=1`..`x=5` in `n=5 sum=15.00 avg=3.00 p50=3.00`.
- **Xong khi:** chạy được mọi lệnh đo ở mục Cổng trên bản hiện tại (đường FBSH), có số baseline ghi trong `tests/pages/README.md`.
- **Rủi ro:** stdout của renderer không vào `run.log`. Lùi: cờ `--perf-log-file=<path>`, renderer ghi file riêng; `logstat.ps1` nhận nhiều `-Log`.

#### 3.2 Mở rộng DisplayList: id spatial/clip/effect và 3 bảng nút
- **Phụ thuộc:** không
- **Ước lượng:** 10 giờ
- **File:** sửa `src/paint.fer`: `DisplayList` :19-35, `pai_new_list` :37-58, `pai_push` :64-82, `pai_build` :106-114, `pai_walk` :116-284.
- **Thiết kế:**
  ```
  pub struct SpatialNode {        // kind: 0 viewport, 1 scroll, 2 fixed, 3 sticky
      kind: Vec<i32>, parent: Vec<i32>, box_id: Vec<i32>, node: Vec<i32>,
      x: Vec<f64>, y: Vec<f64>, w: Vec<f64>, h: Vec<f64>,   // fixed, sticky: border box; scroll: padding box (scrollport)
      cw: Vec<f64>, ch: Vec<f64>,                            // scroll: cỡ nội dung
      cb_x: Vec<f64>, cb_y: Vec<f64>, cb_w: Vec<f64>, cb_h: Vec<f64>,   // sticky: content box của box cha
      ins_t: Vec<f64>, ins_r: Vec<f64>, ins_b: Vec<f64>, ins_l: Vec<f64>,
      ins_auto: Vec<i32>,         // bit 1 top, 2 right, 4 bottom, 8 left là auto
  }
  pub struct ClipNode { parent: Vec<i32>, spatial: Vec<i32>, box_id: Vec<i32>, node: Vec<i32>,
                        x: Vec<f64>, y: Vec<f64>, w: Vec<f64>, h: Vec<f64> }
  pub struct EffectNode { parent: Vec<i32>, box_id: Vec<i32>, node: Vec<i32>, opacity: Vec<f64> }
  ```
  - `DisplayList` thêm:
    - mỗi item: `spatial_id: Vec<i32>`, `clip_id: Vec<i32>`, `effect_id: Vec<i32>`;
    - bảng: `sp: SpatialNode`, `cl: ClipNode`, `ef: EffectNode`;
    - trạng thái walk: `cur_sp: i32`, `cur_cl: i32`, `cur_ef: i32`;
    - theo box id: `box_lo`, `box_mid`, `box_hi: Vec<i32>`. lo = item đầu của box, mid = sau item của chính box, hi = sau cả cây con. −1 = chưa walk.
  - Hằng: `SP_VIEWPORT = 0`, `SP_ROOT = 1`, `EF_ROOT = 0`. Clip −1 = không clip.
  - Cột `alpha` giữ nguyên ở task này. 3.17 mới bỏ phép nhân opacity.
- **Các bước:**
  1. Thêm struct và cột. `pai_push` thêm `dl.spatial_id.push(dl.cur_sp)` và tương tự cho clip, effect. Chữ ký không đổi nên không phải sửa chỗ gọi.
  2. `pai_build`: cấp `box_lo/mid/hi` = −1 cho mọi box. Tạo sp0 (kind 0, parent −1, rect = 0, 0, `lay.viewport_w`, cao viewport; compositor ghi đè cỡ thật), sp1 (kind 1, parent 0, rect = viewport, cw/ch = viewport_w/page_height), ef0 (opacity 1). Đặt `cur_sp = 1`, `cur_cl = -1`, `cur_ef = 0`.
  3. Đầu `pai_walk`, sau :118, với box không anon và `node >= 0`: lưu `sv_sp`, `sv_cl`, `sv_ef`; `box_lo[b] = dl.kind.len()`. Rồi:
     - `cs.position[node] == 3` (fixed): sp kind 2, parent 0, rect = border box (`lay.x/y/w/h`). `cur_sp` = nút mới, `cur_cl = -1`, clip truyền xuống là clip gốc (fixed không bị clip bởi overflow của tổ tiên).
     - `== 4` (sticky): sp kind 3, parent `cur_sp`, rect = border box. cb = `lay.cx/cy/cw/ch` của `lay.parent[b]`. Inset đọc từ `cs.offset_*` như `layout.fer:2216-2231`; phần trăm tính theo cb; auto ghi vào `ins_auto`.
     - `cs.opacity[node] < 1.0`: ef mới, parent `cur_ef`. `cur_ef` = nút mới.
  4. Sau nền và viền (:145), tại chỗ tính `child_clip` (:147-160): nếu `overflow_x != 0 || overflow_y != 0` thì thêm clip node (parent `cur_cl`, spatial `cur_sp`, rect = padding box), `cur_cl` = nút mới. Nếu overflow là 2 hoặc 3 và box không phải root: thêm sp kind 1 (parent `cur_sp`, rect = padding box), `cur_sp` = nút mới. Vì vậy nền và viền của chính box không bị clip, còn run, marker và con thì có.
  5. Trước khi walk con (:236): `box_mid[b] = dl.kind.len()`. Cuối hàm: `box_hi[b] = dl.kind.len()`. Với scroller: `cw/ch` = biên các item trong [mid, hi) trừ gốc scrollport. `ponytail:` dùng biên item thay cho scrollable overflow của layout; nâng cấp: tính overflow trong layout. Khôi phục `cur_*` từ `sv_*`.
- **Tham chiếu:** `LBC:visual_context/mod.rs:187-192` (`StickyData`), `:333-336` (`SpatialData` Scroll/Sticky/Transform), `:799`; `WR:webrender_api/src/display_list.rs:117`, `:189`.
- **Test** (`ferra test`, dựng trang giống các test có sẵn ở `paint.fer:1204-1290`):
  - `pai_clip_chain_matches_rect`: `<div style="overflow:hidden;width:100px;height:50px"><p>x</p></div>` → item chữ có `clip_id = c >= 0`; `cl.x/y/w/h[c]` bằng `clip_x/y/w/h` cũ của item; `cl.parent[c] == -1`.
  - `pai_spatial_kinds`: lần lượt một div fixed, một div sticky, một div `overflow:auto;height:50px` → `dl.sp.kind == [0,1,2,3,1]`; item trong hộp cuộn có `spatial_id == 4`.
  - `pai_effect_for_opacity`: `<div style="opacity:.5"><p>x</p></div>` → `ef.opacity[1] == 0.5`; item chữ trong div có `effect_id == 1`; item ngoài div có `effect_id == 0`.
- **Xong khi:** 3 test qua. Dump Wikipedia fixture qua đường cũ giống hệt trước khi sửa.
- **Rủi ro:** fixed không còn bị clip bởi tổ tiên nên khác hình cũ. Đó là hành vi đúng; ghi vào README. Lùi: nếu một trang trong corpus vỡ, giữ clip cũ sau cờ.

#### 3.3 DisplayList tự đủ: tham số font, resource ảnh, bỏ placeholder
- **Phụ thuộc:** 3.2
- **Ước lượng:** 10 giờ
- **File:**
  - sửa `src/paint.fer`: thêm `DlRes`, `pai_res_new() -> DlRes` (mọi cột rỗng), `pai_finalize`, `pai_draw_res`; dùng lại logic của `pai_text` :753-772, `pai_placeholder` :996-1058, `pai_bg_image` :1063, `pai_image` :1137-1150, `pai_raster_packed_images` :817-891;
  - sửa `src/webhost.fer:6172-6187`: `web_page_render_parts` thêm tham số cuối `res: &mut DlRes`; sau `pai_build` (:6180) gán `*res = pai_res_new()` rồi gọi `pai_finalize(..., 0)`;
  - sửa chỗ gọi `shell-windows/src/main.fer:1596-1604` và `:1612-1620`: thêm `&mut page.res`. `struct Page` (main.fer:117-129) thêm `res: ferbrowser::paint::DlRes` cạnh `dl` (:121); literal thêm `res: ferbrowser::paint::pai_res_new()` cạnh `dl: dl` (:248). Sau đợt 1 các chỗ này nằm trong renderer, chưa kiểm.
- **Thiết kế:**
  - DL thêm cột `fsize: Vec<f64>`, `fparams: Vec<i64>` (= face + weight·256 + italic·1048576; face tính như `fnt_face`, font.fer:531), `res: Vec<i32>`. `pai_push` (:64-82) đẩy mặc định `0.0`, `0`, `-1` vào ba cột này, chữ ký giữ nguyên; `pai_new_list` (:37-58) cấp ba Vec rỗng.
  - Kind DL mới:
    - 6 = ảnh. x/y/w/h = khung đích, `res` = chỉ số trong `DlRes`, `extra` = lọc (0 nearest, 1 bilinear), `radius` giữ.
    - −1 = item đã bỏ. Raster và encode bỏ qua.
  ```
  pub struct DlRes {
      id: Vec<i64>,          // node*4 + 0 (img), 1 (ảnh nền), 2 (svg inline, canvas)
      hash: Vec<i64>,        // hash pixel theo 3.4
      w: Vec<i32>, h: Vec<i32>,
      off: Vec<i64>,         // word đầu trong pixels
      pixels: Vec<i64>,      // RGBA, 2 px/word: px chẵn ở 32 bit thấp
  }
  pub fn pai_finalize(dl: &mut DisplayList, doc: &Document, cs: &ComputedStyles,
                      font: &Font, images: &Images, res: &mut DlRes, from: i32)
      // chỉ xử lý item [from, dl.kind.len()); lượt full truyền 0, vẽ lại từng phần (3.22) truyền số item cũ
  pub fn pai_draw_res(fb: &mut Framebuffer, res: &DlRes, r: i32,
                      x: f64, y: f64, w: f64, h: f64, clip: &Clip, filter: i32, alpha: f64)
  ```
- **Các bước:**
  1. Item chữ (kind 1): đọc font như `pai_text` :753-772, ghi `fsize`, `fparams`. Sửa `pai_text` để đọc từ hai cột này, chỉ còn một đường đọc.
  2. Placeholder (kind 2): viết lại `pai_placeholder` :996-1058 thành bản ghi item (rect, chữ, ảnh) thay vì vẽ thẳng. Không chèn item, vì chèn làm lệch `box_lo/mid/hi` (3.2). Giữ chỗ trước: `pai_walk` :161-166 đẩy item kind 2 rồi thêm 6 item kind −1 (`PAI_PH_SLOTS = 7` ô liền nhau). `pai_finalize` ghi đè tại chỗ vào 7 ô này; ô thừa giữ kind −1. Nhiều nhất 6 lệnh: nhánh ảnh lỗi :1003-1021 (nền + 4 cạnh) cộng nhãn :1022-1043; input chỉ có nhãn + dấu chọn (:1044-1051), select có nhãn + mũi tên (:1052-1057). Thêm lệnh mới vào placeholder thì tăng `PAI_PH_SLOTS`. `ponytail:` clip riêng của nhãn (:1038-1042, hẹp hơn box 2 px mỗi bên) không biểu diễn được vì record chỉ mang `clip_key`; nhãn chỉ bị clip theo clip của box. Nâng cấp: thêm một `ClipNode` cho mỗi placeholder.
  3. Ảnh nền (kind 5) và `<img>` (đang vẽ ở `pai_raster_packed_images`) đổi thành kind 6. Mỗi `id` chỉ chép pixel vào `DlRes` một lần.
  4. Đường raster cũ (`sh_raster`) vẽ kind 6 bằng `pai_draw_res` và bỏ qua kind −1.
- **Tham chiếu:** `WR:webrender_api/src/display_list.rs:1237` (item tự đủ, không trỏ ngược về DOM).
- **Test:**
  - `pai_finalize_text_params`: `<p>a<b>b</b></p>` → item chữ thứ hai có `(fparams / 256) % 4096 == 700` và `fsize == 16.0`.
  - `pai_finalize_pixels_equal`: trang có `<input>`, một `<img>` 4×4 dựng sẵn trong `Images`, một `<img alt=x width=40 height=20>` không có trong `Images` (ca 6 lệnh), một ảnh nền. Raster trước và sau `pai_finalize` cho framebuffer giống nhau từng pixel.
- **Xong khi:** 2 test qua; dump Wikipedia và một trang form giống trước.
- **Rủi ro:** placeholder đọc trạng thái từ doc (caret, focus). Lùi: `ponytail:` giữ item kind 2 kèm `node`, compositor vẽ khung xám; nâng cấp ở đợt sau.

#### 3.4 Định dạng word của DisplayList (`src/dlbytes.fer`)
- **Phụ thuộc:** 3.2
- **Ước lượng:** 10 giờ
- **File:** tạo `src/dlbytes.fer`; khai `mod dlbytes;` cạnh `mod paint;` của package engine (vị trí khai module chưa kiểm).
- **Thiết kế** (định dạng dùng chung cho 3.6, 3.8, 3.11). Đơn vị là word 8 byte vì `Vec<T>` của Ferra là một slot mỗi phần tử:
  - Helper:
    ```
    pub fn dlb_pack(lo: i64, hi: i64) -> i64     // hi*4294967296 + (lo & 4294967295)
    pub fn dlb_lo(w: i64) -> i64                 // 32 bit thấp, có dấu
    pub fn dlb_lo_u(w: i64) -> i64               // 32 bit thấp, không dấu
    pub fn dlb_hi(w: i64) -> i64                 // (w - (w & 4294967295)) / 4294967296
    pub fn dlb_fx(v: f64) -> i64                 // (v*64.0).round(), kẹp ±2147483647
    pub fn dlb_unfx(v: i64) -> f64
    ```
  - Bản ghi. Word 0 = `pack(kind + flags*256 + len*65536, clip_key)`; `len` tính cả header, tối đa 65535; flags bit 1 = multiply. Word 1 = `pack(effect_key, alpha8)`. Toạ độ là fx, tương đối gốc chunk.

    | kind | Tên | Từ word 2 | len |
    |---|---|---|---|
    | 1 | K_RECT (kind DL 0 và 4) | (x,y); (w,h); (color, fx radius); (extra, 0) | 6 |
    | 3 | K_TEXT | (x, baseline); (w, fx fsize); (color, fparams); (extra, ncp); rồi ⌈ncp/2⌉ word, mỗi word 2 code point | 6 + ⌈ncp/2⌉ |
    | 4 | K_MARKER (kind DL 3) | (x,y); (h, shape); (color, 0) | 5 |
    | 5 | K_IMAGE (kind DL 6) | (x,y); (w,h); (res_id, filter); (fx radius, 0) | 6 |
    | 6 | K_REF | tên chunk con (i64) | 3 |

  - Khóa ổn định giữa các khung: key của nút spatial/clip/effect = `node` của box tạo ra nút (node id chỉ tăng, dom.fer:78-91). Đặc biệt: −2 viewport, −3 root scroll; clip −1 = không clip; effect −1 = gốc. Hai nút cùng bảng có cùng node (ví dụ box vừa fixed vừa cuộn tạo hai nút spatial) thì nút thứ j sau nút đầu (j = 1..63, đếm theo thứ tự trong bảng, bỏ qua entry `box_id == -2` của 3.22) dùng `-(1000 + node·64 + j)`. Không dùng chỉ số bảng, vì chỉ số đổi giữa các khung. Khoá đi trong `pack` 32 bit có dấu nên khoá phụ cần `node < 2^25`. `ponytail:` j > 63 hoặc node ≥ 2^25 thì kẹp và log `dlb key-overflow`; hậu quả là hai nút trùng khoá, offset cuộn dính nhau. Nâng cấp: khoá 64 bit riêng một word.
  - Hash chunk và resource: `h1 = (h1*131 + norm(w, P1)) % P1` với P1 = 1000000007; `h2 = (h2*137 + norm(w, P2)) % P2` với P2 = 998244353; `norm(w, P) = ((w % P) + P) % P`; kết quả `h1*1000000000 + h2`. Không tràn i64.
  - Bảng. Mỗi mục có số word cố định, nằm trong vùng transfer:

    | Bảng | word/mục | Nội dung |
    |---|---|---|
    | Chunk | 8 | name; hash; pack(len, data_off hoặc −1 = dùng lại bản compositor đang giữ); origin pack(fx x, fx y); bounds pack(fx x, fx y); bounds pack(fx w, fx h) (toạ độ tài liệu tuyệt đối); pack(sp_key, clip_in); pack(effect_in, flags: 1 sprite, 2 nội dung scroller) |
    | Spatial | 10 | key; pack(kind, parent_key); pack(x,y); pack(w,h); pack(cw,ch); pack(cb_x,cb_y); pack(cb_w,cb_h); pack(ins_t,ins_b); pack(ins_l,ins_r); pack(ins_auto, 0) |
    | Clip | 4 | key; pack(parent_key, sp_key); pack(x,y); pack(w,h) |
    | Effect | 4 | key; pack(parent_key, round(opacity·65536)); pack(owner_chunk, 0); 0 |
    | Resource | 5 | res_id; hash; pack(w,h); pack(data_off hoặc −1, words); 0 |

  - Header của message 118 `DisplayListUpdate`, 14 word, đi trong ring: frame_id; doc_gen; flags (1 có wheel listener, 2 có scroll listener, 4 reset toàn bộ, 8 còn phần sau); root_chunk; pack(n_chunks, table_off); pack(n_sp, sp_off); pack(n_cl, cl_off); pack(n_ef, ef_off); pack(n_res, res_off); pack(fx doc_w, fx doc_h); canvas; words_used; part.
  - Hàm:
    ```
    pub struct DlbKeys { sp_key: Vec<i64>, cl_key: Vec<i64>, ef_key: Vec<i64> }   // theo chỉ số bảng của DL
    pub fn dlb_put_record(out: &mut Vec<i64>, dl: &DisplayList, i: i32, ox: f64, oy: f64, keys: &DlbKeys) -> i32
    pub fn dlb_record_len(w0: i64) -> i32
    pub fn dlb_check_chunk(words: &Vec<i64>, off: i64, len: i64) -> bool   // kind hợp lệ, len ≥ 3, không vượt chunk
    pub fn dlb_hash(words: &Vec<i64>, off: i64, len: i64) -> i64
    ```
- **Các bước:** 1) helper và test; 2) `dlb_put_record` cho 5 kind; 3) `dlb_check_chunk`, `dlb_hash`; 4) ghi 5 bảng; 5) hàm đọc ngược `dlb_get_*` cho 3.5 và test.
- **Tham chiếu:** `LBC:display_list/tape.rs:17-30` (header 8 byte), `LBC:display_list/commands.rs:20`, `LBC:display_list/chunks.rs:9`, `LBC:ipc_types.rs:70-78`; `WR:webrender_api/src/display_list.rs:117`.
- **Test:**
  - `dlb_pack_roundtrip`: lo = −5, hi = 7 → đọc lại −5 và 7; `dlb_lo_u(dlb_pack(-1, 0)) == 4294967295`.
  - `dlb_record_roundtrip`: mỗi kind ghi rồi đọc lại đúng toạ độ ±1/64.
  - `dlb_hash_stable`: cùng chunk hai lần → cùng hash; đổi một màu → hash khác.
  - `dlb_check_rejects_bad_len`: len = 2, hoặc vượt cuối chunk → false.
- **Xong khi:** 4 test qua trên Linux (`ferra test`, không cần Win32).
- **Rủi ro:** toạ độ vượt ±33 triệu px tràn fx 32 bit. Chấp nhận và kẹp; trang cao như vậy không thực tế.

#### 3.5 Raster từ store (`src/dlraster.fer`)
- **Phụ thuộc:** 3.3, 3.4
- **Ước lượng:** 14 giờ
- **File:** tạo `src/dlraster.fer`; sửa `shell-windows/src/main.fer` `sh_raster` :1447-1490 ở bước 6.
- **Thiết kế:**
  ```
  pub struct DlStore {
      arena: Vec<i64>, dead_words: i64,
      ck_name: Vec<i64>, ck_hash: Vec<i64>, ck_off: Vec<i64>, ck_len: Vec<i64>,
      ck_ox: Vec<f64>, ck_oy: Vec<f64>, ck_bx: Vec<f64>, ck_by: Vec<f64>, ck_bw: Vec<f64>, ck_bh: Vec<f64>,
      ck_sp: Vec<i32>, ck_cl: Vec<i32>, ck_ef: Vec<i32>, ck_flags: Vec<i32>, ck_live: Vec<i32>,
      by_name: HashMap<String, i32>, root: i32,
      sp: SpatialNode, sp_key: Vec<i64>, sp_by_key: HashMap<String, i32>,
      cl: ClipNode, cl_key: Vec<i64>, cl_by_key: HashMap<String, i32>,
      ef: EffectNode, ef_key: Vec<i64>, ef_owner: Vec<i64>, ef_by_key: HashMap<String, i32>,
      off_x: Vec<f64>, off_y: Vec<f64>,     // offset cuộn theo chỉ số sp (chỉ kind 1)
      res: DlRes, res_by_id: HashMap<String, i32>,
      doc_w: f64, doc_h: f64, canvas: i64,
  }
  pub fn dls_from_list(dl: &DisplayList, res: &DlRes) -> DlStore
  pub fn dlr_tile(st: &DlStore, font: &Font, tx: i32, ty: i32, s: f64,
                  scratch: &mut Framebuffer, out: &mut Vec<i64>, out_off: i64) -> bool
  pub fn dlr_sticky_offset(view_lo: f64, view_hi: f64, ins_lo: f64, ins_hi: f64,
                           lo_auto: bool, hi_auto: bool, b_lo: f64, b_hi: f64,
                           cb_lo: f64, cb_hi: f64) -> f64
  ```
  - Hằng: `DLR_TILE = 256`, `DLR_TILE_WORDS = 32768` (2 px/word), `DLR_POOL = 4`.
  - Tile (tx, ty) phủ vùng thiết bị [tx·256, tx·256+256) × [ty·256, ty·256+256) của nội dung root scroll, tức toạ độ tài liệu nhân `s`.
  - Offset của một item = tổng offset các sp tổ tiên kind 1, **trừ** sp1 (tile nằm trong không gian tài liệu). Sticky trong scroller lồng cộng `dlr_sticky_offset`. Item có tổ tiên sp kind 2 (fixed), hoặc kind 3 nằm thẳng dưới sp1, thì bỏ qua: chúng vẽ ở sprite (3.15).
  - Công thức sticky trên một trục: `top = max(0, view_lo + ins_lo − b_lo)`, kẹp `≤ max(0, cb_hi − b_hi)`; `bottom = min(0, view_hi − ins_hi − b_hi)`, kẹp `≥ min(0, cb_lo − b_lo)`. Có cả hai mà top khác 0 thì lấy top.
  - Opacity nhóm. Vào effect e (opacity o < 1): chép vùng `bounds(e) ∩ tile` của scratch vào một ô pool; vẽ nội dung thẳng lên scratch. Ra khỏi e: `cur = saved·(1−o) + cur·o` từng kênh. Chỗ nhóm không vẽ thì `cur = saved`, nên kết quả không đổi. Lồng sâu hơn 4 thì nhân alpha từng item (`ponytail:`; nâng cấp: pool động).
  - Multiply (flag 1): `dst = dst·src/255` từng kênh.
  - Đóng gói pixel vào `out[out_off..]`, 2 px/word, px chẵn ở 32 bit thấp, cùng cách đổi pixel mà `sh_raster` (main.fer:1447-1490) dùng cho DIB.
  - Trả `false` nếu gặp glyph mà `fnt_gdi_get` trả −1 (font.fer:459). Tile đó giữ trạng thái pending và được vẽ lại ở khung sau.
- **Các bước:**
  1. `dls_from_list`: encode DL theo 3.4 vào `arena` (task này chỉ có một chunk gốc; 3.6 mới chia), chép bảng.
  2. Duyệt chunk đệ quy qua K_REF, sâu tối đa 64; bỏ chunk con không giao tile (theo `ck_b*`).
  3. Vẽ từng record bằng `pai_fill_rect` (:488), `pai_glyph` (:638), `pai_marker_shape` (:893), `pai_draw_res`; dịch toạ độ về gốc tile và nhân `s`.
  4. Clip: giao chuỗi clip (rect cộng offset của sp của clip đó) với tile.
  5. Effect bằng pool; multiply.
  6. Khi `dlr_tile_matches_legacy` qua: đổi đường FBSH của renderer sang `dls_from_list` + `dlr_tile` theo dải, xoá phần raster trùng trong `sh_raster`. Còn đúng một đường raster.
- **Tham chiếu:** `LBC:display_list/tiles.rs:12`; `WR:webrender/src/spatial_node.rs:581` (`calculate_sticky_offset`); `WR:webrender/src/picture.rs:4208` (opacity là composite mode của picture).
- **Test:**
  - `dlr_group_opacity_overlap`: nền trắng; effect 0.5 chứa rect đỏ 4×4 rồi rect xanh dương 2×2 chồng lên → pixel chồng = (127|128, 127|128, 255) ±1. Vẽ kiểu alpha từng item sẽ cho (127, 63, 191); test khẳng định không ra giá trị đó.
  - `dlr_tile_matches_legacy`: Wikipedia fixture, tile (0,0)…(3,3) ở s = 1 so với raster cũ → ≥ 99.9% pixel trùng.
  - `dlr_sticky_offset_cases`: chưa chạm ngưỡng → 0; cuộn quá ngưỡng 50 → 50; chạm đáy cb → kẹp 30.
  - `dlr_multiply`: (200,200,200) nhân (255,255,0) → (200,200,0).
- **Xong khi:** 4 test qua; một tile 256×256 toàn chữ của Wikipedia raster ≤ 3 ms (đo trong test bằng `monotonic_nanos`, trung vị 10 lần).
- **Rủi ro:** tile > 3 ms làm cuộn nhanh lộ ô trống. Lùi: 3.12 tô màu `canvas` cho ô chưa có; xem thêm mục Rủi ro lớn.

#### 3.6 Chia chunk theo nội dung
- **Phụ thuộc:** 3.3, 3.4
- **Ước lượng:** 12 giờ
- **File:** sửa `src/dlbytes.fer` (thêm `DlbChunks`, `dlb_mark_chunks`, `DlbFrame`, `dlb_encode`). Đọc `dl.box_lo/mid/hi` (3.2) và liên kết cây `lay.parent/first_child/next_sibling` (`layout.fer:39-116`).
- **Thiết kế:**
  - Một chunk chỉ có **một** nút spatial, vì record không mang khóa spatial (3.4). Box là gốc chunk khi thoả một trong các điều:
    1. box gốc mà `pai_build` walk đầu tiên (`paint.fer:106-114`);
    2. box tạo nút spatial: fixed, sticky, scroller (3.2 bước 3-4). Chunk của fixed, và của sticky nằm thẳng dưới sp1, có flag 1 (sprite);
    3. theo trọng số: `wt(b) = box_hi[b] − box_lo[b]`; b là gốc khi `0 < wt(b) ≤ DLB_CHUNK_W` (= 256) và `wt(lay.parent[b]) > 256`.
  - Box anon, box có `node < 0`, box chưa walk (`box_lo == -1`) không làm gốc. Hai box cùng `node` thì box sau không làm gốc (gộp vào chunk cha).
  - Mỗi gốc b có phần 0 = dải `[box_lo, box_hi)`, tên `node·2`. Scroller có thêm phần 1 = dải `[box_mid, box_hi)` (nội dung, dưới nút scroll của nó), tên `node·2 + 1`, nằm trong phần 0 ở vị trí `box_mid`. Nền và viền của scroller ở `[lo, mid)` thuộc phần 0, dưới spatial của cha.
  - Chunk −10 là dấu tìm kiếm: các K_RECT flag multiply, toạ độ tài liệu (gốc 0,0), dưới sp1. Chunk gốc thêm `K_REF(−10)` ở cuối khi có dấu. Đây là bản thay `sh_draw_find_marks` (main.fer:3585-3610).
  - Gốc chunk = `(lay.x[b], lay.y[b])`. Box dời mà không đổi nội dung thì byte chunk giữ nguyên, hash giữ nguyên, nên không gửi lại dữ liệu.
  ```
  pub struct DlbChunks {
      box_id: Vec<i32>, part: Vec<i32>, name: Vec<i64>, sp: Vec<i32>, flags: Vec<i32>,
      lo: Vec<i32>, hi: Vec<i32>,       // dải item chứa dữ liệu
      plo: Vec<i32>, phi: Vec<i32>,     // dải chiếm chỗ trong chunk cha; bằng lo/hi, chỉ 3.22 làm khác
      parent: Vec<i32>, kids: Vec<i32>, kid_lo: Vec<i32>, kid_n: Vec<i32>,   // con theo dạng CSR, sắp theo plo
  }
  pub struct DlbFrame {
      words: Vec<i64>,                  // dữ liệu chunk + resource + 5 bảng; chép nguyên khối vào xfer
      hdr: Vec<i64>,                    // 14 word header của 118 (3.4)
      names: Vec<String>, hashes: Vec<i64>,   // chunk và resource có gửi dữ liệu; thành `sent` khi có 13
      n_data: i32,                      // = chunks_sent
  }
  pub fn dlb_mark_chunks(dl: &DisplayList, lay: &Layout) -> DlbChunks
  pub fn dlb_encode(dl: &DisplayList, ch: &DlbChunks, lay: &Layout, res: &DlRes,
                    sent: &HashMap<String, i64>, reset: bool, out: &mut DlbFrame)
  ```
  - Khóa của `sent`: tên chunk ở dạng thập phân, resource là `"r" + res_id`. Giá trị là hash.
- **Các bước:**
  1. `dlb_mark_chunks`: DFS theo `first_child/next_sibling` từ box gốc, giữ một stack chunk hiện tại; áp 3 luật; ghi `parent`. Sắp con của mỗi chunk theo `plo` (sắp chèn; mỗi chunk ít con).
  2. `dlb_encode`, duyệt chunk theo thứ tự trước:
     - đi `i` từ `lo` tới `hi`. Gặp `plo` của con kế tiếp thì ghi `K_REF(name)` rồi nhảy tới `phi`. Bỏ item kind −1. Item khác ghi bằng `dlb_put_record` với gốc của chunk;
     - kiểm mọi item của chunk có cùng `spatial_id`; sai thì `panic!` trong test và log `dlb spatial-mix` khi chạy;
     - hash bằng `dlb_hash`. `sent[name] == hash` và không `reset` thì ghi bảng với `data_off = -1`, không chép dữ liệu.
  3. Bounds của chunk = hợp rect các item trong `[lo, hi)`, kể cả của con, theo toạ độ tài liệu chưa cuộn (3.22 thay bước này).
  4. Resource tương tự chunk. Ghi 5 bảng và header (`words_used`, `root_chunk`, `doc_w/h`, `canvas`).
- **Tham chiếu:** `LBC:display_list/chunks.rs:9`; `WR:webrender/src/tile_cache.rs:115`, `:229` (chia nội dung theo spatial node để cache).
- **Test:**
  - `dlb_chunk_reuse_after_insert`: 100 `<div>`, mỗi div 3 `<p>`. Encode lần 1, coi mọi chunk là đã gửi. Chèn một `<p>` vào div 0, layout và encode lại → ít nhất 95% chunk có `data_off = -1` (99 trên 101).
  - `dlb_chunk_tree_complete`: trên Wikipedia fixture, mỗi item kind ≥ 0 nằm trong đúng một chunk; mọi `K_REF` trỏ tới tên có trong bảng; không có vòng; khoá trong mỗi bảng sp, cl, ef không trùng (luật khoá 3.4).
- **Xong khi:** 2 test qua. Wikipedia fixture cho từ 20 tới 3000 chunk. Encode đủ (không dùng lại) ≤ 4 ms, trung vị 10 lần.
- **Rủi ro:**
  - Toạ độ tương đối lệch 1/64 px do làm tròn sau khi dời, làm hash đổi. Ít gặp; chỉ tốn gửi lại, không sai hình.
  - `ponytail:` một gốc trọng số là một cây con, nên 1000 `<li>` anh em thành 1000 chunk nhỏ. Bảng chunk 8 word/mục vẫn nhỏ. Nâng cấp: gom anh em nhỏ liền nhau thành một chunk.

#### 3.7 Shared memory và hai ring SPSC cho compositor
- **Phụ thuộc:** không (dùng `shm_create`, `shm_open`, `shm_map` của `ipcwin.fer` đợt 1, chữ ký chưa kiểm)
- **Ước lượng:** 10 giờ
- **File:**
  - sửa `shell-windows/src/ipc.fer` (thuần): hằng, `ring_plan`, tên message;
  - sửa `shell-windows/src/ipcwin.fer`: `comp_shm_create`, `ring_write`, `ring_read`, `comp_xfer_addr`;
  - sửa `shell-windows/src/proc.fer`: `RendererProc` thêm `comp_shm`, `comp_addr`, `comp_evt`, `comp_cevt`; truyền handle cho renderer;
  - sửa `shell-windows/src/renderer.fer`: đọc `--comp-shm=`, `--comp-evt=`, `--comp-cevt=`.
- **Thiết kế:**
  - Mỗi renderer có một vùng shm riêng cho compositor, tách khỏi pipe của host. Browser tạo bằng `CreateFileMappingW(INVALID_HANDLE_VALUE, sa_inherit, PAGE_READWRITE, 0, 8519744)`, kèm 2 event auto-reset kế thừa được: `comp_evt` (renderer báo compositor), `comp_cevt` (compositor báo renderer). Giá trị handle truyền qua dòng lệnh.
  - Bố cục (byte):

    | Offset | Nội dung | Ai ghi |
    |---|---|---|
    | 0 | magic `pack(0x33434246 'FBC3', 1)` | browser |
    | 8 | r2c head | renderer |
    | 16 | r2c tail | compositor |
    | 24 | c2r head | compositor |
    | 32 | c2r tail | renderer |
    | 64 | ring r2c, 8192 word | renderer |
    | 65600 | ring c2r, 8192 word | compositor |
    | 131136 | xfer, 1048576 word (8 MiB) | renderer, chỉ khi không busy |
    | 8519744 | hết | |

  - Head và tail là bộ đếm word tăng mãi (i64, không quay vòng). Vị trí = `head % 8192`.
  - Message = word `pack(kind, len)` + `len` word payload, `len ≤ 1024`. Không đủ chỗ tới cuối ring thì ghi PAD (`kind 0`, `len` = số word còn lại − 1) rồi viết từ 0.
  - `pub fn ring_plan(head: i64, tail: i64, cap: i64, need: i64) -> i64`: trả −1 nếu không đủ chỗ, ngược lại trả số word PAD cần ghi (0 nếu không cần).
  - `pub fn ring_write(base: i64, which: i32, kind: i64, payload: &Vec<i64>, n: i32) -> bool`: false = ring đầy; người gửi giữ message và thử lại ở vòng sau.
  - `pub fn ring_read(base: i64, which: i32, out: &mut Vec<i64>) -> i32`: trả kind; 0 = rỗng; −1 = dữ liệu hỏng.
  - `pub fn comp_xfer_addr(base: i64) -> i64` = `base + 131136`.
  - Sáu luật đồng bộ (Ferra không có atomic trên địa chỉ, không có `fetch_add`):
    1. Mỗi word chỉ có một bên ghi (cột "Ai ghi").
    2. Bên ghi: ghi payload, rồi word header, rồi `head`. Bên đọc: đọc `head`, rồi dữ liệu tới `head`, rồi ghi `tail`.
    3. `win_peek`/`win_poke` là volatile (win32.fer:64-118) nên compiler không đổi thứ tự. Store 8 byte căn lề trên x86-64 là nguyên tử, và x86 TSO giữ thứ tự store-store, load-load. `ponytail:` đúng trên x86-64. Nâng cấp khi Ferra có atomic trên địa chỉ hoặc khi chạy ARM64: release-store cho head/tail, acquire-load khi đọc.
    4. Sau mỗi lần ghi, `SetEvent` event của bên nhận. Bên nhận đọc hết ring mỗi lần thức, nên không mất tín hiệu (event auto-reset vẫn bật nếu dữ liệu tới lúc đang đọc).
    5. Vùng xfer trao tay một chiều: renderer chỉ ghi khi không busy (chưa có 118 nào chờ 13). Compositor chép xfer ra bộ nhớ riêng rồi mới gửi 13.
    6. Bên đọc kiểm `tail ≤ head ≤ tail + 8192`, `len ≤ 1024`, kind có trong bảng. Sai thì compositor coi renderer như đã crash (3.18); renderer thì thoát.
  - Message (tiếp số của bảng REWRITE :436-469: browser→renderer đang dùng 1-10, renderer→browser 101-116):

    | kind | Tên | Hướng | Payload |
    |---|---|---|---|
    | 11 | `ScrollOffsets` | c→r | req_applied, n (≤ 300), n × (key, fx x, fx y) |
    | 12 | `RenderingOpportunity` | c→r | opp_id, interval_ms, frame_time_ns |
    | 13 | `DisplayListAck` | c→r | frame_id |
    | 14 | `DisplayListResend` | c→r | reason (1 đổi tab, 2 thiếu chunk, 3 compositor khởi động lại) |
    | 15 | `InputWheel` | c→r | fx x, fx y (CSS, viewport), delta_y, delta_x, mods |
    | 117 | `RequestFrame` | r→c | — (`ponytail:` bỏ `max_fps` của REWRITE :234, compositor luôn theo nhịp màn hình; nâng cấp: thêm `max_fps` khi cần giảm nhịp, ví dụ tab nền) |
    | 118 | `DisplayListUpdate` | r→c | header 14 word (3.4) |
    | 119 | `ScrollRequest` | r→c | req_seq, key, mode (0 tuyệt đối, 1 cộng thêm), fx x, fx y, behavior |
    | 120 | `NoFrame` | r→c | opp_id |

- **Các bước:**
  1. `ring_plan` và hằng trong `ipc.fer`, kèm test.
  2. `comp_shm_create` trong `ipcwin.fer`: tạo mapping, 2 event, ghi magic.
  3. `ring_write`/`ring_read` theo 6 luật.
  4. `proc.fer` truyền handle; `renderer.fer` map vùng, kiểm magic, sai thì thoát với log `comp shm-bad`.
- **Tham chiếu:** `LB:Services/Compositor/CompositorWebContentServer.ipc:55` (`update_display_list`), `:130` (`take_pending_async_scroll_updates`), `:132` (`request_rendering_opportunity`), `:133` (`hurry_rendering_opportunity`); `LB:Services/Compositor/CompositorWebContentClient.ipc:12` (`rendering_opportunity`), `:13` (`async_scroll_updates`); `LBC:ipc_types.rs:70-78`; `WR:webrender_api/src/render_api.rs:330`.
- **Test:**
  - `ring_plan_wrap` (thuần): `(8190, 0, 8192, 5) → −1`; `(8190, 8000, 8192, 5) → 2`; `(10, 0, 8192, 5) → 0`.
  - `cmp_msg_roundtrip` (Windows): vùng `win_words_new(8519744)`; ghi rồi đọc xen kẽ 3000 message dài ngẫu nhiên 0..20 word (LCG `x = x*48271 % 2147483647`, hạt 1), qua nhiều vòng wrap; tổng kiểm payload khớp; không lần nào trả −1.
- **Xong khi:** 2 test qua. Renderer khởi động với ba cờ mới và log `comp shm ok`.
- **Rủi ro:** renderer bị chiếm quyền ghi rác vào shm. Luật 6 chặn; mọi chỉ số đọc từ shm đều kiểm trước khi dùng. Renderer chết giữa lúc ghi thì message dở không hiện ra, vì head ghi sau cùng.

#### 3.8 Renderer gửi DisplayList cho compositor
- **Phụ thuộc:** 3.6, 3.7
- **Ước lượng:** 10 giờ
- **File:** sửa `shell-windows/src/renderer.fer` (vòng lặp REWRITE :492-502, chưa kiểm); `src/webhost.fer` (`PassStats.encode_ms`, `chunks_sent`).
- **Thiết kế:**
  ```
  struct CompOut {
      frame_id: i64, busy: bool, reset_next: bool,
      sent: HashMap<String, i64>,                 // compositor đang giữ
      pend_names: Vec<String>, pend_hash: Vec<i64>,   // gửi trong 118 chưa có 13
      has_pending: bool,                          // có DL mới chưa gửi vì đang busy
  }
  ```
  - Gửi: `dlb_mark_chunks` → `dlb_encode(..., &co.sent, co.reset_next, &mut frame)`. Một lần `RtlMoveMemory(comp_xfer_addr(base), win_words_addr(&mut frame.words), words_used*8)` (`win_call3(api.rtl_move_memory, …)`). Rồi `ring_write` 118, `SetEvent(comp_evt)`, `busy = true`, chép `frame.names/hashes` vào `pend_*`. `reset_next = false`.
  - Nhận 13 với `frame_id` khớp: gộp `pend_*` vào `sent`, `busy = false`. Có `has_pending` thì gửi ngay bản mới nhất.
  - Nhận 14: `sent.clear()`, `reset_next = true`, đánh dấu cần vẽ ở 12 tới dù không có damage.
  - Gặp 12 lúc đang busy: giữ DL mới nhất, đặt `has_pending`, trả 120.
  - DL vượt 8 MiB: gửi resource trước thành nhiều phần (header flag 8, `n_chunks = 0`, mỗi phần chờ 13). Riêng chunk vẫn vượt thì log `comp dl-too-big words=` và chuyển tab này sang đường FBSH (bitmap như đợt 1). `ponytail:` không chia chunk qua nhiều phần; nâng cấp: chia theo chunk khi gặp trang thật vượt.
  - Không có timeout. Compositor treo thì renderer đứng ở busy; phát hiện treo là việc của host (đợt 1). Tab nền không nhận 12 nên không vẽ.
- **Các bước:** 1) `CompOut` và hàm thuần `co_on_ack`, `co_on_resend`, `co_after_send`; 2) nối vào vòng lặp renderer; 3) đo `encode_ms`, đếm `chunks_sent`; 4) xử lý vượt cỡ.
- **Tham chiếu:** `LB:Services/Compositor/CompositorWebContentServer.ipc:55` (`update_display_list`); `WR:webrender/src/render_backend.rs:470-475`. Message 13 (ack) là của FerBrowser; ở LB chưa tìm thấy message ack tương ứng (chưa kiểm).
- **Test:** `rnd_compout_ack_flow` (thuần):
  - khung 1: mọi chunk có dữ liệu; ack;
  - khung 2 đổi màu một chunk: đúng 1 chunk có dữ liệu;
  - nhận 14: khung 3 có header flag 4 và mọi chunk có dữ liệu;
  - khung gửi lúc busy: không ghi xfer, `has_pending == true`.
- **Xong khi:** test qua. Trang Wikipedia gửi khung đầu, log `render-pass ... chunks_sent=` khớp số chunk của 3.6.
- **Rủi ro:** quên chép `pend` vào `sent` khi ack, dẫn tới gửi lại toàn bộ mỗi khung. Test bắt được.

#### 3.9 Binding Win32 mới
- **Phụ thuộc:** không
- **Ước lượng:** 3 giờ
- **File:** sửa `shell-windows/src/win32.fer`: `WinApi` :772, `win_require` :978-992, danh sách module :1082-1087, bảng tên :1155-1210 (bảng còn kéo dài, ví dụ `SetDIBitsToDevice` ở :1357), `win_resolve` :1346-1351.
- **Thiết kế:**
  - Thêm `dwm_flush` (dwmapi.dll `DwmFlush`, không bắt buộc: resolve hỏng thì 0, không đưa vào `win_require`); `time_begin_period` (winmm.dll `timeBeginPeriod`); `msg_wait_multi` (user32 `MsgWaitForMultipleObjects`); `screen_to_client` (user32 `ScreenToClient`); `create_event_w`, `set_event` (kernel32) nếu đợt 1 chưa thêm.
  - Hai module mới `dwmapi.dll`, `winmm.dll` vào danh sách :1082-1087.
  - Dùng lại cái đã có: `GetCurrentThreadId` :1159, `WaitForSingleObject` :1177, `PostThreadMessageA` :1201, `PeekMessageW` :1231, `GetDC` :1261, `ReleaseDC` :1267, `SetDIBitsToDevice` :1357.
- **Các bước:** thêm trường vào `WinApi`, tên vào bảng, resolve; `win_require` kiểm các hàm bắt buộc.
- **Tham chiếu:** `LB:Services/Compositor/VSyncScheduler.cpp:661-672` (chờ vblank).
- **Test:** `win_new_bindings_resolve` (Windows): địa chỉ của `timeBeginPeriod`, `MsgWaitForMultipleObjects`, `ScreenToClient` khác 0; `time_begin_period(1)` trả 0.
- **Xong khi:** test qua; shell build được.
- **Rủi ro:** máy không có dwmapi (Server Core). Đã để không bắt buộc; 3.13 rơi về timer.

#### 3.10 Luồng compositor và tách chrome
- **Phụ thuộc:** 3.7, 3.9
- **Ước lượng:** 10 giờ
- **File:**
  - tạo `shell-windows/src/compositor.fer` (`pub fn cmp_main(shared: i64) -> i32`);
  - sửa `shell-windows/src/main.fer`: offset SH_* :44-59, luồng UI :5000-5185 (`win_words_new(256)` ở :5001 → `win_words_new(1024)`; spawn thêm compositor cạnh :5007; WM_PAINT :5033-5040; blit theo SH_SEQ :5140-5144), `sh_dump` :3136 (tách `sh_write_bmp`), `sh_blit` :3051-3103 (dùng lại đoạn BITMAPINFO);
  - sửa `shell-windows/src/host.fer` (vẽ chrome vào buffer đôi; chưa kiểm).
- **Thiết kế:**
  - Ba luồng trong browser: UI (cửa sổ, chuyển input), host (`host::host_main`: chrome, tab, IPC), compositor (`compositor::cmp_main`).
  - Khối chung mở rộng từ 256 lên 1024 byte. Offset mới (byte), mỗi word một bên ghi:

    | Byte | Tên | Ai ghi | Nghĩa |
    |---|---|---|---|
    | 80 | `SH_COMP_TID` | compositor | thread id; 0 = chưa sẵn sàng |
    | 88 | `SH_COMP_GEN` | host | tăng khi đổi tab hoặc renderer mới |
    | 96 / 104 / 112 | `SH_COMP_SHM` / `SH_COMP_EVT` / `SH_COMP_CEVT` | host | địa chỉ map shm và hai event của tab đang hiện |
    | 120 | `SH_COMP_GEN_ACK` | compositor | GEN đã nhận |
    | 128 | `SH_CHROME_LOCK` | UI tạo lúc khởi động | handle mutex như `SH_LOCK` (main.fer:57); host và compositor dùng qua `win_lock`/`win_unlock` |
    | 136 | `SH_CHROME_SEQ` | host | tăng mỗi lần vẽ xong chrome |
    | 144 / 152 | `SH_CHROME_ADDR0` / `SH_CHROME_ADDR1` | host | hai buffer chrome |
    | 160 | `SH_CHROME_FRONT` | host | buffer đã vẽ xong (0/1) |
    | 168 / 176 | `SH_CHROME_W` / `SH_CHROME_H` | host | cỡ buffer (px thiết bị) |
    | 184 | `SH_OVL_N` | host | số rect chrome đè lên trang (≤ 8) |
    | 192-447 | `SH_OVL` | host | 8 × 4 word: x, y, w, h (menu, popup, status, thanh tìm) |
    | 448 / 456 | `SH_COMP_SCROLL_X` / `_Y` | compositor | offset root, fx CSS px |
    | 464 | `SH_COMP_DOC_H` | compositor | cao tài liệu, fx |
    | 472 | `SH_AUTOSCROLL` | host | px mỗi khung từ `--autoscroll` |
    | 480 | `SH_ZOOM` | host | zoom tab (%) |
    | 488-512 | `SH_PAGE_X/Y/W/H` | host | vùng trang trong cửa sổ (px thiết bị) |
    | 520 | `SH_COMP_FLAGS` | host | 1 = chrome đang giữ wheel; 2 = tắt compositor; 4 = UI blit; 8 = host vẽ trang |
    | 528 / 536 | `SH_C_TRACK` / `SH_C_THUMB` | compositor | pack(y, h) của rãnh và con chạy thanh cuộn, để host bắt kéo chuột |
    | 544 | `SH_CHROME_T` | host | `monotonic_nanos()/1000000` lúc vẽ xong chrome; đo `chrome_lag_ms` |
    | 552 | `SH_PZOOM` | host | tỉ lệ px thiết bị trên CSS px, % (= sc·zoom/100) |
    | 560 | `SH_COMP_FRAME` | compositor | số khung đã blit |
    | 568 | `SH_COMP_PERF` | host | mức `--perf-log` |

  - Message luồng gửi compositor (`PostThreadMessageA` tới `SH_COMP_TID`): `CMP_SCROLL_TO = 32789` (wparam fx y, lparam fx x), `CMP_SCROLL_BY = 32790`, `CMP_WAKE = 32791`, `CMP_WHEEL = 32792` (wparam delta, lparam x + y·65536, toạ độ client). Ở `aade22d`, 32768 chỉ dùng làm mặt nạ phím (main.fer:4213, :4254, :4374); grep lại sau đợt 1 trước khi dùng.
  - `cmp_main`: gọi `PeekMessageW` một lần để tạo hàng đợi message, rồi mới ghi `SH_COMP_TID` (post trước đó sẽ hỏng). Tạo `Font` riêng (cache glyph không an toàn đa luồng; tạo như `sh_app_main` :4745). `timeBeginPeriod(1)`.
  - Chrome: host vẽ chrome vào buffer đôi cỡ cả cửa sổ, 2 px/word như DIB. Vẽ vào buffer `1 − FRONT`, rồi dưới `SH_CHROME_LOCK` đặt `FRONT`, tăng `SEQ`, ghi `CHROME_T`, mở khóa, post `CMP_WAKE`. Compositor giữ khóa trong lúc chép từ `FRONT`, nên host không đổi buffer giữa chừng.
  - Flag 8 (host vẽ trang vào vùng trang của buffer chrome) dùng cho: bước chuyển tiếp trước khi có 3.11-3.12, trang lỗi khi renderer crash, và `--no-compositor` (lúc đó host công bố buffer chrome làm `SH_FB_ADDR`, luồng UI blit như hiện nay).
  - Compositor có framebuffer đôi cỡ cửa sổ. Hợp thành vào buffer sau; dưới `SH_LOCK` công bố `SH_FB_ADDR/W/H` (cho dump); tự blit bằng `GetDC`/`SetDIBitsToDevice`/`ReleaseDC`; tăng `SH_COMP_FRAME`.
  - WM_PAINT ở luồng UI (:5033-5040): `BeginPaint`/`EndPaint` rồi post `CMP_WAKE` để compositor blit lại cả cửa sổ. Với `--comp-ui-blit`: UI blit, giữ `SH_LOCK` suốt lúc gọi `SetDIBitsToDevice`.
  - Dump: tách phần ghi BMP của `sh_dump` (:3136) thành `sh_write_bmp(path, addr, w, h)`. Khi có compositor, chờ `SH_COMP_FRAME` tăng 2 lần (tối đa 200 ms) rồi đọc `SH_FB_ADDR` dưới `SH_LOCK`.
- **Các bước:**
  1. Offset mới và khối 1024 byte.
  2. `cmp_main` ở bước chuyển tiếp: chép buffer chrome (flag 8 bật), blit, đếm khung, log `comp fps=`.
  3. Host vẽ chrome vào buffer đôi.
  4. Luồng UI: spawn, WM_PAINT, `--comp-ui-blit`, `--no-compositor`.
  5. Dump.
- **Tham chiếu:** `LB:Services/Compositor/CompositorPresentationServer.ipc:9`; `SV:components/paint/painter.rs:788`.
- **Test:**
  - `cmp_shared_offsets_disjoint` (thuần): mọi offset mới khác nhau, chia hết cho 8, nằm trong [80, 1024).
  - Tay, hai lần chạy cùng `-Work C:\t\c`:
    1. `drive-bg.ps1 -Work C:\t\c -Url <Wikipedia fixture> -Extra "--no-compositor" -Steps "wait:3000;dump:old"`;
    2. `drive-bg.ps1 -Work C:\t\c -Url <Wikipedia fixture> -Extra "--perf-log=1" -Steps "wait:3000;dump:new;cmpimg:old,new"`.
    Lần 2 có dòng `comp fps=` trong `C:\t\c\run.log` và in `cmpimg ... pct=` ≤ 0.10.
- **Xong khi:** test qua; cửa sổ vẽ đúng chrome và trang ở bước chuyển tiếp; đổi cỡ cửa sổ không làm crash.
- **Rủi ro:** GDI gọi từ luồng không sở hữu cửa sổ. `GetDC` trên cửa sổ của luồng khác được phép, nhưng nếu thấy rách hình hoặc lỗi thì dùng `--comp-ui-blit`.

#### 3.11 DlStore phía compositor: nhận khung, tính damage
- **Phụ thuộc:** 3.4, 3.5, 3.10
- **Ước lượng:** 10 giờ
- **File:** sửa `src/dlraster.fer` (`DlStore` đã có từ 3.5).
- **Thiết kế:**
  ```
  pub struct DmgList { x: Vec<f64>, y: Vec<f64>, w: Vec<f64>, h: Vec<f64> }   // toạ độ tài liệu; quá 32 rect thì gộp thành một rect bao
  pub fn dls_apply(st: &mut DlStore, words: &Vec<i64>, hdr: &Vec<i64>, dmg: &mut DmgList) -> i32
      // 0 ok; 1 thiếu chunk/resource đã hứa có (gửi 14 reason 2); 2 hỏng (coi như renderer crash)
  pub fn dls_scroller_at(st: &DlStore, x: f64, y: f64) -> i32      // sp kind 1 trong cùng chứa điểm viewport; không có thì sp1
  pub fn dls_clamp(st: &DlStore, sp: i32, x: f64, y: f64) -> (f64, f64)   // kẹp vào [0, cw − w] × [0, ch − h]
  pub fn dls_set_offset(st: &mut DlStore, sp: i32, x: f64, y: f64, dmg: &mut DmgList) -> bool
  ```
  - `words` là bản compositor đã chép ra từ xfer (3.13), không phải bộ nhớ shm.
  - Luật damage:
    - chunk mới, bị bỏ, hoặc đổi hash: bounds cũ ∪ bounds mới;
    - chunk chỉ đổi gốc: bounds cũ ∪ bounds mới;
    - rect của clip đổi: rect cũ ∪ rect mới;
    - opacity của effect đổi: bounds của chunk chủ (`owner_chunk`);
    - nút scroll đổi rect hoặc cw/ch: scrollport;
    - chunk nằm trong scroller lồng: cắt damage theo scrollport của scroller đó;
    - resource đổi, hoặc header có flag 4: cả trang. `ponytail:` resource đổi thì vẽ lại cả trang; nâng cấp: giữ danh sách chunk dùng mỗi resource.
  - Offset cuộn giữ theo khóa spatial qua các khung (chỉ số bảng đổi, khóa thì không).
- **Các bước:**
  1. Kiểm header: `n × cỡ mục + off ≤ words_used ≤ words.len()`, `root_chunk` có trong bảng. Mọi chỉ số kiểm trước khi dùng. Compositor không được panic, vì panic là thoát cả browser (exit 101).
  2. Resource: `data_off = -1` thì phải có sẵn cùng hash, không thì trả 1. Có dữ liệu thì chép vào `st.res`.
  3. Chunk: tương tự; chunk có dữ liệu thì `dlb_check_chunk` rồi chép vào cuối `arena`; bản cũ cộng vào `dead_words`.
  4. Chunk cũ không còn trong bảng: `ck_live = 0`, tính damage.
  5. Thay bảng sp/cl/ef, ánh xạ lại offset theo khóa.
  6. `dead_words > arena.len()/2` thì nén arena: chép các chunk sống sang Vec mới, sửa `ck_off`.
- **Tham chiếu:** `LB:Services/Compositor/Rust/src/presenting/damage.rs:7`, `:162-219`; `WR:webrender/src/render_backend.rs:1422`.
- **Test:**
  - `dls_damage_one_chunk`: trang 100 div của 3.6; đổi màu một `<p>` trong div 5 → damage đúng 1 rect, bằng bounds của chunk div 5.
  - `dls_missing_chunk_requests_resend`: bảng có `data_off = -1` cho tên chưa có → trả 1, store giữ nguyên khung cũ.
  - `dls_scroller_at_nested`: hộp cuộn trong hộp cuộn → điểm trong hộp trong trả sp của hộp trong; điểm ngoài trả sp1.
  - `dls_apply_fuzz`: 2000 lần lật ngẫu nhiên 1-8 word của một khung hợp lệ (LCG như 3.7) → luôn trả 0, 1 hoặc 2, không panic.
- **Xong khi:** 4 test qua.
- **Rủi ro:** quên kiểm một chỉ số dẫn tới panic. Fuzz test là lưới an toàn; review riêng mọi chỗ đọc `words[...]`.

#### 3.12 Tile và hợp thành
- **Phụ thuộc:** 3.5, 3.11
- **Ước lượng:** 12 giờ
- **File:** sửa `shell-windows/src/compositor.fer`.
- **Thiết kế:**
  ```
  struct TileCache {
      tx: Vec<i32>, ty: Vec<i32>, valid: Vec<bool>, pending: Vec<bool>, last_use: Vec<i64>,
      px: Vec<i64>,                   // n·32768 word, cấp bằng win_words_new(n·262144)
      by_pos: HashMap<String, i32>,   // "tx,ty" → slot
      s: f64,                         // tỉ lệ lúc raster = SH_PZOOM/100
  }
  fn cmp_segments(y0: i64, h: i64) -> Vec<i64>   // chia dải dọc thiết bị thành bộ 4 (ty, y_trong_tile, y_ra, số_dòng)
  ```
  - Tile phủ nội dung root scroll (3.5). Số slot = `max(64, (cols+1)·(rows+3))`, với cols, rows là số tile phủ vùng trang. Cửa sổ 1920×1080 cần khoảng 72 slot, tức khoảng 18 MiB. Thiếu slot thì bỏ tile dùng lâu nhất (LRU theo `last_use`).
  - Damage từ `dls_apply`, `dls_set_offset` (scroller lồng) nhân `s` rồi đổi thành dải tile → `valid = false`. Đổi `s` (zoom, DPI) thì bỏ hết.
  - Ngân sách raster 6 ms mỗi khung (`monotonic_nanos`): tile thấy được trước, từ trên xuống; rồi một hàng đón trước theo chiều đang cuộn. `dlr_tile` trả false thì `pending = true`, thử lại khung sau.
  - Thứ tự hợp thành vào framebuffer:
    1. chrome: các hàng ngoài vùng trang, chép từ buffer chrome dưới `SH_CHROME_LOCK`, chỉ khi `SH_CHROME_SEQ` đổi hoặc framebuffer vừa đổi cỡ;
    2. tile: mỗi đoạn hàng một lần `RtlMoveMemory`, theo `cmp_segments` và cột tương ứng; tile chưa có thì tô màu `canvas`;
    3. sprite fixed/sticky (3.15);
    4. thanh cuộn: cùng công thức với `sh_compose` (main.fer:2992-3006); công bố `SH_C_TRACK`, `SH_C_THUMB`. `ponytail:` góc vuông; nâng cấp: bo góc như cũ;
    5. các rect `SH_OVL` chép từ buffer chrome đè lên trên (status :3007-3035, overlay :3036-3044 nay do host vẽ vào buffer chrome).
  - Chỉ hợp thành khi có thay đổi: damage, offset, `CHROME_SEQ`, sprite dời, đổi cỡ.
- **Các bước:** 1) `cmp_segments` và test; 2) `TileCache` + LRU; 3) raster theo ngân sách; 4) hợp thành 5 lớp; 5) bỏ flag 8 cho tab có DL (host thôi vẽ trang).
- **Tham chiếu:** `LB:Services/Compositor/Rust/src/presenting/tiles.rs:383-430`; `LBC:display_list/tiles.rs:12`; `WR:webrender/src/picture.rs:43-49`, `:382`, `:749`; `SV:components/paint/painter.rs:999-1007`.
- **Test:**
  - `tile_rows_copy`: `cmp_segments(300, 1000)` → `[(1,44,0,212), (2,0,212,256), (3,0,468,256), (4,0,724,256), (5,0,980,20)]`.
  - `tile_lru_evicts_oldest` (thuần, 3 slot): dùng (0,0), (0,1), (0,2), lại (0,0), rồi xin (0,3) → slot của (0,1) bị lấy.
- **Xong khi:** 2 test qua. Ở 1920×1080, khi cuộn mà mọi tile đã có, `comp ... compose_ms=` ≤ 4 (lấy max của từng giây, `logstat.ps1 -Field compose_ms`).
- **Rủi ro:** chép theo đoạn hàng tốn nhiều lời gọi (khoảng 1080 × 9 mỗi khung). Lùi: tile rộng 512×256, hoặc `ScrollDC` cho phần đã có trên màn hình.

#### 3.13 Vòng lặp compositor và nhịp khung
- **Phụ thuộc:** 3.10, 3.12
- **Ước lượng:** 12 giờ
- **File:** sửa `shell-windows/src/compositor.fer`, `shell-windows/src/renderer.fer` (vòng lặp REWRITE :492-502), `src/eventloop.fer` (rAF, chưa kiểm); tạo `tests/pages/raf.html`.
- **Thiết kế:**
  - Vòng lặp compositor:
    1. lấy hết thread message (`PeekMessageW`, PM_REMOVE): `CMP_SCROLL_TO/BY`, `CMP_WHEEL`, `CMP_WAKE`;
    2. kiểm `SH_COMP_GEN` (3.18);
    3. đọc hết ring r2c: 117 → `want = true`; 118 → chép `words_used` word từ xfer sang Vec riêng bằng `RtlMoveMemory`, gửi 13, `dls_apply`, `waiting = false`; 119 → 3.14; 120 → `waiting = false`;
    4. autoscroll: cộng `SH_AUTOSCROLL` vào offset root, đổi chiều khi chạm hai đầu;
    5. offset đổi thì ghi `SH_COMP_SCROLL_X/Y`, `SH_COMP_DOC_H`, và gửi **một** message 11 gộp mọi offset đổi trong khung;
    6. `want && !waiting` thì gửi 12 (opp_id tăng, interval_ms, frame_time_ns), `want = false`, `waiting = true`;
    7. raster tile; 8. hợp thành; 9. blit;
    10. chờ: còn việc (đang cuộn, autoscroll, `waiting`, tile pending) thì `DwmFlush()`; rảnh thì `MsgWaitForMultipleObjects(1, [r2c_evt], FALSE, 100, 0x0100)` (QS_ALLPOSTMESSAGE).
  - `DwmFlush` trả lỗi, hoặc 3 lần liền về trong dưới 2 ms (không có DWM, chạy `--bg`, RDP), thì chuyển sang timer: `cmp_pacing_next(last_ns, now_ns, interval_ns) = last + ((now − last)/interval + 1)·interval`, chờ bằng `MsgWaitForMultipleObjects` với timeout tới hạn đó. Log `pacing=dwm|timer`.
  - Renderer:
    - mỗi vòng đọc ring c2r trước, pipe sau;
    - chỉ chạy update the rendering khi nhận 12: rAF với `frame_time_ns` của 12, rồi style, layout, paint khi cần; trả 118, hoặc 120 nếu không có gì mới;
    - gửi 117 một lần khi trở nên bẩn hoặc có rAF; không gửi lại cho tới khi nhận 12;
    - thay "nếu rảnh: Sleep(1)" bằng `WaitForSingleObject(comp_cevt, min(hạn timer JS, 4))`.
  - Cả hai tiến trình gọi `timeBeginPeriod(1)` để timeout 4 ms và `Sleep(4)` của host (main.fer:5157-5159) đúng giờ.
  - `raf.html`: đếm callback rAF trong 5 s kể từ callback đầu, rồi `document.title = 'raf ' + n`. Đọc qua tiêu đề cửa sổ: browser đặt `tab_title + " – FerBrowser"` (main.fer:3187-3192), bước `dump` in tiêu đề này (drive-bg.ps1:38).
- **Các bước:** 1) vòng lặp 10 bước; 2) pacing và fallback; 3) phía renderer; 4) rAF gắn với 12; 5) log `comp` mỗi giây và `comp frame`.
- **Tham chiếu:** `LB:Services/Compositor/VSyncScheduler.h:16`, `VSyncScheduler.cpp:661-672`, `:716`; `LB:Services/Compositor/Rust/src/presenting/pacing.rs:41-54`; `LB:Services/Compositor/CompositorWebContentServer.ipc:132` (`request_rendering_opportunity`, có tham số `maximum_frames_per_second`), `:133` (`hurry_rendering_opportunity`); `LB:Services/Compositor/CompositorWebContentClient.ipc:12` (`rendering_opportunity`).
- **Test:** `cmp_pacing_next_cases`: `(0, 40000000, 16666667) → 50000001`; `(0, 10000000, 16666667) → 16666667`.
- **Xong khi:** test qua. Tay: `drive-bg.ps1 -Work C:\t\r -Url <raf.html> -Extra "--perf-log=1" -Steps "wait:7000;dump:raf"` in `dumped raf title=[raf N – FerBrowser]`, N từ 295 tới 305 trên màn hình 60 Hz (pacing timer: cùng ngưỡng vì interval 16.67 ms). Trang tĩnh: `raf.html` ngừng gọi rAF sau khi đặt title (khoảng giây thứ 6), còn lần chạy dài khoảng 28 s (`-Boot` mặc định 20000 ms ở :4, :29, cộng 7 s và 1.5 s dump), nên `logstat.ps1 -Log C:\t\r\run.log -Match "comp fps=" -Field fps -SkipFirst 10` phải có max ≤ 2 (không vẽ khi rảnh).
- **Rủi ro:** cửa sổ thu nhỏ làm `DwmFlush` về ngay. Fallback timer bắt được; thêm: cửa sổ thu nhỏ thì không gửi 12 (`IsIconic`, chưa có binding, thêm ở 3.9 nếu cần).

#### 3.14 Cuộn bất đồng bộ
- **Phụ thuộc:** 3.13, 3.8
- **Ước lượng:** 14 giờ
- **File:**
  - sửa `shell-windows/src/main.fer`: chuyển input ở luồng UI (:5049-5067), wheel (:4694-4717), `sh_scroll_to` (:2138-2163, gọi từ :3515, :4024, :4174, :4181, :4387-4407, :4710; sau đợt 1 nằm ở `host.fer`/`chrome.fer`);
  - sửa `shell-windows/src/compositor.fer` (`cmp_wheel`, 119);
  - sửa `shell-windows/src/renderer.fer` (11, 119, 112);
  - sửa `src/webhost.fer` (bảng tên :1472, :1474, :1628, :1762; no-op :4864-4866) và `src/webdom.fer` (:1807-1808, :2266-2267, :3314-3320).
- **Thiết kế:**
  - Luồng UI nhận `WM_MOUSEWHEEL`. Nếu không giữ Ctrl (`(wparam & 8) == 0`, như main.fer:4696), `SH_COMP_TID ≠ 0` và `(SH_COMP_FLAGS & 3) == 0`: `ScreenToClient` rồi `PostThreadMessageA(tid, CMP_WHEEL, delta, x + y·65536)`, **không** chuyển cho host. Host bật flag 1 khi mở menu, thanh tìm, danh sách tải (`dl_open`, main.fer:4703).
  - `cmp_wheel`: `d = −delta·72/120·100/SH_ZOOM` CSS px, giữ đúng hành vi hiện tại ở main.fer:4709-4715 (`scroll - delta * 72 / 120 * 100 / sh.zoom`; `zoom` là zoom người dùng, %, main.fer:168, không tính DPI). Tìm `dls_scroller_at`, cộng, kẹp (`dls_clamp`). Header có flag 1 (trang có wheel listener) thì gửi thêm 15. `ponytail:` listener coi như passive, `preventDefault` không chặn được cuộn; nâng cấp: vùng có listener không passive thì chờ renderer trả lời, tối đa 100 ms.
  - `sh_scroll_to` (phím, tìm, kéo thanh cuộn) chỉ post `CMP_SCROLL_TO`. Host đọc vị trí hiện tại từ `SH_COMP_SCROLL_Y` để tính PageDown, Home, End.
  - Renderer giữ offset theo khóa spatial, cùng `req_sent`, `req_applied`. Đặt trong struct host của VM (`vm.host`, tên struct chưa kiểm) để hàm native JS đọc được.
    - Nhận 11: `req_applied < req_sent` thì bỏ phần offset, vì JS vừa yêu cầu cuộn mà compositor chưa làm. Ngược lại cập nhật offset. Chỉ khi trang có listener `scroll` (chính renderer đặt flag 2 trong header 118, 3.4) thì khóa nào đổi mới xếp sự kiện `scroll` và gửi 117; sự kiện chạy ở 12 kế tiếp. Không có listener thì chỉ cập nhật offset, không gửi gì, nên cuộn thuần không sinh 12 (G6).
    - Gửi 112 `ScrollChanged` (REWRITE :465) cho host khi offset root đổi, tối đa 4 lần mỗi giây, cộng một lần khi dừng.
  - JS:
    - `scrollX`/`pageXOffset` (95), `scrollY`/`pageYOffset` (96) ở webdom.fer:1807-1808 trả offset root; `scrollTop`/`scrollLeft` (208/209) ở :2266-2267 trả offset theo node, không có thì 0.
    - `scrollTo`/`scroll` (73; xử lý ở webhost.fer:4864-4866 và webdom.fer:3319-3320): gửi 119 mode 0, `req_seq = ++req_sent`, đồng thời cập nhật offset tại chỗ để script đọc lại thấy ngay. `scrollBy` tách sang mã mới chưa dùng (74-80 đã có chủ; grep bảng tên trước khi chọn), gửi 119 mode 1. Gán `scrollTop` gửi 119 cho khóa của node.
    - `scrollIntoView` (35): lấy `web_node_rect` (webdom.fer:1191, toạ độ tài liệu), gửi 119 mode 0 cho root với y = đỉnh rect.
    - `getBoundingClientRect` (34, :3314-3318): trừ offset root và offset các scroller tổ tiên.
    - `behavior: smooth` làm như instant. `ponytail:` không có cuộn mượt; nâng cấp: compositor nội suy offset.
  - `restore_scroll_y` của `Navigate` (REWRITE :441): sau mỗi 118, renderer gửi 119 tới khi offset khớp hoặc trang tải xong.
  - Compositor nhận 119: kẹp, đặt offset, gửi 11 với `req_applied = req_seq`.
- **Các bước:** 1) định tuyến wheel ở UI; 2) `cmp_wheel` và 11 gộp; 3) phía renderer 11, 112; 4) JS getter/setter; 5) 119 và `restore_scroll_y`; 6) `sh_scroll_to`.
- **Tham chiếu:** `LBC:async_scroll_tree.rs:117`, `:1072`; `LB:CompositorWebContentClient.ipc:12-13`; `WR:webrender_api/src/render_api.rs:330`; `SV:components/shared/paint/lib.rs:330`.
- **Test:** `rnd_offsets_ignored_while_req_pending` (thuần): `req_sent = 1`, nhận 11 với `req_applied = 0` và y = 500 → offset giữ nguyên; nhận 11 với `req_applied = 1` và y = 700 → offset = 700.
- **Xong khi:** test qua; G1 và G6 đạt. `ponytail:` hit test dùng offset của renderer, có thể trễ 1 khung; nâng cấp: Input kèm offset compositor lúc nhận.
- **Rủi ro:** host còn chỗ tự dời trang theo kiểu cũ. main.fer có 21 chỗ dùng `tab_scroll[` (ví dụ :4709); đổi hết sang đọc `SH_COMP_SCROLL_Y`, ghi thì post `CMP_SCROLL_TO`.

#### 3.15 Fixed và sticky do compositor dời
- **Phụ thuộc:** 3.14
- **Ước lượng:** 10 giờ
- **File:** sửa `src/layout.fer:2217`; `shell-windows/src/compositor.fer` (sprite); `src/dlraster.fer` (`dlr_chunk_bw`).
- **Thiết kế:**
  - `layout.fer:2217` chỉ còn `position == 1`. Sticky nằm ở chỗ bình thường trong layout; offset sticky do compositor tính bằng `dlr_sticky_offset` (3.5).
  - Chunk flag 1 (fixed, hoặc sticky thẳng dưới sp1) vẽ thành sprite: raster chunk và con của nó hai lần, nền đen ra B và nền trắng ra W. `T = W − B` từng kênh. Khi hợp thành: `out = B + T·dst/255`. Cách này đúng cho chữ khử răng cưa và opacity.
  - Vị trí: fixed vẽ ở toạ độ của nó trong viewport (layout fixed theo viewport ở offset 0). Sticky vẽ ở `toạ độ tài liệu − offset root + dlr_sticky_offset`, với khung nhìn `[scroll_y, scroll_y + vh]`.
  - Cache sprite theo (tên chunk, hash, s). Tổng tối đa 2M px; vượt thì sprite lớn nhất vẽ thẳng vào tile như nội dung thường (sai khi cuộn, log `comp sprite-cap`). `ponytail:` sprite luôn nằm trên tile, bỏ qua z-index âm; nâng cấp: tách tile thành lớp theo thứ tự vẽ.
  - Sticky trong scroller lồng vẫn vẽ vào tile (3.5 đã cộng offset sticky). Scroller lồng cuộn thì damage cả scrollport.
- **Các bước:** 1) sửa :2217; 2) `dlr_chunk_bw(st, font, ck, s, black, white) -> (B, T)`; 3) cache, hợp thành ở lớp 3 (bước 4 của 3.12); 4) damage khi sprite dời.
- **Tham chiếu:** `LBC:visual_context/mod.rs:187-192`; `WR:webrender/src/spatial_node.rs:581`; `LB:Services/Compositor/Rust/src/presenting/tiles.rs:383-430`.
- **Test:** `sprite_bt_equals_direct`: chunk đỏ opacity .5 trên nền xanh lá (0,255,0) → (127,127,0) ±1; bằng kết quả vẽ thẳng.
- **Xong khi:** test qua. Tay:
  - `drive-bg.ps1 -Url <sticky.html> -Steps "wait:2000;wheel:-14;wait:500;dump:s;pixel:10,10"` in `(204,204,255)`. 14 nấc là 1008 px ở zoom 100%; chỉ cần cuộn quá 40 px nên zoom khác vẫn qua;
  - `fixed.html`, `"wait:2000;wheel:-14;wait:500;dump:f;pixel:10,<vh−20>"` in `(255,204,204)`, với `vh` lấy từ dòng `dpi`.
- **Rủi ro:** sprite lớn (fixed phủ cả trang) làm compose chậm. Giới hạn 2M px chặn; ghi vào README.

#### 3.16 Scroller lồng và hit test
- **Phụ thuộc:** 3.15
- **Ước lượng:** 10 giờ
- **File:** sửa `shell-windows/src/compositor.fer` (chuyền cuộn), hit test trong renderer (`sh_node_at` main.fer:2183-2219 ở aade22d; sau đợt 1 nằm trong renderer, chưa kiểm), `src/dlraster.fer` (`dls_clamp` cho khóa lồng).
- **Thiết kế:**
  - Hit test: `p` = điểm client + offset root. Lặp: tìm scroller trong cùng có scrollport chứa `p` (scrollport ở toạ độ nội dung của cha), cộng offset của nó vào `p` (`adj_x`, `adj_y`), rồi tìm tiếp bên trong. Cuối cùng tra box layout bằng `p`.
  - Chuyền cuộn: wheel cộng vào scroller trong cùng; nếu nó đã chạm biên theo chiều đó thì chuyển cho scroller cha, cuối cùng là root. `ponytail:` không chia phần dư giữa hai scroller.
  - 119 với khóa của scroller lồng: kẹp bằng `dls_clamp` của đúng nút đó.
  - `ponytail:` bàn phím chỉ cuộn root; scroller lồng không vẽ thanh cuộn. Nâng cấp: theo dõi scroller có focus; vẽ thanh cuộn mảnh.
- **Các bước:** 1) hit test có `adj`; 2) chuyền cuộn; 3) 119 cho khóa lồng.
- **Tham chiếu:** `LBC:async_scroll_tree.rs:1072`; `SV:components/layout/layout_impl.rs:1731`.
- **Test:** `hit_adj_nested`: scroller có scrollport ở y = 100, offset 200; điểm client y = 150 → `adj_y = 200`, điểm tra trong layout y = 350.
- **Xong khi:** test qua. Tay: `nested-scroll.html`, `-Steps "wait:2000;wheel:-5@100,150;wait:500;pclick:100,250;wait:300;dump:n"` → dòng `dumped n title=[...]` chứa `30` ở zoom 100% (250 + 5·72 = 610, dòng 610/20 = 30), không phụ thuộc DPI. Zoom khác thì dòng = `floor((250 + 5·72·100/zoom)/20)`.
- **Rủi ro:** scroller lồng dưới transform (không hỗ trợ) cho toạ độ sai. Ngoài phạm vi.

#### 3.17 Opacity nhóm
- **Phụ thuộc:** 3.5
- **Ước lượng:** 6 giờ
- **File:** sửa `src/paint.fer:124-127`.
- **Thiết kế:**
  - Hiện tại :124-127 nhân `cs.opacity[node]` vào alpha của từng item. Con chồng nhau thì sai: phần chồng thấy cả màu con dưới.
  - Box block có nút effect (3.2) thì không nhân nữa; raster nhóm theo 3.5 lo. `ponytail:` opacity của phần tử inline vẫn nướng vào run (layout.fer:1173), nên vẫn là alpha từng run; nâng cấp: run mang `effect_id` của phần tử inline.
  - Đường `--no-compositor` dùng `dlr_tile` từ 3.5 bước 6, nên đúng theo.
- **Các bước:** sửa :124-127; chạy lại test paint cũ (:1204-1290), sửa giá trị mong đợi nếu có test dựa trên kiểu nhân cũ.
- **Tham chiếu:** `WR:webrender/src/picture.rs:4208`; `LB:Libraries/LibWeb/Painting/StackingContext.cpp` (chưa kiểm dòng).
- **Test:** `pai_opacity_group_pixels`, dựng `opacity.html` trong test: (100,100) = (127|128, 127|128, 255) ±2; (250,250) = (255, 127|128, 127|128) ±2.
- **Xong khi:** test qua; G4 đạt.
- **Rủi ro:** không lớn.

#### 3.18 Đổi tab, crash, đường dự phòng
- **Phụ thuộc:** 3.8, 3.13
- **Ước lượng:** 6 giờ
- **File:** sửa `shell-windows/src/compositor.fer`, `shell-windows/src/host.fer` (chưa kiểm), `shell-windows/src/proc.fer`.
- **Thiết kế:**
  - Host đổi tab: ghi `SH_COMP_SHM/EVT/CEVT` của renderer tab mới, tăng `SH_COMP_GEN`, post `CMP_WAKE`.
  - Compositor thấy GEN đổi: vẫn hiện store cũ; gửi 14 reason 1 rồi 12 cho renderer mới; đổi sang store mới ở 118 đầu tiên; ghi `SH_COMP_GEN_ACK`; log `comp switch ms=` (từ lúc thấy GEN tới lúc blit khung mới).
  - Một store cho tab đang hiện. `ponytail:` mỗi lần đổi tab gửi lại cả DL (1-3 MiB); nâng cấp: giữ store của 2 tab gần nhất.
  - Tab đóng hoặc renderer chết: host chỉ `UnmapViewOfFile` khi `SH_COMP_GEN_ACK == SH_COMP_GEN` (compositor đã rời vùng đó), kiểm ở mỗi vòng host.
  - Renderer crash, hoặc `dls_apply` trả 2: compositor bỏ store, đặt `SH_COMP_FLAGS` bit 8 qua message cho host (host là bên ghi FLAGS), host vẽ trang lỗi như đợt 1. `--no-compositor` = bit 2: đường FBSH cũ.
- **Các bước:** 1) GEN và đổi store; 2) unmap an toàn; 3) crash và dữ liệu hỏng; 4) `--no-compositor`.
- **Tham chiếu:** `LB:Libraries/LibWebView/ViewImplementation.cpp:5476` (giới hạn crash, qua REWRITE :42).
- **Test:** tay:
  - `counter.html` (đợt 0): đổi tab qua lại 10 lần, trang vẫn hiện 3 (không nạp lại); log `comp switch ms=` có max < 50 (`logstat.ps1 -Match "comp switch" -Field ms`);
  - `crash.html`: hiện trang lỗi, browser không thoát;
  - `--no-compositor`: Wikipedia hiện như trước đợt 3.
- **Xong khi:** 3 kiểm tra tay qua.
- **Rủi ro:** unmap khi compositor còn đọc thì crash cả browser. Luật GEN_ACK chặn; thêm log `comp unmap gen=` để soát.

#### 3.19 Damage theo node, sửa log bẩn
- **Phụ thuộc:** 3.1
- **Ước lượng:** 12 giờ
- **File:**
  - sửa `src/style.fer`: `ComputedStyles` (cột mới sau `walk_ms` :207), literal `sty_new` (sau `walk_ms: 0,` :1567), `sty_grow` :1588-1704 và chú thích :1585-1587, `sty_walk` :3352-3375, `sty_restyle` :3472-3499;
  - sửa `src/webhost.fer`: `WebHost` :63-64 và literal :338, `web_host_dirty` :1115-1126, `web_mark_dirty` :1152-1215, `web_mark_attr_mutation` :1218-1222, `web_sync_style_into` :1227-1257, hai wrapper :1259-1279, `WebPage` :5865-5885 và literal :5904, :6088, `web_page_render_parts` :6172-6187, `web_page_click` :6193, `web_page_input_edit` :6218-6246, `web_page_enter` :6252;
  - sửa `src/webdom.fer`: :261, :2781-2782, :3248-3249;
  - sửa `src/layout.fer`: `Layout` :39-116, `lay_new` :118-203, `lay_document_images` :4629-4662, `lay_box_for_node` :4665-4674; thêm `lay_attr_affects_layout` cạnh `lay_attr_num` :537;
  - sửa `src/font.fer`: chú thích header :219-220, `fnt_ext_attach` :261-268, `fnt_ext_reset` :290-302, `fnt_ext_put` sau :438.
- **Thiết kế:**
  - Mức damage của node (`cs.damage[node]`): 0 không đổi; 1 vẽ lại box của nó; 2 vẽ lại box cha (đổi thứ tự xếp chồng); 3 layout lại.
  - Vân tay style `sty_fp_calc(cs, node) -> (i64, i64, i64, i64)` = (lay, stk, bake, pnt). Mỗi nhóm hash các cột của node: `h = (h*131 + (v % P + P) % P + 1) % P`, P = 1073741789, h đầu = 7. f64 đổi bằng `fx`. String hash từng byte rồi độ dài.
    - pnt: `visibility`, `color`, 4 cột màu viền (:91, :94, :97, :100), `border_radius`, `box_shadow`, `bg_image`. layout.fer không đọc cột nào trong nhóm này (đã grep).
    - bake: `background_color`, `opacity`, `text_decoration`. Layout nướng 3 cột này vào run của phần tử inline (layout.fer:1162-1173). `text_decoration` chỉ được đọc ở layout.fer:1169; paint.fer không đọc.
    - stk: `z_index` và cờ `opacity < 1.0`.
    - lay: mọi cột còn lại mà `sty_grow` nuôi, trừ `share_ok`, `cust_scope`, các cột damage của task này và cột của 3.25.
    - Thêm vào chú thích :1585-1587: "cột mới phải vào đúng một nhóm của `sty_fp_calc`, hoặc ghi lý do loại". Ở `aade22d` file có 115 dòng `while cs.`; khi review, đếm số cột trong 4 nhóm cộng số cột loại phải bằng số vòng `while cs.` trong `sty_grow`.
  - Cột mới trong `ComputedStyles` và literal:
    ```
    damage: Vec<i32>,       // theo node; sty_grow đẩy 0
    dmg_list: Vec<i32>,     // node có damage > 0, mỗi node một lần
    bake_list: Vec<i32>,    // node đổi nhóm bake mà nhóm lay giữ nguyên
    relayout: Vec<i32>,     // node cần layout lại theo log (op 2)
    dmg_max: i32, relayout_all: i32, dmg_on: i32, fp_old_n: i32,
    ```
  - Hàm mới trong `style.fer`:
    - `sty_fp_old(cs, node)`: trả (−1, −1, −1, −1) nếu `dmg_on == 0` hoặc `node >= fp_old_n` (node mới); còn lại là `sty_fp_calc`.
    - `sty_damage_node(cs, node, o1, o2, o3, o4)`: tính vân tay mới. lay khác (hoặc o1 = −1) → 3; stk khác → 2; bake hoặc pnt khác → 1. lay giống mà bake khác thì đẩy `bake_list`. Rồi gọi `sty_damage_set`.
    - `pub fn sty_damage_set(cs, node, d)`: bỏ qua nếu `d <= 0` hoặc `node >= cs.damage.len()`; lấy max với giá trị cũ; từ 0 lên > 0 thì đẩy `dmg_list`; cập nhật `dmg_max`.
  - Hook:
    - `sty_walk`: sau `elements += 1;` (:3353) thêm `let (o1, o2, o3, o4) = if cs.dmg_on == 1 { sty_fp_old(&*cs, node) } else { (-1, -1, -1, -1) };`. Cuối nhánh element, sau `}` của nhánh resolve (:3374), thêm `if cs.dmg_on == 1 { sty_damage_node(&mut *cs, node, o1, o2, o3, o4); }`. Node chữ không tính damage: run của nó thuộc box của phần tử cha.
    - `sty_restyle`: trước `sty_grow` (:3473) đặt `cs.fp_old_n = cs.display.len()`. Sau :3497-3499 thêm `if done[r] == 1 { continue; }`: log có thể chứa cùng gốc nhiều lần, hiện mỗi lần đều walk lại.
  - Log bẩn mang loại việc. Entry = `node*4 + op`; −1 = cả trang:
    - op 0: restyle cây con (như cũ);
    - op 1: restyle riêng node (3.23 dùng; trước đó giải như op 0);
    - op 2: layout lại quanh node (đổi con, đổi chữ, attr ảnh hưởng layout);
    - op 3: chỉ vẽ lại node.
  - `pub fn web_host_dirty_op(host, node, op)`: `e = if node < 0 { -1 } else { node*4 + op }`. `web_host_dirty(host, node)` gọi `web_host_dirty_op(host, node, 0)`, nên 7 chỗ gọi cũ (webdom.fer:2878; webhost.fer:682, :723, :761, :1108, :1207, :1212) giữ nguyên.
  - Sửa lỗi bỏ trùng :1118. `WebHost` thêm `dirty_seen: i32` (sau :64; literal :338 thêm `dirty_seen: 0`). Chỉ bỏ trùng khi `e >= 0 && n > 0 && n - 1 >= host.dirty_seen && host.dirty_log[n - 1] == e`. Nhánh reset :1121-1124 đặt `dirty_seen = 0`. Hai wrapper đổi thành `let v = web_sync_style_into(...); host.dirty_seen = host.dirty_log.len(); return v;`. Bên nào sync xong thì entry cuối coi như đã đọc; bên kia có thể thấy entry lặp, chỉ tốn một lần restyle thừa.
  - `web_mark_dirty(vm, rec_type, target, added, removed, attr: &str, old: &str)`. Phần `roots` giữ như cũ. Gom thêm danh sách `(node, op)`, đẩy sau vòng roots (:1210-1214). Nhánh full giữ return sớm (:1206-1209).
    - childList: op 2 trên `target`. Bắt cả ca chỉ xoá: :1175-1183 hiện không ghi gì khi `!sib` và `added` rỗng.
    - characterData: op 2 trên cha. :1195-1205 hiện không ghi gì khi `!sib`.
    - attributes: `class`, `id`, `style` không thêm op (restyle và vân tay lo). Tên có `lay_attr_affects_layout` true thì op 2 trên `target`; riêng `value` của `<li>` thì op 2 trên cha, vì số thứ tự li tính từ anh em (layout.fer:2319-2343). Còn lại op 3 trên `target`.
  - `lay_attr_affects_layout(name: &str) -> bool`: `cellspacing`, `cols`, `colspan`, `height`, `rows`, `rowspan`, `size`, `start`, `type`, `valign`, `value`, `viewbox`, `width`. Trước khi chốt, grep lại `lay_attr_num(` và `dom_get_attr(` trong layout.fer.
  - Chỗ gọi:
    - webdom.fer:261 truyền `attr`, `old_value` (hiện bỏ rơi);
    - `web_mark_attr_mutation(vm, node, attr: &str, old: &str)`. webdom.fer:2781 đọc `dom_get_attr(..., "disabled")` trước khi xoá rồi truyền `"disabled"`; :3248 làm tương tự với `name`;
    - sau webhost.fer:6244 thêm `web_mark_attr_mutation(&mut page.vm, node, "value", "")`: gõ phím vào input hiện không vào log.
  - `web_sync_style_into(..., track: bool)`. Chỉ `web_host_sync_style_cs` truyền `true`.
    - Giải mã log: `e < 0` → full; `op = e % 4`, `nd = e / 4`; op 0, 1 → `roots`; op 2 → `rel`; op 3 → `rep`.
    - `track` thì đặt `cs.dmg_on = 1` trước `sty_restyle` (:1245), `cs.dmg_on = 0` sau.
    - Nhánh full (:1249-1253) thay cả `cs` nên mất damage. Sau `*cs = fresh`, nếu `track`: `sty_grow(&mut *cs, doc.kinds.len())`, `cs.relayout_all = 1`, `cs.dmg_max = 3`.
    - Không full và `track`: đẩy `rel` vào `cs.relayout`; mỗi `nd` trong `rep` gọi `sty_damage_set(&mut *cs, nd, 1)`.
  - `WebPage` thêm `force_paint: bool` (literal :5904, :6088 = false). Đặt `true` trong `web_page_click` (sau guard :6194-6196), `web_page_input_edit`, `web_page_enter`. Renderer đặt khi đổi focus, caret, kết quả tìm, vùng chọn, vì những thứ này vẽ từ trạng thái ngoài `cs`.
  - `PassStats` (3.1) thêm `notes: Vec<String>`. Renderer in từng dòng rồi bỏ.
  - `Layout` thêm, literal `lay_new` để rỗng hoặc 0:
    - `node_box: Vec<i32>`: box sống đầu tiên của mỗi node;
    - `img_n: i32`, `font_gen: i64`, `mut_seen: i32`.
  - `lay_index_nodes(lay, n_nodes, from)`: nới `node_box` tới `n_nodes` bằng −1; duyệt box từ `len − 1` lùi về `from`, bỏ kind 9 và `node < 0`, ghi `node_box[node] = b`. Box nhỏ nhất thắng, giống vòng quét :4665-4674. Gọi trước return :4661 với `from = 0`. Sau `lay_new` (:4631) đặt `img_n = images.node.len()`, `font_gen = fnt_ext_gen(font)`.
  - `lay_box_for_node`: nếu `node >= 0 && node < node_box.len()`: `b = node_box[node]`; `b < 0` → −1; `lay.node[b] == node && lay.kind[b] != 9` → b. Mọi ca khác quét như cũ. Layout dựng ở webhost.fer:342 và main.fer:237 có `node_box` rỗng nên vẫn quét. 64 chỗ gọi không phải sửa.
  - Thế hệ font ở word 5 của header bảng glyph. `fnt_ext_attach` ghi 0. `fnt_ext_reset` cộng 1. `fnt_ext_put` cộng 1 sau :438 khi `fnt_ext_key(font, e) / 134217728 == 0`: key px = 0 là entry mang advance (chú thích :226-232); entry px > 0 chỉ là bitmap, layout không cần. `pub fn fnt_ext_gen(font: &Font) -> i64` trả 0 khi `font.ext == 0`. Sửa chú thích :219-220. Nếu sau đợt 1 `reset` và `put` chạy ở hai tiến trình: `put` tăng word 5, `reset` tăng word 6, `fnt_ext_gen` = tổng (mỗi word một bên ghi, như luật 3.7).
  - `web_page_render_parts` ở task này chỉ chọn none hoặc full:
    ```
    let mut st = <PassStats toàn 0>;
    let sp0 = cs.sync_pos; let ep0 = cs.sync_epoch;
    st.restyled = web_page_sync_style(&mut page.vm, &mut *cs, vw, vh);      // :6177
    let consumed = cs.sync_pos != sp0 || cs.sync_epoch != ep0;
    // bake trên phần tử không có box riêng (inline): run đã nướng giá trị cũ
    for nd in cs.bake_list: if cs.display[nd] != 2 && lay_box_for_node(&*lay, nd) < 0 { cs.relayout.push(nd); }
    let mc = web_page_mutations(page);
    let full = lay.root < 0 || lay.viewport_w != vw || lay.viewport_h != vh
        || page.images.node.len() != lay.img_n || lay.font_gen != fnt_ext_gen(font)
        || cs.relayout_all == 1 || (mc != lay.mut_seen && !consumed)
        || cs.dmg_max == 3 || cs.relayout.len() > 0;
    if full { *lay = lay_document_images(...); st.layout_kind = 2; ghi note }   // :6178
    lay.mut_seen = mc;
    if st.layout_kind > 0 || cs.dmg_max >= 1 || page.force_paint { *dl = pai_build(...); st.paint_kind = 2; }  // :6180
    st.damage = cs.dmg_max;
    for nd in cs.dmg_list: cs.damage[nd] = 0;
    cs.dmg_list = Vec::new(); cs.bake_list = Vec::new(); cs.relayout = Vec::new();
    cs.dmg_max = 0; cs.relayout_all = 0; page.force_paint = false;
    page.stats = st;
    ```
    `(mc != lay.mut_seen && !consumed)` là lưới an toàn: đếm đột biến đổi mà log không có gì mới thì có đột biến không ghi log, nên layout toàn trang. Note: `layout-run kind=full units=0 boxes=<lay.kind.len()> ms=<x.xx>`.
- **Các bước:**
  1. `sty_fp_calc`, cột damage, hook trong `sty_walk`/`sty_restyle`; 4 test `sty_damage_*`.
  2. Log có op, `dirty_seen`, `web_mark_dirty` có tên attr, các chỗ gọi.
  3. `track` trong `web_sync_style_into`.
  4. `node_box`, `lay_index_nodes`, nhánh nhanh của `lay_box_for_node`.
  5. `fnt_ext_gen`.
  6. `force_paint`, `render_parts` chọn none/full, note `layout-run`.
- **Tham chiếu:** `ST:style/servo/restyle_damage.rs:31-35` (các mức damage), `:60-63`; `LB:Libraries/LibWeb/CSS/StyleInvalidation.h:15`.
- **Test:**
  - `sty_damage_color_only`: `.x{color:red} .z{color:blue}`, `<div class=x><p>a</p></div>`; `sty_compute_cached` như test :4071-4125; `dom_set_attr` class = z; `cs.dmg_on = 1`; `sty_restyle(&doc, &mut cs, &[div], ...)` → `damage[div] == 1`, `damage[p] == 1`, `dmg_max == 1`.
  - `sty_damage_width`: `width:10px` → `width:20px` → 3.
  - `sty_damage_zindex`: `position:relative;z-index:1` → `z-index:2` → 2.
  - `sty_damage_inline_bg`: `<p><span class=x>a</span></p>`, đổi `background` của span → `damage[span] == 1`, `bake_list == [span]`.
  - `web_dirty_removed_only_relayout`: `web_test_page` (:6473) với `<ul id=u><li>a</li><li>b</li></ul>`; `web_test_eval` (:6479) `u.removeChild(u.firstChild)` → `dirty_log` có `u*4 + 2`.
  - `web_dirty_same_node_twice`: `<h1 id=t>x</h1>`; `t.style.color='red'`, sync, `t.style.color='blue'`, sync → `cs.color[t]` là xanh dương. Ở `aade22d` vẫn là đỏ.
  - `fnt_ext_gen_bumps`: dựng bảng như `fnt_system_glyph_table` (font.fer:740); sau attach gen = 0; put entry px = 0 → 1; put entry px > 0 → vẫn 1; reset → 2.
  - `web_attr_checked_repaints`: `cb.setAttribute('checked','')` → log có `cb*4 + 3`, không có `cb*4 + 2`.
  - `web_render_color_no_layout`: `fnt_load()`; render lần 1 (full); `h.style.color='red'`; render lần 2 → `stats.layout_kind == 0`, `paint_kind == 2`, `damage == 1`.
  - `lay_node_box_matches_scan`: Wikipedia fixture (`lay_read_fixture` :4907, như `lay_fixture_wikipedia` :4940); mọi node: kết quả nhánh nhanh bằng vòng quét cũ (chép thân :4665-4674 vào test).
  - `web_typing_marks_value`: `web_test_type` (:7773) vào `<input id=i>` → log có `i*4 + 2`.
- **Xong khi:** 11 test qua.
  - Tay: `drive-bg.ps1 -Work C:\t\d -Url <color-change.html> -Extra "--perf-log=1" -Steps "wait:9000"`; `logstat.ps1 -Log C:\t\d\run.log -Match "damage=1 layout=none" -Field total_ms` có n ≥ 10.
  - Dump Wikipedia so với baseline của 3.1 bằng `cmpimg` → `diff=0`.
- **Rủi ro:**
  - Đột biến không ghi log (ví dụ `web_set_control_value` :717-726 chỉ ghi `val_*`). Lưới an toàn: `mc`/`consumed`, `force_paint`, và `--verify-layout` (3.21) bắt layout=none sai.
  - Sót một cột trong vân tay thì đổi thuộc tính đó không vẽ lại. `--style-verify` (3.24) không bắt được lỗi này; review theo số đếm `while cs.` ở trên.

#### 3.20 Giữ cây layout, layout lại theo unit
- **Phụ thuộc:** 3.19
- **Ước lượng:** 14 giờ
- **File:**
  - sửa `src/layout.fer`: `Layout` :39-116, `lay_new` :118-203, `lay_new_box` :207-234, `lay_flow` sau :1912-1914, `lay_add_marker` trước :2311 và :2362; thêm `lay_grow`, `lay_unit_ok`, `lay_find_units`, `lay_relayout_unit`, `lay_shift_tree`, `lay_update`;
  - sửa `src/paint.fer:217-235` (marker qua `mk_of`);
  - sửa `src/webhost.fer:6178-6179` (gọi `lay_update`).
- **Thiết kế:**
  - Cây box giữ qua các lượt. Box chết không bị xoá, chỉ đổi `kind = 9`; paint bỏ qua ở paint.fer:118, hit test ở main.fer:2204. Box mới thêm vào cuối mảng.
  - Cột mới theo box, `lay_new_box` đẩy:
    - `needs_layout: Vec<i32>` (0): đánh dấu unit trong lúc tìm;
    - input của lần `lay_block` cuối: `in_valid: Vec<i32>` (0), `in_x`, `in_w`, `in_cbh`, `in_y: Vec<f64>` (= `cb_x`, `cb_w`, `cb_h`, `border_y`), `in_ff: Vec<i32>` (`float_floor`), `in_cb: Vec<i32>` (`cb_box`), `in_depth: Vec<i32>`, `in_bx`, `in_by: Vec<f64>` (x, y của box lúc lưu);
    - `mk_of: Vec<i32>` (−1): marker của box (mỗi box tối đa một marker);
    - `stamp: Vec<i32>` (0).
  - Scalar mới: `dead_boxes: i32`, `stamp_gen: i32`.
  - Lưu input ngay sau :1912-1914, khi `child_box >= 0`: `in_x = cx`, `in_w = cw`, `in_cbh = child_cb_h`, `in_y = border_y`, `in_ff = float_floor`, `in_cb = cb_box`, `in_depth = depth + 1`, `in_bx = lay.x[child_box]`, `in_by = lay.y[child_box]`, `in_valid = 1`. Chỉ đường này (block con trong flow, mode 0) có `in_valid = 1`. Flex, table, abs, float, atomic không lưu nên không thành unit.
  - Marker: trước :2311 và :2362 (hai chỗ `mk_node.push`) ghi `lay.mk_of[box_id] = lay.mk_node.len()`. paint.fer:217-235 bỏ vòng quét mọi marker, thay bằng `let m = lay.mk_of[box_id]; if m >= 0 && lay.mk_node[m] >= 0 { <thân cũ> }`. Nhanh hơn (hiện O(box × marker)) và bỏ qua marker chết; :221 hiện đọc `cs.visibility[mnode]`, sẽ crash nếu `mnode = -1`.
  - `lay_grow(lay, n_nodes)`: nới các mảng theo node (`pref_cache`, `img_intr_w/h` = −1.0 như :119-128; `node_box` = −1 nếu không rỗng). Gọi đầu `lay_update`.
  - `lay_unit_ok(lay, doc, cs, b) -> bool`:
    - chính b: `kind == 0`, `in_valid == 1`, `node >= 0`, `position == 0`, `float_kind == 0`, không phải `lay.root`, tag không phải `button`;
    - mọi tổ tiên tới root: `kind == 0`, `float_kind == 0`, `position` là 0, 1 hoặc 4, tag không phải `button` (căn giữa ở :2208-2214). Tổ tiên inline-block (kind 6), bảng (3, 4, 5), flex (2), grid (7), abs, float đều co theo nội dung nên bị loại.
  - `lay_find_units(lay, doc, cs) -> Vec<i32>`:
    1. Điểm bắt đầu: node có `cs.damage == 3` (lấy từ `dmg_list`) bắt đầu từ cha DOM của nó; node trong `cs.relayout` bắt đầu từ chính nó.
    2. Leo `doc.parents` tới node đầu tiên có box (`lay_box_for_node >= 0`). Hết đường (node đã tách khỏi cây) thì bỏ qua. Gặp `doc.html` hoặc box `lay.root` thì trả `[-1]`.
    3. Từ box đó leo `lay.parent` tới box đầu tiên có `lay_unit_ok`. Tới root mà chưa thấy thì trả `[-1]`.
    4. Đánh `needs_layout = 1` cho các unit; bỏ unit có tổ tiên cũng là unit, bỏ trùng; xoá dấu.
  - `lay_relayout_unit(lay, doc, cs, font, b) -> i32` trả box mới, −1 = phải layout toàn trang:
    1. Lưu `old_x`, `old_y`, `old_h`, `old_mt`, `old_mb` (eff), `par = lay.parent[b]`, `prev` (anh liền trước trong danh sách con của `par`), `nxt = lay.next_sibling[b]`, `f_len`, `q_len`, `float_count`, `abs_count`.
    2. `pref_cache = -1.0` cho node trong cây con và tổ tiên.
    3. Giết cây con của b (DFS theo `first_child/next_sibling`): `kind = 9`; run trong `[run_first, run_first + run_count)` có `run_node = -1`; `mk_of >= 0` thì `mk_node[mk_of] = -1`; `node_box[node] = -1` nếu đang trỏ vào box này; `dead_boxes += 1`.
    4. `n0 = lay.kind.len()`; `nb = lay_block(&mut *lay, doc, cs, font, lay.node[b], -1, in_x[b], in_w[b], in_cbh[b], in_y[b], 0, -1.0, -1.0, in_ff[b], in_cb[b], in_depth[b])`. `parent_box = -1` nên `lay_new_box` không nối (:224-232); trong `lay_block`, `parent_box` chỉ dùng cho `lay_new_box` và `lay_atomic_box` (:2070, :2093). `f_len`, `q_len`, `float_count` hoặc `abs_count` tăng thì trả −1.
    5. `lay_shift_tree(lay, &[nb], old_x − in_bx[b], old_y − in_by[b])`: box vừa layout nằm ở vị trí lúc lưu; dời về vị trí hiện tại (đã cộng các lần dời sau đó của tổ tiên).
    6. Nối nb vào chỗ của b: `next_sibling[prev] = nb` (hoặc `first_child[par] = nb`), `next_sibling[nb] = nxt`, `last_child[par] = nb` nếu b là con cuối, `parent[nb] = par`. Chép `in_*` của b sang nb (kể cả `in_bx/in_by`), `in_valid[nb] = 1`.
    7. `lay_index_nodes(lay, n_nodes, n0)`.
  - `lay_shift_tree(lay, roots, dx, dy)`: `stamp_gen += 1`; DFS từ mỗi gốc, dời `x`, `y`, `cx`, `cy`, `flow_bottom` (theo dy), đặt `stamp = stamp_gen`. Rồi một vòng qua mọi run: `stamp[run_box[r]] == stamp_gen` thì dời `run_x/run_y`. Một vòng qua marker theo `mk_box` như vậy. Không đụng `in_bx/in_by`.
  - `pub fn lay_update(lay, doc, cs, font, vw, vh, images, force) -> (i32, i32)` trả (kind 0 none / 1 partial / 2 full, số unit):
    - xét trước lý do full chung: `force`; `root < 0`; đổi viewport; `images.node.len() != img_n`; `font_gen != fnt_ext_gen(font)`. Có một cái là full;
    - không có lý do chung, `cs.dmg_max < 3` và `cs.relayout` rỗng → (0, 0). Float hay abs không làm lượt này thành full. G5 cần điều này: fixture Wikipedia có `float:left`, `float:right`, `position: absolute` (đã grep);
    - còn lại là lượt từng phần, nhưng full khi: `float_count > 0 || abs_count > 0`; `dead_boxes * 2 > kind.len()`; `lay_find_units` trả `[-1]`; một unit trả −1; (riêng task này) một unit đổi `h`, `eff_mt` hoặc `eff_mb`;
    - `lay_grow` trước khi tìm unit. Full là `*lay = lay_document_images(...)`.
    - `ponytail:` có float hoặc abs ở bất kỳ đâu thì luôn full (đếm cả trang, layout.fer:114-115). Nâng cấp: ghi box chủ của từng float/abs, chỉ full khi unit chứa hoặc nằm cạnh chúng.
  - `render_parts` :6178 thay khối chọn full của 3.19 bằng `let (lk, lu) = lay_update(&mut *lay, &page.vm.host.doc, &*cs, font, vw, vh, &page.images, cs.relayout_all == 1 || (mc != lay.mut_seen && !consumed));`. Note `layout-run kind=partial|full units= boxes= ms=`.
  - Dải `sub_end`, `run_lo/hi`, `mk_lo/hi` của tổ tiên thành cũ sau relayout. Chỉ layout đọc chúng (:303-310, :2210-2214, :2644, :4490), và chỉ trong lúc layout chính box đó, khi dải đã mới. Hit test bỏ run chết (main.fer:2189 bỏ `node < 0`) và box chết (:2204).
  - `ponytail:` `web_ensure_layout` (webdom.fer:1168-1187) cho JS vẫn layout toàn trang. Nâng cấp: cho `lay_cs` cũng theo dõi damage rồi gọi `lay_update`.
- **Các bước:** 1) cột mới, lưu input, `mk_of` và sửa paint; 2) `lay_shift_tree`; 3) `lay_unit_ok`, `lay_find_units`; 4) `lay_relayout_unit`; 5) `lay_update` và nối vào render.
- **Tham chiếu:** `LBR:layout/partial_relayout.rs:115` (`node_is_partial_relayout_boundary`), `:936`; `LBR:layout/tree_builder/driver.rs:36` (`update_marked_child_lists`).
- **Test:**
  - `lay_relayout_same_size`: `<div id=a><p>x</p></div><div id=b><p>y</p></div>`; thêm nút chữ vào p của a bằng `dom_add_node` + `dom_append_child`, restyle; đẩy p vào `cs.relayout`; `lay_update` → (1, 1); mọi box sống và run trùng một layout toàn trang mới (x, y, w, h ±0.01).
  - `lay_relayout_dead_count`: relayout một unit có k box → `lay_live_box_count` (:4676) không đổi, `dead_boxes == k`.
  - `pai_marker_mk_of`: `<ul><li>a</li><li>b</li></ul>`; relayout box ul → `pai_build` có đúng 2 item marker.
- **Xong khi:** 3 test qua; dump Wikipedia `cmpimg` với baseline → `diff=0`.
- **Rủi ro:** trên `li1000`, unit là cả `<ul>` (1020 li). Nếu `layout_ms` > 8 thì thêm nhánh nhanh cho append (chỉ layout các li mới rồi dời). Float/abs làm trang thật hiếm khi partial (xem ponytail trên).

#### 3.21 Lan chiều cao
- **Phụ thuộc:** 3.20
- **Ước lượng:** 12 giờ
- **File:** sửa `src/layout.fer` (`lay_update`; thêm `lay_propagate`, `lay_verify`); `src/webhost.fer` (`WebPage.verify`, `web_page_render_parts`); renderer đặt `verify` từ cờ (chưa kiểm).
- **Thiết kế:**
  - Sau `lay_relayout_unit` trả nb: `d = h[nb] − old_h`.
    - `eff_mt` hoặc `eff_mb` đổi → full.
    - `d == 0` → xong.
    - `old_h == 0` hoặc `h[nb] == 0` → full (margin xuyên qua box rỗng).
  - `lay_propagate(lay, cs, nb, d) -> bool` (false = phải full). `L` = danh sách box cần dời; `c = nb`:
    1. đẩy mọi anh em sau c (chuỗi `next_sibling`) vào `L`; `p = parent[c]`;
    2. node của p cao auto (`cs.height < 0.0 && cs.height_pct == 0.0`, như layout.fer:444), min/max mặc định (`max_height < 0.0 && max_height_pct == 0.0 && min_height == 0.0 && min_height_pct == 0.0`, xem :477-482), `overflow_y == 0` → `h[p] += d`, `ch[p] += d`, `flow_bottom[p] += d`; p là root thì dừng; ngược lại `c = p`, lặp lại;
    3. p cao px (`height >= 0.0 && height_pct == 0.0`), min/max mặc định → dừng; p không đổi cỡ;
    4. còn lại (cao %, min/max khác mặc định, overflow khác visible mà cao auto) → false.
  - Rồi một lần `lay_shift_tree(lay, &L, 0.0, d)`. Tính lại `page_height` như :4653-4657.
  - `ponytail:` `html, body {height:100%}` luôn full. Nâng cấp: cao % với cb xác định thì coi như px.
  - Nhiều unit: mỗi unit relayout rồi lan ngay. Unit sau đã bị dời vẫn đúng, vì mục 5 của `lay_relayout_unit` (3.20) dời theo vị trí hiện tại, còn `in_bx/in_by` không đổi.
  - `pub fn lay_verify(a: &Layout, b: &Layout) -> String`: DFS song song từ hai root, bỏ con kind 9, sai số 0.01. So `node`, `kind`, `x`, `y`, `w`, `h`, `cx`, `cy`, `cw`, `ch`, số con; run của box (số lượng, `run_x`, `run_y`, `run_w`, `run_text`, `run_node`); marker qua `mk_of` (`mk_x`, `mk_y`, `mk_text`); `page_height`. Bỏ qua `flow_bottom`, `sub_end`, `run_lo/hi`, `mk_lo/hi`. Trả `""` hoặc `"node=<n> field=<tên>"`.
  - `--verify-layout`: `WebPage` thêm `verify: i32` (bit 1 layout, bit 2 style; renderer đặt từ cờ). Lượt có layout none hoặc partial thì sau khi đo `layout_ms`, chạy thêm `lay_document_images` và `lay_verify`; note `layout-verify ok` hoặc `layout-verify mismatch node= field=`. Lệch thì `*lay = <bản full>`. Bắt cả ca none sai do đột biến không ghi log.
- **Các bước:** 1) `lay_propagate` và bỏ luật "đổi h → full" của 3.20; 2) `lay_verify`; 3) cờ `--verify-layout`.
- **Tham chiếu:** `LBR:layout/partial_relayout.rs:936`.
- **Test:**
  - `lay_propagate_height`: `<div id=a><p>1</p></div><div id=b><p>2</p></div><p id=c>3</p>`; thêm một `<p>` vào a; `cs.relayout = [a]`; `lay_update` → kind 1; b và c dời xuống một dòng; `lay_verify(&lay, &full) == ""`.
  - `lay_propagate_stops_fixed_height`: `<div style="height:100px"><div id=a>..</div><p id=x>..</p></div><p id=y>..</p>`; a lớn lên → x dời, y không; `lay_verify == ""`. Thêm một vỏ `height:50%` → `lay_update` trả kind 2.
- **Xong khi:** 2 test qua. Tay: `drive-bg.ps1 -Work C:\t\li -Url <li1000.html> -Extra "--perf-log=1 --verify-layout" -Steps "waitlog:render-pass restyled=\d{4}:15000;wait:500"`; `run.log` có `layout=partial layout_units=1` và `layout-verify ok`, không có `layout-verify mismatch`.
- **Rủi ro:** sót một ca làm cha đổi cỡ (ví dụ `display:flow-root` với float đã bị loại; `min-height` theo nội dung). `--verify-layout` trên corpus là lưới an toàn; lệch thì thắt điều kiện ở mục 4 của `lay_propagate`.

#### 3.22 Vẽ lại từng phần
- **Phụ thuộc:** 3.8, 3.11, 3.20 (kéo theo 3.6, 3.19)
- **Ước lượng:** 10 giờ
- **File:**
  - sửa `src/paint.fer`: `DisplayList` :19-35, `pai_new_list` :37-58, `pai_build` :106-114, đầu `pai_walk` ngay sau guard :118-120; thêm `pai_repaint`;
  - sửa `src/dlbytes.fer` (3.4, 3.6): `DlbChunks.of_box`, luật gốc 4, bounds, `DlbFrame.n_coded`; thêm `DlbPrev`, `dlb_prev_new`; `dlb_encode` thêm tham số cuối `prev: &mut DlbPrev`;
  - sửa `src/style.fer`: thêm `pub fn sty_damage_clear(cs: &mut ComputedStyles)`, chuyển vào đây các dòng xoá damage mà 3.19 đặt cuối `render_parts`;
  - sửa `src/webhost.fer`: `WebPage` :5865-5885 thêm `partial_ok: bool` (literal :5904, :6088 = false); `web_page_render_parts` :6172-6187;
  - sửa renderer (sau đợt 1, chưa kiểm): `CompOut` (3.8) thêm `prev: DlbPrev`; các đường FBSH;
  - test của 3.6, 3.8, 3.11 có gọi `dlb_encode` thì thêm `let mut pv = dlb_prev_new();` và truyền `&mut pv`.
- **Thiết kế:**
  - Ý tưởng. Lượt có damage 1 hoặc 2 mà không layout: chỉ walk lại cây con của vài gốc chunk. Item mới đẩy vào cuối DL. Item cũ của cây con đổi thành kind −1. Chunk cha vẫn đi dải cũ của nó, gặp ô cũ (`plo/phi`, 3.6) thì ghi `K_REF` rồi nhảy qua, nên byte và hash của chunk cha không đổi. Cách này đúng vì con được walk ngay trong lời gọi của cha (paint.fer:236-284): item của một cây con nằm liền nhau, không bị kéo ra vẽ ở chỗ khác.
  - Cột mới của `DisplayList`. `pai_build` cấp cho mọi box. Đầu `pai_walk`, ngay sau guard :118-120, ghi cho mọi box (kể cả anon):
    ```
    wc_x: Vec<f64>, wc_y: Vec<f64>, wc_w: Vec<f64>, wc_h: Vec<f64>,   // clip nhận vào
    wc_alpha: Vec<f64>, wc_depth: Vec<i32>,                           // alpha, depth nhận vào
    wc_sp: Vec<i32>, wc_cl: Vec<i32>, wc_ef: Vec<i32>,                // cur_sp/cl/ef lúc vào
    box_plo: Vec<i32>, box_phi: Vec<i32>,   // ô cũ trong chunk cha; −1 = chưa bị dời
    propagated: i32,                         // giá trị tính ở :110
    dead: i32,                               // số item đã đổi thành kind −1
    gen: i64,                                // monotonic_nanos() lúc pai_build
    ```
  - Hàm mới:
    ```
    pub fn pai_repaint(doc: &Document, cs: &ComputedStyles, lay: &Layout,
                       dl: &mut DisplayList, of_box: &Vec<i32>) -> i32
    ```
    Trả −1 = phải vẽ toàn trang, DL chưa bị đụng. Ngược lại trả số gốc đã vẽ lại. Mọi kiểm tra chạy trước mọi thay đổi:
    1. `dl.dead * 2 > dl.kind.len()` → −1.
    2. `doc.html` hoặc `doc.body` có `cs.damage > 0` → −1 (có kiểm biên). Màu canvas và nền lan truyền đọc hai node này (:86-103, :110).
    3. `cnt[node]` = số box sống của node, bỏ kind 1 (anon) và 9 (layout.fer:42).
    4. Với mỗi `nd` trong `cs.dmg_list`:
       - `cs.display[nd] == 2` → bỏ qua;
       - leo `doc.parents` từ chính `nd` tới node đầu tiên có `lay_box_for_node >= 0`. Hết đường (node đã tách) → bỏ qua. Node inline không có box nên rơi vào box khối chứa nó, đúng chỗ run được vẽ;
       - node đó có `cnt >= 2` → −1;
       - `b` = box đó. `cs.damage[nd] == 2` thì `b = lay.parent[b]`, vì thứ tự z của anh em được sắp trong lời gọi của cha (:262-277);
       - leo `lay.parent` tới box đầu tiên có `of_box[b] >= 0`. Box đó là `lay.root` → −1;
       - thêm vào `T`, bỏ trùng.
    5. Bỏ khỏi `T` box có tổ tiên cũng nằm trong `T`.
    6. Đánh dấu `sub[u] = 1` cho mọi box trong cây con của các `t` (DFS theo `first_child/next_sibling`). Box nào trong `sub` có `node >= 0` và `cnt[node] >= 2` → −1.
    7. Thay đổi, với từng `t`:
       - đọc trước: `(slo, shi)` = `(box_plo[t], box_phi[t])` nếu `box_plo[t] >= 0`, không thì `(box_lo[t], box_hi[t])`; các `wc_*[t]`;
       - giết dải `[box_lo, box_hi)` của `t` và của mọi `u` trong cây con có `box_plo[u] >= 0` (đã dời ở lượt trước nên item nằm ngoài dải của `t`): item kind ≥ 0 → −1, `dl.dead += 1`. `u != t` thì đặt `box_plo/phi[u] = -1`;
       - entry `sp`, `cl`, `ef` có `box_id >= 0` và `sub[box_id] == 1` → `box_id = -2` (chết);
       - `cur_sp/cl/ef = wc_sp/cl/ef[t]`; `c = Clip { x: wc_x[t], y: wc_y[t], w: wc_w[t], h: wc_h[t] }`; `pai_walk(doc, cs, lay, &mut *dl, t, &c, wc_alpha[t], dl.propagated, wc_depth[t])`;
       - `box_plo[t] = slo`, `box_phi[t] = shi`.
  - Key ổn định. Node của box trong `sub` có đúng một box (bước 6), nên nút spatial/clip/effect mới lấy lại đúng key cũ: luật key 3.4 bỏ qua entry `box_id == -2`. Compositor giữ offset cuộn theo key.
  - Sửa `src/dlbytes.fer`:
    - `DlbChunks` thêm `of_box: Vec<i32>`: chunk phần 0 của từng box, −1 nếu box không làm gốc.
    - Luật gốc 4: `box_plo[b] >= 0` → luôn làm gốc, vì item của nó không còn nằm trong dải cha.
    - `lo/hi = box_lo/hi`. `plo/phi = box_plo/phi` nếu ≥ 0, không thì bằng `lo/hi`. Phần 1 của scroller giữ `plo/phi` = `lo/hi` của nó.
    - Bounds (thay 3.6 bước 3): bounds riêng = hợp rect item trong `[lo, hi)`, bỏ ô `[plo, phi)` của các con; rỗng thì `w = -1`. Rồi đi chunk theo thứ tự trước, chiều ngược, hợp bounds con vào cha. Chunk −10 không hợp. Ghi bảng chunk sau bước hợp.
    - Key và 3 bảng nút bỏ entry `box_id == -2`.
    - `DlbFrame` thêm `n_coded: i32` = số chunk phải đi item và hash ở lượt này.
    - Cache encode giữa các lượt:
      ```
      pub struct DlbPrev {
          gen: i64, n_enc: i32,
          seen: Vec<i32>,                        // theo box*2 + part: n_enc của lần encode gần nhất có chunk này
          lo: Vec<i32>, hi: Vec<i32>, kn: Vec<i32>, hash: Vec<i64>,
          bx: Vec<f64>, by: Vec<f64>, bw: Vec<f64>, bh: Vec<f64>,   // bounds riêng, trước bước hợp
      }
      pub fn dlb_prev_new() -> DlbPrev           // gen = -1, mảng rỗng
      ```
      - `prev.gen != dl.gen` hoặc `seen.len() != 2 * lay.kind.len()`: cấp lại mọi mảng (`seen` = −1).
      - Chunk `idx = box*2 + part` được dùng lại khi: `!reset`, `seen[idx] == n_enc`, `lo`, `hi`, `kn` (= `kid_n`) bằng hiện tại, và `sent[name] == prev.hash[idx]`. Khi đó `data_off = -1`; hash và bounds riêng lấy từ prev, không đi item.
      - Cả hai nhánh ghi `seen[idx] = n_enc + 1` cùng các giá trị mới. Cuối hàm `n_enc += 1`, `gen = dl.gen`. Chunk −10 luôn encode.
      - Đúng vì: cùng `gen` thì layout không đổi; item chỉ bị giết tại chỗ hoặc đẩy thêm vào cuối; chunk có item đổi thì hoặc dải đổi (cây con vẽ lại), hoặc item nằm trong ô cũ mà cha nhảy qua. `sent` chỉ gộp khi có 13 (3.8), nên `sent[name] == hash` nghĩa là compositor đang giữ đúng bản đó.
    - Dòng `render-pass` thêm `chunks_coded=` sau `chunks_sent=`.
  - `web_page_render_parts`: thay dòng `pai_build` (:6180) của 3.19 bằng:
    ```
    let n0 = dl.kind.len();
    let mut from = 0;
    let try_part = page.partial_ok && st.layout_kind == 0 && cs.dmg_max >= 1 && cs.dmg_max <= 2
        && !page.force_paint && dl.box_lo.len() == lay.kind.len();
    let mut rp = -1;
    if try_part {
        let ch = dlb_mark_chunks(&*dl, &*lay);
        rp = pai_repaint(&page.vm.host.doc, &*cs, &*lay, &mut *dl, &ch.of_box);
    }
    if rp >= 0 {
        st.paint_kind = 1;
        from = n0;
        st.notes.push(format!("paint-run kind=partial roots={} items={} dead={}", rp, dl.kind.len() - n0, dl.dead));
    } else if st.layout_kind > 0 || cs.dmg_max >= 1 || page.force_paint {
        *dl = pai_build(&page.vm.host.doc, &*cs, &*lay);
        *res = pai_res_new();
        st.paint_kind = 2;
    }
    if st.paint_kind > 0 {
        pai_finalize(&mut *dl, &page.vm.host.doc, &*cs, font, &page.images, &mut *res, from);
    }
    st.damage = cs.dmg_max;
    sty_damage_clear(&mut *cs);
    page.force_paint = false;
    page.stats = st;
    ```
    `render_parts` tự gọi `dlb_mark_chunks` để paint.fer không phải gọi sang dlbytes.fer (tránh vòng gọi). Renderer gọi lại lúc encode; tốn thêm một lần O(box).
  - `partial_ok`. Renderer chỉ bật khi đi đường compositor và thanh tìm đang đóng. Vòng tìm (main.fer:3462-3478) đọc `dl.kind/text/node/x/y` theo chỉ số, nên cần thứ tự item là thứ tự vẽ. `ponytail:` nâng cấp: sắp kết quả tìm theo (y, x) rồi bỏ điều kiện thanh tìm.
  - Đường FBSH (`--no-compositor`; DL > 8 MiB hoặc key j ≥ 64 ở 3.8; 3.18): `partial_ok = false`, `force_paint = true`, `co.prev.gen = -1`, rồi chạy lại `web_page_render_parts` trước lần raster đầu. Lý do: `dls_from_list` (3.5) và `pai_raster_packed_images` (paint.fer:817) vẽ theo thứ tự item, item mới ở cuối sẽ đè sai thứ tự. Nâng cấp: `dls_from_list` đi theo `dlb_mark_chunks` và K_REF.
  - Chỗ shell đọc DL (đã grep `page.dl`): main.fer:1460, :1474 (`sh_raster`), :1559 (`sh_raster_scroll`), :1603, :1619 (truyền vào `render_parts`), :3462-3478 (tìm).
  - `ponytail:`
    - lượt có layout (kể cả partial của 3.20) vẫn vẽ toàn trang. Nâng cấp: coi unit vừa layout là gốc vẽ lại;
    - item kind −1 ở lại tới lần vẽ toàn trang kế tiếp; bước 1 giới hạn ở một nửa;
    - `cw/ch` của scroller (3.2 bước 5) không tính lại khi con vẽ lại;
    - resource không còn dùng vẫn nằm trong `res` tới lần vẽ toàn trang.
- **Các bước:** 1) cột `wc_*`, `box_plo/phi`, `propagated`, `dead`, `gen`; 2) `pai_repaint` và test `pai_repaint_equals_full`; 3) dlbytes: `of_box`, luật 4, bounds, `DlbPrev`, test dùng lại; 4) `sty_damage_clear`, `partial_ok`, nhánh trong `render_parts`, note `paint-run`; 5) tắt ở đường FBSH.
- **Tham chiếu:** `LBC:display_list/chunks.rs:7-11` (chunk dùng lại giữa hai tape); `WR:webrender/src/intern.rs:237` (`Interner`); `ST:style/servo/restyle_damage.rs:31-35` (`REPAINT`).
- **Test:**
  - `pai_repaint_equals_full`: 100 `<div>`, mỗi div 3 `<p>` (như `dlb_chunk_reuse_after_insert`). Build, finalize. `dom_set_attr` style `color:red` cho p thứ hai của div 7; `cs.dmg_on = 1`; `sty_restyle` với `roots = [p]`. `pai_repaint` trả 1; `pai_finalize(..., n0)`. Encode với `reset = true` và prev mới. So với một lần build + finalize + encode mới: cùng tập (tên → hash), cùng bounds theo tên, cùng tập key sp/cl/ef; `dl.dead > 0`. Lặp lại với hai p `position:relative` z-index 1 và 2, rồi đổi p đầu thành z-index 3 (damage 2, gốc là div). Hai phép đổi không đổi số item, nên cây chunk hai bên trùng nhau.
  - `dlb_encode_reuse_partial`: encode lần đầu, coi mọi chunk đã gửi; đổi màu như trên, `pai_repaint`, encode với cùng prev → `n_coded == 1`, `n_data == 1`.
  - `pai_repaint_body_full`: đổi `background` của body → −1; `dl.kind.len()` và `dl.dead` không đổi.
- **Xong khi:** 3 test qua; G5 đạt.
- **Rủi ro:**
  - Gốc chunk lớn làm vẽ lại gần bằng toàn trang. Note `paint-run items=` cho thấy cỡ. G5 trượt vì vậy thì hạ `DLB_CHUNK_W`.
  - Thứ tự item trong DL không còn là thứ tự vẽ. Mọi chỗ đọc DL theo chỉ số phải đi qua chunk; hiện chặn bằng `partial_ok`.

#### 3.23 Bản đồ invalidation
- **Phụ thuộc:** 3.19
- **Ước lượng:** 14 giờ
- **File:**
  - sửa `src/style.fer`: `StyleCache` :1706-1752 và literal `sty_cache_new` :1754-1798; thêm `sty_inv_build`, `sty_inv_add`, `sty_inv_flags` sau `sty_share_prepare` :1957-1993; thêm `sty_restyle_ex`; `sty_restyle` :3470-3531 thành wrapper;
  - sửa `src/webhost.fer`: thêm `web_attr_inv_flags` sau `web_host_sib` :1128-1130; nhánh attributes của `web_mark_dirty` :1184-1194 và chú thích :1148-1151; `web_sync_style_into` :1227-1257.
- **Thiết kế:**
  - Hiện trạng: đổi một attr bất kỳ thì restyle cả cây con của target. Sheet có selector anh em (`sib`, :1155) thì restyle cả cây con của cha (:1189-1194). Trên Wikipedia, `h1.style.color = ...` restyle cả khối chứa `h1`.
  - Khoá và cờ:
    - khoá: `"c:" + class` (giữ hoa thường, vì matcher so đúng byte: css.fer:2898, `css_token_contains` :335-362), `"i:" + id`, `"a:" + tên attr` (tên trong selector đã hạ chữ thường ở css.fer:2021);
    - cờ: 1 = chính phần tử; 2 = con cháu; 4 = anh em đứng sau và con cháu của chúng.
  - `StyleCache` thêm `inv_map: HashMap<String, i32>`, `inv_len: i32`. Literal: `HashMap::new()`, −1.
  - `fn sty_inv_build(cache: &mut StyleCache)`. Mảng dưới đây đều là `cache.sheet.*` (css.fer:50-77):
    - khoá nhớ `len = comp_combinator.len() + simp_kind.len() + not_kind.len()`, như `sty_sibling_sensitive` :3434-3438. `len == inv_len` thì return. Không thì `inv_map = HashMap::new()`, dựng lại, ghi `inv_len = len`. Arena chỉ nối thêm; `web_host_set_style_cache` (webhost.fer:587-590) thay cả cache nên map tự dựng lại.
    - mỗi rule `r` có `rule_dropped[r] == 0`: `sf = rule_sel_first[r]`, `n = rule_sel_count[r]`. Mỗi compound `c` trong `[sf, sf + n)`:
      - `c == sf + n - 1` (compound chủ thể): `f = 1`;
      - còn lại `k = comp_combinator[c + 1]` (mỗi compound giữ combinator nối nó với compound trước, css.fer:9-12; cách đọc như style.fer:1902-1903): 1, 2 → `f = 2`; 3, 4 → `f = 4`.
    - mỗi simple `i` trong `[comp_first[c], comp_first[c] + comp_count[c])`: kind 25 → `sty_inv_not(cache, simp_a[i], simp_b[i], f)`; còn lại `sty_inv_add(cache, simp_kind[i], &nm, f)` với `nm = simp_name[i].clone()` (clone trước, tránh mượn `cache` hai lần).
    - `fn sty_inv_not(cache, a, b, f)`: `j` trong `[a, a + b)` (b là số phần tử, xem css.fer:2356-2357). `not_kind[j] == 25` → đệ quy `sty_inv_not(cache, not_a[j], not_b[j], f)` (css.fer:2151-2156 đã cộng base cho :not lồng). Còn lại `sty_inv_add(cache, not_kind[j], &not_name[j].clone(), f)`. `:not(X)` đổi kết quả đúng khi X đổi, nên cùng `f`.
    - `fn sty_inv_add(cache, kind, name, f)`: 2 → `c:name`; 3 → `i:name`; 4..10 → `a:name`; 16 → `a:href`; 21 → `a:checked` và `a:selected`; 22, 23 → `a:disabled`. Ghi `cờ cũ | f` (get rồi insert, như `sty_idx_bucket` :1850-1872). Kind khác không đọc attr (matcher css.fer:2942-3018: vị trí, `:root`, `:empty`, 24/26 không khớp, 27 luôn khớp). Bảng khớp `sty_share_prepare` :1971-1988 và matcher css.fer:2973, :2995, :2999, :3005.
    - khoá cố định, vì style đọc attr ngoài selector: `a:align`, `a:width`, `a:nowrap`, `a:bgcolor` |= 1 (`sty_has_hint` :2245-2251, `sty_apply_hints` :2253-2284); `a:style` |= 1 (inline :2523); `a:cellpadding` |= 2 (ô đọc attr của bảng tổ tiên, :2286-2294).
    - vì sao đủ: cờ 2 nghĩa là compound bên phải khớp con cháu của X; các bước sau đi qua con cháu hoặc anh em của chúng, vẫn trong cây con của X. Cờ 4: compound bên phải khớp anh em sau của X; mọi bước sau nằm trong cây con của cha X.
  - `pub fn sty_inv_flags(cache: &StyleCache, key: &str) -> i32`: có khoá → cờ; không có → 0.
  - `fn web_attr_inv_flags(host: &mut WebHost, target: i32, lk: &str, old: &str) -> i32`. Đi qua `&mut WebHost` như `web_host_sib`, vì đường lồng `&mut vm.host.style_cache` mất ghi (:1270-1272):
    - `host.style_cache.p_valid == 0` → −1;
    - `sty_inv_build(&mut host.style_cache)`; `f = sty_inv_flags(&host.style_cache, &format!("a:{}", lk))`;
    - `lk == "class"`: `a = css_split_tokens(old)`, `b = css_split_tokens(&dom_get_attr(&host.doc, target, "class"))`. Token có ở một bên mà không có ở bên kia: `f |= flags("c:" + token)`. Mọi setter ghi giá trị mới rồi mới gọi `web_record_mutation` (webdom.fer:458-462, :553-562, :2589-2595, :2752-2758; `setAttribute` :3218-3222 qua `web_set_attr_recorded`; `removeAttribute` :3224-3231), nên đọc được giá trị mới;
    - `lk == "id"`: `f |= flags("i:" + old) | flags("i:" + id mới)`, bỏ chuỗi rỗng;
    - trả `f`. Chỉ `p_valid == 0` cho −1.
  - Nhánh attributes của `web_mark_dirty`: luật `style`/`link` → full (:1185-1188) giữ nguyên. Thay :1189-1194 bằng:
    ```
    let lk = css_lower(attr);
    let f = web_attr_inv_flags(&mut vm.host, target, &lk, old);
    let p = vm.host.doc.parents[target];
    if f < 0 {
        if sib && p >= 0 { roots.push(p); } else { roots.push(target); }   // như cũ
    } else if (f & 4) != 0 {
        roots.push(if p >= 0 { p } else { target });
    } else if (f & 2) != 0 {
        roots.push(target);
    } else if (f & 1) != 0 {
        // thêm (target, op 1) vào danh sách (node, op) của 3.19
    } else if lk == "class" || lk == "id" {
        // thêm (target, op 3)
    }
    ```
    Ca cuối: không ghi gì thì lưới an toàn `mc != lay.mut_seen && !consumed` của 3.19 ép layout toàn trang. Luật op 2/op 3 của 3.19 cho attr khác giữ nguyên. Sửa chú thích ponytail :1148-1151 theo.
  - `pub fn sty_restyle_ex(doc, cs, roots: &Vec<i32>, selfs: &Vec<i32>, vw, vh, cache) -> i32`. Thân là `sty_restyle` :3470-3531 (đã có sửa của 3.19). `sty_restyle` còn `let none: Vec<i32> = Vec::new(); return sty_restyle_ex(doc, &mut *cs, roots, &none, vw, vh, &mut *cache);`. Test cũ :4085, :4128 giữ nguyên.
    - vòng :3494 chạy `ri` từ 0 tới `roots.len() + selfs.len()`. `ri < roots.len()` là root; còn lại là self `s = selfs[ri - roots.len()]`. Roots đi trước: self nằm trong cây con đã xong thì bị `covered` bỏ qua.
    - `done` có 3 giá trị: 0 chưa; 1 đã restyle cả cây con; 2 chỉ restyle riêng node. `covered` giữ `done[a] == 1` (:3509). Kiểm bỏ trùng của 3.19 đổi thành `done[r] != 0`.
    - self: bỏ qua nếu `doc.kinds[s] != 2`. Kiểm root/html, chain, covered, detached, bloom chain như root (:3500-3526). Rồi thay `done[r] = 1;` và `sty_walk` (:3527-3528) bằng:
    ```
    let (o1, o2, o3, o4) = if s < cs.fp_old_n { sty_fp_calc(&*cs, s) } else { (-1, -1, -1, -1) };
    let osc = cs.cust_scope[s];
    cs.share_taint = 0;
    let _fs = sty_resolve_element(&mut *cs, doc, s, doc.parents[s], &*cache, &mut bl, &mut rule_active,
                                  &ent_first_use, &seg_next, &seg_base, vw, vh, root_fs);
    cs.share_ok[s] = if cs.share_taint == 0 { 1 } else { 0 };
    cs.resolved_elems += 1;
    cs.last_restyle += 1;
    if cs.dmg_on == 1 { sty_damage_node(&mut *cs, s, o1, o2, o3, o4); }
    let (n1, n2, n3, n4) = sty_fp_calc(&*cs, s);
    if o1 == -1 || n1 != o1 || n2 != o2 || n3 != o3 || n4 != o4 || cs.cust_scope[s] != osc {
        let mut c = doc.first_child[s];
        while c >= 0 {
            let _e = sty_walk(doc, &mut *cs, c, &*cache, &mut bl, &mut rule_active, &ent_first_use,
                              &seg_next, &seg_base, vw, vh, root_fs);
            c = doc.next_sibling[c];
        }
        done[s] = 1;
    } else {
        done[s] = 2;
    }
    ```
    So từng trường, không so tuple. Con chỉ đọc `s` qua các cột kế thừa (`p_*`, :2322-2432) và scope biến CSS. 4 nhóm vân tay của 3.19 phủ mọi cột, nên vân tay và `cust_scope` giữ nguyên thì cây con không đổi. Bloom: `sty_resolve_element` ghi word của `s` (:2457-2474), con đọc đúng.
  - `web_sync_style_into` (sau 3.19): op 1 vào `selfs` (3.19 đang gộp op 0, 1 vào `roots`). Điều kiện :1244 thêm `|| selfs.len() > 0`. :1245 gọi `sty_restyle_ex(doc, &mut *cs, &roots, &selfs, vw, vh, &mut *cache)`.
- **Các bước:**
  1. Trường `inv_*`, `sty_inv_build`, `sty_inv_not`, `sty_inv_add`, `sty_inv_flags`; test `sty_inv_flags_table`.
  2. `sty_restyle_ex`, `done` 3 giá trị, wrapper; test `sty_inv_self_stops`.
  3. `web_attr_inv_flags`, nhánh attributes, `selfs` trong `web_sync_style_into`; 4 test web.
  4. Chạy trang color-change, ghi số `restyled` trước và sau vào `tests/pages/README.md`.
- **Tham chiếu:** `ST:style/invalidation/element/invalidation_map.rs:324-336` (`InvalidationMap`: class/id/attr → selector phụ thuộc), `:178-182` (combinator → Descendants/Siblings); `LB:Libraries/LibWeb/CSS/Invalidation/AttributeInvalidator.cpp:19` (`invalidate_style_after_attribute_change`); `LB:Libraries/LibWeb/CSS/StyleInvalidation.h:15` (`InvalidationLevel`).
- **Test:**
  - `sty_inv_flags_table` (style.fer): sheet `.q ~ p{color:red} div:not(.x) p{color:red} a:link{color:red} [hidden]{display:none} .a > b{color:red} #m{color:red}`. Tính bằng `sty_compute_css_cached_for_test` (:4141), rồi `sty_inv_build`. Kỳ vọng: `a:cellpadding` 2, `a:align` 1, `a:style` 1, `c:x` 2, `a:href` 1, `a:hidden` 1, `c:q` 4, `c:a` 2, `i:m` 1, `c:nope` 0.
  - `sty_inv_self_stops` (style.fer): sheet `[data-k]{color:blue}`.
    - `<p id=p style="color:red"><span>x</span></p>`: tính full, `dom_set_attr(p, "data-k", "")`, `sty_restyle_ex(..., &[], &[p], ...)` trả 1; `span` vẫn đỏ.
    - bỏ `style` của p, làm lại: trả ≥ 3; `p`, `span` xanh dương. Vân tay mọi node bằng một lượt full mới (cách so như :4085).
  - Test web dùng `web_test_page` (:6473), `web_test_eval` (:6479), `web_host_sync_lay_style` (:1260). Ghi `n0 = dirty_log.len()` trước mỗi lệnh:
    - `web_inv_class_unused`: `<style>.a p{color:red} h1 + p{color:blue}</style><div id=d><p>a</p></div>`. `d.className='nope'` → mọi entry mới là `d*4 + 3`. `d.setAttribute('data-x','1')` → cũng vậy;
    - `web_inv_class_desc`: trang trên, `d.className='a'` → có `d*4 + 0`; sync xong `p` đỏ;
    - `web_inv_sibling`: `<style>.a + p{color:red}</style><div id=w><span id=s></span><p>b</p></div>`. `s.className='a'` → có `w*4 + 0`; sync xong `p` đỏ;
    - `web_inv_self_count`: `<style>h1 + p{margin:0}</style><div><h1 id=t><span>x</span></h1>` + 200 `<p>y</p>` + `</div>`. `t.style.color='red'` → entry mới đúng một: `t*4 + 1`. `web_host_sync_lay_style` trả ≤ 4 (h1, span, chữ, cộng 1 dư). Ở `aade22d` số này > 200.
- **Xong khi:** 6 test qua; :4085, :4128 vẫn qua. Tay: `drive-bg.ps1 -Work C:\t\inv -Url <color-change.html> -Extra "--perf-log=1" -Steps "wait:9000"`; `logstat.ps1 -Log C:\t\inv\run.log -Match "damage=1" -Field restyled` có max ≤ 5 (h1 của fixture có 2 span lồng và 1 nút chữ).
- **Rủi ro:**
  - Style đọc attr ngoài selector mà map thiếu khoá thì style sai. Đã grep `dom_get_attr|dom_has_attr|attr_names\[` trong style.fer dưới :4000: hint :2249-2294 (có khoá cố định); class/id :2451-2453 (khoá `c:`/`i:`); inline :2523 (`a:style`); chọn donor :3265-3313 (không đổi kết quả); bloom :3417-3421 (chỉ loại sớm); gom sheet :3578-3593 (luật style/link → full). Ghi danh sách này vào chú thích trên `sty_inv_build`: thêm chỗ đọc attr mới thì thêm khoá. `--style-verify` (3.24) bắt lệch.
  - Đường self dừng ở `s` khi vân tay giữ nguyên. Thiếu một cột trong vân tay (rủi ro của 3.19) giờ làm cả con cháu sai, không chỉ sót vẽ lại. `--style-verify` bắt được ca này.

#### 3.24 Giá trị CSS có kiểu
- **Phụ thuộc:** 3.19 (`sty_fp_calc` để so), 3.21 (`WebPage.verify`; cờ `--style-verify` của 3.1)
- **Ước lượng:** 12 giờ
- **File:**
  - sửa `src/css.fer`: tách bảng unit của `css_parse_length` :614-672 ra `css_len_split` và `css_len_apply`;
  - sửa `src/style.fer`: `StyleCache` :1706-1752 và literal :1754-1798; vòng khai báo :2021-2041; thêm `StyWin` trước `sty_visit_chain` :2072; khối thắng :2154-2159; `sty_hint` :2208-2216; `sty_apply_hints` :2253-2300; `sty_resolve_element` :2307-2997; 9 helper :771-1035; `sty_walk` :3337-3398;
  - sửa `src/webhost.fer`: thêm `web_host_style_verify`; gọi trong `web_page_render_parts` (:6172) sau :6177.
- **Thiết kế:**
  - Chi phí hiện tại, mỗi phần tử:
    - cấp 3 vector cỡ `nprops` (:2433-2443), thêm vector `vals` (:2566-2583);
    - thắng cascade thì chép chuỗi (:2157);
    - `sty_resolve_vars` gọi `css_lower` trên mọi giá trị thắng (:706), dù không có `var(`;
    - 82 lời gọi helper lại `css_trim`, `css_lower` rồi parse chuỗi (:778, :802, :820, :871).
    - `sty_value_ok` (:2033) chỉ chạy một lần lúc nạp sheet. Không phải chi phí cascade.
  - Tên: REWRITE :58 ghi "(kind, unit, num, str_id)". Plan dùng cột SoA song song với `decl_pid`/`decl_ok` (:1724-1725): `decl_kind`, `decl_unit`, `decl_num`, thêm `decl_code` (mã enum hoặc mã css-wide) và `decl_color` (i64). `str_id` chính là chỉ số khai báo `di`; chuỗi vẫn ở `cache.sheet.decl_value[di]`, không thêm cột.
  - Mã `decl_kind`: 0 chuỗi (đi đường cũ); 1 css-wide (`decl_code` 1 inherit, 2 initial, 3 unset/revert); 2 enum (`decl_code` = mã); 3 màu (`decl_code` 1 = currentcolor, 0 = dùng `decl_color`); 4 độ dài (`decl_unit`, `decl_num`); 5 phải qua bước var (rỗng hoặc có `var(`).
  - `pub fn css_len_split(t: &str) -> (i32, f64)` (css.fer, đặt trước :614). `t` đã trim và hạ chữ thường:
    - `auto`, `none`, `normal` → (0, 0.0);
    - `css_parse_number` hỏng → (−1, 0.0); `calc(...)` rơi vào đây;
    - unit: "" và `px` 1; `%` 2; `em` 3; `rem` 4; `vw` `svw` `dvw` `lvw` 5; `vh` `svh` `dvh` `lvh` 6; `vmin` 7; `vmax` 8; `pt` 9; `pc` 10; `in` 11; `cm` 12; `mm` 13; `ex` `ch` 14; khác −1.
  - `pub fn css_len_apply(u: i32, v: f64, em: f64, rem: f64, vw: f64, vh: f64) -> CssLen`: chép nguyên biểu thức từng nhánh cũ (ví dụ `v * 96.0 / 2.54`), nên trùng từng bit. 0 → `CssLen { kind: 3, px: 0.0, pct: 0.0 }`; −1 → `css_len_invalid()` (:468).
  - `css_parse_length` còn 3 bước: `t = css_lower(&css_trim(tok))`; `calc(` → `css_parse_calc` như cũ; `let (u, v) = css_len_split(&t); return css_len_apply(u, v, em, rem, vw, vh);`. Chỉ còn một bảng unit.
  - `StyleCache` thêm 5 cột trên và `typed_off: i32` (literal: 5 × `Vec::new()`, 0). Trong vòng :2021-2041, ngay trước `d += 1` (:2040), gọi `sty_decl_type_push(&mut *cache, d)`. Hàm push đúng 1 phần tử vào mỗi cột. `decl_pid`/`decl_ok` chỉ được push ở :2025-2037 (đã grep), nên chỉ số luôn khớp `decl_value`:
    - `pid = cache.decl_pid[d]`; `pid < 0` hoặc `cache.decl_ok[d] == 0` → kind 0;
    - `v = cache.sheet.decl_value[d].clone()`; `low = css_lower(&css_trim(&v))`;
    - `low.len() == 0` hoặc `css_find(&low, "var(", 0) >= 0` → kind 5. Cùng phép thử với `sty_resolve_vars` (:706-707) và kiểm rỗng của bước var (:2573);
    - `inherit`, `initial`, `unset`, `revert` → kind 1 (như :778-790);
    - `sty_prop_type(pid) == 2`: `c = sty_enum_code(pid, &v)`; `c >= 0` → kind 2;
    - `== 3`: `low == "currentcolor"` → kind 3 code 1; không thì `c = css_parse_color(&css_trim(&v))`; `c >= 0` → kind 3 code 0, `decl_color` c;
    - `== 4`: `(u, n) = css_len_split(&low)`; `u >= 0` → kind 4;
    - còn lại kind 0.
  - `fn sty_prop_type(pid: i32) -> i32`. Nhóm theo helper mà phần compute gọi (đã grep :2595-2997): enum `0 1 7 9 10 11 24-27 38-43 46 47 52-56 64 78 79`; màu `2 3 28-31`; độ dài `12-19 32-37 48-51 59 60 61 65 66`; còn lại 0. Xếp nhầm vẫn đúng: đường nhanh nào cũng trả đúng kết quả của đường chuỗi trên cùng chuỗi. Xếp nhầm chỉ mất đường nhanh.
  - `StyWin` thay `best_key`, `best_val`, `has`, `vals`:
    ```
    pub struct StyWin {
        key: Vec<i64>,      // khoá cascade thắng; -1 = chưa có
        di: Vec<i32>,       // khai báo sheet thắng; -1 = chuỗi nằm ở val
        val: Vec<String>,   // hint, inline, kết quả thay var
        has: Vec<i32>,
        touched: Vec<i32>,  // pid đã ghi; dùng lại slot
        tn: i32,
    }
    ```
    - `sty_win_new()`: 4 vector cỡ `sty_prop_count()` (−1, −1, "", 0); `touched` rỗng; `tn = 0`.
    - `sty_win_reset(win)`: mỗi `t < tn`: `pid = touched[t]`; `key[pid] = -1; di[pid] = -1; has[pid] = 0`. Rồi `tn = 0`.
    - `sty_win_set(win, pid, key, di, v: &str)`: `key < win.key[pid]` thì return (giữ luật `>=` của :2155). `win.key[pid] < 0` thì ghi `pid` vào `touched[tn]` theo mẫu dùng lại slot, `tn += 1`. Ghi `key`, `di`, `has = 1`. `di < 0` thì `val[pid] = String::from(v)`.
    - `sty_win_str(win, cache, pid) -> String`: `has == 0` → ""; `di >= 0` → `cache.sheet.decl_value[di].clone()`; còn lại `val[pid].clone()`.
  - Nối dây:
    - `sty_walk` tạo `let mut win = sty_win_new();` một lần trước vòng; truyền `&mut win` vào lời gọi resolve :3368. Đường self của 3.23 tạo một `win` trước vòng `ri`.
    - `sty_resolve_element` thêm tham số `win: &mut StyWin`. Thay :2433-2443 bằng `sty_win_reset(&mut *win);`.
    - `sty_visit_chain`: 3 tham số `best_key`, `best_val`, `has` → `win: &mut StyWin`. :2155-2159 thành `if cache.decl_ok[di] == 1 { sty_win_set(&mut *win, pid, key, di, ""); }`. 4 lời gọi (:2486, :2494, :2513, :2518): thay `&mut best_key, &mut best_val, &mut has,` bằng `&mut *win,`.
    - `sty_hint(win: &mut StyWin, prop: &str, value: &str)`: thân thành `if pid >= 0 && sty_value_ok(pid, value) { sty_win_set(&mut *win, pid, key, -1, value); }`. `sty_apply_hints(doc, node, tag, win: &mut StyWin)`; trong :2253-2300 thay `sty_hint(&mut *best_key, &mut *best_val, &mut *has,` bằng `sty_hint(&mut *win,`. Lời gọi :2520 thành `sty_apply_hints(doc, node, &tag, &mut *win);`.
    - inline :2536-2540 thành `if pid >= 0 && sty_value_ok(pid, &value) { sty_win_set(&mut *win, pid, key, -1, &value); }`.
    - bước var :2566-2583 thay bằng vòng trên `touched`. Thứ tự pid không quan trọng: bước var chỉ đọc `cs.cust_*`.
    ```
    let mut t = 0;
    while t < win.tn {
        let pid = win.touched[t];
        let di = win.di[pid];
        if win.has[pid] == 1 && (di < 0 || cache.typed_off == 1 || cache.decl_kind[di] == 5) {
            let resolved = sty_resolve_vars(&sty_win_str(&*win, cache, pid),
                    &cs.cust_values, &cs.cust_map, &cs.cust_sc_parent, cs.cust_scope[node]);
            if css_trim(&resolved).len() == 0 { win.has[pid] = 0; }
            win.val[pid] = resolved;
            win.di[pid] = -1;
        }
        t += 1;
    }
    ```
    - helper :771-1035. Chữ ký `vals: &Vec<String>, has: &Vec<i32>,` → `win: &StyWin, cache: &StyleCache,` (8 hàm một dòng; `sty_len_or` :840-841 hai dòng, sửa tay). `sty_keyword_mode(vals, has,` → `sty_keyword_mode(win, cache,` (8 chỗ). `vals\[\([a-z0-9]*\)\]\.clone()` → `sty_win_str(win, cache, \1)` (9 chỗ: :778, :802, :820, :871, :907, :932, :961, :993, :1028). `has[pid]` (:772) → `win.has[pid]`.
    - phần compute :2585-2997: `(&vals, &has,` → `(&*win, cache,` (82 chỗ); `vals\[\([0-9]*\)\]\.clone()` → `sty_win_str(&*win, cache, \1)` (7 chỗ: :2609, :2657, :2675, :2869, :2875, :2881, :2887).
    - kiểm sau sed: `grep -n 'best_key\|best_val\|&has\b' src/style.fer` rỗng; `grep -n 'vals\[' src/style.fer` chỉ còn trong `sty_consider_custom` (:3001-3016).
  - Đường nhanh, chỉ khi `di = win.di[pid] >= 0`. `typed_off == 1` thì bước var đã đặt mọi `di = -1`, nên helper không cần xét cờ:
    - `sty_keyword_mode`: sau nhánh `has == 0`: kind 1 → code 1 trả 1, code 2 trả 2, code 3 trả `if sty_is_inherited(pid) { 1 } else { 2 }`; kind 2..4 → trả 0;
    - `sty_enum_or`: sau mode, kind 2 → `return cache.decl_code[di];`;
    - `sty_color_or`: sau mode, kind 3 → code 1: `pid == 2` trả `parent_color`, không thì `current`; code 0 trả `cache.decl_color[di]`;
    - `sty_len_or`: sau mode, kind 4 → `l = css_len_apply(cache.decl_unit[di], cache.decl_num[di], em, rem, vw, vh)`. Bỏ trim/lower và nhánh fit-content: chuỗi đó không qua `css_parse_number`, không thể là kind 4. Rồi vào kiểm fallback cũ (:881-896) như thường. Viết `let mut l = css_len_invalid(); if fast { l = ...; } else { <code cũ :871-880> }` để khỏi phụ thuộc `if` có giá trị nhiều lệnh;
    - 5 helper còn lại chỉ hưởng đường nhanh của `sty_keyword_mode`.
  - Kiểm chéo: `pub fn web_host_style_verify(host: &WebHost, cs: &ComputedStyles, vw: f64, vh: f64) -> String` (webhost.fer):
    - `let mut c2 = sty_cache_new(); c2.typed_off = 1;` (3.25 thêm `rc_off = 1`, 3.26 thêm `bloom_off = 1`);
    - `let fresh = sty_compute_cached(&host.doc, &host.sheet_nodes, &host.sheet_css, "", vw, vh, &mut c2);` (chữ ký style.fer:3553-3556, giống lời gọi webhost.fer:1264);
    - duyệt từ `host.doc.root` bằng stack `first_child`/`next_sibling`. Không so theo chỉ số: node đã tách khỏi cây giữ giá trị cũ;
    - mỗi node so 4 nhóm `sty_fp_calc` từng trường;
    - trả `style-verify ok nodes=N` hoặc `style-verify mismatch node=X fp=lay|stk|bake|pnt` (nhóm lệch đầu tiên);
    - `web_page_render_parts`: sau :6177 thêm `if (page.verify & 2) != 0 { <đẩy chuỗi vào notes của 3.19> }`.
- **Các bước:**
  1. `css_len_split`, `css_len_apply`; `css_parse_length` gọi qua; test `css_len_split_apply_values`. `ferra test` toàn bộ.
  2. Test `sty_bench_wikipedia` trên style chưa đổi. Ghi số gốc vào `tests/pages/README.md`.
  3. `StyWin` + sed, chưa có đường nhanh. `ferra test` xanh. Bước này chỉ đổi chỗ chứa, không đổi kết quả.
  4. 5 cột, `sty_prop_type`, `sty_decl_type_push`, đường nhanh 4 helper, bước var bỏ qua kind ≠ 5. Test `sty_typed_matches_string`.
  5. `web_host_style_verify`, nối bit 2 của `verify`. Chạy Wikipedia và color-change.
  6. Chạy lại bench, ghi số.
- **Tham chiếu:** `LB:Libraries/LibWeb/CSS/StyleValues/LengthStyleValue.h:18` (`LengthStyleValue`: số + đơn vị, đổi ra px khi compute); `ST:style/properties/declaration_block.rs:227` (`PropertyDeclarationBlock`: khai báo đã parse có kiểu); `LBR:css/style_value.rs:1862` (`StyleValueData`), `:1889` (`Calculated`; ở đây calc vẫn đi đường chuỗi).
- **Test:**
  - `css_len_split_apply_values` (css.fer). em 16, rem 10, vw 1000, vh 500: `2em` 32; `1.5rem` 15; `10vw` 100; `10vh` 50; `1vmin` 5; `1vmax` 10; `12pt` 16; `1pc` 16; `1in` 96; `2.54cm` và `25.4mm` 96 (sai ≤ 1e-9); `2ex` 16; `50%` kind 2 pct 50; `auto` kind 3; `abc` kind 0. Mỗi ca thêm `assert!` rằng `kind`, `px`, `pct` bằng `css_parse_length` cùng tham số.
  - `sty_typed_matches_string` (style.fer). Fixture Wikipedia (`sty_read_fixture` :3959, `html_parse`). Gọi `sty_compute_css_cached_for_test` (:4141) hai lần: cache thường, cache `typed_off = 1`. Mọi node `< doc.kinds.len()` (fixture mới parse, không có node tách rời): 4 nhóm `sty_fp_calc` bằng nhau. Thêm `assert!`: số khai báo có `decl_kind` 2, 3, 4 đều > 0, tức đường nhanh thật sự chạy.
  - `sty_bench_wikipedia` (style.fer). Fixture + `html_parse` một lần; một cache; 1 lượt khởi động (parse sheet) rồi 10 lượt `sty_compute_css_cached_for_test`, đo `std::time::monotonic_nanos()` quanh mỗi lượt, lấy min (khỏi sort). Ghi `sty-bench ms_min=X resolved=R shared=S` vào `/tmp/sty-bench.txt` bằng `std::fs::write` (mẫu net.fer:3370-3375), vì `ferra test` ẩn output của test qua (SPEC.md §8.3 :763-797). Test chỉ `assert!(min > 0)`.
- **Xong khi:**
  - 3 test qua; :3997, :4085, :4128, :4195 vẫn qua;
  - Wikipedia và color-change chạy với `--style-verify`: `(Select-String -Path C:\t\sv\run.log -Pattern "style-verify mismatch").Count` bằng 0, và có ít nhất 1 dòng `style-verify ok`;
  - bench `ms_min` ≤ 0.7 × số gốc. Không đạt mà verify sạch thì vẫn merge, ghi số vào README; 3.25 và 3.26 còn gỡ tiếp.
- **Rủi ro:**
  - Sed 82 chỗ, hỏng một dấu là lỗi biên dịch hàng loạt. Làm bước 3 riêng, chưa đổi hành vi.
  - `StyWin` dùng lại giữa các phần tử. Quên reset một pid thì giá trị rò sang phần tử sau. Reset ở đầu resolve; test so 3000+ phần tử bắt được.
  - `--style-verify` tốn một lượt style toàn trang mỗi render. Chỉ bật khi kiểm, không bật trong lượt đo fps.

#### 3.25 Rule cache
- **Phụ thuộc:** 3.24 (`StyWin`, `decl_kind`), 3.19 (`sty_fp_calc`)
- **Ước lượng:** 10 giờ
- **File:**
  - sửa `src/style.fer`: `ComputedStyles` (:54), `sty_new` :1079, `sty_grow` :1588; `StyWin` (3.24); `StyleCache` + literal (`rc_off`); `sty_visit_chain` sau :2147; `sty_resolve_element` (đầu hàm, sau :2518, trước :2996); `sty_walk` nhánh donor :3355-3366;
  - sửa `src/loader.fer`: dòng `style-stats` :726;
  - sửa `src/webhost.fer`: `web_host_style_verify` (3.24) thêm `c2.rc_off = 1`.
- **Thiết kế:**
  - REWRITE :57: cache "danh sách rule khớp + style cha → style tính xong". Khoá đúng như vậy, cộng mọi thứ resolve đọc ngoài rule và cha.
  - Hash tập rule khớp. `StyWin` thêm `mh1: i64`, `mh2: i64`; `sty_win_reset` đặt 0. Trong `sty_visit_chain`, ngay sau `let order = seg_base[u] + local;` (:2147):
    ```
    win.mh1 = (win.mh1 + sty_mix(order as i64, 1073741789)) % 1073741789;
    win.mh2 = (win.mh2 + sty_mix(order as i64, 1000000007)) % 1000000007;
    ```
    Phép cộng giao hoán, nên thứ tự bucket không đổi hash. Mỗi lần dùng rule có `order` riêng. Cùng tập `order` thì cùng khai báo và cùng khoá cascade (spec, origin, important đều theo rule, :2139-2143).
  - `fn sty_mix(x: i64, p: i64) -> i64`: `h = (x % p + p) % p; h = (h + 1) % p; h = (h * 48271) % p; h = h ^ (h >> 7); h = (h * 69621) % p; return h;`. Không tràn: h < 2^30, tích < 2^47.
  - `ComputedStyles` thêm:
    - bảng `rc_key: Vec<i64>`, `rc_node: Vec<i32>`: 4096 phần tử −1, tạo trong `sty_new` :1079;
    - cột theo node `rc_of: Vec<i64>`, `rc_fp: Vec<i64>`: −1, trong `sty_new` và `sty_grow` :1588 (mẫu `while cs.x.len() < n { cs.x.push(-1); }`). Không đưa vào `sty_fp_calc`; `sty_copy_node` không chép;
    - đếm `rc_hits`, `rc_stores` (0).
  - `StyleCache` thêm `rc_off: i32` (0).
  - `fn sty_rc_parent_fp(cs: &mut ComputedStyles, p: i32) -> i64`: `cs.rc_fp[p] >= 0` thì trả luôn. Không thì `(a, b, c, d) = sty_fp_calc(&*cs, p)`; `g1`, `g2` gấp `g = (g * 131 + norm(x)) % P` qua a, b, c, d (`norm(x) = (x % P + P) % P`; P1 = 1073741789 cho g1, P2 = 1000000007 cho g2); `cs.rc_fp[p] = g1 * 1000000007 + g2`. Gấp cả 4 nhóm: con có thể kế thừa bất kỳ cột nào của cha.
  - Khoá node: gấp `h1 = (h1 * 131 + norm1(x)) % P1` (h1 bắt đầu 7) và `h2 = (h2 * 137 + norm2(x)) % P2` (h2 bắt đầu 7) qua: `mh` (mh1 cho h1, mh2 cho h2), `sty_rc_parent_fp(&mut *cs, parent)`, `sty_key_hash(1, &tag)`, `fx(root_fs)`, `fx(vw)`, `fx(vh)`. `key = h1 * 1000000007 + h2` (< 2^60). `fx(v) = (v * 64.0).round() as i64` (SPEC.md:519).
  - Tra, trong resolve, sau visit `idx_any` (:2517-2518), trước hint (:2520). `rc_ok = false` (bỏ qua) khi:
    - `cache.rc_off == 1`; `parent < 0`; `node == doc.html` (root_fs đổi theo html, :2590);
    - `tag == "td" || tag == "th"`: cellpadding đọc từ bảng tổ tiên (:2286-2294), không nằm trong style cha;
    - `sty_has_hint(doc, node)` (:2245-2251): hint đọc attr của chính node;
    - `dom_has_attr(doc, node, "style")`;
    - `cust_w_names.len() > 0`: node mở scope biến mới;
    - một pid trong `win.touched` có `has == 1`, `di >= 0` và `cache.decl_kind[di] == 5`: giá trị dùng `var()` phụ thuộc scope, không nằm trong khoá.
  - Phần compute (:2585-2997) chỉ đọc `doc.html` (:2590), không đọc attr, tag hay anh em (đã quét). Nên các điều kiện trên là đủ.
  - `rc_ok` thì `slot = (key % 4096 + 4096) % 4096`; `src = cs.rc_node[slot]`. Trúng khi `cs.rc_key[slot] == key && src >= 0 && src != node && cs.rc_of[src] == key`:
    ```
    sty_copy_node(&mut *cs, node, src);
    cs.cust_scope[node] = if parent >= 0 { cs.cust_scope[parent] } else { -1 };
    cs.rc_of[node] = key;
    cs.rc_hits += 1;
    return cs.font_size[node];
    ```
    `sty_copy_node` chép cả `cust_scope` của src (:3253), nên phải ghi đè bằng scope cha (như :2550-2552). `share_ok` vẫn đúng: matching đã chạy, `share_taint` đã tính. Word bloom của node đã ghi ở :2455-2474 trước khi tra.
  - Ghi: trước `return font_size;` (:2996), nếu `rc_ok`: `cs.rc_key[slot] = key; cs.rc_node[slot] = node; cs.rc_of[node] = key; cs.rc_stores += 1;`.
  - Hết hạn: đầu `sty_resolve_element` đặt `cs.rc_of[node] = -1; cs.rc_fp[node] = -1;`. Nhánh donor của `sty_walk` (sau `sty_copy_node` :3356) cũng vậy. Node đổi style thì mục trỏ tới nó tự hỏng (`rc_of[src] != key`). Lượt full tạo `cs` mới (`sty_new`), bảng rỗng. `rc_fp` cha luôn tính sau khi cha xong: duyệt sâu trước; đường self của 3.23 resolve `s` trước khi đi con.
  - `loader.fer:726`: thêm `rc_hits={} rc_stores={}` vào chuỗi `style-stats`.
  - `ponytail:` hai hash 30 bit; va chạm cỡ 2^-60 mỗi cặp, cho style sai chứ không crash. `--style-verify` (cache `rc_off = 1`) bắt được. Nâng cấp: lưu danh sách `order` đã sort, so đúng khi trúng.
- **Các bước:**
  1. `mh1`/`mh2`, `sty_mix`, cột `rc_*`, `rc_off`; chỉ ghi, chưa tra. `ferra test` xanh.
  2. Tra, điều kiện bỏ qua, hết hạn; 5 test.
  3. `style-stats` thêm `rc_hits`, `rc_stores`. Chạy lại bench của 3.24, ghi số.
  4. `web_host_style_verify` thêm `c2.rc_off = 1`. Chạy Wikipedia với `--style-verify`.
- **Tham chiếu:** `ST:style/rule_cache.rs:143` (`RuleCache`: theo rule node, trả style đã tính); `ST:style/rule_cache.rs:24` (`RuleCacheConditions`: điều kiện ngoài rule như font-size gốc, viewport; ở đây gấp thẳng vào khoá).
- **Test** (style.fer, dùng `sty_compute_css_cached_for_test` :4141 trừ khi ghi khác):
  - `sty_rc_hits_cousins`: 1000 × `<div class=r><span class=a>x</span></div>`, sheet `.a{color:red}`. `rc_hits >= 990`; mọi span đỏ (`sty_test_color` :4147).
  - `sty_rc_skip_inline`: `<div class=r><span class=a style="color:blue">x</span></div><div class=r><span class=a>x</span></div>`, cùng sheet → span 2 đỏ. Đảo thứ tự hai div → span có `style` vẫn xanh.
  - `sty_rc_stale_donor`: `<div><span id=a class=a>x</span></div><div><span id=b class=a>x</span></div>`, sheet `.a{color:red} .z{color:green}`. Full xong: `dom_set_attr(a, "class", "z")`, `sty_restyle(&[a])` → a xanh lá. Rồi `sty_restyle(&[b])` → b vẫn đỏ (slot cũ trỏ tới a, nhưng `rc_of[a]` đã đổi), `rc_hits` không tăng.
  - `sty_rc_skip_cellpadding`: `<table cellpadding=5><tr><td>a</td></tr></table><table cellpadding=9><tr><td>b</td></tr></table>`. `padding_top` (cột :81) của td a là 5, của td b là 9.
  - `sty_rc_matches_off`: fixture Wikipedia; cache thường và cache `rc_off = 1`; mọi node 4 nhóm fp bằng nhau; lượt thường có `rc_hits > 0`.
- **Xong khi:** 5 test qua; test của 3.23, 3.24 vẫn qua; mở Wikipedia, dòng `style-stats` trong log có `rc_hits=` > 0; `--style-verify` sạch như 3.24; bench ghi số mới vào README.
- **Rủi ro:**
  - Resolve đọc thêm thứ gì ngoài rule khớp, style cha, root_fs, viewport mà chưa vào khoá hay điều kiện bỏ qua thì cache trả style sai. Đã quét: attr chỉ đọc ở hint (:2249-2294), class/id (:2451-2453), inline (:2523). Thêm chỗ đọc mới thì thêm điều kiện bỏ qua; ghi chú điều này trên hàm tra. `sty_rc_matches_off` và `--style-verify` bắt.
  - Trang ít phần tử "anh em họ" giống nhau thì tỉ lệ trúng thấp. Chi phí tra nhỏ (gấp 6 số, 1 phép chia dư). Xem `rc_hits` trong `style-stats`.

#### 3.26 Bucket attribute và bloom đếm
- **Phụ thuộc:** 3.23 (`sty_restyle_ex`, đường self). Lịch đặt sau 3.24, 3.25, nên code mẫu dùng `&mut *win` của 3.24. Làm trước 3.24 thì giữ `&mut best_key, &mut best_val, &mut has,` như :2486.
- **Ước lượng:** 12 giờ
- **File:**
  - sửa `src/css.fer`: chú thích :66; vòng `key_kind` :2374-2394;
  - sửa `src/style.fer`: `StyleCache` :1706-1752 và literal :1754-1798 (`idx_attrs`, `bloom_off`); khối bloom :1805-1835; `sty_idx_bucket` :1850-1872; `sty_index_rule` :1882-1891; `sty_visit_chain` :2078-2079, :2114-2132; `sty_resolve_element` :2313, :2455-2474, :2485-2518; `sty_walk` :3337-3398; xoá `sty_bloom_node` :3400-3427; `sty_restyle_ex` (3.23, gốc :3470-3531); lượt full :3659-3664, :3686;
  - sửa `src/webhost.fer`: `web_host_style_verify` (3.24) thêm `c2.bloom_off = 1`.
- **Thiết kế:**
  - Hiện trạng:
    - chỉ mục có id, class, tag (:1726-1728). Rule có compound chủ thể chỉ gồm attribute nằm ở `idx_any`, nên mọi phần tử đều chạy matcher cho nó. Ví dụ rule UA `[hidden] { display: none }` (:1038);
    - compound chủ thể có kind 24 (`:hover`…) hay 26 (pseudo-element) thì rule không bao giờ khớp (css.fer:3014-3017; danh sách tên ở :1952). Rule đó vẫn nằm trong bucket, vẫn tốn một lần matcher;
    - bloom: 32 word mỗi node (`STY_BW` :1808). Lượt full và mỗi lần `sty_restyle` cấp `n × 32` số i32 (:3659-3664, :3476-3481), `n` là số node của cả document. Đổi màu một phần tử vẫn trả O(n) chỉ cho bloom; chia sẻ style chép thêm 32 word (:3357-3363).
  - Khoá mới trong css.fer, vòng :2379-2393:
    - cạnh :2374-2375 thêm `let mut attr_name = String::from("");` và `let mut never = false;`;
    - nối vào chuỗi `if` :2382-2391:
      ```
      } else if kind >= 4 && kind <= 10 && attr_name.len() == 0 {
          attr_name = sheet.simp_name[idx].clone();
      } else if kind == 24 || kind == 26 {
          never = true;
      }
      ```
    - sau khối `if compounds > 0` (:2376-2394), trước push :2395:
      ```
      if never {
          key_kind = 5;
          key_name = String::from("");
      } else if key_kind == 0 && attr_name.len() > 0 {
          key_kind = 4;
          key_name = attr_name.clone();
      }
      ```
    - chú thích :66: `// rightmost-compound index key: 0 any, 1 type, 2 class, 3 id, 4 attr (only when no 1-3), 5 never (top-level kind 24/26, in no chain; drop 24 here once it can match)`.
    - vì sao đúng:
      - kind 4-10 chỉ khớp khi phần tử có attr đó (css.fer:2905-2908), so đúng byte với `doc.attr_names` (:2813-2822). Tên trong selector đã hạ chữ thường (:2021) rồi mới lưu (:2026, :2071). Nên chỉ cần tra theo tên attr có trên phần tử;
      - kind 24/26 ở mức đỉnh compound chủ thể làm matcher trả false. `:not(:hover)` là kind 25 ở mức đỉnh; kind 24 nằm trong arena not, không đụng tới, rule vẫn ở `idx_any`;
      - rule đang có khoá 1-3 giữ nguyên bucket. Kind 1 thắng attr (`input[type=hidden]` vẫn vào bucket `input`).
  - style.fer, chỉ mục:
    - `StyleCache` thêm `idx_attrs: HashMap<String, i32>` sau `idx_tags` (:1728). Literal: `let attrs: HashMap<String, i32> = HashMap::new();` cạnh :1757, `idx_attrs: attrs,` sau :1780. Thêm `bloom_off: i32` (0) cuối struct và literal.
    - `sty_idx_bucket`: thêm `} else if kind == 4 { cache.idx_attrs.get(name) }` vào nhánh tra :1851-1857 và `} else if kind == 4 { cache.idx_attrs.insert(String::from(name), b); }` vào nhánh ghi :1864-1870. Bắt buộc: nhánh `else` hiện tại đẩy mọi kind khác vào `idx_tags`.
    - `sty_index_rule` :1886: `} else {` → `} else if kind != 5 {`. Rule kind 5 không vào chuỗi nào. `anc_*`, `rule_pos` vẫn tính như cũ, vì chúng là mảng song song theo rule.
    - `sty_resolve_element`, ngay trước visit `idx_any` (:2517):
      ```
      if cache.idx_attrs.len() > 0 {
          let mut ai = 0;
          while ai < doc.attr_count[node] {
              match cache.idx_attrs.get(&doc.attr_names[doc.attr_first[node] + ai]) {
                  Some(b) => {
                      sty_visit_chain(cache.idx_head[b], &mut *cs, cache, doc, node, parent >= 0, bc, &mut *rule_active, ent_first_use, seg_next, seg_base, vw, vh,
                          &mut *win, &mut cust_w_names, &mut cust_w_vals, &mut cust_w_keys, &mut cust_w_idx);
                  }
                  None => {}
              }
              ai += 1;
          }
      }
      ```
      Cách tra như :3296. Không cần bỏ trùng như vòng class (:2498-2505): tên attr trên một phần tử là duy nhất (tokenizer giữ cái đầu, tokenizer.fer:60; `dom_set_attr` ghi đè, dom.fer:499-509). Mỗi rule nằm đúng một bucket, nên không bị thăm hai lần; `mh1/mh2` của 3.25 vẫn đúng. Thứ tự thăm không đổi cascade (:2476-2479).
  - Bloom đếm, thay `sty_bloom_set/has` :1822-1835:
    ```
    // Counting ancestor bloom, one per walk, frames pushed/popped
    // along the path. Same two positions per key as the old bitset.
    pub struct StyBloom {
        c: Vec<i32>,     // STY_BITS counters
        keys: Vec<i32>,  // hashes pushed; -1 opens a node frame
        top: i32,
    }
    ```
    - `fn sty_bc_new() -> StyBloom`: `c` gồm `STY_BITS` số 0, `keys` rỗng, `top` 0;
    - `fn sty_bc_put(bc: &mut StyBloom, v: i32)`: `if bc.top < bc.keys.len() { bc.keys[bc.top] = v; } else { bc.keys.push(v); } bc.top += 1;` (mẫu dùng lại slot của `sty_walk` :3387-3392);
    - `fn sty_bc_add(bc: &mut StyBloom, h: i32)`: `p1 = h % STY_BITS; p2 = (h / STY_BITS) % STY_BITS; bc.c[p1] += 1; bc.c[p2] += 1; sty_bc_put(&mut *bc, h);`;
    - `fn sty_bc_has(bc: &StyBloom, h: i32) -> bool`: `bc.c[p1] > 0 && bc.c[p2] > 0`;
    - `fn sty_bc_push_node(bc: &mut StyBloom, doc: &Document, node: i32)`: `sty_bc_put(&mut *bc, -1)`; `doc.kinds[node] != 2` thì return; rồi tag (1), id (3), từng class (2) qua `sty_bc_add(&mut *bc, sty_key_hash(..))`. Thân lấy từ `sty_bloom_node` :3413-3426;
    - `fn sty_bc_pop(bc: &mut StyBloom)`: `while bc.top > 0 { bc.top -= 1; let h = bc.keys[bc.top]; if h < 0 { return; } bc.c[h % STY_BITS] -= 1; bc.c[(h / STY_BITS) % STY_BITS] -= 1; }`. Rỗng thì không làm gì.
    - `sty_key_hash` luôn ≥ 0 (:1812-1820, chia dư số dương), nên −1 làm vạch frame được.
    - Vị trí giống hệt bitset cũ. Lúc resolve node X, filter chứa khoá của mọi tổ tiên X, đúng như word của cha cũ (:2457). Nên kết quả loại không đổi trên cùng trang.
    - `ponytail:` 960 ô i32, hai vị trí lấy từ một hash 30 bit. Stylo dùng 4096 ô u8 (REWRITE :55). Nâng lên 4096 ô khi tỉ lệ `bloom_rejects / bloom_checks` trong `style-stats` tụt trên trang sâu.
  - Nối vào đường đi:
    - `sty_visit_chain` :2078-2079: `pbase: i32, bl: &Vec<i32>` → `has_parent: bool, bc: &StyBloom`. Khối :2114-2132 thành:
      ```
      if ac > 0 {
          if !has_parent {
              continue;
          }
          if cache.bloom_off == 0 {
              let af = cache.anc_first[rule];
              cs.bloom_checks += 1;
              let mut ai = 0;
              let mut ok = true;
              while ai < ac && ok {
                  if !sty_bc_has(bc, cache.anc_hash[af + ai]) {
                      ok = false;
                  }
                  ai += 1;
              }
              if !ok {
                  cs.bloom_rejects += 1;
                  continue;
              }
          }
      }
      ```
    - `sty_resolve_element` :2313: `bl: &mut Vec<i32>` → `bc: &StyBloom`. Xoá :2455-2474 (pbase, nbase, chép word, ghi khoá). 4 lời gọi :2485, :2493, :2512, :2517: `pbase, &*bl,` → `parent >= 0, bc,` (chuỗi giống nhau, sed được).
    - `sty_walk`:
      - :3338: `bl: &mut Vec<i32>` → `bc: &mut StyBloom`;
      - ngay sau `let node = stack[top];` (:3349), trước khi đọc `doc.parents`:
        ```
        if node < 0 {
            sty_bc_pop(&mut *bc);   // the frame's whole subtree is done
            continue;
        }
        ```
        Không tăng `visited`;
      - nhánh donor: xoá chép word :3357-3363. Khoá của node do frame lo, không phụ thuộc donor;
      - :3368: `&mut *bl` → `&*bc`;
      - sau khối element/non-element (:3377), trước khi gom con (:3378):
        ```
        if doc.first_child[node] >= 0 {
            sty_bc_push_node(&mut *bc, doc, node);
            if top < stack.len() { stack[top] = -1; } else { stack.push(-1); }
            top += 1;
        }
        ```
        Vạch −1 nằm dưới các con trên stack, nên chỉ pop sau cả cây con. Node lá không mở frame. `sty_walk` trả về thì filter cân bằng như lúc vào.
    - `sty_restyle_ex` (thân :3470-3531 sau 3.23):
      - :3476-3481 → `let mut bc = sty_bc_new();`. :3483 `bi = 0;` → `let mut bi = 0;` (khai báo cũ ở :3477 bị xoá theo);
      - chain :3521-3526 → `let mut ci = chain.len() - 1; while ci >= 0 { sty_bc_push_node(&mut bc, doc, chain[ci]); ci -= 1; }`. Chain luôn tận cùng ở `doc.root` (:3518); root không phải phần tử, chỉ mở frame rỗng;
      - root: `sty_walk(..., &mut bc, ...)`, rồi pop đúng `chain.len()` frame;
      - self (code của 3.23): resolve `s` với `&bc`. Nhánh đi con: `sty_bc_push_node(&mut bc, doc, s)` trước vòng `while c >= 0`, `sty_bc_pop(&mut bc)` sau vòng. Pop `chain.len()` frame sau cả hai nhánh (`done[s] = 1` và `2`). Câu "Bloom: `sty_resolve_element` ghi word của `s`" trong 3.23 hết đúng, thay bằng frame này.
    - Lượt full: :3659-3664 → `let mut bc = sty_bc_new();` (`bi` chỉ dùng ở đó); :3686 `&mut bl` → `&mut bc`.
    - Xoá `STY_BW` :1808, viết lại chú thích :1805-1807 cho bloom đếm, xoá `sty_bloom_set/has` và `sty_bloom_node`. Giữ `STY_BITS`. 3.25 có câu "Word bloom của node đã ghi ở :2455-2474"; tra rule cache không đọc bloom nên không ảnh hưởng.
  - `bloom_off = 1` bỏ bước loại sớm. Chỉ dùng để so: `--style-verify` và test.
  - Bỏ qua: bucket cho pseudo-class hiếm khác (21-23) và cờ "bucket đủ để match" (REWRITE :54). Thêm khi `idx_any` hay matcher vẫn chiếm phần lớn `walk_ms` sau 3.26.
- **Các bước:**
  1. css.fer khoá 4, 5 và chú thích; style.fer `idx_attrs`, `sty_idx_bucket`, `sty_index_rule`, vòng attr trong resolve. Test `sty_attr_bucket`. Chạy cả `ferra test`.
  2. `StyBloom` và 6 hàm; test `sty_bc_pushpop`.
  3. Nối vào visit_chain, resolve, walk, restyle_ex, lượt full; xoá word cũ; `bloom_off`. Chạy :4196, :4085, :4128 và test của 3.23-3.25.
  4. Test `sty_bloom_off_same`, `sty_bloom_restyle_chain`; `c2.bloom_off = 1` trong verify.
  5. Đo: bench của 3.24; trang color-change trước và sau 3.26 (field `style_ms`). Ghi vào `tests/pages/README.md`.
- **Tham chiếu:** `ST:selectors/bloom.rs:68` (`CountingBloomFilter`), `:104` (`insert_hash`), `:111` (`remove_hash`), `:120` (`might_contain_hash`); `ST:style/bloom.rs:63` (`StyleBloom`), `:179` (`push`), `:200` (`pop`); `ST:style/selector_map.rs:153` (`attribute_hash`), `:283-284` (tra theo từng tên attr của phần tử), `:432-434` (rule vào `attribute_hash`).
- **Test** (style.fer):
  - `sty_bc_pushpop`: `h = sty_key_hash(2, "a")`. Frame 1 thêm h, frame 2 thêm h (`sty_bc_put(-1)` rồi `sty_bc_add`). `sty_bc_has` đúng. Pop một lần: vẫn đúng (bitset không làm được). Pop lần hai: sai, `bc.top == 0`. Pop khi rỗng: `top` vẫn 0.
  - `sty_attr_bucket`: `<html><body><p data-x=1 class=q>a</p><p hidden>b</p><p>c</p></body></html>`, sheet `[data-x]{color:red} .q:hover{color:blue} p::before{color:blue} :not(:hover){font-weight:700}`, qua `sty_compute_css_cached_for_test` (:4141). Kỳ vọng:
    - đúng 1 rule có `rule_key_kind == 4` và `rule_key_name == "data-x"`; rule UA `[hidden]` (:1038) cũng là 4;
    - `.q:hover` và `p::before` là 5; `:not(:hover)` là 0;
    - đi chuỗi `idx_any` (`r = cache.idx_any; while r >= 0 { ...; r = cache.idx_next[r]; }`): không có rule kind 4 hay 5;
    - p thứ nhất đỏ (`sty_test_color` :4147), p thứ ba không đỏ; p thứ hai `display == 2` (none, :332); mọi p có `font_weight == 700`.
  - `sty_bloom_off_same`: fixture Wikipedia (`sty_read_fixture` :3959, như :3997). Hai cache, cache thứ hai `bloom_off = 1`. `sty_compute_cached(&doc, &nodes, &css, "", 1280.0, 800.0, ...)` mỗi cache một lần. `sty_test_same(&doc, &a, &b)` (:4071). `a.bloom_rejects > 0` (UA có `ul ul`, :1054); `b.bloom_checks == 0`.
  - `sty_bloom_restyle_chain`: `<div class=o><div class=i><section id=s><p>x</p></section></div></div><div class=i id=d><p>y</p></div>`, sheet `.o .i p{color:red}`, cache như :4085. Full xong: `dom_set_attr` `data-z` cho `s` và `d`; `r0 = cs.bloom_rejects`; `sty_restyle` với roots `[s, d]` trong một lần gọi. Kỳ vọng: p x đỏ, p y không đỏ, `cs.bloom_rejects > r0` (chỉ đúng khi frame chain của `s` đã pop trước khi đi `d`, nên `.o` không còn trong filter). `sty_test_same` với một lượt full mới.
- **Xong khi:**
  - 4 test qua; :4196, :4085, :4128 và test của 3.23-3.25 vẫn qua. `grep -n "STY_BW\|sty_bloom_set\|sty_bloom_has\|sty_bloom_node" src/style.fer` không ra dòng nào;
  - Wikipedia và color-change với `--style-verify` sạch như 3.24;
  - color-change: `drive-bg.ps1 -Work C:\t\bc -Url <color-change.html> -Extra "--perf-log=1" -Steps "wait:9000"`; `logstat.ps1 -Log C:\t\bc\run.log -Match "damage=1" -Field style_ms` có p50 thấp hơn số trước 3.26 và max ≤ 1.0. Ghi cả hai số vào `tests/pages/README.md`.
- **Rủi ro:**
  - Lệch frame. Thiếu một lần pop chỉ làm loại ít đi, style vẫn đúng. Pop thừa làm mất khoá tổ tiên, style sai. `sty_bc_pop` dừng ở vạch nên không ăn quá một frame mỗi lần gọi. `sty_bloom_restyle_chain`, `sty_bloom_off_same` và `--style-verify` (`bloom_off = 1`) bắt lỗi này.
  - `sty_bc_push_node` đọc lại `class`, `id` của phần tử có con (resolve đã đọc một lần). Bench mà thấy chậm thì cho resolve trả sẵn 3 nhóm hash.
  - Sau này cho kind 24 khớp (`:hover` thật) thì phải bỏ 24 khỏi điều kiện `never` (đã ghi trong chú thích :66).

### Thứ tự làm và đường găng

- Phụ thuộc lấy từ dòng **Phụ thuộc** của từng task. Tổng ước lượng: 273 giờ.
- Đường găng theo phụ thuộc: 3.2 → 3.3 → 3.5 → 3.11 → 3.12 → 3.13 → 3.14 → 3.15 → 3.16, dài 102 giờ.
- Các chuỗi khác ngắn hơn. 3.7 → 3.10 → 3.11 → … → 3.16 dài 88 giờ. 3.1 → 3.19 → 3.20 → 3.21 → 3.24 → 3.25 dài 68 giờ.
- Lịch hai người. Số là giờ làm, tính từ đầu đợt:

| Người A (DL, compositor) | Giờ | Người B (đo, kênh, style/layout) | Giờ |
|---|---|---|---|
| 3.2 | 0-10 | 3.1 | 0-8 |
| 3.3 | 10-20 | 3.9 | 8-11 |
| 3.4 | 20-30 | 3.7 | 11-21 |
| 3.5 | 30-44 | 3.10 | 21-31 |
| 3.6 | 44-56 | 3.19 | 31-43 |
| 3.8 | 56-66 | 3.23 | 43-57 |
| 3.11 | 66-76 | 3.20 | 57-71 |
| 3.12 | 76-88 | 3.21 | 71-83 |
| 3.13 | 88-100 | 3.22 | 83-93 |
| 3.14 | 100-114 | 3.24 | 93-105 |
| 3.15 | 114-124 | 3.25 | 105-115 |
| 3.16 | 124-134 | 3.26 | 115-127 |
| | | 3.17 | 127-133 |
| | | 3.18 | 133-139 |

- A làm 134 giờ, B làm 139 giờ. Đợt xong sau khoảng 139 giờ làm.
- Chỗ hai làn chờ nhau:
  - 3.8 (A, bắt đầu giờ 56) cần 3.7 (B, xong giờ 21);
  - 3.11 (A, giờ 66) cần 3.10 (B, xong giờ 31);
  - 3.22 (B, giờ 83) cần 3.8 và 3.11 (A, xong giờ 76). Chỉ dư 7 giờ. A trễ hơn thế thì B làm 3.24 trước, rồi quay lại 3.22.
- Lúc đo được từng cổng:
  - G2, G5: sau 3.22, khoảng giờ 93. Đo lại G5 sau 3.26 (giờ 127), vì `style_ms` còn giảm;
  - G1, G6: sau 3.14, khoảng giờ 114;
  - G3: đo được từ giờ 114, chốt sau 3.15 (giờ 124);
  - G4: sau 3.17 (giờ 133). 3.17 chỉ cần 3.5, nên B rảnh thì làm sớm hơn.
- G5 trượt vì `style_ms` thì đưa 3.26 lên ngay sau 3.23. 3.26 chỉ cần 3.23.
- Có người thứ ba thì giao 3.17, 3.18, 3.24, 3.25, 3.26.
- Một người làm: 3.1, 3.9, 3.2, 3.3, 3.4, 3.5, 3.17, 3.6, 3.7, 3.8, 3.10, 3.11, 3.12, 3.13, 3.14, 3.15, 3.16, 3.18, 3.19, 3.20, 3.21, 3.22, 3.23, 3.24, 3.25, 3.26. Thứ tự này thoả mọi phụ thuộc.
- Cuối đợt chạy lại cả 6 cổng trên cùng một bản build. Ghi số vào `tests/pages/README.md`.

### Cổng của đợt

Chuẩn bị chung:
- Máy NITRO V15, bản release (REWRITE :148).
  - Build: `shell-windows/build.sh` (`ferra check`, `ferra build --target windows-x86_64`, :8-9). Cờ build release riêng: chưa kiểm.
  - Cài: `shell-windows/packaging/install.ps1` chép exe vào `%LOCALAPPDATA%\FerBrowser` (:9, :12). Đó là `-Exe` mặc định của drive-bg.ps1 (:4).
- drive-bg.ps1:24 không đặt `$Url` trong ngoặc kép, mà đường repo có dấu cách. Vì vậy chép trang ra `C:\t\pages`:
  ```
  robocopy tests\pages C:\t\pages /E
  Copy-Item tests\fixtures\wikipedia-web-browser.html C:\t\pages\wiki.html
  $D = "shell-windows\scripts\drive-bg.ps1"; $L = "shell-windows\scripts\logstat.ps1"; $U = "file:///C:/t/pages"
  ```
- Mọi lệnh dùng `-Boot 3000`. Mặc định 20000 (:4, chờ ở :29) chỉ làm lần chạy dài thêm.
- Baseline: chạy cùng lệnh trên bản trước đợt 3 (đường FBSH, 3.1). Ghi vào `tests/pages/README.md`.
- Chạy `--bg` thì `DwmFlush` có thể về ngay, compositor chuyển sang timer (3.13). G1 và G3 chạy thêm một lần với `-NoBg` (3.1). Kỳ vọng `pacing=dwm`, cùng ngưỡng.
- Số đo trượt sát ngưỡng (lệch trong 10%) thì chạy lại 2 lần. Đạt khi 2 trong 3 lần đạt. Ghi cả 3 lần vào README.

#### G1. Renderer treo vẫn cuộn 60 fps, chrome không giật (REWRITE :247)
- Trang: `longscript.html`. Script `while(true)` sau 2 s (REWRITE :154); 3.1 thêm 300 `<p>`.
- Lệnh:
  ```
  & $D -Work C:\t\g1 -Url "$U/longscript.html" -Boot 3000 -Extra "--perf-log=1 --autoscroll=8" -Steps "wait:1500;click:<ax>,<ay>;char:abcdefghijklmnopqrst;wait:18000"
  ```
  - Bấm vào ô địa chỉ rồi gõ chữ, để chrome đổi trong lúc renderer treo. Lúc gõ (khoảng giây 4.5) renderer đã treo, hộp "Trang không phản hồi" chưa hiện.
  - Ô địa chỉ: x từ 120, y từ 46 tới 77, theo px logic (main.fer:2387-2407). WM_LBUTTONDOWN chia toạ độ cho `sc` (main.fer:4559-4560). Vậy `ax = 200·sc/100`, `ay = 62·sc/100`, với `sc` lấy ở dòng `dpi` của run.log.
- Mốc log: `comp fps`, `browser 1s`, `rx 1s`.
- Đạt khi:
  - `& $L -Log C:\t\g1\run.log -Match "comp fps=" -Field fps -SkipFirst 4` có `avg ≥ 58` và `min ≥ 55`;
  - cùng lệnh với `-Field late` có `sum ≤ 2`;
  - cùng lệnh với `-Field chrome_lag_ms` có `max > 0` (chrome có đổi thật) và `max ≤ 20`;
  - `& $L -Log C:\t\g1\run.log -Match "browser 1s" -Field worst_loop_ms -SkipFirst 4` có `max ≤ 20`;
  - renderer treo thật: `(Select-String C:\t\g1\run.log -Pattern "rx 1s").Count` ≤ 5. Không treo thì có khoảng 22 dòng.
- Hộp "Trang không phản hồi" (REWRITE :209, đợt 2, chưa kiểm) hiện sau 5 s không có Pong. Nó thuộc chrome, autoscroll vẫn chạy. Không bấm vào hộp.

#### G2. Thêm 1000 `<li>` dưới 16 ms (REWRITE :248)
- Trang: `li1000.html` (3.1).
- Lệnh, chạy 5 lần:
  ```
  1..5 | % { & $D -Work "C:\t\g2_$_" -Url "$U/li1000.html" -Boot 3000 -Extra "--perf-log=1" -Steps "waitlog:render-pass restyled=\d{4}:15000;wait:500" }
  & $L -Log (1..5 | % { "C:\t\g2_$_\run.log" }) -Match "render-pass restyled=\d{4}" -Field total_ms
  ```
- Mốc log: dòng `render-pass` có `restyled` 4 chữ số (lượt sau khi append), `layout-verify`.
- Đạt khi:
  - `p50 < 16` trên 5 dòng (mỗi lần chạy một dòng);
  - `(Select-String C:\t\g2_*\run.log -Pattern "restyled=\d{4} .*layout=partial").Count` bằng 5. Điều kiện này chặn ca layout cả trang tình cờ nhanh trong khi 3.20 hỏng;
  - một lần thêm `--verify-layout` vào `-Extra` (Work `C:\t\g2v`): có `layout-verify ok`, không có `layout-verify mismatch`.
- `total_ms` gồm cả `encode_ms`, chặt hơn REWRITE. Trượt chỉ vì encode thì tính `style_ms + layout_ms + paint_ms` của từng dòng. Trung vị tổng đó dưới 16 là đạt đúng chữ REWRITE. Ghi cả hai số.

#### G3. Cuộn Wikipedia liên tục ≥ 55 fps (REWRITE :249)
- Trang: `wiki.html` (fixture 423504 byte).
- Lệnh:
  ```
  & $D -Work C:\t\g3 -Url "$U/wiki.html" -Boot 3000 -Extra "--perf-log=2 --autoscroll=12" -Steps "wait:20000"
  & $L -Log C:\t\g3\run.log -Match "comp fps=" -Field fps -SkipFirst 3
  & $L -Log C:\t\g3\run.log -Match "comp frame" -Field dt_ms -SkipFirst 180
  ```
- Mốc log: `comp fps` (mỗi giây), `comp frame` (mỗi khung, chỉ có với `--perf-log=2`).
- Đạt khi: lệnh 2 có `min ≥ 55` ("liên tục" là từng giây, không lấy trung bình); lệnh 3 có `p95 ≤ 20`.
- 12 px mỗi khung là 720 px/s, đổi chiều ở hai đầu trang (3.1). Vậy tile mới được raster suốt lúc đo.
- Trượt thì xem `raster_ms`, `compose_ms`, `blit_ms`, `tiles` của dòng `comp fps` để biết phần nào chậm (rủi ro 1, 2).

#### G4. `opacity:.5` hiển thị đúng (REWRITE :250)
- Trang: `opacity.html` (3.1): div đỏ 300×300 `opacity:.5`, con absolute xanh dương 200×200, cùng ở (0,0).
- Lệnh:
  ```
  & $D -Work C:\t\g4 -Url "$U/opacity.html" -Boot 3000 -Steps "wait:1000;dump:op;pixel:100,100;pixel:250,250"
  ```
- Mốc log: dòng `pixel x,y = r,g,b` do drive-bg in (3.1).
- Đạt khi:
  - `pixel 100,100` (con xanh, trong nhóm): r và g trong 125-130, b ≥ 253. Ra `(127,63,191)` là còn nhân alpha từng lệnh, tức sai;
  - `pixel 250,250` (chỉ có div đỏ): r ≥ 253, g và b trong 125-130;
  - chạy lại với `-Extra "--no-compositor"` (Work `C:\t\g4b`) ra cùng kết quả;
  - test `pai_opacity_group_pixels` (3.17) và `dlr_group_opacity_overlap` (3.5) qua.

#### G5. Đổi `color` một phần tử: không layout, khung mới dưới 4 ms (REWRITE :251)
- Trang: `color-change.html` (3.1). Đổi `style.color` của `h1` 10 lần, cách nhau 500 ms, bắt đầu sau 2 s.
- Lệnh:
  ```
  & $D -Work C:\t\g5 -Url "$U/color-change.html" -Boot 3000 -Extra "--perf-log=1" -Steps "wait:9000"
  & $L -Log C:\t\g5\run.log -Match "damage=1 layout=none layout_units=0 paint=partial" -Field total_ms -Under 4
  (Select-String C:\t\g5\run.log -Pattern "damage=1 layout=(partial|full)").Count
  ```
- Mốc log: dòng `render-pass` (`damage`, `layout`, `paint`, `total_ms`).
- Đạt khi:
  - lệnh 2 có `n ≥ 10` và `under ≥ 9`. Cho phép lần đầu chậm vì cache còn lạnh;
  - lệnh 3 ra 0: không lượt `damage=1` nào chạy layout. Đây là phần "đếm bằng log".
- "Khung mới" ở đây là `total_ms` của renderer (style + layout + paint + encode). Phần raster tile hỏng ở compositor đo bằng `raster_ms` của `comp frame`, không tính vào ngưỡng này.
- Chạy thêm một lần với `--style-verify`: không có `style-verify mismatch`.

#### G6. Cuộn thuần: renderer không render, chỉ nhận offset (REWRITE :252)
- Lần 1, autoscroll:
  ```
  & $D -Work C:\t\g6a -Url "$U/wiki.html" -Boot 3000 -Extra "--perf-log=1 --autoscroll=12" -Steps "wait:15000"
  & $L -Log C:\t\g6a\run.log -Match "rx 1s" -Field render_pass -SkipFirst 3
  ```
  Lặp lệnh logstat với `-Field k12`, `-Field k11`, `-Field pipe_input`. Đạt khi `render_pass` max 0, `k12` max 0, `k11` min > 0, `pipe_input` max 0.
- Lần 2, wheel qua `PostMessageW` (bước `wheel` của 3.1):
  ```
  & $D -Work C:\t\g6b -Url "$U/wiki.html" -Boot 3000 -Extra "--perf-log=1" -Steps "wait:2000;wheel:-3;wait:300;wheel:-3;wait:300;wheel:-3;wait:300;wheel:3;wait:2000"
  ```
  Cùng `-SkipFirst 3`. Đạt khi `render_pass` max 0, `pipe_input` max 0 (wheel không qua pipe), `k11` sum > 0.
- Mốc log: `rx 1s` của renderer.
- Fixture không có `addEventListener`, `onscroll`, `onwheel` (đã grep). Vì vậy compositor không gửi 15 và không chờ renderer.
- Đối chứng: chạy lần 1 không có `--autoscroll`. Đối chứng cũng có `render_pass` > 0 (timer của script trang) thì tính theo hiệu: cuộn không làm tăng `render_pass` và `k12`.

### Rủi ro lớn và điều kiện dừng

Rủi ro lớn:
1. Raster tile chậm. Dấu hiệu: `raster_ms` chia `tiles` của `comp fps` trên 3 ms, G3 trượt. Lùi theo thứ tự:
   - tile chỉ có nền thì tô thẳng, không duyệt item;
   - tile 512×256 để bớt chi phí cố định mỗi tile;
   - dời ảnh cũ bằng `ScrollDC`, chỉ vẽ dải mới lộ ra.
2. Hợp thành và blit chậm. Dấu hiệu: `compose_ms + blit_ms` trên 8 ms ở 1920×1080. Lùi: `--comp-ui-blit`; chỉ blit vùng đổi (`SetDIBitsToDevice` nhận toạ độ và cỡ vùng đích).
3. Panic trong luồng compositor làm thoát cả browser. Panic là exit 101, không unwind (REWRITE :136). Chặn: bên đọc kiểm mọi word lấy từ shm (luật 6 của 3.7), fuzz test ở 3.11. Lùi: `--no-compositor`.
4. `DwmFlush` về ngay khi chạy `--bg`, RDP, hoặc cửa sổ thu nhỏ. 3.13 chuyển sang timer. Timer chỉ đúng giờ khi đã gọi `timeBeginPeriod(1)` (3.9).
5. Vẽ GDI từ luồng không tạo cửa sổ (`GetDC`, `SetDIBitsToDevice` trong luồng compositor). Thấy nháy hoặc mất khung lúc kéo cỡ cửa sổ thì dùng `--comp-ui-blit`.
6. Bộ nhớ tăng:
   - tile khoảng 18 MiB ở 1920×1080 (3.12);
   - sprite tối đa 2M px, hai ảnh B và W, khoảng 16 MiB (3.15);
   - vùng xfer 8 MiB mỗi renderer (3.7).
   Ghi Private Bytes lúc chạy G3 vào README, cạnh baseline.
7. DPI 125%: biên tile nhân `s` ra số lẻ, có thể hở 1 px giữa hai tile. Kiểm bằng `cmpimg` với đường `--no-compositor` ở DPI 125%. Lệch thì làm tròn biên tile theo px thiết bị.
8. Layout từng phần ít khi chạy trên trang thật. Lượt cần layout mà trang có float hay abs ở bất kỳ đâu thì full (`ponytail:` 3.20, đếm cả trang ở layout.fer:114-115). Fixture Wikipedia có float, nên G2 chỉ chứng minh trên `li1000.html`. G5 không bị ảnh hưởng, vì lượt không cần layout không xét float (3.20).
9. Ký tự mới làm `font_gen` đổi, nên lượt sau là full (vòng đo advance ở main.fer:1609-1612). Trang liên tục gõ chữ mới sẽ hay bị full.
10. Đột biến không vào log:
    - gõ phím vào input (webhost.fer:6244);
    - childList chỉ có removed (:1175-1183);
    - characterData không ở `<style>` và không phải anh em (:1195-1205).
    3.19 sửa các chỗ đã biết. Chỗ còn sót do `mc`/`consumed`, `--verify-layout`, `--style-verify` bắt.
11. JS đọc layout (`web_ensure_layout`, webdom.fer:1168-1187, `lay_document` ở :1181-1182) vẫn layout toàn trang (`ponytail:` 3.20). Trang đọc `offsetTop` mỗi khung sẽ chậm.
12. Đường `&mut` lồng mất ghi trên bản Windows (webhost.fer:1270-1272). Hàm mới đụng cache phải nhận `&mut WebHost`, như 3.23.
13. Trên `li1000`, unit là cả `<ul>`. Chi phí tăng theo độ dài danh sách (rủi ro của 3.20). `layout_ms` trên 8 thì thêm nhánh append.

Điều kiện dừng:
- G3 dưới 45 fps sau khi đã thử cả ba đường lùi ở rủi ro 1: dừng phần tile, để `--no-compositor` làm mặc định, báo người giao trước khi làm tiếp.
- Corpus còn `layout-verify mismatch` sau hai lần thắt điều kiện (mục 4 của `lay_propagate`, 3.21): cho `lay_update` luôn trả full. G2 coi như trượt, báo người giao.
- Còn `style-verify mismatch`: bật mặc định cờ tắt bước gây lệch (`typed_off`, `rc_off` hoặc `bloom_off` = 1). Ghi lại trang và node lệch.
- Compositor panic khi chạy corpus: để `--no-compositor` làm mặc định tới khi sửa xong.
- Một task vượt gấp đôi ước lượng: dừng, ghi lý do, báo người giao rồi mới làm tiếp.

### Sửa REWRITE.md

1. :220
   - Sai: "34 loại lệnh ở `LBC:display_list/commands.rs:20`". Enum `DisplayListCommandType` ở :20 có 50 variant (:21-70).
   - Sai: `LB:Services/Compositor/CompositorWebContentServer.ipc:46` là một dòng chú thích.
   - Sửa: "50 loại lệnh"; `CompositorWebContentServer.ipc:55` (`update_display_list`).
2. :221
   - Sai: `SV:components/shared/paint/lib.rs:334`.
   - Sửa: `:330` (`pub fn send_display_list`).
3. :60
   - Sai: "`RestyleHint` có SELF, DESCENDANTS, RECASCADE" không phải tên thật.
   - Sửa: `RESTYLE_SELF` (:13), `RESTYLE_DESCENDANTS` (:23), `RECASCADE_SELF` (:26), `RECASCADE_DESCENDANTS` (:32) của `RestyleHint` (`ST:style/invalidation/element/restyle_hints.rs:11`).
4. :58
   - Sai: ghi "Calc". Tên variant thật là `Calculated` (`LBR:css/style_value.rs:1889`).
   - Sai: `style.fer:2033` chỉ chạy lúc nạp sheet (dựng `decl_ok`), không phải mỗi lần cascade.
   - Sửa: chi phí mỗi lần cascade là :2157 (chép `decl_value`), :2433-2443 (cấp mảng thắng), style inline :2522-2544, thay `var()` :2566-2583, 82 lời gọi helper parse và 7 chỗ đọc chuỗi trực tiếp (3.24). Cột "Còn thiếu": thay "(kind, unit, num, str_id)" bằng các cột `decl_*` của 3.24.
5. :61
   - Thiếu: nhánh full của `web_sync_style_into` (webhost.fer:1249-1253) thay cả `cs`. Vì vậy chỉ đường `sty_restyle` có damage.
   - Sửa: thêm "Lượt full thì `dmg_max = 3`, `relayout_all = 1` (3.19)".
6. :104 và :137
   - Sai: :104 "renderer gửi `DisplayList` qua pipe"; :137 "tuần tự hóa thành `Vec<u8>` rồi gửi qua `mpsc`".
   - Sửa: DL đi qua shm riêng, ring SPSC chở word `Vec<i64>` (3.4, 3.7). Pipe chỉ chở message điều khiển. Luồng UI và compositor nói chuyện bằng `PostThreadMessageA` (`CMP_*`) và ô `SH_*` trong khối `win_words_new(1024)` (3.10). Không dùng `mpsc`.
7. :232
   - Sai: "BGRA"; "cho mỗi scroll root"; "Giữ `sh_raster_scroll` làm đường dự phòng".
   - Sửa: BGRX, 2 px mỗi word `i64`. Tile chỉ cho root scroll; scroller lồng vẽ vào tile của root (3.12, 3.16). Fixed và sticky thành sprite (3.15). Đường dự phòng là FBSH qua `dlr_tile` (bước 6 của 3.5, và 3.18), không phải `sh_raster_scroll`.
8. :234
   - Sai: `RequestFrame(max_fps)`.
   - Sửa: 117 không có payload (`ponytail:` ở bảng 3.7). Thêm: "`DwmFlush` hỏng hoặc về ngay thì chạy timer theo `cmp_pacing_next`; cả hai tiến trình gọi `timeBeginPeriod(1)` (3.13)".
9. :237
   - Sai: "2 = overflow".
   - Sửa: "2 = vẽ lại box cha (đổi thứ tự xếp chồng: `z_index`, cờ `opacity < 1`)". Đổi overflow thuộc mức 3 (3.19).
10. :238
    - Sai: "`needs_layout` lan lên tổ tiên … Chỉ dựng lại danh sách con bị đánh dấu".
    - Sửa: "`needs_layout` chỉ đánh dấu unit (`lay_find_units`, 3.20). Tổ tiên không layout lại; chiều cao lan lên bằng `lay_propagate` (3.21). Unit dựng lại cả cây con (`ponytail:`, khác `LBR:layout/tree_builder/driver.rs:36`)".
11. Sau :244, thêm đoạn "Hiện trạng cần biết trước khi làm":
    - sticky làm như relative (layout.fer:2217); fixed cuộn theo trang;
    - layout nướng nền, `text-decoration`, opacity vào run inline (layout.fer:1162-1173);
    - webdom.fer:261 bỏ tên attr và giá trị cũ khi gọi `web_mark_dirty`;
    - childList chỉ có removed, và characterData không phải anh em, không vào log (webhost.fer:1175-1183, :1195-1205);
    - gõ phím vào input đi vòng qua log (`web_page_input_edit`, webhost.fer:6244); bỏ trùng ở :1118 so với mục cuối kể cả khi mục đó đã sync;
    - paint quét mọi marker cho mỗi box (paint.fer:217-235);
    - advance glyph về muộn nên phải layout thêm lượt (main.fer:1609-1612);
    - JS đọc layout thì layout toàn trang (webdom.fer:1181-1182);
    - `cellpadding` không có trong `sty_has_hint` (style.fer:2245-2251, đọc ở :2293);
    - số thứ tự li đếm lại từ anh em (layout.fer:2319-2343);
    - mảng bloom `n · STY_BW` cấp mỗi lượt restyle (style.fer:3476-3481; 3.26 bỏ);
    - bấm checkbox không đánh dấu vẽ lại (webdom.fer:736-746; ô vẽ ở paint.fer:1044-1051);
    - bước `var()` cấp chuỗi mỗi node (style.fer:2566-2583);
    - raster duyệt mọi item mỗi lần vẽ (`pai_raster_packed_images` paint.fer:817, vòng :837);
    - đổi attr là restyle cả cây con (webhost.fer:1184-1194);
    - `[hidden]` nằm trong `idx_any` (style.fer:1038).
12. Bảng message :437-469
    - Thiếu kind của đợt 3. Thêm 11-15 và 117-120 theo bảng ở 3.7.
    - :460: 107 `FramePresented` chỉ gửi trên đường FBSH. Có compositor thì `doc_h` đi trong header 118 (3.4), offset đi trong 11.
    - :445: có compositor thì không dùng 7 `ScrollTo`. Browser post `CMP_SCROLL_TO` cho luồng compositor (3.14); JS cuộn bằng 119. Giữ 7 cho `--no-compositor`.
    - :441: `restore_scroll_y` của 3 `Navigate` được áp bằng 119 sau mỗi 118 (3.14).

---

# Kế hoạch thi công đợt 4

> Ghi chú đọc
> - Số dòng lấy ở ferbrowser HEAD `aade22d` và Ferra 4.11.0. Đợt 1–3 sẽ dời code: `main.fer` tách ra `host.fer`, `renderer.fer`, `ipc.fer`, `ipcwin.fer`. Khi số dòng lệch thì tìm theo tên hàm. Chỗ dựa vào code đợt 1–3 (chưa có ở HEAD) ghi "chưa kiểm".
> - Đường dẫn ngắn: `net.fer`, `http2.fer`, `webhost.fer`, `webdom.fer`, `loader.fer`, `compat.fer`, `jsinterp.fer`, `jsbuiltins.fer`, `url.fer`, `bytes.fer`, `lib.fer` ở `ferbrowser/src/`. `main.fer`, `win32.fer`, `persist.fer`, `pages.fer` ở `ferbrowser/shell-windows/src/`. `SPEC` = `ferra-lang/ferra/docs/SPEC.md`. `elf.rs` = `ferra-lang/ferra/src/elf.rs`.
> - Tham chiếu ở `browser-refs/`. `LB:` = `ladybird/`: `WebContentClient.ipc`, `WebContentServer.ipc` ở `Services/WebContent/`; `StorageJar.cpp`, `PermissionManager.h/.cpp`, `FileDownloader.h/.cpp`, `Profile.cpp`, `Application.cpp` ở `Libraries/LibWebView/`; `StorageAreaMirrorClient.cpp` ở `Libraries/LibWeb/StorageAPI/`; `Document.cpp` ở `Libraries/LibWeb/DOM/`. `SV:` = `servo/components/`: `storage/storage_thread.rs`, `net/resource_thread.rs`. `CR:` = `chromium-docs/`, thư mục phẳng, đường dẫn gốc nối bằng `_`: `CR:download_file_impl.cc`, `CR:download_utils.cc`, `CR:download_item_impl.cc` là `components_download_internal_common_<tên>`; `CR:download_item.h` là `components_download_public_common_download_item.h`; `CR:download_target_determiner.cc` là `chrome_browser_download_download_target_determiner.cc`; `CR:download_manager_impl.cc` là `content_browser_download_download_manager_impl.cc`.
> - Kind message mới chọn để không đụng bảng REWRITE.md:436-470 (đang dùng 1–10 và 101–116).

## Đợt 4: Network service, storage, download, profile, quyền

### Mục tiêu và phạm vi

Mục tiêu (REWRITE.md:254-308):
- Mọi request mạng của mọi tab đi qua network service (gọi tắt **netsvc**) trong browser process. Cookie jar, HTTP cache và download là của chung.
- Renderer không mở socket. Nó xin tài nguyên qua IPC: request, response cắt chunk, cancel.
- `document.cookie` hỏi browser đồng bộ. Tab A đặt cookie thì request kế tiếp của tab B có cookie đó.
- localStorage bền qua khởi động lại: log ghi nối theo origin, bản chụp đồng bộ ở lần dùng đầu, storage event sang tab khác, hạn mức 5 MiB. sessionStorage theo tab, chỉ trong RAM.
- `download.fer`: 5 trạng thái, file tạm `.ferdownload`, tiếp tục bằng Range/If-Range, tên theo Content-Disposition, tránh trùng tên, tiến độ, trang `fer://tai-xuong`.
- `profile.fer`: `--profile=<tên>`, ẩn danh không ghi đĩa, mở và đóng 2 pha.
- Quyền theo origin, lưu file, xem và sửa ở `fer://cai-dat`.
- Mở lại cùng trang lần hai trúng HTTP cache, không có request mạng, kể cả sau khi khởi động lại.

Giả định đợt 1–3 đã xong (REWRITE.md:78-126, :425-519): mỗi document một renderer process; `host.fer` chạy vòng lặp host (thay `sh_app_main` main.fer:4745); `ipc.fer` mã hóa frame `[len u32][kind u16][tab_id u16][seq u32][payload]` (REWRITE.md:103); `ipcwin.fer` mở pipe; đã có message 1–10 và 101–116. Host gán cho mỗi renderer một số `rid` tăng dần, không dùng lại, và nhớ `nav_url` đang chờ của renderer đó. Nếu đợt 1 chưa có `rid` thì thêm ở 4.8.

Ngoài phạm vi (mỗi chỗ có `ponytail:` trong task):
- Không có hộp hỏi quyền. Mặc định là "hỏi" nhưng không có UI hỏi, nên thực tế là từ chối.
- netsvc không revalidate (304), không cache redirect, không làm CORS/ORB (renderer vẫn tự kiểm như hiện nay).
- Không Public Suffix List. Không phân vùng cookie bên thứ ba.
- Một profile chỉ một process (file khóa). Không đồng bộ giữa hai process.
- Không Service Worker, IndexedDB, Cache API.
- Response trang và tài nguyên vẫn đệm đủ trong worker rồi mới gửi. Chỉ download là stream xuống đĩa.

### Hiện trạng code liên quan

| Chỗ | file:dòng đã mở | Đang làm gì |
|---|---|---|
| `CookieJar` | net.fer:507-529 | 7 cột song song: name, value, domain, path, host_only, secure, expires. Không có cột http_only. |
| `net_jar_store` | net.fer:584-674 | Tách thuộc tính :602-633 (domain :612-622, path :623-625, secure :626-627, max-age :628-629, expires :630-631). Bỏ qua `HttpOnly`. Domain chỉ kiểm `net_domain_matches`. Tìm trùng :643-652, xóa :653-658, sửa :660-666, thêm :667-673. |
| `net_client_jar_store` | net.fer:676-684 | Ghi jar qua `&mut HttpClient` để tránh ghi lồng (ghi chú :676-680). Người gọi duy nhất: `web_net_jar_store` webhost.fer:876-879. |
| `net_jar_copy` | net.fer:689-703, main.fer:1872 | Shell chép jar sang client mới mỗi lần điều hướng. |
| `net_jar_header` | net.fer:705-727 | Dựng header Cookie. Trả cả cookie HttpOnly. Gọi ở net.fer:1551 và webdom.fer:2486. |
| document.cookie | webdom.fer:2483-2491, :2844-2854 | Getter code 69 đọc thẳng `vm.host.client.jar` và tăng `vm.host.tr_cookie_gets` (:2487). Setter ghi `tr_log` :2850 rồi gọi `web_net_jar_store` :2851. |
| `HttpCache` | net.fer:824-850 | Cột url, status, etag, last_modified, content_type, expires_at, body_off, body_len và một arena `bodies`. |
| Hàm cache | net.fer:853, :866-896, :898-938, :940-963 | `net_cache_find`; `net_freshness` (không có header gì thì tươi 60 s, :890-895); `net_cache_store` (chỉ 200, bỏ JS >32 KiB :904, byte cũ bị bỏ rơi :929-932); `net_cache_response` (chỉ dựng lại content-type và etag). Cả bốn là `fn` riêng. |
| `HttpResponse` | net.fer:73-88 | status, header_names (chữ thường), header_values, body, final_url, redirects, from_cache, alpn, error, h2_retry. |
| `HttpClient` | net.fer:965-1029 | jar, cache, use_cache :975, req_* (method, body là `String`, hnames, hvalues, referer, origin, dest, mode, no_cookies, mixed_guard), profile_dir, h2 pool 4 ô + channel :1010-1011, pf_keys/pf_slots. |
| `net_client_new` | net.fer:1031-1085 | Channel có chú thích kiểu :1036-1038, literal :1040, `use_cache: 1` :1050, đọc env `FERBROWSER_PROFILE` :1078-1083 (`net_env` :1156 chỉ chạy trên Linux). `net_client_blank` :1109 có literal thứ hai (:1128). |
| `net_build_headers` | net.fer:1475-1580 | Luôn đẩy `Accept-Encoding: gzip` :1504-1505; Cookie :1550-1554; header của người gọi :1566-1580, tin người gọi. |
| Đọc h1 | net.fer:1321-1360, :1362; gọi ở :2097, :2245 | `net_read_all_plain`/`_tls` đọc khối 16384 vào RAM tới hết. `NET_MAX_BODY` 32 MiB :70. `net_response_complete` :431 quét lại từ đầu mỗi lần. Kết nối h1 không vào pool. |
| h2 | http2.fer:100-114, :128-143, :948-960, :1014-1022, :1084-1087; net.fer:1742-1761 | `H2Response`, `H2Exchange`; nhận HEADERS rồi `h2_apply_headers` :955-956; body quá lớn thì `h2_send_rst(..., H2_ERR_CANCEL)`; `h2_request` có một người gọi ở net.fer:1755. |
| `net_fetch_url` | net.fer:2816-2973 | scheme :2825-2831; tra cache :2833-2852; prefetch :2853-2864; thử lại :2867-2880; Set-Cookie :2885-2893; 304 :2894-2903; redirect :2904-2938; gzip :2939-2961 (thử lại :2948); lưu cache :2963-2964. |
| `net_request` | net.fer:2975-2995 | Đặt req_method/body/headers lên client, gọi `net_fetch_url`, lưu hồ sơ nếu `profile_dir` khác rỗng. |
| Prefetch | net.fer:2311-2340, :2556-2580, :2732 | Khóa `dest|mode|no_cookies|referer|origin|url`; 32 ô `PfSlots`; `net_pf_store` tự dựng khóa từ ngữ cảnh hiện tại. |
| Lưu hồ sơ | net.fer:3064-3384 | Giới hạn :3078-3081 (512 cookie, 128 mục cache, 1 MiB/mục, 8 MiB tổng). `net_field_escape` :3083; base64 :3145/:3175; `net_jar_serialize` :3208 (7 trường, bỏ cookie phiên); `net_jar_deserialize` :3236 (nhận ≥7 trường); `net_cache_serialize` :3265 (giữ mục cũ nhất); `net_client_load_profile` :3337; `net_client_save_profile` :3361 (`create_dir_all` :3365). `net_fetch` :2280 tự lưu hồ sơ sau mỗi lần tải (:2289-2291), `net_request` lưu ở :2989-2991; cả hai chỉ chạy khi `profile_dir` khác rỗng. Worker và renderer đặt rỗng; netsvc tự lưu có debounce (4.5, 4.6). |
| Origin | compat.fer:18-40 | `cmp_origin(url)` trả `scheme://host[:port]` cho http/https, còn lại `"null"`; `cmp_same_origin`. |
| localStorage | webhost.fer:2765-2845, :2847-2945; webdom.fer:1659-1668, :1818-1834 | `web_storage_sync` coi own property của object là nguồn sự thật rồi đồng bộ mảng `ls_*`/`ss_*` (đẩy :2813-2817, xóa :2838-2842). `web_storage_method` 120 getItem, 121 setItem, 122 removeItem, 123 clear, 124 key. Getter 103/104 trả `obj_local_storage`/`obj_session_storage`. Chỉ trong RAM. |
| Thuộc tính global | webhost.fer:1627-1628, :1746-1756 | Accessor 103/104 trên `window_p`; thêm thuộc tính dữ liệu `localStorage`/`sessionStorage` trên global `g` :1750-1753. |
| Tra tên trần | jsbuiltins.fer:262, jsinterp.fer:28-44 | Global env tạo với cờ 2. `js_env_lookup` chỉ dùng `js_has` (có kế thừa) khi cờ có bit 8, nên tên trần chỉ thấy own property của global. |
| Event, lỗi | webdom.fer:913, :977, :1155-1159; webhost.fer:975 | `web_make_event`, `web_dispatch_event`, `web_fire`; `web_throw(vm, name, msg)`. |
| Setter host | webhost.fer:478-490 | `web_host_set_i32` mã 1–49 (ghi chú :478); ghi lồng `vm.host.x = v` không bền (:480-485). |
| Test storage hiện có | webhost.fer:6652-6664 | `web_storage_cookie_geometry_observer`: setItem, gán thuộc tính, removeItem, clear, document.cookie. |
| Quyền | webhost.fer:5193-5198, :1699-1701 | `permissions.query` (code 921) luôn trả `"prompt"`. `geolocation.getCurrentPosition` là no-op (code 902). |
| Lỗi tải trang | loader.fer:587-620; webhost.fer:5865-5884, :6033-6099 | `resp.error` đi thẳng vào `Page.error` (:607) rồi `WebPage.error` (:5876). |
| Gọi mạng của engine | webhost.fer:849-860, :7020, :7029; loader.fer:193, :591 | Mọi lời gọi đi qua `&mut host.client` hoặc `&mut *client` (một cấp). |
| Shell state | main.fer:1719-1792 | `%LOCALAPPDATA%\FerBrowser\state.txt`; `create_dir_all` :1789 rồi `win_file_write_atomic` :1790. |
| Điều hướng shell | main.fer:1824, :1838-1844, :1872, :1880-1881, :1929-1940 | `fer://tai-xuong` chỉ mở panel; tạo client mới và chép jar mỗi lần. |
| Download UI | main.fer:181-188, :3672, :3858-3882, :4801-4806 | Cột `dl_*`, `sh_dl_add`, `sh_dl_activate`. Chỉ có dữ liệu mẫu. |
| Menu | main.fer:2590-2592, :2649-2675, :4075-4109 | Code 1 (cửa sổ ẩn danh) và 9 (cài đặt) đang tắt. |
| CLI, thoát | main.fer:4777-4816, :5007, :5165-5171 | `--persist` :4792, `--dump=` :4794, `--bg` :4796; `persist_on` :4813. Thread app tạo bằng `std::thread::spawn` :5007. Chờ lưu tối đa 300 × 10 ms. |
| win32 file | win32.fer:1506-1513, :1553, :1569-1577, :1580-1617, :1621-1664 | `win_k32_fn`, `win_env_w`, `win_mkdir`, `win_file_read` (≤16 MiB), `win_file_write_atomic` (tmp, FlushFileBuffers, MoveFileExW thay thế). |
| Trang nội bộ | pages.fer:39-67, :378-413; pages/history.html:34-36 | `pg_fill` bỏ token lạ; menu trái có `@on1@`, `@on2@`, link Tải xuống chưa có token. |
| Kịch bản chạy nền | shell-windows/scripts/drive-bg.ps1 | Tham số dòng 4 (`-Work -Exe -Url -Steps -Boot`); bước click/char/key/wait/dump; `finally { $p.Kill() }`. |

#### Lỗi và thiếu sẵn có (đợt 4 sửa)

1. Hồ sơ không bao giờ được lưu trên Windows. `net_env` (net.fer:1156) chỉ chạy trên Linux nên hook :1078-1083 không chạy. `net_client_save_profile` gọi `std::fs::create_dir_all` (:3365), hàm này trả Err trên Windows nên trả 0 ngay. → 4.2, 4.5.
2. Không có HttpOnly. Script đọc được cookie HttpOnly qua webdom.fer:2486 và ghi đè được. → 4.3.
3. Cache chỉ dựng lại content-type và etag (net.fer:940-963), nên CORS hỏng khi trúng cache. Byte cũ bị bỏ rơi trong arena (:929-932). → 4.6.
4. `NET_MAX_BODY` 32 MiB (:70) và `net_response_complete` (:431) quét lại từ đầu sau mỗi lần đọc. Không tải được file lớn. → 4.10, 4.11.
5. `Domain=com` được nhận (chỉ kiểm `net_domain_matches`, :612-622). → 4.3.
6. `net_cache_serialize` (:3265) giữ mục cũ nhất khi vượt giới hạn và ghi cả mục hết hạn. → 4.6.
7. Lọc header cấm chỉ có trong renderer (webhost.fer:4230-4251). net.fer:1566-1580 tin người gọi. Khi request đến từ IPC thì browser phải tự lọc. → 4.5.
8. `vm.host.tr_cookie_gets += 1` (webdom.fer:2487) là ghi lồng 2 cấp, theo webhost.fer:480-485 có thể mất. → 4.9.
9. localStorage chỉ trong RAM renderer. → 4.13, 4.14.
10. `permissions.query` luôn trả `"prompt"`; `getCurrentPosition` không làm gì. → 4.15.
11. Download chỉ có dữ liệu mẫu; `fer://tai-xuong` chỉ mở panel; menu 1 và 9 tắt. → 4.11, 4.12, 4.2.
12. `net_field_escape` và base64 dựng chuỗi bằng `byt_substr` từng ký tự, chậm với cache vài MiB. → 4.6.
13. Luôn gửi `Accept-Encoding: gzip` (:1504-1505). Download có thể nhận body nén, Range lệch byte. → 4.11.
14. `fer://xoa-lich-su` (main.fer:1845-1853) chạy khi bất kỳ trang nào dẫn tới nó: link có scheme tuyệt đối đi thẳng `sh_navigate` (:2263-2270, :2310-2323). Trang web xóa được lịch sử. Các URL hành động mới của 4.12, 4.15 sẽ gặp đúng lỗi này. → 4.12.

#### Kiểm Ferra std trên Windows (đã chạy thật, Ferra 4.11.0)

| Khả năng | Kết quả | Bằng chứng |
|---|---|---|
| `std::fs::append`, `append_bytes` | Có, nhưng mở file bằng CreateFileA (ANSI). Tên có dấu tiếng Việt hỏng. Không dùng. | elf.rs:219, :12151-12156; SPEC:516 |
| Đổi tên file | Không có trong std. Dùng MoveFileExW qua win32. | SPEC:516 |
| `create_dir_all`, `remove_file` | Trả Err trên Windows (chạy thử trong `%TEMP%`). Dùng CreateDirectoryW, DeleteFileW. | chạy thử |
| Socket không chặn | Có (FIONBIO). Đợt 4 không cần: mỗi worker một thread, đọc chặn. | elf.rs:9857-9860; `ferra/tests/net_nonblocking.fer`; SPEC:565 |
| `std::time` | `unix_now`, `unix_now_millis`, `monotonic_nanos`, `elapsed_millis(start)` chạy trên Windows từ 4.11. Ngủ: `std::thread::sleep(ms)`. | SPEC:517 |
| Thread | `std::thread::spawn(f, arg)` một tham số, không closure. | SPEC:538; main.fer:5007 |
| async | `async fn` chạy ngay trên một OS thread mới. Tham số một slot, Send, không tham chiếu. Future bị drop thì thread tách ra, vẫn chạy. Đã chạy 4 tham số; 16 thread rảnh tốn 6,8 MB. | SPEC:551; chạy thử |
| Channel | `channel(cap)`, `unbounded_channel()`, `try_recv`, `select` đúng 2 receiver. Phải chú thích kiểu (mẫu net.fer:1036-1038), viết tên trần `Sender<Vec<u8>>`/`Receiver<i32>` như field net.fer:1010-1011 (viết `std::sync::mpsc::Receiver<..>` thì lỗi "does not take generic arguments"). Truyền `Receiver<Vec<u8>>`, `Sender<Vec<u8>>`, `Receiver<i32>` vào `async fn` 4 tham số chạy được; field channel trong struct gán lại được và `send`/`try_recv` qua tham số `&mut` một cấp chạy được. Gửi vào channel đã drop Receiver thì panic exit 101. 100 MiB qua `channel(16)` khối 64 KiB: 1014 ms. | SPEC:546-557; chạy thử |
| Vec | Mỗi phần tử một slot. `Vec<Vec<u8>>`, `Vec<Sender<..>>`, Vec struct không dùng được. Dùng arena byte và cột song song. | chạy thử; net.fer:2340-2345 |
| Move | Lấy field ra khỏi struct theo giá trị được. Move qua `&mut` không được. Move một phần rồi dùng lại struct không được. Mẫu `let c = take(wp); wp = rebuild(c);` chạy được. | chạy thử |
| Ghi lồng | Gán scalar lồng `a.b.x = v` qua `&mut` không bền. Push/gán phần tử Vec lồng thì bền (Vec là handle heap). Chỉ gán scalar một cấp từ tham số `&mut`; cần sâu hơn thì gọi hàm nhận `&mut` của cấp giữa. | webhost.fer:480-485; net.fer:676-680 |
| Mutex | Chỉ giữ scalar/String. Không chia `HttpClient` qua Mutex được. | chạy thử |
| `use` | Lỗi cú pháp. Viết đường dẫn đủ (`std::sync::mpsc::channel`). | chạy thử |
| Panic | Không unwind. Panic ở thread nào cũng giết cả process (exit 101). | SPEC:538 |
| Chép Vec vào bộ nhớ native | `win_poke_u8` từng byte, khoảng 600 MB/s. | chạy thử; win32.fer:1644-1649 |

### Danh sách task

#### Bố cục chung (đọc trước khi làm task nào)

```
Browser process (một profile)
  window thread (main.fer:5007)
  host thread (host.fer) ── Profile, StorageSvc (storage.fer), Shell (sh.perms: PermStore của perm.fer; bảng download UI)
      │ ns_tx: [kind u16][rid u32][payload]            ▲ ns_rx: 201 / 210 / 212 / 213
      ▼                                                │ (một channel, nhiều Sender: dispatcher và 8 worker)
  ns_main (dispatcher, netsvc.fer) ── master HttpClient: jar gốc + cache gốc, không mở socket
      │   gửi host: 201 (trúng cache, lỗi, hủy), 210, 212
      │ 220 Job, 221 JarDelta   ▲ 222 JobDone           │ 223 DlJob, ctl   ▲ 224, 225
      ▼                         │                       ▼                  │
  8 × ns_worker (một HttpClient + pool h2 riêng)    3 × ns_dl_worker ── ns_dl_writer (mỗi lần tải) ── file
      └─ gửi thẳng host: 213 rồi 201 (response)
  ns_ticker ── 207 mỗi 500 ms vào inbox của dispatcher

Renderer process (mỗi document một process)
  rd_pump thread: ReadFile pipe → kind 60–66 vào net channel; kind khác vào ui channel
  wr_pump thread: out channel → WriteFile pipe (người ghi pipe duy nhất)
  vòng lặp renderer: WebPage; HttpClient chế độ remote (svc_tx = out_tx.clone(), svc_rx = net channel)
```

Quyết định chính:
1. **Dispatcher + worker thay cho "một HttpClient chung"** (REWRITE.md:85, :121, :255). Lý do: `net_fetch_url` chặn tới khi xong response; `HttpClient` chứa channel nên không chuyển qua thread được; Mutex chỉ giữ scalar/String. Phần "chung" nằm ở dispatcher: `master.jar` và `master.cache`. Mỗi worker giữ bản sao jar và nhận delta 221. Dispatcher không bao giờ gọi mạng.
2. **Pool theo worker.** Mỗi worker có pool h2 4 ô của chính nó. Job được giao cho worker rảnh cùng origin trước, nên kết nối h2 được dùng lại.
3. **Bất biến IPC mạng.** Mỗi 160 nhận đúng một 60 (thành công, lỗi, hoặc `"cancelled"`), trừ khi renderer đã chết. Các 61 của một req_id đi liền ngay sau 60 của nó (cả response nằm trong một message 201). Vì vậy renderer chỉ cần một ô ráp response.
4. **Không drop Receiver khi còn Sender** (SPEC:548, :557). Dispatcher, worker, ticker chạy tới khi process thoát. Writer chỉ thoát sau message End.
5. **Không ghi lồng 2 cấp.** `master` (HttpClient), `NsState`, `Profile`, `StorageSvc` là biến cục bộ riêng trong hàm vòng lặp, truyền `&mut` từng cái. `PermStore` là field `sh.perms` của Shell, vì trang `fer://cai-dat` dựng trong `sh_navigate_inner` (main.fer:1824-1831), hàm chỉ có `sh`; gọi `perm_*(&mut sh.perms, …)` là ghi một cấp. Trong engine, mọi hàm mới nhận `&mut HttpClient` hoặc `&mut WebHost` (giống webhost.fer:849-879).
6. **Đọc ghi file trên Windows qua win32.fer** (4.1), không qua `std::fs`.
7. **Worker gửi response thẳng cho host**, không vòng qua dispatcher, để body không bị chép thêm một lần. Worker gửi 222 (cookie mới) cho dispatcher **trước** 213/201. Mọi message sau đó của renderer (162, 160) vào inbox dispatcher sau 222, nên master jar và worker khác đã có cookie trước khi trả lời. Dispatcher chỉ tự gửi 201 khi trúng cache, khi từ chối, khi hủy job đang xếp hàng.
8. **Gọi hàm giữa module.** Trong shell crate, gọi hàm module khác bằng tên trần (SPEC:501: tên trần tra trong cả package). Gọi engine bằng đường dẫn đủ `ferbrowser::<module>::<hàm>`, kiểu cũng vậy (persist.fer:44, main.fer:118). Hàm engine mà shell gọi phải `pub` (SPEC:491).

Hằng số dùng chung:

| Hằng | Giá trị | File |
|---|---|---|
| `NS_WORKERS` | 8 | netsvc.fer |
| `NS_DL_WORKERS` | 3 (cũng là số download chạy cùng lúc) | netsvc.fer |
| `NIP_CHUNK` | 65536 | netipc.fer |
| `NS_TICK_MS` | 500 | netsvc.fer |
| `NS_COOKIE_SAVE_MS` | 1000 | netsvc.fer |
| `NS_CACHE_SAVE_MS` | 60000 | netsvc.fer |
| `NS_CACHE_MAX` | 4194304 (byte body giữ trong RAM) | netsvc.fer |
| `NS_CACHE_TRIM_AT` | 6291456 (arena `bodies` vượt thì dọn) | netsvc.fer |
| `PROFILE_CLOSE_WAIT_MS` | 1500 | profile.fer |
| `ST_QUOTA` | 5242880 | storage.fer, webhost.fer |
| `DL_KEEP` | 100 mục trong downloads.txt | download.fer |

#### 4.1 win32: file, thư mục, khóa, đường dẫn exe, mở process

- **Phụ thuộc:** không.
- **Ước lượng:** 5 giờ.
- **File:** `shell-windows/src/win32.fer`; `main.fer` (cờ `--selftest=files` trong vòng CLI :4782-4811; sau đợt 1 là `host.fer`, chưa kiểm).
- **Thiết kế:** Ferra std không đủ (bảng trên). win32.fer đã có mẫu gọi kernel32 bằng tay: `win_k32_fn` :1506-1513, `win_mkdir` :1569-1577, `win_file_read` :1580-1617, `win_file_write_atomic` :1621-1664. Thêm các hàm `pub`:

  | Hàm | Cách làm |
  |---|---|
  | `win_dll_fn(api: &WinApi, dll: &str, name: &str) -> i64` | Giống `win_k32_fn` nhưng tên DLL là tham số. `win_k32_fn` gọi lại nó với `"kernel32.dll"`. |
  | `win_file_open(api: &WinApi, path: &str, mode: i32) -> i64` | `api.create_file` (CreateFileW), attr 128. mode 0 đọc: 2147483648 (GENERIC_READ), share 3, OPEN_EXISTING 3. mode 1 ghi nối: 4 (FILE_APPEND_DATA), share 1, OPEN_ALWAYS 4. mode 2 ghi đè: 1073741824, share 1, CREATE_ALWAYS 2. mode 3 tạo mới: 1073741824, share 1, CREATE_NEW 1 (đã có file thì lỗi). Trả −1 khi handle là 0 hoặc −1. |
  | `win_file_write(api, h: i64, data: &Vec<u8>, from: i32, n: i32) -> bool` | Chép `data[from..from+n]` vào `win_words_new` bằng `win_poke_u8` như :1644-1649, rồi `win_call5(api.write_file, h, base, n, wr, 0)`, kiểm `win_peek_u32(wr) == n`. |
  | `win_file_write_str(api, h, s: &str) -> bool` | Như trên với chuỗi. |
  | `win_file_close(api, h)` | `win_call1(api.close_handle, h)`. |
  | `win_file_size(api, path) -> i64` | `GetFileAttributesExW(path, 0, buf)`, buf 36 byte: nFileSizeHigh ở offset 28, nFileSizeLow ở 32. Lỗi thì −1. |
  | `win_file_exists(api, path) -> bool` | `win_file_size >= 0` (thư mục cũng trả true). |
  | `win_file_move(api, from, to, replace: bool) -> bool` | `win_call3(api.move_file, a, b, if replace {1} else {0})` (api.move_file là MoveFileExW, xem :1660). |
  | `win_file_delete(api, path) -> bool` | `DeleteFileW`. |
  | `win_mkdir_all(api, path) -> bool` | Gọi `win_mkdir` cho từng tiền tố cắt ở `\`, cuối cùng trả `win_file_exists(path)`. |
  | `win_lock_file(api, path) -> i64` | CreateFileW 3221225472 (READ\|WRITE), share 0, OPEN_ALWAYS 4. −1 nghĩa là process khác đang giữ. Process chết thì Windows tự đóng handle, khóa tự nhả. |
  | `win_exe_path(api) -> String` | `GetModuleFileNameW(0, buf, 32768)` rồi `win_utf16_to_string` (:1516). Đã có `win_exe_dir` (:478) nhưng dùng `GetModuleFileNameA` (ANSI), hỏng khi đường dẫn có dấu; không dùng lại. |
  | `win_shell_open(api, file, params) -> bool` | `win_dll_fn(api, "shell32.dll", "ShellExecuteW")`, gọi `(0, "open", file, params, 0, 1)`, thành công khi kết quả > 32. |
  | `win_bootstrap_opt(log: bool) -> WinApi` | Thân hiện tại của `win_bootstrap` (:998), mỗi `println!` (:1000, :1006, :1013, :1023, :1076, :1088, :1101, :1360) bọc `if log`. `win_bootstrap()` gọi lại với `true`. `WinApi` nhiều slot nên không qua thread được: mỗi thread cần gọi win32 (dispatcher, writer download, pump) tự gọi `win_bootstrap_opt(false)`. |

  `ponytail:` chép từng byte bằng poke (khoảng 600 MB/s). Đủ cho 100 MB. Nâng cấp: builtin trong elf.rs trả địa chỉ buffer của Vec để WriteFile ghi thẳng.
- **Các bước:**
  1. `win_dll_fn`, sửa `win_k32_fn` gọi lại nó.
  2. `win_file_open`, `win_file_write`, `win_file_write_str`, `win_file_close`.
  3. `win_file_size`, `win_file_exists`, `win_file_move`, `win_file_delete`, `win_mkdir_all`.
  4. `win_lock_file`, `win_exe_path`, `win_shell_open`, `win_bootstrap_opt`.
  5. `--selftest=files`: trong `%TEMP%\FerBrowser thử\Hồ sơ đặc biệt\` (lấy `%TEMP%` bằng `win_env_w`): tạo thư mục; ghi nối 3 dòng qua 3 lần mở; kiểm size; đọc lại bằng `win_file_read`; tạo mới lần hai phải lỗi; move không thay thế sang tên đã có phải lỗi; move sang tên mới được; khóa lần hai trả −1; xóa file. In `selftest files ok` rồi thoát 0; lỗi thì in `selftest files FAIL <bước>` và thoát 1.
- **Tham chiếu:** mẫu trong win32.fer:1580-1664. Không có trong browser-refs.
- **Test:** `bash shell-windows/build.sh` (in `built target/ferbrowser.exe`) rồi `shell-windows/target/ferbrowser.exe --selftest=files`.
- **Xong khi:** selftest in `ok` trên đường dẫn có dấu và dấu cách; build sạch.
- **Rủi ro:** offset `WIN32_FILE_ATTRIBUTE_DATA` sai (4 + 3×8 = 28 là nFileSizeHigh). Selftest bắt được ngay.

#### 4.2 profile.fer: thư mục hồ sơ, khóa, CLI, ẩn danh, đóng 2 pha

- **Phụ thuộc:** 4.1.
- **Ước lượng:** 8 giờ.
- **File:** `shell-windows/src/profile.fer`. REWRITE.md:367 và :510-514 cho đợt 1 tạo file này với `Default\`, nạp jar và merge `CookiesChanged` có debounce. Đợt 4 viết lại: bỏ phần jar của đợt 1 (netsvc giữ jar, 4.5) và dời thư mục sang `Profiles\<tên>`. Nếu đợt 1 chưa tạo thì tạo mới và thêm `mod profile;` cạnh các mod ở main.fer:29-35. `main.fer` (CLI :4777-4816, state :1719-1792, tiêu đề `sh_update_window_title` :3183-3215, menu :2590-2675, :4075-4109, phím :4202); sau đợt 1 là `host.fer` (chưa kiểm).
- **Thiết kế:**
  - `pub struct Profile { name: String, dir: String, ephemeral: i32, lock: i64, note: String, download_dir: String }`. 4.5 thêm `ns_tx: Sender<Vec<u8>>`, `ns_rx: Receiver<Vec<u8>>`. `StorageSvc` và `PermStore` **không** nằm trong `Profile`: `StorageSvc` là biến cục bộ riêng của hàm vòng lặp host, `PermStore` là `sh.perms` (quyết định 5).
  - Đường dẫn: `%LOCALAPPDATA%\FerBrowser\Profiles\<tên>\` (REWRITE.md:298). File trong đó: `lock`, `state.txt`, `cookies.txt`, `cache.txt`, `downloads.txt`, `permissions.txt`, `storage\*.log`.
  - `pub fn profile_name_valid(name: &str) -> bool`: 1–32 ký tự `[A-Za-z0-9_-]`.
  - `pub fn profile_root(api: &WinApi) -> String`: `win_env_w(api, "LOCALAPPDATA")` + `\FerBrowser\Profiles`.
  - `pub fn profile_open(api: &WinApi, name: &str, incognito: bool, download_dir: &str) -> Profile`:
    1. `incognito` → `ephemeral = 1`, `dir = ""`, `note = "Ẩn danh"`.
    2. Ngược lại `dir = root\name`; `win_mkdir_all` lỗi → ephemeral, note `"Không tạo được thư mục hồ sơ"`.
    3. `lock = win_lock_file(dir\lock)`; −1 → ephemeral, note `"Hồ sơ đang mở ở cửa sổ khác, phiên này không lưu"`.
    4. `name == "Default"` và chưa có `dir\state.txt` → `profile_migrate`.
    5. 4.5 thêm: khởi động netsvc. Thứ tự mở: khóa → state.txt (host gọi `sh_state_load` với `dir`) → netsvc → storage → quyền. Storage và quyền không nằm trong `Profile`, nên host gọi ngay sau `profile_open`: `let mut storage = storage_new(api, &p.dir, p.ephemeral);` (4.13) và `sh.perms = perm_open(api, &p);` (4.15).
  - `pub fn profile_close_phase1(api, p: &mut Profile, storage: &mut StorageSvc) -> bool` (host gọi `sh_perm_save(&mut sh)` của 4.15 ngay trước, rồi gọi hàm này với `&mut storage`; không truyền `&mut sh.perms` cùng `&sh.api` vì chưa có tiền lệ mượn hai field của `sh` trong một lời gọi): `storage_shutdown`, gửi 206 cho netsvc, chờ 212 tối đa `PROFILE_CLOSE_WAIT_MS` (vòng `try_recv` + `std::thread::sleep(10)`, bỏ qua message khác). Hết giờ thì log `ferbrowser: ns close timeout` và trả false. Host lưu `state.txt` sau pha 1.
  - `pub fn profile_close_phase2(api, p: &mut Profile)`: đóng handle khóa. Không drop channel; `Profile` sống tới khi process thoát.
  - `fn profile_migrate(api, dir)`: nếu có `%LOCALAPPDATA%\FerBrowser\Default\{state,cookies,session}.txt` (bố cục REWRITE.md:512, nếu đợt 1–3 đã tạo; chưa kiểm) thì chép sang; không thì chép `%LOCALAPPDATA%\FerBrowser\state.txt` (main.fer:1732). Chép = `win_file_read` + `win_file_write_atomic`. Không xóa file cũ.
  - Ephemeral không ghi file nào trong hồ sơ. File tải về vẫn ghi vào thư mục tải xuống.
  - CLI (vòng main.fer:4782-4811): `--profile=<tên>` (tên sai → in lỗi, thoát 2), `--incognito`, `--download-dir=<đường dẫn>` (mặc định `win_env_w("USERPROFILE")` + `\Downloads`). Giữ nghĩa cũ của :4813: `--bg`/`--dump=` mà không có `--persist` thì hồ sơ ephemeral. `persist_on = ephemeral == 0`. `sh_state_load`/`sh_state_save` nhận thư mục hồ sơ thay cho `FerBrowser\` (:1732, :1788-1790); `create_dir_all` :1789 thay bằng `win_mkdir_all`.
  - Cửa sổ ẩn danh mới: menu code 1, nhãn `"Cửa sổ ẩn danh mới"`, Ctrl+Shift+N (vk 78) trong `sh_on_key` :4202 → `win_shell_open(api, &win_exe_path(api), "--incognito")`. Bật code 1 trong `sh_menu_enabled` :2590-2592. Mỗi cửa sổ ẩn danh là một process riêng, không đụng file khóa.
  - Tiêu đề (`sh_update_window_title` :3183-3215): thêm `" (Ẩn danh)"` khi incognito; thêm `" (không lưu)"` khi ephemeral vì khóa hoặc lỗi thư mục.
- **Các bước:**
  1. `profile.fer`: struct, `profile_name_valid`, `profile_root`, `profile_open` bước 1–4, `profile_close_phase1/2` (lúc này chỉ có phần khóa), `profile_migrate`.
  2. Nối CLI và `persist_on`; `sh_state_load`/`sh_state_save` theo `p.dir`.
  3. Menu code 1, phím, tiêu đề.
  4. Thứ tự thoát: pha 1 → lưu state → pha 2. Giữ vòng chờ 3 s ở main.fer:5167-5171.
- **Tham chiếu:** `LB:Profile.cpp:18-21` (đường dẫn hồ sơ), :23 (tạo thư mục), :127 (hồ sơ tạm tên ngẫu nhiên); `LB:Application.cpp:550` (`--profile`); `SV:resource_thread.rs:204-205` (hai bộ trạng thái HTTP public/private).
- **Test:** `#[test] profile_name_valid_cases` trong profile.fer: `"Default"`, `"gate4"` đúng; `"a b"`, `""`, `"..\x"`, chuỗi 33 ký tự sai. Tay: mở 2 process cùng `--profile=gate4 --persist`, process thứ hai có `(không lưu)` trên tiêu đề.
- **Xong khi:** `--profile=gate4 --persist` tạo `Profiles\gate4\state.txt` khi thoát; lần mở thứ hai đọc lại; `--incognito` không tạo file nào; Ctrl+Shift+N mở process ẩn danh.
- **Rủi ro:** đợt 1 đổi luồng thoát (host.fer thay `sh_app_main`). Pha 1/2 gắn vào chỗ host lưu state, chưa kiểm.

#### 4.3 CookieJar: HttpOnly, nguồn script, Domain không dấu chấm, delta

- **Phụ thuộc:** không.
- **Ước lượng:** 6 giờ.
- **File:** `src/net.fer`.
- **Thiết kế:**
  - Thêm cột `http_only: Vec<i32>` vào `CookieJar` (:507-515) và `net_jar_new` (:517-529).
  - `pub fn net_jar_store_from(jar: &mut CookieJar, url: &Url, header: &str, from_script: i32)` chứa thân hiện tại của `net_jar_store`. `net_jar_store(jar, url, header)` gọi nó với 0.
    - Trong vòng thuộc tính, cạnh `secure` (:626-627): `else if aname == "httponly" { http_only = 1; }`.
    - Nhánh domain (:612-622), sau khi bỏ dấu chấm đầu: `if css_find(&d, ".", 0) < 0 && d != url.host { return; }`. Nhận `Domain=localhost` khi host là localhost, từ chối `Domain=com`. `ponytail:` không có Public Suffix List, `Domain=co.uk` vẫn qua. Nâng cấp: nhúng danh sách PSL rút gọn.
    - Sau khi tìm `idx` (:643-652), trước nhánh xóa (:653): `if from_script == 1 && (http_only == 1 || (idx >= 0 && jar.http_only[idx] == 1)) { return; }` (RFC 6265 §5.3 bước 10–11).
    - Nhánh sửa (:660-666) thêm `jar.http_only[idx] = http_only;`. Nhánh thêm (:667-673) thêm `jar.http_only.push(http_only);`.
  - `net_jar_copy` (:689-703) chép thêm `http_only`.
  - `pub fn net_jar_header_opt(jar: &CookieJar, url: &Url, for_script: i32) -> String`: thân của :705-727, điều kiện thêm `&& (for_script == 0 || jar.http_only[i] == 0)`. `net_jar_header` gọi nó với 0.
  - `net_client_jar_store` (:681-684) đổi sang `net_jar_store_from(&mut client.jar, url, header, 1)` vì người gọi duy nhất là setter document.cookie.
  - `pub fn net_jar_apply_lines(jar: &mut CookieJar, urls: &Vec<String>, lines: &Vec<String>, from_script: i32)`: với mỗi i, `url_parse(&urls[i])`, hợp lệ thì `net_jar_store_from`. `pub fn net_client_jar_apply(client: &mut HttpClient, urls, lines, from_script)` gọi nó với `&mut client.jar`. Worker dùng hàm này để áp delta 221.
  - Ghi lại Set-Cookie cho netsvc: thêm vào `HttpClient` các field `sc_log: i32`, `sc_urls: Vec<String>`, `sc_lines: Vec<String>` (thêm vào cả hai literal :1040 và :1128, `sc_log: 0`). Trong vòng Set-Cookie (:2885-2893), sau `net_jar_store`: `if client.sc_log == 1 { client.sc_urls.push(url_to_string(&url)); client.sc_lines.push(set_cookies[ci].clone()); }`.
  - Serialize (:3208-3233) ghi thêm trường thứ 8 `http_only`. Deserialize (:3236) đã nhận `f.len() >= 7`; thêm `jar.http_only.push(if f.len() >= 8 { net_parse_int(&f[7].clone()) } else { 0 });`.
- **Các bước:** cột + `net_jar_new` → `net_jar_store_from` → header_opt → copy → apply_lines → sc_log → serialize → test.
- **Tham chiếu:** `LB:WebContentClient.ipc:204-205` (`did_request_cookie(..., Source)`, `did_set_cookie(..., Source)`: nguồn HTTP hay non-HTTP); `LB:Document.cpp:4680-4689` (document.cookie gọi với `Source::NonHttp`).
- **Test** (trong khối test net.fer, cạnh :3437 `net_jar_copy_keeps_cookies`):
  - `net_jar_httponly_hidden_from_script`: lưu `a=1; HttpOnly` và `b=2`; `net_jar_header_opt(..,1)` == `"b=2"`, `net_jar_header` chứa cả hai.
  - `net_jar_script_cannot_set_httponly`: `from_script 1` với `c=3; HttpOnly` không vào jar.
  - `net_jar_script_cannot_overwrite_httponly`: HTTP đặt `a=1; HttpOnly`, script đặt `a=2` → header vẫn `a=1`.
  - `net_jar_rejects_dotless_domain`: host `example.com` với `Domain=com` bị bỏ; host `localhost` với `Domain=localhost` được nhận.
  - `net_jar_serialize_httponly_roundtrip`: serialize rồi deserialize giữ cờ; một dòng cũ 7 trường nạp được với `http_only = 0`.
  - `net_jar_apply_lines_replays`: 2 dòng áp vào jar trống cho header đúng.
- **Xong khi:** `ferra test` ở gốc ferbrowser qua, gồm các test cũ :3400-3557.
- **Rủi ro:** thấp. Có code ngoài net.fer dựng `CookieJar` bằng literal thì phải thêm cột (grep `CookieJar {` trước khi sửa).

#### 4.4 netipc.fer: mã hóa message mạng, storage, quyền

- **Phụ thuộc:** không.
- **Ước lượng:** 6 giờ.
- **File:** mới `src/netipc.fer`; `src/lib.fer` thêm `mod netipc;` ngay sau `mod net;` (lib.fer:101). Đặt trong engine vì `net_fetch_url` chế độ remote (4.7) và bộ đọc stream (4.10) phải mã hóa/giải mã; engine không phụ thuộc `shell-windows` được. `ipc.fer` của đợt 1 chỉ lo khung frame (REWRITE.md:113).
- **Thiết kế:**

  Kiểu cơ bản (little-endian):

  | Kiểu | Mã hóa |
  |---|---|
  | u8, u16, u32 | 1, 2, 4 byte LE. u32 đọc ra `i64`. |
  | i64 | lo u32 = phần dư không âm của v theo 2^32, rồi hi u32. Đọc: hi ≥ 2^31 thì trừ 2^32. |
  | str | u32 số byte + byte UTF-8. |
  | bytes | u32 số byte + byte thô. |
  | strs | u32 số phần tử + từng str. |

  Phong bì:

  | Đường | Phong bì |
  |---|---|
  | Pipe browser ↔ renderer | `[len u32][kind u16][tab_id u16][seq u32][payload]` (REWRITE.md:103). |
  | Trong renderer (engine ↔ wr_pump, rd_pump → engine) | `[kind u16][payload]`. wr_pump thêm phần đầu frame. |
  | Host ↔ netsvc | `[kind u16][rid u32][payload]`. rid 0 = host; 4294967295 = mọi renderer. |
  | Dispatcher → worker | `[kind u16][payload]`. |
  | Worker, ticker, writer → dispatcher | Cùng phong bì host ↔ netsvc: `[kind u16][rid u32][payload]` với rid 0 (chung một inbox). |
  | Transport → writer download | `[kind u8][payload]`. |

  Browser gửi renderer (mới):

  | kind | Tên | Payload theo thứ tự |
  |---|---|---|
  | 60 | `NetHead` | req_id u32, status u16, final_url str, redirects u16, from_cache u8, alpn str, error str, hnames strs, hvalues strs, body_len u32 |
  | 61 | `NetChunk` | req_id u32, data bytes (≤ 65536) |
  | 62 | `CookieReply` | req_id u32, gen u32, value str |
  | 63 | `CookieGen` | gen u32 |
  | 64 | `StorageSnapshot` | req_id u32 (0 = đặt lại, không ai hỏi), area u8 (0 local, 1 session), origin str, usage u32, keys strs, vals strs |
  | 65 | `StorageEvent` | area u8, origin str, flags u8 (bit0 key null, bit1 old null, bit2 new null), key str, old str, new str, url str |
  | 66 | `PermReply` | req_id u32, state u8 (0 hỏi, 1 cho phép, 2 chặn) |

  Renderer gửi browser (mới hoặc đổi):

  | kind | Tên | Payload theo thứ tự |
  |---|---|---|
  | 160 | `NetRequest` | req_id u32, flags u8 (bit0 no_cookies, bit1 mixed_guard, bit2 no_cache, bit3 prefetch, bit4 nav), method str, url str, referrer str, origin str, dest str, mode str, hnames strs, hvalues strs, body str |
  | 161 | `NetCancel` | req_id u32 (0 = mọi request của renderer này) |
  | 162 | `CookieGet` | req_id u32, url str |
  | 113 | `CookiesChanged` (đổi payload) | url str, line str (một chuỗi gán document.cookie) |
  | 163 | `StorageOpen` | req_id u32, area u8, origin str |
  | 164 | `StorageSet` | area u8, origin str, key str, value str, url str |
  | 165 | `StorageRemove` | area u8, origin str, key str, url str |
  | 166 | `StorageClear` | area u8, origin str, url str |
  | 167 | `PermQuery` | req_id u32, origin str, name str |

  Bỏ `2 CookieSnapshot` (REWRITE.md:440). `1 Init` gửi `profile_dir = ""` (renderer không đọc file hồ sơ). `105 DownloadRequested` giữ nguyên.

  Host ↔ netsvc:

  | kind | Hướng | Payload |
  |---|---|---|
  | 160, 161, 162, 113 | host → netsvc | nguyên payload từ renderer, rid = renderer gửi |
  | 202 `DlStart` | host → netsvc | url str, referrer str, suggested str |
  | 203 `DlCtl` | host → netsvc | dl_id u32, op u8 (1 hủy, 2 dừng, 3 tiếp/thử lại, 4 xóa khỏi danh sách) |
  | 206 `Shutdown` | host → netsvc | trống |
  | 207 `Tick` | ticker → netsvc | trống |
  | 201 `Frames` | netsvc → host | n u16, rồi n lần {kind u16, len u32, payload}. Host ghi mỗi mục thành một frame pipe tới rid (hoặc mọi renderer). |
  | 210 `DlList` | netsvc → host | count u16; mỗi mục: dl_id u32, state u8, paused u8, received i64, total i64 (−1 chưa biết), speed i64 (byte/s), name str, path str, note str, url str |
  | 212 `Closed` | netsvc → host | trống |
  | 213 `DocOrigin` | netsvc → host | req_url str, final_url str |

  Dispatcher ↔ worker:

  | kind | Hướng | Payload |
  |---|---|---|
  | 220 `Job` | → page worker | job_id u32, rid u32, rồi nguyên payload 160 |
  | 221 `JarDelta` | → mọi worker | from_script u8, urls strs, lines strs |
  | 222 `JobDone` | page worker → | job_id u32, worker u8, sc_urls strs, sc_lines strs, cacheable u8, nframes u16, frames (các mục {kind u16, len u32, payload} y như thân 201; chỉ có khi cacheable = 1, ngược lại nframes = 0) |
  | 223 `DlJob` | → dl worker | dl_id u32, offset i64, url str, referrer str, etag str, lm str, temp str, path str, dir str, suggested str, run u32 |
  | 224 `DlEvent` | dl worker, writer → | dl_id u32, ev u8 (1 tiến độ, 2 đã đặt tên, 3 kết thúc), received i64, total i64, name str, path str, temp str, etag str, lm str, code u8 (0 xong, 1 hủy, 2 dừng, 3 lỗi), error str |
  | 225 `SetCookies` | dl worker → | worker u8, urls strs, lines strs |

  Transport → writer (kind u8): 1 `Head` {status u16, hnames strs, hvalues strs}; 2 `Data` (phần còn lại là byte thô); 3 `End` {code u8, error str}. Writer nhận thêm 0 `Init` khi tạo (xem 4.11).

  API (`pub fn`, đều không panic):
  - Ghi: `nip_u8(b: &mut Vec<u8>, v: i32)`, `nip_u16`, `nip_u32(b, v: i64)`, `nip_i64`, `nip_str(b, s: &str)`, `nip_bytes(b, src: &Vec<u8>, from: i32, n: i32)`, `nip_strs(b, v: &Vec<String>)`, `nip_put_u16_at(b, at: i32, v: i32)`, `nip_put_u32_at(b, at: i32, v: i64)` (ghi đè chỗ đã chừa, dùng để vá số mục n của 201 và 222).
  - Đọc: `pub struct NipRd { pos: i32, bad: i32 }`; `nip_rd(start: i32) -> NipRd`; `nip_r_u8/u16 -> i32`; `nip_r_u32/i64 -> i64`; `nip_r_str -> String` (chép ra Vec tạm rồi `byt_to_string`, bytes.fer:49); `nip_r_bytes(b, r, out: &mut Vec<u8>) -> i32`; `nip_r_strs(b, r, out: &mut Vec<String>) -> i32`. Mọi hàm đọc kiểm biên; thiếu byte thì đặt `r.bad = 1` và trả 0/"". `nip_kind(b) -> i32` trả −1 nếu ít hơn 2 byte.
  - `pub struct NipReq { req_id: i64, flags: i32, method: String, url: String, referrer: String, origin: String, dest: String, mode: String, hnames: Vec<String>, hvalues: Vec<String>, body: String }`; `nip_req_encode(out: &mut Vec<u8>, q: &NipReq)`; `nip_req_decode(b, r: &mut NipRd) -> NipReq`.
  - `nip_resp_frames(out: &mut Vec<u8>, req_id: i64, resp: &HttpResponse) -> i32`: ghi một mục 60 rồi các mục 61 khối `NIP_CHUNK`, trả số mục. Body rỗng thì chỉ có 60.
  - `nip_head_decode(b, r, resp: &mut HttpResponse) -> i64`: đọc từ sau req_id (người gọi đọc req_id bằng `nip_r_u32` trước), trả body_len. `nip_frames_to_resp(frames: &Vec<u8>, n: i32) -> HttpResponse` (dispatcher dùng để lưu cache).
  - net.fer: đổi `net_blank_response` (:90) thành `pub` (netipc, netsvc, renderer cần dựng response lỗi).
  - `nip_allowed(kind: i32, payload: &Vec<u8>, doc_origin: &str, nav_url: &str) -> bool` (dùng `cmp_origin`, compat.fer:18-29):
    - 160: url phải là http/https. Khi `doc_origin == ""` (chưa commit): chỉ cho bit4 và `url == nav_url`. Sau đó: origin là `""` hoặc bằng `doc_origin`; referrer là `""` hoặc `cmp_origin(referrer) == doc_origin`.
    - 162, 113: `cmp_origin(url) == doc_origin` và `doc_origin != "null"`. 163–167: trường origin bằng `doc_origin` và khác `"null"`.
    - 161 luôn cho. 60–66, 200–226 từ renderer luôn từ chối.
  - Từ chối thì host trả lời thay để renderer không treo: 160 → 60 với error `"blocked"`; 162 → 62 value `""`; 163 → 64 rỗng; 167 → 66 state 2. Log `ferbrowser: ipc reject kind=<k> rid=<r>`.
  - `ponytail:` không kiểm CORS và cờ no_cookies ở browser; renderer bị chiếm vẫn đọc được tài nguyên khác origin không cần CORS. Nâng cấp: netsvc tự làm CORS/ORB như Chromium.
- **Các bước:** ghi/đọc cơ bản → NipReq → frames → allowed → test.
- **Tham chiếu:** `LB:WebContentClient.ipc:200` (chỉ số phiên bản cookie), :204-205 (cookie đồng bộ), :221-225 (storage); `LB:WebContentServer.ipc:198-202` (storage changed/ack/refused/failed/reset), :389-391 (cookie version, cookies_changed).
- **Test** (cuối netipc.fer):
  - `nip_roundtrip_req`: NipReq rỗng và NipReq body 70000 byte qua encode/decode giống hệt.
  - `nip_roundtrip_head_chunks`: response body 150000 byte → 4 mục: 60, rồi 61 dài 65536, 65536, 18928; ráp lại bằng `nip_frames_to_resp` giống hệt, giữ header.
  - `nip_storage_null_flags`: 65 với old null, new có giá trị.
  - `nip_i64_values`: −1, 0, 4294967295, 4294967296, 5000000000.
  - `nip_truncated_no_panic`: cắt bớt từng byte của một 160 hợp lệ, decode không panic và `bad == 1`.
  - `nip_u32_high_bit`: 4294967295 đọc ra đúng.
  - `nip_allowed_rejects_foreign_origin`: 162 với url khác origin bị từ chối; 160 chưa commit chỉ qua khi bit4 và đúng nav_url.
- **Xong khi:** `ferra test` qua.
- **Rủi ro:** thấp.

#### 4.5 netsvc.fer: dispatcher, worker, ticker, cookie chung

- **Phụ thuộc:** 4.1, 4.3, 4.4. Nối vào `profile_open` khi 4.2 xong; selftest không cần 4.2.
- **Ước lượng:** 14 giờ.
- **File:** mới `shell-windows/src/netsvc.fer` (thêm `mod netsvc;` ở main.fer:29-35); `profile.fer` (bước 5 của `profile_open`, gửi 206 ở `profile_close_phase1`); `src/net.fer` (`net_header_allowed` cạnh `net_build_headers` :1475); `src/webhost.fer` (dòng `let lower` :4236 và điều kiện :4237-4246 thay bằng `net_header_allowed`).
- **Thiết kế:**

  Khởi động, trong `profile_open` (nhận thêm `ca_pem: &str`; shell có sẵn `sh.ca_pem`, field main.fer:218, dựng ở :281-295):
  ```
  let (ns_tx, ns_in): (Sender<Vec<u8>>, Receiver<Vec<u8>>) = std::sync::mpsc::unbounded_channel();
  let (ns_out, ns_rx): (Sender<Vec<u8>>, Receiver<Vec<u8>>) = std::sync::mpsc::unbounded_channel();
  ns_tx.send(ns_cfg_encode(&dir, ephemeral, &download_dir, ca_pem));
  let _f = ns_main(ns_in, ns_tx.clone(), ns_out);
  // literal Profile dựng sau cùng, giữ ns_tx và ns_rx
  ```
  cfg = `[0 u16][0 u32][dir str][ephemeral u8][dl_dir str][ca_pem str]`.

  Thread (mọi tham số một slot, SPEC:551):

  | Hàm | Việc |
  |---|---|
  | `pub async fn ns_main(inbox: Receiver<Vec<u8>>, self_tx: Sender<Vec<u8>>, out: Sender<Vec<u8>>) -> i32` | Dispatcher. Giữ `master` (jar gốc, cache gốc). Không gọi mạng. |
  | `async fn ns_worker(jobs: Receiver<Vec<u8>>, ev: Sender<Vec<u8>>, out: Sender<Vec<u8>>) -> i32` | Page worker. `ev` = inbox dispatcher, `out` = ns_rx của host. |
  | `async fn ns_ticker(tx: Sender<Vec<u8>>) -> i32` | `loop { std::thread::sleep(NS_TICK_MS); tx.send([207 u16][0 u32]); }` |

  `ns_main` khởi động:
  1. `let api = win_bootstrap_opt(false);` (4.1).
  2. `inbox.recv()` lấy cfg, giải mã bằng `nip_r_*`.
  3. `let mut master = ferbrowser::net::net_client_new();`
  4. Không ephemeral: `win_file_read(&api, dir + "\cookies.txt")` → `ferbrowser::bytes::byt_to_string` → `ferbrowser::net::net_jar_deserialize(&mut master.jar, &text)`. File thiếu thì bỏ qua.
  5. `let jar_text = ferbrowser::net::net_jar_serialize(&master.jar);` Tám lần, mỗi lần một cặp có tên riêng `w_tx0/w_rx0` … `w_tx7/w_rx7` (Vec không chứa Sender được): tạo `unbounded_channel()`, gửi wcfg `[0 u16][i u8][ca_pem str][jar_text str]`, rồi `let _w0 = ns_worker(w_rx0, self_tx.clone(), out.clone());`.
  6. `let _t = ns_ticker(self_tx.clone());` (4.11 thêm dl worker ở đây).
  7. Dựng literal `NsState` (biến cục bộ).
  8. `loop { match inbox.recv() { Some(m) => { ns_handle(&api, &mut st, &mut master, &m); } None => { return 0; } } }`. Không bao giờ None vì `ns_main` giữ `self_tx` (SPEC:548).

  ```
  struct NsState {
      dir: String, ephemeral: i32, dl_dir: String, ca_pem: String, closed: i32,
      out: Sender<Vec<u8>>,
      w_tx0: Sender<Vec<u8>>, /* … */ w_tx7: Sender<Vec<u8>>,
      w_busy: Vec<i32>, w_origin: Vec<String>,   // 8 phần tử
      next_job: i64,
      q_nav: Vec<u8>, q_nav_pos: i32,            // arena [len u32][job 220]
      q_sub: Vec<u8>, q_sub_pos: i32,
      jar_gen: i64, jar_dirty_at: i64,           // jar_dirty_at 0 = sạch
      cache_dirty: i32, cache_saved_at: i64,     // 4.6
  }                                              // 4.11 thêm phần download
  ```

  Hàm phụ:
  - `ns_send_worker(st: &mut NsState, i: i32, msg: Vec<u8>)`: chuỗi `if i == 0 { st.w_tx0.send(msg) } else if …`.
  - `ns_send_all(st, msg: &Vec<u8>)`: gửi bản sao cho 8 worker (4.11 thêm 3 dl worker).
  - `ns_frame1(st, rid: i64, kind: i32, payload: &Vec<u8>)`: gửi host `[201][rid][1 u16][kind u16][len u32][payload]`.
  - `ns_reply_err(st, rid, req_id: i64, err: &str)`: `net_blank_response()` (pub ở 4.4) đặt `error`, mã bằng `nip_resp_frames`, gửi 201.
  - `ns_pick(st: &NsState, origin: &str) -> i32`: worker rảnh có `w_origin[i] == origin`; không có thì worker rảnh đầu tiên; không có thì −1.
  - `ns_q_push(q: &mut Vec<u8>, job: &Vec<u8>)`; `ns_q_pop(st, nav: bool) -> Vec<u8>` (rỗng = hết; pos chạm cuối thì `truncate(0)` và pos = 0); `ns_q_cancel(st, rid: i64, req: i64) -> Vec<i64>` trả các req_id bị bỏ. `ns_q_cancel` dựng arena mới vào Vec tạm rồi `truncate(0)` và push lại. Trong job 220 đã xếp: rid ở offset 6, req_id ở offset 10.

  `ns_handle(api: &WinApi, st: &mut NsState, m: &mut ferbrowser::net::HttpClient, msg: &Vec<u8>)`. Kind ở offset 0, rid ở offset 2, payload từ offset 6:

  | kind | Xử lý |
  |---|---|
  | 160 | `nip_req_decode` từ `nip_rd(6)`. `bad == 1` → `ns_reply_err(.., "bad request")`. `closed == 1` → `"cancelled"`. (4.6 chèn nhánh trúng cache ở đây.) Dựng job `[220 u16][next_job u32][rid u32][payload 160 nguyên]`, `next_job += 1`. `w = ns_pick(st, &cmp_origin(&q.url))`. Có → `w_busy[w] = 1`, `w_origin[w] = origin`, `ns_send_worker`. Không → `ns_q_push` vào `q_nav` nếu bit4, ngược lại `q_sub`. |
  | 222 | `w_busy[wid] = 0`. Có dòng Set-Cookie: `net_client_jar_apply(&mut *m, &urls, &lines, 0)`; `jar_gen += 1`; `ns_send_all(221{0, urls, lines})`; `ns_frame1(st, 4294967295, 63, [jar_gen])`; `jar_dirty_at == 0` thì đặt = `unix_now_millis()`. (4.6 chèn cacheable.) Rồi `ns_q_pop(nav trước, rồi sub)`; có job thì giao cho `wid` (hàng chỉ khác rỗng khi cả 8 worker bận, nên worker vừa rảnh là đúng chỗ). |
  | 161 | `ns_q_cancel(st, rid, req)` (req 0 = mọi request của rid). Mỗi req bị bỏ nhận `ns_reply_err(.., "cancelled")`. Job đang chạy không bị ngắt; renderer bỏ response của id nó không chờ. |
  | 162 | `ns_frame1(st, rid, 62, [req u32][jar_gen u32][net_jar_header_opt(&m.jar, &url_parse(&url), 1)])`. Vẫn trả lời khi `closed == 1`. |
  | 113 | `net_client_jar_apply(&mut *m, &[url], &[line], 1)`; `jar_gen += 1`; `ns_send_all(221{1, [url], [line]})`; broadcast 63; đánh dấu bẩn. |
  | 207 | Bẩn, `unix_now_millis() - jar_dirty_at >= NS_COOKIE_SAVE_MS`, không ephemeral → `win_file_write_atomic(api, dir + "\cookies.txt", &net_jar_serialize(&m.jar))`. Được thì `jar_dirty_at = 0`. Hỏng thì log `ferbrowser: ns save cookies failed`, giữ bẩn để tick sau thử lại. (4.6: cache; 4.11: download.) |
  | 206 | Lưu ngay, bỏ debounce. `closed = 1`. Gửi host `[212 u16][0 u32]`. Vẫn chạy vòng (quyết định 4). |

  Worker:
  1. `jobs.recv()` lấy wcfg: `wid`, `ca_pem`, `jar_text`.
  2. `let mut c = ferbrowser::net::net_client_new(); c.ca_pem = ca_pem; c.use_cache = 0; c.sc_log = 1; c.profile_dir = String::from("");` rồi `net_jar_deserialize(&mut c.jar, &jar_text)`. `use_cache = 0` làm `net_fetch_url` bỏ cả tra lẫn lưu cache riêng (:2839, :2963); cache là của master. `profile_dir` rỗng để `net_request` (:2989-2991) và `net_fetch` (:2289-2291) không tự lưu hồ sơ.
  3. Vòng `jobs.recv()`:
     - 221 → `net_client_jar_apply(&mut c, &urls, &lines, from_script)`.
     - 220 → `let resp = ns_run_job(&mut c, &q);` rồi gửi **đúng thứ tự** (quyết định 7):
       1. `ev.send(222)`: `[222 u16][0 u32][job_id u32][wid u8][c.sc_urls][c.sc_lines][cacheable u8][n u16][frames]`. Ở 4.5 cacheable = 0, n = 0.
       2. bit4 và `resp.status != 0` → `out.send([213 u16][rid u32][q.url str][resp.final_url str])`.
       3. `out.send(201)`: dựng `[201 u16][rid u32][0 0]`, `nip_resp_frames` nối thẳng vào sau, rồi `nip_put_u16_at(&mut b, 6, n)`.

  `fn ns_run_job(c: &mut ferbrowser::net::HttpClient, q: &NipReq) -> ferbrowser::net::HttpResponse`:
  1. Lọc header: chỉ giữ cặp có `net_header_allowed(&q.hnames[i], &q.hvalues[i])`.
  2. `net_client_set_context(&mut *c, &q.referrer, &q.origin, &q.dest, &q.mode, q.flags & 1, (q.flags >> 1) & 1)` (net.fer:1089-1100).
  3. `c.st_mode = if (q.flags & 16) != 0 { 1 } else { 0 }; c.st_hit = 0;` (field của 4.7/4.10; làm trước 4.10 thì bỏ dòng này).
  4. `c.sc_urls.truncate(0); c.sc_lines.truncate(0);`
  5. `let resp = net_request(&mut *c, &q.method, &url_parse(&q.url), &hn, &hv, &q.body);` (net.fer:2975-2996: tự đặt req_method, body, header rồi dọn).
  6. `c.st_mode = 0; net_client_clear_context(&mut *c);` trả `resp`.

  `pub fn net_header_allowed(name: &str, value: &str) -> bool` (net.fer): sai khi name hoặc value có CR/LF; khi tên chữ thường là một trong `host`, `content-length`, `cookie`, `cookie2`, `connection`, `user-agent`, `referer`, `origin`, `accept-charset`, `accept-encoding`, `date`, `dnt`, `expect`, `keep-alive`, `set-cookie`, `te`, `trailer`, `transfer-encoding`, `upgrade`, `via`, `x-http-method`, `x-http-method-override`, `x-method-override`; hoặc bắt đầu bằng `sec-`, `proxy-`, `access-control-request-`. webhost.fer:4236-4246 (dòng `let lower` và điều kiện) đổi thành `if net_header_allowed(&hnames[i].clone(), &hvalues[i].clone()) {`. Danh sách theo Fetch Standard "forbidden request-header" (không có trong browser-refs).

  `ponytail:` hủy không ngắt job đang chạy; worker chạy hết rồi renderer bỏ kết quả. Nâng cấp: cờ hủy theo job, worker kiểm giữa các lần đọc như `st_ctl` ở 4.10.
  `ponytail:` một origin có thể chiếm cả 8 worker (8 kết nối). Nâng cấp: giới hạn số job cùng origin trong `ns_pick`.
  `ponytail:` hai response đặt cùng một cookie gần như cùng lúc thì master áp theo thứ tự 222 về, không theo thứ tự server gửi.
  `ponytail:` netsvc không làm CORS/ORB; renderer vẫn tự kiểm như hiện nay.
- **Các bước:**
  1. `net_header_allowed` + test, đổi webhost.fer:4236-4246.
  2. `NsState`, hàm phụ, hàng đợi + test shell.
  3. `ns_worker`, `ns_run_job`.
  4. `ns_main`, `ns_ticker`, `ns_handle` (160, 222, 161, 162, 113, 207, 206).
  5. `--selftest=netsvc`.
  6. Nối vào `profile_open` / `profile_close_phase1` khi 4.2 có.
- **Tham chiếu:** `LB:Services/RequestServer/RequestServer.ipc:23` (`start_request`), :28 (`stop_request`); `LB:Services/RequestServer/RequestClient.ipc:13` (`request_started`), :16 (`request_finished`), :17 (`headers_became_available`); `SV:resource_thread.rs:204-217` (`create_http_states`: một bộ public, một bộ private; đọc `cookie_jar.json`).
- **Test:**
  - Gốc ferbrowser, `#[test] net_header_allowed_cases`: `X-Custom: 1` qua; `Cookie`, `Host`, `Sec-Fetch-Mode`, `Proxy-Authorization`, `Access-Control-Request-Method`, `Accept-Encoding`, `Transfer-Encoding` bị chặn; value chứa `\r\n` bị chặn.
  - Shell (`ferra test` trong shell-windows, README.md:31): `ns_q_cancel_rebuild` (3 job của rid 1, 2, 1; hủy rid 1 → còn job rid 2, pop đúng); `ns_pick_same_origin` (NsState dựng bằng channel giả, không gửi gì).
  - `shell-windows/target/ferbrowser.exe --selftest=netsvc http://example.com/`: tự tạo channel như `profile_open`, ephemeral; gửi hai 160 (rid 7, req 1 và 2) và một 162; chờ ns_rx tối đa 10 s; kiểm hai 60 có status 200 đúng req_id, một 62; in `selftest netsvc ok`, thoát 0; lỗi in `selftest netsvc FAIL <bước>`, thoát 1.
- **Xong khi:** selftest in `ok`; test gốc và shell qua; test webhost cũ vẫn qua.
- **Rủi ro:** số thread: 8 worker + 3 dl worker + writer + ticker + dispatcher (đo 16 thread rảnh tốn 6,8 MB). Dispatcher chặn khi ghi file; cookies nhỏ, cache ở 4.6 có ngưỡng 300 ms.

#### 4.6 HTTP cache chung: trúng khi mở lại, cache.txt

- **Phụ thuộc:** 4.5.
- **Ước lượng:** 6 giờ.
- **File:** `src/net.fer`; `shell-windows/src/netsvc.fer`.
- **Thiết kế:**
  - Đổi `fn` thành `pub fn`: `net_cache_find` (:853), `net_freshness` (:866), `net_cache_response` (:940).
  - Thêm cột `hdrs: Vec<String>` vào `HttpCache` (:824-834) và `net_cache_new` (:836-851). Mỗi phần tử là các dòng `name: value\n` của response, bỏ `set-cookie`, `set-cookie2`, `content-encoding`, `transfer-encoding`, `content-length`, `connection`, `keep-alive`. Hàm `net_cache_hdrs_text(resp: &HttpResponse) -> String`. `net_cache_store` push cột này ở nhánh thêm (:912-921) và gán ở nhánh sửa (:922-928).
  - `net_cache_response` (:940-963): `hdrs[idx]` khác rỗng thì tách dòng, dựng lại mọi header (CORS còn nguyên khi trúng cache). Rỗng (mục cũ 7 trường) thì giữ cách cũ: content-type và etag.
  - `pub fn net_cache_put(cache: &mut HttpCache, url: &str, resp: &HttpResponse) -> bool`: cần status 200, body ≤ `NET_PROFILE_MAX_CACHE_BODY` (:3080), `net_freshness(resp) > unix_now()`. Mục cũ cùng url bị đánh dấu chết (`url[idx] = ""`; `net_cache_find` so bằng nên không bao giờ trúng ""). Luôn push mục mới ở cuối: thứ tự chỉ số = thứ tự ghi, mới nhất ở cuối.
  - `pub fn net_cache_trimmed(cache: &HttpCache, max_total: i32, now: i64) -> HttpCache`: lượt lùi từ cuối đánh dấu mục sống, chưa hết hạn, cộng dồn ≤ `max_total`; lượt tiến chép các mục được giữ sang cache mới (arena gọn). Gọi trong vòng `ns_main`, sau `ns_handle`: `if master.cache.bodies.len() > NS_CACHE_TRIM_AT { master.cache = ferbrowser::net::net_cache_trimmed(&master.cache, NS_CACHE_MAX, std::time::unix_now()); }`. `master` là biến cục bộ nên gán thẳng.
  - `pub fn net_cacheable(method: &str, resp: &HttpResponse) -> bool`, đúng khi đủ cả: method `""` hoặc `"GET"`; status 200; `redirects == 0`; `error` rỗng; `from_cache == 0`; body ≤ 1 MiB; `cache-control` có `max-age=` hoặc có header `expires`; không có `no-store`, `no-cache`; `net_freshness(resp) > unix_now()`; `vary` rỗng hoặc chỉ là `accept-encoding`.
  - Serialize (:3265-3292) viết lại:
    - Chọn lùi (mới nhất trước): mục sống, chưa hết hạn, ≤ 1 MiB, tổng ≤ 8 MiB, ≤ 128 mục (giới hạn :3078-3081). Ghi tiến (cũ trước) để nạp lại vẫn đúng thứ tự.
    - Trường thứ 8 = `hdrs` đã escape.
    - Dựng vào `Vec<u8>`: thêm `net_field_escape_into(out: &mut Vec<u8>, s: &str)` và `net_b64_encode_into(out: &mut Vec<u8>, data: &Vec<u8>, start: i32, len: i32)`; chuỗi hằng nối bằng `byt_push_str`. Cuối cùng `net_bytes_to_string(&out, 0, out.len())` (:174). `net_field_escape` (:3083) và `net_b64_encode_bytes` (:3145) thành vỏ gọi bản `_into`, nên `net_jar_serialize` cũng nhanh theo.
  - Deserialize (:3295-3330): giữ `f.len() >= 7`; thêm `cache.hdrs.push(if f.len() >= 8 { net_field_unescape(&f[7].clone()) } else { String::from("") });`.
  - netsvc:
    - Worker: `cacheable = if q.hnames.len() == 0 && net_cacheable(&q.method, &resp) { 1 } else { 0 }`. Cacheable thì 222 kèm n và bản sao frames (body ≤ 1 MiB).
    - 222: cacheable → `let r = nip_frames_to_resp(&frames, n); if net_cache_put(&mut m.cache, &r.final_url, &r) { st.cache_dirty = 1; }`. `final_url` = `url_to_string(url)` ở mọi đường fetch (net.fer:1985, :2086, :2116 …), nên khớp khóa tra.
    - 160, nhánh nhanh trước khi dựng job: bit2 tắt, method `""`/`"GET"`, `q.hnames.len() == 0`. `key = url_to_string(&url_parse(&q.url))`, `idx = net_cache_find(&m.cache, &key)`, `idx >= 0 && m.cache.expires_at[idx] > unix_now()` → `resp = net_cache_response(&m.cache, idx, &key)`. Bit4 và `net_is_download(...)` (4.10) → bỏ nhánh nhanh, để worker thăm dò. Bit4 → gửi 213 trước. Rồi 201. Log `ferbrowser: ns cache-hit <key>`.
    - 207: `cache_dirty == 1`, `now_ms - cache_saved_at >= NS_CACHE_SAVE_MS`, không ephemeral → serialize, `win_file_write_atomic(api, dir + "\cache.txt", &text)`, log `ferbrowser: ns cache-save <ms> ms <bytes> B`, `cache_dirty = 0`, `cache_saved_at = now_ms`. 206 lưu ngay nếu bẩn. Khởi động nạp `cache.txt` sau `cookies.txt` (`win_file_read` giới hạn 16 MiB, cache.txt tối đa khoảng 11 MiB).

  `ponytail:` không revalidate (không gửi If-None-Match từ netsvc); mục hết hạn là trượt. Nâng cấp: giữ mục hết hạn có etag, worker gửi điều kiện, 304 thì dispatcher làm tươi.
  `ponytail:` thứ tự bỏ mục theo lần ghi, không theo lần đọc (không LRU). Nâng cấp: trúng cache thì put lại.
- **Các bước:** pub + cột hdrs → put/trimmed/cacheable → escape/base64 `_into` → serialize/deserialize → test → nối netsvc (worker, 222, nhánh nhanh, tick, khởi động).
- **Tham chiếu:** `LB:Services/RequestServer/Rust/src/request.rs:1644` (`create_disk_cache_entry`), :1669 (`write_to_disk_cache`), :1677 (`close_disk_cache_entry`), :2394 (`disk_cache.open_entry`); `LB:Services/RequestServer/Rust/src/server.rs:837-838` (`remove_entries_accessed_since`). Quy tắc tươi: RFC 9111 (không có trong browser-refs).
- **Test** (net.fer):
  - `net_cache_put_keeps_cors_headers`: response có `access-control-allow-origin`, `set-cookie`, `content-encoding` → put → dựng lại có ACAO, không có hai header kia.
  - `net_cache_trim_keeps_newest`: put 5 mục 1 KiB, trim với 3 KiB → còn 3 mục mới nhất, `bodies.len() == 3072`.
  - `net_cache_serialize_newest_first_skips_expired`: 130 mục nhỏ + 1 mục hết hạn → file có 128 mục mới nhất, không có mục hết hạn; deserialize giữ `hdrs`.
  - `net_field_escape_fast_same`: chuỗi có `%`, TAB, LF, CR, chữ có dấu → đúng chuỗi mong đợi viết tay.
  - `net_cacheable_rules`: `max-age=60` → true; `no-store`, POST, 206, `Vary: cookie`, `redirects 1`, không có max-age/Expires → false.
  - Test cũ `net_cache_and_dates` (:3472), `net_profile_persistence_round_trip` (:3545) vẫn qua.
- **Xong khi:** test qua; với cache 4 MiB, log `ns cache-save` < 300 ms; G4 (4.16) có `ns cache-hit`.
- **Rủi ro:** dispatcher chặn lúc serialize. Quá 300 ms thì đổi sang ghi nối từng mục (như storage 4.13).

#### 4.7 Engine chế độ remote: fetch, prefetch, kênh dịch vụ

- **Phụ thuộc:** 4.4.
- **Ước lượng:** 12 giờ.
- **File:** `src/net.fer`.
- **Thiết kế:**

  Field thêm vào `HttpClient` (:965-1029) và cả hai literal (:1040 trong `net_client_new`, :1128 trong `net_client_blank`):

  | Field | Kiểu | Khởi tạo | Nghĩa |
  |---|---|---|---|
  | `remote` | i32 | 0 | 1 = mọi fetch http(s) đi qua netsvc |
  | `svc_tx` | `Sender<Vec<u8>>` | giả | gửi `[kind u16][payload]` cho wr_pump |
  | `svc_rx` | `Receiver<Vec<u8>>` | giả | nhận từ rd_pump: kind 60–66 và 65535 |
  | `svc_dead` | i32 | 0 | 1 sau sentinel 65535 |
  | `rq_next` | i64 | 1 | req_id kế tiếp |
  | `rq_nav` | i32 | 0 | 1 = request kế tiếp là điều hướng (bit4); tự về 0 sau khi gửi |
  | `rp_ids`, `rp_keys` | `Vec<i64>`, `Vec<String>` | rỗng | prefetch đã gửi, chưa về; khóa `net_pf_key` |
  | `as_id`, `as_left`, `as_wait`, `as_done` | i64 | −1, 0, −1, −1 | ô ráp response |
  | `as_resp` | `HttpResponse` | `net_blank_response()` | response đang ráp |
  | `rp_last_kind`, `rp_last_id`, `rp_last` | i32, i64, `Vec<u8>` | 0, −1, rỗng | reply 62/64/66 mới nhất, cả message |
  | `ck_url`, `ck_val` | String | "" | cache document.cookie (4.9) |
  | `ck_val_gen`, `ck_gen`, `ck_at` | i64 | −1, 0, 0 | gen của `ck_val`; gen mới nhất đã nghe; lúc lấy (ms) |
  | `sq_buf`, `sq_pos` | `Vec<u8>`, i32 | rỗng, 0 | hàng 64 (req 0) và 65 cho storage (4.14), arena `[len u32][msg]` |
  | `st_mode`, `st_hit`, `st_end` | i32 | 0 | 4.10: mode 0 thường, 1 thăm dò, 2 stream |
  | `st_id` | i64 | 0 | số lượt tải đang stream (`run` của 223, 4.11) |
  | `st_sink`, `st_ctl` | `Sender<Vec<u8>>`, `Receiver<i32>` | giả | 4.10 |
  | `st_err` | String | "" | 4.10 |

  Channel giả: `svc_tx`/`svc_rx` là hai đầu của cùng một `unbounded_channel()`. `st_sink` và `st_ctl` lấy từ hai channel riêng, đầu kia bị drop. Quy tắc: không bao giờ gửi vào channel giả. `net_svc_send` kiểm `remote == 1`; `st_sink` chỉ dùng khi `st_mode == 2`. Chú thích kiểu như :1036-1038.

  Gán field kiểu struct hoặc Vec một cấp qua `&mut` có tiền lệ chạy: `host.client = value` (webhost.fer:570-572). Nên dùng `client.as_resp = net_blank_response();` và `client.rp_last = msg.clone();`.

  Hàm mới (`pub`):
  - `net_client_remote(client: &mut HttpClient, tx: Sender<Vec<u8>>, rx: Receiver<Vec<u8>>)`: `remote = 1`, gán `svc_tx`, `svc_rx`.
  - `net_svc_send(client, msg: Vec<u8>)`: gửi khi `remote == 1 && svc_dead == 0`.
  - `net_svc_take(client, block: bool) -> i32`: lấy một message (`svc_rx.recv()` khi block, `try_recv()` khi không). `recv` trả None → `svc_dead = 1`. Không có gì → −1. Trả kind. Xử lý theo kind (đọc bằng `nip_rd(2)`):
    - 60: `id = nip_r_u32`; `client.as_resp = net_blank_response()`; `client.as_left = nip_head_decode(&m, &mut r, &mut client.as_resp)`; `as_id = id`; `ck_val_gen = -1` (response có thể vừa đặt cookie; 63 có thể tới sau). `as_left == 0` → hoàn tất.
    - 61: id khác `as_id` thì bỏ. Ngược lại `n = nip_r_bytes(&m, &mut r, &mut client.as_resp.body)` (nối vào); `as_left -= n`; `as_left <= 0` → hoàn tất.
    - Hoàn tất: `as_id == as_wait` → `as_done = as_id`. Ngược lại `as_id` có trong `rp_ids` ở vị trí k → `resp = net_clone_response(&client.as_resp)`, lấy `key = rp_keys[k]`, bỏ k (đổi chỗ với phần tử cuối rồi `truncate`), `net_pf_store_key(&mut *client, &key, &resp)`. Ngược lại bỏ. Cuối cùng `as_id = -1`.
    - 62, 66, 64 có req ≠ 0 → `rp_last = msg.clone()`, `rp_last_kind`, `rp_last_id`. 62 còn đặt `ck_gen = max(ck_gen, gen)`.
    - 63 → `ck_gen = max(ck_gen, gen)`.
    - 64 req 0 và 65 → nối `[len u32][msg]` vào `sq_buf`.
    - 65535 → `svc_dead = 1`.
  - `net_svc_drain(client)`: `while svc_dead == 0 && net_svc_take(&mut *client, false) >= 0 {}`.
  - `net_svc_wait_resp(client) -> HttpResponse`: vòng: `as_wait >= 0 && as_done == as_wait` → `as_wait = -1; as_done = -1;` trả `net_clone_response(&client.as_resp)`. `svc_dead == 1` → trả response lỗi `"network service gone"`. Ngược lại `net_svc_take(&mut *client, true)`.
  - `net_svc_wait_reply(client, kind: i32, id: i64) -> bool`: vòng: `rp_last_kind == kind && rp_last_id == id` → `rp_last_kind = 0`, true. `svc_dead == 1` → false. Ngược lại `net_svc_take(.., true)`. Kiểm trước khi lấy, vì reply có thể đã về trong lần drain trước.
  - `net_svc_take_queued(client, out: &mut Vec<u8>) -> i32`: lấy message đầu của `sq_buf` vào `out`, trả kind, hết thì −1 (cạn thì `truncate(0)`, `sq_pos = 0`).
  - `net_remote_fetch(client, url: &Url) -> HttpResponse`:
    1. `us = url_to_string(url)`. `idx = net_pf_find(&*client, &us)`; có → `net_pf_take(&mut *client, idx)` rồi trả luôn (response remote đã qua cookie, redirect, gzip ở worker).
    2. `key = net_pf_key(&*client, &us)` có trong `rp_keys` ở vị trí k → `as_wait = rp_ids[k]`, bỏ k khỏi hai cột, `as_done = -1`, nhảy tới bước 4.
    3. Ngược lại dựng `NipReq`: `req_id = rq_next` (`rq_next += 1`); flags = `req_no_cookies` | `req_mixed_guard << 1` | (`use_cache == 0` → 4) | (`rq_nav == 1` → 16); `rq_nav = 0`; method `req_method`, url `us`, referrer `req_referer`, origin `req_origin`, dest, mode, `req_hnames`, `req_hvalues`, body `req_body`. Mã `[160 u16]` + `nip_req_encode`, `net_svc_send`. `as_wait = req_id`, `as_done = -1`.
    4. `return net_svc_wait_resp(&mut *client);`
  - `net_remote_prefetch(client, urls: &Vec<String>)`: với mỗi url http/https hợp lệ (đã chuẩn hóa bằng `url_to_string`): bỏ nếu `net_pf_find >= 0`, nếu khóa đã có trong `rp_keys`. Dừng khi `rp_ids.len()` + số `pf_keys` khác "" ≥ `NET_PF_SLOTS` (:2340). Gửi 160 như bước 3 với thêm bit3, method `"GET"`, không header, body rỗng. Push `rp_ids`, `rp_keys`.
  - `net_pf_store_key(client, key: &str, resp)`: tách thân :2567-2587 của `net_pf_store`; `net_pf_store` gọi lại nó với `net_pf_key(&*client, url_str)`.

  Móc vào code cũ:
  - `net_fetch_url`: ngay sau kiểm scheme (:2825-2831), trước `let url_str` (:2832): `if client.remote == 1 { return net_remote_fetch(&mut *client, &url); }`.
  - `net_pf_eligible` (:2318-2323): `(client.h2_enabled == 1 || client.remote == 1) && …`.
  - `net_prefetch` (:2732), dòng đầu: `if client.remote == 1 { net_remote_prefetch(&mut *client, urls); return; }`.
  - `net_prefetch_clear` (:2562-2564): `remote == 1` → gửi `[161][id]` cho mỗi `rp_ids`, rồi `truncate` `rp_ids`, `rp_keys`. Sau đó `pf_keys.truncate(0)` như cũ.

  `ponytail:` response remote bị chép nhiều lần (worker → host → pipe → rd_pump → `as_resp` → clone). Nâng cấp: shared memory cho body lớn.
- **Các bước:** field + hai literal → `net_client_remote`, `net_svc_*` → `net_remote_fetch` + móc `net_fetch_url` → prefetch → test.
- **Tham chiếu:** `LB:Services/RequestServer/RequestClient.ipc:13`, :16, :17 (phía renderer nhận started, headers, finished theo request_id); `LB:Services/RequestServer/RequestServer.ipc:23`, :28.
- **Test** (net.fer, channel thật tạo trong test, gửi trước vào đầu nhận của client):
  - `net_remote_fetch_assembles`: gửi trước 60 (req 1, status 200, body_len 5) và 61 `"hello"` → `net_fetch_url` trả 200, body `"hello"`; đầu ra có đúng một 160 với url đúng.
  - `net_remote_prefetch_then_fetch`: đặt context, `net_prefetch` 2 url → 2 lần 160 có bit3 (req 1, 2). Gửi trước response req 2 rồi req 1 (đảo thứ tự). Fetch url 1 → body đúng, không có 160 mới. Fetch url 2 → lấy từ ô prefetch, không có 160 mới.
  - `net_remote_service_gone`: gửi trước `[65535]` → `net_fetch_url` trả status 0, error `"network service gone"`, không treo.
  - `net_prefetch_store_take` (:2786) vẫn qua.
- **Xong khi:** 3 test mới và mọi test cũ qua.
- **Rủi ro:**
  - `recv()` chặn trên field channel qua `&mut` chưa chạy thử. Nếu lỗi thì dùng `try_recv` + `std::thread::sleep(1)`.
  - Renderer drop client remote (drop `svc_rx`) thì lần gửi sau của rd_pump panic (SPEC:557). Xem 4.8.

#### 4.8 Renderer pump và host chuyển tiếp

- **Phụ thuộc:** 4.5, 4.7.
- **Ước lượng:** 8 giờ.
- **File:** `shell-windows/src/renderer.fer`, `host.fer`, `ipcwin.fer` (của đợt 1, chưa kiểm); `src/webhost.fer` (`web_page_pump` :6263-6265, hàm mới `web_host_net_drain`).
- **Thiết kế:**

  Renderer:
  ```
  let (out_tx, out_rx): (Sender<Vec<u8>>, Receiver<Vec<u8>>) = std::sync::mpsc::unbounded_channel();
  let (net_tx, net_rx): (Sender<Vec<u8>>, Receiver<Vec<u8>>) = std::sync::mpsc::unbounded_channel();
  let (ui_tx, ui_rx): (Sender<Vec<u8>>, Receiver<Vec<u8>>) = std::sync::mpsc::unbounded_channel();
  let _rp = rd_pump(h_in, net_tx, ui_tx);
  let _wp = wr_pump(h_out, tab_id, out_rx);
  ```
  - `async fn rd_pump(h_in: i64, net_tx: Sender<Vec<u8>>, ui_tx: Sender<Vec<u8>>) -> i32`: `let api = win_bootstrap_opt(false);` rồi vòng `let f = ipc_read_frame(&api, h_in);` (đọc chặn; ipcwin.fer chỉ có `ipc_try_read_frame` theo REWRITE.md:362, nên thêm hàm này: ReadFile 4 byte len rồi đủ len byte; lỗi hoặc EOF trả Vec rỗng). Rỗng → gửi `[65535 u16]` vào cả hai channel rồi return. Kind ở offset 4: 60–66 → `net_tx.send([kind u16][payload từ offset 12])`; kind khác → `ui_tx.send(f)`.
  - `async fn wr_pump(h_out: i64, tab_id: i32, out_rx: Receiver<Vec<u8>>) -> i32`: người ghi pipe duy nhất. Nhận `[kind u16][payload]`, đánh seq, gọi `ipc_write_frame`. Lỗi ghi thì bỏ qua (host chết thì renderer cũng thoát). Không thoát vòng: vòng renderer giữ `out_tx` nên `recv` không trả None.
  - Mọi message renderer gửi (102–116, 105, 113, 160–167) đi qua `out_tx.send`. Vòng renderer đọc `ui_rx.try_recv()` thay cho `ipc_try_read_frame` (REWRITE.md:496). Gặp 65535 thì thoát process.
  - Client: `let mut c = ferbrowser::net::net_client_new(); ferbrowser::net::net_client_remote(&mut c, out_tx.clone(), net_rx); c.rq_nav = 1;` rồi `ferbrowser::webhost::web_page_load_early(c, &url, vw, vh)` (webhost.fer:5941; client luôn vào `vm.host` ở :6082, kể cả khi lỗi). Lời gọi mạng đầu tiên là `net_fetch` trong `lod_load_full_into` (loader.fer:591), nên bit4 rơi đúng vào request tài liệu.
  - `wp.error == "download"` (4.10) → gửi 105 `{nav_id, wp.final_url, ""}`, không commit, chờ bị giết.
  - Nếu renderer dựng trang lỗi bằng `web_page_from_html_client(net_client_blank(), ..)` (webhost.fer:5896) thì giữ WebPage cũ trong biến `_keep` tới hết process. Drop nó là drop `svc_rx`; lần gửi sau của rd_pump sẽ panic.
  - `1 Init` gửi `profile_dir = ""`. Bỏ `jar_changed` (REWRITE.md:499); cookie đi bằng 113 ngay khi gán (4.9).
  - `web_page_pump` (webhost.fer:6263-6265) gọi `web_host_net_drain(&mut page.vm.host);` trước `web_pump`. `pub fn web_host_net_drain(host: &mut WebHost) { net_svc_drain(&mut host.client); }` (một bước như `web_host_set_string(&mut page.vm.host, …)` :6280). 4.14 thêm `web_storage_pump` cùng chỗ.

  Host:
  - Bảng renderer thêm cột: `r_rid: Vec<i64>` (tăng dần, không dùng lại), `r_doc_origin: Vec<String>` ("" chưa commit, "null" không được gọi mạng), `r_nav_url: Vec<String>` (chuẩn hóa `ferbrowser::url::url_to_string(&ferbrowser::url::url_parse(..))`, url.fer:126, :365).
  - Frame từ renderer kind 160, 161, 162, 113, 163–167: `ferbrowser::netipc::nip_allowed(kind, &payload, &doc_origin, &nav_url)`. Không được → trả lời thay theo 4.4, log `ferbrowser: ipc reject kind=<k> rid=<r>`. Được:
    - 160, 161, 162, 113 → `p.ns_tx.send([kind u16][rid u32][payload])`.
    - 163–166 → `storage_handle(&api, &mut storage, rid, tab_id, kind, &payload, &mut out)` ngay trong host thread (4.13).
    - 167 → `perm_handle(&mut sh.perms, rid, &payload, &mut out)` (4.15).
    - `out` là arena `[rid u32][kind u16][len u32][payload]`. Host ghi mỗi mục thành một frame pipe tới renderer rid, không qua `ns_tx`.
  - Mỗi vòng host: `loop { match p.ns_rx.try_recv() { Some(m) => …, None => break } }`:
    - 201: tách n mục `{kind u16, len u32, payload}`; ghi mỗi mục thành một frame pipe tới renderer có rid (4294967295 = mọi renderer). Không còn renderer đó thì bỏ.
    - 213: tìm renderer theo rid; `doc_origin == ""` và `req_url == nav_url` → `doc_origin = ferbrowser::compat::cmp_origin(&final_url)` (compat.fer:18-29). Worker gửi 213 trước 201 trên cùng channel nên host đặt origin trước khi renderer xin tài nguyên con.
    - 210 → 4.12. 212 → 4.2.
  - `doc_origin = "null"` khi nhận 104, khi 103 có `is_error_page = 1`, hoặc khi nav_url không phải http/https.
  - 105: chỉ nhận từ renderer pending có nav_id khớp và url http(s) → gửi netsvc 202 `{url, referrer của lần điều hướng, ""}`; giết renderer pending; tab active giữ nguyên, tắt spinner.
  - Renderer chết (pipe EOF hoặc process thoát) → gửi netsvc `[161][rid][0 u32]`. 4.13 thêm `storage_unsubscribe(rid)`.
- **Các bước:** `ipc_read_frame` → rd_pump/wr_pump → client remote trong renderer → `web_host_net_drain` → host: cột, lọc, chuyển tiếp, ns_rx → 105 → renderer chết.
- **Tham chiếu:** REWRITE.md:103 (khung frame), :492-501 (vòng renderer); `LB:Services/RequestServer/RequestServer.ipc:23`, :28.
- **Test:**
  - Tay: build, mở example.com và một trang gate cũ của đợt 1–3; hiển thị như trước.
  - `Get-NetTCPConnection -OwningProcess <pid renderer>` không trả dòng nào; pid browser thì có.
  - Đang tải thì `Stop-Process -Id <pid renderer> -Force`; tab khác vẫn tải được; log host có dòng gửi 161.
  - Selftest tạm hoặc test shell: 162 với url khác origin bị từ chối, có log `ipc reject`.
- **Xong khi:** các trang gate của đợt 1–3 vẫn chạy qua renderer remote; không renderer nào có kết nối TCP.
- **Rủi ro:** hàm main của renderer return khi thread pump còn sống (host giết renderer sau Shutdown nên không sao). Ghi pipe chặn: host luôn đọc pipe trong vòng của nó, rd_pump luôn đọc, nên không kẹt chéo.

#### 4.9 document.cookie đồng bộ

- **Phụ thuộc:** 4.3, 4.7, 4.8.
- **Ước lượng:** 5 giờ.
- **File:** `src/net.fer`; `src/webhost.fer` (wrapper cạnh :876-879); `src/webdom.fer` (:2486-2487).
- **Thiết kế:**
  - `pub fn net_client_cookie_get(client: &mut HttpClient, url: &Url) -> String`:
    - `remote == 0`: `net_jar_header_opt(&client.jar, url, 1)`.
    - `remote == 1`: `net_svc_drain(&mut *client)`; `us = url_to_string(url)`; `now = std::time::unix_now_millis()`. `ck_url == us && ck_val_gen == ck_gen && now - ck_at < 1000` → trả `ck_val`. Ngược lại: `id = rq_next` (`rq_next += 1`); gửi `[162 u16][id u32][us str]`; `net_svc_wait_reply(&mut *client, 62, id)` sai → trả "". Đọc `[62][req][gen][value]` từ `rp_last`; `ck_url = us; ck_val = value; ck_val_gen = gen; ck_gen = max(ck_gen, gen); ck_at = now`.
  - `pub fn web_net_cookie_get(host: &mut WebHost, url: &Url) -> String` (webhost.fer): `host.tr_cookie_gets += 1;` rồi `return net_client_cookie_get(&mut host.client, url);`. Ghi một cấp nên bền (sửa lỗi 8).
  - webdom.fer:2486-2487 thay bằng `let header = web_net_cookie_get(&mut vm.host, &u);`.
  - `net_client_jar_store` (:681-684, đã đổi ở 4.3): `remote == 1` → `net_svc_send` `[113 u16][url_to_string(url) str][header str]`, `ck_val_gen = -1`. Ngược lại `net_jar_store_from(&mut client.jar, url, header, 1)`.
  - Đọc ngay sau ghi: 113 và 162 đi cùng pipe, cùng inbox dispatcher, nên 162 thấy giá trị mới. Dispatcher trả bằng `net_jar_header_opt(.., 1)` nên script không thấy cookie HttpOnly.

  `ponytail:` tab khác có thể thấy giá trị cũ tới khi 63 tới hoặc tối đa 1 s. Nâng cấp: version chung qua shared memory như Ladybird (`LB:WebContentClient.ipc:200`).
- **Các bước:** `net_client_cookie_get` → `net_client_jar_store` remote → wrapper webhost → đổi webdom → test.
- **Tham chiếu:** `LB:WebContentClient.ipc:200` (chỉ số version cookie), :204 (`did_request_cookie`, đồng bộ), :205 (`did_set_cookie`); `LB:Document.cpp:4680-4689`.
- **Test:**
  - `net_remote_cookie_cached` (net.fer): gửi trước `[62][1][5]["a=1"]` → lần get đầu trả `"a=1"`, đầu ra có một 162. Lần hai trả `"a=1"`, không có 162 mới. Gửi trước `[63][6]` và `[62][2][6]["a=2"]` → lần ba trả `"a=2"`. `net_client_jar_store(.., "b=2")` → đầu ra có 113, lần get sau gửi 162 mới.
  - Test cũ `web_storage_cookie_geometry_observer` (webhost.fer:6652-6664) chạy chế độ local vẫn qua.
- **Xong khi:** test qua; G1 đạt (4.16).
- **Rủi ro:** script đọc `document.cookie` liên tục thì mỗi giây có một lần gọi đồng bộ; nhỏ. Đo ở G1.

#### 4.10 Đọc response theo luồng: thăm dò download, stream xuống writer

- **Phụ thuộc:** không. Dùng field `st_*` trong bảng 4.7; ai làm trước thì thêm field.
- **Ước lượng:** 10 giờ.
- **File:** `src/net.fer`; `src/http2.fer`.
- **Thiết kế:**
  - `net_read_all_plain` (:1321) và `net_read_all_tls` (:1362) nhận thêm tham số đầu `client: &mut HttpClient`. Hai chỗ gọi: :2097 trong `net_fetch_h1_tls` (:2081) và :2245 trong `net_fetch_on_stream` (:2111). TLS h1 cũng đi qua `net_fetch_h1_tls` (:2224), nên hai chỗ này là mọi đường h1. Tính `let cap = net_body_cap(&*client);` trước lời gọi để không mượn `client` hai lần trong một biểu thức.
  - **Tách phần header của `net_parse_response`** (:189-247): `fn net_parse_head(raw: &Vec<u8>, resp: &mut HttpResponse) -> i32` chứa vòng :192-227 (tìm cuối header bằng `net_find_header_end_from` :250, bỏ 1xx trừ 101 ở :209-212, tách header). Trả hend; −1 khi chưa đủ header; −2 khi lỗi (`resp.error` như cũ). `net_parse_response` gọi nó rồi giải body như :228-245. Không giải body nên gọi được trên dữ liệu dở (`net_decode_chunked` :347 chưa kiểm với chunk dở).
  - **Mode 1, thăm dò** (`st_mode == 1`, chỉ request điều hướng): `fn net_probe_check(raw: &Vec<u8>) -> i32` gọi `net_parse_head` trên response tạm. −1 → 0 (chưa có header cuối, kể cả khi mới có 1xx). −2 → 1 (coi là trang, để đường cũ báo lỗi). Còn lại → 2 nếu `net_is_download`, ngược lại 1. Trong vòng đọc, khi biến cục bộ `probed == 0` và `net_find_header_end(&raw) >= 0`: `pc = net_probe_check(&raw)`; `pc > 0` → `probed = 1`; `pc == 2` → `client.st_hit = 1`, trả `Ok(raw)` ngay. Người gọi đóng kết nối (h1 không vào pool).
  - **Mode 2, stream** (`st_mode == 2`, chỉ dl worker; dl worker tắt h2 ở 4.11 nên chỉ cần ở hai bộ đọc h1):
    ```
    pub struct NetRx {
        head: i32, buffered: i32, chunked: i32,
        want: i64, got: i64,        // want −1 = đọc tới EOF
        cs: i32, cleft: i64,        // chunked: 0 dòng size, 1 data, 2 CRLF sau data, 3 xong
        line: Vec<u8>, pend: Vec<u8>, done: i32,
    }
    ```
    `pub fn net_rx_feed(client: &mut HttpClient, rx: &mut NetRx, raw: &mut Vec<u8>, chunk: &Vec<u8>) -> i32` trả 0 cần thêm, 1 xong, 2 dừng theo lệnh, 3 lỗi:
    1. Chưa head, chưa buffered: nối chunk vào raw; `let mut h = net_blank_response(); let hend = net_parse_head(raw, &mut h);`. −1 → 0. −2 → `buffered = 1`, trả 0 (đọc tới EOF, `net_parse_response` báo lỗi như cũ).
    2. Có header, không phải 2xx → `buffered = 1`, trả `if net_response_complete(raw) { 1 } else { 0 }` (đường cũ; 3xx để `net_fetch_url` theo redirect, 416 để dl worker thấy).
    3. 2xx: `client.st_sink.send([1 u8][status u16][hnames strs][hvalues strs])`; `client.st_hit = 2`; `head = 1`; lấy `chunked`, `want` từ header; byte body đã có sau hend đưa vào bộ giải; `raw.truncate(hend)`.
    4. Đã head: identity → nối vào `pend`, `got += n`, `want >= 0 && got >= want` → done. Chunked → máy trạng thái `cs` (size hex trước `;`; size 0 → cs 3 → done; bỏ trailer). Dòng size hỏng → 3.
    5. `pend.len() >= 65536` hoặc done → gửi `[2 u8] + pend`, `pend.truncate(0)`. `st_sink` là `channel(16)` nên writer chậm thì `send` chặn, tự điều tốc.
    6. `match client.st_ctl.try_recv() { Some(v) => if (v / 4) as i64 == client.st_id { client.st_end = v % 4; return 2; }, None => {} }` (v = run × 4 + op, run là số lượt tải do 4.11 cấp; 1 hủy, 2 dừng; lệnh của lượt cũ thì bỏ).
    7. buffered: nối chunk vào raw, trả theo `net_response_complete`.

    Bộ đọc ở mode 2: đầu hàm `let mut rx = net_rx_new();` (mỗi lần gọi một bộ mới, nên sau redirect bắt đầu lại); mỗi khối gọi `net_rx_feed`; 1, 2, 3 → trả `Ok(raw)`. Bỏ kiểm `cap + NET_MAX_HEADER` khi `head == 1` (raw chỉ còn header). EOF hoặc Err khi đã head → gửi nốt `pend`; `st_err = ""` nếu done hoặc (`want < 0` và không chunked), ngược lại `"truncated"` hoặc lỗi đọc; trả `Ok(raw)`. Chưa head → như cũ. Đã head thì luôn trả Ok, nên nhánh thử lại :2867-2880 không gửi lại request đã ghi nửa chừng.
  - `net_fetch_url`, ngay sau vòng Set-Cookie (:2885-2893), để cookie của response vẫn được lưu:
    ```
    if client.st_hit == 1 { resp.status = 0; resp.error = String::from("download"); resp.body.truncate(0); return net_clone_response(&resp); }
    if client.st_hit == 2 { return net_clone_response(&resp); }   // body đã chảy sang st_sink; bỏ 304, redirect, gzip, cache
    ```
    Status 0 làm worker không gửi 213 và `net_cacheable` sai. Renderer nhận `error == "download"` qua `Page.error` (loader.fer:607; :614-617 chỉ thay khi error rỗng).
  - `pub fn net_is_download(status: i32, names: &Vec<String>, values: &Vec<String>) -> bool` (names chữ thường): chỉ xét 2xx trừ 204, 205. `content-disposition` là attachment → true. Còn lại lấy `content-type` chữ thường, cắt trước `;`, bỏ khoảng trắng: `""`, `text/*`, `application/xhtml+xml`, `application/xml`, `application/json`, `application/javascript`, `image/svg+xml`, đuôi `+xml`, đuôi `+json` → false; khác → true.
  - `pub fn net_disposition_is_attachment(v: &str) -> bool`: chữ thường, bỏ khoảng trắng đầu, bắt đầu bằng `attachment`.
  - `pub fn net_disposition_filename(v: &str) -> String`: ưu tiên `filename*=UTF-8''…` giải bằng `url_percent_decode` (url.fer:410, trả `Vec<u8>`) rồi `byt_to_string`; rồi `filename="…"` có `\"`; rồi `filename=token` tới `;`. Cắt phần sau `/` hoặc `\` cuối cùng. Không có thì "".
  - h2 (http2.fer):
    - `H2Exchange` (:128-143) thêm `probe: i32`, `probe_hit: i32`. Literal :1125 (trong `h2_request`) thêm `probe: probe, probe_hit: 0`; ba literal :1275, :1776, :1824 thêm `probe: 0, probe_hit: 0`.
    - `h2_request` (:1084-1087) thêm tham số cuối `probe: i32`. Người gọi duy nhất net.fer:1755 truyền `if client.st_mode == 1 { 1 } else { 0 }`.
    - Sau `h2_apply_headers` (:955-956), trước kiểm lỗi :957: `if exch.probe == 1 && exch.headers_done == 1 && exch.error.len() == 0 && end_stream == 0 && net_is_download(exch.status, &exch.names, &exch.values) { h2_send_rst(&mut *conn, exch.stream_id, H2_ERR_CANCEL); exch.probe_hit = 1; exch.end_stream = 1; }`. `headers_done`, `status` do :620-621 đặt. Gọi `net_is_download` bằng tên trần được: module trong cùng package đã gọi chéo nhau (compat.fer:171 gọi `net_split_char`, net.fer:1419 gọi `cmp_same_origin`).
    - Vòng nhận :1218-1220 dừng khi `exch.end_stream == 1`. Bỏ kiểm content-length :1238-1243 khi `exch.probe_hit == 1`.
    - `net_h2_exchange` (:1742-1759), sau `net_h2_shape`: `if client.st_mode == 1 && net_is_download(resp.status, &resp.header_names, &resp.header_values) { client.st_hit = 1; }`.

  `ponytail:` điều hướng tới ảnh, PDF, video thì tải về thay vì hiển thị. Nâng cấp: trang xem ảnh nội bộ.
  `ponytail:` không đoán kiểu khi thiếu Content-Type (coi là trang). Nâng cấp: MIME sniffing.
  `ponytail:` server gửi `Content-Encoding: gzip` dù đã xin identity thì file lưu dạng nén.
- **Các bước:** `net_is_download` + disposition → mode 1 h1 → chặn ở `net_fetch_url` → mode 2 (`NetRx`, `net_rx_feed`, hai bộ đọc) → h2 probe → test.
- **Tham chiếu:** `LB:FileDownloader.cpp:454`, :460 (nhận header rồi quyết định); `CR:download_target_determiner.cc:489-542` (`GenerateFileName`: chọn tên từ Content-Disposition). Kiểm 206 và Content-Range khi tiếp tục tải nằm ở 4.11 (`CR:download_utils.cc:442-477`).
- **Test** (net.fer):
  - `net_rx_dechunk_split`: client cục bộ, `st_mode = 2`, `st_sink` là `unbounded_channel` của test, giữ đầu gửi của `st_ctl`. Response chunked body 100000 byte, chunk 1, 4095, 65536 …; nạp từng mẩu 1–7 byte → kết quả cuối 1; message đầu là Head 200; nối các Data bằng đúng body. Thêm ca Content-Length và ca 404 (buffered, trả raw đủ).
  - `net_probe_check_cases`: header dở → 0; `100 Continue` rồi `200` với `application/zip` → 2; `text/html` → 1.
  - `net_is_download_cases`: `application/octet-stream` true; `text/html; charset=utf-8` false; `application/rss+xml` false; `image/svg+xml` false; `image/png` true; 204 false; 404 có attachment false; `text/plain` có attachment true; content-type rỗng false.
  - `net_disposition_cases`: `attachment; filename="a \"b\".txt"` → `a "b".txt`; `attachment; filename*=UTF-8''%E1%BB%87.txt; filename="e.txt"` → `ệ.txt`; `inline` không phải attachment; `attachment; filename=..\..\evil.exe` → `evil.exe`; `attachment` → "".
  - Tay: điều hướng tới một URL tải qua h2 (chọn lúc làm, chưa kiểm URL); log có RST, tab không đổi, download bắt đầu (4.11).
- **Xong khi:** test qua; test cũ :3387-3585 qua; tải trang thường không đổi (gate đợt 1–3).
- **Rủi ro:** RST của probe h2: frame DATA tới sau cho stream đã đóng do :975-1030 xử lý (đọc code, chưa chạy thử). Thăm dò h1 đóng kết nối giữa chừng: chỉ tốn một kết nối.



> Phần 4.11 trở đi viết lại sau khi bị ngắt (23/12). Chỉ kiểm lại các điểm chính: main.fer:1838-1853 (`fer://tai-xuong` là panel, `fer://xoa-lich-su` xóa ngay), :2250-2270 (link có scheme tuyệt đối gọi thẳng `sh_navigate`, nên trang web bấm được `fer://xoa-lich-su`: lỗi 14), :2590-2592 (`sh_menu_enabled` chưa có 9), :3672 `sh_dl_add`, :181-188 (cột `dl_*`), :4801-4806 (`--demo-downloads`); webhost.fer:2765 `web_storage_sync`, :2847 `web_storage_method`, :1750-1753, :5047 (902 = no-op dùng chung, `getCurrentPosition` không bao giờ gọi callback lỗi), :5193-5198 (921 trả `"prompt"` cố định). Số dòng khác trong 4.11–4.16 lấy từ phần đầu file, chưa mở lại.

#### 4.11 download.fer: dl worker, writer, tiếp tục tải

- **Phụ thuộc:** 4.1, 4.5, 4.10. Phần 105 → 202 dùng 4.8.
- **Ước lượng:** 12 giờ.
- **File:** mới `shell-windows/src/download.fer` (`mod download;`); `netsvc.fer` (bước 6 của `ns_main`, `NsState`, 202/203/207/206).
- **Thiết kế:**
  - Trạng thái một lượt tải (cột song song trong `NsState`, chỉ số = dl id): `dl_url`, `dl_ref`, `dl_name` (tên cuối), `dl_path` (đường dẫn đích), `dl_total` (−1 chưa biết), `dl_done`, `dl_state` (0 đang tải, 1 tạm dừng, 2 xong, 3 lỗi, 4 đã hủy), `dl_etag`, `dl_lastmod`, `dl_run` (số lượt chạy, tăng mỗi lần bắt đầu/tiếp tục), `dl_worker` (−1 không chạy), `dl_err`, `dl_at` (ms bắt đầu, để tính tốc độ). Khớp 4 trạng thái `sh.dl_state` sẵn có (main.fer:187); 4 = hủy là mới, panel hiện như lỗi kèm chữ "Đã hủy".
  - Thread: ba `ns_dl_worker(jobs, ev, ctl)` với cặp channel đặt tên `d_tx0..2`, mỗi worker thêm một `channel(4)` kiểu `Receiver<i32>` làm `st_ctl`. Một `ns_dl_writer(rx: Receiver<Vec<u8>>, ev: Sender<Vec<u8>>)` duy nhất ghi file cho mọi lượt; nó mở/đóng handle bằng helper win32 của 4.1 (`CreateFileW` tên Unicode, `SetFilePointerEx` để ghi nối, `MoveFileExW` khi xong). Không dùng `std::fs::append` (đường dẫn ANSI, hỏng tên tiếng Việt).
  - 202 `{url, referrer, name_hint}` từ host → dispatcher cấp id = `dl_url.len()`, tên tạm `<dl_dir>\<tên>.ferdownload` chưa biết tên thì dùng `download-<id>`; gửi 223 cho dl worker rảnh, không có thì giữ `dl_state = 0`, `dl_worker = -1` và hàng chờ (tick 207 đẩy lại).
  - 223 DlJob = `[223][id u32][run u32][url str][ref str][from u64][etag str][lastmod str]`. Worker:
    1. `c.h2_enabled = 0; c.st_mode = 2; c.st_id = run; c.st_sink = <sender writer đã bọc id>`; header thêm `Accept-Encoding: identity` (bỏ gzip để Range đúng byte) và khi `from > 0`: `Range: bytes=<from>-` cùng `If-Range: <etag hoặc lastmod>`.
    2. `net_request(GET)`. Writer nhận `[0 Init id run path from]` trước, rồi `1 Head`, `2 Data` từ `net_rx_feed`, cuối cùng worker gửi `3 End {code, err}`.
    3. Head: `from > 0` và status 200 (server bỏ Range hoặc If-Range trượt) → writer cắt file về 0 (`SetEndOfFile`), dispatcher đặt `dl_done = 0`. 206 → kiểm `Content-Range: bytes <from>-…/<total>`; sai → lỗi `"range mismatch"`. 416 → coi như xong khi `dl_done == dl_total`, ngược lại lỗi.
    4. Tên: `net_disposition_filename` → phần cuối path của URL đã giải % → `download`. Lọc ký tự `<>:"/\|?*` và mã < 32, cắt 200 ký tự, bỏ dấu chấm/khoảng trắng cuối, tên thiết bị `CON`, `PRN`, `AUX`, `NUL`, `COM1-9`, `LPT1-9` thêm `_`. Trùng tên trong `dl_dir` (kể cả `.ferdownload` của lượt khác) → `tên (1).ext`, `(2)` … Kiểm bằng `GetFileAttributesW`.
  - Writer gửi 224 cho dispatcher: `ev 1 progress {id, done, total}` tối đa mỗi 250 ms một lần cho mỗi id; `ev 2 named {id, name, path}`; `ev 3 end {id, code}`. `code 0` → `MoveFileExW(.ferdownload → path, MOVEFILE_REPLACE_EXISTING = 0)`; đích đã có thì đổi tên lần nữa theo luật trùng. `code 1` hủy → xóa file tạm (`DeleteFileW`). `code 2` tạm dừng → giữ file tạm, `dl_done` = kích thước ghi được. `code 3` lỗi → giữ file tạm để thử lại.
  - 203 DlCtl `{id, op}`: op 1 hủy, 2 tạm dừng → gửi `run*4 + op` vào `st_ctl` của worker đang chạy (lệnh của lượt cũ bị 4.10 bỏ qua). Không chạy (đang chờ/tạm dừng/lỗi) thì đổi trạng thái ngay, hủy thì xóa file tạm. op 3 tiếp tục/thử lại → `dl_run += 1`, gửi 223 với `from = dl_done`. op 4 xóa khỏi danh sách (không xóa file đã tải).
  - Lưu `downloads.txt` (không ephemeral) theo tick 207 khi bẩn: mỗi dòng các trường đã escape như cookies.txt. Giữ `DL_KEEP` = 100 dòng mới nhất. Khởi động: dòng đang tải → tạm dừng (máy tắt giữa chừng), kiểm file tạm còn và lấy kích thước làm `dl_done`.
  - 206 Shutdown: gửi op 2 cho mọi lượt đang chạy, đợi tối đa `PROFILE_CLOSE_WAIT_MS` cho 224 end rồi lưu.
  - Mỗi thay đổi trạng thái → gửi host 210 DlList (4.12).

  `ponytail:` một kết nối mỗi lượt tải, không chia đoạn song song. Nâng cấp: nhiều Range đồng thời như trình quản lý tải.
  `ponytail:` không quét virus, không Mark-of-the-Web. Nâng cấp: ghi luồng `Zone.Identifier` khi xong.
  `ponytail:` không hỏi chỗ lưu; luôn vào `--download-dir`.
- **Các bước:** lọc/đặt tên + test → writer → dl worker + 223 → 202/203 → 224 cập nhật cột → downloads.txt → shutdown.
- **Tham chiếu:** `CR:download_utils.cc:442-477` (kiểm 206/Content-Range khi tiếp tục); `CR:download_target_determiner.cc:489-542` (chọn tên); `LB:FileDownloader.cpp:454`, :460.
- **Test:**
  - Shell `dl_sanitize_cases`: `a:b?.txt` → `a_b_.txt`; `CON.txt` → `CON_.txt`; `x. ` → `x`; tên 300 ký tự → 200; trùng → `a (1).txt`.
  - Selftest `--selftest=download <url>` với slowserver của đợt 0 (`plan-dot01.md`) phát file 100 MB, có Range: tải hết, SHA-256 bằng file gốc (`Get-FileHash`). Tạm dừng ở ~30 MB, tiếp tục, SHA-256 vẫn bằng; log có `Range: bytes=`. Slowserver trả 200 cho Range → file bắt đầu lại từ 0, vẫn đúng hash. Hủy → không còn `.ferdownload`.
  - Tay: tên tiếng Việt `Tài liệu.pdf` lưu đúng tên.
- **Xong khi:** selftest qua cả 4 ca; G2 đạt.
- **Rủi ro:** writer là một thread cho mọi lượt: đĩa chậm làm chậm cả ba lượt (chấp nhận). `MoveFileExW` thất bại khi file đích đang mở ở chương trình khác → lỗi, giữ file tạm.

#### 4.12 Panel tải xuống nối dữ liệu thật; chặn URL hành động

- **Phụ thuộc:** 4.11 (210, 203). Phần chặn URL không phụ thuộc gì, làm sớm được.
- **Ước lượng:** 6 giờ.
- **File:** `shell-windows/src/main.fer`.
- **Thiết kế:**
  - 210 DlList = toàn bộ danh sách `[n u16]{id u32, name str, total i64, done i64, state u8, eta i32}`. Host thay hết cột `sh.dl_*` (main.fer:181-188) bằng dữ liệu nhận, thêm cột `dl_id: Vec<i64>`, `sh.dirty = true`. Không ghép tăng dần: danh sách ≤ 100 dòng, gửi lại hết là đơn giản và không lệch.
  - `eta` do dispatcher tính: `(total - done) * (now - dl_at) / max(done - done_at_start, 1)`; total chưa biết → −1, panel không hiện ETA.
  - Nút trên dòng panel (vẽ sẵn theo `dl_state`): tạm dừng/tiếp tục/hủy/thử lại/xóa khỏi danh sách → gửi `ns_tx` 203 `{dl_id[i], op}`. Mở file / mở thư mục chứa: `ShellExecuteW` với đường dẫn từ 210 (thêm trường `path str`). Bỏ `--demo-downloads` (:4801-4806) hoặc giữ chỉ cho chụp màn hình; lần đầu có 210 thì xóa dòng demo.
  - **Chặn URL hành động (lỗi 14):** `fer://xoa-lich-su` (:1845) và mọi `fer://` có tác dụng phụ chỉ chạy khi lệnh đến từ UI của trình duyệt (thanh địa chỉ, menu, phím tắt, nút trong trang `fer://` nội bộ). Thêm tham số `from_page: bool` vào `sh_navigate` / `sh_navigate_inner`; `sh_follow_link` (:2250-2270), `window.open`, `location=` và submit form của trang web truyền `true`. `from_page && url bắt đầu bằng "fer://"` và trang hiện tại không phải `fer://` → log `ferbrowser: block fer:// from page <url>`, bỏ qua. Ở kiến trúc nhiều process: renderer gửi điều hướng 106 (đợt 1) chứa `fer://` từ trang http(s) thì host cũng chặn như trên.
  - `fer://xoa-lich-su` thêm bước xác nhận: điều hướng tới trang hỏi "Xóa toàn bộ lịch sử?" với nút gửi `fer://xoa-lich-su?ok=<nonce>`; nonce sinh mỗi lần mở trang, host giữ, khớp mới xóa. Kể cả trang nội bộ bị lừa cũng không xóa được nếu không có nonce.

  `ponytail:` nonce chỉ giữ một giá trị trong RAM. Đủ cho một hành động phá hủy duy nhất hiện có.
- **Các bước:** chặn `fer://` từ trang + test → nonce xóa lịch sử → 210 → nút 203 → mở file/thư mục → bỏ demo.
- **Tham chiếu:** Chromium chặn trang web điều hướng tới `chrome://` (`CR:` chưa mở; ghi để tra lúc làm); Ladybird `about:` chỉ mở từ UI (chưa kiểm dòng).
- **Test:**
  - Tay: trang http cục bộ có `<a href="fer://xoa-lich-su">` → bấm, lịch sử còn nguyên, log có `block fer://`. Gõ `fer://xoa-lich-su` trên thanh địa chỉ → hiện trang hỏi; bấm đồng ý → xóa.
  - Tay: tải file 100 MB (G2) → panel hiện tiến độ, ETA, tạm dừng/tiếp tục/hủy chạy đúng; khởi động lại → dòng còn, trạng thái tạm dừng.
- **Xong khi:** hai ca tay qua; không còn dòng demo khi chạy thường.
- **Rủi ro:** bỏ sót một đường điều hướng từ trang (ví dụ `<meta refresh>`, `history.pushState` không điều hướng nên không sao). Liệt kê bằng grep `sh_navigate(` lúc làm và đánh dấu từng chỗ.

#### 4.13 storage.fer: StorageSvc cho localStorage

- **Phụ thuộc:** 4.1, 4.2.
- **Ước lượng:** 10 giờ.
- **File:** mới `shell-windows/src/storage.fer`; `profile.fer` (`storage_new`, `storage_shutdown`); host (163–166).
- **Thiết kế:**
  - Chạy trong host thread (4.8 gọi `storage_handle` trực tiếp). Lý do: thao tác nhỏ, chỉ ghi nối file; tránh thêm một thread và channel.
  - Cột trong `StorageSvc`: theo origin `o_name: Vec<String>`, `o_bytes: Vec<i64>`, `o_dirty: Vec<i32>`, `o_log_bytes: Vec<i64>`; theo cặp khóa `k_origin: Vec<i32>`, `k_key: Vec<String>`, `k_val: Vec<String>` (mục chết: `k_origin = -1`); theo đăng ký `s_rid: Vec<i64>`, `s_origin: Vec<i32>`.
  - File `storage\<hex SHA-256 16 ký tự đầu của origin>.log`, dòng đầu là origin. Mỗi thao tác ghi nối một dòng: `S\t<key>\t<val>`, `R\t<key>`, `C`, đã escape như cookies.txt. Ghi nối bằng helper win32 4.1 (`FILE_APPEND_DATA`), không `std::fs::append`.
  - Nạp lười: 163 StorageOpen `{origin}` lần đầu cho origin → đọc file, phát lại log. Khi `o_log_bytes > 2 × o_bytes + 64 KiB` → nén: ghi file mới chỉ gồm các `S` còn sống, `win_file_write_atomic`.
  - Quota `ST_QUOTA` = 5 MiB mỗi origin, tính bằng (độ dài UTF-16 của key + val) × 2 như trình duyệt khác. 164 vượt quota → không đổi gì, trả lỗi để renderer ném `QuotaExceededError`.
  - Ephemeral: không đọc, không ghi file; chỉ RAM.
  - sessionStorage không qua dịch vụ: ở lại renderer như hiện nay (webhost.fer `ss_keys`), mất khi renderer đổi. Đợt 2 đã giữ renderer theo tab nên chấp nhận được trong đợt 4.
  - 163 → trả 64 StorageSnapshot `[req u32][n u32]{key str, val str}` và đăng ký `rid` vào origin. 164 Set `{key, val, old_known u8}`, 165 Remove `{key}`, 166 Clear → áp dụng, ghi log, rồi gửi 65 StorageEvent `{key, old, new, url}` cho mọi rid khác đã đăng ký cùng origin. Không có reply cho renderer gửi (trừ lỗi quota: 65 với key rỗng và cờ lỗi tới chính rid đó).
  - `storage_unsubscribe(rid)` khi renderer chết (4.8). `storage_shutdown` không cần làm gì vì mọi ghi đã nối ngay; chỉ đóng handle.

  `ponytail:` ghi nối đồng bộ trong host thread. Đo ở G3; > 2 ms mỗi lần ghi thì chuyển sang thread riêng.
  `ponytail:` không có IndexedDB, không có quota chung theo site.
- **Các bước:** escape/log + phát lại + test → nén → quota → 163–166 → đăng ký/hủy đăng ký → ephemeral.
- **Tham chiếu:** `LB:` Hub giữ storage (ProcessArchitecture.md:25-56, đã kiểm); `SV:` storage thread (chưa mở dòng).
- **Test:** shell `storage_log_replay` (S, S, R, C, S → đúng một khóa); `storage_compact` (1000 lần set cùng khóa → file sau nén một dòng S); `storage_quota` (set 5 MiB + 1 → lỗi, dữ liệu cũ còn); `storage_vietnamese_key` (key `khóa`, val `giá trị` qua ghi/nạp).
- **Xong khi:** 4 test qua; G3 đạt.
- **Rủi ro:** hai process trình duyệt cùng profile ghi cùng log: đã chặn bằng lock file của 4.2.

#### 4.14 localStorage trong engine nói chuyện với StorageSvc

- **Phụ thuộc:** 4.7 (`sq_buf`, `net_svc_take_queued`), 4.13.
- **Ước lượng:** 8 giờ.
- **File:** `src/webhost.fer` (:2765 `web_storage_sync`, :2847 `web_storage_method`, getter 103/104, `web_page_pump`).
- **Thiết kế:**
  - Thêm vào WebHost: `ls_remote: i32`, `ls_loaded: i32`, `ls_origin: String`.
  - Lần đầu chạm `localStorage` (getter 103 hoặc `web_storage_method` với `local`): `ls_remote == 1 && ls_loaded == 0` → gửi 163 `{origin}` qua `net_svc_send`, chờ đồng bộ bằng `net_svc_wait_reply(.., 64, req)`, nạp snapshot vào `ls_keys`/`ls_vals`, `ls_loaded = 1`. Origin `"null"` hoặc `file:` → không gửi, dùng bộ nhớ cục bộ như cũ.
  - Ghi (121 setItem, 122 removeItem, 123 clear, và ghi thuộc tính trực tiếp đi qua `web_storage_sync` :2765): sau khi đổi `ls_*` như cũ, gửi 164/165/166 không chờ. `web_storage_sync` phát hiện khác biệt so với `ls_*` trước đó và gửi đúng thao tác.
  - Quota: kiểm cục bộ trước bằng cùng công thức với 4.13; vượt → ném `QuotaExceededError` (DOMException) ngay, không gửi. Dịch vụ vẫn kiểm lại.
  - `web_storage_pump(page)` gọi trong `web_page_pump` cạnh `web_host_net_drain` (4.8): lấy từng 65 trong `sq_buf` bằng `net_svc_take_queued`; áp vào `ls_*` và thuộc tính trực tiếp; dispatch sự kiện `storage` trên `window` với `key`, `oldValue`, `newValue`, `url`, `storageArea = localStorage`.
  - Chế độ local (`remote == 0`, test cũ và chạy không có host): giữ hành vi cũ.

  `ponytail:` snapshot nạp đồng bộ lần đầu; trang có localStorage lớn trả chậm lúc chạm đầu tiên. Nâng cấp: gửi 163 ngay khi commit để snapshot về sẵn.
- **Các bước:** field + nạp lười → gửi ghi → quota → pump + sự kiện `storage` → test.
- **Tham chiếu:** HTML Standard "storage event" (không có trong browser-refs); `LB:` WebContent gọi storage qua IPC đồng bộ (chưa mở dòng).
- **Test:** webhost `web_remote_storage_snapshot` (gửi trước 64 có `a=1` → `localStorage.getItem('a')` là `"1"`, đầu ra có một 163); `web_remote_storage_set_sends` (`localStorage.b='2'` → đầu ra có 164); `web_remote_storage_event` (gửi trước 65 → listener `storage` nhận đúng key/newValue). Test cũ `web_storage_cookie_geometry_observer` (:6653) qua.
- **Xong khi:** test qua; G3 đạt (hai tab cùng origin thấy sự kiện `storage`).
- **Rủi ro:** ghi thuộc tính trực tiếp chỉ thấy khi `web_storage_sync` chạy (lúc gọi method hoặc pump); trễ tối đa một vòng pump. Chấp nhận.

#### 4.15 perm.fer: PermStore, permissions.query, geolocation từ chối

- **Phụ thuộc:** 4.2, 4.7, 4.8.
- **Ước lượng:** 5 giờ.
- **File:** mới `shell-windows/src/perm.fer`; `src/webhost.fer` (:1692-1699, :5047, :5193-5198).
- **Thiết kế:**
  - `PermStore` cột `p_origin`, `p_name`, `p_state` (0 ask, 1 allow, 2 block). File `permissions.txt`, dòng `origin\tname\tstate`. `perm_open`, `sh_perm_save` (gọi khi đổi, `win_file_write_atomic`). Ephemeral: chỉ RAM.
  - 167 PermQuery `{req, name}` → `perm_handle` trả 66 `{req, state}`; tên không biết → 0. Host lấy origin từ `r_doc_origin` (4.8), không tin origin renderer gửi.
  - webhost: 921 `permissions.query({name})` → remote: 167 rồi `net_svc_wait_reply(.., 66, req)`, map 0/1/2 → `"prompt"`/`"granted"`/`"denied"`. Local: `"prompt"` như cũ.
  - `getCurrentPosition` / `watchPosition` đổi từ 902 sang mã mới 930: gọi callback lỗi (đối số 2) với `{code: 1, message: "User denied Geolocation"}` qua hàng microtask/timer 0 (không gọi đồng bộ). Không có callback lỗi → không làm gì. 902 vẫn là no-op cho `addEventListener`.
  - Không có hộp hỏi người dùng (ngoài phạm vi); trang `fer://cai-dat` (4.16) đặt trạng thái bằng tay.

  `ponytail:` không prompt; mọi quyền mặc định "prompt" nhưng thực tế bị từ chối. Nâng cấp: thanh hỏi dưới thanh địa chỉ, như Chromium.
- **Các bước:** PermStore + file → 167/66 → 921 remote → 930 geolocation → test.
- **Tham chiếu:** `LB:` Hub giữ permissions (ProcessArchitecture.md:25-56).
- **Test:** shell `perm_round_trip` (set/save/open); webhost `web_geo_denied_async` (callback lỗi chạy sau script, code 1); `web_remote_perm_query` (gửi trước 66 state 2 → `"denied"`).
- **Xong khi:** test qua.
- **Rủi ro:** thấp.

#### 4.16 Trang fer://cai-dat và chạy cổng

- **Phụ thuộc:** 4.11–4.15.
- **Ước lượng:** 6 giờ (3 giờ trang, 3 giờ chạy cổng G1–G4).
- **File:** `shell-windows/src/main.fer` (:2590-2592 thêm 9 vào `sh_menu_enabled`; `sh_menu_activate` :4075 mở `fer://cai-dat`; trang dựng như `fer://lich-su` :1933).
- **Thiết kế:** trang nội bộ, chỉ đọc/ghi qua lệnh `fer://cai-dat?...` có nonce như 4.12:
  - Thư mục tải xuống (hiện, đổi bằng hộp chọn thư mục `SHBrowseForFolderW`), gửi netsvc lệnh mới 214 SetDlDir.
  - Xóa dữ liệu duyệt web: cookie, cache, localStorage (từng mục) → lệnh 215 Clear `{mask}` tới netsvc (cookie, cache) và `storage_clear_all` (host).
  - Danh sách quyền theo origin: đổi 0/1/2, xóa.
  - Thông tin profile: đường dẫn, ephemeral hay không.

  `ponytail:` không có trang cài đặt giao diện/ngôn ngữ; chỉ dữ liệu.
- **Các bước:** bật menu 9 → trang tĩnh → 214/215 → quyền → chạy G1–G4, ghi số đo vào docs/REWRITE.md.
- **Tham chiếu:** main.fer:1933-1934 (trang nội bộ `fer://lich-su`, `fer://dau-trang`).
- **Test:** tay theo G1–G4 bên dưới; trang web có link `fer://cai-dat?clear=...` bị chặn (4.12).
- **Xong khi:** G1–G4 đạt, số đo ghi lại.
- **Rủi ro:** `SHBrowseForFolderW` cần COM khởi tạo (`CoInitializeEx`) trên host thread; kiểm lúc làm.

### Thứ tự làm và đường găng

| Task | Giờ | Phụ thuộc |
|---|---|---|
| 4.1 win32 helpers | 5 | — |
| 4.2 profile.fer | 8 | 4.1 |
| 4.3 CookieJar HttpOnly | 6 | — |
| 4.4 netipc.fer | 6 | — |
| 4.5 netsvc | 14 | 4.1, 4.3, 4.4 |
| 4.6 HTTP cache | 6 | 4.5 |
| 4.7 engine remote | 12 | 4.4 |
| 4.8 pump / host | 8 | 4.5, 4.7 |
| 4.9 document.cookie | 5 | 4.3, 4.7, 4.8 |
| 4.10 stream / probe | 10 | — |
| 4.11 download | 12 | 4.1, 4.5, 4.10 |
| 4.12 panel + chặn fer:// | 6 | 4.11 |
| 4.13 StorageSvc | 10 | 4.1, 4.2 |
| 4.14 localStorage engine | 8 | 4.7, 4.13 |
| 4.15 permissions | 5 | 4.2, 4.7, 4.8 |
| 4.16 cài đặt + cổng | 6 | 4.11–4.15 |
| **Tổng** | **127** | |

- Đường găng: 4.4 → 4.5 → 4.8 → 4.11 → 4.12 → 4.16 = 6 + 14 + 8 + 12 + 6 + 6 = **52 giờ**.
- Làm một người: 4.1, 4.3, 4.4, 4.10 trước (không phụ thuộc, có test riêng); phần chặn `fer://` của 4.12 làm ngay từ đầu vì là lỗi bảo mật, không cần gì khác.
- Song song được: nhánh storage (4.13 → 4.14) và nhánh tải (4.10 → 4.11) độc lập với 4.6, 4.9.

### Cổng của đợt

| Cổng | Đạt khi | Đo bằng |
|---|---|---|
| G1 cookie chung | Tab A chạy `document.cookie="x=1"`; tab B cùng site (renderer khác) đọc `document.cookie` thấy `x=1` trong ≤ 1 s. Đặt cookie HttpOnly từ server: script không thấy, request sau vẫn gửi. Khởi động lại: cookie còn. | Trang thử trên slowserver; log `ns save cookies`; `Get-Process` xác nhận hai pid renderer khác nhau. |
| G2 download | File 100 MB: tải xong, SHA-256 bằng file gốc; tạm dừng/tiếp tục giữa chừng vẫn đúng hash; hủy không để lại `.ferdownload`; tab không đổi trang khi điều hướng tới file tải. RAM browser tăng < 50 MB trong lúc tải. | `Get-FileHash -Algorithm SHA256`; `Get-ChildItem *.ferdownload`; `(Get-Process ferbrowser).WorkingSet64` trước/trong khi tải. |
| G3 localStorage | Đặt `localStorage.k='v'`, đóng trình duyệt, mở lại → `getItem('k') == 'v'`. Hai tab cùng origin: tab A ghi, tab B nhận sự kiện `storage`. Ephemeral: mở lại thì mất. Mỗi lần ghi < 2 ms. | Trang thử; log thời gian `storage_handle`. |
| G4 cache | Mở lại trang tĩnh có `Cache-Control: max-age` sau khi khởi động lại → log có `ns cache-hit`, slowserver không nhận request cho tài nguyên đó. `ns cache-save` < 300 ms với cache 4 MiB. | Log ferbrowser; log truy cập slowserver. |
| G5 an toàn | Renderer không có kết nối TCP; trang web không gọi được `fer://xoa-lich-su`; 162 sai origin bị từ chối. | `Get-NetTCPConnection -OwningProcess`; trang thử; log `ipc reject`, `block fer://`. |

### Rủi ro lớn và điều kiện dừng

- **Dispatcher là nút cổ chai một thread.** Mọi request đi qua `ns_main`. Nếu trang nặng (200 tài nguyên) chậm hơn chế độ cũ > 20 % ở gate đợt 1–3 → dừng, đo, xem xét cho worker tự giữ jar bản sao và chỉ báo delta (đã làm một phần ở 221).
- **Channel và `recv` chặn trong field struct qua `&mut` chưa chạy thử** (4.7). Nếu không chạy, đổi sang `try_recv` + `sleep(1)`; trên Windows `sleep(1)` = 15,6 ms nếu không gọi `timeBeginPeriod(1)`. Gọi nó một lần ở renderer; không được thì dừng và sửa Ferra (đợt F).
- **Bản sao jar ở 8 worker lệch nhau** trong khoảng giữa 222 và 221. Request song song có thể gửi cookie cũ vài ms. Chấp nhận; nếu gây lỗi đăng nhập thật thì chuyển cookie header về dispatcher cấp theo từng job.
- **Download phá vỡ giới hạn RAM**: phải chứng minh ở G2 rằng body không còn nằm trong RAM. Không đạt → dừng 4.12, sửa 4.10.
- **Điều kiện dừng đợt:** G1 hoặc G5 không đạt sau 2 lần sửa → không sang đợt 5; cookie chung và chặn mạng ở renderer là nền của site isolation.

### Sửa REWRITE.md

- Mục đợt 4 (roadmap): ghi rõ netsvc là thread trong process browser, không phải process riêng (Ladybird tách RequestServer thành process; ở đây chưa cần vì renderer đã không có mạng). Ghi lý do và đường nâng cấp.
- Thêm bảng message 60–66, 160–167, 201–225 (4.4) vào phần IPC; kind 113 đổi payload thành `{url, header}`.
- Danh sách file profile: `lock`, `state.txt`, `cookies.txt`, `cache.txt`, `downloads.txt`, `permissions.txt`, `storage\*.log`.
- Thêm vào "Ngôn ngữ Ferra cần gì": `std::fs` cần API đường dẫn Unicode (append, create_dir_all, remove_file hỏng trên Windows); `select` nhiều hơn 2 receiver; `timeBeginPeriod` hoặc sleep chính xác.
- Ghi lỗi 14 (`fer://` hành động gọi được từ trang web) vào bảng chẩn đoán như một lỗi bảo mật cần sửa sớm, không chờ đợt 4.
- Sửa trích dẫn cookie IPC Ladybird: `WebContentClient.ipc:204-206` (không phải 200-202).

---

# Kế hoạch thi công: Đợt 5 (bfcache, cô lập theo site, devtools) và Đợt F (ngôn ngữ Ferra)

Gốc: ferbrowser `aade22d`, ferra `1407b25` (2026-12-18). Viết ngày 2026-12-23. Giả định đợt 1–4 đã xong đúng như REWRITE.md.

## Quy ước đọc

- Đường dẫn trần (`src/webhost.fer:1730`, `shell-windows/src/main.fer:390`) thuộc repo ferbrowser.
- `FE:` là repo `ferra-lang/ferra`, ví dụ `FE:src/elf.rs:6510`, `FE:docs/SPEC.md:522`. Trình biên dịch viết bằng Ferra đang dùng là `FE:ferra-src-clean/` (`FE:README.md:255`).
- `JSON:` là `ferra-lang/json/src/lib.fer`.
- `LB:`, `SV:`, `CR:` dùng như trong REWRITE.md. `LDT:` là `LB:Libraries/LibDevTools/Actors/`. `CR:` dùng tên file phẳng trong `browser-refs/chromium-docs`.
- `REWRITE:n` là dòng n của `docs/REWRITE.md` tại aade22d.
- Các file do đợt 1–4 tạo chưa có ở aade22d: `host.fer`, `proc.fer`, `ipc.fer`, `ipcwin.fer`, `renderer.fer`, `history.fer`, `compositor.fer`, `netsvc.fer` (REWRITE:355-369, :120-121). Chỗ nào trích chúng thì ghi "theo REWRITE:n, chưa kiểm".
- REWRITE chưa đặt tên hàm mã hóa payload. Plan này tạm gọi là `ipc_put_u8/u16/u32/u64/i32/str` và `ipc_get_*(b: &Vec<u8>, pos: &mut i32)`. Nếu đợt 1 đặt tên khác thì đổi theo. Chuỗi trong payload là u32 độ dài rồi tới byte UTF-8 (REWRITE:103).

Cú pháp Ferra đã thử thật (dùng xuyên suốt plan):

- Không có `use`. Luôn gọi đủ đường dẫn: `std::net::TcpListener::bind(...)`, `ferbrowser::webdom::web_upper(...)` (giống `ferbrowser::bytes::byt_substr` ở `shell-windows/src/main.fer:4794`).
- Kênh: `let (tx, rx): (Sender<T>, Receiver<T>) = std::sync::mpsc::channel(4);`. `try_recv` trả `Option`. `Option<Struct>` có field i32/i64/String/Vec<u8> đi qua kênh được, và làm đối số của `std::thread::spawn` được.
- Giữ `TcpListener`/`TcpStream` trong struct theo kiểu "kênh-pool": struct có cặp `Sender<TcpListener>`/`Receiver<TcpListener>`; cần dùng thì `try_recv` lấy ra, dùng xong `send` trả lại (`src/net.fer:1036-1038`).
- Ghi field scalar qua hai tầng tham chiếu (`vm.host.x = v`) thì giá trị không được giữ (`src/webhost.fer:478-485`). Vì vậy mọi ghi field scalar của `WebHost` đi qua setter, ví dụ `web_host_set_i32(&mut vm.host, mã, v)` (:486; gọi mẫu :1376). Với cột `Vec` thì push và gán theo chỉ số trực tiếp được (`vm.host.tm_due[best] = ...`, :3972). Với struct mới ở shell: truyền `&mut host.dt` vào hàm, rồi trong hàm chỉ ghi một tầng (`dt.gen = dt.gen + 1`). Lỗi này đã sửa ở `FE:` e329d2e (có trong 1407b25, test `FE:tests/nested_mut_field.fer`), nên comment `src/webhost.fer:478-485` đã lỗi thời. Plan vẫn dùng setter: cách này đúng với mọi bản compiler.
- Không có `Box<struct>` và không có `Vec<struct>`. Danh sách nào cũng dùng mảng song song (SoA). Vec có `pop/insert/remove/swap_remove/truncate/clear` (`FE:docs/SPEC.md:523-525`).
- Không thấy hàm nào nhận `&mut String`. Hàm cần trả nhiều giá trị thì trả struct, ví dụ `EvalOut{kind, text}`. Out-param `&mut i32` thì có dùng (`src/tokenizer.fer:82`).
- Test: `ferra test [file.fer] [filter]` (`FE:src/main.rs:192`), chạy native trên Windows. Lệnh này ghi lại `ferra.lock` và `shell-windows/ferra.lock`, cả hai đều được track. Chạy xong thì `git checkout -- ferra.lock shell-windows/ferra.lock`.
- Build: `sh shell-windows/build.sh`, ra `shell-windows/target/ferbrowser.exe`.
- Python: `py` trên Windows (Git Bash), `python3` trên máy Linux.
- Đo: mốc in bằng `sh_log_t` theo dạng `ferbrowser: t=<ms> <mốc> ...` (`shell-windows/src/main.fer:390-396`). Trong awk: `$2` là `t=N`, `$3` là tên mốc.
- Cờ dòng lệnh hiện parse ở `shell-windows/src/main.fer:4783-4801`. Cờ mới đặt cùng chỗ (hoặc chỗ đợt 1 dời tới).

Mốc log mới của đợt 5: `bf-store`, `bf-skip`, `bf-frozen`, `bf-evict <lý do>`, `bf-restore-start`, `bf-restore-present`, `frame-attach`, `frame-detach`, `frame-crash`, `dt-listen`, `dt-listen-fail`, `dt-client`, `dt-client-closed`, `dt-unknown <to> <type>`, `sandbox-job`, `sandbox-job-noui`, `sandbox-job-off`, `sandbox-token-off`, `sandbox-selftest`, `title` (chỉ in khi có `--log-title`).

## Đợt 5: bfcache, cô lập theo site, devtools

### Mục tiêu và phạm vi

- bfcache: khi rời trang, giữ renderer cũ ở trạng thái đóng băng. Back/Forward về đúng document đó thì Resume, không tải lại. Giữ tối đa 3 renderer, TTL 600 s, đuổi theo LRU. Renderer đang đóng băng mà cần chạy JS thì bị đuổi.
- Cô lập theo site: mỗi iframe có `src` http/https/file chạy trong renderer riêng (OOPIF). Cha giữ chỗ bằng item `DL_SUBFRAME`. Browser hợp thành ảnh, định tuyến input và chuyển `postMessage`. Tùy chọn 5.12: mỗi site một process.
- Devtools: server Firefox RDP ở `127.0.0.1:6000`, bật bằng cờ `--devtools`. about:debugging kết nối được, xem được console.log, chạy được `1+1` và xem được cây DOM. Tùy chọn cuối: sandbox Windows gồm job object và restricted token.
- Ngoài phạm vi: bfcache cho trang có iframe. `contentDocument` (luôn null), `frames[i]`. Structured clone (thay bằng JSON). `target=_top/_parent`. Joint history cho iframe. Thuộc tính `sandbox`/`allow`. iframe `srcdoc`, `about:blank`, `data:` (chỉ vẽ ô trắng). Debugger, network, style editor, sửa DOM, inspect bên trong iframe. Khóa win32k.

### Hiện trạng code liên quan

| Chỗ | file:dòng (đã mở) | Đang làm gì | Đợt 5 đụng gì |
|---|---|---|---|
| iframe là phần tử replaced | `src/layout.fer:505-515` (iframe ở :514), :704-706 | Hộp rỗng, mặc định 300×150 | Không sửa, chỉ dùng kích thước hộp |
| UA style của iframe | `src/style.fer:1043` | Chỉ có `display: inline-block`, không có viền | Kích thước item = kích thước nội dung |
| Vẽ placeholder | `src/paint.fer:161-166` | Push item kind 2, kèm nhãn | iframe chuyển sang kind 6 `DL_SUBFRAME` |
| Cột DisplayList | `src/paint.fer:19-36` (comment kind :20, `extra` :35), `pai_push` :64-66 (private) | Kind 0..4; kind 5 = ảnh nền (:142, raster :861-866) | Thêm kind 6 |
| Raster | `src/paint.fer:838-890` (kind 2 ở :870), `pai_placeholder` :996-1004 | Vẽ iframe thành khung xám có nhãn | Thêm nhánh kind 6 cho chế độ chụp PNG |
| DOM | `src/dom.fer:13-15` (kind), :23-40 (`Document`), `dom_subtree` :205-227, `dom_by_tag` :246, `dom_by_id` :260, `dom_contains` :479 | Arena SoA, id không bao giờ bị xóa | Duyệt iframe; snapshot cho devtools |
| window/self/top/parent/frames | `src/webhost.fer:1730-1742` | Tất cả là global của chính trang | `parent`/`top` thành proxy khi trang là frame |
| `window.name` | `src/webhost.fer:1759` | Luôn "" | Đặt theo FrameAttach |
| `postMessage` | `src/webhost.fer:1761-1762` (code 91), :4864-4866 | No-op, trả undefined | Code 91 gửi cho chính mình; code 940 cho proxy |
| MessageEvent | `web_make_message_event` `src/webhost.fer:7365`; mẫu giao :7497-7510 | Chỉ worker dùng | Dùng lại cho postMessage giữa các frame |
| contentWindow | Chưa có accessor. Số cuối đang dùng là 236/237 (`src/webhost.fer:1471-1479`, `src/webdom.fer:2305-2308`) | | Thêm 238/239 |
| `window.opener` | `src/webdom.fer:1819-1821` | Luôn null | Lý do chặn `BF_OPENER` không bao giờ bật |
| `history.length` | `src/webdom.fer:1647-1656` (code 130) | Hằng 1 | Đọc `hist_len` |
| `document.hidden` / `visibilityState` | `src/webdom.fer:2549-2554` (code 81/82) | Cố định false / "visible" | Đọc `page_hidden` |
| Danh sách kiểu sự kiện | `web_event_types` `src/webdom.fer:753-756`; on* của body :883-895 | Chưa có pageshow/pagehide/visibilitychange/freeze/resume | Thêm vào |
| Listener | `src/webhost.fer:126-132`; mẫu duyệt :5810-5818 | `ev_target` -2 là window; `ev_flags` 8 là đã gỡ | Kiểm listener `unload` |
| Timer | `src/webhost.fer:133-143`; `web_schedule` :3827-3845 | `tm_due` tính bằng ms đơn điệu; `tm_kind` 2 là XHR | Dời `tm_due` khi Resume; lý do chặn XHR |
| fetch | `src/webhost.fer:4349`, :4452, :4473 | Chạy đồng bộ, không có request treo | Không cần chặn bfcache vì fetch |
| Bắn sự kiện | `web_make_event` `src/webdom.fer:913-918`, `web_dispatch_event` :975-1000, `web_fire` :1154-1159 | | Dùng cho pageshow/pagehide |
| `ready_state` | `src/webhost.fer:39`; gán ở :1376, :5721, :5737 qua setter mã 1 | 0 loading, 1 interactive, 2 complete | Lý do chặn `BF_NOT_LOADED` |
| Sự kiện load | `src/webhost.fer:5737-5745` | readystatechange, load, microtask | Bắn thêm pageshow(false) |
| Bơm vòng sự kiện | `web_page_pump` `src/webhost.fer:6263`, `web_pump` :3905 | | Không gọi khi đang đóng băng |
| Setter của host | `src/webhost.fer:478-485`; set i32 :486 (mã 1..49); push i32 :612 (tới 55); push string :680 (tới 36) | | Mã set mới 50–54 |
| WebPage | `src/webhost.fer:5865-5885`; dựng ở :5904 và :6088 | Không có `no_store` | Thêm field `no_store` |
| Page của loader | `src/loader.fer:28-45`; dựng ở :594 | | Thêm field `no_store` |
| Hàm WebPage cho shell | `src/webhost.fer:6263-6317` (`web_page_mutations` :6271, `web_page_take_nav_url` :6278, `web_page_node_*` :6286-6314) | Shell đọc trang qua các hàm này | Thêm hàm mới cùng kiểu |
| Console | `src/js.fer:292-293`; `src/jsbuiltins.fer:670-687` (mọi mức đều là id 1600); `src/jsbuiltin3.fer:1864-1899`; 13 chỗ push trong `src/webhost.fer` (:999 … :7424) | Một bộ đệm chuỗi, không phân mức | Thêm mức |
| Eval | `js_run` `src/jshost.fer:35`; `js_eval_describe` :62-72; `js_console_drain` :118-127 | | Eval từ devtools |
| Origin / site | `cmp_origin` `src/compat.fer:18-28`, `cmp_same_origin` :33-40; `web_origin` `src/webdom.fer:1856` | Có origin, chưa có site | Thêm `cmp_site` |
| Socket | `src/net.fer:1036-1038` (kênh-pool), :1288 | | Mẫu cho devtools |
| Win32 | `shell-windows/src/win32.fer:3` (không có FFI), `win_call` :323 (≤ 12 đối số), `win_call0..5` :359-400 | | Job/token (5.17) |
| Log | `sh_log_t` `shell-windows/src/main.fer:390-396` | | Mốc mới |
| Gói json | Không có trong `ferra.toml` lẫn hai file lock | | Thêm dep cho devtools |
| host/renderer/IPC | Chưa có ở aade22d (REWRITE:355-369, :374-416) | | Mọi task đều đụng |

### Danh sách task

Nhóm A là bfcache (5.1–5.5). Nhóm B là cô lập theo site (5.6–5.12). Nhóm C là devtools (5.13–5.16). Nhóm D là sandbox, tùy chọn (5.17).

#### 5.1 Message IPC mới và codec

- **Phụ thuộc:** không (cần `ipc.fer` của đợt 1).
- **Ước lượng:** 6 giờ
- **File:**
  - Sửa `shell-windows/src/ipc.fer` (theo REWRITE:355-369, chưa kiểm): thêm hằng kind, struct, cặp `ipc_enc_*` / `ipc_dec_*`.
  - Sửa payload của 102 `NavResponseStarted` (REWRITE:452-469).
- **Thiết kế:**
  - Kind B→R lấy dải 40–47, kind R→B lấy dải 140–147. Đợt 1 dùng 1–10 và 101–116 (REWRITE:437-469). Phần ở giữa để dành cho đợt 2–4. Nếu đợt 2–4 đã dùng trùng thì dời cả khối, chỉ phải sửa hằng.

    | Kind | Tên | Chiều | Payload (little-endian, chuỗi = u32 độ dài + UTF-8) |
    |---|---|---|---|
    | 40 | `Freeze` | B→R | rỗng |
    | 41 | `Resume` | B→R | `history_index u32, history_len u32, nav_start_ms u64` |
    | 42 | `FrameAttach` | B→R | `frame_id u32, parent_frame_id u32 (0 = top), top_frame_id u32, name str` |
    | 43 | `FrameCreated` | B→R | `node i32, frame_id u32` (gửi cho renderer cha) |
    | 44 | `FrameLoaded` | B→R | `node i32` (gửi cho renderer cha) |
    | 45 | `PostMessage` | B→R | `source_frame_id u32, source_origin str, data_json str` |
    | 46 | `EvalJs` | B→R | `req_id u32, source str` |
    | 47 | `GetDomTree` | B→R | `req_id u32` |
    | 140 | `Frozen` | R→B | `ok u8, reasons u32` |
    | 141 | `BfcacheEvict` | R→B | `kind u16` (kind của message khiến phải đuổi) |
    | 142 | `FrameSync` | R→B | `count u16`, rồi mỗi mục: `node i32, w u32, h u32, src str, name str` |
    | 143 | `PostMessageSend` | R→B | `target_frame_id u32, target_origin str, data_json str` |
    | 144 | `ConsoleMessage` | R→B | `level u8 (0 log, 1 info, 2 warn, 3 error, 4 debug), ts_ms u64 (epoch), text str` |
    | 145 | `EvalResult` | R→B | `req_id u32, kind u8, text str` |
    | 146 | `DomTree` | R→B | `req_id u32, n u32`, rồi mỗi node: `id i32, parent i32, kind u8, name str, value str, nattrs u16`, rồi `nattrs` cặp `(str, str)` |
    | 147 | `DomMutated` | R→B | rỗng. Gửi tối đa một lần sau mỗi 146 (5.16) |
    | 102 | `NavResponseStarted` (sửa) | R→B | Thêm `no_store u8` vào cuối payload cũ. Bộ giải mã gặp payload cũ (thiếu byte này) thì coi là 0 |

  - `kind` của `EvalResult`: 0 số (text là `js_num_to_string`), 1 chuỗi, 2 true, 3 false, 4 undefined, 5 null, 6 NaN, 7 Infinity, 8 -Infinity, 9 object (text là `js_inspect`), 10 exception (text là thông báo lỗi).
  - Struct (field nào cũng một slot hoặc là Vec; field `ok` = giải mã thành công):

    ```fer
    pub struct ResumeMsg { ok: bool, history_index: i32, history_len: i32, nav_start_ms: i64 }
    pub struct FrameAttachMsg { ok: bool, frame_id: i32, parent_frame_id: i32, top_frame_id: i32, name: String }
    pub struct NodeFrameMsg { ok: bool, node: i32, frame_id: i32 }            // 43, 44 (44: frame_id = 0)
    pub struct PostMsg { ok: bool, frame_id: i32, origin: String, data: String } // 45 (nguồn), 143 (đích)
    pub struct ReqMsg { ok: bool, req_id: i32, kind: i32, text: String }       // 46, 47, 145
    pub struct FrozenMsg { ok: bool, frozen: bool, reasons: i32 }
    pub struct FrameSyncMsg { ok: bool, node: Vec<i32>, w: Vec<i32>, h: Vec<i32>,
                              src: Vec<String>, name: Vec<String> }
    pub struct ConsoleMsg { ok: bool, level: i32, ts: i64, text: String }
    pub struct DomTreeMsg { ok: bool, req_id: i32, id: Vec<i32>, parent: Vec<i32>, kind: Vec<i32>,
                            name: Vec<String>, value: Vec<String>, attr_first: Vec<i32>,
                            attr_count: Vec<i32>, attr_name: Vec<String>, attr_value: Vec<String> }
    ```

  - Hàm: `ipc_enc_resume(i: i32, n: i32, t: i64) -> Vec<u8>`, `ipc_dec_resume(b: &Vec<u8>) -> ResumeMsg`. Các kind còn lại làm tương tự: `_frame_attach`, `_node_frame`, `_post`, `_req`, `_frozen`, `_evict`, `_frame_sync`, `_console`, `_dom_tree`. Kind có payload rỗng thì gửi `Vec<u8>` rỗng.
  - Hằng giới hạn: `FRAME_SYNC_MAX = 64`, `FRAME_STR_MAX = 8192`, `DOM_TREE_MAX = 20000`, `POST_DATA_MAX = 1048576`, `CONSOLE_TEXT_MAX = 65536`, `EVAL_SRC_MAX = 1048576`. Bên gửi tự cắt chuỗi console bằng `ferbrowser::bytes::byt_substr(s, 0, max)` (`src/bytes.fer:119`; ký tự bị cắt giữa chừng thành U+FFFD, nên kết quả luôn là UTF-8 hợp lệ) và bỏ postMessage quá cỡ. Bên nhận vượt giới hạn thì trả `ok = false`.
  - Bỏ `BfcacheEligibility` (REWRITE:323), thay bằng `Frozen{ok, reasons}`. Lý do: eligibility thay đổi sau commit (gắn listener, mở XHR). Tính lúc Freeze mới đúng, lại bớt được một message.
  - Host gửi `FrameAttach` cho mọi renderer, kể cả top (khi đó `parent_frame_id = 0`). Thứ tự: sau `Init`, trước `Navigate`.
- **Các bước:**
  1. Thêm hằng `MSG_FREEZE = 40` … `MSG_DOM_MUTATED = 147`.
  2. Thêm các struct ở trên.
  3. Viết enc/dec. Mọi lần đọc đều kiểm `pos + n <= len`; sai thì trả `ok = false`, không panic.
  4. Thêm `no_store` vào 102.
  5. Ở vòng dispatch của host và renderer (đợt 1), kind lạ thì bỏ qua và không panic.
- **Tham chiếu:** REWRITE:103 (khung), REWRITE:437-469 (kind đợt 1).
- **Test:** (`ferra test shell-windows/src/ipc.fer ipc_`)
  - `ipc_roundtrip_resume`: `(3, 5, 1734567890123)` → giải mã ra đúng ba giá trị, `ok` true.
  - `ipc_roundtrip_frame_sync`: hai mục, mục 2 có `name = "é"` → giống hệt từng byte.
  - `ipc_roundtrip_dom_tree`: 3 node, node 2 có 1 thuộc tính → đúng `attr_first/count/name/value`.
  - `ipc_dec_truncated`: cắt 1 byte cuối payload của mọi kind có payload → `ok` false. Thêm trường hợp `FrameSync` có `count = 65` → `ok` false.
- **Xong khi:** 4 test pass. Mỗi kind mới có cặp enc/dec.
- **Rủi ro:** Trùng số kind với đợt 2–4. Cách lùi: dời khối, vì chỉ phải sửa hằng.

#### 5.2 Engine: pageshow/pagehide, ẩn trang, lý do chặn

- **Phụ thuộc:** không
- **Ước lượng:** 5 giờ
- **File:**
  - `src/webhost.fer`:
    - Struct `WebHost` (:31): thêm `page_hidden: i32` và `hist_len: i32`. Khởi tạo bằng 0 và 1 ở chỗ dựng host (quanh :330-340).
    - `web_host_set_i32` (:486): thêm mã 50 (`page_hidden`) và 51 (`hist_len`).
    - Sau dòng :5741 (`net_trace("load-fired")`): bắn pageshow(false).
    - Thêm hàm mới cạnh `web_page_pump` (:6263).
  - `src/webdom.fer`:
    - `web_event_types` (:753-756): thêm `pageshow pagehide visibilitychange freeze resume`.
    - Ánh xạ on* của body lên window (:883-895): thêm `pageshow`, `pagehide`.
    - Code 81/82 (:2549-2554): đọc `page_hidden`.
    - Code 130 (:1647-1656): trả `js_num(vm.host.hist_len as f64)`.
  - `src/loader.fer`: `Page` (:28-45) thêm `no_store: bool`. Chỗ dựng (:594) đặt bằng `css_find(&css_lower(&net_header(&resp, "cache-control")), "no-store", 0) >= 0` (`net_header` ở `src/net.fer:127`).
  - `src/webhost.fer`: `WebPage` (:5865-5885) thêm `no_store: bool`. Ở :5904 (trang dựng từ HTML) đặt false. Ở :6088 lấy `loaded.no_store`.
- **Thiết kế:**

  ```fer
  pub const BF_UNLOAD: i32 = 1;       // có listener unload còn sống trên window
  pub const BF_OPENER: i32 = 4;       // dự trữ: opener luôn null (webdom.fer:1819-1821)
  pub const BF_SOCKET: i32 = 8;       // dự trữ: chưa có WebSocket
  pub const BF_FETCH: i32 = 16;       // XHR đang chờ: tm_kind == 2 && tm_active != 0
  pub const BF_NOT_LOADED: i32 = 32;  // ready_state < 2
  // Bit 2, 64.. 4096 dành cho lý do cấp host (5.4).

  pub fn web_fire_page_transition(vm: &mut JsVm, ty: &str, persisted: bool) {
      let ev = web_make_event(&mut *vm, ty, false, false, true);
      web_value(&mut *vm, ev, "persisted", &js_bool(persisted));
      web_dispatch_event(&mut *vm, -2, ev);
  }
  fn web_freeze_vm(vm: &mut JsVm)                      // pagehide(true) → hidden → visibilitychange → freeze
  fn web_resume_vm(vm: &mut JsVm, hist_len: i32, frozen_ms: f64)
  fn web_bf_reasons_vm(vm: &JsVm) -> i32
  pub fn web_page_freeze(page: &mut WebPage) { web_freeze_vm(&mut page.vm); }
  pub fn web_page_resume(page: &mut WebPage, hist_len: i32, frozen_ms: f64) { web_resume_vm(&mut page.vm, hist_len, frozen_ms); }
  pub fn web_page_bf_block_reasons(page: &WebPage) -> i32 { return web_bf_reasons_vm(&page.vm); }
  ```

  - `web_freeze_vm`:
    1. `web_fire_page_transition(vm, "pagehide", true)`.
    2. `web_host_set_i32(&mut vm.host, 50, 1)`.
    3. `web_fire(vm, 0, "visibilitychange", true, false)`.
    4. `web_fire(vm, 0, "freeze", false, false)`.
    5. `web_drain_microtasks(vm)` (:3883).
  - `web_resume_vm`:
    1. Duyệt timer: `if vm.host.tm_active[i] != 0 { vm.host.tm_due[i] = vm.host.tm_due[i] + frozen_ms; }`. Ghi trực tiếp như :3972. Nhờ vậy setInterval không dồn cục sau khi Resume.
    2. `web_host_set_i32(&mut vm.host, 51, hist_len)`.
    3. `web_fire(vm, 0, "resume", false, false)`.
    4. Set mã 50 = 0, rồi bắn `visibilitychange`.
    5. `web_fire_page_transition(vm, "pageshow", true)`.
    6. Drain microtask.
  - `web_bf_reasons_vm`:
    - Duyệt listener như mẫu :5810-5818: `ev_target[e] == -2 && ev_type[e].clone() == "unload" && (ev_flags[e] & 8) == 0` → `BF_UNLOAD`.
    - Duyệt timer: `tm_kind[i] == 2 && tm_active[i] != 0` → `BF_FETCH`.
    - `vm.host.ready_state < 2` → `BF_NOT_LOADED`.
  - Thứ tự sự kiện theo Chromium: pagehide → visibilitychange(hidden) → freeze; khi khôi phục: resume → visibilitychange(visible) → pageshow(persisted).
  - ponytail: `history.length` chỉ đúng sau Resume. Điều hướng thường vẫn ra 1. Nâng cấp: thêm `history_len` vào payload `Navigate` (3).
- **Các bước:**
  1. Thêm field, setter, khởi tạo.
  2. Sửa 4 chỗ trong webdom.
  3. Viết 6 hàm.
  4. Bắn pageshow(false) sau load.
  5. Thêm `no_store` vào hai struct.
  6. Viết test.
- **Tham chiếu:** `CR:page_lifecycle_state_manager.cc:113-140`, `:228-244` (thứ tự freeze/resume). `CR:local_dom_window.cc:1027-1033` (pageshow persisted). REWRITE:331-335.
- **Test:** (`ferra test src/webhost.fer web_bf_`; dựng trang bằng `web_test_page` như :6473-6483)
  - `web_bf_pageshow_persisted`: trang ghi `e.persisted` của mỗi pageshow vào mảng `log`. Gọi `web_page_freeze`, rồi `web_page_resume(&mut p, 1, 0.0)`. Eval `log.join('|')` → `"false|true"`.
  - `web_bf_hidden_after_freeze`: sau freeze, `document.hidden + '|' + document.visibilityState` → `"true|hidden"`. Sau resume → `"false|visible"`.
  - `web_bf_block_unload`: trang có `addEventListener('unload', function(){})` → `reasons & 1 != 0`. Trang không có → `0`.
  - `web_bf_block_not_loaded`: `web_host_set_i32(&mut p.vm.host, 1, 0)` → `reasons & 32 != 0`.
  - `web_bf_timer_shift`: `setTimeout(f, 1000)`, đọc `tm_due[0]`. Resume với `frozen_ms = 5000.0` → `tm_due[0]` tăng đúng 5000.
  - `web_bf_history_length`: resume với `hist_len = 3` → eval `history.length` → `"3"`.
- **Xong khi:** 6 test pass. Mọi test `web_` cũ vẫn pass.
- **Rủi ro:** Trang tự chặn bằng `beforeunload`/`pagehide` rồi mở XHR mới. 5.3 tính lại lý do sau khi freeze nên vẫn bắt được.

#### 5.3 Renderer: Freeze, Frozen, Resume, đuổi

- **Phụ thuộc:** 5.1, 5.2
- **Ước lượng:** 8 giờ
- **File:**
  - Sửa `shell-windows/src/renderer.fer`: vòng lặp `renderer_main` (REWRITE:492-502, chưa kiểm). Struct trạng thái renderer của đợt 1 (tên chưa kiểm, dưới đây gọi tạm là `Rnd`) thêm field.
  - Parse cờ debug trong `renderer_main`.
- **Thiết kế:**

  ```fer
  // thêm vào Rnd
  frozen: bool, frozen_at: f64, evict_sent: bool,
  vp_saved: bool, vp_w: i32, vp_h: i32,
  debug_freeze_sleep_ms: i32,

  pub fn rnd_frozen_allows(kind: i32) -> bool {
      return kind == 41 || kind == 10 || kind == 9 || kind == 5 || kind == 2;
  }
  fn rnd_on_freeze(r: &mut Rnd)
  fn rnd_on_resume(r: &mut Rnd, m: &ResumeMsg)
  ```

  - Lúc đóng băng chỉ nhận: `Resume` (41), `Shutdown` (10), `Ping` (9, trả `Pong`), `SetViewport` (5, chỉ lưu lại, áp khi Resume), `CookieSnapshot` (2, cập nhật jar).
  - Kind khác gửi tới (ví dụ 3, 6, 45, 46) nghĩa là cần JS. Renderer gửi `BfcacheEvict{kind}` một lần duy nhất, rồi bỏ message đó.
  - Cờ `--debug-freeze-sleep-ms=<n>`: host chép vào dòng lệnh renderer, cùng chỗ truyền handle pipe (REWRITE:102).
- **Các bước:**
  1. `rnd_on_freeze`:
     - `r1 = ferbrowser::webhost::web_page_bf_block_reasons(&r.page.wp)`. Nếu `r1 != 0` thì gửi `Frozen{0, r1}` rồi dừng; trang vẫn chạy, host sẽ Shutdown nó.
     - Gọi `web_page_freeze(&mut r.page.wp)`, rồi tính lại `r2`. Nếu `r2 != 0` thì gửi `Frozen{0, r2}`.
     - Ngược lại: `r.frozen = true`, `r.frozen_at = ferbrowser::webhost::web_now_ms()`, `r.evict_sent = false`. Nếu có `debug_freeze_sleep_ms` thì `Sleep(n)`. Cuối cùng gửi `Frozen{1, 0}`.
  2. Trong vòng lặp, sau khi đọc được một frame:
     - Nếu `r.frozen && !rnd_frozen_allows(kind)`: gửi 141 nếu chưa gửi, rồi `continue`.
     - Nếu `r.frozen && kind == 5`: lưu `vp_w/vp_h`, `vp_saved = true`, rồi `continue`.
  3. Khi `r.frozen`: không gọi `web_page_pump`, không render, chỉ `Sleep(8)`. ponytail: thăm dò 8 ms. Nâng cấp: chờ trên handle bằng `wait_any` (F.3a).
  4. `rnd_on_resume`:
     - `web_page_resume(&mut r.page.wp, m.history_len, web_now_ms() - r.frozen_at)`.
     - `r.frozen = false`.
     - Nếu `vp_saved` thì áp viewport như nhánh kind 5 của đợt 1.
     - Đánh dấu dirty và đặt `last_frame = 0` để vẽ khung ngay.
     - ponytail: bỏ qua `history_index` và `nav_start_ms`. Nâng cấp: dùng `nav_start_ms` cho Navigation Timing khi có.
- **Tham chiếu:** REWRITE:324-335. `CR:page_lifecycle_state_manager.cc:113-140`. `CR:local_frame.cc:1356-1395` (đuổi khi frame đóng băng phải chạy JS).
- **Test:**
  - Unit `rnd_frozen_whitelist`: 41/10/9/5/2 → true; 3/6/45/46 → false.
  - Tay: chạy với `--debug-bf-poke` (5.4). Kỳ vọng log có `bf-evict js-needed kind=46`, và lần Back sau đó tải lại bình thường (không có `bf-restore-start`).
- **Xong khi:** Test pass. Renderer đóng băng dùng CPU 0% trong Task Manager. Kịch bản tay đúng.
- **Rủi ro:** Handler pagehide của trang chạy lâu. Host có timeout 3 s (5.4) nên vẫn kill được.

#### 5.4 Host: kho bfcache, lưu, khôi phục, đuổi

- **Phụ thuộc:** 5.1, 5.3
- **Ước lượng:** 10 giờ
- **File:**
  - Tạo `shell-windows/src/bfcache.fer` (logic thuần, có test).
  - Sửa `shell-windows/src/proc.fer`: thêm kho `RendSlots`.
  - Sửa `shell-windows/src/host.fer` (chưa kiểm): xử lý 103 `NavCommitted` (REWRITE:478), Back/Forward (REWRITE:479), vòng poll; thêm cột cho kho Tab (REWRITE:418-420).
  - Sửa `shell-windows/src/main.fer`: thêm `mod bfcache;` và các cờ.
- **Thiết kế:**

  ```fer
  // bfcache.fer
  pub const BF_MAX: i32 = 3;
  pub const BF_TTL_MS: f64 = 600000.0;
  pub const BF_FREEZE_ACK_MS: f64 = 3000.0;
  pub const BF_FREEZING: i32 = 1;
  pub const BF_FROZEN: i32 = 2;
  // Lý do cấp host. Không trùng bit với lý do của renderer (5.2: 1, 4, 8, 16, 32).
  pub const BF_NO_STORE: i32 = 2;
  pub const BF_NOT_HTTP: i32 = 64;        // không phải http/https
  pub const BF_STATUS: i32 = 128;         // http(s) và status != 200
  pub const BF_ERROR_PAGE: i32 = 256;     // trang lỗi, sad-tab, fer://
  pub const BF_NOT_GET: i32 = 512;
  pub const BF_SUBFRAMES: i32 = 1024;     // có iframe
  pub const BF_SHARED_PROCESS: i32 = 2048; // 5.12: process dùng chung
  pub const BF_REPLACED: i32 = 4096;      // entry không còn trong history (replace/reload)

  pub struct BfCache {
      tab: Vec<i32>, doc_id: Vec<i32>, slot: Vec<i32>, state: Vec<i32>,
      stored_ms: Vec<f64>, url: Vec<String>,       // url lúc đóng băng
  }
  pub fn bf_new() -> BfCache
  pub fn bf_host_block_reasons(url: &str, status: i32, no_store: bool, is_error: bool,
                               is_get: bool, n_subframes: i32, shared_proc: bool,
                               in_history: bool) -> i32
  pub fn bf_find(c: &BfCache, tab: i32, doc_id: i32) -> i32   // chỉ số, -1 nếu không có
  pub fn bf_find_slot(c: &BfCache, slot: i32) -> i32
  pub fn bf_victim(c: &BfCache) -> i32                        // stored_ms nhỏ nhất, -1 nếu rỗng
  pub fn bf_insert(c: &mut BfCache, tab: i32, doc_id: i32, slot: i32, url: &str, now: f64) // state = BF_FREEZING
  pub fn bf_mark_frozen(c: &mut BfCache, i: i32)
  pub fn bf_expired(c: &BfCache, now: f64) -> i32
  //   FREEZING mà now - stored_ms > BF_FREEZE_ACK_MS, hoặc mục nào có now - stored_ms > BF_TTL_MS
  pub fn bf_expire_reason(c: &BfCache, i: i32) -> String     // "freeze-timeout" | "ttl"
  pub fn bf_remove(c: &mut BfCache, i: i32) -> i32            // swap_remove mọi cột, trả slot
  pub fn bf_prune(c: &BfCache, tab: i32, live_docs: &Vec<i32>) -> i32
  //   chỉ số mục đầu tiên của tab có doc_id không nằm trong live_docs, -1 nếu không có

  // proc.fer: kho renderer chung cho top, frozen và frame. Chỉ số ô ổn định.
  pub const RS_FREE: i32 = -1;
  pub const RS_SPARE: i32 = 0;
  pub const RS_TOP: i32 = 1;
  pub const RS_FROZEN: i32 = 2;
  pub const RS_FRAME: i32 = 3;
  pub struct RendSlots {
      pid: Vec<i32>, hproc: Vec<i64>, pipe_to: Vec<i64>, pipe_from: Vec<i64>,
      shm: Vec<i64>, shm_addr: Vec<i64>, shm_bytes: Vec<i64>, frame_event: Vec<i64>,
      crash_count: Vec<i32>, role: Vec<i32>, owner: Vec<i32>,    // owner = tab id
  }
  pub fn rs_new() -> RendSlots
  pub fn rs_put(s: &mut RendSlots, p: &RendererProc, role: i32, owner: i32) -> i32 // dùng lại ô RS_FREE
  pub fn rs_take(s: &mut RendSlots, i: i32) -> RendererProc                       // ô thành RS_FREE
  pub fn rs_get(s: &RendSlots, i: i32) -> RendererProc
  ```

  - Field của `RendererProc` lấy đúng như REWRITE:386-393. Nếu đợt 1 đã giữ renderer theo mảng song song thì kho đó chính là `RendSlots`, chỉ cần thêm cột `role` và `owner`.
  - Cột mới của kho Tab: `doc_status`, `doc_no_store`, `doc_error`, `doc_is_get`, `pending_status`, `pending_no_store`, `bf_restoring` (doc id, -1 nếu không), `frame_id` (frame id của top, dùng ở 5.8).
  - Lấy `pending_status`/`pending_no_store` từ 102. Đến 103 thì chép sang `doc_*`.
  - Cờ của `BrowserHost`: `disable_bfcache: bool` (`--disable-bfcache`), `debug_bf_poke: bool` (`--debug-bf-poke`), `log_title: bool` (`--log-title`). Chỉ ghi các cờ này lúc khởi động.
- **Các bước:**
  1. Viết `bfcache.fer` và test của nó.
  2. Viết `RendSlots`. Mọi renderer (top, frozen, frame) đều vào kho này.
  3. Viết `host_retire(h, t, p, doc_id, url, in_history)`, thay cho bước "Shutdown + kill renderer cũ" ở REWRITE:478:
     - Nếu có `--disable-bfcache` thì Shutdown + kill như cũ.
     - Tính `r = bf_host_block_reasons(...)`; `n_subframes` lấy từ FrameTree (5.8, trước khi có thì là 0). Nếu `r != 0` thì log `bf-skip doc=<d> reasons=<r>` rồi đi đường cũ.
     - Nếu kho đã đủ `BF_MAX` mục: `v = bf_victim`, `bf_remove`, kill ô đó, log `bf-evict lru doc=<d>`.
     - `s = rs_put(p, RS_FROZEN, tab)`, gửi `Freeze` (40), `bf_insert`, log `bf-store doc=<d> slot=<s>`.
     - `in_history` bằng true với Push và Traverse, false với Replace và Reload.
  4. Nhận 140 từ ô `RS_FROZEN`: tìm mục bằng `bf_find_slot`.
     - `ok = 1`: `bf_mark_frozen`, log `bf-frozen doc=<d>`.
     - `ok = 0`: log `bf-evict blocked reasons=<r>`, `bf_remove`, rồi Shutdown + kill.
  5. Back/Forward (REWRITE:479): `i = sh_hist_target(h, delta)`, `d = hist.doc_id[i]`.
     - `d` trùng document hiện tại: đi đường same-doc như cũ.
     - Ngược lại `k = bf_find(tab, d)`. Nếu `state == BF_FROZEN` thì gọi `host_restore`.
     - Nếu `state == BF_FREEZING` thì log `bf-evict not-ready`, `bf_remove` + kill, rồi Traverse thường.
     - Không tìm thấy thì Traverse thường.
  6. `host_restore(h, t, k, i)`:
     1. Log `bf-restore-start doc=<d>`. Lấy `url_frozen = bf.url[k]`, `s = bf_remove(k)`, `p = rs_take(s)`.
     2. Tab đang có pending thì hủy như khi bắt đầu một điều hướng mới (đợt 1).
     3. Gửi cho `p`: `CookieSnapshot` (2) theo jar hiện tại, `SetViewport` (5) theo kích thước hiện tại, rồi `Resume` (41) với `history_index = i`, `history_len = hist.url.len()`, `nav_start_ms = now`.
     4. Renderer đang hiện đi qua `host_retire(..., in_history = true)`. Nó có thể vào bfcache luôn.
     5. Cập nhật tab: `active = p`, chỉ số history = `i` (qua hàm nhận `&mut SessionHistory`), `url`/`title` lấy từ entry `i`. Đặt `doc_status = 200`, `doc_no_store = false`, `doc_error = false`, `doc_is_get = true` (document này đã qua kiểm lúc lưu). Đặt `bf_restoring = d`.
     6. Nếu `hist.url[i] != url_frozen` thì gửi thêm Traverse same-doc (ScrollTo + popstate) như REWRITE:479.
     7. Cập nhật chrome như lúc commit ở đợt 1: thanh URL, tiêu đề, nút back/forward.
     8. Gặp 107 `FramePresented` đầu tiên của `p` mà `bf_restoring == d` thì log `bf-restore-present doc=<d>` và đặt `bf_restoring = -1`.
  7. Poll ở mỗi vòng của host:
     - `bf_expired` → log `bf-evict <bf_expire_reason> doc=<d>` → `bf_remove` + kill. Trường hợp `freeze-timeout` thì `TerminateProcess` thẳng.
     - Nhận 141 → log `bf-evict js-needed kind=<k>` → remove + kill.
     - Process của ô frozen thoát → log `bf-evict crashed` → remove. Không hiện sad-tab.
     - Sau `sh_hist_push` (nhánh forward bị cắt): lặp `bf_prune(tab, &hist.doc_id)` → remove + kill, log `bf-evict pruned`.
     - Đóng tab: lặp `bf_prune(tab, &Vec::new())`, log `bf-evict tab-closed`.
  8. `CookieSnapshot` broadcast bỏ qua renderer đóng băng. Nó nhận cookie một lần lúc khôi phục (bước 6.3).
  9. `--debug-bf-poke`: 1 s sau `bf-frozen`, gửi `EvalJs{0, "1"}` cho đúng ô đó, chỉ một lần.
  10. ponytail: không đuổi theo bộ nhớ. Nâng cấp: mỗi 10 s đọc `K32GetProcessMemoryInfo` (kernel32, qua `win_call`) của các ô frozen; tổng > 600 MB thì đuổi theo LRU.
- **Tham chiếu:**
  - `CR:back_forward_cache_impl.cc:80-86` (tối đa 6 mục), `:136-139` (TTL 600 s), `:469-471` (TTL 3 phút cho no-store).
  - `:958-1070` (`PopulateReasonsForMainDocument`, lý do cấp trang), `:1020-1038`.
  - `:1150-1154` (unload), `:1208-1210` (chưa DOMContentLoaded), `:1247-1249` (subframe đang điều hướng), `:228-261` (tính năng luôn chặn).
  - `:1446-1510` (`EnforceCacheSizeLimitInternal`: vượt giới hạn thì đuổi; mục chưa ack thì bỏ qua).
  - `:1601-1643` (`RestoreEntry`: tìm theo id của history entry; mục đã bị đuổi thì không khôi phục).
  - `SV:components/constellation/session_history.rs:137-143` (`NeedsToReload`). REWRITE:320-335.
- **Test:** (`ferra test shell-windows/src/bfcache.fer bf_`)
  - `bf_lru_evicts_oldest`: insert 3 mục với now = 1, 2, 3 → `bf_victim` trả chỉ số của mục now = 1.
  - `bf_find_and_state`: insert (tab 1, doc 7, slot 4) → `bf_find(1, 7) == 0` và state là `BF_FREEZING`. Sau `bf_mark_frozen` thì là `BF_FROZEN`. `bf_find(1, 8) == -1`. `bf_find_slot(4) == 0`.
  - `bf_expired_ttl`: insert ở 0 rồi mark frozen. `bf_expired(600001.0) == 0` và lý do là `"ttl"`. `bf_expired(599999.0) == -1`.
  - `bf_expired_freeze_ack`: insert ở 0, không mark. `bf_expired(3001.0) == 0`, lý do `"freeze-timeout"`. `bf_expired(2999.0) == -1`.
  - `bf_host_reasons_ok`: `("https://a.test/", 200, false, false, true, 0, false, true)` → 0.
  - `bf_host_reasons_no_store` → 2. `bf_host_reasons_status_404` → 128. `bf_host_reasons_about` (`about:blank`) → 64. `bf_host_reasons_file` (`file:///C:/x.html`) → 64. `bf_host_reasons_replaced` (`in_history = false`) → 4096.
  - `bf_prune_cut_forward`: tab 1 có doc 1, 2, 3; `live_docs = [1, 2]` → trả chỉ số của doc 3. Remove xong gọi lại → -1.
- **Xong khi:** 12 test pass. Kịch bản 5.5 cho ra đủ mốc.
- **Rủi ro:**
  - Trang nặng chiếm 375–469 MB mỗi process (github đo ở `ferra-lang/fb-checkpoint-dot5l.md:4`), nên 3 mục có thể vượt 1 GB. Cách lùi: hạ `BF_MAX` xuống 2, hoặc làm sớm bước nâng cấp ở mục 10.
  - Restore sai trạng thái. Cách lùi: `--disable-bfcache`.

#### 5.5 Trang thử và kịch bản đo bfcache

- **Phụ thuộc:** 5.4
- **Ước lượng:** 3 giờ
- **File:**
  - Tạo `tests/pages/bfcache.html` và `tests/pages/bf-next.html`.
  - Host: khi có `--log-title`, mỗi lần nhận 106 `TitleChanged` của tab đang hiện thì log `title <chuỗi>`, dùng hàm log của đợt 1 (cùng định dạng với `sh_log_t`).
- **Thiết kế:**

  `tests/pages/bfcache.html`:

  ```html
  <!doctype html><title>bfcache</title><p id=c>0</p><a href="bf-next.html">next</a>
  <script>
  var ticks = 0, shows = 0, q = location.search;
  var rounds = q.indexOf('auto') < 0 ? 0 : (q.indexOf('unload') >= 0 ? 1 : 10);
  if (q.indexOf('unload') >= 0) addEventListener('unload', function () {});
  setInterval(function () { ticks++; document.getElementById('c').textContent = ticks; }, 100);
  addEventListener('pageshow', function (e) {
    if (e.persisted) shows++;
    document.title = 'persisted=' + e.persisted + ' n=' + shows + ' ticks=' + ticks;
    if (location.hash == '#done' && !e.persisted) return;
    if (shows < rounds) setTimeout(function () { history.replaceState(null, '', '#done'); location.href = 'bf-next.html?auto'; }, 300);
  });
  </script>
  ```

  `tests/pages/bf-next.html`:

  ```html
  <!doctype html><title>next</title><script>if (location.search.indexOf('auto') >= 0) setTimeout(function () { history.back(); }, 300);</script>
  ```

  Diễn biến: A tự sang B, B tự Back về A, lặp lại 10 lần. Mỗi lần A được khôi phục thì `shows` tăng 1. Nếu A bị tải lại thì `shows` về 0 và `persisted=false`.
- **Các bước:**
  1. Ghi hai trang.
  2. Thêm cờ `--log-title`.
  3. Chạy ba kịch bản dưới đây (chạy trong Git Bash, ở gốc repo):

     ```sh
     py -m http.server 8000 --bind 127.0.0.1 --directory tests/pages &
     # (a) 10 lần Back
     timeout 20 shell-windows/target/ferbrowser.exe --log-title "http://127.0.0.1:8000/bfcache.html?auto" > fb.log 2>&1
     awk '$3=="bf-restore-start"{s=substr($2,3)} $3=="bf-restore-present"{print substr($2,3)-s}' fb.log \
       | sort -n | awk '{a[NR]=$1} END{print "n="NR, "median="a[int((NR+1)/2)], "max="a[NR]}'
     grep ' title ' fb.log | tail -1
     # (b) có unload
     timeout 10 shell-windows/target/ferbrowser.exe --log-title "http://127.0.0.1:8000/bfcache.html?auto&unload" > fb2.log 2>&1
     grep -c 'bf-skip.*reasons=1' fb2.log; grep -c 'bf-restore-start' fb2.log
     # (c) freeze chậm
     timeout 10 shell-windows/target/ferbrowser.exe --debug-freeze-sleep-ms=5000 "http://127.0.0.1:8000/bfcache.html?auto" > fb3.log 2>&1
     awk '$3=="bf-store"{s=substr($2,3)} $3=="bf-evict" && $4=="freeze-timeout"{print substr($2,3)-s; exit}' fb3.log
     kill %1
     ```
- **Tham chiếu:** REWRITE:148 (cách đo), REWRITE:344-345 (cổng).
- **Test:** Kịch bản tay ở trên.
- **Xong khi:**
  - (a) In ra `n=10`, `median` < 50, `max` < 100. Tiêu đề cuối là `persisted=true n=10 ticks=N` với N ≥ 20. N ≥ 20 chứng tỏ biến JS không bị reset; tải lại thì N ≤ 3.
  - (b) Lệnh grep đầu ≥ 1, lệnh grep sau = 0.
  - (c) In ra một số trong khoảng 3000–3500.
- **Rủi ro:** Máy chậm làm `median` vượt 50 ms. Cách lùi: đo riêng hai đoạn "Resume tới frame đầu" và "frame tới present" để biết chậm ở renderer hay compositor.

#### 5.6 Hàm site (`cmp_site`)

- **Phụ thuộc:** không
- **Ước lượng:** 3 giờ
- **File:** `src/compat.fer`, thêm hàm mới ngay sau `cmp_same_origin` (:33-40).
- **Thiết kế:**

  ```fer
  pub fn cmp_site(raw: &str) -> String
  pub fn frame_needs_process(url: &str) -> bool   // scheme http/https/file → true
  ```

  - `cmp_site` dùng `url_parse(raw)` giống `cmp_origin` (:18-28):
    - URL không hợp lệ → `"null"`. Scheme `file` → `"file://"`. Scheme khác http/https, hoặc host rỗng → `"null"`.
    - Host (`css_lower`) là IPv4 (nhãn cuối toàn chữ số), IPv6 (có `:` hoặc bắt đầu bằng `[`), `localhost`, hoặc chỉ có một nhãn → giữ nguyên host.
    - Các host còn lại lấy hai nhãn cuối.
    - Kết quả là `scheme + "://" + host`, bỏ port.
  - ponytail: không có Public Suffix List, nên `a.co.uk` và `b.co.uk` bị coi là cùng site. Hiện mọi iframe đều chạy process riêng nên lỗi này không làm hỏng cô lập. Nó chỉ ảnh hưởng 5.12. Nâng cấp: nhúng PSL theo `SV:components/shared/net/pub_domains.rs:185-209`.
- **Các bước:** 1) Viết hai hàm. 2) Viết test.
- **Tham chiếu:** `SV:components/shared/net/pub_domains.rs:185-209` (`reg_suffix`). `LB:Documentation/ProcessArchitecture.md:100-106` (Ladybird chia process theo site).
- **Test:** `cmp_site_basic` (`ferra test src/compat.fer cmp_site`):
  - `"https://a.b.example.com:8443/x"` → `"https://example.com"`.
  - `"http://127.0.0.1:8000/"` → `"http://127.0.0.1"`. `"http://127.0.0.2:8001/"` → `"http://127.0.0.2"`.
  - `"http://localhost:3000/"` → `"http://localhost"`. `"http://intranet/"` → `"http://intranet"`.
  - `"https://example.co.uk/"` → `"https://co.uk"` (ghi rõ trong test đây là giới hạn ponytail).
  - `"file:///C:/a.html"` → `"file://"`. `"about:blank"` → `"null"`. `"data:text/html,x"` → `"null"`.
  - `frame_needs_process("about:blank")` → false. `frame_needs_process("https://a.test/")` → true.
- **Xong khi:** Test pass.
- **Rủi ro:** Thấp.

#### 5.7 Renderer: item `DL_SUBFRAME` và `FrameSync`

- **Phụ thuộc:** 5.1, 5.6
- **Ước lượng:** 6 giờ
- **File:**
  - `src/paint.fer`: thêm hằng; sửa :162-166 (push placeholder), :870 (raster), comment :20.
  - `src/webhost.fer`: `WebHost` (:31) thêm cột `fr_node: Vec<i32>`, `fr_id: Vec<i32>` (khởi tạo rỗng cùng chỗ với các Vec khác, quanh :330-340). Thêm `web_page_frame_created`, `web_page_frame_id` cạnh :6263-6317.
  - `shell-windows/src/renderer.fer` (chưa kiểm): gán `extra` cho item kind 6 trước khi gửi DisplayList; tính và gửi `FrameSync` (142).
- **Thiết kế:**

  ```fer
  // paint.fer
  pub const DL_SUBFRAME: i32 = 6;   // extra = frame id, -1 = chưa gắn

  // webhost.fer
  pub fn web_page_frame_created(page: &mut WebPage, node: i32, frame_id: i32)
  //   node đã có trong fr_node thì ghi đè fr_id; chưa có thì push cả hai cột
  pub fn web_page_frame_id(page: &WebPage, node: i32) -> i32   // -1 nếu chưa có

  // renderer.fer
  fn rnd_frame_sync(doc: &ferbrowser::dom::Document, dl: &ferbrowser::paint::DisplayList,
                    vm: &ferbrowser::js::JsVm) -> FrameSyncMsg
  fn rnd_frame_sig(m: &FrameSyncMsg) -> String   // nối "node|w|h|src|name;" để so với lần trước
  ```

  - paint.fer:162-166: nếu `doc.names[node].clone() == "iframe"` thì push kind `DL_SUBFRAME` với `extra = -1`, giữ nguyên `label`, `color`, `clip`, `alpha`, `radius`. Ngược lại vẫn push kind 2 như cũ.
  - Raster :870: đổi `kind == 2` thành `kind == 2 || kind == DL_SUBFRAME`. Nhờ vậy chế độ `--dump=` (PNG) vẫn vẽ ô xám có nhãn như trước.
  - Comment :20: thêm "5 background image, 6 subframe".
  - `rnd_frame_sync`:
    - Duyệt `dom_by_tag(doc, "iframe")`. Hàm này chỉ đi cây đang gắn (`src/dom.fer:230-231`, `:246`), nên iframe bị gỡ khỏi DOM tự biến mất.
    - `w`/`h`: lấy từ item có `kind == 6 && node == nút đó`, làm tròn xuống. Không có item (ví dụ `display:none`) thì 0.
    - `src`: `dom_get_attr(doc, n, "src")`. Rỗng thì `"about:blank"`, ngược lại `web_resolve(vm, src)` (`src/webhost.fer:1078`).
    - `name`: `dom_get_attr(doc, n, "name")`.
    - Nhiều hơn `FRAME_SYNC_MAX` (64) thì cắt.
  - Renderer giữ `last_frame_sig: String`. Sau mỗi lần dựng DisplayList mới thì tính `m`. `rnd_frame_sig(&m)` khác lần trước thì gửi 142.
  - Trước khi gửi DisplayList: với mỗi `i` có `dl.kind[i] == 6`, gán `dl.extra[i] = web_page_frame_id(&wp, dl.node[i])`. Đây là cột Vec của biến cục bộ nên ghi trực tiếp được.
  - Nhận 43 `FrameCreated{node, frame_id}`: gọi `web_page_frame_created`, rồi đánh dấu dirty để khung sau mang frame id mới.
  - ponytail: kích thước frame lấy nguyên hộp layout (đã gồm border và padding). Nâng cấp: trừ border và padding khi có trang cần iframe có viền.
- **Các bước:**
  1. Sửa paint.fer.
  2. Thêm cột và hai hàm vào webhost.
  3. Viết `rnd_frame_sync`, `rnd_frame_sig`, xử lý 43.
  4. Viết test.
- **Tham chiếu:**
  - `SV:components/constellation/constellation.rs:3826-3835` (`handle_iframe_size_msg`: script báo kích thước iframe, constellation đổi viewport của frame con).
  - `LB:Libraries/LibWeb/Painting/PaintFacts.cpp:86-105` (iframe ở process khác được hợp thành theo compositor context của process chứa nó).
- **Test:**
  - `pai_iframe_subframe_item` (`ferra test src/paint.fer pai_iframe`): `<iframe src="a.html" style="width:200px;height:100px"></iframe>`, dựng như mẫu :1203-1211 → đúng 1 item kind 6, `w == 200.0`, `h == 100.0`, `extra == -1`. `<img>` vẫn ra kind 2.
  - `web_frame_id_map` (`ferra test src/webhost.fer web_frame`): `web_page_frame_created(p, 5, 9)` → `web_page_frame_id(p, 5) == 9`. Gọi lại với 11 → 11. `web_page_frame_id(p, 6) == -1`.
  - `rnd_frame_sync_two` (`ferra test shell-windows/src/renderer.fer rnd_frame`): trang có hai iframe (`src=""` và `src="b.html" name=x`) → `src[0] == "about:blank"`, `src[1]` là URL tuyệt đối, `name[1] == "x"`.
- **Xong khi:** 3 test pass. Mọi test `pai_` cũ vẫn pass. PNG của một trang có iframe (`--dump=`) giống hệt trước khi sửa.
- **Rủi ro:** Đợt 3 đổi cấu trúc DisplayList. Cách lùi: giữ số kind 6 và nghĩa của `extra`, chỉ đổi chỗ đọc.

#### 5.8 Host: cây frame (`FrameTree`) và vòng đời renderer của frame

- **Phụ thuộc:** 5.4 (dùng `RendSlots`), 5.6, 5.7
- **Ước lượng:** 12 giờ
- **File:**
  - Tạo `shell-windows/src/frames.fer`: logic thuần, có test.
  - Sửa `shell-windows/src/host.fer` (chưa kiểm): dispatch message theo vai trò ô (`RS_TOP`/`RS_FRAME`); spawn và kill frame.
  - Sửa `shell-windows/src/main.fer`: thêm `mod frames;` và cờ `--disable-site-isolation`.
- **Thiết kế:**

  ```fer
  pub const FT_PENDING: i32 = 0;      // đã spawn, chưa nhận 103
  pub const FT_LIVE: i32 = 1;
  pub const FT_PLACEHOLDER: i32 = 2;  // không có renderer: ô trắng
  pub const FT_CRASHED: i32 = 3;      // ô xám
  pub const FT_MAX_PER_TAB: i32 = 16; // không tính top
  pub const FT_MAX_DEPTH: i32 = 4;    // top có depth 0

  pub struct FrameTree {
      id: Vec<i32>, tab: Vec<i32>, parent: Vec<i32>,   // parent = 0 với top
      node: Vec<i32>, slot: Vec<i32>,                  // slot trong RendSlots, -1 nếu không có renderer
      src: Vec<String>, url: Vec<String>, origin: Vec<String>, site: Vec<String>, name: Vec<String>,
      w: Vec<i32>, h: Vec<i32>, state: Vec<i32>, depth: Vec<i32>,
      next_id: i32,                                    // bắt đầu từ 1; 0 nghĩa là "không có"
  }
  pub struct FrameOps {
      kill: Vec<i32>,                                  // frame id
      spawn_node: Vec<i32>, spawn_url: Vec<String>, spawn_name: Vec<String>,
      spawn_w: Vec<i32>, spawn_h: Vec<i32>, spawn_proc: Vec<bool>,
      nav_id: Vec<i32>, nav_url: Vec<String>,          // src đổi: giữ frame id, thay renderer
      resize_id: Vec<i32>, resize_w: Vec<i32>, resize_h: Vec<i32>,
  }
  pub fn ft_new() -> FrameTree
  pub fn ft_add_top(ft: &mut FrameTree, tab: i32, slot: i32, url: &str) -> i32
  pub fn ft_add_child(ft: &mut FrameTree, tab: i32, parent: i32, node: i32, slot: i32,
                      src: &str, name: &str, w: i32, h: i32, state: i32) -> i32
  pub fn ft_find(ft: &FrameTree, id: i32) -> i32          // chỉ số dòng, -1
  pub fn ft_by_slot(ft: &FrameTree, slot: i32) -> i32     // chỉ số dòng, -1
  pub fn ft_subtree(ft: &FrameTree, id: i32) -> Vec<i32>  // id con cháu, con trước cháu, không gồm id
  pub fn ft_count_tab(ft: &FrameTree, tab: i32) -> i32    // số frame con của tab
  pub fn ft_set_state(ft: &mut FrameTree, i: i32, state: i32)
  pub fn ft_set_slot(ft: &mut FrameTree, i: i32, slot: i32)
  pub fn ft_set_url(ft: &mut FrameTree, i: i32, url: &str) // cập nhật cả origin (cmp_origin) và site (cmp_site)
  pub fn ft_set_size(ft: &mut FrameTree, i: i32, w: i32, h: i32)
  pub fn ft_remove(ft: &mut FrameTree, id: i32)           // swap_remove mọi cột
  pub fn ft_sync(ft: &FrameTree, parent_id: i32, m: &FrameSyncMsg) -> FrameOps  // thuần
  ```

  - Mỗi renderer, kể cả top và renderer trong bfcache, là một dòng của `FrameTree`. Dòng bị xóa khi renderer bị kill.
  - Frame id của top là id của document. Mỗi renderer top mới (kể cả pending) nhận id mới qua `FrameAttach` (42). Nhờ vậy con của pending và con của active không lẫn nhau. Cột `frame_id` của tab (5.4) là id của renderer đang hiện; cập nhật lúc commit và lúc khôi phục. `ft_add_top` tạo dòng `FT_PENDING`. Nhận 103 từ top thì chuyển `FT_LIVE` và gọi `ft_set_url`, giống frame con.
  - Frame id của frame con giữ nguyên khi frame đó điều hướng, để proxy `contentWindow` mà trang cha đang giữ vẫn dùng được.
  - `ft_sync` (chỉ xét các dòng có `parent == parent_id`):
    1. Với mỗi dòng con `c`, tìm `j` có `m.node[j] == node[c]`.
       - Không có `j`: thêm `id[c]` vào `kill`.
       - Có `j` nhưng `m.src[j] != src[c]`: thêm vào `nav`.
       - Có `j` và `w`/`h` khác: thêm vào `resize`.
    2. Mỗi `j` chưa khớp dòng nào thì thêm vào `spawn`.
    3. `spawn_proc[k]` là true khi đủ ba điều kiện: `frame_needs_process(url)`; `depth(cha) + 1 <= FT_MAX_DEPTH`; số frame con của tab (trừ các frame bị kill, cộng các spawn có proc đứng trước) còn nhỏ hơn `FT_MAX_PER_TAB`.
    4. Kích thước nhỏ hơn 1 thì đưa lên 1.
  - Spawn một frame con có proc:
    1. Lấy `spare` làm renderer mới, rồi spawn spare khác như đợt 1.
    2. Gửi `Init` (1, viewport = `w`×`h`), `FrameAttach{id, parent_id, top_id, name}`, `CookieSnapshot` (2), rồi `Navigate` (3) với kind `Push` và `referrer` = url của cha.
    3. `rs_put(p, RS_FRAME, tab)`. `ft_add_child(..., state = FT_PENDING)`.
    4. Gửi `FrameCreated{node, id}` (43) cho renderer cha.
    5. Log `frame-attach id=<id> parent=<id cha> pid=<pid> ppid=<pid của renderer cha> site=<site>`.
  - Spawn không có proc: `ft_add_child(..., slot = -1, state = FT_PLACEHOLDER)`, rồi gửi `FrameLoaded{node}` (44) ngay cho cha, để `load` của iframe vẫn bắn như với about:blank.
  - `nav`: kill renderer cũ (Shutdown + `TerminateProcess`), spawn renderer mới cho cùng dòng (bước 1–2 ở trên, giữ id), `ft_set_slot`, state `FT_PENDING`. Không gửi lại 43.
  - Kill một frame: duyệt `ft_subtree(id)` từ cuối lên, kill renderer của từng dòng, `ft_remove`. Cuối cùng kill chính nó. Log `frame-detach id=<id>`.
  - Message từ ô `RS_FRAME`:

    | Message | Xử lý |
    |---|---|
    | 101 `Ready`, 115 `Pong` | Như renderer top (theo dõi còn sống) |
    | 102 `NavResponseStarted` | Bỏ qua |
    | 103 `NavCommitted` | `FT_LIVE`, `ft_set_url(final_url)` |
    | 104 `NavFailed` | `FT_PLACEHOLDER`, kill renderer, gửi 44 cho cha. ponytail: frame không có trang lỗi |
    | 107 `FramePresented` | Chuyển cho compositor (5.9) |
    | 108 `LoadFinished` | Gửi `FrameLoaded{node}` (44) cho cha |
    | 109 `RequestNavigate` | Như `nav` ở trên, với url mới. Chỉ điều hướng chính frame đó. ponytail: bỏ qua `target=_top/_parent` |
    | 105, 113, 116 | Như renderer top của tab |
    | 114 `CursorChanged` | Chỉ áp khi frame đó đang được hover (5.10) |
    | 106, 110, 111, 112 | Bỏ qua. ponytail: không có joint history |
    | 142 `FrameSync` | `ft_sync` với `parent_id` = id của dòng gửi, rồi áp `FrameOps` |
    | 143 `PostMessageSend` | Theo 5.11 |
    | 144 `ConsoleMessage` | Bỏ qua (devtools chỉ xem top) |

  - Renderer của frame thoát bất thường: `FT_CRASHED`, `slot = -1`, log `frame-crash id=<id>`, kill cây con. Không hiện sad-tab. Cha không nhận gì.
  - Renderer top bị kill (kể cả lúc bị đuổi khỏi bfcache), hoặc đóng tab: kill cả cây con trước.
  - Có `--disable-site-isolation`: bỏ qua 142. Mọi item kind 6 giữ `extra = -1`, vẽ thành ô trắng.
- **Các bước:**
  1. Viết `frames.fer` và test.
  2. Ở chỗ host tạo renderer top (đợt 1), gọi `ft_add_top` và gửi 42.
  3. Thêm dispatch theo vai trò ô, theo bảng trên.
  4. Viết spawn, nav, kill cây con.
  5. Chạy `frames.html` (5.11) để thấy hai pid.
- **Tham chiếu:**
  - `SV:components/constellation/constellation.rs:1020-1060` (`new_pipeline` có `parent_pipeline_id`), `:3898-3925` (`handle_script_loaded_url_in_iframe_msg`), `:3349` (`handle_pipeline_exited`).
  - `LB:Documentation/ProcessArchitecture.md:100-106` (chia process theo site; `CanonicalNavigable::process_to_host()`), `:175-181` (Hub giữ bản ghi navigable; `RemoteNavigable` cho frame ở process khác).
  - `LB:Libraries/LibWebView/CanonicalNavigable.cpp:1204-1240` (`process_to_host_for_site_isolation`).
- **Test:** (`ferra test shell-windows/src/frames.fer ft_`)
  - `ft_sync_spawn_new`: cây chỉ có top (id 1). FrameSync 2 mục → 2 spawn, cả hai `spawn_proc == true`.
  - `ft_sync_kill_removed`: top có con ở node 5 và 7. FrameSync chỉ có node 5 → `kill == [id của node 7]`.
  - `ft_sync_src_change`: con ở node 5 có src `a`. FrameSync node 5 src `b` → 0 kill, 0 spawn, 1 nav với url `b`.
  - `ft_sync_limit`: FrameSync 17 mục → 16 `true`, mục thứ 17 `false`.
  - `ft_sync_depth`: cha có `depth == 4` → `spawn_proc == false`.
  - `ft_sync_resize`: cùng node và src, `w` khác → 1 resize, không kill.
  - `ft_sync_about_blank`: src `about:blank` → spawn với `spawn_proc == false`.
  - `ft_subtree_order`: cây 1 → 2 → 3 → `ft_subtree(1) == [2, 3]`.
- **Xong khi:** 8 test pass. Kịch bản `frames.html` (5.11) có đúng 1 dòng `frame-attach`, với `pid` khác `ppid`.
- **Rủi ro:**
  - Trang quảng cáo có nhiều iframe làm RAM tăng nhanh (mỗi frame một process). Cách lùi: hạ `FT_MAX_PER_TAB` xuống 4, hoặc làm 5.12.
  - Trang tự đổi `src` liên tục làm spawn liên tục. Cách lùi: mỗi frame tối đa 10 lần `nav` mỗi giây, vượt thì chuyển `FT_PLACEHOLDER`.

#### 5.9 Compositor: hợp thành surface của frame con

- **Phụ thuộc:** 5.7, 5.8. Đợt 3 (compositor).
- **Ước lượng:** 8 giờ
- **File:**
  - `shell-windows/src/compositor.fer` (theo REWRITE:120, :217-252, chưa kiểm): giữ surface theo slot, raster item kind 6, lan vùng hỏng lên cha, dựng `SubframeRects`.
  - `shell-windows/src/frames.fer`: thêm `SubframeRects`, `sfr_new`, `sfr_add` (thuần, có test).
- **Thiết kế:**

  ```fer
  pub struct SubframeRects {
      frame: Vec<i32>,                                         // frame id
      ox: Vec<i32>, oy: Vec<i32>,                              // gốc (0, 0) của frame con, toạ độ cửa sổ
      cx: Vec<i32>, cy: Vec<i32>, cw: Vec<i32>, ch: Vec<i32>,  // phần nhìn thấy, toạ độ cửa sổ
  }
  pub fn sfr_new() -> SubframeRects
  pub fn sfr_add(r: &mut SubframeRects, frame: i32, ox: i32, oy: i32,
                 x: i32, y: i32, w: i32, h: i32,
                 px: i32, py: i32, pw: i32, ph: i32)
  ```

  - Tham số của `sfr_add`:
    - `(ox, oy)`: gốc surface của cha trong cửa sổ, đã trừ phần cuộn của cha.
    - `(x, y, w, h)`: hộp item kind 6, toạ độ trong surface của cha.
    - `(px, py, pw, ph)`: phần nhìn thấy của cha giao với clip của item, toạ độ cửa sổ.
    - Push `frame`, `ox + x`, `oy + y`, và giao của `(ox + x, oy + y, w, h)` với `(px, py, pw, ph)`. Giao rỗng thì không push.
  - Compositor giữ một surface cho mỗi renderer, khóa theo slot của `RendSlots`. Renderer frame nhận khung (107) qua cùng đường với renderer top.
  - Raster item kind 6, với `f = extra`:
    1. Tô trắng hộp item, cắt theo clip của item.
    2. `i = ft_find(ft, f)`. Nếu `i >= 0`, `state[i] == FT_LIVE` và surface của `slot[i]` đã có ít nhất một khung: chép surface đó vào hộp, lấy từ điểm cuộn hiện tại của frame con, cắt theo clip của item.
    3. `state[i] == FT_CRASHED`: tô `#e0e0e0`. ponytail: không vẽ chữ báo lỗi. Nâng cấp: vẽ chữ bằng đường vẽ text của Đợt 3.
    4. Các trường hợp khác (`f == -1`, PENDING, PLACEHOLDER): để trắng.
  - Hợp thành theo thứ tự con trước cha (đệ quy, tối đa `FT_MAX_DEPTH` tầng). Nhờ vậy lúc vẽ cha thì surface con đã xong.
  - Frame con có khung mới (107): đánh dấu hỏng các tile của cha giao với hộp item kind 6 của frame đó. Lặp lên tới top, rồi xin vẽ lại theo đường của Đợt 3.
  - Mỗi lần hợp thành top, dựng lại `SubframeRects`: duyệt item kind 6 theo thứ tự cha trước con, gọi `sfr_add`. Với frame cháu: `(ox, oy)` là gốc của frame con trừ phần cuộn của nó; `(px, py, pw, ph)` là clip của frame con giao với clip của item. 5.10 dùng kết quả này. Nếu compositor chạy ở luồng riêng thì gửi bản sao qua kênh (`Option<SubframeRects>` đi qua kênh được, xem Quy ước đọc).
  - ponytail: frame con không nhận transform và opacity của cha, chỉ nhận vị trí và clip. Nâng cấp: áp `effect_id` (REWRITE:217-252) của item kind 6 lúc chép.
- **Các bước:**
  1. Viết `SubframeRects` và test.
  2. Tạo surface cho ô `RS_FRAME` giống ô `RS_TOP`.
  3. Thêm nhánh raster kind 6.
  4. Lan vùng hỏng lên cha.
  5. Dựng `SubframeRects` khi hợp thành.
- **Tham chiếu:**
  - `LB:Libraries/LibWeb/Painting/PaintFacts.cpp:86-105` (navigable ở process khác được vẽ theo compositor context id).
  - `LB:Libraries/LibWeb/HTML/RemoteNavigable.cpp:163-181` (`RemoteNavigable` giữ compositor context của process con).
  - REWRITE:217-252 (tile, damage, cây scroll).
- **Test:** (`ferra test shell-windows/src/frames.fer sfr_`)
  - `sfr_add_clip`: `ox = oy = 0`, phần nhìn thấy `(0, 0, 800, 600)`. Item `(700, 500, 200, 200)` → push `ox = 700`, `oy = 500`, clip `(700, 500, 100, 100)`. Item `(900, 0, 50, 50)` → không push (`frame.len() == 1`).
  - `sfr_add_scrolled`: `ox = 0`, `oy = -300` (cha cuộn 300), item `(10, 400, 100, 100)` → `oy = 100`, clip `(10, 100, 100, 100)`.
  - Tay với `frames.html` (5.11): nền xanh của `frame-child.html` hiện đúng chỗ iframe. Cuộn trang cha thì iframe đi theo và bị cắt ở mép cửa sổ.
- **Xong khi:** 2 test pass. Kiểm tay đạt. `taskkill /F /PID <pid của frame>` thì ô chuyển xám trong 1 giây.
- **Rủi ro:** Đợt 3 không giữ surface theo renderer thì task tăng lên khoảng 16 giờ. Cách lùi: vẽ surface con thành lớp phủ sau khi hợp thành top. ponytail: khi đó nội dung của cha vẽ đè lên iframe (menu thả xuống...) sẽ bị che.

#### 5.10 Host: định tuyến input vào frame con

- **Phụ thuộc:** 5.9. Đợt 1 (`Input` 6), Đợt 3 (đường cuộn).
- **Ước lượng:** 8 giờ
- **File:**
  - `shell-windows/src/frames.fer`: thêm `frame_hit_test`.
  - `shell-windows/src/host.fer` (chưa kiểm): chỗ gửi `Input` (6) cho renderer top, đường cuộn, chỗ nhận 114.
- **Thiết kế:**

  ```fer
  pub fn frame_hit_test(r: &SubframeRects, x: i32, y: i32) -> i32
  //   duyệt từ dòng cuối lên; trả chỉ số dòng đầu tiên có (x, y) nằm trong (cx, cy, cw, ch); không có thì -1
  ```

  - Cột mới của tab (cạnh các cột của 5.4): `cap_frame`, `focus_frame`, `hover_frame`. Giá trị là frame id, 0 nghĩa là top.
  - Chuột:
    - `cap_frame != 0` (đang giữ nút): gửi cho frame đó, kể cả khi chuột ra ngoài hộp.
    - Ngược lại: `i = frame_hit_test(...)`. `i == -1` thì gửi cho top như đợt 1. Ngược lại gửi cho `r.frame[i]` với toạ độ `(x - r.ox[i], y - r.oy[i])`.
    - Mousedown: đặt `cap_frame` và `focus_frame` bằng frame trúng. Mouseup: gửi xong thì đặt `cap_frame = 0`.
    - Frame trúng khác `hover_frame`: báo rời cho frame cũ rồi đổi `hover_frame`. Đợt 1 mã hóa "rời" thế nào thì chưa kiểm. Nếu chưa có thì gửi mousemove tại `(-1, -1)`.
  - Phím và IME: gửi cho `focus_frame` (0 thì gửi top).
  - Wheel: hit test như chuột. Đích là surface của frame trúng, theo đường cuộn của Đợt 3. ponytail: frame con cuộn hết thì phần dư không chuyển lên cha. Nâng cấp: trả phần dư về host rồi cuộn cha.
  - 114 `CursorChanged`: chỉ áp khi đến từ `hover_frame` (hoặc từ top khi `hover_frame == 0`).
  - Frame bị kill: nếu nó đang là `cap_frame`, `focus_frame` hoặc `hover_frame` thì đặt cột đó về 0.
  - Khác Ladybird: Ladybird để renderer cha hit test rồi chuyển event qua Hub (`LB:Services/WebContent/PageClient.cpp:704-707`, `LB:Libraries/LibWebView/WebContentPage.cpp:4727-4740`). Ở đây host tự hit test bằng `SubframeRects`, đỡ một vòng IPC. ponytail: phần tử của cha vẽ đè lên iframe sẽ không nhận chuột. Nâng cấp: làm như Ladybird.
- **Các bước:**
  1. Viết `frame_hit_test` và test.
  2. Thêm 3 cột vào tab.
  3. Sửa chỗ gửi chuột, phím, wheel.
  4. Lọc 114.
- **Tham chiếu:** `LB:Services/WebContent/PageClient.cpp:704-707` (`forward_mouse_event_to_remote_navigable`), `LB:Libraries/LibWebView/WebContentPage.cpp:4727-4740` (`did_forward_mouse_event_to_child_frame`).
- **Test:** (`ferra test shell-windows/src/frames.fer frame_hit`)
  - `frame_hit_nested`: dòng 0 là frame 1, clip `(100, 100, 200, 200)`. Dòng 1 là frame 2, clip `(150, 150, 50, 50)`. `(160, 160)` → 1. `(120, 120)` → 0.
  - `frame_hit_clipped`: một dòng, hộp 200×200 tại `(700, 500)` nhưng clip `(700, 500, 100, 100)`. `(850, 550)` → -1.
  - `frame_hit_none`: `SubframeRects` rỗng → -1.
  - Tay với `frames.html` (5.11): click vào ô input trong iframe rồi gõ "abc" thì chữ hiện trong iframe. Kéo chọn chữ trong iframe ra ngoài hộp thì vùng chọn vẫn chạy theo. Di chuột qua link trong iframe thì con trỏ thành bàn tay.
- **Xong khi:** 3 test pass. Kiểm tay đạt.
- **Rủi ro:** Lệch toạ độ khi DPI khác 100%. Cách lùi: mọi phép tính dùng pixel thiết bị, cùng đơn vị với surface. Renderer frame chia `scale` (gửi trong `Init`, REWRITE:437-448) giống renderer top.

#### 5.11 Proxy `contentWindow`/`parent`/`top` và postMessage qua host

- **Phụ thuộc:** 5.1 (kind 42–45, 143), 5.7, 5.8
- **Ước lượng:** 12 giờ
- **File:**
  - `src/webhost.fer`:
    - `WebHost` (:31): thêm scalar `frame_id`, `parent_frame_id`, `top_frame_id` (i32, mặc định 0). Thêm cột `px_obj`, `px_frame` (Vec<i32>); outbox `pm_out_frame` (Vec<i32>), `pm_out_origin`, `pm_out_data` (Vec<String>); inbox `pm_in_src` (Vec<i32>), `pm_in_origin`, `pm_in_data` (Vec<String>). Khởi tạo cùng chỗ với các Vec khác.
    - `web_host_set_i32` (:486-534, mã đang dùng 1–49): thêm 52 `frame_id`, 53 `parent_frame_id`, 54 `top_frame_id`. Mã 50, 51 đã dùng ở 5.2.
    - `web_window_method` (:4749): bỏ 91 khỏi nhánh trả undefined (:4864-4866), viết xử lý mới.
    - `web_misc_method` (:5031): thêm code 940 (postMessage của proxy). Code 940 đang trống.
    - Chuỗi accessor của `html_p` (:1478): thêm `contentWindow=238 contentDocument=239`. Hai mã này đang trống.
    - Hàm mới đặt cạnh `web_page_pump` (:6263-6265).
  - `src/webdom.fer`: `web_node_getter` (:1961), thêm code 238, 239 cạnh code 236/237 (:2305-2309).
  - `shell-windows/src/frames.fer`: thêm `pm_allowed`.
  - `shell-windows/src/renderer.fer`, `shell-windows/src/host.fer` (chưa kiểm): nối message.
  - Tạo `tests/pages/frames.html`, `tests/pages/frame-child.html`.
- **Thiết kế:**

  ```fer
  // webhost.fer
  pub struct PostOut { frame: Vec<i32>, origin: Vec<String>, data: Vec<String> }
  pub fn web_frame_proxy(vm: &mut JsVm, frame_id: i32) -> i32
  pub fn web_json_encode(vm: &mut JsVm, v: &JsVal) -> String   // lỗi: để nguyên vm.flow = JS_F_THROW
  pub fn web_json_decode(vm: &mut JsVm, s: &str) -> JsVal      // lỗi: undefined
  pub fn web_page_set_frame_info(page: &mut WebPage, frame_id: i32, parent: i32, top: i32, name: &str)
  pub fn web_page_frame_loaded(page: &mut WebPage, node: i32)
  pub fn web_page_deliver_message(page: &mut WebPage, src_frame: i32, origin: &str, data: &str)
  pub fn web_page_take_post_messages(page: &mut WebPage) -> PostOut
  fn web_pm_target(vm: &mut JsVm, raw: &str) -> String         // "*", origin, hoặc "" nếu sai
  fn web_pm_drain(vm: &mut JsVm) -> i32                        // số message đã giao

  // frames.fer
  pub fn pm_allowed(target_origin: &str, target_actual: &str) -> bool
  ```

  - `web_json_encode`: chép `src/jsbuiltin3.fer:521-526` (holder `js_plain`, key rỗng `js_intern(vm, "")`, rồi `js_json_stringify_value(vm, &hv, empty, &js_undef(), &gap_rỗng, "", &mut stack)`). Vòng tham chiếu thì `vm.flow == JS_F_THROW`; giữ nguyên để exception bay ra từ `postMessage`, gần với `DataCloneError` của spec. `undefined` và function cho ra `""`.
  - `web_json_decode`: chép `src/jsbuiltin3.fer:482-486` (`JsJsonParser { src, pos: 0, error: "" }`, `js_json_parse_value(vm, &mut p, 0)`, `js_json_skip_ws`). Có `p.error` hoặc còn ký tự thừa thì trả `js_undef()`. Nhờ vậy `""` thành `undefined`.
  - ponytail: dùng JSON thay structured clone. Mất `Date`, `Map`, `Set`, `ArrayBuffer`, `undefined` trong object; `NaN` thành `null`. Nâng cấp: viết serializer nhị phân theo `src/jsclone.fer` (hiện chỉ clone trong một VM).
  - `web_pm_target(vm, raw)`: `"*"` giữ nguyên. `"/"` thành `web_origin(&vm.host.url)`. Còn lại `web_origin(raw)` (`src/webdom.fer:1856`); ra `"null"` thì trả `""`. ponytail: spec ném `SyntaxError`, ở đây bỏ im lặng.
  - `web_frame_proxy(vm, f)`:
    - `f == vm.host.frame_id` thì trả `vm.global_obj`.
    - `f` đã có trong `px_frame` thì trả `px_obj` cùng chỉ số.
    - Chưa có: `o = js_plain(vm)`; `web_method(vm, o, "postMessage", 940, 2)` (`:904-910`); `web_root(vm, o)` (`:888`); push `o`, `f`.
    - ponytail: proxy chỉ có `postMessage`. Nâng cấp: thêm `closed`, `frames`, `location.href` (chỉ ghi).
  - `web_page_set_frame_info(page, f, parent, top, name)`:
    - Setter 52, 53, 54.
    - `parent != 0`: lấy `g = vm.global_obj`; `web_value(vm, g, "parent", &js_objv(web_frame_proxy(vm, parent)))`; làm tương tự với `top`; `web_set_str(vm, g, "name", name)`. Ghi đè giá trị `g` được gán ở :1736-1742 và :1759.
    - Renderer gọi ngay sau `web_page_load_early` (:5941-5944), trước `web_page_load_scripts` (:6026-6031), để script của trang thấy `parent` đúng.
  - Getter 238 `contentWindow`: node không phải `iframe` thì `js_null()`. Tìm frame id của node trong `fr_node`/`fr_id` (5.7). Không có thì `js_null()`, có thì `js_objv(web_frame_proxy(vm, f))`.
  - Getter 239 `contentDocument`: luôn `js_null()`. ponytail: iframe cùng origin cũng chạy ở process khác nên không trả được document. Nâng cấp: chạy iframe cùng origin trong cùng VM, theo kiểu realm của worker (`vm.current_realm`); ngoài phạm vi đợt 5.
  - Code 91 (`window.postMessage(data, targetOrigin)`, gửi cho chính mình):
    1. `t = web_pm_target(vm, arg1)` (thiếu `arg1` thì `"/"`). `t == ""`, hoặc `t != "*"` và `t != web_origin(&vm.host.url)`, thì trả undefined, không giao.
    2. `s = web_json_encode(vm, &arg0)`. Có exception thì trả luôn. `s.len() > POST_DATA_MAX` thì bỏ.
    3. Push inbox: `pm_in_src = vm.host.frame_id`, `pm_in_origin = web_origin(&vm.host.url)`, `pm_in_data = s`. Message được giao ở lần pump sau, không giao ngay (đúng spec).
  - Code 940 (`proxy.postMessage(data, targetOrigin)`):
    1. `f` = `px_frame` ứng với `this_v.o` (`this_v.k == 5`). Không thấy thì ném `TypeError` ("Illegal invocation"), giống code 932 (:5252-5262).
    2. `t = web_pm_target(vm, arg1)`. `t == ""` thì trả undefined.
    3. Encode như code 91.
    4. Push outbox: `pm_out_frame = f`, `pm_out_origin = t`, `pm_out_data = s`.
  - `web_pm_drain(vm)`, gọi ở đầu `web_page_pump`; kết quả cộng vào giá trị trả về:
    1. Clone 3 cột inbox ra biến cục bộ rồi `clear()` cột. Message sinh ra trong lúc giao sẽ chờ lần pump sau.
    2. Với từng message: `source` là `js_objv(vm.global_obj)` nếu `src == vm.host.frame_id`, ngược lại là `js_objv(web_frame_proxy(vm, src))`. `data = web_json_decode(...)`. `ev = web_make_message_event(vm, &data, &origin, &source)` (:7365). `web_dispatch_event(vm, -2, ev)` (`src/webdom.fer:975-978`, -2 là window). `vm.flow = JS_F_NORMAL`. `web_drain_microtasks(vm)` (:3883). Làm theo mẫu :7497-7510.
  - `web_page_frame_loaded(page, node)`: `web_fire(&mut page.vm, node, "load", false, false)` (`src/webdom.fer:1155`), rồi `web_drain_microtasks`.
  - `web_page_deliver_message`: push 3 cột inbox. `web_page_take_post_messages`: clone 3 cột outbox vào `PostOut`, rồi `clear()`.
  - Renderer:
    - Nhận 42: giữ `frame_id`, `parent_frame_id`, `top_frame_id`, `name`. Gọi `web_page_set_frame_info` như trên.
    - Nhận 44: `web_page_frame_loaded`. Nhận 45: `web_page_deliver_message`.
    - Sau mỗi lần pump: `web_page_take_post_messages`, mỗi mục gửi một 143.
  - Host nhận 143 `PostMessageSend{frame_id = đích, origin = target_origin, data}`:
    1. `si = ft_by_slot(ft, ô gửi)`. Không có thì bỏ.
    2. `ti = ft_find(ft, đích)`. Bỏ nếu: không có, khác tab với `si`, hoặc `state[ti] != FT_LIVE`.
    3. `pm_allowed(target_origin, origin[ti])` false thì bỏ.
    4. Gửi 45 `PostMessage{frame_id = id[si], origin = origin[si], data}` cho `slot[ti]`. Origin nguồn lấy từ FrameTree (cập nhật lúc 103), không tin số liệu renderer tự khai.
  - `pm_allowed`: `"*"` → true. Bằng nhau → true. Còn lại → false (kể cả khi `target_actual == "null"`).
- **Các bước:**
  1. Thêm field, setter, `web_json_encode/decode`, `web_pm_target`, `web_frame_proxy`.
  2. Code 91, 940, getter 238/239.
  3. Hàm `web_page_*` và `web_pm_drain`.
  4. `pm_allowed` và xử lý 143 ở host.
  5. Nối renderer.
  6. Viết hai trang thử, chạy kịch bản.
- **Tham chiếu:**
  - `SV:components/constellation/constellation.rs:5412-5465` (`handle_post_message_msg`: constellation tìm pipeline đích, kiểm origin rồi chuyển message).
  - `LB:Libraries/LibWeb/HTML/RemoteWindow.cpp:220-243` (`web_window_post_message_send_remote`: kiểm `targetOrigin` "*" hoặc origin, gửi kèm `source_origin`, `source_navigable_id`).
- **Test:**
  - Unit (`ferra test src/webhost.fer web_pm`, `... web_content`, `... web_frame_info`). Trang dựng bằng `web_test_page` (:6472-6476, URL `https://example.test/page?x=1#frag`), chạy JS bằng `web_test_eval` (:6479, chuỗi trả về không có dấu nháy):
    - `web_pm_self_roundtrip`: eval `var got = ''; addEventListener('message', function (e) { got = e.data.a + '|' + e.origin + '|' + (e.source === window); }); postMessage({a: 1}, '*'); String(got === '')` → `"true"` (chưa giao). `web_page_pump(&mut page, 0)`, rồi eval `got` → `"1|https://example.test|true"`.
    - `web_pm_proxy_outbox`: trang `<iframe id=f src="https://other.test/"></iframe>`. `n = dom_by_id(&page.vm.host.doc, "f")` (`src/dom.fer:260`), `web_page_frame_created(&mut page, n, 2)`. Eval `var w = document.getElementById('f').contentWindow; w.postMessage('é', '*'); w.postMessage(1, 'https://other.test/path')`. `web_page_take_post_messages` → `frame == [2, 2]`, `origin == ["*", "https://other.test"]`, `data == ["\"é\"", "1"]`. Gọi lần nữa → rỗng.
    - `web_pm_bad_target_origin`: eval `var n = 0; addEventListener('message', function () { n++; }); postMessage(1, 'https://other.test'); postMessage(2, 'not a url'); 'ok'` → `"ok"` (không ném). Pump, eval `n` → `"0"`.
    - `web_content_window_null`: trang `<iframe id=f></iframe><div id=d></div>`. Eval `[String(f.contentWindow), String(d.contentWindow), String(f.contentDocument)].join('|')` (lấy `f`, `d` bằng `getElementById`) → `"null|null|null"`. Sau `web_page_frame_created(.., 3)`: `typeof f.contentWindow.postMessage` → `"function"`; `f.contentWindow === f.contentWindow` → `"true"`.
    - `web_frame_info_parent`: `web_page_set_frame_info(&mut page, 5, 1, 1, "kid")`. Eval `[parent === window, parent === top, typeof parent.postMessage, name].join('|')` → `"false|true|function|kid"`.
  - `pm_allowed_cases` (`ferra test shell-windows/src/frames.fer pm_`): `("*", "https://a.test")` → true. `("https://a.test", "https://a.test")` → true. `("https://a.test", "https://b.test")` → false. `("https://a.test", "null")` → false.
  - Trang `tests/pages/frames.html`:

    ```html
    <!doctype html><title>start</title><p>parent</p>
    <iframe id=f src="http://127.0.0.2:8001/frame-child.html" style="width:300px;height:150px"></iframe>
    <div style="height:2000px"></div>
    <script>
    var f = document.getElementById('f');
    addEventListener('message', function (e) { document.title = e.data + ' from ' + e.origin; });
    f.addEventListener('load', function () { f.contentWindow.postMessage('ping', 'http://127.0.0.2:8001'); });
    </script>
    ```

  - Trang `tests/pages/frame-child.html`:

    ```html
    <!doctype html><body style="background:#8f8"><input id=t> <a href="#x">link</a>
    <script>
    addEventListener('message', function (e) { if (e.data === 'ping') e.source.postMessage('pong', e.origin); });
    </script>
    ```

  - Kịch bản (Git Bash, ở gốc repo; `127.0.0.2` là loopback có sẵn trên Windows):

    ```sh
    py -m http.server 8000 --bind 127.0.0.1 --directory tests/pages &
    py -m http.server 8001 --bind 127.0.0.2 --directory tests/pages &
    timeout 15 shell-windows/target/ferbrowser.exe --log-title "http://127.0.0.1:8000/frames.html" > fr.log 2>&1
    grep ' title ' fr.log | tail -1
    grep ' frame-attach ' fr.log | awk '{for(i=4;i<=NF;i++){split($i,a,"=");v[a[1]]=a[2]} print NR, v["site"], (v["pid"]!=v["ppid"] ? "pid-khac" : "pid-trung")}'
    kill %1 %2
    ```

- **Xong khi:**
  - 6 test pass. Mọi test `web_` cũ vẫn pass.
  - Dòng `title` cuối kết thúc bằng `pong from http://127.0.0.2:8001`.
  - Lệnh awk in đúng một dòng: `1 http://127.0.0.2 pid-khac`.
- **Rủi ro:**
  - `contentDocument` luôn null. Trang dùng iframe about:blank kèm `document.write` (một số trình soạn thảo) vẫn hỏng như hiện nay, vì hiện tại accessor này chưa có. Cách lùi: ghi danh sách trang hỏng, để dành cho đợt sau.
  - JSON làm mất kiểu dữ liệu (xem ponytail ở trên). Cách lùi: nâng cấp serializer khi gặp trang cần.

#### 5.12a (tùy chọn) Renderer chứa nhiều trang: router theo route

- **Phụ thuộc:** 5.8. Đợt 1 (vòng lặp renderer, pipe).
- **Ước lượng:** 8 giờ
- **File:**
  - `shell-windows/src/renderer.fer` (chưa kiểm): tách vòng lặp trang của đợt 1 thành `rnd_page_main`; thêm `rnd_router_main`.
  - `shell-windows/src/main.fer`: cờ `--process-model=per-site` (mặc định `per-tab`, tức là hành vi hiện có).
- **Thiết kế:**

  ```fer
  pub struct PageBoot { route: i32, pipe_in: i64, pipe_out: i64 }  // handle pipe nội bộ
  fn rnd_page_main(boot: Option<PageBoot>) -> i32   // vòng lặp trang của đợt 1, đọc pipe_in, ghi pipe_out
  fn rnd_router_main(host_in: i64, host_out: i64)
  pub struct Routes { route: Vec<i32>, in_w: Vec<i64>, out_r: Vec<i64> }
  ```

  - Ở chế độ per-site, trường `tab_id u16` của header (REWRITE:103) mang route id. Route 0 là chính process (Ping/Pong, Shutdown cả process). Route của trang bắt đầu từ 1.
  - Router chạy ở luồng chính của renderer:
    1. Đọc khung từ host bằng `PeekNamedPipe` trên `host_in`, như đợt 1.
    2. `route == 0`: `Ping` thì trả `Pong`. `Shutdown` thì gửi `Shutdown` cho mọi route, chờ tối đa 1 giây, rồi thoát.
    3. `Init` (1) với route chưa có: tạo 2 pipe nội bộ (`CreatePipe`), gọi `std::thread::spawn(rnd_page_main, Some(PageBoot{...}))`, rồi ghi khung vào `in_w` của route.
    4. Route đã có: ghi nguyên khung vào `in_w` của route.
    5. Mỗi vòng: `PeekNamedPipe` trên `out_r` của từng route. Có khung thì đọc, ghi `tab_id = route`, chuyển lên `host_out`.
    6. Trang nhận `Shutdown` của route thì thoát vòng lặp. Router thấy pipe đóng thì đóng handle và xóa route.
    7. Không có việc thì `Sleep(8)` (REWRITE:105).
  - Dùng pipe nội bộ thay kênh để `rnd_page_main` giữ nguyên vòng lặp đọc pipe của đợt 1.
  - Luồng mới có stack 64 MiB như luồng chính: `CreateThread` với size 0 lấy theo `SizeOfStackReserve` (`FE:src/elf.rs:1898-1902`).
  - Mỗi route cần shm và `frame_event` riêng. Cách đợt 1 trao shm cho renderer chưa kiểm. Nếu shm có tên thì host gửi tên trong `Init`. Nếu trao bằng handle kế thừa thì host dùng `DuplicateHandle` (F.2) vào process renderer, rồi gửi giá trị handle trong `Init` (thêm 2 trường `u64` cuối payload; 0 nghĩa là dùng handle lúc khởi động).
  - Chỉ đổi phía renderer. Phía host làm ở 5.12b.
- **Các bước:**
  1. Tách `rnd_page_main` (nhận handle qua `PageBoot`).
  2. Viết router và bảng `Routes`.
  3. Bật router khi có cờ.
  4. Chạy fixture hai luồng (bước Test) trước khi nối host.
- **Tham chiếu:**
  - `LB:Documentation/ProcessArchitecture.md:31` (một WebContent process phục vụ một nhóm document).
  - `SV:components/constellation/constellation.rs:986-1015` (`get_or_create_event_loop_for_new_pipeline`: tái dùng event loop theo `registered_domain_name`).
- **Test:**
  - Tay: chạy renderer với router, giả host gửi `Init` + `Navigate` cho route 1 và route 2 (hai trang `bfcache.html`). Cả hai trả `NavCommitted` (103) với đúng `tab_id`. Trang route 1 chạy `while(true){}` thì route 2 vẫn trả `Pong` và vẫn có `FramePresented` (107).
  - Không có cờ thì toàn bộ kịch bản của 5.5 và 5.11 vẫn đạt.
- **Xong khi:** Kiểm tay đạt.
- **Rủi ro:**
  - Hai VM chạy song song trong một process. FerBrowser đã chạy engine ở luồng thứ hai trên Windows (`shell-windows/src/main.fer:5007`), và allocator của Ferra có khóa từ v3.0 (`FE:docs/SPEC.md:570`). Hai VM nặng có thể tranh khóa. Cách lùi: đo first-paint khi 2 trang cùng tải; chậm hơn 20% so với per-tab thì bỏ 5.12.
  - Hai trang cùng ghi một file trong profile. Cách lùi: renderer không tự ghi profile, mọi ghi đi qua host (REWRITE:121-122).

#### 5.12b (tùy chọn) Host: mỗi site một process (`SiteProcs`)

- **Phụ thuộc:** 5.12a
- **Ước lượng:** 8 giờ
- **File:**
  - `shell-windows/src/frames.fer`: thêm `SiteProcs` và các hàm `sp_*`; thêm cột `route` cho `FrameTree` và hàm `ft_by_route`.
  - `shell-windows/src/host.fer` (chưa kiểm): chọn process khi tạo top hoặc frame; dispatch theo `(slot, route)`.
- **Thiết kế:**

  ```fer
  pub struct SiteProcs { site: Vec<String>, slot: Vec<i32>, refs: Vec<i32>, next_route: Vec<i32> }
  pub fn sp_new() -> SiteProcs
  pub fn sp_find(sp: &SiteProcs, site: &str) -> i32                 // chỉ số, -1
  pub fn sp_add(sp: &mut SiteProcs, site: &str, slot: i32) -> i32    // refs = 0, next_route = 1
  pub fn sp_acquire(sp: &mut SiteProcs, i: i32) -> i32               // refs += 1, trả route mới (bỏ qua 0)
  pub fn sp_release(sp: &mut SiteProcs, i: i32) -> bool              // refs -= 1; true khi refs == 0
  pub fn ft_by_route(ft: &FrameTree, slot: i32, route: i32) -> i32
  ```

  - Chỉ có 2 chế độ: `per-tab` (mặc định, như 5.8) và `per-site`. Ladybird có 4 (`LB:Libraries/LibWebView/Settings.h:99-104`: PerTab, PerOrigin, PerSite, PerTabWithoutSiteIsolation).
  - Tạo top hoặc frame có proc ở chế độ per-site:
    1. `site = cmp_site(url)`, `i = sp_find(sp, site)`.
    2. `i == -1`: lấy spare làm process mới, `i = sp_add(sp, site, slot)`, rồi spawn spare khác.
    3. `route = sp_acquire(sp, i)`. Gửi `Init`, `FrameAttach`, `CookieSnapshot`, `Navigate` với `tab_id = route`.
    4. Ghi `slot` và `route` vào dòng FrameTree.
  - Message đến: tìm dòng bằng `ft_by_route(ft, slot, header.tab_id)`. Vai trò lấy theo dòng (`parent == 0` là top), không theo `RendSlots.role`.
  - Đóng trang hoặc frame: gửi `Shutdown` với `tab_id = route`. `sp_release` trả true thì Shutdown route 0, kill process, xóa dòng `SiteProcs`.
  - Process chết: mọi route của nó cùng crash. Top hiện sad-tab, frame chuyển `FT_CRASHED`.
  - `refs > 1` thì bật `BF_SHARED_PROCESS` (2048, 5.4) cho các trang trong process đó, vì đuổi khỏi bfcache phải kill process.
  - ponytail: trang bị redirect sang site khác vẫn ở process cũ. Nâng cấp: đổi process khi 102 báo `final_url` khác site.
- **Các bước:**
  1. Viết `SiteProcs`, `ft_by_route` và test.
  2. Nối vào chỗ tạo top và frame.
  3. Đổi dispatch sang `(slot, route)`.
- **Tham chiếu:** `LB:Libraries/LibWebView/Settings.h:99-104`, `LB:Libraries/LibWebView/CanonicalNavigable.cpp:1204-1240` (`process_to_host_for_site_isolation`), REWRITE:343.
- **Test:** `sp_acquire_release` (`ferra test shell-windows/src/frames.fer sp_`): `i = sp_add(sp, "https://a.test", 3)`. `sp_acquire` → 1, rồi 2. `sp_release` → false, rồi true. `sp_find(sp, "https://b.test")` → -1. Tay: chạy `--process-model=per-site`, mở 2 tab `http://127.0.0.1:8000/bfcache.html`. `tasklist /FI "IMAGENAME eq ferbrowser.exe"` ra 3 process (host, 1 renderer, 1 spare). Không có cờ thì ra 4.
- **Xong khi:** Test pass. Kiểm tay đạt.
- **Rủi ro:** Một trang crash kéo theo mọi tab cùng site. Đây là đánh đổi có chủ ý, nên chế độ này không phải mặc định.

#### 5.13 Devtools: transport RDP (TCP, khung `độ dài:JSON`)

- **Phụ thuộc:** không về thiết kế. Nối vào vòng lặp host của đợt 1, đang `Sleep(8)` (REWRITE:105).
- **Ước lượng:** 8 giờ
- **File:**
  - Tạo `shell-windows/src/devtools.fer` (tên theo REWRITE:126).
  - Sửa `shell-windows/src/main.fer`: thêm `mod devtools;` cạnh :29-35. Thêm cờ `--devtools` và `--devtools=<port>` ở :4783-4801.
  - Sửa `shell-windows/ferra.toml` (khối `[dependencies]`): thêm `json = { git = "https://github.com/ferra-lang/json.git", branch = "main" }`, giống `web/ferra.toml:8`. Máy không có mạng thì dùng `json = { path = "../../json" }`. Không để cả hai kiểu cùng lúc: Ferra từ chối một gói đến từ hai nguồn (`ferra.toml` gốc, comment ở :10-11). Commit kèm `shell-windows/ferra.lock`.
- **Thiết kế:**

  ```fer
  pub struct DtPkt { next: i32, json: String }   // next: -1 thiếu byte, -2 gói hỏng
  pub struct Dt {
      on: bool, port: i32, has_client: bool,
      lis_tx: Sender<TcpListener>, lis_rx: Receiver<TcpListener>,   // kênh-pool, xem Quy ước đọc
      con_tx: Sender<TcpStream>, con_rx: Receiver<TcpStream>,
      inbuf: Vec<u8>,
      pend: Vec<String>,      // gói đã tách nhưng chưa xử lý (đang chờ renderer, 5.14)
      // các field của 5.14–5.16 thêm vào đây
  }
  pub fn dt_new(port: i32) -> Dt                         // on = false khi port == 0
  pub fn dt_listen(dt: &mut Dt)
  pub fn dt_frame(json: &str) -> String                  // "<số byte>:<json>"
  pub fn dt_take_packet(buf: &Vec<u8>, pos: i32) -> DtPkt
  pub fn dt_read(dt: &mut Dt) -> Vec<String>             // accept + đọc + tách gói
  pub fn dt_send(dt: &mut Dt, json: &str)
  pub fn dt_drop_client(dt: &mut Dt)
  ```

  - Hằng: `DT_PORT_DEFAULT = 6000`, `DT_READ_MAX = 65536`, `DT_PACKET_MAX = 16777216`, `DT_WRITE_TIMEOUT_MS = 2000`.
  - `dt_listen`: `std::net::TcpListener::bind("127.0.0.1:<port>")`, rồi `set_nonblocking(true)`, rồi `send` vào `lis_tx`. In mốc `dt-listen port=<port>`. Bind lỗi thì in `dt-listen-fail <lỗi>`, đặt `on = false`. Trình duyệt vẫn chạy tiếp.
  - Chỉ bind `127.0.0.1`, không bind `0.0.0.0`. RDP cho phép chạy JS tùy ý trong trang, nên mở ra mạng là lỗ hổng.
  - `dt_read`, gọi mỗi vòng host:
    1. `try_recv` listener. `accept()` ra `Ok(s)`: chưa có client thì `s.set_nonblocking(true)`, cất vào `con_tx`, `has_client = true`, in `dt-client`, rồi gửi ngay greeting bằng `dt_send` (nội dung ở 5.14). Đã có client thì để `s` drop luôn (đóng kết nối). Ladybird cũng accept rồi bỏ kết nối thứ hai (`LB:Libraries/LibDevTools/DevToolsServer.cpp:92-99`). `Err("would block")` thì bỏ qua. Trả listener vào `lis_tx`.
    2. Có client: gọi `read_up_to(DT_READ_MAX)` tối đa 8 lần mỗi vòng. `Ok` rỗng là EOF, gọi `dt_drop_client`. `Err("would block")` thì dừng đọc. Lỗi khác cũng `dt_drop_client`. Có byte thì nối vào `inbuf`.
    3. Gọi `dt_take_packet` lặp lại tới khi `next == -1`. `next == -2` thì gửi `{"from":"root","error":"badPacket","message":"bad packet"}` rồi `dt_drop_client`.
    4. Bỏ phần đã tiêu khỏi `inbuf`: chép phần còn lại sang `Vec<u8>` mới.
  - `dt_take_packet`:
    - Tìm `:` (byte 58) trong tối đa 20 byte kể từ `pos`. Mọi byte trước nó phải là chữ số 48..57 và phải có ít nhất 1 chữ số. Sai thì `next = -2`.
    - Chưa thấy `:` mà mới có dưới 20 byte thì `next = -1`.
    - Độ dài lớn hơn `DT_PACKET_MAX` thì `-2`. Thân gói chưa về đủ thì `-1`.
    - Gói bulk (`bulk <actor> <type> <len>:`) có chữ cái trước `:`, nên rơi vào `-2`. Firefox chỉ dùng bulk cho tải file, không dùng cho console hay DOM.
    - Đủ gói thì `json = ferbrowser::net::net_bytes_to_string(buf, start, end)` (`src/net.fer:174`) và `next = end`.
  - `dt_frame`: `format!("{}:{}", json.len(), json)`. `len()` của String tính theo byte, đúng với RDP: Ladybird dùng `serialized.byte_count()` (`LB:Libraries/LibDevTools/Connection.cpp:57`).
  - `dt_send`: lấy stream từ `con_rx`. `set_nonblocking(false)`, rồi `set_write_timeout(DT_WRITE_TIMEOUT_MS)`, rồi `write_all_str(&dt_frame(json))`, rồi `set_nonblocking(true)`, rồi trả stream vào `con_tx`. Ghi lỗi thì `dt_drop_client`. Chuyển sang blocking để không phải giữ trạng thái "đã ghi một nửa" (cây DOM có thể vài MB).
  - `dt_drop_client`: `try_recv` stream rồi để nó drop, xóa `inbuf` và `pend`, `has_client = false`. Gọi hàm reset trạng thái actor của 5.14. In `dt-client-closed`.
  - Cờ: `--devtools` cho port 6000. `--devtools=N` lấy `N = ferbrowser::net::net_parse_int(...)` (`src/net.fer:316`); ngoài khoảng 1..65535 thì dùng 6000. Không có cờ thì `dt_new(0)` và không mở socket nào.
  - ponytail: cả server chạy trên luồng host và poll mỗi vòng (8 ms). Giới hạn: một client, không có bulk, gói lớn phải đợi ghi xong. Nâng cấp: luồng riêng, chờ cả socket lẫn event bằng `wait_any` (F.3a).
- **Các bước:**
  1. Thêm dep `json`, chạy `sh shell-windows/build.sh` một lần để cập nhật lock.
  2. Viết `dt_frame` và `dt_take_packet`, kèm 4 test.
  3. Viết `Dt`, `dt_new`, `dt_listen`, `dt_read`, `dt_send`, `dt_drop_client`.
  4. Parse cờ. Gọi `devtools::dt_listen` lúc host khởi động và `devtools::dt_read` trong vòng lặp host.
  5. Tạm cho mỗi gói nhận được trả lại `{"from":"root","error":"unrecognizedPacketType","message":"todo"}` để thử thông đường.
- **Tham chiếu:** `LB:Libraries/LibDevTools/Connection.cpp:45-60` (gửi), :118-134 (tách gói theo `:`), `LB:Libraries/LibDevTools/DevToolsServer.cpp:92-99` (một kết nối), :125-146 (định tuyến theo `to`). REWRITE:105 (vòng lặp `Sleep(8)`), :337-341.
- **Test:** (`ferra test shell-windows/src/devtools.fer dt_`)
  - `dt_frame_utf8`: `dt_frame("\"é\"")` → `4:"é"` (é là 2 byte).
  - `dt_take_packet_two`: buf = `2:{}3:[1]` → gói 1 là `{}` với `next = 4`; gói 2 từ pos 4 là `[1]` với `next = 9`; từ pos 9 thì `next = -1`.
  - `dt_take_packet_partial`: `10:{"a":` → `-1`; `12345` (chưa có `:`) → `-1`.
  - `dt_take_packet_bad`: `x:{}` → `-2`; `bulk a b 3:abc` → `-2`; `99999999:` → `-2` (lớn hơn `DT_PACKET_MAX`); 21 chữ số không có `:` → `-2`.
  - Tay: chạy `ferbrowser.exe --devtools`. Lệnh `py -c "import socket;s=socket.create_connection(('127.0.0.1',6000));print(s.recv(999))"` in ra greeting (sau 5.14) hoặc ít nhất không bị từ chối kết nối. Mở kết nối thứ hai thì bị đóng ngay.
- **Xong khi:** 4 test pass. Log có `dt-listen port=6000`. Kết nối từ Python thành công. Ngắt client rồi kết nối lại được.
- **Rủi ro:**
  - `set_nonblocking` trên Windows mới được kiểm qua disassembly (`FE:docs/SPEC.md:564-565`), FerBrowser chưa dùng bao giờ. `set_read_timeout`/`set_write_timeout` thì đã chạy thật (`src/net.fer:2036-2037`). Cách lùi: làm F.6 trước. Hoặc thay accept không chặn bằng một luồng chỉ làm accept: `std::thread::spawn(dt_accept_main, tx)` với `tx: Sender<TcpStream>` (Sender và TcpStream đều là `Send`, `FE:src/typecheck.rs:600-608`). Luồng đó bind cổng cố định, host `try_recv` lấy stream. Đọc thì dùng `set_read_timeout(1)`, coi `Err("timed out")` như `would block`.
  - Cổng 6000 đã có tiến trình khác chiếm. Cách lùi: dùng `--devtools=6001`.

#### 5.14 Devtools: actor, định tuyến và bảng packet

- **Phụ thuộc:** 5.13. Cần 5.1 (kind 46, 47, 144–147) để nối với renderer.
- **Ước lượng:** 10 giờ
- **File:**
  - `shell-windows/src/devtools.fer`: thêm phần actor.
  - `shell-windows/src/host.fer` (chưa kiểm): gọi `dt_*` trong vòng lặp. Gửi outbox của `Dt` tới renderer. Báo các sự kiện tab/điều hướng.
- **Thiết kế:**
  - Phạm vi: một client. Mỗi lúc chỉ inspect một tab (`dt.tab`). Chỉ top frame; iframe (5.8) không hiện trong devtools.
  - Gói ra được dựng bằng nối chuỗi, không dựng cây `json`. Chuỗi lấy từ trang (title, url, text, attr) luôn đi qua `json::escape` (`JSON:133`, trả về chuỗi đã có dấu nháy). Hàm phụ `dt_reply(actor: &str, fields: &str) -> String` cho ra `{"from":<actor>` + `,` + `fields` + `}` (bỏ dấu phẩy khi `fields` rỗng). Không dùng `format!` cho JSON. Nếu buộc phải dùng thì `{`/`}` phải viết thành `{{`/`}}` (mẫu `src/jstest.fer:529-531`).
  - Gói vào được parse bằng `let mut doc = json::null(); match json::parse(&text, &mut doc) {...}` (giống `web/src/lib.fer:474-475`). Đọc field bằng `json::child(&doc, json::root(&doc), "to")`, `json::as_string`, `json::as_i64`, `json::as_bool`, `json::len`, `json::child_at` (`JSON:760-884`). Parse lỗi thì gọi `dt_drop_client`.
  - Tên actor:

    | Actor | Tên | Ghi chú |
    |---|---|---|
    | Root | `root` | |
    | Device, Preference, Process, ParentAccessibility | `server0-device1`, `server0-preference1`, `server0-process1`, `server0-parentaccessibility1` | Cố định |
    | Tab | `server0-tab<b>` | `b = tab id + 1` = `browserId`. Không dùng 0, vì client có chỗ coi 0 là "không có" (chưa kiểm phía Firefox; cộng 1 cho chắc) |
    | Watcher, TargetConfiguration, ThreadConfiguration, BreakpointList, Blackboxing, NetworkParent | `server0-watcher1`, `server0-tconf1`, `server0-thconf1`, `server0-breakpointlist1`, `server0-blackboxing1`, `server0-network1` | Một watcher cho mỗi kết nối, gắn với `dt.tab` |
    | Target theo thế hệ `g` | `server0-frame<g>`, `-console<g>`, `-thread<g>`, `-inspector<g>`, `-accessibility<g>`, `-cssprops<g>`, `-stylesheets<g>`, `-walker<g>`, `-pagestyle<g>`, `-layout<g>`, `-highlighter<g>` | `g = dt.gen` |
    | Node | `server0-node<g>-<id>` | `id` là id node trong `Document` của renderer |

  - Ladybird đặt tên theo `server<id>-<base><n>` (`LB:Libraries/LibDevTools/DevToolsServer.h:47`). Firefox không đọc cấu trúc tên, chỉ dùng như khóa.
  - Thế hệ `gen` tăng khi: `watchTargets` (Ladybird cũng tạo target mới mỗi lần, `LDT:WatcherActor.cpp:205-224`), commit document mới (`dt_on_commit`), đổi tab inspect. Actor theo thế hệ cũ, hoặc tab không còn, đều thành actor lạ. Nhờ vậy không phải giữ registry actor.
  - Định tuyến: `dt_split(name) -> DtName { base: String, n: i32, id: i32 }`. Bỏ tiền tố `server0-`, lấy phần chữ làm `base`, số liền sau làm `n`, phần `-<số>` sau đó làm `id` (không có thì -1). Với `root` thì `base = "root"`.
  - Lỗi, đúng chữ của Ladybird (`LB:Libraries/LibDevTools/Actor.cpp:97-130`, `LB:Libraries/LibDevTools/DevToolsServer.cpp:125-146`):
    - Thiếu `to`: `{"from":"root","error":"missingParameter","message":"Missing parameter: 'to'"}`.
    - Actor lạ: `{"from":"root","error":"unknownActor","message":"Unknown actor: '<to>'"}`. Gói lỗi này đi từ root, không từ actor lạ.
    - Thiếu `type`: `{"from":<to>,"error":"missingParameter","message":"Missing parameter: 'type'"}`.
    - Type lạ: `{"from":<to>,"error":"unrecognizedPacketType","message":"Unrecognized packet type: '<type>'"}`.
    - Thiếu tham số bắt buộc (`browserId`, `targetType`, `resourceTypes`, `text`, `node`, `url`, `typeName`): `missingParameter` với tên tham số, gửi từ actor đó.
  - Field thêm vào `Dt`:

    ```fer
    tab: i32,                 // tab id đang inspect, -1 = chưa có
    gen: i32,                 // thế hệ target, 0 = chưa có target
    w_targets: bool, w_console: bool, w_errors: bool,
    tlc_armed: bool,          // đã listTabs, chưa gửi tabListChanged
    wait_kind: i32,           // 0 = không chờ, 47 = chờ DomTree
    wait_actor: String, wait_pkt: String,   // wait_pkt: gói đang chờ, xử lý lại khi có trả lời (5.16)
    wait_since: f64, wait_req: i32, req_seq: i32,
    pd_on: bool, pd_url: String, pd_title: String,   // document event chờ gửi sau listFrames
    out: Vec<String>,         // gói JSON chờ gửi; dt_flush gửi qua dt_send
    // outbox cho host:
    rq_kind: Vec<i32>, rq_tab: Vec<i32>, rq_id: Vec<i32>, rq_text: Vec<String>,
    // 5.15 thêm: ev_*, con_*; 5.16 thêm: dom, dom_idx, dom_nkids, dom_ok, dom_dirty
    ```

  - Kind của outbox: 46 `EvalJs`, 47 `GetDomTree`, gửi qua IPC tới renderer top đang hiện của `rq_tab`. 1001 điều hướng (`rq_text` = url), 1002 tải lại, 1003 lùi, 1004 tới: host gọi đúng hàm mà thanh địa chỉ và nút bấm đang gọi (đợt 1, tên chưa kiểm). Tab không có renderer sống: 46 thì gọi ngay `dt_on_eval_result(dt, id, 10, "renderer not available")`, 47 thì `dt_on_dom_fail(dt, id)`.
  - API:

    ```fer
    pub struct DtTabs { id: Vec<i32>, title: Vec<String>, url: Vec<String> }  // host dựng từ kho Tab, ≤ MAX_TABS
    pub fn dt_input(dt: &mut Dt, tabs: &DtTabs, json: &str)   // đang chờ thì đẩy vào dt.pend, không thì dt_handle
    pub fn dt_handle(dt: &mut Dt, tabs: &DtTabs, json: &str)  // thuần: chỉ ghi dt.out và outbox, không đụng socket
    pub fn dt_tick(dt: &mut Dt, tabs: &DtTabs, now_ms: f64)   // timeout chờ, xả pend
    pub fn dt_flush(dt: &mut Dt)                              // gửi dt.out rồi xóa
    pub fn dt_rq_clear(dt: &mut Dt)
    pub fn dt_on_tabs_changed(dt: &mut Dt)                    // mở hoặc đóng tab
    pub fn dt_on_tab_closed(dt: &mut Dt, tab: i32)
    pub fn dt_on_nav_start(dt: &mut Dt, tab: i32, url: &str)
    pub fn dt_on_commit(dt: &mut Dt, tabs: &DtTabs, tab: i32, url: &str, title: &str)
    pub fn dt_on_title(dt: &mut Dt, tabs: &DtTabs, tab: i32)
    // 5.15: dt_on_console, dt_on_eval_result; 5.16: dt_on_dom_tree, dt_on_dom_fail, dt_on_dom_mutated
    ```

  - Chờ: chỉ `getWalker`, và `children`/`querySelector` khi cây DOM đã cũ, là phải chờ renderer (5.16). Trong lúc chờ, gói mới vào `dt.pend` và được xử lý theo đúng thứ tự sau khi có trả lời. Quá 5000 ms thì trả `{"from":<wait_actor>,"error":"unknownError","message":"renderer timeout"}`, bỏ `wait_pkt`, rồi xả `pend`.
  - ponytail: chặn mọi gói khi đang chờ, nên trả lời luôn đúng thứ tự. Giá phải trả: chờ cây DOM thì cả toolbox chậm theo. Nâng cấp: mỗi actor một hàng đợi, như `LB:Libraries/LibDevTools/Actor.cpp:42-96`.
  - Mô tả dùng lại nhiều lần (hằng chuỗi hoặc hàm nhỏ):
    - `dt_tab_desc(b, title, url)`: `{"actor":"server0-tab<b>","title":T,"url":U,"browserId":b,"browsingContextID":b,"outerWindowID":b,"traits":{"watcher":true,"supportsReloadDescriptor":true,"supportsNavigation":true}}` (`LDT:TabActor.cpp:87-104`).
    - `DT_PROCESS_DESC`: `{"actor":"server0-process1","id":0,"isParent":true,"isWindowlessParent":false,"traits":{"watcher":true,"supportsReloadDescriptor":true}}` (`LDT:ProcessActor.cpp:30-43`).
    - `DT_WATCHER_TRAITS`: `{"shared_worker":false,"service_worker":false,"frame":true,"process":false,"worker":false,"resources":{...}}`. Trong `resources` có 24 khóa, chép đúng từ `LDT:WatcherActor.cpp:250-287`. Mười hai khóa là true: `console-message`, `cookies`, `document-event`, `error-message`, `indexed-db`, `jstracer-state`, `jstracer-trace`, `local-storage`, `network-event`, `session-storage`, `source`, `thread-state`. Mười hai khóa là false: `Cache`, `css-change`, `css-message`, `css-registered-properties`, `extension-storage`, `last-private-context-exit`, `network-event-stacktrace`, `platform-message`, `reflow`, `server-sent-event`, `stylesheet`, `websocket`. Khóa true mà FerBrowser không sinh dữ liệu thì chỉ nhận watch rồi im lặng. Ladybird làm vậy để Firefox không bật "legacy listener" (`LDT:WatcherActor.cpp:178-185`).
    - `dt_target_form(g, b, title, url)`: `{"actor":"server0-frame<g>","targetType":"frame","title":T,"url":U,"browsingContextID":b,"followWindowGlobalLifeCycle":true,"innerWindowId":g,"isPopup":false,"isPrivate":false,"outerWindowID":b,"processID":1,"topInnerWindowId":g,"isTopLevelTarget":true,"traits":{"frames":true,"isBrowsingContext":true,"logInPage":false,"navigation":true,"supportsTopLevelTargetFlag":true,"watchpoints":false},"accessibilityActor":"server0-accessibility<g>","consoleActor":"server0-console<g>","cssPropertiesActor":"server0-cssprops<g>","inspectorActor":"server0-inspector<g>","styleSheetsActor":"server0-stylesheets<g>","threadActor":"server0-thread<g>"}` (`LDT:FrameActor.cpp:258-302`). `innerWindowId` dùng `g`: Ladybird tăng nó mỗi lần điều hướng (`LDT:TabActor.cpp:113-118`).
    - `dt_frames(b, title, url)`: `[{"id":b,"title":T,"url":U}]` (`LDT:FrameActor.cpp:28-39`).
    - `dt_res(kind, items)`: `{"type":"resources-available-array","array":[["<kind>",[items]]]}` (`LDT:FrameActor.cpp:43-54`, :580-603).
  - Bảng packet (cột "Trả lời" là các field nằm cạnh `"from":<actor>`; `{}` nghĩa là chỉ có `from`):

    | Actor | `type` vào | Trả lời | Việc phụ / gói gửi thêm | Tham chiếu |
    |---|---|---|---|---|
    | (khi client nối) | — | Gói chào: `{"from":"root","applicationType":"browser","traits":{"sources":true,"highlightable":true,"customHighlighters":true,"networkMonitor":true}}` | | `LDT:RootActor.cpp:19-35` |
    | root | `connect` | `{}` | | `LDT:RootActor.cpp:49-52` |
    | root | `getRoot` | `"selected":0,"deviceActor":"server0-device1","parentAccessibilityActor":"server0-parentaccessibility1","preferenceActor":"server0-preference1"` | | :54-68 |
    | root | `listTabs` | `"tabs":[dt_tab_desc...]`, mỗi tab trong `DtTabs` một mục | `tlc_armed = true` | :149-162 |
    | root | `getTab{browserId}` | `"tab":dt_tab_desc`. Không có tab thì `{}` | | :90-122 |
    | root | `listProcesses` | `"processes":[DT_PROCESS_DESC]` | | :130-141 |
    | root | `getProcess{id}` | `id == 0` thì `"processDescriptor":DT_PROCESS_DESC`, khác thì `{}` | | :70-88 |
    | root | `listAddons` / `listWorkers` / `listServiceWorkerRegistrations` | `"addons":[]` / `"workers":[]` / `"registrations":[]` | | :124-147, :164-168 |
    | root (sự kiện) | — | `{"from":"root","type":"tabListChanged"}` | Gửi khi mở/đóng tab và `tlc_armed`, rồi hạ cờ | :173-183 |
    | device1 | `getDescription` | `"value":{"apptype":"ferbrowser","name":"FerBrowser","brandName":"FerBrowser","version":DT_APP_VERSION,"appbuildid":DT_APP_VERSION,"platformbuildid":DT_APP_VERSION,"platformversion":DT_PLATFORM_VERSION,"useragent":<ferbrowser::net::net_user_agent()>,"os":"WINNT","arch":"x86_64"}` | `DT_APP_VERSION = "0.1.0"` (`shell-windows/ferra.toml:3`), `DT_PLATFORM_VERSION = "152.0"` | `LDT:DeviceActor.cpp:30-55`; UA ở `src/net.fer:56` |
    | preference1 | `getBoolPref` | `"value":false` | | `LDT:PreferenceActor.cpp:31-36` |
    | process1 | mọi type | unrecognizedPacketType | | `LDT:ProcessActor.cpp:25-28` |
    | parentaccessibility1 | `bootstrap` | `"state":{"canBeDisabled":true,"canBeEnabled":true}` | `enable` thì trả unrecognized (ponytail: không có panel accessibility) | `LDT:ParentAccessibilityActor.cpp:27-36` |
    | tab<b> | `getWatcher` | `"actor":"server0-watcher1","traits":DT_WATCHER_TRAITS` | `b - 1` khác `dt.tab` thì: `dt.tab = b - 1`, `gen += 1`, hạ mọi cờ `w_*`, bỏ chờ | `LDT:TabActor.cpp:43-53` |
    | tab<b> | `getFavicon` | `"favicon":null` | | :35-41 |
    | tab<b> | `reloadDescriptor` / `navigateTo{url}` / `goBack` / `goForward` | `{}` | outbox 1002 / 1001 / 1003 / 1004 | :55-82 |
    | watcher1 | `watchTargets{targetType}` | `"frame"`: `{}`. Loại khác: unrecognized | Sau `{}`: `gen += 1`, `w_targets = true`, gửi `{"from":"server0-watcher1","type":"target-available-form","target":dt_target_form}`, rồi `{"from":"server0-frame<g>","type":"frameUpdate","frames":dt_frames}` | `LDT:WatcherActor.cpp:205-224`, :369-375; `LDT:FrameActor.cpp:231-237` |
    | watcher1 | `watchResources{resourceTypes}` | `{}` | Bật `w_console`/`w_errors` theo `console-message`/`error-message`. Loại khác nhận rồi bỏ qua. Document event luôn được gửi, không cần cờ (Ladybird cũng vậy, `LDT:FrameActor.cpp:746-775`). Lần đầu bật `w_console` hoặc `w_errors` thì gửi lại vòng đệm console (5.15) | :121-203 |
    | watcher1 | `unwatchTargets` / `unwatchResources` | `{}` | Hạ cờ tương ứng. Ladybird không có hai handler này, trả `unrecognizedPacketType` mà Firefox vẫn chạy (`LB:Documentation/DevTools.md:436-449`). Thêm để hạ cờ, khỏi gửi sự kiện cho toolbox đã đóng | |
    | watcher1 | `getTargetConfigurationActor` | `"configuration":{"actor":"server0-tconf1","configuration":{},"traits":{"supportedOptions":{...}}}`. 17 option đều false, chép từ `LDT:TargetConfigurationActor.cpp:43-60` | | `LDT:WatcherActor.cpp:100-109` |
    | watcher1 | `getThreadConfigurationActor` | `"configuration":{"actor":"server0-thconf1"}` | | :111-120; `LDT:ThreadConfigurationActor.cpp:56-62` |
    | watcher1 | `getBreakpointListActor` / `getBlackboxingActor` / `getNetworkParentActor` | `"breakpointList":"server0-breakpointlist1"` / `"blackboxing":"server0-blackboxing1"` / `"network":"server0-network1"` | | :67-88 |
    | watcher1 | `getParentBrowsingContextID{browsingContextID}` | `"browsingContextID":<giá trị vào>` | | :90-98 |
    | tconf1, thconf1 | `updateConfiguration` | `{}` | | `LDT:TargetConfigurationActor.cpp:29-36`, `LDT:ThreadConfigurationActor.cpp:33-51` |
    | breakpointlist1 | `setBreakpoint`, `removeBreakpoint`, `setXHRBreakpoint`, `removeXHRBreakpoint`, `setActiveEventBreakpoints` | `{}` | ponytail: không có debugger | `LDT:BreakpointListActor.cpp:31`, :87-91 |
    | blackboxing1 | `blackbox`, `unblackbox` | `{}` | | `LDT:BlackboxingActor.cpp:75-82` |
    | network1 | `getNetworkThrottling` | `"state":null` | | `LDT:NetworkParentActor.cpp:42-46` |
    | network1 | `getBlockedUrls` | `"urls":[]` | | :65-69 |
    | network1 | `setPersist`, `setNetworkThrottling`, `clearNetworkThrottling`, `setSaveRequestAndResponseBodies`, `setBlockedUrls`, `blockRequest`, `unblockRequest`, `override`, `removeOverride` | `{}` | | :30-95 |
    | frame<g> | `listFrames` | `"frames":dt_frames` | Sau đó, nếu `pd_on`, gửi ba document event `dom-loading`, `dom-interactive`, `dom-complete` rồi hạ `pd_on` | `LDT:FrameActor.cpp:213-218`, :247-256 |
    | frame<g> | `listWorkers` | `"workers":[]` | | :220-226 |
    | frame<g> | `detach` | `{}` | | :172-183 |
    | frame<g> | `reload` / `goBack` / `goForward` | `{}` | outbox 1002 / 1003 / 1004 | :185-211 |
    | thread<g> | `attach`, `reconfigure`, `skipBreakpoints` | `{}` | | `LDT:ThreadActor.cpp:49-54`, :139-143 |
    | thread<g> | `getAvailableEventBreakpoints` | `"value":[]` | | :145-151 |
    | thread<g> | `sources` | `"sources":[]` | | :153-168 |
    | thread<g> | `resume` | `"error":"wrongState","message":"Cannot resume while the thread is running"` | | :56-60, :316-322 |
    | thread<g> | `frames` | `"error":"wrongState","message":"Stack frames are only available while the thread is paused"` | | :170-174 |
    | thread<g> | `interrupt` | `"error":"unsupported","message":"interrupt is not supported"` | Ladybird chỉ trả `unsupported` khi `when != "onNext"`; FerBrowser trả cho mọi trường hợp | :111-137 |
    | accessibility<g> | `bootstrap` | `"state":{"enabled":false}` | | `LDT:AccessibilityActor.cpp:42-50` |
    | accessibility<g> | `getSimulator` | `"simulator":null` | | :52-59 |
    | accessibility<g> | `getTraits` | `"traits":{"tabbingOrder":true}` | `getWalker` thì trả unrecognized (ponytail) | :61-69 |
    | console<g> | xem 5.15 | | | |
    | inspector, walker, node, pagestyle, highlighter, layout, cssprops, stylesheets | xem 5.16 | | | |

  - Điều hướng và đổi target. Ladybird đổi target ở `on_navigation_finished` (`LDT:FrameActor.cpp:791-809`). FerBrowser đổi ở 103 `NavCommitted`, vì renderer mới bắt đầu làm việc từ lúc commit (REWRITE:478). Nếu đổi muộn hơn thì console và DOM của document mới sẽ bị gắn vào target cũ.
    - `dt_on_nav_start(tab, url)`: host gọi lúc gửi `Navigate` (3) và lúc bắt đầu `host_restore` (5.4). Nếu `tab == dt.tab` và `gen > 0`: gửi `{"from":"server0-frame<g>",` + `dt_res("document-event", {"resourceType":"document-event","name":"will-navigate","time":<ms epoch>,"isFrameSwitching":false,"newURI":url})` (`LDT:FrameActor.cpp:746-775`, :777-789). Nếu walker đang sống (`dom_ok`) thì gửi thêm `{"from":"server0-walker<g>","type":"root-destroyed","node":<node form của root>}` (`LDT:WalkerActor.cpp:1061-1076`, Ladybird gọi từ `LDT:InspectorActor.cpp:129-135`) và đặt `dom_ok = false`.
    - `dt_on_commit(tabs, tab, url, title)`: host gọi ở 103 và ở `host_restore`. Nếu `tab == dt.tab` và `w_targets`:
      1. Gửi `{"from":"server0-watcher1","type":"target-destroyed-form","target":dt_target_form(g cũ),"options":{"isTargetSwitching":true,"shouldDestroyTargetFront":true}}` (`LDT:WatcherActor.cpp:377-388`).
      2. `gen += 1`. Bỏ eval đang chờ và cây DOM cũ. Xóa các dòng console của tab này khỏi vòng đệm.
      3. Gửi `target-available-form` với target mới, rồi `frameUpdate` từ `frame<g mới>`.
      4. Đặt `pd_on = true`, `pd_url = url`, `pd_title = title`.
      - Thứ tự 1 → 3 lấy theo `LDT:WatcherActor.cpp:330-339`.
    - `dt_on_title(tabs, tab)`: host gọi ở 106 `TitleChanged`. Tab đang inspect và đã có target thì gửi `frameUpdate` với title mới.
    - `dt_on_tab_closed(tab)`: nếu là tab đang inspect thì `dt.tab = -1`, `gen += 1`. Sau đó gọi `dt_on_tabs_changed`.
    - Document event lúc chờ `listFrames`: `dom-loading` và `dom-interactive` có `url`; `dom-interactive` có thêm `title`; `dom-complete` không có `url` (`LDT:FrameActor.cpp:247-256`, :754-759).
- **Các bước:**
  1. Viết `dt_reply`, `dt_split`, bốn hàm báo lỗi, các hàm mô tả.
  2. Viết `dt_handle` theo bảng, mỗi actor một hàm `dt_h_<base>(dt, tabs, doc, to, ty)`.
  3. Viết `dt_input`, `dt_tick`, `dt_flush`, xả `pend`.
  4. Viết `dt_on_*` cho tab và điều hướng.
  5. Trong `host.fer`: mỗi vòng gọi `dt_read` → `dt_input` cho từng gói → `dt_tick` → gửi outbox → `dt_rq_clear` → `dt_flush`. Gọi `dt_on_*` ở `Navigate`, 103, 106, mở/đóng tab.
- **Tham chiếu:** Như ở cột cuối của bảng. Thứ tự gói Firefox gửi khi mở phiên: `LB:Documentation/DevTools.md:62-155`. Inspect DOM, console và lúc đóng phiên: :157-458.
- **Test:** (`ferra test shell-windows/src/devtools.fer dt_handle`). Dùng `dt_new(0)` (không mở socket) và `DtTabs` giả có hai tab, id 0 và 3. Mọi gói trong `dt.out` phải parse được bằng `json::parse`.
  - `dt_handle_get_root`: `{"to":"root","type":"getRoot"}` → một gói, `from == "root"`, `deviceActor == "server0-device1"`.
  - `dt_handle_list_tabs`: tab 3 có title `B"q` → hai mục, `browserId` là 1 và 4, title giải mã lại đúng `B"q`. `tlc_armed` bật.
  - `dt_handle_errors`: thiếu `to` → `missingParameter`. `to = "server0-frame9"` khi `gen = 0` → `unknownActor`, `from == "root"`. `{"to":"root","type":"nope"}` → `unrecognizedPacketType`.
  - `dt_handle_watch_targets`: `getWatcher` (tab 4) → `watchTargets{"frame"}` → ba gói theo thứ tự: `{"from":"server0-watcher1"}`, `target-available-form` có `consoleActor == "server0-console1"`, `frameUpdate`.
  - `dt_handle_commit_switch`: tiếp test trên rồi `dt_on_commit(tab 3)` → `target-destroyed-form` (frame1), `target-available-form` (frame2), `frameUpdate`. Sau đó `listFrames` gửi tới frame1 → `unknownActor`. Gửi tới frame2 → `frames` rồi ba document event.
  - `dt_handle_pend_order`: đặt `wait_kind = 47`, đưa vào `getRoot` rồi `listTabs` → `dt.out` rỗng. Gọi `dt_tick` với `now` quá 5000 ms → lỗi `renderer timeout`, rồi trả lời `getRoot`, rồi `listTabs`, đúng thứ tự.
- **Xong khi:** 6 test pass. Firefox `about:debugging` → Setup → Network Location `localhost:6000` → Connect. Danh sách tab hiện đúng title và URL. Bấm Inspect thì toolbox mở được, tab Console không báo lỗi kết nối.
- **Rủi ro:**
  - Firefox mới gọi thêm packet ngoài bảng, hoặc đòi field mới. Cách xử lý: hàm báo `unrecognizedPacketType` in thêm mốc log `dt-unknown <to> <type>`, đọc log là biết thiếu gì. Cần xem Firefox thật trả gì thì làm như `LB:Documentation/DevTools.md:459-515` (chạy `firefox --start-debugger-server 6000` rồi bắt gói). Mỗi packet thiếu thì thêm một dòng vào bảng. Giới hạn 8 giờ cho việc dò này (xem Rủi ro lớn).
  - Firefox báo runtime quá cũ hoặc quá mới so với nó. Cách xử lý: sửa `DT_PLATFORM_VERSION` cho khớp bản Firefox đang dùng. Ladybird cũng hằng số hóa giá trị này (`LDT:DeviceActor.cpp:46`).

#### 5.15 Console và eval

- **Phụ thuộc:** 5.14. Cần 5.1 (kind 46, 144, 145).
- **Ước lượng:** 8 giờ
- **File:**
  - `src/jsbuiltins.fer:671-675`: id riêng cho info/warn/error/debug.
  - `src/jsbuiltin3.fer:1864-1886`: tính mức rồi push.
  - `src/js.fer:292`, :446, :557: thêm cột `console_lv`.
  - `src/jshost.fer:118-127`: thêm `js_console_push`, `js_console_drain_lv`.
  - 17 chỗ push hiện có (đếm bằng `grep -rn 'console_buf.push' src shell-windows/src`): `src/jsbuiltin3.fer:1885`, :1897; `src/jsinterp.fer:21`, :1337; `src/webhost.fer:999`, :4003, :4797, :4806, :4815, :4858, :5386, :5429, :5539, :5629, :5645, :5652, :7424.
  - `src/webhost.fer` cạnh `web_page_console_drain` (:6354-6356): `web_page_console_drain_lv`, `EvalOut`, `web_page_eval`.
  - `shell-windows/src/renderer.fer` (theo REWRITE:366, chưa kiểm): gửi 144, xử lý 46.
  - `shell-windows/src/devtools.fer`: console actor, vòng đệm console, eval.
  - Tạo `scripts/devtools_smoke.py`, cạnh `scripts/feros-amalgamate.py` sẵn có.
- **Thiết kế:**
  - Mức console. Hiện `log/info/warn/error/debug` cùng id 1600 (`src/jsbuiltins.fer:671-675`), nên mất mức. Đổi `info` → 1610, `warn` → 1611, `error` → 1612, `debug` → 1613. Dải 1610–1619 đang trống. Id 1500–1799 đều vào `js_nat_misc2` (`src/jsbuiltins.fer:11-24`, `src/jsbuiltin3.fer:1806`), nên không phải sửa dispatch.
  - `src/jsbuiltin3.fer:1864` đổi thành `if id == 1600 || id == 1604 || (id >= 1610 && id <= 1613) {`. Thêm `let lv = if id == 1604 { 3 } else if id >= 1610 { id - 1609 } else { 0 };`. Mức: 0 log, 1 info, 2 warn, 3 error, 4 debug, đúng field `level` của 144 (5.1).
  - `JsVm` thêm `console_lv: Vec<i32>` ngay sau `console_buf` (`src/js.fer:292`). Khởi tạo ở :446 và struct literal :557.
  - `src/jshost.fer`, cạnh `js_console_drain`:

    ```fer
    pub fn js_console_push(vm: &mut JsVm, lv: i32, line: String) {
        if vm.console_print { println!("{}", line); }   // chuyển println ở các chỗ gọi vào đây
        vm.console_buf.push(line);
        vm.console_lv.push(lv);
    }
    pub fn js_console_drain_lv(vm: &mut JsVm, lv: &mut Vec<i32>) -> Vec<String> {
        let mut i = 0;
        while i < vm.console_lv.len() { lv.push(vm.console_lv[i]); i += 1; }
        return js_console_drain(&mut *vm);
    }
    ```

    `js_console_drain` (:118-127) thêm `vm.console_lv.truncate(0);` cạnh `vm.console_buf.truncate(0);`, để người gọi cũ không làm lệch hai cột.
  - Thay cả 17 chỗ `...console_buf.push(x)` bằng `js_console_push(<vm>, LV, x)`. Bỏ `println!` đi kèm nếu có, vì `js_console_push` đã in. Mức 3: `src/webhost.fer:999`, :4003, :4858, :5386, :5429, :5539, :7424 và `src/jsinterp.fer:1337` (Uncaught in promise). Mức 2: `src/jsinterp.fer:21` (vượt giới hạn thời gian). Còn lại mức 0. Chỗ nào chưa chắc thì để 0: sai mức chỉ làm đổi màu dòng. Xong thì `grep -rn 'console_buf.push' src shell-windows/src` chỉ còn đúng 1 dòng, nằm trong `js_console_push`.
  - `src/webhost.fer`:

    ```fer
    pub fn web_page_console_drain_lv(page: &mut WebPage, lv: &mut Vec<i32>) -> Vec<String> {
        return js_console_drain_lv(&mut page.vm, lv);
    }
    pub struct EvalOut { kind: i32, text: String }
    pub fn web_page_eval(page: &mut WebPage, src: &str) -> EvalOut {
        return web_vm_eval(&mut page.vm, src);   // ghi field của vm phải qua &mut JsVm một tầng (:480-485)
    }
    fn web_vm_eval(vm: &mut JsVm, src: &str) -> EvalOut {
        vm.deadline_ns = std::time::monotonic_nanos() + 5000000000;   // 5 s, bằng hạn mỗi script lúc load (:5667-5670)
        let r = js_run(&mut *vm, src);
        vm.deadline_ns = 0;                                            // về lại trạng thái sau load (:5751-5753)
        vm.step_limit = 200000000;
        if !r.ok { return EvalOut { kind: 10, text: r.error.clone() }; }
        let v = r.value;
        let e = String::from("");
        if v.k == 0 { return EvalOut { kind: 4, text: e }; }
        if v.k == 1 { return EvalOut { kind: 5, text: e }; }
        if v.k == 2 { return EvalOut { kind: if v.n != 0.0 { 2 } else { 3 }, text: e }; }
        if v.k == 3 {
            let x = v.n;
            if x != x { return EvalOut { kind: 6, text: e }; }
            if x > 1.7976931348623157e308 { return EvalOut { kind: 7, text: e }; }
            if x < -1.7976931348623157e308 { return EvalOut { kind: 8, text: e }; }
            return EvalOut { kind: 0, text: js_num_to_string(x) };
        }
        if v.k == 4 { return EvalOut { kind: 1, text: js_to_string(&mut *vm, &v) }; }
        return EvalOut { kind: 9, text: js_inspect(&mut *vm, &v, 0) };
    }
    ```

    Dựa trên: `js_run` (`src/jshost.fer:35-59`), kind của `JsVal` (`src/js.fer:13-16`), `js_num_to_string` (:948), `js_to_string` (:1262), `js_inspect` (`src/jsbuiltin3.fer:2106`). Bảng kind của 145 đã định ở 5.1.
  - ponytail: `-0` ra `"0"`. Symbol (k 6) đi theo nhánh 9.
  - Renderer (`renderer.fer`, đợt 1, chưa kiểm):
    - Mỗi vòng, thay lời gọi drain console hiện có bằng `web_page_console_drain_lv`. Mỗi dòng: in `ferbrowser: console: <line>` như `sh_print_console` (`shell-windows/src/main.fer:1689-1696`), rồi gửi 144 `ConsoleMessage{level, ts_ms: std::time::unix_now_millis(), text}` (`FE:docs/SPEC.md:517`). Cắt `text` ở `CONSOLE_TEXT_MAX` byte.
    - Tối đa 100 dòng mỗi vòng. Dư thì bỏ, rồi gửi thêm một dòng mức 2 `"<n> console lines dropped"`. ponytail: trang log dồn dập sẽ mất dòng. Nâng cấp: giữ phần dư sang vòng sau.
    - 144 luôn được gửi, kể cả khi không bật devtools. Host tự bỏ nếu `dt.on` tắt.
    - Nhận 46 `EvalJs{req_id, source}`: `let o = web_page_eval(&mut page, &source);`. Drain console ngay, để dòng log do eval sinh ra đi trước kết quả. Rồi gửi 145 `EvalResult{req_id, kind: o.kind, text: o.text}`, `text` cắt ở `CONSOLE_TEXT_MAX`. Eval có thể sửa DOM, nên sau đó đánh dấu cần layout/vẽ như sau một task bình thường (tên hàm của đợt 1, chưa kiểm).
    - Renderer đang đóng băng (5.2) không nhận 46, vì host chỉ gửi tới renderer top đang hiện của tab.
  - Host và `devtools.fer`:
    - 144 → `dt_on_console(dt, tab, level, ts, text)`. 145 → `dt_on_eval_result(dt, req_id, kind, text)`. Chỉ nhận từ renderer top đang hiện (frame con thì bỏ, đúng như đã ghi ở 5.8).
    - Vòng đệm console: `con_tab: Vec<i32>, con_lv: Vec<i32>, con_ts: Vec<i64>, con_text: Vec<String>`, tối đa `DT_CON_MAX = 200` dòng. Đầy thì `remove(0)` ở cả bốn cột (`FE:docs/SPEC.md:524`). `dt.on` tắt thì không ghi gì.
    - Có client, `tab == dt.tab`, `gen > 0` và `w_console`: gửi ngay một gói:

      `{"from":"server0-frame<g>","type":"resources-available-array","array":[["console-message",[{"level":L,"filename":"<eval>","lineNumber":1,"columnNumber":1,"timeStamp":ts,"arguments":[<json::escape(text)>]}]]]}`

      `L` theo mức: 0 `"log"`, 1 `"info"`, 2 `"warn"`, 3 `"error"`, 4 `"debug"` (`LDT:FrameActor.cpp:438-481`). Không có vị trí nguồn thì dùng `<eval>`, dòng 1, cột 1, như Ladybird (:495-499). Khung gói theo :580-603.
    - Lần đầu bật `w_console` trong `watchResources`: sau `{}`, gửi một gói như trên chứa mọi dòng trong vòng đệm có `con_tab == dt.tab`, theo thứ tự cũ tới mới (`LDT:WatcherActor.cpp:170-175`, :188-191).
    - `dt_on_commit` (5.14) xóa khỏi vòng đệm các dòng của tab đó, vì chúng thuộc document cũ.
    - ponytail: lỗi "Uncaught ..." đi như `console-message` mức `"error"`. Firefox hiện dòng đỏ nhưng không có stack. Nâng cấp khi renderer có stack: gửi `error-message` với `pageError` như `LDT:FrameActor.cpp:546-577`.
  - Console actor `server0-console<g>`:

    | `type` vào | Trả lời | Việc phụ | Tham chiếu |
    |---|---|---|---|
    | `evaluateJSAsync{text}` | `"resultID":"server0-console<g>-<n>"`, `n = dt.ev_seq` rồi tăng | `eager == true` thì dừng tại đây. Đã có `DT_EVAL_MAX = 16` eval chờ thì gửi ngay evaluationResult lỗi `"too many pending evaluations"`. Còn lại: `req_seq += 1`, thêm một dòng `ev_req/ev_gen/ev_rid/ev_input`, outbox 46 (`rq_id = req_seq`, `rq_text = text`) | `LDT:ConsoleActor.cpp:134-147` |
    | `autocomplete{text}` | `"matches":null,"matchProp":"","isElementAccess":false` | ponytail: không gợi ý | :97-132 |
    | (sự kiện) kết quả | `{"from":"server0-console<g>","type":"evaluationResult","timestamp":<ms>,"resultID":R,"input":<json::escape(input)>,"result":<grip>,"exception":null,"exceptionMessage":null,"hasException":false,"helperResult":null}` | Gửi khi 145 khớp | :19-30, :195-203 |
    | (sự kiện) kết quả lỗi | Như trên, nhưng `"result":null,"exception":E,"exceptionMessage":E,"hasException":true`, với `E = json::escape(text)` | kind 10 | :155-166 |

  - Grip theo kind (`LDT:ThreadActor.cpp:386-444`): 0 → số trần (chuỗi của `js_num_to_string` đã là số JSON hợp lệ); 1 → `json::escape(text)`; 2 → `true`; 3 → `false`; 4 → `{"type":"undefined"}`; 5 → `{"type":"null"}`; 6 → `{"type":"NaN"}`; 7 → `{"type":"Infinity"}`; 8 → `{"type":"-Infinity"}`; 9 → `json::escape(text)`.
  - ponytail: object (kind 9) hiện thành chuỗi `js_inspect`, không bấm mở được. Nâng cấp: object grip có actor và preview (`LDT:ThreadActor.cpp:416-425`), cần thêm message hỏi thuộc tính.
  - `dt_on_eval_result`: tìm `req_id` trong `ev_req`. Không thấy thì bỏ. Thấy thì xóa dòng đó ở mọi cột `ev_*`. Nếu `ev_gen == dt.gen` thì gửi evaluationResult, không thì bỏ (target đã đổi). `dt_on_commit` và `dt_drop_client` xóa sạch `ev_*`.
  - Field thêm vào `Dt`: `ev_seq: i32, ev_req: Vec<i32>, ev_gen: Vec<i32>, ev_rid: Vec<String>, ev_input: Vec<String>, con_tab: Vec<i32>, con_lv: Vec<i32>, con_ts: Vec<i64>, con_text: Vec<String>`.

    ```fer
    pub fn dt_on_console(dt: &mut Dt, tab: i32, level: i32, ts: i64, text: &str)
    pub fn dt_on_eval_result(dt: &mut Dt, req_id: i32, kind: i32, text: &str)
    ```

- **Các bước:**
  1. Đổi id console. Thêm `console_lv`, `js_console_push`, `js_console_drain_lv`. Thay 17 chỗ push.
  2. Thêm `web_page_console_drain_lv`, `EvalOut`, `web_page_eval` và hai test đầu.
  3. Renderer: gửi 144, nhận 46 trả 145.
  4. `devtools.fer`: console actor, vòng đệm, `dt_on_console`, `dt_on_eval_result`. Host gọi hai hàm này khi nhận 144/145.
  5. Ghi `scripts/devtools_smoke.py` và chạy với trình duyệt thật.
- **Tham chiếu:** `LDT:ConsoleActor.cpp:19-30`, :97-132, :134-206; `LDT:FrameActor.cpp:427-510`, :580-603; `LDT:ThreadActor.cpp:386-444`; `LDT:WatcherActor.cpp:170-175`, :188-191; luồng gói mẫu ở `LB:Documentation/DevTools.md:392-435`.
- **Test:**
  - `js_console_levels` (`src/webhost.fer`, cạnh các test dùng `web_test_page` ở :6473-6477): chạy `console.log(1);console.info(1);console.warn(1);console.error(1);console.debug(1);console.assert(false)`. `web_page_console_drain_lv` trả 6 dòng, mức `[0,1,2,3,4,3]`. Gọi tiếp thì ra rỗng.
  - `web_eval_kinds` (cùng file): `1+1` → (0, "2"); `'a'+'b'` → (1, "ab"); `true` → 2; `1>2` → 3; `undefined` → 4; `null` → 5; `0/0` → 6; `1/0` → 7; `-1/0` → 8; `({a:1})` → 9; `throw new Error('x')` → 10, `text` chứa `x`.
  - `dt_console_ring` (`devtools.fer`): gọi 205 lần `dt_on_console`. Còn 200 dòng, dòng đầu là dòng thứ 6. Sau `watchResources{["console-message"]}`: `{}`, rồi một gói chứa đúng các dòng của tab đang inspect. Mọi gói parse được bằng `json::parse`.
  - `dt_eval_flow` (`devtools.fer`): `evaluateJSAsync{"1+1"}` → `resultID == "server0-console1-0"`, outbox có kind 46. `dt_on_eval_result(id, 0, "2")` → evaluationResult có `result == 2`. Thêm một eval, gọi `dt_on_commit`, rồi trả 145 → không gửi gì.
  - Lệnh: `ferra test src/webhost.fer js_console_levels`, `ferra test src/webhost.fer web_eval_kinds`, `ferra test shell-windows/src/devtools.fer dt_`, rồi `git checkout -- ferra.lock shell-windows/ferra.lock`.
  - Smoke với trình duyệt thật. Tạo `scripts/devtools_smoke.py`, nội dung nguyên văn:

    ```python
    import json, socket, sys
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 6000
    s = socket.create_connection(("127.0.0.1", port), timeout=10)
    buf, events = b"", []
    def recv():
        global buf
        while True:
            i = buf.find(b":")
            if i > 0 and len(buf) >= i + 1 + int(buf[:i]):
                n = int(buf[:i]); p = json.loads(buf[i + 1:i + 1 + n]); buf = buf[i + 1 + n:]
                return p
            d = s.recv(65536)
            if not d: sys.exit("FAIL: server closed")
            buf += d
    def req(to, type_, **kw):
        b = json.dumps(dict(to=to, type=type_, **kw)).encode()
        s.sendall(str(len(b)).encode() + b":" + b)
        while True:
            p = recv()
            if p.get("from") == to and "type" not in p:
                if "error" in p: sys.exit("FAIL: %s %s -> %s" % (to, type_, p))
                return p
            events.append(p)
    def wait_event(pred):
        for p in events:
            if pred(p): return p
        while True:
            p = recv(); events.append(p)
            if pred(p): return p
    greet = recv(); assert greet["from"] == "root" and greet["applicationType"] == "browser"
    req("root", "getRoot")
    tabs = req("root", "listTabs")["tabs"]; assert tabs, "no tabs"
    tab = req("root", "getTab", browserId=tabs[0]["browserId"])["tab"]
    watcher = req(tab["actor"], "getWatcher")["actor"]
    req(watcher, "watchTargets", targetType="frame")
    target = wait_event(lambda p: p.get("type") == "target-available-form")["target"]
    req(watcher, "watchResources", resourceTypes=["console-message", "error-message", "document-event"])
    console = target["consoleActor"]
    rid = req(console, "evaluateJSAsync", text="console.log('smoke-' + (1+1)); 1+1")["resultID"]
    res = wait_event(lambda p: p.get("type") == "evaluationResult" and p.get("resultID") == rid)
    assert res["result"] == 2, res
    wait_event(lambda p: p.get("type") == "resources-available-array" and "smoke-2" in json.dumps(p))
    walker = req(target["inspectorActor"], "getWalker")["walker"]
    kids = req(walker["actor"], "children", node=walker["root"]["actor"])["nodes"]
    assert any(k["nodeName"] == "HTML" for k in kids), kids
    print("PASS")
    ```

    Chạy trong Git Bash, ở gốc repo (hai dòng `getWalker`/`children` cuối chỉ qua được sau 5.16):

    ```sh
    py -m http.server 8000 --bind 127.0.0.1 --directory tests/pages &
    shell-windows/target/ferbrowser.exe --devtools "http://127.0.0.1:8000/bfcache.html" > dt.log 2>&1 &
    sleep 3; py scripts/devtools_smoke.py 6000
    taskkill //F //IM ferbrowser.exe; kill %1
    ```

- **Xong khi:** 4 test pass. Smoke in `PASS` (sau 5.16). Trong Firefox, tab Console của toolbox hiện `console.log` của trang, đúng màu theo mức. Gõ `1+1` thì hiện `2`. Gõ `document.title` thì hiện chuỗi tiêu đề.
- **Rủi ro:**
  - Firefox không chịu hiện console-message thiếu field nào đó (ví dụ `sourceId`, `innerWindowID`). Cách xử lý: so với gói Firefox thật theo `LB:Documentation/DevTools.md:459-515`, rồi thêm field thiếu.
  - Eval chạy vòng lặp vô hạn làm treo renderer. `web_vm_eval` đặt hạn 5 s. Quá hạn thì `js_step` ném lỗi (`src/jsinterp.fer:13-25`) và eval trả kind 10. Cơ chế này đã có test: `src/webhost.fer:7881-7892`. Trong 5 s đó renderer không vẽ, chấp nhận được với công cụ dev.

#### 5.16 Devtools: cây DOM (Inspector, Walker, Node, PageStyle)

- **Phụ thuộc:** 5.14. Cần 5.1 (kind 47, 146, 147).
- **Ước lượng:** 12 giờ
- **File:**
  - `shell-windows/src/renderer.fer` (theo REWRITE:366, chưa kiểm): thêm `rnd_dom_tree`, xử lý 47, gửi 146 và 147.
  - `shell-windows/src/devtools.fer`: thêm actor inspector, walker, node, pagestyle, highlighter, layout, cssprops, stylesheets, và các hàm `dt_on_dom_tree`, `dt_on_dom_fail`, `dt_on_dom_mutated`.
  - `shell-windows/src/host.fer` (chưa kiểm): 146 gọi `dt_on_dom_tree`, 147 gọi `dt_on_dom_mutated`.
  - `src/css.fer:2651-2654`: tách chuỗi tên thuộc tính thành `pub const CSS_KNOWN_PROPS: &str`. Cách khai báo giống `src/net.fer:41`. `css_known_property` vẫn dùng chuỗi đó.
  - `src/style.fer`: thêm `pub fn sty_inherited_by_name(prop: &str) -> bool { return sty_is_inherited(sty_prop_id(prop)); }`. Hàm này dựa trên :211 và :315-319.
- **Thiết kế:**
  - Cách làm chung: renderer chụp cả cây một lần và gửi dạng phẳng (SoA) trong 146. Host giữ ảnh chụp và tự trả lời mọi câu hỏi về cây. Ladybird cũng làm vậy: browser giữ cây JSON lấy từ WebContent, rồi tự trả `children` và `querySelector` (`LDT:WalkerActor.cpp:52-76`, :459-488, :851-873).
  - Renderer:

    ```fer
    pub fn rnd_dom_tree(doc: &ferbrowser::dom::Document, req_id: i32, max: i32) -> DomTreeMsg
    ```

    - Lấy document bằng `&page.vm.host.doc`. Đọc qua nhiều tầng như vậy chạy được, xem `&page.wp.vm.host.doc` ở `shell-windows/src/main.fer:1457`.
    - Duyệt `ferbrowser::dom::dom_subtree(doc, 0)` (`src/dom.fer:205-229`). Thứ tự là tiền tự (preorder), nên cha luôn đứng trước con.
    - Bỏ node text (kind 3) và comment (kind 4) nếu `dom_text(doc, id).trim()` rỗng. Ladybird cũng bỏ (`LDT:WalkerActor.cpp:553-573`). Hai loại node này không có con, nên bỏ đi không làm hỏng cây.
    - Dừng khi đã lấy đủ `max` node. Vì duyệt preorder, mọi node đã gửi đều có cha nằm trong ảnh chụp.
    - ponytail: trang có hơn `DOM_TREE_MAX = 20000` node thì phần cuối không hiện. Nâng cấp: thêm message xin con của từng node (lazy), giống Firefox thật.
    - Các cột:

      | Cột | Giá trị |
      |---|---|
      | `id` | id trong arena. Id ổn định suốt đời document (`src/dom.fer:5-7`), nên actor của node vẫn đúng sau mỗi lần chụp lại |
      | `parent` | `dom_parent(doc, id)`. Root là -1 |
      | `kind` | `dom_kind(doc, id)`: 0 document, 1 doctype, 2 element, 3 text, 4 comment, 5 fragment (`src/dom.fer:13-15`) |
      | `name` | Element: `dom_name(doc, id).to_uppercase()`, ví dụ `"BODY"`, khớp Ladybird (`LB:Documentation/DevTools.md:270`). Doctype: `dom_name(doc, id)`. Loại khác: `"#document"`, `"#text"`, `"#comment"`, `"#document-fragment"` |
      | `value` | Text/comment: `dom_text`, cắt ở `DOM_STR_MAX = 1024` byte bằng `ferbrowser::bytes::byt_substr(&t, 0, DOM_STR_MAX)` (`src/bytes.fer:119`). Loại khác: `""` |
      | thuộc tính | Chỉ element: `dom_attr_count`, `dom_attr_name`, `dom_attr_value` (`src/dom.fer:188-199`). Giá trị cũng cắt ở `DOM_STR_MAX` |

    - Nhận 47 `GetDomTree{req_id}`: gửi 146 chứa `rnd_dom_tree(&page.vm.host.doc, req_id, DOM_TREE_MAX)`. Sau đó đặt `dom_seen = ferbrowser::webhost::web_page_mutations(&page)` (`src/webhost.fer:6271-6273`) và `dom_sent = false`. Hai biến này nằm ở vòng lặp renderer. Lúc khởi động `dom_sent = true`.
    - Mỗi vòng lặp: nếu `!dom_sent` và `web_page_mutations(&page) != dom_seen` thì gửi 147 (rỗng) và đặt `dom_sent = true`. `mutation_count` tăng mỗi lần DOM đổi (`src/webhost.fer:51`). Không ai xin cây thì không bao giờ có 147, nên không cần message bật/tắt theo dõi.
  - Host, field thêm vào `Dt`:

    ```fer
    dom: DomTreeMsg,       // ảnh chụp mới nhất của dt.tab; dom.ok = false là chưa có
    dom_idx: Vec<i32>,     // id node -> chỉ số trong dom; -1 là không có
    dom_nkids: Vec<i32>,   // theo chỉ số trong dom: số con có trong ảnh chụp
    dom_ok: bool,          // đã trả getWalker cho thế hệ hiện tại (walker còn sống)
    dom_dirty: bool,       // đã nhận 147 sau lần chụp gần nhất
    ```

    - Ghi `dt.dom = m` qua tham số `dt: &mut Dt`. Đây là ghi một tầng nên giữ được, giống `web_host_set_doc` (`src/webhost.fer:566-568`). `dom_idx` và `dom_nkids` dựng trong biến cục bộ rồi gán một lần.
    - `dt_dom_reset(dt)`: xóa ảnh chụp, `dom_ok = false`, `dom_dirty = false`, `wait_kind = 0`, `wait_pkt = ""`. Gọi ở mọi chỗ 5.14 tăng `gen` (getWatcher sang tab khác, watchTargets, `dt_on_commit`, `dt_on_tab_closed`) và trong `dt_drop_client`.
    - Dựng chỉ mục khi ảnh chụp về:
      1. `dom_idx` dài bằng id lớn nhất cộng 1, toàn -1. Với mỗi `i`, gán `dom_idx[id[i]] = i`.
      2. `dom_nkids` dài `n`, toàn 0. Với mỗi `i` có `parent[i] >= 0` thì `dom_nkids[dom_idx[parent[i]]] += 1`.
    - `dt_node_index(dt, name) -> i32`: `dt_split(name)` phải ra `base == "node"` và `n == gen`. `dom.ok` phải bật. `id` phải nằm trong `dom_idx` và `dom_idx[id] >= 0`. Đủ điều kiện thì trả `dom_idx[id]`, không thì trả -1. Tham số `node` lạ thì gửi `unknownActor` với tên node, gửi từ actor đang xử lý (`LB:Libraries/LibDevTools/Actor.cpp:121-131`).
  - Chờ cây. `dt_dom_fresh(dt)` nghĩa là `dt.dom.ok && !dt.dom_dirty`. Ba gói `getWalker`, `children`, `querySelector` mà gặp cây chưa mới thì gọi `dt_wait_dom(dt, to, json)`:
    1. Đặt `wait_kind = 47`, `wait_actor = to`, `wait_pkt = json`, `wait_since = -1.0`. `dt_handle` không có đồng hồ, nên `dt_tick` sẽ điền giờ ở lần gọi đầu.
    2. `req_seq += 1`, `wait_req = req_seq`. Thêm outbox 47 với `rq_tab = dt.tab`, `rq_id = req_seq`.
    - `dt_on_dom_tree(dt, m: DomTreeMsg)`:
      - Bỏ qua nếu `wait_kind != 47` hoặc `m.req_id != wait_req`. Đó là trả lời muộn của một lần chờ đã hết hạn hoặc đã bị reset.
      - `m.ok` sai thì xử lý như `dt_on_dom_fail`.
      - Còn lại: gán `dt.dom = m`, dựng chỉ mục, `dom_dirty = false`, `wait_kind = 0`. `wait_pkt` vẫn giữ để `dt_tick` xử lý lại.
    - `dt_on_dom_fail(dt, req_id)`: nếu `req_id == wait_req` thì gửi `{"from":<wait_actor>,"error":"unknownError","message":"renderer not available"}`, rồi đặt `wait_pkt = ""`, `wait_kind = 0`.
    - `dt_on_dom_mutated(dt)`: đặt `dom_dirty = true`. Không gửi gì cho client.
    - Sửa `dt_tick` (5.14):
      - `wait_kind == 47 && wait_since < 0` thì `wait_since = now_ms`.
      - Khi `wait_kind == 0` và `wait_pkt` khác rỗng: lấy gói ra, đặt `wait_pkt = ""`, gọi `dt_handle` với gói đó. Cây giờ đã mới nên lần này trả lời được.
      - Sau đó xả `pend` như cũ, tới khi hết gói hoặc có gói bắt đầu chờ lần nữa.
    - Host chỉ chuyển 146/147 nhận từ renderer top đang hiện của `dt.tab`. Renderer khác thì bỏ, như 144/145 ở 5.15.
  - Node form, `dt_node_form(dt, url, i) -> String`. Các field lấy theo `LDT:WalkerActor.cpp:658-697`:

    ```
    {"actor":"server0-node<g>-<id>","attrs":[{"name":N,"value":V},...],"baseURI":<url tab>,
     "causesOverflow":false,"containerType":null,"displayName":<name viết thường>,"displayType":"block",
     "hasEventListeners":false,"isAfterPseudoElement":false,"isAnonymous":false,"isBeforePseudoElement":false,
     "isDirectShadowHostChild":null,"isDisplayed":D,"isInHTMLDocument":true,"isMarkerPseudoElement":false,
     "isNativeAnonymous":false,"isPseudoElement":false,"isScrollable":false,"isShadowHost":false,
     "isShadowRoot":false,"isTopLevelDocument":<i == 0>,"nodeName":<name>,"nodeType":T,"nodeValue":<value hoặc null>,
     "numChildren":<dom_nkids[i]>,"shadowRootMode":null,"traits":{},
     "namespaceURI":"http://www.w3.org/1999/xhtml","parent":"server0-node<g>-<parent[i]>"}
    ```

    - Root (`i == 0`, document) không có field `parent`.
    - `nodeType` đổi từ `kind`: 0→9, 1→10, 2→1, 3→3, 4→8, 5→11.
    - `nodeValue`: text và comment thì là `json::escape(value)`. Loại khác là `null`.
    - `isDisplayed`: false cho document (như `LDT:WalkerActor.cpp:600`), doctype, và element tên `HEAD`, `SCRIPT`, `STYLE`, `META`, `LINK`, `TITLE`, `BASE`, `TEMPLATE`, `NOSCRIPT`. Còn lại true. ponytail: không dựa trên layout. Nâng cấp: renderer gửi thêm một cờ visible cho mỗi node.
    - ponytail: `displayType` luôn là `"block"`. Ladybird cũng mặc định `"block"` khi không có `display` (`LDT:WalkerActor.cpp:665`).
  - Tìm `querySelector` trên host:
    - `a = dt_node_index(node)`. Duyệt `j` từ `a` tới cuối `dom`. Lấy `j` đầu tiên thỏa hai điều kiện:
      - `dom.name[j].to_lowercase() == selector.to_lowercase()`.
      - `dt_dom_inside(dt, j, a)`: đi ngược theo `dom_idx[parent[k]]` cho tới khi gặp `a` thì true, gặp -1 thì false.
    - Duyệt preorder cho ra đúng thứ tự của `find_node_by_selector` (`LDT:WalkerActor.cpp:851-873`): xét chính node trước, rồi tới con theo thứ tự, đệ quy.
    - ponytail: chỉ so tên thẻ, Ladybird cũng chỉ làm vậy. Firefox chủ yếu gửi `"body"`. Nâng cấp: thêm message để renderer dùng bộ so selector của `css.fer`.
  - Bảng packet (cùng quy ước với bảng ở 5.14):

    | Actor | `type` vào | Trả lời | Việc phụ | Tham chiếu |
    |---|---|---|---|---|
    | inspector<g> | `getWalker` | `"walker":{"actor":"server0-walker<g>","root":<form root>}` | Cần cây mới. Trả xong thì `dom_ok = true` | `LDT:InspectorActor.cpp:62-76`, :116-127 |
    | inspector<g> | `getPageStyle` | `"pageStyle":{"actor":"server0-pagestyle<g>","traits":{"fontStyleLevel4":true,"fontWeightLevel4":true,"fontStretchLevel4":true,"fontVariations":true}}` | | :38-47; `LDT:PageStyleActor.cpp:273-284` |
    | inspector<g> | `getHighlighterByType{typeName}` | `"highlighter":{"actor":"server0-highlighter<g>-<k>"}` | `req_seq += 1`, `k = req_seq`. Mỗi lần một tên mới, vì Ladybird cũng tạo actor mới mỗi lần | :49-60; `LDT:HighlighterActor.cpp:111-116` |
    | inspector<g> | `supportsHighlighters` | `"value":true` | | :78-82 |
    | inspector<g> | `resolveRelativeURL{url}` | `"value":<url tuyệt đối>` | `url_to_string(&url_resolve(&url_parse(<url tab>), url))` (`url_parse` ở `src/url.fer:126`, `url_resolve` :285, `url_to_string` :365). ponytail: bỏ qua tham số `node` và `<base>`, luôn lấy url tab làm gốc | :84-111 |
    | walker<g> | `children{node}` | `"hasFirst":H,"hasLast":H,"nodes":[form, ...]`, với `H` = `nodes` không rỗng. Con là mọi `i` có `parent[i] == id`, theo thứ tự trong `dom`. Bỏ qua `maxNodes`/`center`/`start`, như Ladybird | Cần cây mới | `LDT:WalkerActor.cpp:52-76` |
    | walker<g> | `querySelector{node,selector}` | Thấy: `"node":<form>`, thêm `"newParents":[<form của cha>]` nếu cha khác `node`. Không thấy: `{}` | Cần cây mới | :459-488 |
    | walker<g> | `watchRootNode` | Gửi `{"from":"server0-walker<g>","type":"root-available","node":<form root>}`, rồi `{"from":"server0-walker<g>"}` | | :541-548 |
    | walker<g> | `getLayoutInspector` | `"actor":{"actor":"server0-layout<g>"}` | | :112-124 |
    | walker<g> | `getMutations` | `"mutations":[]` | ponytail: không gửi `newMutations`, nên cây trong toolbox không tự cập nhật. Node mở ra sau khi DOM đổi thì lấy cây mới (nhờ 147). Nâng cấp: so hai ảnh chụp, gửi mutations (`LDT:WalkerActor.cpp:980`) | :126-132 |
    | walker<g> | `getOffsetParent` | `"node":null` | | :272-276 |
    | walker<g> | `isInDOMTree{node}` | `"attached":<dt_node_index(node) >= 0>` | | :383-391 |
    | walker<g> | `pick` / `cancelPick` / `clearPicker` / `retainNode` | `{}` | ponytail: nút chọn phần tử trên trang không làm gì | :432-457, :517-520 |
    | walker<g> | `innerHTML`, `outerHTML`, `setOuterHTML`, `insertAdjacentHTML`, `insertBefore`, `removeNode`, `editTagName`, `duplicateNode`, `previousSibling`, `getNodeFromActor`, `getParentGridNode`, `getNodeActorFromContentDomReference` | unrecognized | ponytail: inspector chỉ đọc | :78-382 |
    | node<g>-<id> | `getUniqueSelector` | `"value":<name viết thường>` | Các type khác (`modifyAttributes`, `setNodeValue`): unrecognized | `LDT:NodeActor.cpp:100-110` |
    | pagestyle<g> | `getLayout{node}` | `"autoMargins":{},"width":0,"height":0`, 12 khóa `border-{top,right,bottom,left}-width`, `margin-*`, `padding-*` đều là `"0px"`, `"box-sizing":"content-box","display":"block","float":"none","line-height":"normal","position":"static","z-index":"auto"` | ponytail: số liệu giả. Nâng cấp: thêm message xin hộp layout của node | `LDT:PageStyleActor.cpp:23-67`, :254-257 |
    | pagestyle<g> | `getApplied{node}` | `"entries":[]` | ponytail: pane Rules trống | :244-247, :199 |
    | pagestyle<g> | `getComputed{node}` | `"computed":{}` | ponytail: pane Computed trống | :249-252, :69-83 |
    | pagestyle<g> | `getUsedFontFaces{node}` / `getAllUsedFontFaces` | `"fontFaces":[]` | | :238-242, :259-262 |
    | pagestyle<g> | `isPositionEditable` | `"value":false` | Bốn type có `node` mà node lạ thì trả `unknownActor` (:288-297) | :264-268 |
    | highlighter<g>-<k> | `show{node}` | `"value":false` | ponytail: không vẽ khung lên trang. Nâng cấp: message vẽ overlay | `LDT:HighlighterActor.cpp:54-85` |
    | highlighter<g>-<k> | `hide` / `release` | `{}` | | :87-100 |
    | highlighter<g>-<k> | `finalize` | không trả lời | | :102-106 |
    | layout<g> | `getCurrentFlexbox` / `getCurrentGrid` / `getGrids` | `"flexbox":null` / `"grid":null` / `"grids":[]` | | `LDT:LayoutInspectorActor.cpp:218-249`, :255-285, :291-322 |
    | cssprops<g> | `getCSSDatabase` | `"properties":{<tên>:{"isInherited":B,"supports":[],"values":[],"subproperties":[<tên>]}, ...}` | Tên lấy từ `css_split_ws(CSS_KNOWN_PROPS)` (`src/css.fer:250`). `B = sty_inherited_by_name(tên)` | `LDT:CSSPropertiesActor.cpp:31-52` |
    | stylesheets<g> | mọi type | unrecognized | `DT_WATCHER_TRAITS` đặt `stylesheet` là false, nên Firefox không gọi `getText` | `LDT:StyleSheetsActor.cpp:47` |

  - Lý do không gửi CSS database rỗng: Ladybird luôn gửi đủ danh sách (`LB:Documentation/DevTools.md:210-219`). Phía client có thể đọc thẳng các mục như `properties.color` (chưa kiểm phía Firefox). Danh sách sẵn có ở `src/css.fer:2652` có 108 tên, gồm cả `color` và `width`.
- **Các bước:**
  1. Renderer: viết `rnd_dom_tree` kèm test. Xử lý 47. Thêm `dom_seen`/`dom_sent` và gửi 147.
  2. Thư viện: thêm `CSS_KNOWN_PROPS` và `sty_inherited_by_name`. Test CSS cũ phải vẫn pass.
  3. `devtools.fer`: thêm field, `dt_dom_reset` (gọi ở mọi chỗ tăng `gen` và trong `dt_drop_client`), `dt_wait_dom`, ba hàm `dt_on_dom_*`, rồi sửa `dt_tick`.
  4. Viết `dt_node_form`, `dt_node_index`, `dt_dom_inside`, rồi các hàm `dt_h_inspector`, `dt_h_walker`, `dt_h_node`, `dt_h_pagestyle`, `dt_h_highlighter`, `dt_h_layout`, `dt_h_cssprops`, `dt_h_stylesheets` theo bảng.
  5. Host: định tuyến 146/147. Gửi outbox 47 tới renderer; tab không có renderer sống thì gọi `dt_on_dom_fail` (5.14).
- **Tham chiếu:** cột cuối của bảng. Thứ tự gói khi mở Inspector: `LB:Documentation/DevTools.md:157-293`. Thứ tự gói khi chọn node: :294-391.
- **Test:**
  - `rnd_dom_snapshot_basic` (`ferra test shell-windows/src/renderer.fer rnd_dom`):
    - Đầu vào: `ferbrowser::parser::html_parse("<!DOCTYPE html><html><head><title>T</title></head><body>\n  <p id=\"a\" class=\"x\">hi</p><!-- c --></body></html>")` (`src/parser.fer:423`).
    - Kỳ vọng:
      - Chỉ số 0 có `kind` 0, `name` `"#document"`, `parent` -1.
      - Có node `"P"` với 2 thuộc tính theo đúng thứ tự `id=a`, `class=x`.
      - Không có text `"\n  "`.
      - Có text `"hi"` và comment `" c "`.
      - Với mọi `i > 0`, `parent[i]` là `id` của một chỉ số đứng trước `i`.
      - Gọi lại với `max = 3` thì ra đúng 3 node.
  - `ferra test shell-windows/src/devtools.fer dt_dom`. Ảnh chụp mẫu dựng tay bằng hàm `dt_test_tree(req_id)`: document 0 → html 1 → (head 2, body 3 → text 4 `"hi"`). Phần chuẩn bị giống `dt_handle_watch_targets` (5.14), nên `gen = 1`.
    - `dt_dom_walker_flow`:
      - Gửi `getWalker` tới `server0-inspector1` → `dt.out` rỗng, outbox có 47 với `rq_id = R`.
      - Gửi `getRoot` → `out` vẫn rỗng.
      - Gọi `dt_on_dom_tree(dt_test_tree(R))` rồi `dt_tick` → ra đúng hai gói theo thứ tự: trả lời walker (`walker.root.actor == "server0-node1-0"`, `numChildren == 1`, `nodeType == 9`), rồi trả lời `getRoot`.
    - `dt_dom_children_query`, chạy tiếp từ test trên:
      - `children{"server0-node1-1"}` → 2 node theo thứ tự HEAD rồi BODY, cả hai có `parent == "server0-node1-1"`.
      - `querySelector{"server0-node1-0","body"}` → `node.actor == "server0-node1-3"` và `newParents[0].actor == "server0-node1-1"`.
      - `children{"server0-node1-99"}` → `unknownActor`, `from == "server0-walker1"`.
      - Gọi `dt_on_dom_mutated`, rồi `children{"server0-node1-3"}` → `out` rỗng và có thêm outbox 47. Trả cây mẫu với req mới rồi `dt_tick` → một node, `nodeValue == "hi"`.
    - `dt_dom_timeout`:
      - Gửi `getWalker`, gọi `dt_tick(1000)` rồi `dt_tick(6001)` → lỗi `renderer timeout` từ `server0-inspector1`, `wait_pkt` rỗng.
      - Gửi `getWalker` lần nữa → có outbox 47 mới.
      - Trả lời muộn với req cũ → bị bỏ qua.
    - `dt_dom_css_db`: gửi `getCSSDatabase` tới `server0-cssprops1` → `properties.color.isInherited == true`, `properties.width.isInherited == false`. Số khóa bằng `css_split_ws(CSS_KNOWN_PROPS).len()`.
  - Mọi gói trong `dt.out` phải parse được bằng `json::parse`.
  - Tay:
    - Firefox → toolbox của tab `tests/pages/bfcache.html` → tab Inspector.
    - Phải thấy `html`, `head`, `body`. Mở `body` thì thấy các phần tử con.
    - Rê chuột qua node thì không có lỗi trong Browser Console của Firefox.
    - Điều hướng tab sang trang khác thì Inspector tự nạp cây mới (do đổi target ở 103, 5.14).
- **Xong khi:** 5 test pass. Smoke `py scripts/devtools_smoke.py 6000` (5.15) in `PASS`, kể cả hai dòng `getWalker`/`children`. Kiểm tay đạt như trên.
- **Rủi ro:**
  - Firefox gửi packet ngoài bảng, ví dụ khi bấm vào các pane. Cách xử lý giống 5.14: đọc mốc `dt-unknown <to> <type>`, thêm dòng vào bảng. Dùng chung giới hạn 8 giờ đối chiếu.
  - Trang nặng: chụp 20000 node mất vài chục ms ở renderer, gói 146 nặng vài MB. Chỉ xảy ra khi mở Inspector, hoặc khi mở node sau lúc DOM đổi. Chấp nhận được.
  - Đợt 1 có thể không cho renderer xử lý IPC trong lúc trang đang tải. Khi đó `getWalker` trên trang tải chậm có thể quá 5000 ms và báo `renderer timeout`. Cách xử lý: mở lại toolbox. Hoặc trả `getWalker` bằng cây hiện có ngay khi `ready_state >= 1` (`src/webhost.fer:39`), nếu đợt 1 cho phép.

#### 5.17a (tùy chọn) Sandbox: job object

- **Phụ thuộc:** 5.4 (`RendSlots`). Đợt 1 (`proc_spawn_renderer`).
- **Ước lượng:** 4 giờ
- **File:**
  - `shell-windows/src/proc.fer` (theo REWRITE:363, chưa kiểm): `proc_spawn_renderer` tạo process ở trạng thái treo, gán vào job, rồi mới chạy. Thêm cột `job`.
  - `shell-windows/src/win32.fer`: thêm `pub fn win_dll_fn(api: &WinApi, dll: &str, name: &str) -> i64`, chép từ `win_k32_fn` (:1506-1513, private) và thêm tham số `dll`. 5.17b dùng lại hàm này cho `advapi32.dll`.
  - `shell-windows/src/renderer.fer` (theo REWRITE:366, chưa kiểm): xử lý cờ `--sandbox-selftest`.
  - `shell-windows/src/main.fer`: cờ `--disable-sandbox` và `--sandbox-selftest`, thêm vào vòng đọc cờ ở :4783-4801.
- **Thiết kế:**
  - Mỗi renderer một job. Job chung cho mọi renderer không dùng được, vì giới hạn 1 process là giới hạn của cả job.
  - Hằng số:

    ```fer
    // proc.fer
    pub const JOB_LIMITS: i32 = 0x2408;   // KILL_ON_JOB_CLOSE 0x2000 | DIE_ON_UNHANDLED_EXCEPTION 0x400 | ACTIVE_PROCESS 0x8
    pub const JOB_UI_ALL: i32 = 0xFF;     // mọi cờ JOB_OBJECT_UILIMIT_*: handle USER, clipboard, desktop, atom, ...
    const CREATE_SUSPENDED: i64 = 0x4;
    fn proc_job_new(api: &win32::WinApi, ui: bool) -> i64   // 0 nếu lỗi
    ```

  - `proc_job_new`:
    1. `job = CreateJobObjectW(0, 0)`. Ra 0 thì trả 0.
    2. `JOBOBJECT_EXTENDED_LIMIT_INFORMATION` (x64, 144 byte): `info = win_words_new(144)`, `win_words_zero`. Ghi `LimitFlags` (offset 16) = `JOB_LIMITS` và `ActiveProcessLimit` (offset 40) = 1 bằng `win_words_poke32`. Gọi `SetInformationJobObject(job, 9, win_words_addr(&mut info), 144)`. Lỗi thì `CloseHandle(job)` rồi trả 0.
    3. `ui == true`: ghi `JOB_UI_ALL` vào bộ đệm 4 byte, gọi `SetInformationJobObject(job, 4, addr, 4)`. Lỗi thì log `sandbox-job-noui err=<n>` và vẫn trả `job`.
    - Hàm Win32 lấy bằng `win_dll_fn(api, "kernel32.dll", ...)`: `CreateJobObjectW`, `SetInformationJobObject`, `AssignProcessToJobObject`, `ResumeThread`, `GetLastError`, `GetCurrentProcessId`. Gọi bằng `win_call2..4` (`win32.fer:370-400`).
  - `proc_spawn_renderer`, khi không có `--disable-sandbox`:
    1. Thêm `CREATE_SUSPENDED` vào `dwCreationFlags` của `CreateProcessW`. Renderer chưa chạy lệnh nào cho tới khi vào job.
    2. `job = proc_job_new(api, true)`. Gọi `AssignProcessToJobObject(job, hProcess)`.
    3. Lỗi thì đóng job, tạo lại bằng `proc_job_new(api, false)` rồi gán thêm một lần. Lý do: host đang nằm trong một job khác thì Windows không cho lồng job có giới hạn UI (`LB:Documentation/ProcessArchitecture.md:134`).
    4. Vẫn lỗi: `CloseHandle(job)`, `job = 0`, log `sandbox-job-off err=<n>`. Renderer vẫn chạy, chỉ không có job.
    5. `ResumeThread(hThread)`. `hThread` nằm ở offset 8 của `PROCESS_INFORMATION`. Sau đó đóng `hThread` như đợt 1.
    6. Log `sandbox-job pid=<pid renderer> host=<GetCurrentProcessId()> ui=<0|1>`.
    - Có `--disable-sandbox` thì giữ nguyên đường cũ, `job = 0`. Tên cờ giống Ladybird (`LB:Libraries/LibWebView/HelperProcess.cpp:220-228`).
  - `GetLastError` phải resolve trước khi gọi hàm có thể lỗi, rồi gọi ngay sau hàm đó, không chen hàm Ferra nào ở giữa. Lý do: cấp phát của runtime có thể ghi đè last-error (chưa kiểm).
  - Cột `job: i64` thêm vào `RendererProc` (REWRITE:388-394) và `job: Vec<i64>` vào `RendSlots` (5.4). Mọi chỗ đóng `hproc` thì đóng luôn `job` nếu khác 0. Đóng job thì Windows tự kill renderer, vì có `KILL_ON_JOB_CLOSE`. Renderer đang đóng băng trong bfcache vẫn giữ job.
  - Tác dụng:
    - Host chết (crash, bị kill) thì mọi handle job đóng theo, nên renderer chết theo. Không còn renderer mồ côi, kể cả renderer đang kẹt trong vòng lặp JS và không đọc pipe.
    - Renderer không tạo được process con.
    - Renderer không đọc/ghi được clipboard và không đụng được cửa sổ của chương trình khác.
    - Renderer crash thì chết ngay, không hiện hộp thoại WER.
  - `--sandbox-selftest`: host chép cờ này vào dòng lệnh renderer, cùng chỗ với `--debug-freeze-sleep-ms` (5.3). Renderer khởi động xong thì thử `CreateProcessW(0, "cmd.exe /c exit 0", ...)`. Thành công thì đóng handle và ghi `spawn=0`. Lỗi thì ghi `spawn=<GetLastError>` (dự kiến 1816 `ERROR_NOT_ENOUGH_QUOTA`, chưa kiểm). Renderer in `sandbox-selftest spawn=<n>` ra stdout như các log khác của renderer (đợt 1), rồi chạy tiếp bình thường.
  - ponytail: không có mitigation policy (`PROC_THREAD_ATTRIBUTE_MITIGATION_POLICY`), không có giới hạn bộ nhớ (`JOB_OBJECT_LIMIT_PROCESS_MEMORY` 0x100). Nâng cấp: thêm hai thứ này khi đợt 1 chuyển sang `STARTUPINFOEXW`.
- **Các bước:**
  1. Thêm `win_dll_fn`.
  2. Viết `proc_job_new`, sửa `proc_spawn_renderer`, thêm cột `job` và đóng job ở mọi chỗ đóng `hproc`.
  3. Thêm hai cờ và phần selftest của renderer.
  4. Chạy các lệnh ở mục Test.
- **Tham chiếu:** `LB:Documentation/ProcessArchitecture.md:128` (sandbox Windows nằm ở cách tạo process), :134 (job: chết theo Hub, không tạo process, chặn clipboard và cửa sổ, không lồng được). `LB:Libraries/LibWebView/HelperProcess.cpp:220-228` (`--disable-sandbox`).
- **Test:** không có unit test, vì code chỉ gọi Win32. Chạy tay trong Git Bash, ở gốc repo:

  ```sh
  py -m http.server 8000 --bind 127.0.0.1 --directory tests/pages &
  shell-windows/target/ferbrowser.exe --sandbox-selftest "http://127.0.0.1:8000/longscript.html" > sb.log 2>&1 &
  sleep 4
  grep 'sandbox-job \|sandbox-selftest' sb.log
  hp=$(grep -o 'host=[0-9]*' sb.log | head -1 | cut -d= -f2)
  taskkill //F //PID $hp; sleep 1
  tasklist //FI "IMAGENAME eq ferbrowser.exe" | grep -c ferbrowser
  kill %1
  ```

  - `longscript.html` chạy `while(true)` sau 2 s (đợt 0, REWRITE:154), nên renderer không tự thấy pipe bị đứt.
  - Kỳ vọng:
    - Có dòng `sandbox-job ... ui=1`.
    - `sandbox-selftest spawn=` khác 0.
    - Dòng `grep -c` cuối in `0`.
  - Chạy lại với thêm `--disable-sandbox`: `spawn=0`, và `grep -c` in số lớn hơn 0 (renderer mồ côi; dọn bằng `taskkill //F //IM ferbrowser.exe`). Lần chạy này chứng minh phép thử thật sự đo được.
  - Hồi quy: kịch bản bfcache (5.5), kịch bản iframe (5.11) và smoke devtools (5.15) vẫn qua khi sandbox bật. Chữ trên trang vẫn hiện, tức là font GDI của renderer (`shell-windows/src/sysfont.fer:54-56`) vẫn chạy dưới giới hạn UI.
- **Xong khi:** đủ ba kỳ vọng trên, lần chạy `--disable-sandbox` cho kết quả ngược lại, và hồi quy qua.
- **Rủi ro:**
  - Cờ `JOB_OBJECT_UILIMIT_HANDLES` (0x1) có thể chặn một lệnh USER mà renderer cần. Cách lùi: `JOB_UI_ALL = 0xFE`.
  - Host chạy trong một job không cho lồng (một số terminal, CI). Khi đó gặp `sandbox-job-off`, trình duyệt vẫn chạy.

#### 5.17b (tùy chọn) Sandbox: restricted token, integrity Low

- **Phụ thuộc:** 5.17a
- **Ước lượng:** 10 giờ
- **File:**
  - `shell-windows/src/proc.fer` (chưa kiểm): `proc_low_token`, gọi `CreateProcessAsUserW` thay cho `CreateProcessW`.
  - `shell-windows/src/ipcwin.fer` (REWRITE:362, chưa kiểm): chỉ sửa khi renderer mở shm/event theo tên (xem Thiết kế).
  - `shell-windows/src/renderer.fer` (chưa kiểm): thêm phép thử ghi file vào `--sandbox-selftest`.
- **Thiết kế:**
  - Token của renderer là token của host, bỏ mọi privilege, hạ integrity xuống Low. Dưới Low, renderer vẫn đọc được file thường, font, file chương trình, và vẫn dùng mạng. Nhưng renderer không ghi được vào chỗ nào có nhãn Medium: thư mục người dùng, `%TEMP%`, profile, registry HKCU, và process host.
  - `fn proc_low_token(api: &win32::WinApi) -> i64` (0 nếu lỗi). Host gọi một lần lúc khởi động, giữ handle tới khi thoát. Hàm advapi32 lấy bằng `win_dll_fn(api, "advapi32.dll", ...)`. Cùng DLL này đã được nạp ở `shell-windows/src/win32.fer:1344-1349`.
    1. `OpenProcessToken(-1, 0x8B, &h)`. `-1` là pseudo-handle của process hiện tại. `0x8B` = `TOKEN_ASSIGN_PRIMARY` 0x1 | `TOKEN_DUPLICATE` 0x2 | `TOKEN_QUERY` 0x8 | `TOKEN_ADJUST_DEFAULT` 0x80.
    2. `CreateRestrictedToken(h, 1, 0, 0, 0, 0, 0, 0, &rt)`. Cờ 1 là `DISABLE_MAX_PRIVILEGE`. Hàm có 9 đối số, nên gọi bằng `win_call` (`win32.fer:323`, tối đa 12).
    3. `TOKEN_MANDATORY_LABEL` cộng SID, tổng 28 byte, trong `b = win_words_new(32)`:
       - offset 0: con trỏ SID = `win_words_addr(&mut b) + 16`;
       - offset 8: `Attributes` = 0x20 (`SE_GROUP_INTEGRITY`);
       - offset 16..27: SID Low `S-1-16-4096`, tức các byte `01 01 00 00 00 00 00 10 00 10 00 00`. Ghi bằng ba lệnh `win_words_poke32`: offset 16 = `0x101`, offset 20 = `0x10000000`, offset 24 = `0x1000`.
    4. `SetTokenInformation(rt, 25, addr, 28)`. 25 là `TokenIntegrityLevel`.
    5. `CloseHandle(h)`. Trả `rt`. Bước nào lỗi thì log `sandbox-token-off step=<1..4> err=<n>`, đóng các handle đã mở, rồi trả 0.
  - Spawn: khi `rt != 0` và không có `--disable-sandbox`, gọi `CreateProcessAsUserW(rt, <11 đối số còn lại y như CreateProcessW>)`. Cờ `CREATE_SUSPENDED` và job của 5.17a giữ nguyên.
    - Lỗi thì log `sandbox-token-off err=<n>`, đặt `rt = 0` để từ đó không thử nữa, rồi tạo lại bằng `CreateProcessW` như cũ.
    - Lỗi 1314 (`ERROR_PRIVILEGE_NOT_HELD`) nghĩa là Windows không coi token là bản thu hẹp của token host. Không kỳ vọng gặp lỗi này, vì token sinh từ `CreateRestrictedToken` trên chính token host (chưa kiểm trên máy).
    - Lùi về `CreateProcessW` không yếu hơn hiện trạng, vì hiện chưa có sandbox nào.
  - Handle truyền bằng kế thừa (pipe của đợt 1, REWRITE:102) vẫn dùng được, vì quyền đã cấp từ lúc tạo handle. Object mở theo tên thì khác. Nếu đợt 1 để renderer `OpenFileMappingW`/`OpenEventW` theo tên trên object do host tạo (`shm_open`, REWRITE:362), renderer Low sẽ bị từ chối quyền ghi (no-write-up). Có hai cách sửa:
    1. Ưu tiên: host tạo object với handle kế thừa, rồi truyền giá trị handle qua dòng lệnh như pipe. `SECURITY_ATTRIBUTES` (24 byte): `nLength` = 24, `bInheritHandle` (offset 16) = 1.
    2. Hoặc gắn nhãn Low cho object: `ConvertStringSecurityDescriptorToSecurityDescriptorW("S:(ML;;NW;;;LW)", 1, &psd, 0)` (advapi32), đặt `psd` vào offset 8 của `SECURITY_ATTRIBUTES`.
    - Object do renderer tạo thì mang nhãn Low, host (Medium) mở được, không cần sửa.
  - Nguồn ngẫu nhiên cho TLS không bị ảnh hưởng. `crypto::random_bytes` trên Windows gọi `ProcessPrng` (`FE:src/elf.rs:216`, :13618-13640), hàm này không đọc registry. Ladybird thì phải xử lý riêng cho OpenSSL (`LB:Services/RendererSandboxWindows.cpp:16-20`).
  - `--sandbox-selftest` thêm phép thử ghi: `CreateFileW(<USERPROFILE>\ferbrowser-sandbox-probe.tmp, GENERIC_WRITE 0x40000000, 0, 0, CREATE_ALWAYS 2, 0x80, 0)`. `USERPROFILE` đọc bằng `win_env_w` (`shell-windows/src/win32.fer:1553`).
    - Kỳ vọng: trả `-1` và `GetLastError() == 5`.
    - Mở được thì đóng handle, `DeleteFileW` file đó, và ghi `write=0`.
    - Dòng log thành `sandbox-selftest spawn=<n> write=<n> <pass|fail>`, với `pass` khi `spawn != 0` và `write == 5`.
  - ponytail: chưa phải token lockdown (không có restricting SID, deny-only SID, integrity Untrusted, desktop riêng, chặn win32k). Nâng cấp: theo Ladybird, dùng hai token (token đầu đủ quyền để khởi động, renderer tự bỏ trước khi nhận dữ liệu mạng) cộng broker mở file (`LB:Documentation/ProcessArchitecture.md:130`, :134, :136).
- **Các bước:**
  1. Viết `proc_low_token`, log từng bước.
  2. Gọi `CreateProcessAsUserW`, kèm đường lùi.
  3. Mở `ipcwin.fer` của đợt 1. Kiểm cách renderer lấy shm và event. Sửa theo cách 1 nếu đang mở theo tên.
  4. Thêm phép thử ghi vào selftest.
  5. Chạy test và hồi quy.
- **Tham chiếu:** `LB:Documentation/ProcessArchitecture.md:128-134`, :136. `LB:Services/RendererSandboxWindows.cpp:14-23`. Thư mục `LibSandbox` không có trong bản clone (`Libraries/LibSandbox` không tồn tại), nên không có code mẫu để chép.
- **Test:** chạy tay như 5.17a, thay URL bằng `about:blank`:

  ```sh
  shell-windows/target/ferbrowser.exe --sandbox-selftest about:blank > sb.log 2>&1 &
  sleep 3; grep 'sandbox-' sb.log; taskkill //F //IM ferbrowser.exe
  ```

  - Kỳ vọng: có `sandbox-selftest spawn=<khác 0> write=5 pass`, và không có `sandbox-token-off`.
  - Với `--disable-sandbox`: `write=0 fail`, và file thử đã bị xóa (`ls ~/ferbrowser-sandbox-probe.tmp` báo không có).
  - Không bắt buộc: Process Explorer, cột Integrity, hiện `Low` cho renderer.
  - Hồi quy như 5.17a, thêm:
    - một trang HTTPS (ví dụ `https://example.com`);
    - `crash.html` (REWRITE:155) vẫn hiện trang "Tab này đã gặp sự cố";
    - đóng và mở lại trình duyệt thì cookie vẫn còn (profile do host ghi).
- **Xong khi:** selftest in `pass`. Hồi quy qua. Log của mọi lần chạy thử không có `sandbox-token-off`.
- **Rủi ro:**
  - Renderer cần ghi file mà chưa ai biết (cache, file tạm). Triệu chứng: lỗi 5 ở một tính năng nào đó. Cách xử lý: chuyển việc ghi đó sang host qua IPC. Nếu không kịp thì chạy `--disable-sandbox` và ghi lại thành lỗi.
  - Đợt 1 mở shm theo tên ở nhiều chỗ, làm việc sửa ở bước 3 lớn hơn dự kiến. Giới hạn 4 giờ. Quá giới hạn thì dùng cách 2 (nhãn Low), chỉ sửa ở chỗ tạo object.

### Thứ tự làm và đường găng

Thời điểm xong sớm nhất (giờ), tính theo trường **Phụ thuộc** của từng task, nếu nhiều người làm song song:

| Task | Cần xong trước | Xong sớm nhất |
|---|---|---|
| 5.1 / 5.2 / 5.6 / 5.13 | (không) | 6 / 5 / 3 / 8 |
| 5.3 | 5.1, 5.2 | 14 |
| 5.4 | 5.1, 5.3 | 24 |
| 5.5 | 5.4 | 27 |
| 5.7 | 5.1, 5.6 | 12 |
| 5.8 | 5.4, 5.6, 5.7 | 36 |
| 5.9 | 5.7, 5.8 | 44 |
| 5.10 | 5.9 | **52** |
| 5.11 | 5.1, 5.7, 5.8 | 48 |
| 5.14 | 5.13 (và 5.1 để nối renderer) | 18 |
| 5.15 / 5.16 | 5.14 | 26 / 30 |
| 5.12a → 5.12b (tùy chọn) | 5.8 | 44 → 52 |
| 5.17a → 5.17b (tùy chọn) | 5.4 | 28 → 38 |

- **Đường găng:** 5.1 → 5.3 → 5.4 → 5.8 → 5.9 → 5.10, tổng 6 + 8 + 10 + 12 + 8 + 8 = **52 giờ**. 5.8 nằm trên đường găng vì cần `RendSlots` của 5.4. Muốn rút ngắn thì làm `RendSlots` (bước 2 của 5.4) trước phần còn lại của 5.4.
- Một người làm: 5.1 → 5.2 → 5.3 → 5.4 → 5.5 (đo được cổng 1) → 5.6 → 5.7 → 5.8 → 5.11 (đo được cổng 2) → 5.9 → 5.10 → 5.13 → 5.14 → 5.15 (đo được cổng 3) → 5.16. Sau đó, nếu còn thời gian: 5.17a → 5.17b → 5.12a → 5.12b.
- Nhóm devtools (5.13–5.16) không phụ thuộc nhóm A, B, trừ codec 5.1. Khi bị kẹt ở compositor (5.9) thì chuyển sang nhóm này.
- Tổng: lõi 119 giờ. Tùy chọn 30 giờ (5.12a 8, 5.12b 8, 5.17a 4, 5.17b 10). Cả đợt 149 giờ.

### Cổng của đợt

Ba cổng đầu lấy từ REWRITE:344-347. Cổng 4 là cổng hồi quy, thêm vào. Mọi lệnh chạy trong Git Bash, ở gốc repo, trên bản build từ `sh shell-windows/build.sh`.

1. **Back về trang trong bfcache < 50 ms, giữ trạng thái JS, nhận `pageshow` với `persisted=true`** (REWRITE:345).
   - Cách đo: kịch bản (a) của 5.5 (`bfcache.html?auto`, 10 lần Back tự động). Thời gian là khoảng giữa mốc `bf-restore-start` và `bf-restore-present` của cùng một lần Back.
   - Ngưỡng:
     - Lệnh awk in `n=10`, `median` < 50, `max` < 100.
     - Dòng `title` cuối là `persisted=true n=10 ticks=N` với N ≥ 20. `n=10` cho thấy `pageshow` có `persisted=true` đủ 10 lần. N ≥ 20 cho thấy biến JS còn giữ.
     - Kịch bản (b) và (c) của 5.5 cũng đạt: trang có `unload` không vào cache; freeze chậm thì bị đuổi sau 3000–3500 ms.
2. **iframe khác site chạy ở renderer khác** (REWRITE:346).
   - Cách đo: kịch bản `frames.html` của 5.11, chạy hai server ở `127.0.0.1:8000` và `127.0.0.2:8001`.
   - Ngưỡng:
     - Dòng `title` cuối kết thúc bằng `pong from http://127.0.0.2:8001`, tức là postMessage đi qua host được cả hai chiều.
     - Lệnh awk in đúng `1 http://127.0.0.2 pid-khac`.
     - Kiểm tay 5.10: click vào ô input trong iframe rồi gõ `abc`, chữ hiện trong iframe.
     - Kiểm tay 5.9: `taskkill //F //PID <pid trong dòng frame-attach>` thì trong 1 s ô iframe chuyển xám, log có `frame-crash`, trang cha vẫn chạy.
3. **Devtools đọc được `console.log` của tab** (REWRITE:347).
   - Cách đo: lệnh smoke của 5.15 (`py scripts/devtools_smoke.py 6000`). Script này kết nối, lấy target, eval `console.log('smoke-' + (1+1)); 1+1`, chờ gói `resources-available-array` chứa `smoke-2`, rồi đọc cây DOM.
   - Ngưỡng:
     - Script in `PASS`.
     - Firefox → `about:debugging` → Setup → Network Location `localhost:6000` → Connect → Inspect tab: Console hiện `console.log` của trang; tab Inspector hiện cây `html`/`head`/`body`.
4. **Không hồi quy.**
   - Mọi test cũ vẫn pass: `ferra test` ở gốc repo và ở `shell-windows`, rồi `git checkout -- ferra.lock shell-windows/ferra.lock`. Số test fail = 0.
   - first-paint không chậm đi quá 5% so với khi tắt các tính năng mới. Đo trên cùng một bản build, mỗi cấu hình 5 lần, lấy trung vị:

     ```sh
     py -m http.server 8000 --bind 127.0.0.1 --directory tests/pages &
     for f in "" "--disable-bfcache --disable-site-isolation"; do
       for i in 1 2 3 4 5; do
         timeout 5 shell-windows/target/ferbrowser.exe $f "http://127.0.0.1:8000/counter.html" > fp.log 2>&1
         awk '$3=="first-paint"{print substr($2,3); exit}' fp.log
       done | sort -n | sed -n 3p
     done
     kill %1
     ```

     Lệnh in hai số: số đầu là khi bật tính năng, số sau là khi tắt. Ngưỡng: số đầu ≤ số sau × 1.05, hoặc hai số chênh nhau không quá 3 ms (mức nhiễu đo). `counter.html` là trang của đợt 0 (REWRITE:153). Mốc `first-paint` có từ REWRITE:148.

### Rủi ro lớn và điều kiện dừng

| Rủi ro | Dấu hiệu, cách đo | Điều kiện dừng / cách lùi |
|---|---|---|
| RAM tăng vì 3 renderer đóng băng cộng renderer cho iframe | Mở 5 tab, mỗi tab Back/Forward vài lần, thêm `frames.html`. Cộng cột "Mem Usage" của `tasklist //FI "IMAGENAME eq ferbrowser.exe" //FO CSV` | Tổng > 1.2 GB thì hạ `BF_MAX` xuống 1 và `FT_MAX_PER_TAB` xuống 4. Vẫn vượt thì mặc định tắt bfcache (`--disable-bfcache` thành mặc định) |
| Khôi phục bfcache sai trạng thái (timer chạy hai lần, trang trắng, sai scroll) | Kịch bản 5.5 cho `ticks` nhảy bất thường, hoặc tiêu đề không phải `persisted=true` | Sửa quá 8 giờ mà chưa xong thì giao đợt với bfcache tắt mặc định, ghi lỗi lại |
| Compositor (5.9) khó hơn dự kiến vì phụ thuộc chi tiết đợt 3 | 5.9 vượt 12 giờ | Cho phép tới 16 giờ. Quá mức đó thì iframe khác site hiện ô trắng có nhãn (như `--disable-site-isolation`), cổng 2 vẫn đo được bằng pid và title |
| Firefox đổi giao thức RDP, đòi packet hoặc field mới | Log có `dt-unknown <to> <type>`, toolbox báo lỗi | Đối chiếu và bổ sung tối đa 8 giờ cho cả 5.14–5.16. Quá mức thì ghi rõ phiên bản Firefox đã thử và chỉ giữ cổng 3 bằng script smoke |
| `set_nonblocking` của socket chưa từng chạy thật trên Windows (`FE:docs/SPEC.md:564-565`) | 5.13: `accept` hoặc `read` chặn luồng host | Dùng một luồng riêng chỉ để `accept` và đọc, chuyển gói qua kênh. Làm F.6 để có test thật |
| iframe làm tăng số process quá mức | Trang quảng cáo có hàng chục iframe | Đã có giới hạn `FT_MAX_PER_TAB = 16`, `FT_MAX_DEPTH = 4`. Lùi thêm: `FT_MAX_PER_TAB = 4`, hoặc `--disable-site-isolation` |
| Sandbox (5.17) làm hỏng tính năng chưa biết | Lỗi 5 (`ERROR_ACCESS_DENIED`) trong log renderer | Sandbox là tùy chọn. Tắt bằng `--disable-sandbox`, ghi lỗi lại, không chặn giao đợt |

Điều kiện dừng cả đợt: tổng giờ thực tế của phần lõi vượt 150% ước lượng (quá 180 giờ) mà chưa qua cổng 1 và cổng 2. Khi đó dừng, giao phần đã qua cổng, đẩy phần còn lại sang đợt sau.

## Đợt F: việc cần làm trong ngôn ngữ Ferra

### Mục tiêu và phạm vi

- Repo `ferra-lang/ferra` (`FE:`), gốc `1407b25`, bản 4.11.0. Cả đợt ra một bản 4.12.0.
- Không task nào chặn FerBrowser. REWRITE:142 vẫn đúng: mọi thứ đi được qua `win_call`. Mỗi task dưới đây ghi đợt FerBrowser nào cần nó, và trước khi có thì lách thế nào.
- Đợt F làm ba việc:
  - Sửa hai lỗi thật trên Windows mà FerBrowser đang dính:
    - `net_env` đọc `/proc/self/environ`, nên trên Windows `HTTP_PROXY`, `NO_PROXY`, `FERBROWSER_PROFILE` không có tác dụng (`src/net.fer:1156-1175`, dùng ở :1045-1047, :1062, :1080, :1292).
    - `std::fs::remove_file`/`remove_dir` luôn trả Err trên Windows (`FE:src/elf.rs:14369-14377`, :14432-14440).
  - Thêm API để FerBrowser bỏ dần `win_call`: process có argv, pipe, chờ nhiều handle, shm, `fetch_add`, atomic trên địa chỉ.
  - Chạy test Windows thật, gồm socket không chặn.
- SQLite: không làm. Ferra không có FFI (`shell-windows/src/win32.fer:1-30` phải tự dựng trampoline để gọi Win32), và REWRITE:274 đã chọn file log ghi nối (`std::fs::append`) thay cho SQLite. Bước "khi mở thì nén lại" (REWRITE:274) cần thay file an toàn, nên F.8 thêm `std::fs::rename`.
- Ngoài phạm vi:
  - PE emitter cho compiler viết bằng Ferra (`FE:ferra-src-clean/driver.fer:64-68`, :2530-2538). Phần Windows chỉ làm ở compiler Rust. F.11 chỉ port phần Linux.
  - macOS: chỉ cần build được. Hàm mới trả Err, hoặc bị chặn lúc biên dịch như `std::process` hiện nay.
  - `spawn`, `spawn_pipe`, `run_capture` cũ trên Windows. `MsgWaitForMultipleObjects`. `select` N kênh (F.3b). `catch_unwind` (REWRITE:136).
- Quy tắc chung cho mỗi builtin mới. Đi theo đường của `std::process::wait` và atomics:
  1. typecheck: `FE:src/typecheck.rs` (process :6718-6772, atomics :8546-8663).
  2. borrowck: `FE:src/borrowck.rs`. Bảng kiểu trả: process :783-810, fs :883-893, atomics :1203-1220. Danh sách hàm "their arguments are only read": đuôi ở :2262-2289.
  3. IR: `FE:src/ir.rs` (process :16392-16560, bảng kiểu trả về :17166-17175; atomics :12779-12873).
  4. Runtime `FE:src/elf.rs`: thêm `self.emit_*()` vào danh sách gọi (:4233-4283), rồi viết hàm.
     - Windows: dùng `win_prologue(n)` / `win_call(name)` (:750-779). n là số tham số đặt trên stack (tham số thứ 5 trở đi).
     - Thêm import vào `WIN_IMPORTS` (:210-264). Bảng xếp theo DLL, trong mỗi DLL xếp alphabet không phân biệt hoa thường (:210-213). Test `win_pe_headers_parse` (`FE:src/main.rs:6986`) kiểm lại.
     - Linux: thêm bản text vào `FE:src/codegen.rs` cho backend `--emit-asm` (`FE:src/main.rs:579`, :1190). Ví dụ cạnh `ferra_remove_file` (:4556-4561), `ferra_process_spawn` (:4974), atomics (:5583-5600).
  5. Fixture `FE:tests/<tên>.fer` và `#[test]` trong `mod tests` của `FE:src/main.rs` (:3913). Linux chạy qua `build_and_run_fixture` (:3951). Windows thêm một dòng vào bảng `win_fixtures` của F.6.
  6. SPEC (`FE:docs/SPEC.md`) và `FE:docs/design/V4.12.md`.
  7. Port phần Linux sang `FE:ferra-src-clean/`, theo quy ước hai compiler cùng tính năng (`FE:docs/self-hosting/PORT-V4.7.md:3-8`). Gom hết vào F.11.
- Máy dev hiện tại không có `wine`, và WSL chỉ có distro `docker-desktop`. Vì vậy F.6 cho test Windows chạy thẳng file .exe khi `cargo test` chạy trên Windows. Phần Linux (`cargo test` đầy đủ, bootstrap) cần một máy hoặc VM Linux x86-64.

### Hiện trạng code liên quan

| Mảng | Hiện trạng | Chỗ |
|---|---|---|
| Hai compiler | Rust (`FE:src/`) xuất ELF, PE, Mach-O. Compiler Ferra (`FE:ferra-src-clean/`) không có PE. Bootstrap phải ra stage2 == stage3 giống từng byte | `FE:ferra-src-clean/driver.fer:64-68`; `FE:docs/self-hosting/BOOTSTRAP.md:265-280`; `FE:docs/self-hosting/PORT-V4.11.md:69-90` |
| `std::process` | Chỉ Linux, một tham số. Target khác bị chặn lúc biên dịch. Trên Windows `id` trả -1, `exit` chỉ `ret` (không thoát) | `FE:src/main.rs:1043-1061`; `FE:docs/SPEC.md:522`; `FE:src/elf.rs:13017-13023`, :13182-13206 |
| fd trên Windows | fd 0/1/2 là std handle. fd khác chính là HANDLE cắt 32 bit. Pipe EOF đọc ra `Ok("")` | `FE:src/elf.rs:5462-5474`; `FE:docs/SPEC.md:521` |
| Kênh | Payload phải một slot. `Option`/`Result` là một slot nên `Option<Struct>` qua được. `select` đúng 2 receiver, là vòng poll 1 ms. Có `tx.clone()` | `FE:src/typecheck.rs:735-800`; `FE:docs/SPEC.md:546`, :555-556; `FE:src/elf.rs:7443-7452` |
| Atomics | `new`/`load`/`store`/`compare_exchange` trên hộp 8 byte. IR coi payload `AtomicI32` là `IrTy::Int` 64 bit. Chưa có `fetch_add` | `FE:src/elf.rs:6506-6559`; `FE:src/ir.rs:12779-12873`; `FE:docs/SPEC.md:543`, :549, :553 |
| `asm!` | Cú pháp Intel, có tiền tố `lock`, có `lock add`/`xchg`. Chưa có `xadd`/`cmpxchg` | `FE:src/elf.rs:15060-15066`, :15383-15392, :15486-15500 |
| Con trỏ thô | `addr as *mut T`, `read_volatile`/`write_volatile`, phải nằm trong `unsafe`. Không được qua ranh giới `spawn` (truyền địa chỉ dạng số) | `FE:docs/SPEC.md:126-160`; `shell-windows/src/win32.fer:64-118` |
| Vec / Box | Phần tử Vec: Int/Bool/String/Float/Fn/tuple scalar. Box: Int/Bool/Fn. Không có struct | `FE:src/ir.rs:1781-1851` |
| `Vec<u8>` | Mỗi byte chiếm một slot 8 byte | `FE:src/elf.rs:13515-13523` |
| Enum payload | Không nhận `TcpStream` | `FE:src/ir.rs:1684-1741` (nhánh nhận :1686-1701); `src/net.fer:1287-1289` |
| fs | `remove_file`/`remove_dir` luôn Err trên Windows/macOS. Không có `rename` | `FE:src/elf.rs:14369-14377`, :14432-14440 |
| env | Chỉ có `std::env::args`, không có `var` | `FE:src/typecheck.rs:7099-7107` |
| Test Windows | 7 test `*_under_wine` và `win_pe_headers_parse`. Không có wine thì tự bỏ qua. `e2e_fs_write` dùng `std::os::unix` mà không có `#[cfg(unix)]` | `FE:src/main.rs:6206`, :6310-6328, :6862-6901, :6543-6550 |
| Socket Windows | 10 fixture net mới chỉ build (kiểm cấu trúc). Chạy thật chỉ có `tcp_echo`, qua Wine. Chưa có lần chạy thật nào | `FE:src/main.rs:6255-6275`, :6310-6328; `FE:docs/design/NET.md:413-423` |
| Prelude | Code Ferra được chèn khi chương trình dùng tới. IR gọi được hàm prelude bằng `call_runtime` | `FE:src/prelude.rs:1-14`; `FE:src/expand.rs:886-900`, :1603-1612; `FE:src/ir.rs:9522-9523` |
| Ghi field lồng | Đã sửa ở `FE:` e329d2e, là tổ tiên của 1407b25. Test `FE:tests/nested_mut_field.fer` | Comment cũ ở `src/webhost.fer:478-485` |

### Danh sách task

#### F.1a `std::process` trên Windows: `spawn_argv`, `wait`, `try_wait`, `kill`, `id`, `exit`
- **Phụ thuộc:** F.6 (cần test Windows chạy thật).
- **Ước lượng:** 12 giờ
- **Đợt FerBrowser cần:** Đợt 1 (`shell-windows/src/proc.fer`: `proc_spawn_renderer`, `proc_poll_exit`, `proc_kill`, REWRITE:363). Đợt 5 dùng lại cho process theo site.
- **Lách trước khi có:** gọi `CreateProcessW`, `TerminateProcess`, `GetExitCodeProcess` qua `win_call` trong `win32.fer` (REWRITE:134, :368). Cách này đang là kế hoạch của Đợt 1, nên F.1a không chặn gì.
- **File:**
  - `FE:src/typecheck.rs` (cạnh :6718-6772)
  - `FE:src/borrowck.rs` (cạnh :790-805)
  - `FE:src/ir.rs` (cạnh :16392-16560; bảng kiểu trả về :17166-17175)
  - `FE:src/elf.rs`: danh sách gọi (:4260-4263), hàm mới cạnh :13017-13206, `WIN_IMPORTS` (:214-264)
  - `FE:src/codegen.rs` (bản text, cạnh `ferra_process_spawn` :4974)
  - `FE:src/prelude.rs` (`STD_PRELUDE` :218), `FE:src/expand.rs` (:1603-1612)
  - `FE:src/main.rs` (gate :831-856, :1043-1061; test)
  - mới: `FE:tests/process_argv.fer`
  - `FE:docs/SPEC.md:522`, `FE:docs/design/V4.12.md`
- **Thiết kế:**
  - API mới. Tên giữ trong `std::process`, đúng đề xuất ở REWRITE:134:

    | Hàm | Kiểu | Lỗi |
    |---|---|---|
    | `std::process::spawn_argv(path: &str, args: &Vec<String>)` | `Result<(i64, i64), String>`, trả `(pid, h)` | `"cannot spawn process"` |
    | `std::process::wait(h: i64)` | `Result<i32, String>`, như cũ | `"cannot wait for process"` |
    | `std::process::try_wait(h: i64)` | `Result<bool, String>`; `true` là đã thoát | `"cannot wait for process"` |
    | `std::process::kill(h: i64)` | `Result<(), String>` | `"cannot kill process"` |
    | `std::process::id()`, `std::process::exit(code)` | như cũ, nay chạy thật trên Windows | |

  - `h` là handle để chờ và kill. Linux: `h == pid`. Windows: `h` là HANDLE process cắt 32 bit, giống quy ước fd ở `FE:src/elf.rs:5462-5474`.
  - Hợp đồng chung cho hai OS:
    - `argv[0]` của con là `path`. `args` là phần còn lại.
    - Mỗi process phải được `wait` đúng một lần, kể cả sau `kill`. Không `wait` thì Linux để lại zombie, Windows rò handle.
    - `try_wait` không tiêu thụ handle. Gọi bao nhiêu lần cũng được, cho tới khi `wait`.
  - Khác nhau giữa hai OS. Ghi vào SPEC:
    - Linux: exec hỏng thì con thoát 127, `spawn_argv` vẫn Ok. Windows: `CreateProcessW` hỏng thì `spawn_argv` trả Err ngay.
    - Windows: `path` phải là đường dẫn có đuôi `.exe`. Không tìm theo PATH.
    - Mã thoát Windows là DWORD, được đọc thành i32 có dấu (movslq). Ví dụ `0xC0000005` thành số âm.
    - `ponytail:` mã thoát `0xFFFFFFFF` (-1) bị IR đọc thành Err. Muốn sửa thì đổi sentinel lỗi của `ferra_process_wait` sang `i64::MIN`.
  - Dựng command line Windows bằng Ferra trong prelude, không viết bằng mã máy:
    - Thêm `__ferra_win_cmdline(path: &str, args: &Vec<String>) -> String` và `__ferra_win_quote(a: &str) -> String` vào `STD_PRELUDE`. Dùng `out.push(a[i])`, vì `push` nối đúng một byte (`ferra_str_append_byte`, `FE:src/ir.rs:13408-13424`), giống `__ferra_path_substr`. Copy từng phần tử bằng `format!("{}", args[k])`, như `FE:ferra-src-clean/analysis_analysis.fer:369-373`.
    - Quy tắc quote (theo cách `CommandLineToArgvW` và CRT MSVC tách tham số):
      - Tham số không rỗng và không chứa space, tab, `\n`, `\v`, `"`: giữ nguyên.
      - Còn lại: bọc trong `"`. Gặp `"` thì ghi `2*bs + 1` dấu `\` rồi `"` (bs là số `\` đứng ngay trước). Hết chuỗi thì ghi `2*bs` dấu `\` rồi `"`. `\` đứng trước ký tự khác thì giữ nguyên.
      - `path` cũng qua `__ferra_win_quote`. Đường dẫn không chứa `"`, nên quy tắc riêng của argv[0] không ảnh hưởng.
    - Trigger: `expr_uses_std_prelude` (`FE:src/expand.rs:1603-1612`) trả true khi gặp lời gọi `std::process::spawn_argv` hoặc `std::process::spawn_argv_keep` (F.1b).
    - IR gọi prelude bằng `call_runtime("__ferra_win_cmdline", vec![path, args_ref])`, như `__ferra_f64_to_string` (`FE:src/ir.rs:9522-9523`).
    - `ponytail:` IR không biết target, nên Linux cũng dựng chuỗi này rồi bỏ đi. Chi phí khoảng 1 µs mỗi lần spawn. Muốn bỏ thì truyền target vào `ir::lower`.
  - Lấy `(data, len)` của `&Vec<String>`: thêm hàm `whole_vec_borrow(arg, want: IrTy)` trong `FE:src/ir.rs`, tổng quát hóa `net_whole_vec_borrow` (:11738-11766, hiện chỉ nhận `Vec<Int>`). Hàm emit `IrInstr::VecData` và `IrInstr::VecLen`, không tạo slice box. Chỉ nhận `&tên_biến`. Dạng khác thì báo lỗi "`std::process::spawn_argv` expects `&v` of a `Vec<String>` variable".
  - Runtime `ferra_process_spawn_argv(path, argv_data, argc, cmd, keep_data, keep_len) -> i64` (6 tham số, vừa đủ rdi..r9):
    - Trả packed `(pid << 32) | (h & 0xffffffff)`, -1 khi lỗi. IR tách ra giống spawn_pipe (`FE:src/ir.rs:16418-16466`): pid = `packed >> 32`, h = `packed & 0xFFFFFFFF`, rồi `EnumNewMulti { tag: 0, payloads: [pid, h] }`.
    - F.1a luôn truyền `keep_data = 0`, `keep_len = 0`. F.1b dùng hai tham số này.
  - Linux (`!is_windows() && !is_macos()`):
    - Trong tiến trình cha, trước fork: cấp mảng `(argc + 2) * 8` bằng `ferra_alloc`. `argv[0] = ferra_path_to_cstr(path)`, `argv[i+1] = ferra_path_to_cstr(data[i])`, `argv[argc+1] = 0`. `ferra_path_to_cstr` ở `FE:src/elf.rs:12442-12460`.
    - envp lấy như `run_capture`: `ferra_argv + 8*ferra_argc + 8` (`FE:src/elf.rs:13330-13333`).
    - fork (57). Con: execve (59) với `argv[0]`, argv, envp. Hỏng thì thoát 127, giống `ferra_process_spawn`. Con chỉ gọi syscall, không gọi allocator, nên an toàn khi cha có nhiều luồng.
    - Cha: free từng cstr và mảng argv. Trả `(pid << 32) | pid`. fork hỏng thì trả -1.
    - `try_wait`: `waitid` (247) với `idtype = P_PID (1)`, `id = h`, `infop` = 128 byte đã đặt 0, `options` (%r10) = `WEXITED 4 | WNOHANG 1 | WNOWAIT 0x01000000`. Kết quả âm thì Err. `si_pid` (offset 16) bằng 0 thì `false`, khác 0 thì `true`. WNOWAIT để con chưa bị reap, `wait` sau đó vẫn chạy.
    - `kill`: syscall 62 với tín hiệu 9 (SIGKILL). 0 thì Ok, âm thì Err.
  - Windows (`is_windows()`):
    - Helper mới `ferra_win_utf16(s in %rdi) -> %rax`: chép `&str`/`String` (UTF-8, độ dài ở `-8(%rdi)`) sang buffer UTF-16 có NUL cuối, cấp bằng `ferra_alloc`. Người gọi free.
      - Gọi `MultiByteToWideChar(65001, 0, s, len, NULL, 0)` để lấy n, cấp `(n + 1) * 2`, gọi lần hai với `(buf, n)`, rồi ghi `movw $0` ở `buf + 2n`.
      - Có 2 tham số trên stack, nên dùng `win_prologue(2)`.
      - `len == 0` thì bỏ qua API (API trả 0 khi cb = 0), chỉ cấp 2 byte và ghi 0.
      - Nạp mọi giá trị nằm trên frame vào thanh ghi TRƯỚC `win_prologue`, theo quy tắc ở `FE:src/elf.rs:745-749`.
    - `ferra_process_spawn_argv`:
      1. `app = ferra_win_utf16(path)`, `cmdw = ferra_win_utf16(cmd)`.
      2. `blk = ferra_alloc(128)`, đặt 0 cả 128 byte (`xor eax,eax; mov ecx,128; rep stosb`). `[0,104)` là STARTUPINFOW, ghi `cb = 104` ở offset 0. `[104,128)` là PROCESS_INFORMATION.
      3. `CreateProcessW(app, cmdw, NULL, NULL, bInherit, 0, NULL, NULL, blk, blk+104)`:
         - Có 6 tham số trên stack, nên dùng `win_prologue(6)`.
         - Trước prologue: `blk` vào %r10, `blk+104` vào %r11, `bInherit` vào %rax. F.1a luôn dùng 0; F.1b dùng 1 khi `keep_len > 0`.
         - Sau prologue: `[rsp+32] = rax`, `[rsp+40] = 0`, `[rsp+48] = 0`, `[rsp+56] = 0`, `[rsp+64] = r10`, `[rsp+72] = r11`.
         - `cmdw` phải ghi được, vì API có thể sửa nó. Buffer từ `ferra_alloc` thỏa điều này.
      4. Trả 0 thì kết quả -1. Khác 0 thì `CloseHandle(hThread)` (blk+112), lấy `hProcess` (blk+104) và `dwProcessId` (DWORD ở blk+120).
      5. Free `app`, `cmdw`, `blk`. Trả `(pid << 32) | (hProcess & 0xffffffff)`.
    - `wait(h)`: `WaitForSingleObject(h, 0xFFFFFFFF)`. Kết quả khác 0 thì -1. Sau đó `GetExitCodeProcess(h, &code)` (DWORD trên frame, `lea` trước prologue), rồi `CloseHandle(h)`, rồi trả `movslq code`.
    - `try_wait(h)`: `WaitForSingleObject(h, 0)`. 0 thì trả 1. `0x102` (WAIT_TIMEOUT) thì trả 0. Còn lại trả -1.
    - `kill(h)`: `TerminateProcess(h, 1)`. Khác 0 thì Ok. Bằng 0 thì gọi `WaitForSingleObject(h, 0)`: kết quả 0 (process đã thoát) vẫn coi là Ok, giống Linux kill lên zombie. Còn lại thì Err.
    - `id()`: `GetCurrentProcessId`. `exit(code)`: `ExitProcess(code)`. Cả hai đã có trong `WIN_IMPORTS`.
  - Lỗi của try_wait và kill: runtime trả -1 thì IR tạo Err, giống `std::process::wait`. try_wait trả 0/1 rồi IR đổi sang bool.
  - macOS: mọi hàm mới vẫn là stub trả -1, và vẫn bị gate chặn như hiện nay.
  - Import mới, chèn đúng thứ tự trong `WIN_IMPORTS`: `CreateProcessW` (sau `CreateFileA`), `GetExitCodeProcess` (sau `GetCurrentProcessId`), `MultiByteToWideChar` (sau `LocalFree`), `TerminateProcess` (trước `TryAcquireSRWLockExclusive`).
  - Gate (`FE:src/main.rs:1043-1061`):
    - Gộp `ir_uses_process` và `ir_uses_process_beyond_run_capture` (:831-856) thành `ir_uses_process_beyond(prog, ok: &[&str]) -> bool`. Hàm trả true khi có lời gọi `ferra_process_*` mà tên không nằm trong `ok`. So nguyên tên, không so tiền tố.
    - `const WIN_PROCESS_OK: &[&str] = &["ferra_process_spawn_argv", "ferra_process_wait", "ferra_process_try_wait", "ferra_process_kill", "ferra_process_id", "ferra_process_exit"];`. `pipe` của F.1b nằm trong `std::io` (runtime `ferra_io_pipe`), không qua gate này.
    - FerOS dùng `&["ferra_process_run_capture"]`, giữ hành vi cũ. Windows dùng `WIN_PROCESS_OK`, báo "error: std::process::spawn/spawn_pipe/run_capture are only supported on linux-x86_64 yet (use spawn_argv)". macOS giữ nguyên.
  - `ponytail:` chưa có cwd riêng, env riêng, token, hay chuyển hướng stdin/stdout/stderr. Muốn có thì thêm `spawn_with(path, args, opts)` khi có người cần. Khi cha bị chuyển hướng stdout và `bInherit = 0`, stdout của con trên Windows: chưa kiểm. Fixture vì thế ghi ra file.
- **Các bước:**
  1. typecheck: thêm nhánh `std::process::spawn_argv` (arg 0 là `&str` hoặc `String`, arg 1 là `&Vec<String>`), `try_wait` và `kill` (một `i64`). Mẫu là nhánh spawn/wait ở :6720-6772.
  2. borrowck: thêm kiểu trả về vào bảng ở :786-808. `args` chỉ bị mượn.
  3. IR: thêm `whole_vec_borrow`, lowering spawn_argv (gọi prelude, gọi runtime, tách packed), try_wait, kill. Thêm kiểu trả về vào :17166-17175.
  4. prelude và trigger expand.
  5. elf.rs Linux: `emit_process_spawn_argv`, `emit_process_try_wait`, `emit_process_kill`. Thêm vào danh sách gọi cạnh `emit_process_spawn` (:4260).
  6. elf.rs Windows: `emit_win_utf16` (phát trong một `if self.is_windows()` riêng cạnh khối Windows/macOS `FE:src/elf.rs:4393-4396`, vì gọi import Windows; xem F.10), nhánh Windows của spawn_argv, wait, try_wait, kill, id, exit. Thêm 4 import.
  7. codegen.rs: bản text của 3 hàm Linux mới.
  8. main.rs: gate mới, test, dòng `win_fixtures`.
  9. SPEC:522: thêm API mới, bỏ "Linux x86-64 only" cho các hàm trong `WIN_PROCESS_OK`, ghi các khác biệt ở trên. V4.12.md §1.
- **Tham chiếu:** `FE:src/elf.rs:13017-13206` (process hiện có), `:5684-5760` (`emit_init_args`, mẫu gọi API có tham số trên stack), `:12108-12124` (`win_create_file`, mẫu `mov_imm32_rsp`). Rust std `library/std/src/sys/pal/windows/process.rs` (`make_command_line`, `kill` xử lý ERROR_ACCESS_DENIED): chưa kiểm dòng, không có trong browser-refs.
- **Test:**
  - Fixture `FE:tests/process_argv.fer`:
    - Cha: `args[1]` là thư mục tạm. Gọi `spawn_argv(&args[0], &a)` với `a = ["--child", <file>, "a b", "c\"d", "", "e\\", "f\\\\\"g", "chào"]` (viết theo cú pháp chuỗi Ferra). `wait` rồi in `code 7`. Đọc file rồi in nguyên văn.
    - Con `--child <file>`: với mỗi tham số từ vị trí 3, ghi `[` + tham số + `]\n` vào file bằng `std::fs::append`, rồi `std::process::exit(7)`.
    - Cha spawn lần hai với `--sleep` (con `std::thread::sleep(5000)`). `try_wait` ra `false`, in `running true`. `kill` in `killed`. `wait` in `reaped`; mã thoát khác nhau giữa hai OS nên không in.
    - In `pid ok {}` với `std::process::id() > 0i64`.
    - Kiểu viết theo `FE:tests/std_io_process_adapters.fer:80-125`: `match … { Ok(v) => v, Err(e) => panic!("{}", e), }`. Không dùng `unwrap` (SPEC không có).
  - Output kỳ vọng, cả Linux lẫn Windows:
    ```
    code 7
    [a b]
    [c"d]
    []
    [e\]
    [f\\"g]
    [chào]
    running true
    killed
    reaped
    pid ok true
    ```
  - `#[test] e2e_process_argv` (Linux, `build_and_run_fixture`), thêm `e2e_process_argv_asm` (`--emit-asm`), và một dòng trong `win_fixtures`.
  - Thêm test gate: build `tests/process_capture.fer` cho `Target::WindowsX86_64` phải báo lỗi có chữ "use spawn_argv".
- **Xong khi:** cả ba test trên pass. `cargo test --bin ferra` trên Linux không có test cũ nào hỏng. `win_pe_headers_parse` vẫn pass với 4 import mới.
- **Rủi ro:**
  - Sai thứ tự hay sai offset tham số trên stack khi gọi `CreateProcessW` thì crash, khó dò. Cách giảm: viết `ferra_win_utf16` trước, test riêng nó qua `env::var` của F.10 hoặc một fixture tạm; rồi mới tới CreateProcessW.
  - Antivirus có thể chặn file .exe vừa build tự spawn chính nó. Gặp thì báo người dùng để họ tự quyết thêm ngoại lệ, như F.6; không tự đổi cấu hình máy. Ghi vào NET.md cùng chỗ với F.6.

#### F.1b Pipe và kế thừa handle: `std::io::pipe`, `std::process::spawn_argv_keep`
- **Phụ thuộc:** F.1a.
- **Ước lượng:** 9 giờ
- **Đợt FerBrowser cần:** Đợt 1 (`shell-windows/src/ipcwin.fer`: `ipc_pipe_pair`, `ipc_write_frame`, REWRITE:362).
- **Lách trước khi có:** `CreatePipe`, `SetHandleInformation` qua `win_call` (REWRITE:134, :368).
- **File:** `FE:src/typecheck.rs`, `FE:src/borrowck.rs`, `FE:src/ir.rs`, `FE:src/elf.rs`, `FE:src/codegen.rs`, `FE:src/main.rs`; mới: `FE:tests/process_pipe.fer`; `FE:docs/SPEC.md:521-522`.
- **Thiết kế:**
  - `std::io::pipe() -> Result<(i32, i32), String>` trả `(read_fd, write_fd)`. Lỗi là `"cannot create pipe"`.
    - Đặt trong `std::io`, cạnh `read_fd`/`write_fd`/`close_fd` (SPEC:521), vì hai đầu pipe dùng đúng các hàm này. Rust cũng đặt `pipe` trong `std::io`.
    - Runtime `ferra_io_pipe() -> i64` trả packed `(r << 32) | (w & 0xffffffff)`, -1 khi lỗi. IR tách như spawn_pipe (`FE:src/ir.rs:16418-16466`).
    - Linux: `pipe2` (293) với `O_CLOEXEC 0x80000`, mảng `int[2]` trên frame. Có O_CLOEXEC thì đầu pipe không lọt sang con nào, trừ khi được giữ lại bằng `keep`.
    - Windows: `CreatePipe(&r, &w, NULL, 0)`, `win_prologue(0)`. Hai địa chỉ phải `lea` trước prologue. SA là NULL nên handle không kế thừa được.
    - macOS và FerOS: stub trả -1, tức Err lúc chạy. Không qua gate.
  - `std::process::spawn_argv_keep(path: &str, args: &Vec<String>, keep: &Vec<i64>) -> Result<(i64, i64), String>`:
    - Giống `spawn_argv`, nhưng các fd/handle trong `keep` được con thừa hưởng với cùng giá trị số. Con biết giá trị qua argv, ví dụ `--ipc 312 316`.
    - Dùng chung runtime `ferra_process_spawn_argv`. IR lấy `(keep_data, keep_len)` bằng `whole_vec_borrow(arg, IrTy::Int)` của F.1a.
    - Linux, trong con sau fork, trước execve: với mỗi k, gọi `fcntl(k, F_SETFD 2, 0)` (syscall 72) để bỏ CLOEXEC. Lỗi thì con thoát 127.
    - Windows:
      1. Với mỗi k: `SetHandleInformation(k, HANDLE_FLAG_INHERIT 1, 1)`. Lỗi thì trả -1.
      2. `CreateProcessW` với `bInheritHandles = 1`.
      3. Với mỗi k: `SetHandleInformation(k, 1, 0)`, chạy cả khi CreateProcessW hỏng.
  - Socket của Ferra trên Windows hiện kế thừa được:
    - `socket()` (`FE:src/elf.rs:9718`, :9903) mặc định tạo socket kế thừa được. `WSASocketW` (:10500) chỉ truyền `WSA_FLAG_OVERLAPPED`.
    - Khi `bInheritHandles = 1`, renderer sẽ cầm luôn socket của network service. Socket đó không đóng hẳn được, và sandbox của Đợt 5 bị thủng.
    - Sửa: sau mỗi `socket()` (:9718, :9903) và `accept` (:9850) thành công, gọi `SetHandleInformation(s, 1, 0)`. `WSASocketW` dùng cờ `0x81` (`WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT`). Socket từ `accept` có thừa hưởng cờ của listener không: chưa kiểm, nên gọi luôn cho chắc.
    - Handle file, pipe, event, mapping của Ferra đều tạo với SA NULL nên vốn không kế thừa. Std handle vẫn được kế thừa; điều này vô hại.
  - `ponytail:`
    - Từ bước 1 tới bước 3 có race: một luồng khác spawn cùng lúc với `bInheritHandles = 1` sẽ lấy luôn các handle trong `keep`. FerBrowser chỉ spawn từ một luồng nên chưa gặp. Cách nâng cấp: `STARTUPINFOEXW` với `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` và cờ `EXTENDED_STARTUPINFO_PRESENT 0x80000`.
    - Không thêm `available_fd`. `ipc_try_read_frame` (REWRITE:362) vẫn cần `PeekNamedPipe` qua `win_call`, hoặc một luồng đọc chặn bằng `read_fd` rồi đẩy frame qua kênh. Khi FerBrowser muốn bỏ hẳn `win_call`, thêm `std::io::available_fd(fd) -> Result<i32, String>` (Windows `PeekNamedPipe`, Linux `ioctl` `FIONREAD 0x541B`), khoảng 2 giờ.
    - Không có `read_fd_bytes`/`write_fd_bytes`. `String` của Ferra chứa được byte bất kỳ, nên frame nhị phân đi qua `read_fd`/`write_fd` được (`push_byte`, `s[i]`).
  - Import mới: `CreatePipe` (sau `CreateFileA`, trước `CreateProcessW`), `SetHandleInformation` (sau `ReleaseSRWLockExclusive`, trước `Sleep`).
- **Các bước:**
  1. typecheck, borrowck, IR cho `std::io::pipe` và `spawn_argv_keep`.
  2. elf.rs Linux: `emit_io_pipe`, và vòng `fcntl` trong con của `ferra_process_spawn_argv`.
  3. elf.rs Windows: `emit_io_pipe`, hai vòng `SetHandleInformation` quanh `CreateProcessW`, 2 import. Sửa 3 chỗ tạo socket.
  4. codegen.rs: bản text của `ferra_io_pipe` và vòng `fcntl`.
  5. Fixture, test, dòng `win_fixtures`. SPEC:521 thêm `pipe`, SPEC:522 thêm `spawn_argv_keep`.
- **Tham chiếu:** `FE:src/elf.rs:5462-5474` (`emit_win_fd_handle`: fd khác 0/1/2 là HANDLE). SPEC:521: pipe EOF trên Windows đọc ra `Ok("")`.
- **Test:**
  - Fixture `FE:tests/process_pipe.fer`:
    - Cha: `pipe()` hai lần, được `(r1, w1)` cho chiều cha → con và `(r2, w2)` cho chiều con → cha. Gọi `spawn_argv_keep(&args[0], ["--echo", r1, w2], [r1 as i64, w2 as i64])`. Sau đó `close_fd(r1)`, `close_fd(w2)`.
    - Cha ghi 4 byte `1 2 3 255` (`push_byte`) vào `w1`, rồi `close_fd(w1)`.
    - Con `--echo <r> <w>`: đọc `r` tới `Ok("")`. Với mỗi byte b, ghi `(b + 1) & 255`. Lấy byte bằng `(s[i] as i32) & 255`; `s[i] as i32` với byte ≥ 0x80: chưa kiểm, nên phải `& 255`. Xong thì đóng `w` rồi thoát 0. Hàm `num(s: &str) -> i32` tự parse số, vì SPEC không có `parse`.
    - Cha đọc `r2` tới EOF, in các byte cách nhau bằng space, in `eof`, rồi `wait` và in `code 0`.
    - Kiểm tra socket không lọt sang con: trước khi spawn, cha mở `TcpListener` ở `127.0.0.1:18120`. Ngay sau spawn (con đang chặn ở `read_fd(r)`), cha đóng listener rồi `TcpStream::connect` tới cổng đó, in thông báo lỗi. Kỳ vọng là `cannot connect`. Nếu con thừa hưởng socket thì connect thành công. Làm bước này trước khi ghi vào `w1`.
  - Output kỳ vọng:
    ```
    cannot connect
    2 3 4 0
    eof
    code 0
    ```
  - `e2e_process_pipe`, `e2e_process_pipe_asm`, một dòng `win_fixtures`. Fixture dùng `net_test_lock` vì có cổng TCP.
- **Xong khi:** các test trên pass trên Linux và Windows. Fixture net cũ vẫn pass sau khi sửa cờ socket.
- **Rủi ro:**
  - Cha quên đóng bản sao `w2` thì `read_fd(r2)` không bao giờ thấy EOF, và test treo. Test phải có timeout. F.6 đặt timeout chung 30 s cho mỗi dòng `win_fixtures`.
  - Trên Linux, socket không có `SOCK_CLOEXEC`, nên con cũng thừa hưởng listener và dòng `cannot connect` sẽ sai. Sửa luôn: đổi type thành `1 | 0x80000` (:8329, :8589) và `2 | 0x80000` (:8442). Thêm 1 giờ, đã tính trong 9 giờ. `ponytail:` socket từ `accept` (43, :8523) và `dup` (32, :9214) trên Linux vẫn không có CLOEXEC. Nâng cấp bằng `accept4` (288) và `fcntl F_DUPFD_CLOEXEC`.

#### F.2 Bộ nhớ dùng chung trên Windows: `std::os::windows::mapping_*`
- **Phụ thuộc:** F.1b (truyền handle sang con), F.3a (namespace `std::os::windows`, gate, `wait_any` và event cho fixture).
- **Ước lượng:** 8 giờ
- **Đợt FerBrowser cần:** Đợt 1 (pixel đi qua shm, hai buffer front/back, REWRITE:104; `shm_create`/`shm_open`/`shm_map` trong `ipcwin.fer`, REWRITE:362). Đợt 3 (buffer của compositor).
- **Lách trước khi có:** `CreateFileMappingW`/`MapViewOfFile` qua trampoline, đọc ghi bằng `win_peek/poke_*` (REWRITE:135; `shell-windows/src/win32.fer:64-102`).
- **File:** `FE:src/typecheck.rs`, `FE:src/borrowck.rs`, `FE:src/ir.rs`, `FE:src/elf.rs`, `FE:src/main.rs`; mới: `FE:tests/win_shm.fer`; SPEC (mục `std::os::windows` do F.3a tạo).
- **Thiết kế:**
  - API. Chỉ có trên Windows; target khác bị gate của F.3a chặn lúc biên dịch:

    | Hàm | Win32 | Lỗi |
    |---|---|---|
    | `mapping_create(size: i64) -> Result<i64, String>` | `CreateFileMappingW(-1, NULL, PAGE_READWRITE 4, size >> 32, size & 0xffffffff, NULL)`, 2 tham số trên stack | `"cannot create mapping"`; `size <= 0` cũng báo lỗi này |
    | `map_view(h: i64, size: i64) -> Result<i64, String>` (trả địa chỉ) | `MapViewOfFile(h, FILE_MAP_ALL_ACCESS 0xF001F, 0, 0, size)`, 1 tham số trên stack | `"cannot map view"` |
    | `unmap_view(addr: i64) -> Result<(), String>` | `UnmapViewOfFile(addr)` | `"cannot unmap view"` |
    | `duplicate_to(h: i64, process: i64) -> Result<i64, String>` | `DuplicateHandle(GetCurrentProcess(), h, process, &out, 0, FALSE, DUPLICATE_SAME_ACCESS 2)`, 3 tham số trên stack | `"cannot duplicate handle"` |
    | đóng handle | `close_handle` của F.3a | |

  - `process` của `duplicate_to` là `h` mà `spawn_argv` trả về. Handle đó có đủ quyền `PROCESS_DUP_HANDLE`, vì chính ta tạo process. `process = -1` là chính tiến trình này (pseudo-handle của `GetCurrentProcess`). Giá trị trả về chỉ có nghĩa trong process đích; gửi nó cho con qua pipe.
  - Đọc ghi vùng nhớ bằng con trỏ thô có sẵn, không thêm builtin: `let p = addr as *mut i32; unsafe { p.write_volatile(42); }` (SPEC:126-160). Con trỏ không qua được `spawn`, nên truyền `addr` dạng số (SPEC:126-160).
  - Hai cách đưa mapping sang con:
    - Khi spawn: cho vào `keep` của `spawn_argv_keep` (F.1b), truyền giá trị qua argv. Đúng cách REWRITE:102 mô tả.
    - Sau khi con đã chạy: `duplicate_to(m, h_con)`, rồi gửi giá trị qua pipe. Đợt 3 cần cách này khi đổi kích thước buffer.
  - `ponytail:`
    - Không có mapping có tên. Không có bản Linux. Nâng cấp cho Linux: `memfd_create` (319) cộng `mmap` (9), fd truyền bằng `keep`.
    - Không có atomic trên vùng nhớ; F.4b làm phần đó.
  - Import mới: `CreateFileMappingW` (sau `CreateFileA`), `DuplicateHandle` (sau `DeleteFileA` của F.8, trước `ExitProcess`), `GetCurrentProcess` (ngay trước `GetCurrentProcessId`), `MapViewOfFile` (sau `LocalFree`), `UnmapViewOfFile` (sau `TryAcquireSRWLockExclusive`, trước `VirtualAlloc`).
  - Runtime: `ferra_oswin_mapping_create`, `ferra_oswin_map_view`, `ferra_oswin_unmap_view`, `ferra_oswin_duplicate_to`. Chỉ phát khi `is_windows()`. Trả 0 khi lỗi, IR đổi thành Err; địa chỉ và handle hợp lệ không bao giờ là 0. Với `unmap_view`, runtime trả 1/0.
- **Các bước:**
  1. typecheck, borrowck, IR cho 4 hàm, theo mẫu `event_*` của F.3a.
  2. elf.rs Windows: 4 hàm, 5 import. Mỗi hàm dùng `win_prologue(n)` đúng số tham số trên stack ở bảng trên. Nạp giá trị trên frame vào thanh ghi trước prologue.
  3. Fixture, dòng `win_fixtures`, SPEC, V4.12.md.
- **Tham chiếu:** `LB:Libraries/LibWebView/PageBackingStores.cpp` (front và backup buffer, REWRITE:104). `FE:src/elf.rs:12108-12124` (mẫu 3 tham số trên stack).
- **Test:**
  - Fixture `FE:tests/win_shm.fer`, chỉ chạy trên Windows:
    1. Cha: `m = mapping_create(4096)`, `p = map_view(m, 4096)`, ghi i32 `42` ở offset 0. `ev = event_create()`.
    2. Cha: `spawn_argv_keep(&args[0], ["--shm", m, ev], [m, ev])`.
    3. Con `--shm <m> <ev>`: `map_view(m, 4096)`, đọc offset 0, ghi giá trị đó ở offset 8, `event_set(ev)`, thoát 0.
    4. Cha: `wait_any(&[ev, h], 5000)`, in `wait {}`. Event có index 0, và khi cả hai đều đã báo thì `WaitForMultipleObjects` trả index nhỏ nhất, nên kết quả luôn là 0.
    5. Cha đọc offset 8, in `shm {}`. `wait(h)`, in `code {}`.
    6. Cha: `d = duplicate_to(m, -1)`, `q = map_view(d, 4096)`, đọc offset 0, in `dup {}`. `unmap_view` hai view, `close_handle` cho `m`, `d`, `ev`.
  - Output kỳ vọng:
    ```
    wait 0
    shm 42
    code 0
    dup 42
    ```
  - Thêm một test: build fixture này cho Linux phải báo "std::os::windows is only supported on windows-x86_64".
- **Xong khi:** dòng `win_fixtures` của `win_shm` pass, test gate pass, `win_pe_headers_parse` pass.
- **Rủi ro:** `MapViewOfFile` có 5 tham số, cái cuối nằm ở `[rsp+32]`. Đặt sai chỗ thì API vẫn chạy, chỉ map sai kích thước. Fixture ghi ở offset 8 nên phát hiện được việc không map gì.

#### F.3a Chờ nhiều handle: `std::os::windows::wait_any` và event
- **Phụ thuộc:** F.1a (handle process để chờ).
- **Ước lượng:** 6 giờ
- **Đợt FerBrowser cần:** Đợt 1 (luồng Browser chờ process renderer thoát cùng lúc với IPC), Đợt 3 (compositor chờ "có frame mới"), Đợt 5 (chờ nhiều renderer).
- **Lách trước khi có:** poll `PeekNamedPipe` trong vòng lặp có sẵn (`Sleep(8)` ở `shell-windows/src/main.fer:4950`), như REWRITE:105 và :138.
- **File:** `FE:src/typecheck.rs`, `FE:src/borrowck.rs`, `FE:src/ir.rs`, `FE:src/elf.rs`, `FE:src/main.rs` (gate, test); mới: `FE:tests/win_wait_any.fer`; `FE:docs/SPEC.md` (mục mới `std::os::windows` cạnh SPEC:522).
- **Thiết kế:**
  - Namespace mới `std::os::windows`, chỉ có trên Windows. F.2 dùng chung namespace này.
  - API:

    | Hàm | Win32 | Kết quả |
    |---|---|---|
    | `wait_any(handles: &Vec<i64>, timeout_ms: i32) -> i32` | `WaitForMultipleObjects(len, data, FALSE, ms)`; `ms < 0` là `INFINITE 0xFFFFFFFF` | index i của handle đã báo (`0x80 + i` cũng trả i); -1 khi hết giờ (`0x102`); -2 khi lỗi, khi `len == 0` hoặc `len > 64` (không gọi API) |
    | `event_create() -> Result<i64, String>` | `CreateEventW(NULL, FALSE, FALSE, NULL)`: auto-reset, ban đầu chưa báo, không tên | `"cannot create event"` |
    | `event_set(h: i64) -> Result<(), String>` | `SetEvent(h)` | `"cannot set event"` |
    | `close_handle(h: i64) -> Result<(), String>` | `CloseHandle(h)` | `"cannot close handle"` |

  - `wait_any` lấy `(data, len)` bằng `whole_vec_borrow(arg, IrTy::Int)` của F.1a. Slot của `Vec<i64>` rộng 8 byte, đúng bằng một HANDLE, nên `data` là mảng `HANDLE*` mà API cần, không phải chép.
  - Trả `i32` thay vì `Result`, vì vòng lặp sự kiện cần phân biệt index và hết giờ mà không phải `match` hai tầng. Ghi rõ trong SPEC.
  - Pipe vô danh không chờ được bằng `WaitForMultipleObjects`. Mẫu dùng trong SPEC và V4.12.md: luồng đọc pipe chặn ở `read_fd`, đọc được thì đẩy qua kênh rồi `event_set(ev)`. Luồng chính `wait_any(&[ev, h_renderer], -1)`.
  - Không có `MsgWaitForMultipleObjects`: shell đã chờ message qua `win_call`, và Ferra không biết gì về message queue.
  - Gate (`FE:src/main.rs`, cạnh :1043-1061): thêm `ir_calls_prefix(prog, "ferra_oswin_")`, viết như `ir_uses_process` (:831-841). Target không phải Windows thì báo "error: std::os::windows is only supported on windows-x86_64".
  - Runtime: `ferra_oswin_wait_any(data, len, ms)`, `ferra_oswin_event_create`, `ferra_oswin_event_set`, `ferra_oswin_close_handle`. Chỉ phát khi `is_windows()`. Gate bảo đảm target khác không tham chiếu tới các symbol này. Không cần bản codegen.rs, vì `--emit-asm` chỉ cho Linux (SPEC:861-866).
  - Import mới: `CreateEventW` (sau `CloseHandle`, trước `CreateFileA`), `SetEvent` (sau `RemoveDirectoryA` của F.8, trước `SetHandleInformation`), `WaitForMultipleObjects` (trước `WaitForSingleObject`).
- **Các bước:**
  1. typecheck: nhánh cho 4 tên `std::os::windows::*`. Gợi ý lỗi khi sai kiểu, theo mẫu `std::process::wait` (:6756-6772).
  2. borrowck, IR (Result qua `EnumNew`, như process).
  3. elf.rs: 4 hàm, 3 import. main.rs: gate.
  4. Fixture, dòng `win_fixtures`, test gate trên Linux. SPEC thêm mục `std::os::windows`. V4.12.md.
- **Tham chiếu:** `FE:src/elf.rs:7443-7452` (`select` hiện là vòng poll 1 ms), `:6157-6165` (mẫu `CreateThread` trên Windows).
- **Test:**
  - Fixture `FE:tests/win_wait_any.fer`:
    1. `ev = event_create()`. `wait_any(&[ev], 50)`, in `timeout {}`.
    2. `event_set(ev)`. `wait_any(&[ev], 1000)`, in `set {}`.
    3. Spawn chính nó với `--exit` (con thoát 3 ngay). `wait_any(&[ev, h], 5000)`, in `child {}`. Event đã auto-reset ở bước 2, nên chỉ có process báo, và kết quả là 1. Sau đó `wait(h)`.
    4. `wait_any(&empty, 0)` với `empty` rỗng, in `empty {}`.
  - Output kỳ vọng:
    ```
    timeout -1
    set 0
    child 1
    empty -2
    ```
- **Xong khi:** dòng `win_fixtures` pass, test gate trên Linux pass.
- **Rủi ro:** `WaitForMultipleObjects` nhận DWORD; `len` 64 bit phải cắt về 32 bit, và đã chặn `len > 64` trước đó. Ít rủi ro.

#### F.3b `select` nhiều kênh: không làm
- **Phụ thuộc:** không.
- **Ước lượng:** 0 giờ (chỉ ghi chú SPEC, gộp vào F.7).
- **Đợt FerBrowser cần:** Đợt 3, 4 (luồng nhận việc từ nhiều nguồn).
- **Lách trước khi có:** gộp mọi nguồn vào một kênh. Mỗi nguồn giữ một `tx.clone()` (SPEC:556), và message là `Option<Ev>` với `struct Ev { src: i32, kind: i32, data: String }`. `Option<Struct>` đi qua kênh được (F.5a kiểm điều này). Cần hạn giờ thì dùng `try_recv` cộng `std::thread::sleep(1)`.
- **File:** không có.
- **Thiết kế:**
  - `select` hiện là vòng poll 1 ms (`FE:src/elf.rs:7443-7452`). Làm `select` N kênh theo kiểu đó chỉ nhân bản cùng vòng poll, không nhanh hơn cách gộp kênh. Làm đúng nghĩa (đánh thức bằng futex hay Event) thì phải viết lại phần kênh trên cả 4 target, cộng thêm phần port: quá lớn so với lợi ích.
  - Cách gộp kênh vẫn đúng thứ tự trong từng nguồn và không tốn CPU khi rảnh, vì `recv` chặn.
  - F.7 thêm một câu vào SPEC cạnh :546: "for N sources, clone one `Sender` per source and send a tagged message; `select` stays 2-receiver".
- **Các bước:** không có.
- **Tham chiếu:** SPEC:546, :549, :556.
- **Test:** không có.
- **Xong khi:** câu ghi chú ở SPEC đã có (F.7).
- **Rủi ro:** không có.

#### F.4a `fetch_add` / `fetch_sub` cho `AtomicI32` và `AtomicUsize`
- **Phụ thuộc:** không. Dòng `win_fixtures` thêm khi F.6 xong.
- **Ước lượng:** 4 giờ
- **Đợt FerBrowser cần:** Đợt 3 và 4 (bộ đếm dùng chung giữa các luồng: id request tăng dần, số việc đang chạy, số frame; REWRITE:139).
- **Lách trước khi có:** vòng `load` + `compare_exchange` + `std::thread::yield_now()`, như `FE:tests/atomics_threads.fer:5-16`. Kết quả đúng, chỉ chậm khi nhiều luồng tranh nhau.
- **File:**
  - `FE:src/typecheck.rs` (chèn sau nhánh `compare_exchange` :8619-8663)
  - `FE:src/borrowck.rs` (cạnh :1203-1220)
  - `FE:src/ir.rs` (chèn sau nhánh `compare_exchange` :12839-12873)
  - `FE:src/elf.rs` (danh sách gọi :4280-4283; hàm mới sau `emit_atomic_compare_exchange` :6551-6559)
  - `FE:src/codegen.rs` (sau `ferra_atomic_compare_exchange` :5600-5606)
  - `FE:src/main.rs` (test, cạnh `e2e_atomics_threads` :4908-4929)
  - mới: `FE:tests/atomics_fetch_add.fer`
  - `FE:docs/SPEC.md:543`, :549, :553
- **Thiết kế:**
  - API: `a.fetch_add(v) -> T` và `a.fetch_sub(v) -> T`. Trả giá trị **cũ**, như Rust. `T` là `i32` với `AtomicI32`, `i64` với `AtomicUsize`. `AtomicBool` không có hai hàm này.
  - Không bọc về 32 bit. Số nguyên Ferra là slot 64 bit, phép cộng `i32` không bọc (`FE:docs/design/V4.2.md:114-119`). Hộp atomic cũng là 8 byte (`FE:src/elf.rs:6506-6523`). Vì vậy `AtomicI32` dùng chung lệnh 64 bit với `AtomicUsize`, như `store` và `compare_exchange` đang làm.
    - `ponytail:` `AtomicI32` vượt `i32::MAX` thì ra 2147483648, không ra số âm. Khi nào Ferra bọc `i32` thì đổi bản i32 sang vòng `lock cmpxchg` + `movslq`.
  - Runtime: hai nhãn, dùng chung một đuôi.
    ```
    ferra_atomic_fetch_sub:     ; rdi = hộp, rsi = v
        48 F7 DE                ; neg %rsi, rồi rơi xuống nhãn dưới
    ferra_atomic_fetch_add:
        F0 48 0F C1 37          ; lock xadd %rsi, (%rdi)
        48 89 F0                ; mov %rsi, %rax   (giá trị cũ)
        C3                      ; ret
    ```
    - `sym()` chỉ ghi vị trí hiện tại (`FE:src/elf.rs:479-482`), nên rơi từ nhãn trên xuống nhãn dưới là hợp lệ.
    - `lock xadd` là rào bộ nhớ đầy đủ, giữ đúng "Sequential consistency only" (SPEC:543).
    - Bản text trong codegen.rs viết y hệt: `neg %rsi`, `lock xadd %rsi, (%rdi)`, `mov %rsi, %rax`, `ret`.
  - IR: giống `compare_exchange`. Một `IrInstr::Call { dest: Some(t), name: "ferra_atomic_fetch_add" (hoặc `_sub`), args: vec![bt, vt] }`, trả `IrTy::Int`. Chỉ nhận cặp `(AtomicI32 | AtomicUsize, Int)`.
  - Gate macOS ARM64 đã có sẵn: `ir_uses_v32_x86_only` bắt mọi tên `ferra_atomic_*` (`FE:src/main.rs:886-904`). Không phải sửa gì.
- **Các bước:**
  1. typecheck: nhánh `if name == "fetch_add" || name == "fetch_sub"`. Kiểm tham số theo mẫu `store` (:8565-8618): đúng 1 tham số, kiểu nguyên. Kiểu trả theo mẫu `load` (:8549-8564). Kiểu khác báo "type `{bt}` has no method `fetch_add()`".
  2. borrowck: nhánh cùng tên, trả kiểu như `load` (:1203-1214).
  3. IR. elf.rs: viết `emit_atomic_fetch_add_sub()` (một hàm phát cả hai nhãn), gọi ngay sau `self.emit_atomic_compare_exchange();` (:4283). codegen.rs: thêm 5 dòng text.
  4. Fixture, hai test e2e, một test lỗi. Sửa SPEC:543 (thêm hai hàm, ghi "no 32-bit wrap, like all `i32` arithmetic"), bỏ `fetch_add` khỏi danh sách "Not in" ở :549 và :553.
- **Tham chiếu:** `FE:src/elf.rs:6546-6559` (mẫu `lock cmpxchg` viết bằng byte). `std::sync::atomic::AtomicI32::fetch_add` của Rust trả giá trị cũ.
- **Test:**
  - Fixture `FE:tests/atomics_fetch_add.fer`:
    1. 4 luồng cùng nhận một `AtomicI32` (truyền như `atomics_threads.fer:19-23`). Mỗi luồng gọi `fetch_add(1)` 100000 lần. Join xong in `load()`.
    2. `b = AtomicI32::new(5)`. Lần lượt in `b.fetch_add(3)`, `b.load()`, `b.fetch_sub(2)`, `b.load()`.
    3. `u = AtomicUsize::new(0)`. In `u.fetch_sub(1)`, rồi `u.load()`.
  - Output kỳ vọng:
    ```
    400000
    5
    8
    8
    6
    0
    -1
    ```
  - Test `e2e_atomics_fetch_add` và `e2e_atomics_fetch_add_asm`, chép mẫu `e2e_atomics_threads` / `_asm` (`FE:src/main.rs:4908-4929`). Một dòng trong `win_fixtures` (F.6).
  - `check_fails_with` cho `AtomicBool::new(true).fetch_add(1)`, chờ thông báo "type `AtomicBool` has no method `fetch_add()`".
- **Xong khi:** các test trên pass; `cargo test --bin ferra` trên Linux không có test đỏ.
- **Rủi ro:** thấp. Nếu bản port (F.11) khó làm đoạn rơi xuống, cho `fetch_sub` thành hàm riêng: `neg %rsi` rồi `jmp ferra_atomic_fetch_add`. Vẫn đúng.

#### F.4b `asm!`: thêm `xadd`, `cmpxchg` để làm atomic trên địa chỉ thô
- **Phụ thuộc:** không.
- **Ước lượng:** 4 giờ
- **Đợt FerBrowser cần:** Đợt 3 (bộ đếm frame nằm trong vùng shm mà hai process cùng thấy, REWRITE:104, :139). Đợt 1 chưa cần: một bên ghi, một bên đọc.
- **Lách trước khi có:** sequence number cộng Event (`CreateEventW`, `SetEvent`), đúng như REWRITE:139. Bên ghi là bên duy nhất tăng số, nên không cần lệnh nguyên tử. Ghi 8 byte thẳng hàng bằng `win_poke_u64` (`shell-windows/src/win32.fer:113-118`) vốn đã nguyên tử trên x86-64.
- **File:**
  - `FE:src/elf.rs`: danh sách lệnh nhận `lock` (:15385-15386); bảng dispatch (:15492-15493); hàm mã hóa mới, chép từ nhánh `xchg` (:15595-15640)
  - `FE:src/main.rs` (test e2e; thêm 2 ca vào `v30_asm_whitelist_encoders` :9621-9685)
  - mới: `FE:tests/asm_xadd_cmpxchg.fer`
  - `FE:docs/design/V3.1.md` (§5.5 ở :1136; bảng lệnh :1150-1159, dòng `Data movement` :1151); `FE:docs/SPEC.md:436-438` (câu về whitelist)
- **Thiết kế:**
  - Không thêm API mới vào std. Chỉ mở rộng whitelist của `asm!`. Atomic trên địa chỉ là vài hàm Ferra ngắn do FerBrowser tự viết.
  - Mã hóa (cú pháp Intel, đích là r/m, nguồn là thanh ghi):

    | Lệnh | 8 bit | 16/32/64 bit |
    |---|---|---|
    | `xadd r/m, r` | `0F C0 /r` | `0F C1 /r` |
    | `cmpxchg r/m, r` | `0F B0 /r` | `0F B1 /r` |

    - Đích là bộ nhớ: `self.rm_op(op, w, p66, src_code, dst)` (`FE:src/elf.rs:15219`).
    - Đích là thanh ghi: `self.rr(op, w, p66, src_code, dst_code)` (:15209). Chú ý thứ tự: trường reg là **nguồn**, khác nhánh `xchg` vốn đối xứng.
    - `w = (width == 64)`, `p66 = (width == 16)`, lấy độ rộng từ thanh ghi nguồn. Dạng khác (nguồn là bộ nhớ hay số) báo "instruction 'xadd' needs a register or memory destination and a register source".
  - Thêm `"xadd" | "cmpxchg"` vào danh sách nhận `lock` (:15385-15386).
  - `--emit-asm` chuyển nguyên template cho GNU `as` (SPEC:438-439), mà `as` đã biết hai lệnh này. Không phải sửa codegen.rs.
  - Toán hạng thanh ghi cố định: `cmpxchg` dùng `rax` ngầm. Parser đã nhận `inout("rax") x` (`FE:src/parser.rs:2149-2181`), và IR giữ tên thanh ghi cho `InOut` (`FE:src/ir.rs:7333-7341`). Chưa chạy thử lần nào, fixture sẽ cho biết.
  - Hàm mẫu cho FerBrowser (đặt trong `shell-windows/src/win32.fer`, cạnh `win_peek_u64` :85-90):
    ```
    pub fn win_atomic_add(addr: i64, v: i64) -> i64 {
        let mut x = v;
        unsafe { asm!("lock xadd [{1}], {0}", inout(reg) x, in(reg) addr); }
        return x;   // giá trị cũ
    }
    pub fn win_atomic_cas(addr: i64, old: i64, new: i64) -> i64 {
        let mut a = old;
        unsafe { asm!("lock cmpxchg [{1}], {2}", inout("rax") a, in(reg) addr, in(reg) new); }
        return a;   // == old là thành công
    }
    ```
    Đọc dùng `win_peek_u64` (`read_volatile`, :85-90). Ghi có rào thì dùng `xchg [{1}], {0}`: dạng có bộ nhớ đã có sẵn (:15622-15632).
- **Các bước:**
  1. Viết test nhỏ cho `inout("rax")` trước. Nếu sai, sửa phần gán thanh ghi cho `InOut` có tên theo đường của `In { reg: Some(..) }`. Phần này nằm trong 4 giờ.
  2. Hàm mã hóa, danh sách `lock`, dispatch.
  3. Fixture, test e2e, test lỗi (`xadd 5, rax` phải báo lỗi).
  4. Thêm `xadd`, `cmpxchg` vào dòng `Data movement` của bảng (V3.1.md:1151). Doc này đòi sửa bảng mỗi khi thêm lệnh, và mỗi lệnh có một test mã hóa (:1179-1183).
- **Tham chiếu:** Intel SDM tập 2, mục XADD và CMPXCHG. Mẫu `lock cmpxchg` trong runtime: `FE:src/elf.rs:6551-6559`. Bảng lệnh và quy tắc thêm lệnh: `FE:docs/design/V3.1.md:1145-1159`, :1179-1183.
- **Test:**
  - Fixture `FE:tests/asm_xadd_cmpxchg.fer`. Cấp một `Vec<i64>` có một phần tử 5. Lấy địa chỉ như FerBrowser đang làm: `let bp: *mut i64 = unsafe { &raw mut v[0] }; let addr = bp as i64;` (`shell-windows/src/win32.fer:339-342`).
    1. `win_atomic_add(addr, 3)`, in `old {}`; đọc lại, in `now {}`.
    2. `win_atomic_cas(addr, 8, 9)` (thành công), in `cas {}`; `win_atomic_cas(addr, 8, 10)` (thất bại, trả giá trị hiện tại), in `cas {}`.
    3. 4 luồng nhận `addr` dạng số (con trỏ thô không qua được `spawn`, SPEC:152-154). Mỗi luồng `win_atomic_add(addr, 1)` 100000 lần. Join xong in `threads {}`.
  - Output kỳ vọng:
    ```
    old 5
    now 8
    cas 8
    cas 9
    threads 400009
    ```
  - Thêm 2 ca vào bảng `v30_asm_whitelist_encoders` (`FE:src/main.rs:9626-9647`, chương trình mẫu :9649-9673):
    - `("xadd", "8")`: `x = 5`, `y = 3`, `asm!("xadd {0}, {1}", inout(reg) x, inout(reg) y)`, in `x`.
    - `("cmpxchg", "9")`: `d = 7`, `asm!("cmpxchg {0}, {1}", inout(reg) d, in(reg) 9, in("rax") 7)`, in `d`.
    - `reg` đi cùng `in("rax")` đã chạy ở ca `movzbq` (:9671).
  - Test `e2e_asm_xadd_cmpxchg` và bản `_asm`. Một dòng `win_fixtures`.
- **Xong khi:** các test trên pass, hai test `asm_basic` cũ vẫn pass.
- **Rủi ro:** `inout("rax")` có thể chưa chạy đúng ở emitter (bước 1). Quá 2 giờ cho riêng phần này thì dùng một template tự lưu và khôi phục `rax`: `xchg rax, {0}` / `lock cmpxchg [{1}], {2}` / `xchg rax, {0}`. Cách này chỉ đúng khi `{1}` và `{2}` không phải `rax`. Ghi lại thành giới hạn trong SPEC.

#### F.5a `Option<struct>` qua kênh và qua `spawn`: khóa bằng test, sửa SPEC
- **Phụ thuộc:** không.
- **Ước lượng:** 3 giờ
- **Đợt FerBrowser cần:** Đợt 3 (message dạng struct giữa các luồng, REWRITE:137), Đợt 4 (luồng mạng trả response về luồng chính), Đợt 5 (luồng devtools đẩy packet vào luồng chính).
- **Lách trước khi có:** task này chỉ xác nhận một thứ đã chạy được, nên lách là dùng luôn `Option<Msg>`. Nếu test hỏng thì tuần tự hóa struct vào `String` rồi gửi `Sender<String>`. Đừng dùng `Vec<u8>`: mỗi byte chiếm một slot 8 byte (`FE:src/elf.rs:13515-13523`).
- **File:**
  - mới: `FE:tests/channels_option_struct.fer`
  - `FE:src/main.rs` (test, cạnh `e2e_channels_nested` :5407)
  - `FE:docs/SPEC.md:540`, :555
- **Thiết kế:**
  - Không đổi compiler. Code hiện tại đã cho qua, chỉ chưa ai viết ra:
    - Kênh nhận `T` khi `T` không chứa tham chiếu, là `Send` và chiếm một slot (`channel_payload_error`, `FE:src/typecheck.rs:772-799`). `spawn` kiểm đúng ba điều đó (:7762-7781).
    - `Option`/`Result` là một slot (`ty_is_single_slot`, :740-770, tên ở :762).
    - `Option<S>` là `Send` khi mọi field của `S` là `Send` (`ty_is_send`, :564-646; nhánh `Option`/`Result` ở :613-615).
    - IR nhận payload là struct khi mọi field vừa một slot (`check_enum_payload`, `FE:src/ir.rs:1726-1736`), xếp vào một hộp heap `[tag][field0][field1]...`.
    - Bỏ payload thì drop từng field heap (`emit_drop_payload_if_tag`, `FE:src/ir.rs:3592-3625`).
  - Vì vậy struct trần (`Sender<Msg>`) vẫn bị từ chối (test ở `FE:src/main.rs:6359-6362`). Bọc trong `Option` thì đi được.
  - Giới hạn: field phải vừa một slot. `Int`, `Bool`, `Float`, `String`, `Vec<_>`, `Box<_>`, `Option`/`Result`, enum của người dùng đều được. Field là struct hay tuple lồng nhau thì không (:1728-1731).
- **Các bước:**
  1. Viết fixture, chạy trên Linux. Typecheck từ chối hoặc chạy sai thì **dừng và báo**, không sửa compiler trong task này. Lúc đó chuyển sang cách lách.
  2. Thêm test e2e. Sửa SPEC:540 và :555: thêm câu "an `Option`/`Result` whose payload is a struct with only single-slot, `Send` fields is itself single-slot and may cross a thread or a channel; a bare struct may not".
- **Tham chiếu:** `FE:tests/channels_nested.fer:19` (truyền `Receiver` vào `spawn`), `FE:tests/channels_vec.fer`.
- **Test:**
  - Fixture:
    - `struct Msg { kind: i32, url: String, ids: Vec<i32>, data: Vec<u8> }`.
    - Kênh `(Sender<Option<Msg>>, Receiver<Option<Msg>>)`, sức chứa 16.
    - Luồng `producer(tx)` gửi 1000 lần `Some(Msg { kind: i, url: "u{i}", ids: [i, i+1, i+2], data: [1] })`, rồi gửi `None`.
    - Luồng chính lặp `rx.recv()` (kiểu `Option<Option<Msg>>`). Đếm `n`, cộng `kind` vào `sum`, cộng `ids.len()` vào `ids`, giữ `url` cuối. Gặp `Some(None)` hay `None` thì thoát.
    - Cuối cùng `std::thread::spawn(worker, Some(Msg { url: "w", .. }))`. `worker` in `spawn ok` khi `url == "w"`.
  - Output kỳ vọng:
    ```
    n 1000
    sum 499500
    ids 3000
    last u999
    spawn ok
    ```
  - `e2e_channels_option_struct` và bản `_asm`. Một dòng `win_fixtures` (F.6).
- **Xong khi:** hai test pass, test từ chối `Sender<Point>` (:6359-6362) vẫn pass, SPEC đã sửa.
- **Rủi ro:** đọc code thì thấy đi được, nhưng chưa chạy lần nào. Hỏng thì dừng (bước 1). Không có công cụ đo rò bộ nhớ; chỉ biết chạy hết 1000 message mà không crash.

#### F.5b (tùy chọn) `Vec<S>` cho struct có field đều là scalar hoặc `String`
- **Phụ thuộc:** không.
- **Ước lượng:** 16 giờ. Dừng ở giờ thứ 8 nếu `push` + đọc field + drop chưa qua.
- **Đợt FerBrowser cần:** Đợt 1 (kho `Tab`, REWRITE:419), Đợt 2 (danh sách cửa sổ, frame), Đợt 5 (bảng actor devtools, danh sách tab trong bfcache).
- **Lách trước khi có:** mảng song song (SoA), mỗi field một `Vec`, cùng chỉ số. REWRITE:419 đã tính đường lùi này (`MAX_TABS = 8` như `main.fer:38`). `Vec<Box<Tab>>` **không** phải đường lùi: IR chỉ nhận `Box<i32|bool|fn>` (`FE:src/ir.rs:1784-1804`).
- **File:** `FE:src/ir.rs` (nhận kiểu :1810-1851; drop :3410-3425; đọc field :5434-5446; ghi field :5593-5598; `box_tuple_value` :11456-11471), `FE:src/typecheck.rs` (có từ chối `Vec<S>` không: chưa kiểm), `FE:src/main.rs`, mới `FE:tests/vec_struct.fer`, `FE:docs/SPEC.md`.
- **Thiết kế:**
  - Dùng lại nguyên máy của `Vec<(String, V)>` (v4.11). Mỗi phần tử là một hộp heap `[tag][field0][field1]...`, nên Vec vẫn một slot mỗi phần tử (comment ở :1827-1832).
  - Nhận `IrTy::Struct { fields, .. }` khi mọi field là `Int | Bool | String | Float`, cùng điều kiện với tuple ở :1833-1843.
  - `v.push(s)`: gọi `box_tuple_value(src, &fields)` như tuple.
  - `v[i].name` (đọc) và `v[i].name = x` (ghi): đổi tên field thành chỉ số rồi đi chung đường `v[i].0` (:5440-5446, :5594-5598).
  - Drop: chung `drop_vec_tuple_elems` (:3410-3425).
  - `ponytail:` chỉ có `push`, `len`, `v[i].f`, `v[i].f = x` và drop. `pop`, `remove`, `for`, `&v[i]` truyền vào hàm thì báo "`Vec<{S}>` supports push/len/field access only". Thêm khi FerBrowser cần.
- **Các bước:** (1) nhận kiểu; (2) `push`; (3) đọc/ghi field; (4) drop; (5) báo lỗi cho các thao tác còn lại; (6) test, SPEC.
- **Tham chiếu:** `FE:docs/design/V4.11.md` (mục `entries()`, chưa kiểm dòng).
- **Test:** fixture `struct Tab { id: i32, url: String, title: String, alive: bool }`. Push 3 tab `(0, "a", "ta", true)`, `(1, "b", "tb", true)`, `(2, "c", "tc", false)`. Gán `v[1].title = "b2"`. In mỗi tab một dòng `id url title alive`, rồi in `v.len()`, rồi để Vec drop. Output kỳ vọng: `0 a ta true\n1 b b2 true\n2 c tc false\n3\n`. Có `_asm`, một dòng `win_fixtures`.
- **Xong khi:** test pass, `cargo test --bin ferra` không đỏ.
- **Rủi ro:** nhiều chỗ trong IR tưởng phần tử là tuple. Quá giờ thứ 8 thì dừng, giữ SoA.

#### F.5c (tùy chọn) Socket làm payload của `Option`/`Result`
- **Phụ thuộc:** không.
- **Ước lượng:** 3 giờ
- **Đợt FerBrowser cần:** Đợt 4 (hàm mở kết nối trả `Result<TcpStream, String>`; hàng đợi kết nối rảnh).
- **Lách trước khi có:** kênh làm "pool" `(Sender<TcpStream>, Receiver<TcpStream>)` như `src/net.fer:1036-1038`. Hàm trả mã lỗi rồi ghi stream vào kênh. Comment ở `src/net.fer:1287-1289` nói rõ chỗ vướng.
- **File:** `FE:src/ir.rs:1677-1741` (`check_enum_payload` và doc), `FE:src/main.rs`, mới `FE:tests/net_result_stream.fer`, `FE:docs/design/NET.md`.
- **Thiết kế:**
  - Thêm `IrTy::TcpListener | IrTy::TcpStream | IrTy::UdpSocket` vào nhánh `Ok(())` (:1686-1701). Socket là một slot (`ty_is_single_slot`, `FE:src/typecheck.rs:763`).
  - Drop đã có sẵn:
    - `is_heap_ty` có socket (`FE:src/ir.rs:3272`, :3282);
    - `emit_drop_value` đóng fd bằng `DropKind::NetSocket` (:3450-3459);
    - payload còn sống được drop qua `emit_drop_payload_if_tag` (:3592-3625).
  - `accept()` vốn đã dựng `Result<TcpStream, String>` ở trong IR (:12896). Vậy chỉ có chú thích kiểu do người dùng viết là bị chặn.
- **Các bước:** (1) sửa match và doc; (2) fixture; (3) test.
- **Tham chiếu:** `FE:src/ir.rs:12896` (kiểu trả của `accept`).
- **Test:**
  - Fixture, cổng 18110 (`tests/` mới dùng 18080-18099):
    1. Hàm `open(addr: &str) -> Result<TcpStream, String>` bọc `TcpStream::connect`.
    2. Bind listener, `open` một kết nối, `accept`. Đóng phía client bằng cách ra khỏi scope. Phía server đọc được 0 byte thì in `eof`.
    3. Gọi `open("127.0.0.1:1")`, in `err {}`.
    4. Một `Option<TcpListener>` bằng `None` ra khỏi scope mà không crash. In `none ok`.
  - Output kỳ vọng: `eof\nerr cannot connect\nnone ok\n`. Giữ `net_test_lock`. Một dòng `win_fixtures`.
- **Xong khi:** test pass trên Linux và trong `win_fixtures`.
- **Rủi ro:** thấp. Nếu drop đóng fd hai lần (một lần ở payload, một lần ở biến đã move ra) thì in `eof` vẫn đúng mà fd khác có thể bị đóng nhầm. Test thêm: sau bước 2, mở một kết nối mới và gửi/nhận một dòng.

#### F.6 Test Windows chạy thật: `cargo test` trên Windows chạy thẳng file `.exe`
- **Phụ thuộc:** không. Làm đầu tiên: mọi task có phần Windows cần nó.
- **Ước lượng:** 6 giờ (3 giờ code, 3 giờ dự phòng để sửa các fixture net lộ lỗi khi chạy thật).
- **Đợt FerBrowser cần:** Đợt 4 (socket không chặn, REWRITE:140 "Chạy test thật trên Windows"), Đợt 5 (devtools nghe TCP `127.0.0.1:6000`). Gián tiếp: mọi đợt dùng API mới của Đợt F.
- **Lách trước khi có:** FerBrowser dùng socket **chặn** trên luồng riêng, kèm `set_read_timeout`/`set_write_timeout`. Đường này đã chạy thật trong `src/net.fer:2032-2037`. Socket không chặn chỉ dùng sau khi `win_fixtures` có dòng `net_nonblocking` pass.
- **File:** `FE:src/main.rs` (`wine_available` :6886-6889, `run_under_wine` :6894-6901, `e2e_fs_write` :6543-6550, bảng mới cạnh `net_windows_builds` :6255, `Command::new("wine")` ở :6214, :7103, :10315-10325, assert DLL ở :6171, :6281, :6991), `FE:docs/design/NET.md:411`, :413-423, `FE:docs/VERIFICATION.md:319`.
- **Thiết kế:**
  - Trên Windows, chạy thẳng file `.exe`; trên Linux vẫn đi qua Wine như cũ.
    ```rust
    fn wine_available() -> bool {
        cfg!(windows)
            || Command::new("wine").arg("--version").output().is_ok()
            || Command::new("wine64").arg("--version").output().is_ok()
    }
    fn win_cmd(exe: &Path) -> Command {
        if cfg!(windows) {
            return Command::new(exe);
        }
        let mut c = Command::new("wine");
        c.env("WINEDEBUG", "-all").arg(exe);
        c
    }
    ```
    `run_under_wine` thành `win_cmd(exe).args(args).output().expect("run the .exe")`.
    - 5 test gọi `run_under_wine` không phải sửa: `win_net_under_wine`, `win_fib_under_wine`, `win_hello_under_wine`, `win_threads_under_wine`, `win_channels_under_wine`.
    - `win_time_io_under_wine` (:6214) và `win_wc_under_wine` (:7103) gọi thẳng `Command::new("wine")`. Thay đoạn `Command::new("wine").env("WINEDEBUG", "-all")` … `.arg(&exe)` bằng `win_cmd(&exe)`, giữ `.current_dir(...)` và đối số sau `exe`. Không đổi thì trên Windows `wine_available()` trả true, rồi lệnh `wine` không chạy được và test hỏng.
    - `e2e_proj_t8_windows` (:10299) tự dò wine (:10315-10319) và chạy `Command::new("wine").arg(&exe)` (:10325). Đổi thành `if !wine_available() { ... }` và `win_cmd(&exe).output()`.
    - `ponytail:` giữ tên `wine_available` / `run_under_wine` để đỡ phải sửa test. Đổi tên khi dọn file test.
  - Bảng fixture và một test lặp qua bảng:
    ```rust
    // (fixture, args, các stdout chấp nhận). "{dir}" trong args
    // là thư mục tạm của fixture (build_windows_fixture trả về).
    const WIN_FIXTURES: &[(&str, &[&str], &[&str])] = &[
        ("tests/net_tcp_bind_fail.fer", &[], &["cannot bind address\n"]),
        ("tests/net_tcp_connect_refused.fer", &[], &["cannot connect\n"]),
        ("tests/net_udp_echo.fer", &[], &["hello\n127.0.0.1:18083\n", "udp send blocked\n"]),
        ("tests/net_ipv6_echo.fer", &[], &["ping6\n"]),
        ("tests/net_shutdown.fer", &[], &["eof\ndone\ninvalid shutdown\n"]),
        ("tests/net_try_clone.fer", &[], &["listener cloned\nhello\nworld\n"]),
        ("tests/net_timeouts.fer", &[], &["timed out\ninvalid timeout\nwrite timeout ok\nlate\n"]),
        ("tests/net_nonblocking.fer", &[], &["accept would block\nwould block\nnb\n"]),
        ("tests/net_local_addr.fer", &[], &["127.0.0.1:18096\n[::1]:18097\n127.0.0.1:18098\nstream ok\nport0 ok\n"]),
    ];
    ```
    - Kỳ vọng chép từ test Linux của từng fixture (`FE:src/main.rs:5616`, :5627, :5641-5646, :5789, :5814, :5825, :5836, :5848, :5858-5863). `net_tcp_echo` đã có `win_net_under_wine` (:6310-6328), không chép lại.
    - `#[test] fn win_fixtures()`: giữ `net_test_lock()` (:5581-5584) suốt vòng lặp. Mỗi dòng: `build_windows_fixture` (:6864-6882), thay `{dir}`, chạy có timeout 30 giây, so stdout với danh sách chấp nhận và exit code 0. Gom mọi dòng hỏng rồi mới `panic!` một lần, để một lần chạy thấy hết.
    - Timeout: `spawn()` với stdout/stderr `piped`, vòng `try_wait()` mỗi 20 ms, quá 30 giây thì `kill()` và ghi dòng đó là hỏng. Sau đó `wait_with_output()`.
    - `ponytail:` fixture in quá 64 KiB sẽ đầy pipe, chạy tới timeout. Các fixture hiện in vài dòng. Nâng cấp: đọc pipe trên một luồng riêng.
  - Các task sau thêm dòng vào bảng: F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.5a, F.5b, F.5c, F.8. F.10 có test riêng vì phải đặt biến môi trường.
  - Trên Windows chỉ chạy các test tên có `win_`. Test e2e khác build ELF Linux (target mặc định `LinuxX86_64`, `FE:src/main.rs:370-373`) nên không chạy được ở đó. `ponytail:` muốn chạy cả bộ thì dùng máy Linux.
- **Các bước:**
  1. Trên Windows: `cargo test --bin ferra --no-run`. Sửa lỗi biên dịch bằng `#[cfg(unix)]`. Chỗ đã biết: `e2e_fs_write` dùng `std::os::unix::fs::PermissionsExt` (:6550) mà không có cfg. Các chỗ khác (:1132-1135, :1265-1268, :2199-2201) đã có `#[cfg(unix)]`. Cùng lúc sửa 3 assert danh sách DLL: :6171 (`time_io_windows_builds_append_windows_builds`), :6281 (`net_windows_builds`), :6991 (`win_pe_headers_parse`). Đổi `["kernel32.dll", "shell32.dll", "ws2_32.dll"]` thành `["bcryptprimitives.dll", "kernel32.dll", "shell32.dll", "ws2_32.dll"]`. Lý do: 732d0ec thêm `("bcryptprimitives.dll", "ProcessPrng")` vào đầu `WIN_IMPORTS` (`FE:src/elf.rs:216`), và `build_idata` (:1656-1663) phát mọi DLL theo đúng thứ tự bảng. Đọc code thấy 3 test này hỏng cả trên Linux; chưa chạy.
  2. Sửa `wine_available` / `run_under_wine`. Đổi `win_time_io_under_wine`, `win_wc_under_wine`, `e2e_proj_t8_windows` sang `win_cmd`. Chạy 7 test `*_under_wine` và `e2e_proj_t8_windows`. Hỏng thì sửa ngay nếu dưới 1 giờ mỗi lỗi.
  3. Bảng `WIN_FIXTURES` và `win_fixtures`. Chạy, sửa trong 3 giờ dự phòng.
  4. Sửa doc theo kết quả thật:
     - NET.md:413-423: thay đoạn "no Windows net binary has been executed yet" bằng: fixture nào đã chạy, trên Windows bản nào, ở commit nào.
     - NET.md:411: luồng trên Windows có stack reserve 64 MiB, không phải 1 MiB. `CreateThread(NULL, 0, ...)` (`FE:src/elf.rs:6157`) lấy reserve của PE (`FE:src/elf.rs:1898-1903`; test `FE:src/main.rs:7062`).
     - VERIFICATION.md:319 (B6): phần "Windows execution" đóng cho bộ test. `install.ps1` và VS Code vẫn mở.
- **Tham chiếu:** `FE:src/main.rs:6206` (`win_time_io_under_wine`), :7068-7134 (các test `*_under_wine` khác), :6986 (`win_pe_headers_parse`).
- **Test:** chính task này là test. Lệnh, trên Windows:
  ```
  cargo test --bin ferra win_ -- --nocapture --test-threads=1
  cargo test --bin ferra e2e_proj_t8_windows -- --nocapture
  ```
  `--test-threads=1` vì `win_net_under_wine` không giữ `net_test_lock` và có thể tranh cổng với `win_fixtures`.
- **Xong khi:** hai lệnh trên pass hết. Output không có dòng `skipping`, kể cả `skipping wine run` của `e2e_proj_t8_windows`. Doc đã sửa.
- **Rủi ro:**
  - Defender quét hoặc cách ly file `.exe` mới build trong `%TEMP%`. Dấu hiệu: `Access is denied (os error 5)`, hoặc file biến mất. Cách xử lý: chạy lại. Nếu vẫn bị, báo người dùng để họ tự quyết thêm exclusion. Không tự đổi cấu hình máy.
  - Firewall: fixture chỉ bind `127.0.0.1` / `[::1]`, thường không bật hộp thoại. Nếu bật thì dòng đó chạy tới timeout.
  - Hành vi Winsock khác Linux (NET.md:397-411). Lỗi nào quá 1 giờ thì để lại: bỏ dòng đó khỏi bảng, ghi vào NET.md mục giới hạn, báo người giao.
  - Quá 6 giờ thì dừng, ghi các dòng còn hỏng vào NET.md và báo. FerBrowser vẫn lách bằng socket chặn.

#### F.7 Sửa doc và nâng bản 4.12.0
- **Phụ thuộc:** F.6 và các task lõi có API mới: F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.5a, F.8, F.10. Bước bootstrap cuối của F.11 làm sau task này.
- **Ước lượng:** 3 giờ
- **Đợt FerBrowser cần:** không đợt nào cần trực tiếp. SPEC đúng thì người viết FerBrowser khỏi phải đọc code compiler.
- **Lách trước khi có:** đọc code thay cho SPEC. Ví dụ `ferra test` có chạy trên Windows không thì xem `FE:src/main.rs:2403-2404` và `host_target` (:437-443).
- **File:** `FE:docs/SPEC.md` (:1, :2, :546, :794-797), `FE:src/main.rs:202`, `FE:docs/design/WINDOWS-MACOS.md:1307`, :1323-1325, :1336, :1353-1354, :1404-1407, :2610-2614, `FE:Cargo.toml:3`, `FE:Cargo.lock:7`, `FE:docs/design/V4.12.md`.
- **Thiết kế:** chỉ sửa chữ, không đổi hành vi. Các câu sai đã biết:
  - `ferra test` "Linux x86-64 only" (SPEC:794-797, usage ở `FE:src/main.rs:202`). Thực tế lệnh này đòi target trùng host (main.rs:2403-2404), và host là Windows khi compiler chạy trên Windows (:437-443). Sửa thành "runs on the host target (Linux x86-64 or Windows x86-64)".
  - Stack luồng Windows "1 MiB" (WINDOWS-MACOS.md:1336, :1404-1407, :2610-2614). Thực tế reserve là 64 MiB, commit 64 KiB (`FE:src/elf.rs:1898-1903`, test `FE:src/main.rs:7062-7063`). NET.md:411 đã sửa ở F.6.
  - Danh sách DLL import thiếu `bcryptprimitives.dll` (`ProcessPrng`, `FE:src/elf.rs:216`, thêm ở 732d0ec): WINDOWS-MACOS.md:1307 ("`kernel32.dll` + `shell32.dll` only"), :1323-1325, :1353-1354. Thêm vào cả ba chỗ; :1307 còn thiếu cả `ws2_32.dll`.
  - SPEC:546: thêm ghi chú của F.3b ("for N sources, clone one `Sender` per source and send a tagged message; `select` stays 2-receiver").
  - Phần atomics (:543, :549, :553) đã sửa ở F.4a. Phần process (:522) ở F.1a. Không làm lại.
- **Các bước:**
  1. Sửa các câu trên.
  2. SPEC:1 đổi `v4.11.0` thành `v4.12.0`. Chèn dòng `> v4.12.0 (<ngày>, not yet released): ...` trước dòng :2 hiện tại, liệt kê API mới của Đợt F, mỗi API một cụm ngắn.
  3. `FE:docs/design/V4.12.md`: các task trước đã ghi từng mục. Task này thêm mục lục, kiểm mỗi mục có tên test đi kèm.
  4. `Cargo.toml:3` lên `4.12.0`, rồi build để `Cargo.lock:7` tự đổi. `ferra-src-clean/driver.fer:147`, :151, :470 cũng có `4.11.0`; phần đó đổi ở F.11 cùng lúc bootstrap.
  5. Kiểm bằng grep (lệnh ở mục Test).
- **Tham chiếu:** `FE:docs/releases/RELEASE-v4.11.0.md` (mẫu mô tả thay đổi). Không viết file RELEASE mới: phát hành là bước thủ công của người giữ repo.
- **Test:**
  ```
  grep -n "Linux x86-64 only" docs/SPEC.md src/main.rs
  grep -n "1 MiB" docs/design/WINDOWS-MACOS.md docs/design/NET.md | grep -v -e "±1 MiB" -e "1,048,576" -e "request limits"
  grep -rn "4\.11\.0" Cargo.toml Cargo.lock docs/SPEC.md
  grep -c "bcryptprimitives" docs/design/WINDOWS-MACOS.md
  ```
  - Dòng 1: không còn câu nói về `ferra test`. Còn SPEC:39 (lịch sử v1) và SPEC:832 (`spawn` Linux) là đúng; câu ở :522 do F.1a sửa.
  - Dòng 2: rỗng. Ở 1407b25 lệnh này ra 5 dòng: WINDOWS-MACOS.md:1336, :1405, :2610, :2612 và NET.md:411. Các dòng `±1 MiB` (ARM64) và giới hạn request 1 MiB của NET.md là đúng, nên đã lọc bằng `grep -v`.
  - Dòng 3: chỉ còn dòng lịch sử `> v4.11.0` trong SPEC.
  - Dòng 4: ≥ 3 (ở 1407b25 ra 0).
  - `cargo test --bin ferra` vẫn pass.
- **Xong khi:** bốn lệnh grep ra đúng như trên, SPEC có dòng `> v4.12.0`.
- **Rủi ro:** thấp. Lỡ sửa câu đang đúng thì lần review sau sẽ thấy.

#### F.8 `std::fs::remove_file` / `remove_dir` chạy trên Windows, thêm `std::fs::rename`
- **Phụ thuộc:** F.6 (cần chạy test trên Windows).
- **Ước lượng:** 4 giờ
- **Đợt FerBrowser cần:** Đợt 4. (1) Lưu profile an toàn: ghi `cookies.txt.tmp` rồi `rename` đè lên. Hiện `net_client_save_profile` ghi thẳng (`src/net.fer:3361-3384`), tắt máy giữa chừng là mất file. (2) Nén file log của storage khi mở (REWRITE:274) cần thay file. (3) Xóa cache, xóa profile.
- **Lách trước khi có:**
  - Xóa file: gọi `DeleteFileW` qua `win_call` trong `shell-windows/src/win32.fer`.
  - Thay file: ghi ra tên mới theo số thế hệ (`cookies.1.txt`, `cookies.2.txt`), đọc file có số lớn nhất còn đọc được. File cũ để lại, dọn sau khi có `remove_file`.
- **File:**
  - `FE:src/elf.rs`: `emit_remove_file` (doc :14360-14366, fn :14367-14421; nhánh Windows/macOS :14369-14377); `emit_remove_dir` (:14423-14440 trở đi); danh sách gọi :4250-4251; chuỗi lỗi :1139-1153; `WIN_IMPORTS` :214-264
  - `FE:src/codegen.rs`: chuỗi lỗi :183-195, helper text :4556-4561, test :8768-8798
  - `FE:src/arm64_emit.rs`: chuỗi lỗi :779-782, danh sách gọi :1828, `emit_remove_file` :3780-3783
  - `FE:src/typecheck.rs:7448-7474`, `FE:src/borrowck.rs:883-893` và :2268-2271, `FE:src/ir.rs:15805-15830`
  - mới: `FE:tests/fs_rename.fer`
  - `FE:src/main.rs` (test cạnh `fs_remove_once` :6501-6531)
  - `FE:docs/SPEC.md` (mục fs)
- **Thiết kế:**
  - Windows `remove_file` / `remove_dir`: dùng lại khung của nhánh Linux.
    ```
    push rbp; mov rsp, rbp; sub $16, rsp
    call ferra_path_to_cstr          ; như Linux (:14381-14382)
    mov rax, -8(rbp)
    mov -8(rbp), rcx                 ; nạp TRƯỚC win_prologue (RULE :745-749)
    win_prologue(0); win_call("DeleteFileA")      ; remove_dir: "RemoveDirectoryA"
    test eax, eax; jne frm_done
    win_prologue(0); win_call("GetLastError")
    cmp $2, eax; je frm_notfound     ; ERROR_FILE_NOT_FOUND
    cmp $3, eax; je frm_notfound     ; ERROR_PATH_NOT_FOUND
    jmp frm_err
    ```
    - Ba đuôi `frm_done`, `frm_notfound`, `frm_err` (:14393-14420) dùng chung với Linux, vì khung stack giống nhau. `remove_dir` cũng làm vậy với đuôi của nó.
    - Chỉ macOS còn đi nhánh trả Err ở :14369.
    - Thư mục không rỗng cho `ERROR_DIR_NOT_EMPTY` (145), xóa file mà trỏ vào thư mục cho `ERROR_ACCESS_DENIED` (5). Cả hai rơi vào `frm_err`. Vì vậy `tests/fs_remove.fer` cho ra đúng chuỗi như Linux (kỳ vọng ở `FE:src/main.rs:6522-6525`).
    - `ponytail:` dùng bản `A` như `CreateFileA` (`FE:src/elf.rs:219`): đường dẫn không phải ASCII sẽ sai. Khi có `ferra_win_utf16` (F.1a) thì đổi cả nhóm fs sang bản `W` một lượt.
  - `std::fs::rename(from: &str, to: &str) -> Result<(), String>`:
    - Đích đã có thì bị đè (như Rust).
    - Linux: `SYS_rename` = 82. `-2` (ENOENT) là `Err("file not found")`, lỗi khác là `Err("cannot rename file")`.
    - Windows: `MoveFileExA(from, to, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH = 9)`. Lỗi 2/3 là "file not found", còn lại là "cannot rename file".
    - macOS x86-64 và ARM64: trả `Err("cannot rename file")`, như `remove_file` hiện nay (ARM64 dùng `emit_err_only`, `FE:src/arm64_emit.rs:3780-3783`).
    - Khung stack: -8 cstr của `from`, -16 cstr của `to`, -24 giữ `to` gốc (rsi bị `ferra_path_to_cstr` ghi đè). Mọi đuôi free cả hai buffer.
    - Chuỗi mới `.Lferra_rename_err` = `cannot rename file`, thêm ở cả ba nơi: elf.rs :1139-1153, codegen.rs :183-195 (kèm `.quad 18`), arm64_emit.rs :779-782.
  - Import mới, xếp đúng alphabet:
    - `DeleteFileA`: sau `CreateThread`.
    - `MoveFileExA`: sau `LocalFree`, trước `MultiByteToWideChar` (F.1a thêm).
    - `RemoveDirectoryA`: sau `ReleaseSRWLockExclusive`.
- **Các bước:**
  1. `remove_file` / `remove_dir` trên Windows. Thêm dòng `("tests/fs_remove.fer", &["{dir}"], &[<kỳ vọng ở main.rs:6524>])` vào `WIN_FIXTURES`.
  2. `rename`: typecheck (chép nhánh :7453, hai tham số `&str`), borrowck (thêm tên vào bảng :883-893 và danh sách :2268-2271), IR (chép :15805-15830, helper `ferra_rename`, hai đối số), runtime ba backend, chuỗi lỗi.
  3. Fixture, test, SPEC.
- **Tham chiếu:** Win32 `DeleteFileA`, `RemoveDirectoryA`, `MoveFileExA`. Rust `std::fs::rename` trên Windows dùng `MoveFileExW` với `MOVEFILE_REPLACE_EXISTING`.
- **Test:**
  - `FE:tests/fs_rename.fer`, nhận thư mục ở `args[1]` như `fs_remove.fer:4-6`:
    1. Ghi `a.txt` = "one", rename sang `b.txt`, in `rename ok`, đọc `b.txt` in `one`.
    2. Rename `nope.txt` sang `x.txt`, in `rename missing err: {e}`.
    3. Ghi `c.txt` = "two", rename đè lên `b.txt`, đọc `b.txt`, in `replace {}`.
  - Output kỳ vọng:
    ```
    rename ok
    one
    rename missing err: file not found
    replace two
    ```
  - `e2e_fs_rename`, `e2e_fs_rename_asm` (theo mẫu `fs_remove_once`). Dòng `WIN_FIXTURES` cho `fs_remove` và `fs_rename`. Sửa test codegen :8768-8798 nếu nó đếm số helper.
- **Xong khi:** test Linux, test `--emit-asm` và hai dòng `win_fixtures` đều pass.
- **Rủi ro:** `MoveFileExA` không đè được file đang mở ở process khác (Windows khóa file). FerBrowser chỉ rename file của chính nó, sau khi đã đóng. Ghi giới hạn này vào SPEC.

#### F.9 (tùy chọn) Bỏ `shell32.dll` khỏi bảng import
- **Phụ thuộc:** F.6 (cần chạy exe thật để ghi golden).
- **Ước lượng:** 6 giờ (đo 0.5, golden test 1, bộ tách 3.5, assert và doc 1). Nếu bước 0 cho thấy không đáng thì task dừng ở 0.5 giờ.
- **Đợt FerBrowser cần:** không đợt nào bắt buộc. Có ích cho Đợt 1 và Đợt 5 nếu đo thấy nạp `shell32.dll` làm renderer khởi động chậm (mỗi tab, mỗi site một process). Lý do phụ: muốn chặn win32k cho renderer (ponytail của 5.17b) thì renderer không được nạp `user32.dll`. `shell32.dll` có kéo `user32.dll` theo hay không: chưa kiểm.
- **Lách trước khi có:** giữ renderer spare (REWRITE:87, :112). Spare được spawn sẵn, nên thời gian nạp DLL không nằm trên đường mở tab.
- **File:**
  - `FE:src/elf.rs`: `WIN_IMPORTS` :243 (`("shell32.dll", "CommandLineToArgvW")`); `emit_init_args` :5684-5792 (gọi `CommandLineToArgvW` ở :5695-5698, `LocalFree` ở :5787-5790); khối phát hàm Windows/macOS :4387-4396
  - `FE:src/main.rs`: assert DLL :6171, :6281, :6991; danh sách hàm của `win_pe_headers_parse` :6992-7017 (`"CommandLineToArgvW"` ở :7016)
  - mới: `FE:tests/win_args.fer`
  - `FE:docs/design/WINDOWS-MACOS.md`: :1307, :1323-1325, :1343, :1353-1354
- **Thiết kế:**
  - Bước 0 là đo. Chỉ làm tiếp khi chênh lệch đáng kể.
    - `a.exe`: `cargo run -q -- build examples/hello.fer --target windows-x86_64 --output a.exe`. `hello.fer` không đọc args.
    - `b.exe`: bản sửa tạm, không commit. Xóa dòng :243. Ở :5686 đổi `if self.is_macos()` thành `if self.is_macos() || self.is_windows()`, để `ferra_init_args` trả về ngay và không gọi `CommandLineToArgvW`. Build lại ra `b.exe`.
    - Đo trong PowerShell: `(Measure-Command { 1..100 | % { & .\a.exe | Out-Null } }).TotalMilliseconds / 100`, rồi tới `b.exe`. Xen kẽ 3 lượt mỗi bản, lấy trung vị.
    - Chênh dưới 3 ms mỗi lần chạy thì dừng: `git checkout -- src/elf.rs`, ghi hai số đo vào hàng argv của WINDOWS-MACOS.md (:1343). Task xong.
  - Nếu đáng làm: viết `ferra_win_split_cmdline(cmd in %rdi, pargc in %rsi) -> %rax`, cùng hợp đồng với `CommandLineToArgvW`: trả mảng `LPWSTR*` kết thúc bằng NULL, ghi số tham số vào `*pargc`.
    - Ghi `*pargc` đủ 8 byte, vì `emit_init_args` đọc argc 8 byte (:5703, :5715).
    - Đếm n = số code unit UTF-16 của `cmd`. Cấp một khối `ferra_alloc((n + 2) * 8 + (n + 1) * 4)`. Phần đầu là mảng con trỏ (tối đa n + 1 tham số, cộng NULL). Phần sau chứa các chuỗi đã tách, mỗi chuỗi có NUL. Kích thước đủ vì mỗi ký tự ra và mỗi NUL ứng với một code unit vào khác nhau; phần chuỗi cấp gấp đôi cho khỏi phải chứng minh lại.
    - Quy tắc tách, giống Rust std `parse_lp_cmd_line`:
      1. argv[0]: dấu `"` chỉ bật/tắt trạng thái ngoặc, không có escape. Gặp space/tab ngoài ngoặc thì dừng.
      2. Bỏ qua các space/tab.
      3. Các tham số sau, mỗi tham số bắt đầu ở ký tự đầu không phải space/tab:
         - space/tab ngoài ngoặc: kết thúc tham số, rồi bỏ qua các space/tab liền sau.
         - k dấu `\` rồi tới `"`: ghi k/2 dấu `\`. k chẵn thì `"` đổi trạng thái ngoặc. k lẻ thì ghi `"`.
         - k dấu `\` không có `"` theo sau: ghi đủ k dấu.
         - Trong ngoặc, gặp `""`: ghi một `"`, vẫn ở trong ngoặc.
         - Ký tự khác: ghi nguyên.
      4. Ca nào golden của `CommandLineToArgvW` khác quy tắc trên (thường là `""` trong ngoặc) thì làm theo golden, để chương trình cũ không đổi hành vi.
      5. Chuỗi rỗng: argc = 0. `ponytail:` `CommandLineToArgvW` trả tên exe cho chuỗi rỗng. Ở đây `args()` rỗng. Nâng cấp: gọi `GetModuleFileNameW`.
  - Sửa `emit_init_args`:
    - :5695-5698 thành `mov %rax,%rdi; lea -8(%rbp),%rsi; call ferra_win_split_cmdline`. Kiểm OOM ở :5699-5700 giữ nguyên.
    - :5787-5790 (`LocalFree`) thành `mov -16(%rbp),%rdi; call ferra_free` (`emit_free` ở :5326).
    - Phát `ferra_win_split_cmdline` trong khối :4393-4396, có `if self.is_windows()`. Hàm này không gọi import nào, nhưng đặt cạnh `emit_init_args` cho dễ tìm.
    - Xóa :243. Import `LocalFree` giữ lại: vô hại, và `win_pe_headers_parse` vẫn đòi nó (:7003).
- **Các bước:**
  1. Bước 0 (đo). Không đáng thì dừng.
  2. Viết `tests/win_args.fer` và `win_args_split`, chạy với bản cũ, chép output vào bảng kỳ vọng (golden).
  3. Viết `ferra_win_split_cmdline`, sửa `emit_init_args`, xóa :243.
  4. Assert DLL :6171, :6281, :6991 thành `["bcryptprimitives.dll", "kernel32.dll", "ws2_32.dll"]` (F.6 đã thêm `bcryptprimitives.dll`). Ở `win_pe_headers_parse`: bỏ `"CommandLineToArgvW"` (:7016), thêm `assert!(!fns.iter().any(|f| f == "CommandLineToArgvW"))`.
  5. Doc WINDOWS-MACOS.md: :1307 và :1323-1325, :1353-1354 bỏ `shell32.dll`; :1343 đổi `CommandLineToArgvW` thành `ferra_win_split_cmdline`, ghi số đo.
- **Tham chiếu:** Rust std `parse_lp_cmd_line` (đường dẫn file trong std: chưa kiểm). Tài liệu Microsoft về `CommandLineToArgvW` và cách tách tham số dòng lệnh của C runtime.
- **Test:**
  - `FE:tests/win_args.fer`:
    ```
    // F.9: in mỗi tham số từ vị trí 1, mỗi dòng một [arg].
    fn main() {
        let args = std::env::args();
        let mut i = 1;
        while i < args.len() {
            println!("[{}]", args[i]);
            i = i + 1;
        }
    }
    ```
  - `#[cfg(windows)] #[test] fn win_args_split()`: build fixture bằng `build_windows_fixture`, chạy bằng `Command::new(&exe)` với `std::os::windows::process::CommandExt::raw_arg(raw)` để đưa dòng lệnh thô. Bảng `(raw, stdout)`. Kỳ vọng dưới đây theo quy tắc ở Thiết kế; golden ở bước 2 là chuẩn cuối:

    | raw | stdout |
    |---|---|
    | `a b` | `[a]` `[b]` |
    | `a`, tab, 2 space, `b` | `[a]` `[b]` |
    | `"a b" c` | `[a b]` `[c]` |
    | `a\\b` | `[a\\b]` |
    | `a\"b` | `[a"b]` |
    | `a\\\"b` | `[a\"b]` |
    | `"a\\" b` | `[a\]` `[b]` |
    | `""` | `[]` |
    | `a""b` | `[ab]` |
    | `"a""b"` | `[a"b]` (golden quyết định) |
    | `chào "x y"` | `[chào]` `[x y]` |
    | (rỗng) | (không dòng nào) |

  - Thêm một lần chạy `cmd /c prog.exe a b` với `.current_dir(&dir)`, để argv[0] không có ngoặc (`build_windows_fixture` đặt tên exe là `prog.exe`, `FE:src/main.rs:6874`). Kỳ vọng `[a]` `[b]`. (Theo mã `make_command_line` của Rust std, `Command` luôn đặt argv[0] trong ngoặc, nên các ca trên không thử được nhánh này; chưa kiểm ở bản Rust đang dùng.)
- **Xong khi:** đã đo và ghi số vào doc. Nếu làm tiếp: `win_args_split` pass với kỳ vọng đã ghi từ bản cũ; `win_pe_headers_parse` pass và bảng import không còn `shell32.dll`; `win_fixtures` và 7 test `*_under_wine` pass.
- **Rủi ro:** lỗi trong bộ tách làm hỏng argv của mọi exe, gồm cả FerBrowser (`shell-windows/src/main.fer:3223`, :4777). Golden test chặn phần lớn. Đường lùi: revert một commit. Số đo không rõ ràng thì không làm.

#### F.10 `std::env::var(key: &str) -> Result<String, String>`
- **Phụ thuộc:** F.6. Dùng helper `ferra_win_utf16` của F.1a. Nếu làm F.10 trước F.1a thì viết helper đó ở đây, đúng đặc tả trong phần Thiết kế của F.1a; giờ vẫn tính vào F.1a. Làm F.10 trước có lợi: test được cả hai helper UTF-16 trong một task nhỏ, đúng cách giảm rủi ro F.1a đã ghi.
- **Ước lượng:** 6 giờ (typecheck/borrowck/IR/hover 1, runtime Linux và bản text 1.5, Windows và tách helper 2, test 1, SPEC 0.5).
- **Đợt FerBrowser cần:** Đợt 4 (dịch vụ mạng đọc proxy và profile). Đây cũng là lỗi đang có: trên Windows, `net_env` đọc `/proc/self/environ` nên luôn ra "" (`src/net.fer:1154-1175`). Vì vậy `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` (:1045-1047), `FERBROWSER_NO_H2` (:1062), `FERBROWSER_PROFILE` (:1080) và `FB_NETTRACE` (:1292) không có tác dụng.
- **Lách trước khi có:**
  - Ở shell, ngay sau `shell-windows/src/main.fer:1880-1882` (tạo `client`, gán `ca_pem`, `jar`), đọc biến bằng `win32::win_env_w(&sh.api, ...)` (`shell-windows/src/win32.fer:1553-1567`, đang dùng cho `LOCALAPPDATA` ở `shell-windows/src/main.fer:1720`):
    - `client.proxy_http`, `proxy_https`, `no_proxy`: đọc tên chữ thường trước, rỗng thì đọc chữ hoa, như `net_env_first` (`src/net.fer:1177-1183`).
    - `FERBROWSER_NO_H2` khác rỗng thì `client.h2_enabled = 0`.
    - `FERBROWSER_PROFILE` khác rỗng thì `ferbrowser::net::net_client_load_profile(&mut client, &p)` (`src/net.fer:3337`).
  - Giới hạn: client tạo ở chỗ khác (`src/loader.fer:809`, `src/net.fer:2787`, `src/webhost.fer:5890`, :5924) vẫn không có proxy. `win_env_w` trả "" khi giá trị dài từ 1000 ký tự.
  - Có F.10 rồi: thân `net_env` thành `match std::env::var(name) { Ok(v) => v, Err(_) => String::from(""), }`, xóa đoạn lách ở shell, sửa comment `src/net.fer:30-36` và :1154-1155. Giữ `net_is_linux` (:47-54): hàm này dò `/proc/self/environ` để chọn UA, không đọc biến; chỉ bỏ cụm "same probe as net_env" ở comment :47-48.
- **File:**
  - `FE:src/typecheck.rs`: nhánh mới cạnh `std::fs::read_to_string` (:7109-7132); cổng freestanding cạnh `std::env::args` (:6536-6539)
  - `FE:src/borrowck.rs`: :824-828, :2256-2257, :4028-4029
  - `FE:src/ir.rs`: lowering cạnh :16039-16071; bảng kiểu trả về :17099-17102
  - `FE:src/analysis.rs`: hover cạnh :2537-2539
  - `FE:src/elf.rs`: chuỗi lỗi :1139-1153; danh sách gọi (sau `emit_current_dir`, :4247); hàm mới cạnh `emit_current_dir` (:14307-14357); `emit_init_args` :5684-5792; khối Windows/macOS :4393-4396; `WIN_IMPORTS` (:217-241)
  - `FE:src/codegen.rs`: chuỗi lỗi :183-195; bản text cạnh `ferra_current_dir` (:4517-4554, trong `if !freestanding {` ở :4516); test :8768-8798
  - `FE:src/arm64_emit.rs`: chuỗi lỗi :779-782; danh sách gọi :1827; hàm cạnh :3775-3778
  - mới: `FE:tests/env_var.fer`
  - `FE:src/main.rs`: `run_built_args` :4356-4370; test mới cạnh `fs_remove_once` (:6501-6531)
  - `FE:docs/SPEC.md`: :511, :741, :878, :896, :927
- **Thiết kế:**
  - API giống Rust: `std::env::var(key: &str) -> Result<String, String>`. Không có biến thì `Err("environment variable not found")` (cùng chữ với `VarError::NotPresent` của Rust). Tên rỗng, tên có `=` hoặc NUL cũng trả Err này, trên mọi OS.
  - `ponytail:` không kiểm UTF-8 của giá trị (Rust trả `NotUnicode`). Nâng cấp khi có chỗ cần.
  - Chuỗi mới `.Lferra_envvar_err` = `environment variable not found` (30 byte), thêm vào ba bảng: elf.rs :1139-1153, codegen.rs :183-195 (kèm `.quad 30`), arm64_emit.rs :779-782.
  - Linux, `ferra_env_var(key in %rdi) -> %rax`. elf.rs phát đúng các lệnh này; codegen.rs in nguyên văn:
    ```
    ferra_env_var:                     # key: &str, độ dài ở -8(%rdi)
        push %rbp
        mov %rsp, %rbp
        mov -8(%rdi), %r10             # len
        test %r10, %r10
        jz .Lfev_absent                # tên rỗng
        xor %ecx, %ecx
    .Lfev_chk:                         # tên có '=' hoặc NUL: coi như không có
        movzbl (%rdi,%rcx), %eax
        cmp $61, %al
        je .Lfev_absent
        test %al, %al
        jz .Lfev_absent
        inc %rcx
        cmp %r10, %rcx
        jb .Lfev_chk
        mov %rdi, %r9                  # key
        mov ferra_argc(%rip), %rax     # envp = argv + (argc + 1) * 8, như elf.rs:13328-13333
        shl $3, %rax
        mov ferra_argv(%rip), %r11
        add %rax, %r11
        add $8, %r11
    .Lfev_loop:
        mov (%r11), %rdi               # "NAME=value"
        test %rdi, %rdi
        jz .Lfev_absent
        mov %r9, %rsi
        mov %r10, %rcx
        repe cmpsb                     # dừng ở NUL của entry vì key không có NUL
        jne .Lfev_next
        cmpb $61, (%rdi)               # ngay sau tên phải là '='
        je .Lfev_found
    .Lfev_next:
        add $8, %r11
        jmp .Lfev_loop
    .Lfev_found:
        lea 1(%rdi), %rdi
        call ferra_string_from_cstr
        mov %rax, %rsi
        xor %edi, %edi                 # tag 0 = Ok
        call ferra_enum_new
        leave
        ret
    .Lfev_absent:
        lea .Lferra_envvar_err(%rip), %rdi
        call ferra_string_from
        mov %rax, %rsi
        mov $1, %edi                   # tag 1 = Err
        call ferra_enum_new
        leave
        ret
    ```
    - Đọc thẳng `ferra_argv` nên thấy env lúc process khởi động. Ferra không có `set_var`, nên đủ.
  - macOS x86-64 và FerOS: trả Err như nhánh Windows/macOS của `emit_current_dir` (:14315-14323). ARM64: `self.emit_err_only("ferra_env_var", ".Lferra_envvar_err")`, như :3775-3778. `ponytail:` macOS chưa đọc env thật; nâng cấp bằng `_getenv` của libSystem.
  - Windows, cùng tên hàm, khung `sub $48`: -8 `nameW`, -16 `n`, -24 `wbuf`, -32 `u8buf`, -40 `String`.
    1. Kiểm tên như Linux (sau khi dựng khung).
    2. `nameW = ferra_win_utf16(key)`.
    3. `n = GetEnvironmentVariableW(nameW, NULL, 0)`: `mov %rax,%rcx; xor %edx,%edx; xor %r8d,%r8d; win_prologue(0); win_call(...)`, rồi `zext_eax` (:828). n là số unit cần, gồm NUL. `n == 0` thì free `nameW`, trả Err.
    4. `wbuf = ferra_alloc(2 * n)`, OOM thì `ferra_panic_oom`.
    5. Nạp `rcx = nameW`, `rdx = wbuf`, `r8 = n` từ khung, TRƯỚC `win_prologue(0)` (RULE :745-749). Gọi lần hai, `zext_eax` ra m. `m >= n` (`jae`) thì free `wbuf`, `nameW`, trả Err. `ponytail:` m ≥ n nghĩa là biến vừa bị đổi dài hơn giữa hai lần gọi; coi như không có. Nâng cấp: lặp lại bước 3.
    6. `u8buf = ferra_win_from_utf16(wbuf)`, `String = ferra_string_from_cstr(u8buf)`. Free `u8buf`, `wbuf`, `nameW`. Trả Ok.
    - Biến rỗng: theo tài liệu, bước 3 trả 1 (chỉ có NUL), bước 5 trả 0, ra `Ok("")`. Chưa kiểm trên máy thật. Nếu `win_env_var` cho thấy bước 3 trả 0 với biến rỗng: thêm import `SetLastError`, gọi `SetLastError(0)` trước bước 3; `n == 0` mà `GetLastError()` là 203 (`ERROR_ENVVAR_NOT_FOUND`) thì Err, còn lại là `Ok("")`.
    - Import `GetEnvironmentVariableW`: sau `GetCurrentProcessId` (:224), trước `GetExitCodeProcess` (F.1a thêm).
  - Helper mới `ferra_win_from_utf16(w in %rdi) -> %rax`: chuỗi UTF-16 có NUL sang buffer UTF-8 có NUL, cấp bằng `ferra_alloc`, người gọi free. Tách từ khối :5724-5760 của `emit_init_args`:
    ```
    ferra_win_from_utf16:
        push %rbp
        mov %rsp, %rbp
        sub $32, %rsp                  # -8 w, -16 size, -24 buf
        mov %rdi, -8(%rbp)
        mov $65001, %ecx               # CP_UTF8
        xor %edx, %edx
        mov %rdi, %r8
        mov $0xFFFFFFFF, %r9d          # cchWideChar = -1 (tính cả NUL)
        win_prologue(4)
        movq $0, 32(%rsp)              # lpMultiByteStr = NULL
        movq $0, 40(%rsp)              # cbMultiByte = 0
        movq $0, 48(%rsp)
        movq $0, 56(%rsp)
        win_call("WideCharToMultiByte")  # size, gồm NUL
        mov %eax, %eax
        mov %rax, -16(%rbp)
        lea 1(%rax), %rdi              # cấp size + 1: API lỗi (size 0) vẫn ghi được NUL
        call ferra_alloc
        test %rax, %rax
        jz ferra_panic_oom
        movb $0, (%rax)                # API lỗi thì ra chuỗi rỗng
        mov %rax, -24(%rbp)
        mov -24(%rbp), %r10            # nạp TRƯỚC win_prologue
        mov -16(%rbp), %r11
        mov $65001, %ecx
        xor %edx, %edx
        mov -8(%rbp), %r8
        mov $0xFFFFFFFF, %r9d
        win_prologue(4)
        mov %r10, 32(%rsp)             # lpMultiByteStr = buf
        mov %r11, 40(%rsp)             # cbMultiByte = size
        movq $0, 48(%rsp)
        movq $0, 56(%rsp)
        win_call("WideCharToMultiByte")
        mov -24(%rbp), %rax
        leave
        ret
    ```
    - Dùng r10/r11, không dùng r12 như code cũ (:5757): r12 là thanh ghi callee-saved, mà helper này được gọi giữa chương trình. `win_prologue` chỉ đụng rsp/rbp (:750-765), nên r10/r11 còn nguyên tới lúc ghi vào stack.
    - Phát `ferra_win_from_utf16` và `ferra_win_utf16` (F.1a) cạnh khối Windows/macOS :4393-4396, trong một `if self.is_windows()` riêng (khối đó gồm cả macOS, mà macOS không có import Windows). Hai hàm này gọi import, nên không được phát trên Linux (comment :4387-4392).
  - Sửa `emit_init_args`:
    - :5724-5760 thay bằng ba lệnh: `mov -40(%rbp),%rdi` (argW), `call ferra_win_from_utf16`, `mov %rax,-48(%rbp)`. Đoạn `argv[i] = buf` (:5761-5766) giữ nguyên.
    - Sửa lỗi ngầm: `CommandLineToArgvW` chỉ ghi `int` 4 byte vào -8(%rbp), nhưng :5703 và :5715 đọc 8 byte, 4 byte cao là rác trên stack. Thêm `movq $0,-8(%rbp)` (`self.mem_rbp(&[0xC7], 0, -8); self.u32(0);`) giữa :5692 và :5693. Chưa thấy lỗi thật, có lẽ vì stack lúc đó còn là trang mới toàn số 0.
- **Các bước:**
  1. typecheck: chép nhánh :7109-7132, đổi tên trong ba thông báo. Thêm vào cổng freestanding (:6536-6539): `"std::env::var" => Some("std::env::var is not available in freestanding mode: no environment exists".to_string())`.
  2. borrowck: thêm `| "std::env::var"` vào nhóm :824-828 và hai danh sách :2256-2257, :4028-4029.
  3. IR: chép nhánh :16039-16071, gọi `ferra_env_var`. Bảng kiểu trả về :17099: `"std::fs::read_to_string" | "std::env::var" => ...`.
  4. Hover: `"std::env::var" => "fn std::env::var(key: &str) -> Result<String, String>"`.
  5. elf.rs: chuỗi lỗi, `emit_env_var` (Linux, Windows, macOS/FerOS), `emit_win_from_utf16`, sửa `emit_init_args`, import mới. Chạy ngay các test args cũ (`win_wc_under_wine`, `win_time_io_under_wine`) để chắc argv không hỏng.
  6. codegen.rs: chuỗi lỗi và bản text. arm64_emit.rs: chuỗi lỗi, `emit_env_var`, thêm vào danh sách gọi sau :1827.
  7. Fixture và test.
  8. SPEC: :511 thêm dòng `std::env::var`; bảng freestanding :741 thêm hàng `std::env::var()` | no environment; :878 và :896 thêm `env::var` vào danh sách trả `Err` trên macOS; :927 ghi `env::var` trên FerOS luôn trả Err. V4.12.md một mục.
- **Tham chiếu:** `emit_current_dir` (`FE:src/elf.rs:14307-14357`, mẫu Result và nhánh Err theo OS), `emit_init_args` (:5684-5792). Win32 `GetEnvironmentVariableW`, `WideCharToMultiByte`. Rust `std::env::var` (thông báo lỗi, quy tắc tên có `=`/NUL).
- **Test:**
  - `FE:tests/env_var.fer`:
    ```
    // F.10: std::env::var. Biến do test Rust đặt (env_var_once, win_env_var).
    fn show(name: &str) {
        match std::env::var(name) {
            Ok(v) => println!("{}=[{}]", name, v),
            Err(e) => println!("{}: {}", name, e),
        }
    }

    fn main() {
        show("FERRA_ENVT");
        show("FERRA_ENVT_NONE");
        show("FERRA_ENVT_EMPTY");
        show("FERRA_ENV");
        show("FERRA_ENVQ");
        show("FERRA_ENVQ=");
        show("");
    }
    ```
    Không dùng tên `FERRA`: `shell-windows/build.sh` của FerBrowser dùng biến này. `FERRA_ENV` là tiền tố của `FERRA_ENVT`, để bắt lỗi so khớp tiền tố. `FERRA_ENVQ` có giá trị `=v`: giá trị bắt đầu sau dấu `=` đầu tiên, còn tên `FERRA_ENVQ=` phải ra Err (thiếu bước kiểm tên thì bản Linux sẽ trả `v`).
  - Biến môi trường và output kỳ vọng, dùng chung cho mọi test:
    ```rust
    const ENV_VAR_SET: &[(&str, Option<&str>)] = &[
        ("FERRA_ENVT", Some("xin chào")),
        ("FERRA_ENVT_NONE", None),
        ("FERRA_ENVT_EMPTY", Some("")),
        ("FERRA_ENV", None),
        ("FERRA_ENVQ", Some("=v")),
    ];
    const ENV_VAR_OUT: &str = "FERRA_ENVT=[xin chào]\n\
        FERRA_ENVT_NONE: environment variable not found\n\
        FERRA_ENVT_EMPTY=[]\n\
        FERRA_ENV: environment variable not found\n\
        FERRA_ENVQ=[=v]\n\
        FERRA_ENVQ=: environment variable not found\n\
        : environment variable not found\n";
    ```
  - `run_built_env(output, args, envs: &[(&str, Option<&str>)])`: chép vòng thử lại của `run_built_args` (:4357-4370); `Some(v)` thì `.env(k, v)`, `None` thì `.env_remove(k)`. `run_built_args` gọi lại nó với `&[]`.
  - `env_var_once(emit_asm)` theo mẫu `fs_remove_once`, rồi `e2e_env_var` và `e2e_env_var_asm`.
  - `win_env_var`: `build_windows_fixture("tests/env_var.fer")`, chạy `win_cmd(&exe)` (F.6) với cùng `ENV_VAR_SET`. Không có wine thì in `skipping win_env_var: wine not installed` như :6208.
  - Test codegen (`FE:src/codegen.rs:8768-8798`): thêm một `match std::env::var("HOME")`, assert có `call ferra_env_var` và `.Lferra_envvar_err:`.
- **Xong khi:** `e2e_env_var`, `e2e_env_var_asm`, `win_env_var` pass; các test args cũ (`win_wc_under_wine`, `win_time_io_under_wine`, `win_fixtures`) vẫn pass; FerBrowser dùng `std::env::var` trong `net_env` và build được (cổng 5 của đợt).
- **Rủi ro:** tách helper làm hỏng argv của mọi exe Windows. Bước 5 chạy test args ngay sau khi sửa. Đường lùi: không tách, chép khối :5724-5760 vào `ferra_env_var` và ghi `ponytail:` (hai bản cùng một đoạn code).

#### F.11 Port sang compiler viết bằng Ferra và bootstrap lại
- **Phụ thuộc:** F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.8, F.10 (mọi task lõi đổi compiler Rust). Bước 6 (bootstrap cuối) làm sau F.7. F.5a không đổi compiler; chỉ cần fixture của nó chạy đúng ở bản port. F.9 chỉ đụng PE, bản port không có PE nên không có gì để port. F.5b, F.5c (tùy chọn) chưa tính giờ port ở đây: làm task nào thì port task đó trước bước 6 và cộng giờ thật vào task này.
- **Ước lượng:** 14 giờ (fs và env 2, atomics và `asm!` 2, process và pipe 5, gate `std::os::windows` 1, bootstrap và kiểm 3, `PORT-V4.12.md` 1).
- **Đợt FerBrowser cần:** không đợt nào. FerBrowser chỉ build bằng compiler Rust (`shell-windows/build.sh:7-9`, `--target windows-x86_64`), và bản port không xuất PE (`FE:ferra-src-clean/driver.fer:2531-2538`). Task này giữ quy tắc của repo: hai compiler có cùng tính năng (`FE:docs/self-hosting/PORT-V4.7.md:3`), và bootstrap ra stage2 == stage3.
- **Lách trước khi có:** không cần. Trong lúc chờ, FerBrowser dùng compiler Rust build từ nhánh của Đợt F (`cargo build --release`). Theo quy ước của repo, bản 4.12.0 chỉ coi là xong khi task này xong.
- **File:** (trong `FE:ferra-src-clean/`, trừ dòng cuối)
  - `types_typecheck.fer`: cổng freestanding :8452-8456; process :8617-8652; `read_to_string` :9016; `remove_file` :9301; `read_fd` :9445; atomics `load` :11012, `compare_exchange` :11080
  - `borrowck_borrowck.fer`: :1200; bảng kiểu trả về :2244-2255; method :2545, `compare_exchange` :2624; :4386
  - `ir_lower.fer`: mẫu gọi prelude :299; `ir_call_runtime` :2147-2172; kiểu trả về :7763-7811; danh sách method :8194, :10192; `compare_exchange` :10645-10672; `ir_lower_net_data_arg` :9183-9282; process :10889-10941; `env::args`/`read_to_string` :11144, :11154; `remove_file` :11351
  - `analysis_analysis.fer`: hover :4030-4033
  - `codegen_runtime.fer`: `runtime_process_run_capture` :2225 (nhánh FerOS :2227-2237, envp :2340-2345); `runtime_remove_file` :2633; `runtime_current_dir` :2967; `runtime_atomic_compare_exchange` :3733-3751; socket :5789, :5953, :6249; danh sách gọi :5050-5085 (io :5053-5056, process :5057-5061, fs :5062-5067, atomics :5082-5085)
  - `codegen_codegen.fer`: chuỗi lỗi (mẫu :233-238); gate FerOS :2064-2086
  - `codegen_asm.fer`: `lock` :996-1001; phân nhánh :1158; `xchg` :1345
  - `expand_expand.fer`: trigger prelude :105-112; `expand_std_prelude_src` :3712-3713
  - `driver.fer`: :147, :151, :470
  - mới: `FE:docs/self-hosting/PORT-V4.12.md`
- **Thiết kế:**
  - Port từng task sau khi task đó xong ở compiler Rust. Chép logic, giữ nguyên tên runtime, thứ tự tham số và từng chữ của thông báo lỗi. Không thêm tính năng ngôn ngữ mới cho code của bản port (`FE:docs/self-hosting/PORT-V4.11.md:64-67`).
  - Ánh xạ file:

    | Compiler Rust (`FE:src/`) | Bản port (`FE:ferra-src-clean/`) | Ghi chú |
    |---|---|---|
    | `typecheck.rs` | `types_typecheck.fer` | |
    | `borrowck.rs` | `borrowck_borrowck.fer` | |
    | `ir.rs` | `ir_lower.fer` | |
    | `elf.rs`, phần Linux | `codegen_runtime.fer` | byte viết thành `vec![...]` thập phân rồi `x86_raw` (mẫu :3744-3745) |
    | chuỗi lỗi `elf.rs:1139-1153` | `codegen_codegen.fer` | 6 dòng mỗi chuỗi, như :233-238 |
    | `asm!` trong `elf.rs` | `codegen_asm.fer` | |
    | `analysis.rs` | `analysis_analysis.fer` | |
    | gate trong `main.rs` | `codegen_codegen.fer`, trước :2064 | |
    | `prelude.rs` (`STD_PRELUDE` :218-793) | `expand_expand.fer:3712-3713` | sinh lại bằng script, không sửa tay (:3709-3711) |
    | `Cargo.toml:3` | `driver.fer:147`, :151, :470 | |
    | `codegen.rs` (`--emit-asm`) | không có | bản port báo `--emit-asm` là cờ lạ (`driver.fer:4023-4024`) |
    | PE, phần Windows của `elf.rs` | không có | |

  - fs và env (F.8, F.10):
    - typecheck: `std::env::var` cạnh `read_to_string` (:9016), `std::fs::rename` cạnh `remove_file` (:9301). Cổng freestanding: thêm `std::env::var` vào chuỗi `if` ở :8456, cùng câu với Rust ("std::env::var is not available in freestanding mode: no environment exists"). `rename` đã bị chặn sẵn bởi nhánh `std::fs::` ở cùng chuỗi `if`.
    - borrowck :1200, :2253 (cùng nhóm `Result<String, String>` với `read_to_string`), :4386. IR: kiểu trả về cạnh :7767, lowering cạnh :11154 và :11351. Hover cạnh :4033.
    - Chuỗi `.Lferra_envvar_err` ("environment variable not found") và `.Lferra_rename_err` theo mẫu :233-238.
    - `runtime_env_var` cạnh `runtime_current_dir` (:2967): lấy envp như :2340-2345, so tên như bản Linux của F.10. `feros == 1`: trả Err, viết theo khung `if feros == 1 { ...; return; }` ở :2227-2237. `runtime_rename` cạnh `runtime_remove_file` (:2633): SYS_rename 82, đuôi lỗi như F.8.
  - atomics và `asm!` (F.4a, F.4b):
    - `grep -n '"compare_exchange"' ferra-src-clean/*.fer` ra mọi chỗ phải thêm `fetch_add`/`fetch_sub`: typecheck :11080, borrowck :2545 và :2624, IR :8194, :10192, :10645-10672.
    - Runtime, một hàm phát hai nhãn, đặt sau `runtime_atomic_compare_exchange` (:3740-3751) và gọi ngay sau nó trong danh sách (:5085):
      ```
      x86_sym_add(&mut *sn, &mut *so, &*code, "ferra_atomic_fetch_sub");
      let bs = vec![72, 247, 222];          // neg %rsi, rơi xuống nhãn dưới
      x86_raw(&mut *code, &bs);
      x86_sym_add(&mut *sn, &mut *so, &*code, "ferra_atomic_fetch_add");
      let bs2 = vec![240, 72, 15, 193, 55]; // lock xadd %rsi, (%rdi)
      x86_raw(&mut *code, &bs2);
      x86_rr(&mut *code, 137, -1, X86_RSI, X86_RAX); // mov %rsi, %rax
      x86_ret(&mut *code);
      ```
      `x86_rr(..., 137, -1, X86_RSI, X86_RAX)` là đúng lệnh `mov %rsi, %rax` mà :3742 đang dùng.
    - `asm!`: thêm `m == "xadd" || m == "cmpxchg"` vào danh sách nhận `lock` (:997) và vào phân nhánh :1158. Viết nhánh cạnh `xchg` (:1345). `asm_rr`/`asm_rm_op` nhận opcode hai byte qua `op1 = 15` (mẫu `imul` :1883, :1897). `xadd` là `15, 193` (8 bit `15, 192`), `cmpxchg` là `15, 177` (8 bit `15, 176`). Thanh ghi nguồn nằm ở trường `reg`, đích ở `rm`, tức ngược thứ tự với `imul`: `asm_rr(&mut *out, 15, 193, w, p66, s, d)` và `asm_rm_op(&mut *out, 15, 193, w, p66, s, ops, 0)`.
  - process và pipe (F.1a, F.1b):
    - typecheck cạnh :8617-8652 (`spawn_argv`, `spawn_argv_keep`, `try_wait`, `kill`) và cạnh `read_fd` :9445 (`std::io::pipe`). borrowck: bảng :2244-2255. IR: kiểu trả về cạnh :7811, lowering trong khối :10889-10941, tách packed như `spawn_pipe` ở cùng khối.
    - Thêm `ir_lower_whole_vec_borrow(..., arg, want_kind)`: chép đường nhanh `&v` của `ir_lower_net_data_arg` (khối bắt đầu ở :9188, phép so ở :9196), thay `IR_TY_INT` bằng `want_kind`. Dạng khác báo đúng câu của F.1a. Gọi với `IR_TY_STRING` cho argv, `IR_TY_INT` cho `keep`.
    - Prelude: Rust đã thêm `__ferra_win_cmdline`/`__ferra_win_quote` vào `STD_PRELUDE` (F.1a). Sinh lại literal bằng script ở bước 3. Trigger: thêm `ss[i] == "std::process::spawn_argv" || ss[i] == "std::process::spawn_argv_keep"` vào :108, như Rust thêm vào `expr_uses_std_prelude`. IR gọi prelude bằng `ir_call_runtime_2(..., "__ferra_win_cmdline", path_t, args_t)`, như :299. Lời gọi này có cả trên Linux (ponytail của F.1a), nên IR hai compiler mới giống nhau.
    - Runtime: `runtime_process_spawn_argv` (fork, vòng `fcntl` 72 của F.1b, execve, thoát 127), `runtime_process_try_wait` (`waitid` 247), `runtime_process_kill` (62, tín hiệu 9), `runtime_io_pipe` (`pipe2` 293, `O_CLOEXEC`). Chép từng lệnh bản Linux trong `elf.rs`, gọi syscall qua `x86_syscall_target`. `runtime_io_pipe` có nhánh `feros == 1` trả -1, như :2227-2237 (`vec![72, 199, 192, 255, 255, 255, 255]`). Hàm `ferra_process_*` mới tự bị gate FerOS chặn (:2081-2083), không phải sửa gate đó.
    - Socket thêm `SOCK_CLOEXEC` như F.1b sửa `elf.rs`: :5789 và :5953 đổi `X86_RSI, 1` thành `X86_RSI, 524289`; :6249 đổi `X86_RSI, 2` thành `X86_RSI, 524290` (`0x80000` = 524288).
  - Gate `std::os::windows` (F.2, F.3a): typecheck/borrowck/IR của các hàm `std::os::windows::*` chép từ Rust, để bản port báo cùng lỗi như Rust. Bản port không target được Windows, nên mọi lời gọi `ferra_oswin_*` đều bị chặn. Thêm vòng này ngay trước `if feros == 1 {` (:2064), viết như vòng FerOS:
    ```
    let mut wi = 0;
    while wi < call_names.len() {
        let wn = format!("{}", call_names[wi]);
        if wn.starts_with("ferra_oswin_") {
            return codegen_result_err("std::os::windows is only supported on windows-x86_64".to_string(), "".to_string(), 0, 1);
        }
        wi += 1;
    }
    ```
    Driver in `error: codegen: <msg>` (`driver.fer:419-425`), còn Rust in `error: <msg>`. Gate process hiện có cũng khác tiền tố như vậy (:2082 so với `FE:src/main.rs:1058`). Test chỉ so phần chung.
  - `ponytail:` không thêm runtime `ferra_oswin_*` vào bản port, vì gate chặn trước khi phát code. Khi bản port có PE thì port theo F.2/F.3a.
- **Các bước:** (máy Linux x86-64, từ gốc repo `FE:`; Python là `python3`)
  1. Mốc: `cargo build`, build stage1 bằng lệnh `FE:ferra-src-clean/REBUILD.md:132`, chạy `sh ferra-src-clean/check_port_e2e.sh`. Ghi dòng cuối `E2E: N passed, M failed` làm mốc.
  2. Port fs/env, atomics/`asm!`, process/pipe, gate theo phần Thiết kế. Sau mỗi nhóm: build lại stage1, chạy vòng so ở mục Test cho fixture của nhóm đó.
  3. Sinh lại prelude (đã chạy thử chỉ đọc trên `1407b25`: literal sinh ra trùng từng byte với literal hiện có ở :3713):
     ```
     python3 - <<'EOF'
     rs = open("src/prelude.rs", encoding="utf-8").read()
     k = 'pub const STD_PRELUDE: &str = r#"'
     s = rs.index(k) + len(k)
     body = rs[s:rs.index('"#;', s)]
     lit = body.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
     p = "ferra-src-clean/expand_expand.fer"
     src = open(p, encoding="utf-8").read()
     key = 'pub fn expand_std_prelude_src() -> String {\n    return "'
     i = src.index(key) + len(key)
     j = src.index('".to_string();\n}', i)
     open(p, "w", encoding="utf-8", newline="\n").write(src[:i] + lit + src[j:])
     EOF
     ```
  4. Sau F.7: đổi `4.11.0` thành `4.12.0` ở `driver.fer:147`, :151, :470.
  5. Build stage1 lần cuối, chạy toàn bộ mục Test với `S=./ferra-src-clean/clean-stage1`.
  6. Bootstrap (REBUILD.md:132-134):
     ```
     ./ferra-src-clean/clean-stage1 build ferra-src-clean/main.fer --output ferra-src-clean/clean-stage2
     ./ferra-src-clean/clean-stage2 build ferra-src-clean/main.fer --output ferra-src-clean/clean-stage3
     cmp ferra-src-clean/clean-stage2 ferra-src-clean/clean-stage3 && echo SAME
     ls -l ferra-src-clean/clean-stage2; sha256sum ferra-src-clean/clean-stage2
     /usr/bin/time -v ./ferra-src-clean/clean-stage1 build ferra-src-clean/main.fer --output /tmp/s2 2>&1 | grep "Maximum resident"
     ```
     Xong thì xóa `clean-stage3` (REBUILD.md:134 ghi đây chỉ là bản để kiểm).
  7. Chạy lại vòng so ở mục Test với `S=./ferra-src-clean/clean-stage2`, và `FERRA_BIN=./ferra-src-clean/clean-stage2 sh ferra-src-clean/check_port_e2e.sh` (`check_port_e2e.sh:8-12`).
  8. Viết `FE:docs/self-hosting/PORT-V4.12.md` theo khung PORT-V4.11.md: "What was ported" theo từng file; "Verification (measured)" ghi số fixture khớp, kích thước và SHA-256 của stage2, RSS lớn nhất, kết quả gate Rust.
- **Tham chiếu:** `FE:ferra-src-clean/REBUILD.md:128-134` (tên và lệnh build các stage); `FE:docs/self-hosting/PORT-V4.11.md` (khung doc; cách đo ở :69-89); `FE:ferra-src-clean/check_port_e2e.sh:1-12`.
- **Test:**
  - Vòng so output và IR (chạy từ gốc repo; mỗi lần chạy có thư mục tạm riêng ở `args[1]`, fixture nào không dùng thì bỏ qua):
    ```
    R=./target/debug/ferra; S=${S:-./ferra-src-clean/clean-stage1}
    for t in process_argv process_pipe atomics_fetch_add asm_xadd_cmpxchg channels_option_struct fs_rename; do
      $R build tests/$t.fer --output /tmp/r_$t && $S build tests/$t.fer --output /tmp/s_$t || { echo "BUILD-FAIL $t"; continue; }
      /tmp/r_$t "$(mktemp -d)" > /tmp/r_$t.out 2>&1; echo "exit $?" >> /tmp/r_$t.out
      /tmp/s_$t "$(mktemp -d)" > /tmp/s_$t.out 2>&1; echo "exit $?" >> /tmp/s_$t.out
      cmp -s /tmp/r_$t.out /tmp/s_$t.out && echo "MATCH $t" || echo "DIFF $t"
      $R check tests/$t.fer --dump-ir > /tmp/r_$t.ir 2>&1; $S check tests/$t.fer --dump-ir > /tmp/s_$t.ir 2>&1
      cmp -s /tmp/r_$t.ir /tmp/s_$t.ir && echo "IR-MATCH $t" || echo "IR-DIFF $t"
    done
    ```
    - Đạt: 6 dòng `MATCH`, 6 dòng `IR-MATCH`.
    - `ponytail:` có `IR-DIFF` thì chạy cùng hai lệnh `check --dump-ir` với fixture cũ `tests/std_io_process_adapters.fer`. Fixture cũ cũng khác thì đó là khác biệt có sẵn (`check_clean_driver_outputs.sh` mới chỉ so IR của `hello` và `fib`): bỏ tiêu chí IR, giữ tiêu chí output, ghi vào PORT-V4.12.md.
  - env (harness không đặt biến cho mình):
    ```
    $R build tests/env_var.fer --output /tmp/r_env && $S build tests/env_var.fer --output /tmp/s_env
    for b in /tmp/r_env /tmp/s_env; do env -i 'FERRA_ENVT=xin chào' 'FERRA_ENVT_EMPTY=' 'FERRA_ENVQ==v' $b > $b.out; done
    cmp /tmp/r_env.out /tmp/s_env.out && cat /tmp/s_env.out
    ```
    Đạt: `cmp` exit 0, nội dung bằng `ENV_VAR_OUT` của F.10 (7 dòng).
  - Gate:
    ```
    for t in win_wait_any win_shm; do
      $S build tests/$t.fer --output /tmp/g 2>&1 | grep -c "std::os::windows is only supported on windows-x86_64"
      $S build tests/$t.fer --target feros-x86_64 --output /tmp/g 2>&1 | grep -c "std::os::windows is only supported on windows-x86_64"
    done
    grep -c "std::env::var is not available in freestanding mode" src/typecheck.rs ferra-src-clean/types_typecheck.fer
    ```
    Đạt: bốn số đầu đều là 1; dòng grep cuối ra 1 cho mỗi file.
  - Bootstrap: `SAME`. `./ferra-src-clean/clean-stage2 --version` và `./target/debug/ferra --version` đều in `ferra 4.12.0`.
  - `check_port_e2e.sh` với stage1 và stage2: không có `FAIL` mới so với mốc ở bước 1.
- **Xong khi:** mọi mục Test đạt, stage2 == stage3, `PORT-V4.12.md` có số đo thật.
- **Rủi ro:**
  - RAM: build một stage dùng khoảng 4.3 GB RSS, và lần trước bị OOM khi máy chỉ còn khoảng 3.2 GB (PORT-V4.11.md:81-85). Dùng máy hoặc VM Linux còn trống từ 8 GB.
  - stage2 khác stage3: tìm byte khác đầu tiên bằng `cmp -l ferra-src-clean/clean-stage2 ferra-src-clean/clean-stage3 | head`, rồi xem code mới port gần đó. Nghi trước hết thứ tự lặp và bộ nhớ chưa đặt 0.
  - Quá 20 giờ: dừng. Ghi phần chưa port vào PORT-V4.12.md làm nợ, báo người giao. FerBrowser không bị chặn.

### Thứ tự làm và đường găng

Thời điểm xong sớm nhất (giờ), tính theo trường **Phụ thuộc** của từng task, nếu nhiều người làm song song:

| Task | Cần xong trước | Xong sớm nhất |
|---|---|---|
| F.3b / F.5a / F.4a / F.4b / F.6 | (không) | 0 / 3 / 4 / 4 / 6 |
| F.5c / F.5b (tùy chọn) | (không) | 3 / 16 |
| F.8 | F.6 | 10 |
| F.10 / F.9 (tùy chọn) | F.6 | 12 / 12 |
| F.1a | F.6 | 18 |
| F.3a | F.1a | 24 |
| F.1b | F.1a | 27 |
| F.2 | F.1b, F.3a | 35 |
| F.7 | F.6, F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.5a, F.8, F.10 | 38 |
| F.11 | F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.8, F.10; bước 6 sau F.7 | **49** |

- **Đường găng:** F.6 → F.1a → F.1b → F.2 → F.11, tổng 6 + 12 + 9 + 8 + 14 = **49 giờ**. F.3a xong ở giờ 24, sớm hơn F.1b (27), nên không nằm trên đường găng. F.11 bắt đầu ở giờ 35 và tới bước 6 (bootstrap) vào khoảng giờ 45, đã sau F.7 (38).
- Muốn rút ngắn thì người thứ hai port từng nhóm ngay khi task Rust của nhóm đó xong, đúng quy tắc của F.11 ("Port từng task sau khi task đó xong ở compiler Rust"): fs/env và atomics/`asm!` từ giờ 12, process/pipe từ giờ 27. Sau F.2 chỉ còn gate `std::os::windows` (1 giờ). Bootstrap phải chờ F.7, vì bước 4 của F.11 đổi số bản sau F.7: giờ 38–41, rồi `PORT-V4.12.md` giờ 41–42. Đường găng còn 42 giờ.
- Câu "sau `DeleteFileA` của F.8" (F.2) và "sau `RemoveDirectoryA` của F.8" (F.3a) chỉ nói chỗ chèn theo alphabet trong `WIN_IMPORTS`, không phải phụ thuộc. Chưa có F.8 thì chèn theo alphabet như thường.
- Một người làm: F.6 → F.4a → F.8 → F.10 → F.1a → F.1b → F.3a → F.2 → F.4b → F.5a → F.7 → F.11.
  - F.6 trước hết: mọi task sau thêm dòng vào `win_fixtures`.
  - F.4a nhỏ và không gọi Win32. Làm nó để quen các bước thêm một builtin.
  - F.8 và F.10 sửa lỗi đang có. F.10 viết trước helper UTF-16 mà F.1a dùng (trường **Phụ thuộc** của F.10).
  - F.3b là 0 giờ; ghi chú SPEC của nó làm trong F.7.
  - Có làm tùy chọn thì chen F.5c → F.9 → F.5b vào sau F.5a, trước F.7. Giờ port của F.5b, F.5c cộng vào F.11.
- Tổng: lõi 79 giờ (F.1a 12, F.1b 9, F.2 8, F.3a 6, F.3b 0, F.4a 4, F.4b 4, F.5a 3, F.6 6, F.7 3, F.8 4, F.10 6, F.11 14). Tùy chọn 25 giờ (F.5b 16, F.5c 3, F.9 6), chưa tính giờ port. Cả đợt 104 giờ. Cả plan (Đợt 5 và Đợt F): 253 giờ, lõi 198 giờ.

Đợt FerBrowser nào cần task nào, theo trường **Đợt FerBrowser cần** của từng task. Không đợt nào bị chặn (REWRITE:142): task nào cũng có mục **Lách trước khi có**.

| Đợt FerBrowser | Task lõi | Task tùy chọn |
|---|---|---|
| Đợt 1 | F.1a, F.1b, F.2, F.3a | F.5b, F.9 |
| Đợt 2 | (không) | F.5b |
| Đợt 3 | F.2, F.3a, F.3b, F.4a, F.4b, F.5a | (không) |
| Đợt 4 | F.3b, F.4a, F.5a, F.6, F.8, F.10 | F.5c |
| Đợt 5 | F.1a, F.3a, F.5a, F.6 | F.5b, F.9 |
| Không đợt nào | F.7, F.11 | (không) |

### Cổng của đợt

REWRITE không ghi cổng cho Đợt F. Năm cổng dưới đây suy từ bảng REWRITE:132-140 (nhất là :140 "Chạy test thật trên Windows"), từ REWRITE:142, từ quy ước hai compiler cùng tính năng (`FE:docs/self-hosting/PORT-V4.7.md:3`) và từ cổng bootstrap (`FE:docs/self-hosting/BOOTSTRAP.md:270-275`). Lệnh chạy ở gốc repo `FE:` nếu không ghi khác. Trên Windows dùng Git Bash. Các file `*.log`, `*.ok`, `*.fail` là file tạm của lần đo, không commit.

1. **Test Windows chạy thật** (REWRITE:140).
   - Cách đo: trên máy Windows x86-64.

     ```sh
     cargo test --bin ferra win_ -- --nocapture --test-threads=1 2>&1 | tee win.log
     cargo test --bin ferra e2e_proj_t8_windows -- --nocapture 2>&1 | tee -a win.log
     grep -c 'test result: ok' win.log; grep -c 'test result: FAILED' win.log; grep -c skipping win.log
     cargo test --bin ferra win_ -- --list 2>/dev/null | grep -c -e '::win_fixtures: test' -e '::win_env_var: test'
     sed -n '/const WIN_FIXTURES/,/^ *\];/p' src/main.rs | grep -c '"tests/'
     ```

   - Ngưỡng:
     - Dòng 3 in `2`, `0`, `0`: cả hai lần chạy đều ok, không test hỏng, không test nào tự bỏ qua.
     - Lệnh `--list` in `2`. Lệnh này chặn trường hợp bộ lọc không khớp test nào mà vẫn báo ok.
     - Lệnh `sed` in ≥ 18: 9 dòng net của F.6; F.1a, F.1b, F.2, F.3a, F.4a, F.4b, F.5a mỗi task 1 dòng; F.8 2 dòng. Có làm F.5b, F.5c thì ≥ 20.
     - Ở 1407b25 bộ test không biên dịch được trên Windows (`FE:src/main.rs:6550`, F.6 bước 1 sửa). Trên Linux không có wine thì `grep -c skipping` in 8, và `win_pe_headers_parse` dự kiến FAILED (đọc code, chưa chạy; xem cổng 2).
2. **Linux không hồi quy.**
   - Cách đo: trên máy hoặc VM Linux x86-64 còn trống từ 8 GB. So với mốc 1407b25 bằng một worktree tạm:

     ```sh
     git worktree add ../ferra-base 1407b25
     (cd ../ferra-base && cargo test --bin ferra 2>&1) > bin-base.log
     cargo test --bin ferra 2>&1 | tee bin.log
     for f in bin-base bin; do
       grep -o '^test [^ ]* \.\.\. ok' $f.log | sort > $f.ok
       grep -o '^test [^ ]* \.\.\. FAILED' $f.log | sort > $f.fail
     done
     comm -23 bin-base.ok bin.ok
     comm -13 bin-base.fail bin.fail
     grep -c -e '::time_io_windows_builds_append_windows_builds \.\.\. ok' -e '::net_windows_builds \.\.\. ok' -e '::win_pe_headers_parse \.\.\. ok' bin.ok
     for t in crypto_e2e dns_e2e http_e2e json_e2e lsp_sessions regex_e2e registry_e2e tls_e2e ui_e2e; do
       echo "== $t"; cargo test --test $t -- --test-threads=1 2>&1 | grep -e '^test result' -e 'FAILED$'
     done
     git worktree remove --force ../ferra-base
     ```

   - Ngưỡng:
     - Hai lệnh `comm` không in gì: không có test nào pass ở mốc mà nay hỏng hoặc mất, và không có test hỏng mới.
     - Lệnh `grep -c` in `3`. Ba test này (`FE:src/main.rs:6171`, :6281, :6991) assert danh sách DLL cũ, nên ở mốc dự kiến hỏng vì `FE:src/elf.rs:216` (đọc code, chưa chạy). F.6 bước 1 sửa.
     - Integration: số pass không thấp hơn `FE:docs/self-hosting/PORT-V4.11.md:86-89` (dns 2, json 2, regex 2, registry 8, ui 10, lsp 17, tls 25, http 8, crypto 10). Chỉ được hỏng: `fmt_check_new_files` của `http_e2e` (`FE:tests/http_e2e.rs:552`; bản cùng tên ở `FE:tests/registry_e2e.rs:438` phải pass), `crypto_basic` và `crypto_basic_asm` (`FE:tests/crypto_e2e.rs:194`, :204; OOM có sẵn).
     - Không so tổng số test với `bin 570/570` ở PORT-V4.11.md:86, vì Đợt F thêm test mới.
3. **Bản port cùng tính năng, bootstrap ổn định** (`FE:docs/self-hosting/PORT-V4.7.md:3`, `FE:docs/self-hosting/BOOTSTRAP.md:270-275`).
   - Cách đo: trên máy Linux, làm bước 1, 6, 7 và chạy mục **Test** của F.11 (vòng so 6 fixture, env, gate, bootstrap).
   - Ngưỡng:
     - Vòng so in 6 dòng `MATCH` và 6 dòng `IR-MATCH`, không có `BUILD-FAIL`. Có `IR-DIFF` thì xử lý theo dòng `ponytail:` ở mục Test của F.11.
     - env: `cmp` exit 0, nội dung đúng 7 dòng của `ENV_VAR_OUT` (F.10).
     - gate: bốn số đầu đều là 1; lệnh grep cuối ra 1 cho mỗi file.
     - Bootstrap in `SAME`. `./ferra-src-clean/clean-stage2 --version` và `./target/debug/ferra --version` đều in `ferra 4.12.0`.
     - `check_port_e2e.sh` chạy bằng stage1, rồi bằng `FERRA_BIN=./ferra-src-clean/clean-stage2`: không có dòng `FAIL <tên>` mới so với mốc `E2E: N passed, M failed` của bước 1 (`FE:ferra-src-clean/check_port_e2e.sh:52`, :760).
4. **Doc khớp với code.**
   - Cách đo: 11 lệnh sau, chạy ở gốc `FE:`.

     ```sh
     grep -nE 'Not in v[0-9.]+:.*fetch_add|no `fetch_add`' docs/SPEC.md                               # 1
     grep -n "Linux x86-64 only" docs/SPEC.md src/main.rs | grep -c 'ferra test\|build/run/check'       # 2
     grep -n "1 MiB" docs/design/WINDOWS-MACOS.md docs/design/NET.md | grep -v -e "±1 MiB" -e "1,048,576" -e "request limits"   # 3
     grep -c "structural/disassembly only so far" docs/design/NET.md                                   # 4
     grep -c "bcryptprimitives" docs/design/WINDOWS-MACOS.md                                           # 5
     grep -c '^> v4.12.0' docs/SPEC.md                                                                 # 6
     grep -rn '4\.11\.0' Cargo.toml Cargo.lock docs/SPEC.md ferra-src-clean/driver.fer                 # 7
     grep -n '^| B6 ' docs/VERIFICATION.md                                                             # 8
     for w in spawn_argv try_wait std::io::pipe std::os::windows std::env::var std::fs::rename; do echo "$w $(grep -c -F -- "$w" docs/SPEC.md)"; done   # 9
     grep -c -e xadd -e cmpxchg docs/design/V3.1.md                                                     # 10
     ls docs/design/V4.12.md docs/self-hosting/PORT-V4.12.md                                           # 11
     ```

   - Ngưỡng: theo bảng. Cột cuối là kết quả đã chạy thật ở 1407b25.

     | # | Kiểm gì | Task sửa | Ngưỡng | Ở 1407b25 |
     |---|---|---|---|---|
     | 1 | SPEC còn ghi thiếu `fetch_add` | F.4a | rỗng | 3 dòng: :543, :549, :553 |
     | 2 | `ferra test` còn ghi "Linux x86-64 only" | F.7 | 0 | 2 (SPEC:797, main.rs:202) |
     | 3 | stack luồng Windows ghi 1 MiB | F.6 (NET.md), F.7 | rỗng | 5 dòng: WINDOWS-MACOS.md:1336, :1405, :2610, :2612; NET.md:411 |
     | 4 | NET.md:413 "structural/disassembly only so far" | F.6 | 0 | 1 |
     | 5 | `bcryptprimitives` trong WINDOWS-MACOS.md | F.7 | ≥ 3 | 0 |
     | 6 | dòng lịch sử `> v4.12.0` | F.7 | 1 | 0 |
     | 7 | chuỗi `4.11.0` | F.7, F.11 | 1 dòng: dòng lịch sử `> v4.11.0` của SPEC | 7 dòng (Cargo.toml:3, Cargo.lock:7, SPEC:1, :2, driver.fer:147, :151, :470) |
     | 8 | hàng B6 của VERIFICATION.md | F.6 | "Windows execution" ghi commit và bản Windows đã chạy; `install.ps1`, VS Code vẫn Open | cả hàng Open |
     | 9 | API mới có trong SPEC | F.1a, F.1b, F.2, F.3a, F.8, F.10 | mỗi số ≥ 1 | đều 0 |
     | 10 | `xadd`, `cmpxchg` trong V3.1.md | F.4b | ≥ 1 | 0 |
     | 11 | có V4.12.md và PORT-V4.12.md | F.7, F.11 | có cả hai | chưa có |

   - Không đưa SPEC:522 vào cổng. Sau F.1a, `spawn`/`spawn_pipe`/`run_capture` cũ vẫn chỉ chạy trên Linux, nên chữ "Linux x86-64 only" ở đó vẫn đúng cho các hàm này (F.1a bước 9).
5. **FerBrowser dùng được bản mới trên Windows** (REWRITE:142, :43).
   - Cách đo: ở gốc repo FerBrowser, trên Windows. Đo sau khi FerBrowser đổi thân `net_env` sang `std::env::var` (ý "Có F.10 rồi" ở mục **Lách trước khi có** của F.10).

     ```sh
     (cd ../ferra && cargo build --release)
     FERRA="$(cd ../ferra && pwd)/target/release/ferra.exe"; export FERRA
     sh shell-windows/build.sh
     awk '/^pub fn net_env\(/,/^}/' src/net.fer | grep -c 'std::env::var'
     awk '/^pub fn net_env\(/,/^}/' src/net.fer | grep -c '/proc/self/environ'
     py -u -m http.server 8001 --bind 127.0.0.1 > proxy.log 2>&1 &
     sleep 2
     NO_PROXY= no_proxy= FB_NETTRACE=1 HTTP_PROXY=http://127.0.0.1:8001 timeout 5 shell-windows/target/ferbrowser.exe --bg "http://127.0.0.1:8000/x.html" > fb.log 2>&1
     kill %1
     grep -c 'NETTRACE t=.* dns-start' fb.log
     grep -c '"GET http://127.0.0.1:8000/x.html' proxy.log
     "$FERRA" test; (cd shell-windows && "$FERRA" test); git checkout -- ferra.lock shell-windows/ferra.lock
     ```

   - Ngưỡng:
     - `build.sh` exit 0 và in `built target/ferbrowser.exe` (`shell-windows/build.sh:10`).
     - Hai lệnh awk in `1` và `0`. `net_is_linux` (`src/net.fer:47-54`) vẫn đọc `/proc/self/environ` để chọn UA. Như vậy là đúng, vì hàm đó nằm ngoài thân `net_env`.
     - Hai lệnh grep sau đều ≥ 1. `FB_NETTRACE` bật dòng `NETTRACE` (`src/net.fer:1290-1295`). Mốc `dns-start` (:2005) có cả khi đi qua proxy, vì lúc đó `conn_host` là host của proxy (:2000-2004). `HTTP_PROXY` bật proxy (:1045; `use_proxy` ở :1992-1993; `NO_PROXY` rỗng thì không loại host nào, :1186-1188), nên request đi dạng absolute-form tới cổng 8001 (:2230; `net_build_request` :1600-1601). Server Python đóng vai proxy: chỉ cần nó ghi dòng request vào log, trả 404 cũng được. Cổng 8000 không có gì nghe, nên dòng GET trong `proxy.log` cho thấy request đã đi qua proxy.
     - Trên Windows tên biến không phân biệt hoa thường, nên `net_env_first` (:1177-1183) đọc `http_proxy` là thấy luôn `HTTP_PROXY`.
     - Ở aade22d cả hai grep ra 0 (suy từ code, chưa chạy), vì `net_env` luôn trả "" trên Windows. Đang dùng cách lách của F.10 (`win_env_w` ở shell) thì dòng GET có thể ≥ 1, nhưng `dns-start` vẫn 0: cách lách không đọc `FB_NETTRACE`.
     - Mạng chạy ở process khác mà stderr không về `fb.log` thì chỉ xét dòng GET.
     - `ferra test` ở cả hai chỗ: số test fail = 0.
     - `--bg` đặt cửa sổ ra ngoài màn hình và không ghi đè `state.txt` của người dùng (`shell-windows/src/main.fer:3220-3221`, :4812-4813).

### Rủi ro lớn và điều kiện dừng

| Rủi ro | Dấu hiệu, cách đo | Điều kiện dừng / cách lùi |
|---|---|---|
| Test hỏng sẵn ở mốc 1407b25 | Ba test assert danh sách DLL (`FE:src/main.rs:6171`, :6281, :6991) dự kiến hỏng vì `FE:src/elf.rs:216`. Bộ test không biên dịch được trên Windows (:6550) | F.6 bước 1 sửa cả hai. Gặp test hỏng sẵn khác thì ghi vào `FE:docs/design/V4.12.md`, không sửa trong đợt. Cổng 2 so theo mốc nên không tính là hồi quy |
| Defender quét hoặc cách ly `.exe` mới build | `Access is denied (os error 5)`, hoặc file `.exe` biến mất giữa chừng | Chạy lại. Vẫn bị thì báo người dùng để họ tự quyết thêm ngoại lệ. Không tự đổi cấu hình bảo mật của máy |
| Winsock khác Linux (`FE:docs/design/NET.md:397-411`) | Một dòng net của `win_fixtures` ra sai, hoặc chạy tới timeout 30 s | Mỗi lỗi tối đa 1 giờ. Quá thì bỏ dòng đó khỏi bảng, ghi vào NET.md, báo người giao. FerBrowser giữ socket chặn có timeout (`src/net.fer:2032-2037`) |
| Gọi Win32 sai thứ tự hoặc sai offset tham số trên stack (F.1a, F.1b, F.2, F.3a, F.10), nhất là `CreateProcessW` | Fixture thoát với mã `0xC0000005` (truy cập bộ nhớ sai), hoặc treo tới timeout 30 s | Làm F.10 trước F.1a để thử riêng helper UTF-16. F.1a quá 18 giờ (150%) thì dừng phần Windows của F.1a; FerBrowser giữ `win_call` (REWRITE:134) |
| Tách helper (F.9, F.10) làm hỏng argv của mọi exe Windows | `win_wc_under_wine`, `win_time_io_under_wine` hoặc test args hỏng ngay sau khi sửa | Revert. Giữ code cũ trong `emit_init_args` và chép khối đó vào `ferra_env_var`, ghi `ponytail:` (Rủi ro của F.10) |
| Không có máy Linux đủ RAM | Build một stage dùng khoảng 4.3 GB RSS; lần trước bị OOM khi máy còn khoảng 3.2 GB (`FE:docs/self-hosting/PORT-V4.11.md:81-85`) | Dùng VM Linux còn trống từ 8 GB. Không có thì chỉ giao cổng 1, cổng 5 và lệnh 1–5, 8–10 của cổng 4. F.11, cổng 2, cổng 3 và việc nâng bản 4.12.0 thành nợ, ghi vào `V4.12.md` |
| stage2 khác stage3 | Bootstrap không in `SAME` | Tìm byte khác đầu tiên bằng `cmp -l` (Rủi ro của F.11). Quá 4 giờ thì bootstrap lại sau từng nhóm port để khoanh vùng, hoặc bỏ nhóm gây lỗi và ghi nợ vào `PORT-V4.12.md` |
| `inout("rax")` chưa chạy thử (F.4b) | Test ở bước 1 của F.4b hỏng, hoặc dòng `cas` của fixture ra sai | Quá 2 giờ thì dùng template tự lưu và khôi phục `rax` (Rủi ro của F.4b), ghi giới hạn vào SPEC |
| Nhiều task cùng sửa `WIN_IMPORTS`, `WIN_FIXTURES` và danh sách gọi `emit_*` | Merge conflict ở `FE:src/elf.rs:210-264`, :4233-4283, hoặc ở bảng `WIN_FIXTURES` | Merge từng task một. Sau mỗi lần merge chạy `win_pe_headers_parse` và `win_fixtures`. Giữ thứ tự alphabet (:210-213) |

Điều kiện dừng cả đợt: tổng giờ thực tế của phần lõi vượt 150% ước lượng (quá 119 giờ) mà chưa qua cổng 1 và cổng 2. Khi đó dừng, giao phần đã qua cổng, ghi phần còn lại vào `FE:docs/design/V4.12.md`. FerBrowser không bị chặn (REWRITE:142): task nào cũng có mục **Lách trước khi có**.

### Sửa REWRITE.md

Dùng chung cho Đợt 5 và Đợt F. Số dòng theo `docs/REWRITE.md` ở aade22d (524 dòng). Đã đối chiếu và thấy đúng: REWRITE:130 (mốc ferra 1407b25) và :142 (không hạng mục nào chặn đợt 1).

| REWRITE | Sai hoặc thiếu | Sửa thành |
|---|---|---|
| :43 (hàng 8) | Ghi "Profile chỉ bật khi đặt biến môi trường `FERBROWSER_PROFILE`". Trên Windows đặt biến cũng không có tác dụng: `net_env` đọc `/proc/self/environ` nên luôn ra "" (`src/net.fer:1154-1175`). Cùng lỗi: proxy (:1045-1047), `FERBROWSER_NO_H2` (:1062), `FB_NETTRACE` (:1292) | Thêm: "Trên Windows mọi biến đọc qua `net_env` đều không có tác dụng. Sửa bằng `std::env::var` (F.10); trước đó shell đọc bằng `win_env_w` (`shell-windows/src/win32.fer:1553-1567`)." |
| :102 | Trích `LB:Libraries/LibWebView/Process.cpp:465-470`: chỉ có đoạn tạo pipe và handle kế thừa. Thiếu lý do cần broker (:464) và chỗ đăng ký broker (:476-481) | Trích `:463-481`. Thêm: FerBrowser không cần broker. Handle có trước khi spawn thì cho con kế thừa (F.1b `spawn_argv_keep`); handle tạo sau thì dùng `duplicate_to` (F.2), hoặc `DuplicateHandle` qua `win_call` |
| :126 | Trích `LB:Services/WebContent/DevToolsDebugger.cpp` cho console và DOM inspector. File này là JS debugger (43 chỗ "breakpoint") | Giữ `LB:Documentation/DevTools.md`. Thay file kia bằng cặp đã dùng ở :340: `LB:Libraries/LibDevTools/Actors/`, `LB:Libraries/LibDevTools/DevToolsDelegate.h:40-202` |
| :134 | Cột đề xuất thiếu `wait`, `id`, `exit` và việc tắt kế thừa socket. Trên Windows `id` trả -1, `exit` chỉ `ret` (`FE:src/elf.rs:13182-13206`); socket tạo ra kế thừa được (:9718, :9903) | "F.1a: `spawn_argv`, `wait`, `try_wait`, `kill`, `id`, `exit`. F.1b: `std::io::pipe`, `spawn_argv_keep`, socket không kế thừa." |
| :135 | Đề xuất còn để ngỏ "`std::shm` hoặc `std::os::windows`" | Chốt `std::os::windows::mapping_create`, `map_view`, `unmap_view`, `duplicate_to` (F.2), chỉ có trên Windows. Đọc ghi vùng map bằng con trỏ thô (`FE:docs/SPEC.md:126-160`) |
| :137 | Cột hiện trạng thiếu: `Option<Struct>` là một slot nên đã qua kênh được (`FE:src/typecheck.rs:735-800`). Cột thứ 3 đề xuất từ đợt 3 tuần tự hóa thành `Vec<u8>`, nhưng mỗi byte chiếm một slot 8 byte (`FE:src/elf.rs:13515-13523`) | Hiện trạng: "Gửi được `Option<Struct>`". Đề xuất: "F.5a khóa bằng test và ghi SPEC". Cách lách: tuần tự hóa vào `String`, không dùng `Vec<u8>` |
| :138 | Đề xuất "`select` N kênh". `select` hiện là vòng poll 1 ms (`FE:src/elf.rs:7443-7452`), mở rộng ra N kênh không đáng | "Không làm `select` N kênh: mỗi nguồn giữ một `tx.clone()` và gửi message có tag (F.3b, `FE:docs/SPEC.md:556`). Chờ handle: `std::os::windows::wait_any`, `event_create`, `event_set` (F.3a)." |
| :139 | Cột hiện trạng thiếu: `asm!` đã có `lock add`, `xchg` (`FE:src/elf.rs:15060-15066`, :15383-15392), chỉ thiếu `xadd`, `cmpxchg`. Đề xuất `atomic_load/store(addr)` không cần: load/store 8 byte thẳng hàng vốn nguyên tử trên x86-64 (`win_poke_u64`, `shell-windows/src/win32.fer:113-118`) | "`fetch_add`, `fetch_sub` (F.4a); `xadd`, `cmpxchg` trong `asm!` (F.4b)." |
| :140 | Cột đợt ghi "Đợt 4 mới cần". Đợt 5 cũng cần: devtools nghe `127.0.0.1:6000` (5.13). Chưa có cách lách | Cột đợt: "Đợt 4, 5". Đề xuất: thêm "(F.6)". Lách: socket chặn có timeout (`src/net.fer:2032-2037`), hoặc một luồng riêng chỉ để accept và đọc |
| Sau :140 | Bảng thiếu 4 hạng mục FerBrowser cần | Thêm 4 hàng. (1) Biến môi trường: chưa có `std::env::var`; Đợt 4; F.10; lách bằng `win_env_w` (`shell-windows/src/win32.fer:1553-1567`). (2) Xóa, đổi tên file: `remove_file`/`remove_dir` luôn trả Err trên Windows (`FE:src/elf.rs:14369-14377`, :14432-14440), chưa có `rename`; Đợt 4; F.8; lách bằng `DeleteFileW` qua `win_call` và tên file theo số thế hệ. (3) `Vec` của struct: `Vec` không nhận struct hay `Box` (`FE:src/ir.rs:1810-1851`); Đợt 1, 2, 5; F.5b (tùy chọn); lách bằng mảng song song. (4) Socket làm payload của `Option`/`Result`: chưa nhận (`FE:src/ir.rs:1686-1701`); Đợt 4; F.5c (tùy chọn); lách bằng kênh pool (`src/net.fer:1036-1038`, comment :1287-1289) |
| :274 | "Khi mở thì nén lại" cần thay file an toàn (ghi file mới rồi đổi tên), mà Ferra chưa có `rename`, và trên Windows chưa xóa được file | Thêm: "Nén dùng `std::fs::rename` (F.8). Trước F.8: ghi thế hệ mới `storage/<origin-hash>.<n>.log`, lúc mở đọc file có `n` lớn nhất, xóa file cũ bằng `DeleteFileW` qua `win_call`." |
| :317 | Trích `:228-279` cho danh sách tính năng luôn chặn. Danh sách đủ 6 tính năng nằm ở :228-261. :266-270 là chuyện khác: còn request mạng đang chờ (fetch, XHR). :271-279 là tính năng "sticky", chỉ chặn khi trang có `no-store` | Trích `:228-261`. Thêm: "Request mạng đang chờ cũng chặn (`:266-270`); FerBrowser báo bằng `BF_FETCH`." |
| :323 | `BfcacheEligibility` gửi lúc commit và không có trong bảng IPC (:437-469). Lý do chặn đổi được sau commit (gắn listener, mở XHR), nên phải tính lúc `Freeze` | Bỏ `BfcacheEligibility`. Renderer trả `Frozen{ok, reasons}` khi nhận `Freeze` (5.1–5.3). Bit phía renderer: `BF_UNLOAD=1`; `BF_OPENER=4`, `BF_SOCKET=8` để dự trữ (`window.opener` luôn null, `src/webdom.fer:1819-1821`; chưa có WebSocket); `BF_FETCH=16` (XHR đang chờ; `fetch()` chạy đồng bộ, `src/webhost.fer:4349`); `BF_NOT_LOADED=32` (`ready_state < 2`, chặt hơn "chưa xong DOMContentLoaded"). Bit phía host: `BF_NO_STORE=2` (byte `no_store` của 102) và các bit 64–4096 (5.4) |
| :327 | Ghi "Renderer phải ack trong **3 s**" (`:25-27`). 3 s chỉ có hiệu lực khi bật feature `kBackForwardCacheEntryTimeout`; tắt thì `GetBackForwardCacheEntryTimeout` trả `TimeDelta::Max()` (`:29-35`). Bản ASAN dùng 12 s | Thêm: "khi bật `kBackForwardCacheEntryTimeout` (`:29-35`)". Mặc định của feature: chưa kiểm (chromium-docs không có file features). FerBrowser vẫn giữ 3 s (:333) |
| :330 | `local_frame.cc:1356-1372` dừng trước chỗ đuổi trang | `:1356-1395`; lệnh đuổi ở :1384-1386 |
| Giữa :335 và :337 | Phần Đợt 5 không có đoạn nào cho cô lập theo site, dù cổng :346 đòi iframe khác site chạy ở renderer khác. Dòng tùy chọn :343 đứng lẻ sau devtools | Thêm đoạn **Cô lập theo site.** Hiện trạng: iframe chỉ vẽ nhãn placeholder (`src/paint.fer:161-166`); `postMessage` là no-op (mã 91, `src/webhost.fer:1761-1762`, :4864-4866). Tóm tắt 5.6–5.11: `cmp_site`, `DL_SUBFRAME` và `FrameSync`, `FrameTree`, hợp thành, định tuyến input, proxy `contentWindow`/`parent`/`top`, postMessage qua host. Chuyển :343 vào đoạn này (5.12a/b) |
| :341, :455 | :341 chỉ nêu 4 message, không có kind. Bảng :437-469 không có message nào của Đợt 5. Hàng 102 (:455) thiếu cờ `no_store` mà bfcache cần | Đưa đủ kind 40–47 và 140–147 của bảng 5.1 vào bảng :437-469 (40 `Freeze` … 47 `GetDomTree`; 140 `Frozen` … 147 `DomMutated`). Hàng 102 thêm `no_store u8` ở cuối payload |
| :344-347 | Cổng chỉ có 3 ý, không có cách đo và không có cổng hồi quy | Thêm cổng 4: test cũ vẫn pass, first-paint chậm không quá 5%. Ghi các mốc log để đo: `bf-restore-start`, `bf-restore-present`, `frame-attach`, `frame-crash`, `dt-*`, `sandbox-*`, `title`. Cách đo ở mục Cổng của Đợt 5 |
| Sau :347 | Không có task sandbox, dù :524 có nhắc | Thêm tùy chọn 5.17a: job object (`CreateJobObjectW`, `SetInformationJobObject`, `AssignProcessToJobObject`, `ResumeThread`; kernel32 qua `win_dll_fn`). 5.17b: restricted token (`OpenProcessToken`, `CreateRestrictedToken`, `SetTokenInformation`, `CreateProcessAsUserW`; advapi32 qua `win_dll_fn`). Cờ `--disable-sandbox` |
| :368 | Danh sách resolve thiếu `DuplicateHandle`. Cần khi trao cho renderer một handle tạo sau lúc spawn, ví dụ shm và event của route iframe (5.12b) | Thêm `DuplicateHandle` (chưa có trong `shell-windows/src/win32.fer`), dùng tới khi có F.2. Ghi thêm: `WriteFile` (:1146), `ReadFile` (:1583), `WaitForSingleObject` (:1177) đã resolve sẵn |
| :419 | "Đợt 1 dùng `Vec<Box<Tab>>` nếu trình biên dịch nhận": không nhận. `Box` chỉ nhận i32, bool, fn (`FE:src/ir.rs:1784-1804`); `Vec` không nhận `Box` hay struct (:1810-1851) | Bỏ nhánh `Vec<Box<Tab>>`, dùng thẳng mảng song song theo `MAX_TABS = 8`. `Vec<Tab>` thật là F.5b (tùy chọn) |
| :524 | Nhắc `LB:Services/RendererSandboxWindows.cpp` như mẫu sandbox. File chỉ 25 dòng, gọi `Sandbox::enter` (:22) của LibSandbox; bản clone không có `Libraries/LibSandbox` | Trích thêm `LB:Documentation/ProcessArchitecture.md:128-134`, :136 (token, job, mức integrity). Ghi bản clone không có LibSandbox. Thiết kế ở 5.17a/b |

---

# Kế hoạch thi công Đợt J (engine JS: mảng đặc, bảng băm thuộc tính, bytecode VM, async thật)

Viết 24/12/2026 trên main `c5a833c`. Tham chiếu QuickJS `6daaa0f` (16/12/2026, MIT) clone ở `browser-refs/quickjs`, ký hiệu `QJ:quickjs.c:<dòng>`. Chạy song song với Đợt 2–5: chỉ đụng `src/js*.fer` và hai file mới `src/jsbc.fer`, `src/jsvm.fer`. Giữ nguyên chữ ký `js_run`, `js_call`, `js_run_microtasks`, `js_collect` mà `webhost.fer` và Đợt 2 gọi.

## Vì sao có đợt này

Đo 24/12 (mỗi trang chạy một lần, cửa sổ ẩn, bản build từ `c5a833c`): HTML của youtube.com về trong 0.44 s nhưng `load` tới 7.7 s. ivivu.com 0.39 s nhưng `load` tới 22.2 s. Trên ivivu, `main-6KP9QECX.js` (Angular), `beacon.min.js` và các listener `DOMContentLoaded`/`readystatechange` đều dừng vì "Script step limit exceeded" (`jsinterp.fer:13-27`, giới hạn 200M bước ở `js.fer:560` cộng deadline thời gian). Đợt 2 cho vẽ sớm hơn nhưng không làm script chạy nhanh hơn. Không đợt nào trong kế hoạch xử lý tốc độ JS.

## Không port nguyên engine khác

- **Boa (Rust):** dựng trên `Gc<T>`, `Rc<RefCell>`, `Box<dyn Trait>`. Ferra 4.11 không có GC, `Box<dyn Trait>` hay `Vec<Box<T>>`, và có lỗi gán qua field lồng (R1), nên gần như phải viết lại từng file. Phần lớn số dòng của Boa là thư viện chuẩn, mà FerBrowser đã có (18 983 dòng `src/js*.fer`).
- **Nhúng QuickJS (C):** không được. Ferra tự xuất PE/ELF, không có linker ngoài và không có C FFI.
- **Chọn:** giữ parser `jsparse.fer`, `JsVal`, arena đối tượng và toàn bộ builtins. Thay phần thực thi theo **thiết kế** của QuickJS: mảng đặc, tra thuộc tính bằng băm, phân giải biến lúc biên dịch, bytecode và VM dạng stack, frame lưu lại được để làm generator/async. QuickJS viết kiểu mảng struct và chỉ số, gần với kiểu SoA của Ferra.

## Hiện trạng code (đã mở xem)

| Chỗ | File:dòng | Đang làm | Vấn đề |
|---|---|---|---|
| Giá trị | `js.fer:33-37` `JsVal {k, n, o}` | k: 0 undef, 1 null, 2 bool, 3 num, 4 str, 5 obj, 6 sym | Giữ nguyên |
| Arena đối tượng | `js.fer:188-281` `JsVm` (`o_*`, `p_*`, `en_*`, `a_*`, `arg_*`) | SoA | Giữ; thêm cột |
| Tra thuộc tính | `js.fer:738-745` `js_prop_find` | Duyệt danh sách liên kết `o_first_prop`/`p_next` | O(số thuộc tính) mỗi lần đọc/ghi |
| Phần tử mảng | `js.fer:1386-1389` `js_index_name` | `arr[i]` = `format!("{}", i)` + intern HashMap + duyệt danh sách | Mảng n phần tử: mỗi truy cập O(n) và cấp phát chuỗi; vòng lặp trên mảng thành O(n²) |
| Biến | `jsinterp.fer:28-99` `js_env_lookup`, `js_get_var`, `js_set_var` | Env là đối tượng (`en_obj`), tra theo tên qua chuỗi env | Mỗi lần đọc biến đi qua nhiều danh sách liên kết |
| Thực thi | `jsinterp.fer:1465` `js_exec_stmt`, `:1951` `js_eval` | Duyệt cây đệ quy, cờ `vm.flow` cho return/throw/break | Đệ quy Ferra, không dừng giữa chừng được |
| Bước/deadline | `jsinterp.fer:13-27` `js_step` | Mỗi node +1 bước; xem đồng hồ mỗi 4096 bước | Giữ ý nghĩa trong VM |
| Async | `jsinterp.fer:2178`, `:2192` | `await` promise đang chờ thì ném TypeError | Cần frame lưu được |
| Generator | `jsinterp.fer:2196`, `jsbuiltin3.fer:1965` | `next()` ném TypeError | Như trên |
| Microtask | `jsinterp.fer:1311` `js_run_microtasks`; gọi từ `webhost.fer:3914` | Hàng `vm.mq` | Giữ chữ ký |
| GC | `js.fer:2026` `js_collect`; gốc `:2179-2187` | Mark-sweep trên arena | Thêm gốc: stack VM, frame, frame đã lưu, ô closure |
| Phạm vi thay đổi | `o_first_prop` 19 chỗ, `p_next` 18, `js_prop_find` 23, `en_obj` 18, `js_index_name` 42 | Lưu trữ thuộc tính gói gọn trong vài hàm | J1 và J2 đổi được mà không đụng builtins |

## Thứ tự

Hai nửa, nửa đầu giao được riêng:
- **J-a (J0–J2, ≈ 56 h):** đo, mảng đặc, bảng băm thuộc tính. Không đụng interpreter. Kỳ vọng thắng lớn nhất trên code thật (Angular, bundle webpack), vì mảng và đối tượng nhiều thuộc tính đang tốn O(n) mỗi truy cập.
- **J-b (J3–J9, ≈ 252 h):** phân giải biến, bytecode, VM, generator/async thật, chuyển mặc định.

| Task | Nội dung | Giờ | Phụ thuộc |
|---|---|---|---|
| J0 | Đo: profiler, bộ bench, bộ test hồi quy, spike `match` | 16 | — |
| J1 | Mảng đặc | 24 | J0 |
| J2 | Bảng băm thuộc tính | 16 | J0 |
| J3 | Phân giải biến lúc biên dịch | 24 | J0 |
| J4 | Định dạng bytecode, compiler lõi | 60 | J3 |
| J5 | Compiler phần còn lại: class, destructuring, spread, template, optional chain, super, with/eval | 40 | J4 |
| J6 | VM: vòng chạy, frame, gọi hàm, ngoại lệ | 60 | J4 |
| J7 | Generator, async, async generator, for-await | 32 | J6 |
| J8 | GC cho VM | 12 | J6 |
| J9 | Chạy song song hai engine, chuyển mặc định, gỡ tree-walker | 16 | J5, J7, J8 |
| J10 | Cổng đo | 8 | J9 |
| **Tổng** | | **308** | |

Đường găng: J0 → J3 → J4 → J6 → J7 → J9 → J10 = 16+24+60+60+32+16+8 = **216 h**. J1, J2 chạy song song với J3. J5 (compiler) chạy song song với J6 (VM), hai người khác nhau.

## Quy tắc riêng của đợt

- **JR1.** Áp R1, R2 (tiền tố mới: `jbc_*` compiler, `jvm_*` VM, `jel_*` mảng đặc, `jph_*` bảng băm), R8.
- **JR2.** Trạng thái VM nằm thẳng trên `JsVm` dưới dạng cột `Vec` (frame, stack giá trị, ô closure). Không struct lồng có scalar (R1).
- **JR3.** Không đệ quy Ferra cho lời gọi JS→JS trong VM. Native gọi ngược JS (callback của `Array.prototype.map`, getter, `then`) thì vào lại `jvm_run` với một mốc biên (`fr_boundary`). Đó là đệ quy duy nhất, giống `JS_CallInternal` của QuickJS.
- **JR4.** Cờ `vm.use_bc` (mặc định `false` tới J9). Khi tắt, mọi thứ chạy như cũ. Mọi test hiện có phải pass ở cả hai chế độ từ J6 trở đi.
- **JR5.** `js_step` giữ nguyên ý nghĩa: VM cộng bước ở lệnh nhảy lùi, lời gọi hàm, và mỗi 64 lệnh, để deadline và giới hạn bước vẫn chặn được vòng lặp vô hạn.

## Task

### J0. Đo (16 h)
- **File:** `src/js.fer` (bộ đếm), `tests/js-bench/` (mới), `src/jstest.fer` hoặc `tests/js-suite/` (mới), script `tests/js-bench/run.ps1`.
- **Thiết kế:**
  1. Profiler bật bằng biến môi trường `FERB_JSPROF=1`: đếm số lần chạy theo `a_kind`, số lần gọi `js_prop_find` cùng tổng độ dài chuỗi đã duyệt, số lần gọi `js_index_name`, thời gian mỗi script. In một dòng `ferbrowser: jsprof …` (R3) khi script xong.
  2. Bộ bench: chép `QJ:tests/microbench.js` (MIT, giữ header bản quyền), bỏ phần cần `std`/`os`, đổi bộ đếm giờ sang `Date.now()`. Thêm fixture `main-6KP9QECX.js` của ivivu và một bundle của youtube (lưu trong `tests/fixtures/js/`, ghi nguồn và ngày tải) chạy với DOM giả tối thiểu, hoặc đo qua tải trang thật bằng mốc `mark`.
  3. Bộ hồi quy: chạy `QJ:tests/test_language.js`, `test_closure.js`, `test_loop.js`, `test_builtin.js` qua `assert.js`. Ghi số test pass của tree-walker vào `tests/js-suite/BASELINE.md`. test262 đầy đủ để tùy chọn (repo rất lớn).
  4. Spike 2 h: vòng 10⁸ lần `match op { 0 => …, … 119 => … }` so với chuỗi `if`. Ghi kết quả. Nếu `match` chậm hơn `if` lồng hai cấp thì J6 chia opcode theo nhóm 16.
- **Xong khi:** có `BASELINE.md` gồm thời gian từng bench, số test pass, top 10 `a_kind`, và tỉ lệ thời gian nằm trong tra thuộc tính và mảng trên fixture ivivu.

### J1. Mảng đặc (24 h)
- **File:** `src/js.fer`, `src/jsbuiltins.fer` (đường nhanh `push`, `pop`, `slice`, `splice`, `indexOf`, `forEach`, `map`, `filter`, `join`, `sort`), `src/jsinterp.fer` (truy cập `a[i]`), `src/jsclone.fer`.
- **Thiết kế:** arena phần tử `el_k: Vec<i32>`, `el_n: Vec<f64>`, `el_o: Vec<i32>` cấp theo khe (base, cap) giống `ab_base`/`ab_cap`. Cột mới trên đối tượng: `o_el_base`, `o_el_cap` (-1 = không đặc). Mảng tạo ra ở dạng đặc. Đọc/ghi chỉ số nguyên `0 <= i < len` đi thẳng vào arena. Ghi `i == len` thì push, đầy thì cấp khe gấp đôi rồi chép. Chuyển về dạng thuộc tính (một lần, không quay lại) khi: ghi `i > len + 1024`, `defineProperty` với cờ khác mặc định hoặc accessor trên chỉ số, `delete` không ở cuối, `Object.freeze`/`seal`/`preventExtensions`. Lỗ (hole) giữ bằng `el_k = -2`. Thứ tự liệt kê: chỉ số trước rồi thuộc tính khác (đúng spec).
- **Tham chiếu:** `QJ:quickjs.c:1020` (`fast_array`), `:9546` `convert_fast_array_to_array`, `:9871` `expand_fast_array`, `:9888` `add_fast_array_element`, `:10563` nhánh `generic_array`.
- **Test:** bench mảng trong microbench; test mảng thưa, `length = 0`, `delete a[0]`, `Object.defineProperty(a, 1, {get})`, `for…in` và `Object.keys` giữ thứ tự, GC dọn khe (cấp/giải phóng 10⁵ mảng không tăng `el_k.len()` mãi).
- **Xong khi:** mọi test cũ pass; bench `array_read`, `array_write`, `array_push` nhanh hơn J0 ít nhất 10 lần (mục tiêu, sửa theo số J0).
- **Rủi ro:** code builtins đọc phần tử qua `js_get(obj, js_index_name(i))` vẫn đúng nhưng chậm. Chỉ sửa 10 hàm nóng nhất theo profiler, phần còn lại đi đường chung.

### J2. Bảng băm thuộc tính (16 h)
- **File:** `src/js.fer` (`js_prop_find`, `js_prop_define`, xóa thuộc tính, `js_collect`).
- **Thiết kế:** một bảng băm địa chỉ mở dùng chung cho cả VM: `ph_obj`, `ph_name`, `ph_prop: Vec<i32>`, kích thước lũy thừa 2, dò tuyến tính, xóa bằng tombstone, nhân đôi khi đầy 50%. Chỉ đối tượng có hơn 8 thuộc tính mới vào bảng (cờ `o_flags` bit 256). Danh sách liên kết giữ nguyên để liệt kê đúng thứ tự chèn. Không dùng `HashMap<i64,i32>` của std (chưa kiểm hiệu năng và kiểu khóa); tự viết khoảng 80 dòng trên `Vec<i32>`. ponytail: chưa có shape và inline cache; thêm sau J10 nếu profiler còn thấy tra thuộc tính nằm top 3.
- **Tham chiếu:** `QJ:quickjs.c:991` `struct JSShape` (bảng băm trong shape), `:6339-6380` `find_own_property`, `:5553` `resize_properties`.
- **Test:** đối tượng 10⁴ thuộc tính đọc/ghi/xóa, liệt kê đúng thứ tự, GC dọn dòng của đối tượng chết.
- **Xong khi:** bench `prop_read`/`global_read` nhanh hơn J0 ít nhất 3 lần; chạy lại fixture ivivu và ghi thời gian vào `BASELINE.md`.

### J3. Phân giải biến lúc biên dịch (24 h)
- **File:** `src/jsbc.fer` (mới).
- **Thiết kế:** một lượt duyệt AST cho từng hàm. Khai báo `var`/`let`/`const`/`function`/`class`/tham số, đánh dấu biến bị closure bắt. Biến không bị bắt → khe local trong frame (`OP_get_loc n`). Biến bị bắt → ô trong arena `cv_k/cv_n/cv_o` (`OP_get_var_ref n`); closure giữ danh sách id ô. Có `with`, `eval` trực tiếp, hoặc `arguments` ở chế độ sloppy có mapped arguments → hàm đó (và các hàm cha của eval) giữ tra theo tên qua env cũ (`OP_get_var name`). Biến toàn cục vẫn là thuộc tính của global object (tra theo tên, nhanh nhờ J2). TDZ của `let`/`const`: giá trị đặc biệt `k = -3`, đọc thì ném ReferenceError.
- **Tham chiếu:** `QJ:quickjs.c:35627` `resolve_variables`, `:17973` `js_closure2`, `:456` `JSVarRef`.
- **Test:** `QJ:tests/test_closure.js`; closure trong vòng `for (let …)` (mỗi vòng một ô mới); `eval("x")` thấy biến local; `with`.
- **Xong khi:** in được bảng khe/ô cho mọi hàm trong fixture ivivu mà không lỗi.

### J4. Bytecode và compiler lõi (60 h)
- **File:** `src/jsbc.fer`.
- **Thiết kế:** bytecode là `Vec<u8>` phẳng trong arena hàm (`fb_code_base`, `fb_code_len`, `fb_consts_*`, `fb_nlocals`, `fb_stack_size`, `fb_ex_*` bảng ngoại lệ). Biên dịch lười: hàm chỉ biên dịch lần đầu được gọi (`o_fn` vẫn trỏ AST; thêm `o_bc` = -1 tới khi biên dịch). Tập lệnh lấy từ `QJ:quickjs-opcode.h`, bỏ phần không cần, còn khoảng 120 lệnh: hằng, local, var ref, global, get/put field và element, toán tử, so sánh, nhảy, call/new/return, throw, try (bảng `fb_ex_start/end/handler/depth`), typeof, delete, in, instanceof, object/array literal. Nhảy ghi nhãn rồi vá sau. Tính độ sâu stack tối đa cho mỗi hàm.
- **Phạm vi J4:** biểu thức, câu lệnh điều khiển (if, for, while, do, switch, break/continue có nhãn, return, throw, try/catch/finally), hàm, arrow, đối tượng, mảng. Phần còn lại là J5.
- **Tham chiếu:** `QJ:quickjs.c:24720` `emit_op`, `:36242` `resolve_labels`, `:36107` `find_jump_target`, `:37160` `ss_check`, `:37505` `js_create_function`, `:695` `JSFunctionBytecode`.
- **Test:** trình in bytecode (`FERB_JSDIS=1`) cho từng loại câu lệnh; so tên lệnh với một file golden nhỏ.
- **Xong khi:** biên dịch được mọi hàm trong `test_language.js`, `test_loop.js` và fixture ivivu (gặp node chưa hỗ trợ thì cả hàm rơi về tree-walker, ghi log `jsbc-fallback kind=`).

### J5. Compiler phần còn lại (40 h)
- **Phạm vi:** class (field, private `#x`, static, getter/setter, `super`, derived constructor, TDZ của `this`), destructuring (đối tượng, mảng, mặc định, rest), spread trong lời gọi, mảng và đối tượng, template và tagged template, optional chaining `?.`, `??`, `??=`, `||=`, `&&=`, `for…in`, `for…of`, label, `with` và `eval` theo J3, module (`import`/`export` đi qua `jsmodule.fer`).
- **Tham chiếu:** phần `js_parse_*` tương ứng trong `QJ:quickjs.c` (khoảng dòng 24700–38600).
- **Xong khi:** đếm `jsbc-fallback` = 0 trên mọi file trong bộ hồi quy và hai fixture.

### J6. VM (60 h)
- **File:** `src/jsvm.fer`.
- **Thiết kế:** stack giá trị dùng chung ba cột `vs_k`, `vs_n`, `vs_o` (là gốc GC). Frame là các cột `fr_fn`, `fr_pc`, `fr_sp`, `fr_base`, `fr_this_*`, `fr_newtarget`, `fr_boundary`. Lời gọi JS→JS đẩy frame mới, không đệ quy Ferra (JR3). Native vẫn qua dispatch id hiện có (`jsbuiltins`, `jshost` ≥ 100000), đọc tham số qua `arg_k/arg_n/arg_o` như cũ. Ngoại lệ: tìm handler trong bảng `fb_ex_*` của frame hiện tại, không có thì bỏ frame và tìm tiếp, tới `fr_boundary` thì trả về native gọi mình với `vm.flow = JS_F_THROW` để code builtins cũ vẫn chạy đúng. `js_call` khi `use_bc` bật và hàm đã có bytecode thì vào `jvm_run`.
- **Tham chiếu:** `QJ:quickjs.c:18460` `JS_CallInternal`, `:19249` `OP_get_loc`, `:19345` `OP_get_var_ref`, `:19999` `OP_get_field`, `:413` `JSStackFrame`.
- **Test:** toàn bộ test cũ và bộ hồi quy với `use_bc = true`; gọi đệ quy sâu 10⁴ cấp không tràn stack Ferra; callback từ `Array.prototype.sort` ném lỗi thì ra đúng `catch`.
- **Xong khi:** số test pass của bộ hồi quy ở chế độ VM không thấp hơn `BASELINE.md`.
- **Rủi ro:** codegen Ferra cho hàm rất lớn (một `match` 120 nhánh). Cách lùi theo spike J0: chia nhóm lệnh thành hàm con.

### J7. Generator và async thật (32 h)
- **Thiết kế:** đối tượng generator giữ trạng thái (0 chưa chạy, 1 treo ở yield, 2 đang chạy, 3 xong) và một khe trong arena frame đã lưu: chép đoạn `vs_*` từ `fr_base` tới `fr_sp`, cùng `pc` và local. `next(v)`/`throw(e)`/`return(v)` chép ngược vào stack và chạy tiếp. Async function = generator nội bộ cộng promise: `await p` treo frame, gắn reaction lên `p` qua `js_promise_then` (`jsinterp.fer:1293`); microtask gọi resume. Async generator có hàng request theo spec. Gỡ các lỗi "not supported" ở `jsinterp.fer:2178`, `:2192`, `:2196` và `jsbuiltin3.fer:1965` (khi `use_bc` tắt thì giữ nguyên).
- **Tham chiếu:** `QJ:quickjs.c:796` `JSAsyncFunctionState`, `:21731` `async_func_init`, `:21789` `async_func_resume`, `:21430` `OP_await`, `:21433` `OP_yield`, `:21443` `OP_initial_yield`, `:21915` `js_generator_next`, `:22157` `js_async_function_call`, `:22406` `js_async_generator_resume_next`, `:22544` `js_async_generator_next`.
- **Test:** `await` một `setTimeout` bọc trong promise (trang mới `tests/pages/await.html`); `for await`; generator vô hạn lấy 5 phần tử; `try/finally` quanh `yield` khi gọi `return()`; thứ tự microtask so với Chrome trên 10 đoạn mẫu.
- **Xong khi:** các test trên pass và trang `await.html` ghi đúng chuỗi log như Chrome.

### J8. GC cho VM (12 h)
- **File:** `src/js.fer` (`js_collect` dòng 2026).
- **Thiết kế:** thêm gốc: `vs_*` tới `sp` hiện tại, `fr_this_*`, frame đã lưu của generator còn sống, ô closure được closure sống trỏ tới, hằng của bytecode. Dọn khe frame đã lưu và ô closure không còn ai trỏ. GC chỉ chạy ở điểm an toàn (lời gọi, lệnh nhảy lùi), không giữa một lệnh.
- **Test:** tạo 10⁶ closure và generator trong vòng lặp, bộ nhớ ổn định; chạy GC ép buộc mỗi 1000 lệnh trên cả bộ hồi quy (`FERB_JSGC_STRESS=1`) mà không sai.

### J9. Chuyển mặc định (16 h)
- **Thiết kế:** chế độ so sánh `FERB_JSDUAL=1` chạy mỗi script test trên cả hai engine và so kết quả cùng log console. Sau khi cổng J10 đạt: `use_bc = true` mặc định. Tree-walker giữ một bản phát hành làm cách lùi (`FERB_JSTREE=1`), bản sau gỡ `js_exec_*`/`js_eval*` (khoảng 2 500 dòng `jsinterp.fer`). Phần env, promise và microtask ở đầu `jsinterp.fer` giữ lại.
- **Xong khi:** `ferra test` 221/221 (gốc) và 43/43 (shell-windows) với `use_bc` mặc định; FerOS vẫn build.

### J10. Cổng đo (8 h)
Ghi kết quả vào `tests/js-bench/RESULTS.md`, so với `BASELINE.md`:
1. **Hồi quy:** `ferra test` pass hết; bộ hồi quy QuickJS không ít test pass hơn baseline.
2. **Tốc độ (mục tiêu, sửa theo số J0):** microbench trung bình nhanh hơn J0 ít nhất 10 lần; không bench nào chậm hơn.
3. **Trang thật:** ivivu.com và youtube.com không còn dòng "Script step limit exceeded" hay "script time limit exceeded" ở script của trang; `load` của ivivu dưới 8 s (24/12 là 22.2 s), đo 3 lần lấy trung vị như Đợt 1.
4. **Async:** `tests/pages/await.html` đạt; không còn lỗi "not supported" về await/generator trong log của 5 trang ở `tests/pages/`.
5. **Bộ nhớ:** tải ivivu 5 lần liên tiếp, bộ nhớ renderer lần 5 không quá 1.2 lần lần 1.

## Rủi ro chung
- **Tốc độ codegen Ferra chưa đo cho vòng VM.** Ferra không có JIT; nếu spike J0 cho thấy `match` và truy cập `Vec` có kiểm biên quá chậm thì mục tiêu 10 lần có thể không đạt. Khi đó vẫn giữ J1 và J2 (lợi chắc chắn) và báo lại trước khi làm J4.
- **Lỗi gán lồng (R1).** Mọi cột mới nằm thẳng trên `JsVm`; hàm VM nhận `vm: &mut JsVm` và chỉ ghi `vm.x[i]` một cấp.
- **Hai engine lệch nhau trong lúc chuyển.** JR4 cùng chế độ `FERB_JSDUAL` giữ hai bên cùng kết quả cho tới J9.
- **Xung đột với Đợt 2.** Đợt 2 sửa `webhost.fer` (event loop, chạy script). Đợt J không sửa `webhost.fer`, chỉ giữ chữ ký các hàm Đợt 2 gọi. Nếu Đợt 2 cần hàm JS mới thì thêm vào `jshost.fer`.
