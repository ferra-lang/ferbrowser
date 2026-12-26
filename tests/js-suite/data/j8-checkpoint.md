# J8 checkpoint (GC cho VM)

## Mục tiêu
PLAN §J8: GC chạy giữa lúc VM chạy (điểm an toàn), cờ FERB_JSGC_STRESS, test bộ nhớ, BASELINE §19. Nhánh `dotJ/j8` (worktree fb-work/j8, base 908588a). Chưa push/merge.

## Quyết định
- Local Ferra của tree-walker/native/host không scan được -> dùng "born-sequence watermark": mỗi object/env có số thứ tự cấp phát (vx.ob/vx.eb). Mỗi lần vào VM (jvm_call, jvm_gen_exec, js_run_microtasks) đặt vx.wm = vx.seq; GC khi wm>=0 ghim mọi hàng sinh trước wm. Chỉ object sinh sau lần vào VM trong cùng cùng cuộc mới được thu.
- Điểm GC: jvm_run mỗi 64 bước (giữa 2 lệnh) khi alloc_since_gc > gc_lim; js_run_microtasks0 giữa các job. gc_lim = max(20000, live).
- Gốc: vs_k/vs_o đến sp, rt0..rt2 (fnobj/this/new.target frame đang chạy), fr_i (frame đã lưu), generator slot (jvm_gen_mark), hằng bytecode ck_o.
- Sửa lỗi cũ: js_collect_run truncate o_free/en_free trước sweep làm rò hàng -> bỏ.
- jvm_gen_compact: dồn chunk slot generator (J7 §18.5 ponytail).
- Cờ stress: net_env FERB_JSGC_STRESS (Linux) hoặc file `FERB_JSGC_STRESS` (byte đầu '1') trong cwd (Windows core không có env var). js_gc_stress_set(vm,bool).
- jvm_call/jvm_gen_exec/js_run_microtasks là wrapper (jvm_call_in/jvm_gen_exec0/js_run_microtasks0 là thân cũ).

## Đã xác minh (xong hết, xem BASELINE §19)
- 3 test bộ nhớ qua (data/j8-mem-numbers.txt).
- ferra test: root thường 267/0, root stress 267/0, shell thường 43/0, shell stress 43/0 (data/j8-ferra-test-*).
- Suite 5 file tree+bc bằng mốc J7 (data/j8-suite-*); await.html giống J7.
- Microbench: bc J8/J7 0,942, tree 0,985; ca lệch đã chạy lại (results-j8.txt).

## Việc dở
Không còn việc kỹ thuật; chờ Tech Lead duyệt/merge. Chưa push. Giới hạn xem BASELINE §19.6.
