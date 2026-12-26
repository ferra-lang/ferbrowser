# J7 checkpoint (FerBrowser, nhánh dotJ/j7, base 01dd4aa)

## Mục tiêu
J7a: generator thật trong VM bytecode (initial_yield/yield/yield*, next/throw/return). J7b (async/await) chưa làm.

## Đã làm (J7a)
- jsop.fer: opcode mới 196 `gen_not_ret`; `yield_star` pop 3 push 1 (chạy lại sau mỗi lần resume).
- jsbcgen.fer: yield/yield* phát `yield; gen_not_ret L; [finally inline + ret]; L:`; nhánh return() chạy finally nội tuyến (lưu giá trị resume vào temp để row try giữ đúng độ sâu).
- jsvm.fer: bảng generator (gq_i/gq_tn/gs_*), `jvm_gen_op` (initial_yield/yield/yield*/gen_not_ret), `jvm_gen_resume` (state 0 chưa chạy/1 treo/2 đang chạy/3 xong), `jvm_gen_native` (next/throw/return), `jvm_gproto`; whitelist jvm_op_ok thêm 4 opcode.
- js.fer: GC mark/sweep generator (o_flags bit 1024, o_len = slot), gproto vào registry. jsinterp.fer: hàm generator có `prototype` kế thừa %GeneratorPrototype% khi use_bc. jsbuiltin3.fer: id 1930–1932 thay stub "not supported".
- jstest.fer: bỏ JOP_INITIAL_YIELD, JOP_YIELD, JOP_YIELD_STAR khỏi `j5ops`; thêm `jst_vm_generators` (15 ca).
- Tree-walker không có generator, nên test generator chỉ chạy bc với giá trị mong đợi viết tay (không so tree=bc được). use_bc tắt: không đổi.

## Kết quả đã kiểm
- `ferra test` gốc: 262 passed, 0 failed (`j7-ferra-test.log`); shell-windows 43/0.
- Suite tree vs --bc (`j7-suite-*`): closure 6/7=6/7, loop.patched 16/18=16/18, loop 16/18=16/18, builtin 2/20=2/20 (diff rỗng); language.patched tree 21/28, bc **22/28** (test_destructuring giờ qua ở bc; không thấp hơn mốc).
- Lần đầu chạy 10 suite song song, test_builtin bc bị "out of memory" (do song song); chạy lại riêng thì 2/20.

## Chưa làm / chưa kiểm
- cmp.ps1 / corebench (chưa chứng minh bench for-of/generator không chậm hơn J6d).
- J7b: opcode await, cờ async (64) trong jvm_row0, for-await, async generator, tests/pages/await.html, gỡ "not supported" khi use_bc.
- ponytail: chunk của slot generator không co lại (J8 dọn).

## Đường dẫn
worktree `fb-work/j7`, log thô `tests/js-suite/data/j7-*`.

## J7b checkpoint (3708cfe trở đi)
Đã làm:
- 0: attribution sửa → Opus 5.5, J7a hash mới `6fda5fd` (force-with-lease đã push).
- 1: async function chạy trong VM (`--bc`): INITIAL_YIELD tạo state kind 1 + promise; `await` = lưu frame, `js_promise_then` với native 1940/1941 (o_env = state); microtask resume; lỗi → reject. `jvm_row0` mở cờ async (64); `JOP_AWAIT` whitelisted; top-level/module await vẫn ở tree-walker. Tick đúng V8 (await = 1 tick).
- `jst_vm_async` 16 case (plain/promise/try-catch/lồng/method/arrow/class/loop/thenable/thứ tự) pass; `ferra test` 263 passed 0 failed (`data/j7-ferra-test.log`).
Chưa làm:
- 2: for-await + async generator (request queue, op ITER_ACLOSE/AWAIT_SWALLOW, await trong yield/return) — `JOP_GET_ITER_ASYNC/ITER_CALL_NEXT/ITER_RESULT` vẫn trong `j5ops` (fallback tree-walker). Layout dự kiến: gq_i[10] promise, [11] kind (0 gen,1 async fn,2 async gen), [12..13] queue head/tail. `yield*` trong async gen: bỏ qua (ponytail).
- 3: test for-await/asyncgen return()/10 snippet thứ tự V8.
- 4: tests/pages/await.html + file log Chrome.
- 5: cmp.ps1 72 bench → results-j7.txt, corebench, BASELINE §18, suite 5 file tuần tự, shell-windows.
Giới hạn hiện biết: hàm async rơi về tree-walker (do op không whitelist) vẫn lỗi "await of pending promise not supported".

### Cập nhật (task 4 xong)
- `tests/pages/await.html` + `await.expected-chrome.txt` (đọc từ Chrome headless của agent browser, 11 dòng). `jsrun page <html> --bc` (runner mới: chạy script trang trong VM bytecode, pump timer, in console) in đúng thứ tự Chrome: `data/j7-await-bc.log` diff rỗng. Không mở cửa sổ nào.
- Còn lại: task 2 (for-await/async gen), 3 (test for-await + 10 snippet), 5 (bench/suite/BASELINE §18). Worktree giữ nguyên.
