# J6d checkpoint 1 (nhánh `dotJ/j6d`, base `e0e2fca`, worktree `ferra-lang/fb-work/j6d`)

## Mục tiêu
Việc 1–6 của brief Tech Lead (template_cat → đo lại push/pop/prop_write → class/super trong VM → module → dvar/with/eval → đường nhanh put_field/put_elem/call_method/get_cap → results-j6d.txt + BASELINE §17).

## Đã xong và xác minh
1. **template_cat** (opcode 195, U16 n, pop n push 1): `jsop.fer` (const + jop_def + `jop_is_call` để cộng n vào pop), `jsbcgen.fer` `jg_template` (to_string mỗi phần thay thế, rồi một `template_cat n` nếu n ≥ 2; n > 65535 thì fallback), `jsvm.fer` (`jvm_gj5` nối một lượt bằng một buffer; whitelist `jvm_op_ok`). Tree-walker không đổi (đã nối một lượt).
   - Ca tree = bc trong `jst_vm_both_modes` (6 ca mới): nhiều phần/chuỗi rỗng/phần liền kề, thứ tự đánh giá, `toString` ném giữa chừng (phần sau không chạy), Symbol → TypeError, `toString` trả object → TypeError, template trong vòng lặp. `ferra test jst_vm_both_modes`: ok.
   - `cmp.ps1 -Rounds 5` string_template (ns): J6c bc 1500, tree 225, **bc J6d 150** (bc ≤ tree).
2. **Đo lại N lớn** (`tests/js-bench/corebench.ps1`, thêm `prop_write/array_push/array_pop` vào `core.js`; ms wall, trung vị 3 lần, 1 process/lần; thô `data/j6d-core1-array-prop.txt`):

| bench (N) | j6b bc | j6c bc | j6d bc | tree |
|---|---|---|---|---|
| array_push (4000×500) | 1625 | 1792 | 1859 | 4149 |
| array_pop (3000×500) | 1346 | 1360 | 1390 | 4144 |
| prop_write (1M×4) | 979 | 1097 | 1089 | 3553 |

   Kết luận: **không phải hồi quy ×2**; số vi bench 400→800 / 125→200 là lượng tử 1 ms. Chậm thật nhưng nhỏ: array_push +10%, prop_write +12% so với J6b, array_pop trong nhiễu (+1%). bc vẫn nhanh hơn tree 2,2–3,6×. Cả hai (put_field, call_method) nằm trong việc 5 → sửa ở đó, đo lại bằng cùng lệnh.

## Còn dở / chưa làm
- Việc 3: class/super trong VM (chưa đụng). `jvm_row0` đang từ chối hàm có cờ 16/64/128 và cha DYN/EVAL/WITH/ANC. Cần: define_class*, define_method, define_field_decl, call_static_block, push_this_chk, super_call(_spread), get/put_super_*; derived ctor (this TDZ, new.target, home object, field init). Ca tree = bc kể cả lỗi (this trước super, super 2 lần, extends null / không phải ctor). Khi xong bỏ khỏi `j5ops` trong `jst_vm_both_modes` (src/jstest.fer, dòng "let j5ops").
- Việc 4 (module, dvar/with/eval, delete_var), việc 5 (put_field/put_elem/call_method/get_cap), việc 6 (results-j6d.txt bằng `cmp.ps1` 4 chế độ + cột bc J6c → bc J6d, BASELINE §17 giữ §14–§16, `ferra test` gốc 261/0 + shell-windows 43/0, suite 5 file tree=--bc).

## Đường dẫn / lệnh
- Worktree `C:/Users/Nitro V 15/Desktop/Source/ferra-lang/fb-work/j6d`. Build runner: `cd tests/js-bench/runner && ferra build` → `target/jsrun.exe`. Test: `ferra test jst_vm_both_modes`.
- Binary tham chiếu (ngoài git): `fb-work/jsrun-j0wt.exe` (J0), `jsrun-j2wt.exe` (J2), `jsrun-j6b.exe`, `jsrun-j6c.exe` (bc J6c, cột so sánh).
- cmp.ps1: `-Modes "j0=<exe>,j2=<exe>,tree=<jsrun.exe>,bc=<jsrun.exe>|--bc,j6c=<exe>|--bc"`.
- Luật: khóa `ferra-lang/.ferra-build.lock` (mkdir/rmdir), không commit `ferra.lock`, không sửa webhost.fer.

## Checkpoint 2 (chưa sửa code class/super; chỉ đọc + ghi thiết kế)

Thứ tự mới (Tech Lead): việc 3 class/super → việc 5 (put_field/put_elem/call_method/get_cap, kéo array_push/prop_write về ≤ J6b, đo corebench.ps1) → việc 4 (module, dvar/with/eval, delete_var; không kịp thì để j5ops + ghi rõ) → việc 6 (cmp, results-j6d.txt, BASELINE §17, test cuối, dọn worktree).

### Thiết kế class/super trong VM (đã đọc, chưa code)
- Tree: ctor object có o_fn = NODE class (không phải node hàm), o_env = class_env, o_super = ctor cha, o_home = proto, flags 1+8+16 (+128 nếu derived), o_proto = ctor cha hoặc Function.prototype. `extends null` → proto_parent = -1; extends không callable → TypeError "Class extends value is not a constructor or null".
- Field instance do tree chạy từ AST (js_init_instance_fields → js_eval_class_field); ctor tìm bằng js_construct_class (derived mặc định chuyển tiếp args cho super rồi init field).
- Bytecode: define_class(_base) nhận ctor closure + heritage; define_field_decl nhận init closure từng field; phải ghi nhớ danh sách field trên ctor object để js_construct_class (tree) và jvm (bc) cùng chạy được → cần chỗ lưu (ví dụ bảng field-init theo ctor id) khi o_fn không phải AST.
- Lỗi phải khớp tree: "Super constructor may only be called once" (ReferenceError), "Super constructor is not callable" (TypeError), "Must call super constructor in derived class before accessing 'this'" (ReferenceError), "Derived constructors may only return object or undefined" (TypeError), "Class constructor X cannot be invoked without 'new'".
- jvm_row0 hiện từ chối flags 16/64/128 và cha DYN/EVAL/WITH/ANC; cần nới 16/128 khi làm xong, và thêm opcode vào jvm_op_ok.
- Mỗi opcode mới cần ca tree=bc trong jst_vm_both_modes (kể cả ca lỗi); bỏ opcode đã làm khỏi j5ops (~dòng 1556 jstest.fer).

### Chưa chạy
ferra test gốc 261, shell-windows 43, suite 5 file, cmp 72 bench.

### Ghi chú vận hành
start_thread bị từ chối (chỉ yêu cầu của người dùng mới mở thread riêng) → cần Tech Lead giao lại qua coordinate_bots thread "new", tiếp từ HEAD dotJ/j6d.

## Checkpoint 3 (việc 3 class/super XONG; việc 5/4/6 chưa làm)

### Đã làm (jsvm.fer, jsbcgen.fer, jsinterp.fer, jstest.fer)
- Opcode VM: push_this_chk, define_class/_base, define_method, define_field_decl, call_static_block, super_call(_spread), get/put_super_field/elem. Đã bỏ khỏi `j5ops`.
- Ctor class = closure ctor (o_bc = fb row); ctor mặc định = FUNC o_fn=-1, o_bc=-3 chạy bởi `jvm_dctor` (gọi từ js_call). Field instance lưu trong o_box_o của ctor (flag 256, GC root). Derived ctor: this TDZ = `st.tk == -1`.
- Hàm chứa class mà closure ctor/field không compile được → cả hàm cha về tree-walker (`jvm_cls_ok`).
- Codegen từ chối (về tree-walker): super() trong arrow; truy cập private `#x` (VM chưa có tra cứu hậu tố "#Class.x"); thêm SET_FN_NAME cho class ẩn danh gắn tên biến.
- Test: ~25 ca tree=bc mới trong `jst_vm_both_modes` (kể cả lỗi: this trước super, super 2 lần, extends null/5/{}, gọi không new, return 1 từ derived...). `ferra test` gốc: 261 passed / 0 failed.
- Lỗi có sẵn của tree-walker (không sửa): `() => super.m()` trong method ném "Super has no prototype".
- Giới hạn (ponytail trong jsvm.fer): toString class VM trả text ctor; arrow tạo trước super() rồi đọc this sau đó thấy TDZ; args super() tính trước khi kiểm "gọi một lần".

### Chưa làm
- Việc 5 fast path put_field/put_elem/call_method/get_cap + corebench (array_push ≤1625, prop_write ≤979 ms).
- Việc 4 module/dvar/with/eval/delete_var (còn trong j5ops).
- Việc 6: cmp.ps1 → results-j6d.txt, BASELINE §17, shell-windows 43/0, suite 5 file tree=--bc.

### Vận hành
Khóa build đã rmdir. Nhánh dotJ/j6d, worktree fb-work/j6d (giữ lại cho hội thoại sau).

## Kết thúc J6d (25/12, hội thoại 5)
Việc 1 (net_h2_headers_shape: chạy riêng ok, ferra test gốc 261/0), việc 2 (array_pop 1303 vs j6b 1429, nhiễu), việc 5, việc 6 xong: results-j6d.txt, BASELINE §17, log thô data/j6d-*. Việc 4 (module, dvar/with/eval, delete_var) bỏ qua theo Tech Lead, ghi §17.6 là J7+.
