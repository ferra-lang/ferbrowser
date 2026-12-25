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
