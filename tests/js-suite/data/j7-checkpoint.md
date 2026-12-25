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
