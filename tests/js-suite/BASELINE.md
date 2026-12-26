# FerBrowser Đợt J — J0 BASELINE (tree-walker, base `e9dfee5`)

Đo 2026-12-24. Máy: Nitro V 15 (Windows host; Linux qua WSL `docker-desktop`, 12 CPU). Profiler: `FERB_JSPROF=1` (Linux) hoặc `js_prof_set(vm,true)` (Windows, core không đọc được env).
Công cụ: `tests/js-bench/runner` (`jsrun run|suite|page|load`), `tests/js-bench/run.ps1`. Số liệu thô: `tests/js-bench/results.txt`, `tests/js-bench/spike-results.txt`, `tests/js-suite/data/`.

## 1. Bench (microbench QuickJS, Windows host, ns/op, đồng hồ `Date.now()` độ phân giải 1 ms)
Đầy đủ 75 dòng ở `tests/js-bench/results.txt`. Tiêu biểu:

| test | ns/op | | test | ns/op |
|---|---|---|---|---|
| empty_loop | 500 | | func_call | 5 000 |
| int_arith | 2 000 | | func_closure_call | 4 000 |
| prop_read / write | 500 | | array_read | 40 000 |
| prop_create | 20 000 | | array_length_decr | 304 000 |
| global_read | 1 250 | | array_push | 4 000 |
| string_build1 | 46 000 | | sort_bench | 91 456 |
| map_set_int | 31 000 | | regexp_ascii | 50 000 |

- `array_*` tốn O(n) mỗi lần truy cập (chỉ số → `format!`+intern → duyệt danh sách thuộc tính): điểm nóng J1/J2.
- FAIL: `date_parse` ("Date.parse error for 0"), `bigint32/64/256_arith` ("BigInt operator is not supported").
- TIMEOUT >150 s: `string_build_large1`, `string_build_large2`.
- Chạy toàn bộ: 476 s.

## 2. Số test pass (QuickJS tests, mỗi `testX();` chạy trong VM mới)
| file | pass |
|---|---|
| test_language.js | **19/29** (fail: constructor, delete, class, template_skip, destructuring, argument_scope, optional_chaining, global_var_opt, number_literals `0x1.a`, using) |
| test_closure.js | **6/7** (fail: arrow_function) |
| test_loop.js | **0/18** (file gốc: cả 18 hỏng vì 1 dòng prelude `for(var k = 2 in {...})`, SyntaxError line 144). **`test_loop.patched.js` (bỏ đúng khối đó, xem §7): 16/18** |
| test_builtin.js | **2/20** (pass: enum, symbol; thiếu std/os, Float16Array, WeakRef, BigInt toán tử, generator…; chạy 696 s, `test_rope` 693 s) |
| Tổng (file gốc) | 27/74 (với test_loop.patched: 43/74) |

## 3. Top 10 `a_kind` (tổng bước walker, trang thật)
- ivivu.com (13 script, 129 dòng jsprof, 1.01 M bước): IDENT 339 946, BINARY 101 692, CALL 96 224, NUM 62 896, MEMBER 61 493, ASSIGN 40 934, UNARY 33 940, STR 31 084, EXPRSTMT 30 927, RETURN 27 964.
- youtube.com (35 script, 105 K bước): IDENT 27 391, NUM 14 390, BINARY 11 964, ASSIGN 10 033, EXPRSTMT 9 144, UNARY 4 869, MEMBER 2 994, FUNC 2 884, COND 2 483, VARDECL 1 901.
- Cả hai: IDENT chiếm ~1/3 → tra tên biến (J1 slot hoá) là việc đầu tiên.
(Ghi chú: mỗi dòng jsprof chỉ in top 10 của nó; tổng là tổng các top-10, có thể thiếu nhẹ.)

## 4. Tỉ lệ tra thuộc tính / mảng (js_prop_find + js_index_name, đã trừ overhead đồng hồ)
| trang | js ms | find lần | độ dài chuỗi duyệt TB | find ms | index ms | **chia sẻ** |
|---|---|---|---|---|---|---|
| ivivu (load) | 7 170–7 420 | 2.29–2.54 M | 47–55 | 98–281 | 76–98 | **2.4–5.1 %** |
| youtube (load) | 825–839 | 0.20 M | **881** | 242–273 | 4–6 | **30–33 %** |

- ivivu: ~910 K–1.0 M bước trong ~7.2 s ⇒ ~7 µs/bước: thời gian CHỦ YẾU không nằm ở walker/tra thuộc tính mà trong builtin/host (fetch/import đồng bộ, DOM, regex…). Tăng tốc walker một mình chưa chắc kéo `load` ivivu xuống nhiều; cần profile host ở J1.
- youtube: tra thuộc tính là ~1/3 thời gian JS vì có object toàn cục rất nhiều thuộc tính (walk TB 881) ⇒ J1 (hash/shape cho object lớn) có lợi rõ.
- Fixture `main-6KP9QECX.js` đứng riêng KHÔNG chạy được: là ES module `import … from "./chunk-*.js"` (cần chunk qua mạng), nên số ivivu là của cả trang thật.

## 5. Load (Linux, `jsrun load <url>` = `web_page_load`, pump 30 s, 3 lần)
| trang | lần 1 | 2 | 3 | median |
|---|---|---|---|---|
| ivivu.com | 50 363 ms | 50 520 | 50 479 | **50.48 s** (scripts_run=13 failed=3 skipped=4) |
| youtube.com | 7 017 ms | 7 166 | 7 375 | **7.17 s** (scripts_run=35 failed=4) |

Mốc `load` bằng shell Windows xem §7 (đã đo ở J0b). Số Linux ở trên là đường `web_page_load` (không luồng song song/tải ảnh của shell) nên KHÔNG so trực tiếp với số shell. Số ivivu Linux (50 s) lớn hơn vì chuỗi tải tuần tự + TLS trong `web_page_load`.

## 6. Spike: match 120 nhánh vs if-chain (10⁸ vòng, Windows host, ns/vòng)
| | uniform | skewed (80 % vào 12 opcode nóng) |
|---|---|---|
| vòng rỗng (đọc op từ Vec) | 3.3 | 3.5 |
| `match` 120 nhánh | 20.3 | 7.2 |
| chuỗi `if` 120 | 40.0 | 12.5 |
| `if` 2 tầng (nhóm 16) | **9.3** | 6.8 |

- `match` 120 nhánh (đều) **chậm hơn** `if` 2 tầng ~2.2× ⇒ theo quy tắc của PLAN: **J6 chia opcode thành nhóm 16 (2 tầng)**. Với phân bố lệch thực tế, hai kiểu ngang nhau.
- Mini-VM stack (`for(j=0;j<N;j++){}`, cột k/n/o, truy cập Vec có kiểm biên, 6 lệnh/vòng): **9.8 ns/lệnh, 58.6 ns/vòng**, so với tree-walker `empty_loop` **500 ns/vòng** ⇒ ~8.5×; bước walker TB ~1.4 µs vs ~10 ns/lệnh.
- Kết luận: VM bytecode **đạt ≈10× trên vòng lõi là khả thi** (5–15×), nhưng mini-VM chưa có gọi hàm, tra thuộc tính, tag JsVal đầy đủ ⇒ trên trang thật phần lợi bị chặn bởi tra thuộc tính (youtube 30 %) và chi phí host (ivivu). Chỉ đạt ~10× nếu J1–J5 (slot biến, shape/hash thuộc tính, mảng nhanh) làm trước hoặc cùng VM.

## 7. J0b — mốc bổ sung (main `50285c3`, nhánh `dotJ/j0b`, đo 2026-12-24)

### 7.1 Load trên shell Windows (như Đợt 1)
`shell-windows` build từ `50285c3` (`ferra build --target windows-x86_64`), `scripts/fb-measure.ps1 -Runs 3 -Seconds 60` (chạy `--bg`, ẩn). `fb-measure.ps1` in `load=NA` (dòng `mark load` của renderer có tiền tố `ferbrowser[r1]:`) nên `load` = `mark load` − `mark nav-start`, đọc từ log thô bằng `tests/js-bench/fb-load.ps1 -Work <dir> -Url <url>` (không sửa `fb-measure.ps1`).

| trang | lần 1 | 2 | 3 | **median** | min–max | first-paint (median, min–max) |
|---|---|---|---|---|---|---|
| ivivu.com | 21 982 ms | 21 971 | 21 682 | **21.97 s** | 21.68–21.98 s | 4 532 ms (4 238–4 576) |
| youtube.com | 7 035 ms | 7 063 | 8 189 | **7.06 s** | 7.04–8.19 s | 6 191 ms (6 144–7 081) |

Dòng giới hạn trong log (tiêu chí 3 của cổng J10; đếm DÒNG chứa chuỗi, mỗi lần chạy):

| trang | "Script step limit exceeded" (lần 1/2/3) | "script time limit exceeded" (1/2/3) |
|---|---|---|
| ivivu.com | 19 / 22 / 19 (median 19) | 1 / 1 / 1 |
| youtube.com | 0 / 0 / 0 | 0 / 0 / 0 |

So với Đợt 1 (`c5a833c`: ivivu 22.2 s, youtube 7.7 s): ivivu −1 %, youtube −8 % — cùng cỡ, đây là mốc cho J10.

### 7.2 test_loop có số pass thật
`tests/js-suite/test_loop.patched.js` = `test_loop.js` (QuickJS @ 6daaa0f, MIT) bỏ đúng dòng 142–147 (khối `for(var k = 2 in …)` mà parser từ chối); header đầu file ghi rõ. `jsrun suite` (Windows): **16/18** (398 ms). Thô: `data/suite-test_loop-patched.txt`. File gốc vẫn 0/18.
- FAIL `test_for_in`: `got |1,y,x|, expected |1,y|` — thuộc tính không-liệt-kê ở object con không che thuộc tính liệt-kê của prototype.
- FAIL `test_for_in_proxy`: `false` thay vì `true`.

### 7.3 ivivu: thời gian đi đâu (Linux, `FERB_JSPROF=1 jsrun load https://www.ivivu.com/`)
Profiler mở rộng (chỉ chạy khi `prof_on`): thời gian + số lần theo native (builtin id <2300; host ≥100000 khoá theo tên vì id 1/2/3 = getter/setter/method), parse, fetch module, gc, lookup. Dòng `ferbrowser: jsprof natives …` (số cộng dồn). Thô: `data/prof-ivivu-load-natives.txt`. `jsrun load`: 50 624 ms, scripts_run=13 failed=3 skipped=4. Tổng JS (`all_ms`) = 10 129 ms; phần còn lại của 50 s là mạng/TLS/chờ, ngoài JS.

Top 10 native theo thời gian TỰ THÂN (đã trừ lookup/parse/gc/fetch/script lồng):
| # | native | số gọi | ms |
|---|---|---|---|
| 1 | h3 `insertBefore` (host) | 5 | 3 926.96 |
| 2 | b1700 `next` | 13 200 | 205.25 |
| 3 | h3 `getBoundingClientRect` | 1 | 204.26 |
| 4 | b400 `String` | 1 761 | 37.49 |
| 5 | b424 `replace` | 608 | 25.73 |
| 6 | b107 `defineProperty` | 1 481 | 13.08 |
| 7 | b343 `toString` | 279 | 12.61 |
| 8 | b1401 `test` | 123 | 12.12 |
| 9 | b315 `slice` | 882 | 8.88 |
| 10 | h3 `querySelectorAll` | 10 | 8.69 |

Tỉ lệ (T = `all_ms` = 10 128.8 ms):
| phần | ms | % |
|---|---|---|
| native (builtin 435.2 + host 4 154.4) | 4 589.6 | 45.3 % |
| ↳ trong đó `insertBefore` + `getBoundingClientRect` | 4 131.2 | 40.8 % |
| tra thuộc tính/mảng (`js_prop_find` 331.2 + `js_index_name` 94.1) | 425.3 | 4.2 % |
| parse (kể cả lazy) | 586.6 | 5.8 % |
| fetch module | 289.3 | 2.9 % |
| gc | 9.0 | 0.1 % |
| **walker + còn lại (phần dư)** | **4 229.0** | **41.8 %** |

Kết luận: ~41 % tổng thời gian JS ivivu nằm trong 2 host call (`insertBefore` 5 lần = 3.9 s) — gần chắc là tải script đồng bộ trong `webhost` khi chèn thẻ `<script src>`; không tách thêm được nếu không sửa `webhost.fer` (ngoài phạm vi J0b). Native thuần (không tính 2 host call đó) chỉ ~5 %; walker ~42 % nên J1/J2 có tác dụng, nhưng sàn là ~4 s host call. Ghi chú đo:
- Chỉ phủ các cửa sổ ngoài cùng (script / call / module); call <1 ms không in nhưng vẫn cộng vào `all_ms`.
- Overhead cặp đồng hồ đã hiệu chỉnh và trừ cho find/idx và mỗi native; walker/rest là PHẦN DƯ nên chứa sai số.
- Hai lần chạy cho `insertBefore` 3.66 s và 3.93 s; `all_ms` 7.3 s và 10.1 s (mạng thay đổi) — dùng tỉ lệ, không dùng số tuyệt đối, khi so J10.

## 8. Sau J1 — mảng đặc (nhánh `dotJ/j1`, rebase lên `abf1d72`, đo 2026-12-24)
Số liệu thô: `tests/js-bench/results-j1.txt` (lần đầu), `results-j1-fix.txt` (sau sửa đường đọc), `tests/js-suite/data/j1fix-suite-*.txt`. Đồng hồ 1 ms nên số nhỏ chỉ là cận trên.

**Sửa sau review:** `js_prop_find` không còn chuyển mảng đặc sang dạng thuộc tính (đường đọc). Hàm mới `js_prop_find_w` (chuyển dạng khi tên là chỉ số) chỉ dùng ở đường ghi: `js_prop_define`, `js_set_on_receiver`, `js_define_property_impl`. `js_descriptor_object` đọc thẳng ô đặc. `js_get_recv`/`js_has`/`js_has_own`/`js_own_keys` đã đọc ô đặc từ trước. Test `jst_dense_reads_stay_dense` (17 thao tác: `a[a.length]`, đọc lỗ/ngoài biên, `in`, `hasOwnProperty`/`hasOwn`, `getOwnPropertyDescriptor`, `keys/values/entries/getOwnPropertyNames`, `JSON.stringify`, `indexOf/includes/lastIndexOf`, `for-in/for-of`, `slice/concat/map/from/spread/destructuring`, chỉ số trên `Array.prototype` xuyên qua lỗ) khẳng định sau mỗi thao tác `o_el_cap >= 0` và kết quả đúng. Trước sửa chỉ `getOwnPropertyDescriptor` làm mảng chuyển dạng.

| bench | J0 ns/op | J1 ns/op | × |
|---|---|---|---|
| array_read | 40 000 | 500 | 80 |
| array_write | 40 000 | 600 | 67 |
| array_update | 40 000 | 500 | 80 |
| array_prop_create | 45 000 | 1 000 | 45 |
| array_slice | 67 000 | 70 | 957 |
| array_length_decr | 304 000 | 1 000 | 304 |
| array_hole_length_decr | 26 000 | 1 200 | 22 |
| array_pop | 56 000 | 2 000 | 28 |
| array_for | 70 000 | 2 000 | 35 |
| string_array_join | 200 000 | 520 | 385 |
| sort_bench | 91 456 | 598 | 153 |
| array_push | 4 000 | 1 000 | 4 (chi phí gọi native, không phải mảng) |
| array_for_in | 6 000 | 2 000 | 3 (tạo tên khoá + vòng for-in) |
| array_for_of | 20 000 | 10 000 | 2 (iterator protocol, J sau) |
| array_length_read | 1 125 | 500 | 2 |

QuickJS (`jsrun suite`, mỗi `testX();` một VM mới): test_language **19/29**, test_closure **6/7**, test_loop (gốc) **0/18**, test_builtin **2/20** (1 040 s) = 27/74, **`test_loop.patched.js` 16/18** (= BASELINE, không thấp hơn). Trùng J0 từng bộ.

`ferra test`: gốc **224/224** (221 cũ + `jst_dense_arrays`, `jst_dense_arrays_gc_reuse`, `jst_dense_reads_stay_dense`), `shell-windows` **43/43**.

### Load trên shell Windows sau J1 (`fb-measure.ps1 -Runs 3 -Seconds 60` + `fb-load.ps1`)
Mạng hôm nay chậm/nhiễu hơn lúc đo J0b (ivivu 21.97 s, youtube 7.06 s), nên so bằng **A/B liền kề cùng giờ**: build J1 và build `abf1d72` chạy lần lượt.
| trang | build | load từng lần | **median** | min–max | "Script step limit" (dòng/lần) | "time limit" |
|---|---|---|---|---|---|---|
| ivivu | J1 | 39.06 s, NA, 33.13 s | **36.10 s** (n=2) | 33.13–39.06 | 24 / 0 / 19 (run 2 không có `mark load`) | 1 / 0 / 1 |
| ivivu | abf1d72 | 38.46 s, NA, 50.36 s | **44.41 s** (n=2) | 38.46–50.36 | 19 / 19 / 22 | 2 / 1 / 1 |
| youtube | J1 | 11.92, 12.72, 11.43 s | **11.92 s** | 11.43–12.72 | 0 / 0 / 0 | 0 / 0 / 0 |
| youtube | abf1d72 | 16.01 s, NA, 13.18 s | **14.60 s** (n=2) | 13.18–16.01 | 0 / 0 / 0 | 0 / 0 / 0 |
Kết luận: J1 không chậm hơn `abf1d72` trong cùng điều kiện; step limit ivivu giữ mức 19–24 (J0b: 19–22), youtube 0. Chênh lệch tuyệt đối với J0b là do mạng, không so được. Mỗi bên mất 1 lần `mark load` (NA) nên n=2 ở ba hàng.

## 9. Sau J-a (J2) — bảng băm thuộc tính (nhánh `dotJ/j2`, nền `e528893` = J1 đã merge, đo 2026-12-24)
Thô: `tests/js-bench/results-j2.txt` (75 dòng), `results-j2-big.txt`, `tests/js-suite/data/j2-suite-*.txt`, `prof-ivivu-load-{j2,j2-b,abf1d72,abf1d72-b}.txt`.

**Thiết kế (PLAN J2, khác 3 điểm):** một bảng băm địa chỉ mở dùng chung `ph_obj/ph_name/ph_prop: Vec<i32>`, kích thước lũy thừa 2, dò tuyến tính, tombstone (`-2`), rebuild khi (live+tombstone) ≥ 50 %; khi rebuild kích thước = lũy thừa 2 nhỏ nhất ≥ 4·(live+thêm) (min 64) nên bảng co lại sau GC. Đối tượng vào bảng khi có > 8 thuộc tính (`JPH_MIN`), danh sách `p_next` giữ nguyên thứ tự liệt kê. Khác PLAN: (1) cờ vào bảng là **cột riêng `o_ph`**, không phải bit 256 của `o_flags`: bit 256 đã là "revoked" của `JS_O_PROXY`, và `o_flags == 1` được kiểm ở đường mảng đặc (thêm bit sẽ làm mảng có > 8 thuộc tính tên mất đường nhanh); (2) thêm cột `o_np` (đếm), `o_last_prop` (nối đuôi O(1)) và `p_prev` (danh sách đôi) để `delete` trên đối tượng lớn là O(1) thay vì duyệt tìm phần tử trước; (3) sau `js_collect` bảng được rebuild nhỏ lại nếu live·8 < kích thước. `jel_sparsify`, `js_prop_define`, `js_prop_delete`, GC sweep và `js_prof_find` đều cập nhật bảng. ponytail: chưa có shape/inline cache; đối tượng đã vào bảng không ra khỏi bảng khi số thuộc tính giảm ≤ 8.
Test mới (`jstest.fer`, kèm hàm kiểm bất biến `jst_ph_check`: bảng chứa đúng các dòng của mọi đối tượng sống có `o_ph`, `p_prev/o_last_prop/o_np` khớp danh sách): `jst_prophash_big_object` (10⁴ thuộc tính đọc/ghi/xóa, liệt kê đúng thứ tự chèn sau khi xóa rồi thêm lại, for-in), `jst_prophash_threshold_flags_accessors` (qua ngưỡng 8, non-configurable, accessor, freeze), `jst_prophash_global_and_proto_and_arrays` (global 3000 thuộc tính, prototype lớp, mảng 2·10⁴ phần tử chuyển dạng thưa), `jst_prophash_gc_reclaims_rows` (cấp/bỏ 10⁴ đối tượng 20–30 thuộc tính, `ph_obj.len()` và `ph_live` không tăng).
`ferra test`: gốc **228/228** (224 cũ + 4 mới), `shell-windows` **43/43**.

### 9.1 Microbench (Windows, ns/op, đồng hồ 1 ms)
J0 = `results.txt`; J2 = `results-j2.txt`. 69 bench có số ở cả hai bên: **trung bình nhân J0/J2 = 4.16×**, 20 bench nhanh ≥ 3×, 0 bench chậm hơn. Lỗi/timeout giống J0 (`date_parse`, `bigint32/64/256_arith`, `string_build_large1/2` > 120 s).
| bench | J0 | J1 | J2 | J0/J2 |
|---|---|---|---|---|
| prop_read (4 thuộc tính) | 500 | — | 500 | 1.0 |
| global_read | 1 250 | — | 750 | 1.7 |
| prop_create | 20 000 | — | 10 000 | 2.0 |
| array_read | 40 000 | 500 | 500 | 80 |
| sort_bench | 91 456 | 598 | 479 | 191 |
| weak_map_set | 82 000 | — | 12 000 | 6.8 |
| string_concat | 200 000 | — | 440 | 455 |

**Mục tiêu "prop_read/global_read ≥ 3×" không đạt trên bench gốc, và lý do không phải do bảng băm:** `prop_read` dùng đối tượng 4 thuộc tính (dưới ngưỡng, không vào bảng, J0 cũng chỉ duyệt 4 dòng), `global_read` đọc `global_var0`, và đồng hồ 1 ms (sàn 500 ns/op); phần còn lại là chi phí walker, không phải tra thuộc tính. Để đo đúng cái J2 sửa, thêm 3 bench đối tượng lớn (`microbench.js`, đối tượng dựng một lần ngoài vòng đo), 3 lần xen kẽ build `abf1d72` (J0b) và J2:
| bench | abf1d72 (3 lần) | J2 (3 lần) | × |
|---|---|---|---|
| prop_read_big (đọc 4 khoá cuối của đối tượng 1000 thuộc tính) | 2 500 / 2 500 / 2 500 | 500 / 500 / 500 | **5** |
| global_read_big (đọc `gbig999`, global +1000 thuộc tính) | 10 000 / 5 000 / 5 000 | 500 / 500 / 500 | **10–20** |
| prop_create_big (tạo đối tượng 1000 thuộc tính, ns/thuộc tính) | 29 000 / 30 000 / 29 000 | 27 000 / 26 000 / 26 000 | 1.1 (chi phí tạo bị chặn bởi nối chuỗi + intern tên; nối đuôi giờ O(1)) |
Kết luận: ≥ 3× đạt trên đối tượng/global lớn (mục tiêu thực của J2); không đạt trên bench nhỏ vì bảng không áp dụng. Đề xuất đổi tiêu chí J2 thành `prop_read_big`/`global_read_big`.

### 9.2 QuickJS (`jsrun suite`, Windows)
| file | J0 | J1 | J2 |
|---|---|---|---|
| test_language.js | 19/29 | 19/29 | **19/29** |
| test_closure.js | 6/7 | 6/7 | **6/7** |
| test_loop.js (gốc) | 0/18 | 0/18 | **0/18** |
| test_loop.patched.js | 16/18 | 16/18 | **16/18** |
| test_builtin.js | 2/20 | 2/20 | **2/20** (465 s; J1 1 040 s, J0 696 s: máy ít nhiễu hơn) |
Không thấp hơn BASELINE.

### 9.3 Load trên shell Windows — A/B liền kề (J2 so với `abf1d72`)
Build `ferra build --target windows-x86_64` từng nhánh, `fb-measure.ps1 -Runs 5 -Seconds 60 --bg` + `fb-load.ps1`, J2 rồi `abf1d72` cho từng trang (19:36–19:44, cùng mạng). Mọi ô 5/5 lần hợp lệ (fb-measure vẫn in `load=NA`; `load` đọc bằng `fb-load.ps1` từ `mark load` của renderer). Mạng nhiễu: có lần ngoại lai (ivivu J2 26.99 s, abf1d72 29.99 s).
| trang | build | load từng lần (ms) | **median** | min–max | step limit (dòng/lần) | time limit |
|---|---|---|---|---|---|---|
| ivivu | J2 | 20 616, 20 620, 21 985, 26 996, 22 374 | **21 985** | 20 616–26 996 | 30 / 20 / 30 / 22 / 19 (med 22) | 1/1/1/1/1 |
| ivivu | abf1d72 | 21 692, 29 989, 21 998, 22 100, 21 048 | **21 998** | 21 048–29 989 | 19 / 17 / 19 / 19 / 27 (med 19) | 1/1/1/1/1 |
| youtube | J2 | 6 030, 6 116, 6 404, 6 096, 7 891 | **6 116** | 6 030–7 891 | 0 / 0 / 0 / 0 / 0 | 0 |
| youtube | abf1d72 | 7 137, 7 780, 7 719, 7 242, 7 761 | **7 719** | 7 137–7 780 | 0 / 0 / 0 / 0 / 0 | 0 |
- youtube: J2 −21 % median (6.12 s so với 7.72 s), mọi lần J2 nhanh hơn mọi lần abf1d72 trừ 1 ngoại lai: đúng như dự báo §4 (global rất lớn, walk TB 881).
- ivivu: ngang nhau (21.99 s so với 22.00 s); tra thuộc tính chỉ ~5 % thời gian JS (§7.3), phần lớn nằm ở host call đồng bộ. Số dòng step limit 17–30 ở cả hai build (J0b: 19–22), không có dấu hiệu thêm giới hạn bị chạm: J2 có 30/20/30/22/19, abf1d72 19/17/19/19/27; chênh lệch nằm trong dao động giữa các lần cùng build.

### 9.4 Profiler ivivu (Linux/WSL, `FERB_JSPROF=1 jsrun load https://www.ivivu.com/`), cùng cách chia §7.3
Hai lần cho mỗi build, xen kẽ (J2, abf1d72, J2, abf1d72). `all_ms` bị chặn ≈ 10 s ở cả hai bên (giới hạn thời gian script), nên so tỉ lệ và `find_ms`, không so tổng. Host (`insertBefore` 5 lần, 3.7–5.1 s) phụ thuộc mạng và dao động mạnh.
| phần | abf1d72 lần 1 / 2 (ms) | J2 lần 1 / 2 (ms) | % của T (abf1d72 → J2) |
|---|---|---|---|
| `js_prop_find` (đã trừ overhead đồng hồ) | 372.8 / 450.1 | **48.3 / 62.9** | 3.7–4.5 % → 0.5–0.6 % |
| `js_index_name` | 90.1 / 113.5 | 0.5 / 0.5 | 1.0 % → 0.005 % (J1) |
| **tra thuộc tính/mảng cộng** | 462.8 / 563.6 | **48.7 / 63.4** | **5.1 % → 0.6 %** |
| native (builtin + host) | 4 708 / 4 495 | 5 424 / 5 792 | 46 % → 56 % (host phụ thuộc mạng) |
| parse | 575 / 581 | 561 / 556 | 5.8 % → 5.6 % |
| fetch module | 296 / 243 | 231 / 232 | 2.7 % → 2.3 % |
| gc | 9.1 / 8.7 | 15.6 / 12.3 | 0.1 % → 0.14 % |
| walker + còn lại (phần dư) | 3 944 / 4 134 | 3 715 / 3 341 | 40.3 % → 35.3 % |
- Số lần `js_prop_find` 2.4–2.9 M (cả hai); độ dài chuỗi duyệt TB (thô, `agg.js`): abf1d72 **51.5 / 56.7** → J2 **1.9 / 1.9**.
- `js_prop_find`: **−86 %** (trung bình ≈ 411 ms → ≈ 56 ms); phần dư (walker) giảm ~0.5 s nhưng lẫn dao động host/mạng.

## 10 J3 — phân giải biến lúc biên dịch (`src/jsbc.fer`, tiền tố `jbc_*`)
Chưa đổi đường chạy: tree-walker vẫn chạy, `use_bc` vẫn false. J3 chỉ **tính bảng** khe/ô cho mỗi hàm và lưu thành cột `Vec` trong `vm.jbc` (`JbcTab`: `fs_*` hàm, `bs_*` phạm vi khối, `vr_*` biến, `cp_*` capture, `rf_*` tham chiếu). Lệnh: `jsrun scopes <file.js> [--module] [--lazy] [--summary]` (in một khối cho mỗi hàm: khe `slotN`, ô `cellN`, capture `capN <- parent cellM|capM`; dòng cuối `jsbc stats`). Thời gian phân giải gồm cả parse, một lần, máy dev, nhánh `dotJ/j3`.

### 10.1 Hai fixture (`tests/fixtures/js/`, parse eager; số liệu `tests/js-suite/data/j3-scopes-{main,yt}.txt`)
| | main-6KP9QECX.js (module, 526 KB) | yt-webcomponents-sd.js (script) |
|---|---|---|
| hàm (FUNC) | **2 705** | **535** |
| bộ khởi tạo field của class (hàm giả) | 308 | 0 |
| **fallback tra theo tên (BYNAME)** | **0** | **0** |
| khe cục bộ / ô (cell) / capture | 5 429 / 1 087 / 2 007 | 1 058 / 336 / 761 |
| tham chiếu: khe / ô / cap / theo tên / toàn cục | 18 641 / 2 974 / 3 697 / 0 / 7 332 | 5 012 / 447 / 952 / 0 / 362 |
| tham chiếu cần kiểm TDZ | 2 900 | 0 |
| thời gian parse + phân giải | 338 ms | 168 ms |
- Không có `eval` trực tiếp, `with` hay `arguments` ánh xạ trong cả hai file. Hàm dùng `arguments`: main 19 (tất cả strict vì là module), yt 15 (tất cả không có tham số), nên không hàm nào cần ánh xạ; kiểm bằng lọc cờ `args` trong bảng.
- Chạy `--lazy` trên main cho đúng cùng số (2 705/308/0; thân hàm bị bỏ qua được ép parse trước khi phân giải, xem 10.3).
- Tên chưa khai báo (kể cả biến cấp cao nhất của script/module) coi là toàn cục, tra theo tên trên đối tượng global như cũ.

### 10.2 Lý do fallback tra theo tên (bitmask `fs_flags`, đếm riêng từng lý do trong `jsbc stats`)
| lý do | hàm bị đánh dấu BYNAME |
|---|---|
| có `eval(...)` trực tiếp trong thân (`JBC_FS_EVAL`) | chính hàm đó **và mọi hàm cha** (eval gọi được tên bất kỳ) |
| có `with` (`JBC_FS_WITH`) | chính hàm đó **và mọi hàm cha** (đối tượng `with` che được tên của hàm ngoài) |
| `arguments` ánh xạ (`JBC_FS_MAPARGS`): hàm sloppy, không phải arrow, tham số đơn giản ≥ 1 và dùng `arguments` (kể cả từ arrow bên trong) | chỉ chính hàm đó |
- Hàm con **của** hàm BYNAME vẫn phân giải bình thường; tham chiếu tới biến của hàm cha BYNAME mang cờ `dyn` (tra theo tên trong env), không tạo capture.
- Mẫu QuickJS `test_closure.js` (33 hàm, 15 BYNAME: eval=8, with=2, mapped-arguments=1, ancestor=8; `tests/js-suite/data/j3-scopes-test_closure.txt`): `assert` (dùng `arguments` + tham số), `test_arrow_function` (eval trong arrow), `test_with`, `test_eval_closure`, `test_eval_const`. Các hàm closure1–3 (`f`/`g`/`h`, `f2`, `myfunc1/2`, `fib`/`fib1`) đều **phân giải đầy đủ**.
- Không phân tích được: `test_language.js` (parser hiện tại báo SyntaxError dòng 374: template lồng trong mặc định destructuring) và `test_loop.js` (dòng 144 `for (var k = 2 in …)`). Đã có từ trước J3 (cũng lỗi khi chạy), không thuộc phạm vi.

### 10.3 Khác với PLAN / ghi chú cho J4+
- **Thân hàm lazy**: cha không thấy biến mà hàm con (chưa parse) bắt. J3 ép parse toàn bộ cây con của hàm ngoài cùng trước khi phân giải (`jbc_pre` → `jsp_lazy_force`). J4/J9 phải làm tương tự hoặc biên dịch từng đơn vị (hàm ngoài cùng + cây con); cú pháp lỗi trong thân lazy đánh dấu hàm `FAILED` và bỏ qua.
- **`with` bảo thủ hơn PLAN**: đánh dấu cả hàm cha BYNAME (PLAN chỉ nói hàm chứa `with`), vì đối tượng `with` che được tên của hàm ngoài mà hàm con (đã phân giải theo ô) sẽ đọc nhầm. Tham chiếu từ hàm con tới biến của hàm cha BYNAME chuyển `dyn`.
- Biến cấp cao nhất của script/module = toàn cục theo tên (chưa có khe module); khối `{}`/`for(let)` ở cấp cao nhất vẫn có khe/ô thật.
- Params và thân dùng chung một phạm vi (như tree-walker); chưa mô hình hoá: TDZ của giá trị mặc định tham số, annex-B hoist hàm trong khối, phạm vi var riêng khi params có biểu thức. Hàm trong khối là khối-scope như tree-walker.
- Ô (`cv_*`) lúc chạy chưa có: J3 chỉ cấp chỉ số ô/khe và bảng capture (`cp_src_kind` 0 = lấy từ ô của hàm cha, 1 = lấy từ capture của hàm cha); mảng ô runtime làm ở J4. `bs_flags & 1` = phạm vi tạo **ô mới mỗi vòng lặp** (`for(let…)`, `for…of/in` với let/const). Giá trị TDZ lúc chạy dùng `k = -3` (J4).
- `src/lib.fer` thêm `mod jsbc;` (ngoài danh sách tệp cho phép `src/js*.fer`, vì phải khai báo module); `src/js.fer` thêm trường `jbc: JbcTab`.

### 10.4 Kiểm thử
- 10 test mới `jst_scopes_*` trong `src/jstest.fer`: closure1–3 của `test_closure.js`, `for (let …)` / `for…of const` ô mới mỗi vòng, `eval("x")` thấy biến cục bộ (hàm + hàm cha BYNAME, hàm anh em không), `with`, `arguments` ánh xạ (sloppy / strict / không tham số / arrow), TDZ (trước khai báo, closure, switch, for-of, catch), 3 tầng bắt biến ông, class field + method, thân lazy so với eager (cùng `jsbc stats`), module + destructuring.
- `ferra test` gốc: 238 pass, 0 fail (228 cũ + 10). `shell-windows`: 43/43.

## 11 J4a — bộ phát bytecode + trình in (`src/jsop.fer`, `src/jsbcgen.fer`, tiền tố `jop_*` / `jbc_*` / `jg_*`)
Nhánh `dotJ/j4a` (nền `d97aa96` = J3 đã merge), đo 2026-12-24. `use_bc` luôn false, tree-walker không đổi.

### 11.1 Số hàm biên dịch / fallback (`jsrun dis <file> --summary`)
| File | hàm | biên dịch | fallback |
|---|---|---|---|
| `main-6KP9QECX.js` (--module) | 3014 | 1225 | 1789 |
| `yt-webcomponents-sd.js` | 536 | 386 | 150 |
| `test_closure.js` (quickjs/tests) | 34 | 9 | 25 |
| `test_loop.patched.js` | 24 | 4 | 20 |

Fallback theo kind (kind AST đầu tiên chưa hỗ trợ; ≥100 là kind giả của emitter):
| kind | main | yt | closure | loop |
|---|---|---|---|---|
| ARRAY 8 | 107 | 40 | – | 3 |
| OBJECT 9 | 274 | 35 | – | 2 |
| FUNC 11 | 333 | 42 | 3 | – |
| TEMPLATE 21 | 108 | – | – | – |
| REGEX 24 | 17 | 6 | – | – |
| SPREAD 25 | 18 | – | – | – |
| CLASS 28 | 12 | – | – | – |
| FORIN 38 | 11 | 9 | – | 1 |
| TRY 43 | 56 | 6 | – | 7 |
| SWITCH 44 | 5 | 4 | – | 2 |
| LABEL 46 | – | 3 | – | 2 |
| FUNCDECL 47 | 16 | 5 | 6 | 2 |
| CLASSDECL 48 | 35 | – | – | – |
| PAT_ARRAY 52 | 17 | – | – | – |
| PAT_OBJECT 53 | 270 | – | – | – |
| SUPER_CALL 56 | 15 | – | – | – |
| CHAIN 58 | 63 | – | – | – |
| kind59 | 21 | – | – | – |
| BYNAME 100 | – | – | 15 | 1 |
| ASYNC_GEN 101 | 6 | – | – | – |
| FIELD_INIT 103 | 308 | – | – | – |
| THIS_IN_ARROW 105 | 85 | – | 1 | – |
| REST_PARAM 109 | 12 | – | – | – |

Số liệu thô: `tests/js-suite/data/j4a-*.txt`. Không có STACK_MISMATCH (106), UNRESOLVED_REF (107), BAD_JUMP (116) trên 4 file.
Các kind còn lại (ARRAY/OBJECT/FUNC/TEMPLATE/PAT_*/TRY/SWITCH/FORIN…) là việc của J4b.

### 11.2 Ví dụ `jsrun dis` — vòng `while` (`test_while` trong test_loop.patched.js)
```
fn test_while#2 nargs=0 nlocals=2 stack=3 code=68B consts=1
  0000: push_i32 0
  0005: put_loc 0
  0008: push_i32 0
  0013: put_loc 1
  0016: get_loc 0
  0019: push_i32 3
  0024: lt
  0025: if_false @0049
  0030: get_loc 1
  0033: inc
  0034: put_loc 1
  0037: get_loc 0
  0040: inc
  0041: put_loc 0
  0044: goto @0016
  0049: get_gvar #0 "assert"
  0054: get_loc 1
  0057: push_i32 3
  0062: seq
  0063: call 1
  0066: drop
  0067: ret_undef
```

### 11.3 Lệch so với PLAN
- Không có biến môi trường `FERB_JSDIS`; thay bằng lệnh con `jsrun dis <file> [--summary] [--module] [--lazy]`.
- Không có dạng ngắn (get_loc0, push_i8…): toán hạng cố định (u16 / i32 / nhãn 4 byte tuyệt đối) cho đơn giản; J5 thêm nếu cần đo.
- Hàm biên dịch trọn hoặc fallback trọn (kind đầu tiên không hỗ trợ được ghi lại); hàm có ô (cell) bị bắt biến → CELLS 104 chưa nhận.
- `src/jsbc.fer` (J3) sửa nhẹ: thêm cờ V_USED / V_TDZUSE và các cột bảng bytecode vào `JbcTab`; `src/js.fer` thêm `o_bc`, `use_bc`.
- `src/lib.fer` thêm `mod jsop; mod jsbcgen;` (ngoài danh sách tệp cho phép, vì phải khai báo module).
- `tests/js-bench/runner/src/main.fer` thêm lệnh con `dis`.

### 11.4 Kiểm thử
- 10 test golden `jst_bc_*` trong `src/jstest.fer` (bảng opcode, kiểm ngăn xếp, biểu thức/khai báo, if/vòng lặp, throw_const/this/TDZ, member/call/global, logic/điều kiện/gán/cập nhật, gốc script, ghi fallback, kích thước ngăn xếp + dump).
- `ferra test` gốc: 248 pass, 0 fail (238 + 10). `shell-windows`: 43/43.
- Chưa kiểm chứng: chưa chạy bytecode (không có VM nên `use_bc` false); golden opcode đã đối chiếu bằng mắt với dump, chưa so với trình thực thi.

## 12. J4b — phát bytecode đủ (nhánh `dotJ/j4b`, base `b6bec43`)

### 12.1 Số hàm biên dịch / fallback (`jsrun dis <file> --summary`, so với §11.1)
| File | hàm | biên dịch J4a → J4b | fallback J4a → J4b |
|---|---|---|---|
| `main-6KP9QECX.js` (--module) | 3014 | 1225 → **2015** | 1789 → **999** |
| `yt-webcomponents-sd.js` | 536 | 386 → **524** | 150 → **12** |
| `test_closure.js` (quickjs/tests) | 34 | 9 → **19** | 25 → **15** |
| `test_loop.js` (gốc; J4a đo bản patched) | 24 | 4 → **19** | 20 → **5** |
| `test_language.patched.js` | 113 | – → **63** | – → **50** |

Fallback còn lại theo kind (tất cả thuộc J5; không có STACK_MISMATCH, BAD_JUMP, UNRESOLVED_REF, TOO_BIG, LAZY_FAILED trên cả 5 file):
| kind | main | yt | closure | loop | language.patched |
|---|---|---|---|---|---|
| ARRAY 8 (đích gán là mảng = destructuring assignment) | 2 | – | – | – | 1 |
| TEMPLATE 21 | 154 | – | – | – | 3 |
| SPREAD 25 | 45 | – | – | – | 1 |
| CLASS 28 / CLASSDECL 48 | 12 / 35 | – | – | – | – / 1 |
| FORIN 38 (for-in/of) | 21 | 12 | – | 4 | – |
| PAT_ARRAY 52 / PAT_OBJECT 53 | 22 / 283 | – | – | – | 6 / 3 |
| SUPER_CALL 56 | 16 | – | – | – | 1 |
| CHAIN 58 (`?.`) | 73 | – | – | – | 4 |
| IMPORT_CALL 59 (`import()`) / IMPORT 60 | 21 / 1 | – | – | – | – |
| BYNAME 100 (eval/with/arguments có ánh xạ) | – | – | 15 | 1 | 22 |
| ASYNC_GEN 101 | 6 | – | – | – | 4 |
| FIELD_INIT 103 | 308 | – | – | – | 4 |

Kind 59/60 trước đây in là `kind59/kind60`; nay có tên (`jbc_kind_name_all`): `import()` và khai báo `import` của module. Xếp vào J5 (module/async). **Chưa có trong danh sách J5 của brief**; nếu Tech Lead muốn J4b làm `import()` thì cần thêm opcode.
Số thô: `tests/js-suite/data/j4b-{main,yt,test_closure,test_loop,test_language-patched}.txt`.

### 12.2 `jsrun suite` (tree-walker; J4b không đổi đường chạy, chỉ parser đổi)
| file | BASELINE (§9.2) | J4b |
|---|---|---|
| test_language.js | 19/29 | **21/29** (patched 21/28) |
| test_closure.js | 6/7 | **6/7** |
| test_loop.js (gốc) | 0/18 | **16/18** (nhờ sửa parser `for (var k = 2 in o)`) |
| test_loop.patched.js | 16/18 | **16/18** |
| test_builtin.js | 2/20 | **2/20** (705 s) |
Không file nào thấp hơn BASELINE. Thô: `tests/js-suite/data/j4b-suite-*.txt`.

### 12.3 Đã làm
- Parser (3 sửa): shorthand có default trong pattern (`var {b=1} = {}`), Annex B `for (var k = 2 in o)`, octal cũ `01.a`. Test `jst_parser_j4b_fixes`.
- Opcode 144–156 (+ `JOK_FN`): `closure`, cell (`new_cell`/`new_cell_tdz`/`get_cell`/`put_cell`/`copy_cell`/`get_cap`/`get_cap_chk`), literal object/array/regexp, `rest`, `define_getter/setter`.
- Emitter: closure (cell/cap), object (get/set/computed/`__proto__`/method), array (hole), regexp, rest param, try/catch/finally, switch (TDZ, default, fall-through), label + break/continue có nhãn, `for(let…)` có bản sao cell mỗi vòng, hoist hàm khai báo trong khối.
- Bảng ngoại lệ `fb_ex_*` (start, end, handler, depth; hàng trong xếp trước) + `jbc_stack_check_ex` (kiểm hàng hợp lệ, handler được duyệt với độ sâu `depth+1`, mọi pc trong vùng phải đến được với độ sâu ≥ `depth`). `jsrun dis` in `closure fn#N name ncap=K cell|cap…` và `ex[r]`.

### 12.4 Lệch so với PLAN (cần Tech Lead chấp nhận)
1. **`finally` được nhân bản (inline) ở mỗi lối ra** (thường, return, break/continue, rethrow), không dùng gosub. Code tăng theo số lối ra; đổi lại không cần opcode/giá trị phụ trên stack. (Đã báo từ trước.)
2. Giá trị `return` qua `finally` đi qua một local tạm; mỗi site một tạm, không tái sử dụng (`nloc = fs_nloc + nextra`).
3. Hàm con fallback **không** kéo cha fallback. Emitter vẫn phát `closure` cho nó. **Hợp đồng mở cho J6**: VM phải tạo được closure cho hàm con chạy bằng tree-walker (dựng env từ cell), nếu không phải thêm lan truyền fallback lên cha.
4. Không suy tên hàm ẩn danh trong codegen (`{f: function(){}}` tree-walker gọi `js_set_fn_name`); J6 phải đặt tên khi `define_field` nhận hàm không tên.
5. `this` trong arrow phát `push_this`; J6 gắn `this` lúc tạo closure.
6. Độ sâu stack ở mức câu lệnh luôn 0 nên `ex_depth` = 0; for-of (J5) sẽ cần độ sâu thật.
7. Handler của try có thân rỗng không bị stack-check (không tới được).
8. Bỏ `JG_CELLS`, `JG_THIS_ARROW`, `JG_REST_PARAM`, `JG_LABELED_JUMP` (không còn fallback vì lý do đó).

### 12.5 Kiểm thử
- 6 test golden mới/sửa trong `src/jstest.fer`: `jst_bc_fallback_records_first_unsupported_kind` (sửa), `jst_bc_try_catch_finally`, `jst_bc_jump_through_finally`, `jst_bc_switch_and_label`, `jst_bc_closure_object_array_regexp_rest`, `jst_bc_stack_check_exception_path` (hàng hợp lệ, handler/vùng ngoài code, depth âm, depth lệch → -1).
- `ferra test` gốc: **254 pass, 0 fail** (36 phút 40 s). `shell-windows`: **43/43**. Thô: `data/j4b-ferra-test*.txt`.
- **Chưa kiểm chứng**: chưa chạy bytecode (không có VM, `use_bc` false, đường chạy không gọi `jbc_compile_*`); golden opcode đối chiếu bằng mắt với `jsrun dis` và stack-check, chưa so với trình thực thi. Ngữ nghĩa TDZ/finally/closure-per-iteration chỉ được kiểm ở mức hình dạng bytecode.

## 13. J6 — VM bytecode (nhánh `dotJ/j6`, base `2588096`, đo 2026-12-25; `use_bc` mặc định **false**)

### 13.1 Thiết kế (`src/jsvm.fer`, tiền tố `jvm_*`)
- **Stack giá trị dùng chung** ba cột `vs_k/vs_n/vs_o` (gốc GC tới `vm.vs_top`). Frame = `[args | locals | cells | operands]`. Mỗi lời gọi JS→JS chép vô hướng của frame gọi vào một hàng cột `fr_*` (`fr_fn, fr_fb, fr_pc, fr_opc, fr_argbase, fr_argc, fr_base, fr_tk/tn/to (this), fr_nt (new.target), fr_ret`) rồi chạy tiếp trong cùng vòng `jvm_run` — không đệ quy Ferra (JR3). Giới hạn **20000 frame** (`JVM_MAX_FRAMES`): vượt thì `RangeError: Maximum call stack size exceeded`. Tree-walker vẫn dừng ở độ sâu 900; VM chạy `d(10000)` (có test).
- **Cell** (binding bị bắt) là đối tượng thường có **một** thuộc tính mang tên binding. Hàm con phải fallback sang tree-walker nhận chuỗi env mà các env-object chính là các cell đó theo đúng thứ tự scope, nên hai engine đọc/ghi cùng một ô (BASELINE §12.4 #3 được thực hiện bằng cách này, cha không bị kéo fallback).
- **Ngoại lệ** đi qua `vm.flow == JS_F_THROW` như tree-walker. Sau mỗi lệnh, nếu có throw thì tìm hàng `fb_ex_*` của frame hiện tại (start/end/handler/depth), không có thì bỏ frame và tìm tiếp; tới frame mà native đã vào VM (`st.entry`) thì trả về native gọi mình với flow = throw nên code builtins cũ không đổi. `js_call` khi `use_bc` bật và hàm có bytecode thì vào `jvm_run`.
- **Chọn hàm chạy trong VM**: `jvm_scan` là **whitelist** (`jvm_op_ok`): mọi opcode chưa cài (by-name 40–44, số chưa định nghĩa, opcode stage sau thêm) làm cả hàm fallback tree-walker, không bao giờ vào "bad opcode". Test `jst_vm_both_modes` vá byte đầu của một hàm thành 40 / 200 / 160 và kiểm `jvm_scan` = false, trả lại thì = true. Gốc script (giá trị hoàn thành thuộc hợp đồng `js_run`) luôn chạy ở tree-walker; chỉ hàm vào VM. Chữ ký `js_run/js_call/js_run_microtasks/js_collect` giữ nguyên; `webhost.fer` không đổi.
- **Bộ đếm** (in ở dòng `jsrun suite bc …` / `jsrun bc …`): `vm_entries` (số lần vào `jvm_run` từ native), `calls_to_tree` (lời gọi từ VM ra hàm không có bytecode), `fn_objs_vm` / `fn_objs_fallback` (hàm được tạo ở dạng chạy VM / dạng fallback).
- **Công cụ**: `jsrun run|suite … --bc`, `tests/js-bench/run.ps1 -Bc`.

### 13.2 `jsrun suite`: tree vs `--bc` (cùng binary, cùng tập pass/fail từng test)
| file | BASELINE §12.2 | tree (J6 HEAD) | `--bc` | vm_entries / calls_to_tree / fn_objs_vm / fn_objs_fallback |
|---|---|---|---|---|
| test_builtin.js | 2/20 | 2/20 (696 s) | **2/20** (749 s) | 577 / 156713 / 582 / 11 |
| test_closure.js | 6/7 | 6/7 | **6/7** | 157 / 4 / 46 / 30 |
| test_language.patched.js | 21/28 | 21/28 | **21/28** | 28 / 113 / 29 / 63 |
| test_loop.patched.js | 16/18 | 16/18 | **16/18** | 16 / 16 / 16 / 23 |
| test_loop.js (gốc) | 16/18 | 16/18 | **16/18** | 16 / 16 / 16 / 23 |
So từng dòng `PASS/FAIL <test>()` (bỏ ms): **giống hệt** ở cả 5 file (`diff` rỗng). Không file nào thấp hơn BASELINE. Thô: `data/j6-suite-{tree,bc}-*.txt`.
Nhận xét: `test_language`/`test_loop` có phần lớn hàm rơi fallback (destructuring, class, for-in/of, generator… chưa cài): chạy VM chỉ ~30–40 % số hàm, nên số suite chủ yếu chứng minh **fallback đúng**, chưa chứng minh VM chạy hết ngữ nghĩa. `test_builtin` bc chậm hơn tree 7 % (749 vs 696 s); `test_rope` chiếm 745 s (bc) / 693 s (tree), 156 k lời gọi VM→tree. Nguyên nhân chênh chưa phân tích (nghi phí chuyển engine, chưa đo).

### 13.3 Microbench (`tests/js-bench/results-j6.txt` = `--bc`; `results-j6-tree.txt` = tree cùng binary/cùng lượt; ns/lượt, thấp là tốt)
- **Trung bình nhân bc vs J0** (`results.txt`, 69 bench có số ở cả hai): **4,46×** nhanh hơn. Vs J2 (`results-j2.txt`, 69): **1,07×**. Vs tree hiện tại (72): **1,91×**. Tree hiện tại vs J0: 2,35× (69).
- **Chưa đạt cổng J10 (≥10× so với J0, không bench nào chậm hơn)**. Số này là mốc đầu: VM mới có đường nhanh cho số học/mảng/local/call, còn bench bị chặn bởi native (chuỗi, map, regexp, typed array, toString số) không đổi hoặc không nhanh hơn tree.
- Nhanh nhất vs J0: `array_slice` 670×, `string_array_join` 667×, `array_length_decr` 608×, `string_concat` 500×, `array_read/array_write` 200×, `array_for` 140×, `sort_bench` 131× (phần lớn từ J1/J2, không riêng VM).
- Hàm/biến: `func_call` 5000→500 (10×), `func_closure_call` 4000→500, `global_func_call` 5000→1000, `int_arith` 2000→500, `float_arith` 2500→500, `prop_read` 500→250, `global_read_big` 1000 (tree)→250.
- **Chậm hơn tree** (cùng lượt; độ phân giải đo thô, vài mục là nhiễu): `float_toExponential` ×1,40, `typed_array_read` ×1,33, `prop_create` ×1,33, `string_template` ×1,25; còn `prop_create_big`, `map_set_bigint`, `map_set_string`, `regexp_replace`, `sort_bench` ×1,01–1,02 (nhiễu). **Chậm hơn J0**: `int_toString` (×2 chậm hơn: 16667→33333), `prop_clone` (500→750), `float_toExponential` (3333→4667).
- **Chậm hơn J2** (33/69 bench, đa số 1,3–2×): các bench bị chặn bởi native (string_build*, map_*, regexp_*, weak_map_*, typed_array_read, int/float toString). Tree ở lượt này cũng chậm hơn J2 tương tự (vd. `string_build1` 29000 vs J2 18000), nên chênh này chưa quy được cho VM — có thể do tải máy khác lượt đo; **chưa kiểm chứng**, cần đo lại J2 và J6 trên cùng lượt.
- Không có số: `date_parse` (lỗi ở cả J0/tree/bc), `string_build_large1/2` (TIMEOUT>120 s mọi chế độ), `bigint*_arith` ("BigInt operator is not supported" từ J0; dòng FAIL ở bc/tree chỉ là dòng thống kê khớp regex của runner).

### 13.4 Opcode VM **chưa cài** (hàm chứa chúng fallback tree-walker)
By-name `get_dvar/put_dvar/get_dvar_undef/init_dvar/delete_var` (40–44; dùng bởi eval/with/arguments có ánh xạ); mọi opcode số > 157 và số chưa định nghĩa (47, 60–63, 94–95, 99–111, 119–143). Kind chưa phát bytecode nên không bao giờ tới VM (xem §12.1 bảng): destructuring, class/super/field init, spread, for-in/of, template tag, optional chain, generator/async, import. J5 sẽ thêm ~55 opcode: khi merge, chúng chưa cài ở VM thì tự fallback (whitelist), lấp dần ở J6b.

### 13.5 Lệch so với PLAN (cần Tech Lead chấp nhận)
1. Gốc script không chạy trong VM (hợp đồng giá trị hoàn thành `js_run`); chỉ hàm. Gốc có `eval` không còn ép fallback hàm khác.
2. `x is not a function` nêu **giá trị** ("1 is not a function"), tree-walker nêu **văn bản callee** ("u is not a function"): bytecode không giữ node gọi. J6b: codegen ghi hằng tên callee mỗi site.
3. `var f = g` (g là hàm đã có tên hoặc không) không đặt tên: theo spec NamedEvaluation chỉ áp cho function/class/arrow literal ẩn danh, nên **VM đúng spec, tree-walker lệch spec** ở chỗ nó đặt tên cho mọi giá trị hàm không tên khi bind; VM chỉ cần `set_fn_name` cho literal.
4. Fallback có `vm.prof_on` thì chạy tree-walker (profiler chỉ biết tree-walker).
5. Gốc GC của VM là `vs_*` tới `vm.vs_top` (cập nhật mỗi lệnh); chưa chạy thử GC ép buộc trong VM — J8 làm (`FERB_JSGC_STRESS`).

### 13.6 Ferra 4.11: `+ 0` khi chép số từ cột của `vm` vào trường của struct trạng thái `JvmSt`
Ở các hàm nhận cả `vm: &mut JsVm` và `st: &mut JvmSt` (`jvm_setfb`, `jvm_restore`, `jvm_prep`, vài nhánh `jvm_g*`), mọi phép chép `st.x = vm.…[i]` được viết `… + 0` (`+ 0.0` cho f64): đây là cách né lỗi borrow-checker gặp lúc viết VM ở phần 1. **Chưa tái hiện được lỗi**: thử lại hôm nay một chương trình nhỏ (`b.x = a.v[0]` với hai `&mut`) và bỏ `+ 0` ở `jvm_setfb` đều biên dịch và test pass. Điều kiện kích hoạt thật chưa xác định; giữ nguyên `+ 0` (không đo thấy chi phí) và cần gỡ thử từng chỗ ở J6b.

### 13.7 Kiểm thử
- `jst_vm_both_modes`: ~38 case × 2 chế độ (tree/bc) cùng kết quả + `d(10000)` chỉ VM + whitelist `jvm_scan` (3 opcode vá).
- Thêm: `jst_bc_opcode_table_is_consistent` đếm 113 opcode (112 + `set_fn_name`; lượt `ferra test` đầu fail đúng chỗ này, đã sửa).

### 13.8 `ferra test`
- Gốc: **255 passed; 0 failed** (lượt 2 sau sửa số đếm opcode; lượt 1 là 254/1 fail `jst_bc_opcode_table_is_consistent`). Thô: `data/j6-ferra-test-run1.txt`, `data/j6-ferra-test-root.txt`.
- `shell-windows`: **43 passed; 0 failed** (6 phút 56 s). Thô: `data/j6-ferra-test-shell-windows.txt`.
- **Chưa kiểm chứng**: GC ép buộc trong VM (J8); `FERB_JSDUAL`; trang thật (ivivu/youtube) ở `--bc`; opcode J5 (nhánh `dotJ/j5` chưa vào main lúc đo, `origin/main` = `2588096`).

## 14. J5 — bộ phát bytecode đủ ngôn ngữ (nhánh `dotJ/j5`, rebase trên main `4d0e418` = đã có J6; đo 2026-12-25; `use_bc` mặc định **false**)

### 14.1 Fallback J4b → J5 (hàm `jsrun dis --summary`; thô: `data/j5-*.txt`, đo bằng `sh tests/js-suite/j5-measure.sh <thư mục>`)
| File | hàm | J4b: fallback | J5: fallback |
|---|---|---|---|
| main-6KP9QECX.js (module) | 3014 | (§12, không đo lại) | **0** |
| yt-webcomponents-sd.js | 536 | (§12, không đo lại) | **0** |
| test_closure | 34 | 15 (BYNAME) | **0** |
| test_loop.patched | 24 | 1 (BYNAME) | **0** |
| test_language.patched | 113 | 22 (BYNAME) | **0** |
| test_builtin | 74 | 7 (BYNAME) | **0** |

Chỉ `for await` (và `for await` trong hàm khác) còn là fallback có đếm (`JS_A_FORIN`, J7). 6 file trên không chứa `for await` nên bằng 0. `STACK_MISMATCH` = 0 ở cả 6 file.

### 14.2 Đã phát (J5)
template/tagged, spread (gọi, mảng, đối tượng), optional chain, destructuring (mảng/đối tượng/mặc định/rest), for-in/of, try/catch/finally nội tuyến, switch, nhãn, class (field, static block, accessor), `super`, `await`/`yield`/`yield*`, hàm async/generator/async generator, `import()`, `import.meta`, `import`/`export` (module), `with`, `eval` trực tiếp, hàm có tên động (BYNAME: eval/with/arguments có ánh xạ).

### 14.3 Opcode mới (số, toán hạng, pop/push)
| op | số | toán hạng | pop→push | dùng |
|---|---|---|---|---|
| `initial_yield` | 141 | — | 0→0 | đầu thân generator, sau khi gắn tham số: VM tạm dừng ở đây khi `gen()` được gọi |
| `import_meta` | 183 | — | 0→1 | `import.meta` |
| `decl_const_dvar` | 192 | CONST tên | 0→0 | khai báo `const` trong scope động (TDZ, gán lần 2 ném) |
| `dvar_scope_to` | 193 | U16 độ sâu | 0→0 | cắt chuỗi scope động về độ sâu d: handler catch/finally (luôn phát), break/continue/return qua scope (chỉ khi độ sâu khác) |
| `dvar_scope_copy` | 194 | — | 0→0 | `for (let …)` trong hàm động: sao scope mỗi vòng |

Dùng thêm (đã có từ J4a/J4b): `get_dvar/get_dvar_undef/put_dvar/init_dvar`, `decl_var_dvar/decl_lex_dvar`, `dvar_scope_enter/exit`, `with_enter/exit`, `call_eval argc`, `dyn_import`, `import_module`, `export_name`, `await`, `yield`, `yield_star`. Bảng opcode: 128 (127 + `initial_yield`) + `set_fn_name` của J6 = **129** (< 160), test `jst_bc_opcode_table_is_consistent`. Số 141, 183, 192–194 không đụng `set_fn_name` = 157.

### 14.4 Hợp đồng cho J6b/J7 (VM chưa cài; hàm chứa chúng đã fallback nhờ whitelist `jvm_op_ok`)
- **Scope động**: `dvar_scope_enter` đẩy một scope tên→ô; `decl_*_dvar` khai báo trong scope trên cùng; `get/put/init_dvar` tra theo tên từ trong ra ngoài, rồi tới biến toàn cục (`with` đẩy scope đối tượng; `with_exit`/`dvar_scope_exit` bỏ). `dvar_scope_to d`: cắt về d scope tính từ đầu hàm. `dvar_scope_copy`: nhân bản scope trên cùng (mỗi vòng `for(let)`).
- Tham số/`arguments`/tên hàm trong hàm động được gắn bằng `init_dvar`; `push_arguments` của hàm có `arguments` ánh xạ (MAPARGS) phải do VM dựng trên scope động.
- `call_eval argc` = gọi `eval` trực tiếp (nếu callee không phải `eval` thật thì gọi thường).
- **Danh sách opcode VM chưa cài** (J6 whitelist: 0–39, 45–46, 48–59, 64–93, 96–98, 112–118, 144–157): 40–44 (`get_dvar`…`delete_var`), 128–143 (`get_iter`…`iter_rest`, `array_spread`, `obj_spread`, `*_spread`, `initial_yield`), 160–194 (`to_string`, `template_obj`, `to_propkey`, `rot3`, `require_obj`, `obj_rest`, `await`, `yield*`, `push_this_chk`, class/super, import/export, dvar/with/eval). Hàm chứa bất kỳ cái nào đều chạy tree-walker, kết quả giống tree (đã kiểm: `jst_vm_both_modes`, `suite --bc`).

### 14.5 Lệch so với PLAN / lưu ý
1. `import(x)`: nếu biểu thức `x` ném, bytecode ném **đồng bộ**; tree-walker trả promise bị reject. Chưa đồng nhất (J7).
2. Tên hàm (`FNAME`) trong hàm động không giữ cờ const (ghi được); ponytail.
3. `for await` vẫn fallback (J7). `[a] = it`: iterator không được đóng khi `next()` ném.
4. Chưa kiểm `this` của lời gọi hàm trong `with` (`with(o){ f() }`: `this` = `o` nếu `f` là thuộc tính của `o`; bytecode phát `call` thường nên `this` có thể khác tree-walker).
5. Không sửa `src/lib.fer`, `webhost.fer`.

### 14.6 Kiểm thử
- Golden mới: `jst_bc_stack_mismatch_try_catch_finally_in_forin_and_return_in_forof`, `jst_bc_class_members_static_and_accessors`, `jst_bc_class_derived_this_and_super`, `jst_bc_async_generator_ops`, `jst_bc_module_import_export_meta`, `jst_bc_byname_scopes_eval_with`; `jst_bc_fallback_records_first_unsupported_kind` cập nhật (eval trực tiếp giờ biên dịch).
- `jsrun suite` (tree / `--bc`; thô `data/j5-suite-*.txt`): test_language.patched **21/28** / 21/28; test_closure **6/7** / 6/7; test_loop.patched **16/18** / 16/18; test_builtin **2/20** / **2/20** (704 s / 794 s); test_loop gốc **16/18** / 16/18 (parser nay nhận `for(var k=2 in…)`, mốc cũ 0/18). Tập PASS/FAIL từng test của tree và `--bc` **giống nhau** ở cả 5 file (so từng tên test; thô `data/j5-suite-*.txt`, `*-bc.txt`). Không thấp hơn mốc.
- `ferra test` gốc: **261 passed; 0 failed** (`data/j5-ferra-test-root.txt`). `shell-windows`: **43 passed; 0 failed**.
- `jst_vm_both_modes` nay lặp qua 56 opcode J5 (đủ 40–44, 128–143, 160–194 = 5+16+35) và kiểm `jvm_scan` = false cho từng cái.
- **Chưa kiểm chứng**: trang thật (ivivu/youtube) ở `--bc`, VM chạy opcode J5 (J6c).

## 15. J6b — tăng tốc VM bytecode (nhánh `dotJ/j6b`, base `4d0e418`, đo 2026-12-25; `use_bc` vẫn mặc định **false**)

Chỉ sửa `src/jsvm.fer` (+ `js_prop_lookup` thành `pub` trong `js.fer`). **Không đổi định dạng bytecode**, không đụng `jsop.fer`/`jsbcgen.fer`.

### 15.1 Chỗ tốn đã đo (J6 gốc ≈ **61 ns/lệnh**, empty_loop 8 lệnh/vòng = 490 ns)
- Mỗi lệnh đều: ghi `vs_top`/`opc`, tra `op_kind`, giải mã toán hạng từ byte, chọn nhóm `g0..g9` bằng chuỗi if rồi gọi hàm nhóm (lại một chuỗi if), `js_step` mỗi lệnh nhảy/gọi. Sàn của codegen Ferra: một dispatch + chép 3 cột ≈ 10–12 ns (spike).
- `get_gvar`/`get_field`/`get_elem` đi qua `js_get_var → js_env_lookup → js_prop_find → js_get_recv` + `JsVal` tạm: ~150–250 ns mỗi lần.
- Lời gọi VM→VM ≈ **700 ns** (func_call 300k×4 lời gọi): **chưa tìm ra** nguyên nhân. Thử gộp 12 cột `fr_*` thành một vec phẳng và bỏ `js_step`/`jvm_row` mỗi lần gọi: **không đổi** (850→840 ms) nên bỏ (không commit). Còn nghi ngờ `jvm_prep`/`jvm_ret`; cần đo từng đoạn (xem 15.4).

### 15.2 Sửa (một commit, đo cố định N, ms wall, trung vị 3 lần; harness `tests/js-bench/core.js`, mỗi lần 1 process)
| bench (N) | tree | bc trước | bc sau | bc/tree |
|---|---|---|---|---|
| empty_loop (1M) | 1060 | 505 | ~105 | ~10× |
| func_call (300k) | ~6700 | ~1450 | ~840 | ~8× |
| prop_read (300k) | ~1800 | 600 | ~245 | ~7× |
| array_read (300k) | ~3920 | ~1350 | ~515 | ~7,6× |
| global_read (300k) | ~1670 | ~710 | ~300 | ~5,5× |
| func_closure_call (300k) | ~6370 | ~1300 | ~1080 | ~5,9× |
| int_arith (1000) | ~2400 | ~860 | ~260 | ~9× |
Cách làm: (1) bảng giải mã sẵn `dx_op/dx_a/dx_b/dx_c/dx_len` (VM tự dựng khi hàm được xếp vào VM, lập chỉ mục như `jbc.code`): toán hạng đã giải mã, **lệnh gộp** (`get_loc,get_loc,cmp,if`; `get_loc,push_i32,cmp,if`; `get_loc,inc,put_loc`; `get_loc,get_loc,op,put_loc`) chỉ gộp khi không có đích nhảy/ranh giới ngoại lệ nằm giữa; guard sai (không phải số) thì chạy đường chung đúng một lệnh đầu. (2) đường nhanh trong `jvm_run` cho `get_loc/put_loc/push_i32/get_arg/goto/if_*/inc/dec/add..div/lt..gte/get_elem(mảng dense)/get_field(2)/get_gvar` — không ném lỗi, không cấp phát; getter, TDZ, proto không phẳng, hash-bảng chưa có hàng… đều rơi về đường chung. (3) `js_step` mỗi 64 lệnh và mỗi lần nhảy lùi, thay vì mỗi lệnh. Thứ tự if đặt lệnh hot lên đầu.

### 15.3 Microbench đầy đủ cùng một lượt (`results-j6b.txt`: j2 = `8bb03c4`, tree, bc; `cmp.ps1`, 3 vòng xen kẽ, trung vị, 72/78 bench có số ở cả 3 chế độ; độ phân giải 1 ms nên lượng tử hoá)
- Trung bình nhân: **bc nhanh hơn J0 5,80×** (69 bench chung, J6: 4,46×), **hơn J2 2,70×**, **hơn tree 2,16×** (J6: 1,91×). **Chưa đạt cổng J10 (≥10× vs J0).**
- **bc có thật chậm hơn J2 không (§13.3)?** Không: không bench nào bc > 1,05× J2; ngoại lệ duy nhất `global_destruct_strict` (3750 vs 3750 J2; chậm hơn tree 3500 là 1 bước lượng tử). Ở J6 "1,07× vs J2" là trung bình nhân, không phải bench chậm hơn. Các bench bc ≈ tree (`prop_create`, `typed_array_*`, `int_toString`, `float_toString`, `string_template`, `global_destruct*`) bị chặn bởi native/chuỗi, VM không liên quan; `float_toExponential` bc 4667 < tree 5000.
- Lõi: empty_loop 800/1000/80, array_read 1000/1000/100, prop_read 1000/1000/125, global_read 1000/1000/200, func_call 5000/5000/500, int_arith 2000/1000/200 (j2/tree/bc, ns).

### 15.4 `test_builtin --bc` chậm hơn tree 7% (§13.2)
- Là `test_rope` (692 961 ms tree vs 745 046 ms bc ở J6): `String.fromCharCode` + nối chuỗi + `charCodeAt` bậc hai của engine. Đo lại với `rope.js` (n=20000, 3 vòng xen kẽ, cùng binary): t_app tree 28,5–30,5 s / bc 29,0–30,1 s; t_pre 27,8–31,1 / 27,2–30,7; t_cc 38,0–42,8 / 38,0–42,7: **bằng nhau, nhiễu ±5%**. 7% là nhiễu một lượt, không phải `jvm_scan`/`jvm_prep`. Lượt J6b: tree 591 s, bc **470 s** (bc nhanh hơn, cũng nhiễu do máy khác).
- `calls_to_tree=156713` là lời gọi **native** (`fromCharCode`, `charCodeAt`, `assert`…, qua `js_call`), không phải fallback; `fn_objs_fallback`=11. Với `rope.js` n=2000: 4000 = 2×2000 lời gọi native.

### 15.5 Suite và test (cùng tập PASS/FAIL tree = `--bc`, không thấp hơn BASELINE)
test_closure 6/7, test_language.patched 21/28, test_loop.patched 16/18, test_loop 16/18, test_builtin 2/20 (diff rỗng ở cả 5). Thô: `data/j6b-suite-{tree,bc}-*.txt`. `ferra test` gốc **255 passed; 0 failed**, shell-windows **43 passed; 0 failed** (`data/j6b-ferra-test-*.txt`). `jst_vm_both_modes` thêm 7 ca guard/fallback của đường nhanh (chuỗi so sánh, getter, lỗ mảng, TDZ/ReferenceError, nhảy trong vòng, null.f trong try).

### 15.6 Còn lại / đề xuất
- **Lời gọi 700 ns** là chi phí lớn nhất còn lại (func_call, closure_call): đo từng đoạn `jvm_prep`/`jvm_setfb`/`jvm_ret`/`jvm_restore` (spike), có thể inline prep cho hàm không arrow/strict. Cần thêm: cache hàng thuộc tính global (get_gvar ≈ 150 ns), đường nhanh `put_field`/`put_elem`/`call_method`/`get_cap`.
- Cần đổi codegen (đề xuất, không làm ở J6b vì J5 sửa `jsop/jsbcgen`): hằng callee-text mỗi site gọi (thông báo "x is not a function"); lệnh gộp ngay ở codegen thay vì bảng VM (bỏ pha dựng bảng); inline cache theo shape cho `get_field` (cần id shape ở object).
- **Chưa kiểm**: `FERB_JSDUAL`, trang thật ở `--bc`, GC ép buộc trong VM.

## 16. J6c — thêm opcode J5 vào VM, lời gọi VM→VM, cache global (nhánh `dotJ/j6c`, base `42470c2`; §14/§15 giữ nguyên)

### 16.1 Làm gì
- **Nhóm A (xong, trong `jsvm.fer`, `jvm_gj5` + `jvm_op_ok`)**: `get_iter`, `iter_next`, `iter_close`, `iter_close_throw`, `forin_start`, `iter_step`, `iter_rest`, `array_spread`, `obj_spread`, `call_spread`, `call_method_spread`, `new_spread`, `to_string`, `template_obj`, `to_propkey`, `rot3`, `require_obj`, `obj_rest`. Bỏ khỏi danh sách "phải rơi về tree" `j5ops` của `jst_vm_both_modes`; thêm ~22 ca tree = bc (for-of mảng/chuỗi, for-in own/kế thừa/chuỗi/null, destructuring mảng+object rest/default/computed, spread mảng/object/call/method/new, template + tagged, và các ca lỗi: không lặp được, destructuring null/undefined, `${Symbol()}`, `next()` ném, ném trong for-of, call_spread vào non-function, label/continue/break qua for-of/for-in, getter ném khi object rest).
- Giao thức slot iterator trong VM: `get_iter` đẩy iterator + `next` (undefined nếu không gọi được); `forin_start` thay object bằng mảng khoá và đẩy `next` = slot số k=3 (chỉ số ở `n`); xong = đặt k của slot `next` thành 1; `iter_close` chỉ gọi `return()` khi k là 5 hoặc 0; bước ném lỗi đánh dấu xong trước nên `iter_close_throw` không gọi `return()`.
- **Khác biệt có chủ đích tree ↔ bc**: for-of ở bc **lười** đúng spec (gọi `return()` khi break/throw; iterator vô hạn chạy được); tree-walker xả iterator ngay (`js_iterate_to_array`) nên không bao giờ gọi `return()` và treo với iterator vô hạn. Ca kiểm tránh hai trường hợp này để tree = bc. `import(x)` ở bc ném đồng bộ, ở tree trả promise bị từ chối (không đổi so với J5).
- **KHÔNG làm ở J6c (vẫn rơi về tree-walker, vẫn nằm trong `j5ops`, vẫn có ca kiểm tree = bc qua fallback)**: class/super (`define_class*`, `push_this_chk`, `super_*`, `get_super_*`, 170–180), module (`dyn_import`, `import_module`, `import_meta`, `export_name`, 181–183, 191), dvar/with/eval (40–44, 184–190, 192–194), `delete_var`. Lý do: cần mô hình mới trong VM (ctor có cờ 16/128 + `this` TDZ cho derived + `new.target` + home object + khởi tạo field, và chuỗi scope động cho dvar/with/eval); `jvm_row0` hiện từ chối hàm có cờ 16/64/128 hoặc cha DYN/EVAL/WITH/ANC. Không thể làm hết trong một lượt mà vẫn giữ tree = bc; đề xuất tách J6d (class/super trước, rồi module, dvar/with/eval sau).
- **Vẫn là J7 (giữ nguyên, rơi về tree)**: `await`, `yield`, `yield_star`, `initial_yield`, async-iter (133–135, `for await`).

### 16.2 Lời gọi VM→VM
Đo từng đoạn (timer quanh từng pha, 6,08M lời gọi, đã bỏ code đo): lưu khung ~50 ns, `jvm_setfb` ~45 ns, khôi phục ~25 ns; phần còn lại là **số lệnh phát đi** (~50 ns/lệnh chung của vòng `jvm_run` trong Ferra) chứ không phải một phép tính đắt. Việc đã làm:
1. Cột khung **phẳng** `fr_i` (stride 11) + `fr_tn` + `fr_n` thay 12 cột `push/truncate` mỗi lời gọi — một mình nó không đổi số đo (J6b 775 → 824, nhiễu).
2. **Đường nhanh `JOP_CALL`/`JOP_RET` ngay trong `jvm_run`** (đã giải mã sẵn `dx`): hàm thường (không class/arrow/box), đã biên dịch cho VM; bỏ `js_step`, `jvm_row`, `js_clone`, nhánh `this`, dọn local chỉ khi cần. Hàm không đủ điều kiện (class, arrow, hàm native, chưa xếp VM, `new`, `call_method`) vẫn đi `jvm_call_op` cũ.
3. Số đo cùng máy (`fb-work/callb.js`, `callc.js`, `jsrun --bc`, tốt nhất 5 vòng, ns/lời gọi **gồm vòng lặp**, vòng chỉ-cộng ≈ 68):

| | J6b (`42470c2`) | J6c |
|---|---|---|
| callee là global (`f(j)`, get_gvar + call) | 833 | **594** |
| callee là local (`g(j)`) | 760 | **577** |
| đọc biến global (`s+=G`) | 229 | **158** |

   Vi bench: `func_call` bc 500 → **250**, `global_func_call` 500 → 500 (độ phân giải 1 ms/lượng tử), `global_read` bc 200 → 125. **Chưa đạt "nhanh hơn rõ rệt" như kỳ vọng (≈700 ns → còn ≈ 480 ns trên mỗi lời gọi, tức −25…−30%)**: nút cổ chai còn lại là chi phí mỗi lệnh chung của vòng dispatch, không phải save/restore.

### 16.3 Cache hàng thuộc tính global (`get_gvar`, `put_gvar`)
`jvm_gcached`: bảng ánh xạ trực tiếp 256 mục theo id tên, giá trị = hàng `p_*`. Hợp lệ khi `g_gen` không đổi và env bắt đầu (decl_env, hoặc global_env) không đổi; chỉ cache khi cả chuỗi env chỉ có 2 env theo dõi (`g_o0`, `g_o1`). `g_gen` tăng khi: `js_prop_delete` (bất kỳ object), quét GC (hàng được tái dùng), thêm thuộc tính vào hai object env theo dõi (kể cả khai báo `let`/`var` mới che tên cũ), đổi env bắt đầu (realm). Cờ TDZ/getter được đọc lại **mỗi lần trúng**; `put_gvar` chỉ ghi thẳng khi hàng chỉ có cờ W (không const/FNAME/setter/getter/TDZ), nếu không đi `js_set_var` như cũ. `jst_vm_both_modes` thêm 9 ca (tree = bc): xoá global giữa vòng, đổi thành getter giữa vòng, xoá rồi gán lại, defineProperty writable:false, `let` toàn cục, TDZ, `const` gán lại → TypeError, `Object.freeze(globalThis)`, setter accessor.

### 16.4 Microbench một lượt (`results-j6c.txt`: j0 = `50285c3`, j2 = `8bb03c4`, tree, bc; `cmp.ps1`, 3 vòng xen kẽ, trung vị; binary J0/J2 build từ worktree tạm, tree/bc cùng binary j6c)
- 72 bench có số ở cả 4 chế độ (date_parse, string_build_large1/2, bigint* hỏng ở mọi chế độ như trước). Trung bình nhân: **bc nhanh hơn J0 5,01×, hơn J2 2,30×, hơn tree 2,30×** (J6b: 5,80× / 2,70× / 2,16×). **Thấp hơn J6b không phải do VM chậm đi** mà do tập bench/độ phân giải 1 ms (nhiều bench ở bậc 500/1000 ns) và máy khác tải; số lõi: empty_loop 800/500/1000/100, global_read 1250/1000/1000/**125**, func_call 5000/5000/5000/**250**, global_func_call 5000/5000/5000/**500**, array_for_of 11000/5000/4400/**2800**, array_for_in 5500/4000/2000/**1000** (j0/j2/tree/bc, ns). **Vẫn chưa đạt cổng J10 (≥10× vs J0).**
- **Hồi quy có thật: `string_template`** bc 1000 vs tree 150 (J6b: bc 200 vì hàm chứa template rơi về tree-walker). Nay hàm chạy trong VM nhưng codegen sinh chuỗi `to_string, add` và mỗi `add` cấp một chuỗi mới (~130 ns, giống `a+"x"+a…` trần: tree 2756 ≈ bc 2671 với 20 phép nối), trong khi tree-walker nối một lần (482). Đề xuất J6d: opcode `template_cat n` (nối n chuỗi một lượt) hoặc rope cho `add` chuỗi. Các bench khác bc ≤ 1,05× j2 trừ `int_toString` (16667 vs 33333 = 1 bước lượng tử).

### 16.5 Suite và test (`data/j6c-suite-*-{tree,bc}.txt`, `data/j6c-ferra-test-*.txt`)
- Cùng tập PASS/FAIL tree = `--bc` (diff rỗng ở cả 5), bằng BASELINE: test_closure 6/7, test_language.patched 21/28, test_loop.patched 16/18, test_loop 16/18, test_builtin 2/20 (tree 446 s, bc 544 s: cùng binary, nhiễu của `test_rope`, như §15.4).
- `ferra test` gốc **261 passed; 0 failed**; shell-windows **43 passed; 0 failed**. `jst_vm_both_modes` 68 ca ở cả `bc=false` và `bc=true`.

### 16.6 Chưa kiểm / còn lại
- Chưa kiểm: `FERB_JSDUAL`, trang thật ở `--bc`, GC ép buộc giữa vòng lặp global (cache dựa vào `g_gen` ở quét GC; có ca kiểm đơn vị chỉ gián tiếp), với realm/worker khác (đổi env bắt đầu làm mất cache, chưa có ca riêng).
- Kế tiếp: J6d = class/super → module → dvar/with/eval; `template_cat`; đường nhanh `put_field`/`put_elem`/`call_method`/`get_cap` (§15.6); giảm chi phí mỗi lệnh của vòng `jvm_run` (nguồn của phần còn lại của 480 ns/lời gọi).

## 17. J6d — class/super trong VM, `template_cat`, đường nhanh put/push/pop/get_cap (nhánh `dotJ/j6d`, base `e0e2fca`; §14–§16 giữ nguyên)

### 17.1 Làm gì
- **`template_cat n`** (opcode 195, U16 n): `to_string` mỗi phần thay thế rồi nối một lượt bằng một buffer. Sửa hồi quy `string_template` của J6c (bc 1500 ns vs tree 225). Nay bc **150** (cmp 3 vòng: j6c bc 1500, tree 250, bc J6d 150). 6 ca tree = bc (thứ tự đánh giá, `toString` ném giữa chừng, Symbol → TypeError, trong vòng lặp). ponytail: template rỗng `` rơi về tree (chưa có id chuỗi rỗng ở codegen); n > 65535 rơi về tree.
- **class/super trong VM**: `define_class`/`define_class_base`, `define_method`, `define_field_decl`, `call_static_block`, `push_this_chk`, `super_call`/`super_call_spread`, `get/put_super_field/elem`; đã bỏ khỏi `j5ops`. Ctor class = closure (`o_bc` = hàng fb), ctor mặc định = `FUNC o_fn=-1, o_bc=-3` chạy bởi `jvm_dctor`; field instance lưu trong `o_box_o` của ctor (cờ 256, GC root); `this` TDZ của derived = `st.tk == -1`. `jvm_row0` nay nhận cờ 16/128. ~25 ca tree = bc, kể cả lỗi (this trước super, super 2 lần, `extends null`/5/`{}`, gọi không `new`, derived `return 1`).
- **Đường nhanh trong `jvm_run`** (không ném, không cấp phát): `put_field` (thuộc tính sở hữu, ghi được, dữ liệu thường của object thường), `put_elem` (mảng đặc, extensible, không có chỉ số trên prototype), `get_cap` (đọc ô capture từ mảng đặc), và trong `call_method`: `Array.prototype.push(x)`/`pop()` trên mảng đặc extensible (cùng guard `jsbuiltin2.fer` id 311/312; tắt khi `prof_on`). 43 ca guard tree = bc (setter/getter/readonly/frozen/sealed/prototype có chỉ số/mảng thưa/proxy…).

### 17.2 Bench lõi N lớn (`tests/js-bench/corebench.ps1`, ms wall, trung vị 5 vòng, 1 process mỗi lần, thô `data/j6d-core5-final.txt`, `data/j6d-core6-pop.txt`)
| bench | j6b bc | j6c bc | j6d bc | j6d vs j6b |
|---|---|---|---|---|
| prop_write 1M×4 | 917 | 1097 | **668** | −27 % (đạt mục tiêu ≤ 979) |
| array_push 4000×500 | 1584 | 1792 | 1641 | +3,6 % (trong nhiễu; mục tiêu ≤ 1625 trượt 1 %) |
| array_pop 3000×500 | 1255 / 1429 | 1360 | 1378 / **1303** | +10 % ở lần đo A, **−9 %** ở lần đo B (j6b 1429): nhiễu ±10 % giữa hai lần chạy, coi như bằng J6b |
Lần cuối (`core6-pop`, interleaved 5 vòng, j6b vs j6d cùng đợt): array_pop 1429 vs 1303. Không đuổi thêm.

### 17.3 Microbench một lượt (`js-bench/results-j6d.txt`: j0, j2, tree, bc, j6c-bc; 72 bench có số ở cả 5 chế độ; date_parse, string_build_large1/2, bigint* hỏng ở mọi chế độ như trước)
Trung bình nhân (72 bench): **bc nhanh hơn J0 4,96×, hơn J2 2,83×, hơn tree 2,27×, hơn bc J6c 1,03×** (J6c: 5,01× / 2,30× / 2,30×; J6c bc so J0 4,83× trong cùng lượt). Máy tải hơn lượt J6c nên tuyệt đối thấp hơn; so sánh theo cột trong cùng lượt là đúng. Một số bench bc > j6c hoặc > tree chỉ chênh một lượng tử 1 ms (array_prop_create 400/200, array_for_in 2000/1000, string_to_float 1000/600, float_toFixed/toExponential) hoặc là hàng 40–48 µs không đổi (prop_create_big 46000 vs tree 44000). Cổng J10 (≥ 10× vs J0) **chưa đạt**. `string_template` bc 150 (j6c 1500).

### 17.4 Suite và test (thô `data/j6d-*`)
- Cùng tập PASS/FAIL tree = `--bc` (diff rỗng ở cả 5), bằng mốc: test_closure 6/7, test_language.patched 21/28, test_loop.patched 16/18, test_loop 16/18, test_builtin 2/20 (tree 8 phút 45 giây, bc 9 phút 06 giây; cùng binary, `test_rope`). `data/j6d-suite-*-{tree,bc}.txt`.
- `ferra test` gốc **261 passed; 0 failed** (`data/j6d-ferra-test-root.txt`); shell-windows **43 passed; 0 failed** (`data/j6d-ferra-test-shell-windows.txt`).
- **`net_h2_headers_shape` FAILED một lần** trong lần chạy `ferra test` đầu (bị ngắt giữa chừng bởi khởi động lại app, log cụt). Diff J6d chỉ đụng `src/js*` và test, không đụng `net.fer`. Chạy riêng (`data/j6d-h2-headers-shape-rerun.txt`): ok; chạy lại đủ `ferra test` gốc: 261/0, test này ok. Kết luận: nhiễu môi trường lần đó, không do J6d (không tái hiện được; chưa chạy trên main).

### 17.5 Giới hạn (ponytail) và lỗi đã biết
- `Function.prototype.toString` của class VM trả text ctor, không phải text cả class.
- `super()` trong arrow function và arrow tạo trước `super()` rồi đọc `this` sau đó: không hỗ trợ ở VM (codegen từ chối → cả hàm về tree-walker; arrow tạo trước vẫn thấy TDZ).
- Đối số của `super(...)` tính trước kiểm "gọi một lần" (tree kiểm trước). Sửa: sinh kiểm trước đối số.
- Binding tên class bên trong được khởi tạo ngay sau `define_class`, là const không có TDZ: computed key đọc tên class thấy class thay vì ReferenceError.
- Hàm chứa class mà ctor/field không biên dịch được → cả hàm cha về tree-walker.
- **Lỗi có sẵn của tree-walker (không sửa):** `() => super.m()` trong method ném "Super has no prototype" (kiểm 25/12: `class B extends A { m(){ return (()=>super.m())(); } }` → tree ném, `--bc` trả 1 đúng spec). Đây là chỗ duy nhất đã biết tree ≠ bc; bc đúng, chưa có ca `jst_vm_both_modes` vì hai chế độ cố ý khác nhau.
- Đường nhanh `push`/`pop` tắt khi `prof_on`; chỉ mảng đặc, extensible, không có chỉ số trên prototype.

### 17.6 Còn ở tree-walker (không làm ở J6d; để J7+)
- Private `#x` (VM chưa có tra cứu hậu tố `#Class.x`), `super()` trong arrow.
- **module** (`dyn_import`, `import_module`, `import_meta`, `export_name`, 181–183, 191), **dvar/with/eval** (40–44, 184–190, 192–194), **`delete_var`**: vẫn nằm trong `j5ops`, rơi về tree-walker, ca tree = bc qua fallback. Không làm ở J6d theo quyết định Tech Lead (việc 4 bỏ qua).
- `await`, `yield`, `yield_star`, `initial_yield`, async-iter (133–135, `for await`): J7.
- Chưa kiểm: `FERB_JSDUAL`, trang thật ở `--bc`, GC ép buộc giữa vòng lặp global, realm/worker khác.

## 18. J7 — generator, async/await, for-await và async generator trong VM (nhánh `dotJ/j7`, base `01dd4aa` = main có J6d; §14–§17 giữ nguyên)

### 18.1 Làm gì
- **J7a generator** (`6fda5fd`): `initial_yield`/`yield`/`yield_star`, `next`/`throw`/`return`; opcode mới 196 `gen_not_ret`; `return()` chạy `finally` nội tuyến; bảng generator trong `jsvm.fer`, GC mark/sweep trong `js.fer`. Tree-walker không có generator nên 15 ca `jst_vm_generators` chỉ chạy bc với giá trị mong đợi viết tay.
- **J7b async/await** (`3708cfe`…`cb5f94d`): hàm async chạy trong VM (state kind 1 + promise; `await` = lưu frame + `js_promise_then` + microtask resume; tick như V8). 16 ca `jst_vm_async`. Top-level/module await vẫn ở tree-walker.
- **J7c for-await + async generator** (`2dea579`): request queue theo spec, đóng async iterator, `await` trong `yield`/`return`, async-from-sync iterator; 18 ca đối chiếu V8 trong `jst_vm_asyncgen`. Generator strict nay cũng nhận prototype VM. `jsrun page <html> --bc` (runner mới) chạy script trang trong VM.
- `await`, `yield`, `yield_star`, `initial_yield`, async-iter (133–135) đã bỏ khỏi `j5ops` (trừ các ca ponytail ở 18.5).

### 18.2 `await.html` khớp Chrome
`tests/pages/await.html` ở `jsrun page --bc` in 11 dòng, **diff rỗng** với `tests/pages/await.expected-chrome.txt` (đọc từ Chrome headless; thứ tự: sync start, a start, b start, sync end, a after await, b caught, micro, b done, timeout0, a after timer, a done a). Log `data/j7c-await-bc.log` (`vm_entries=18 calls_to_tree=15 fn_objs_fallback=0`).

### 18.3 Suite 5 file, tree = `--bc` (tuần tự, thô `data/j7c-suite-*-{tree,bc}.txt`)
| file | tree | bc | khác biệt |
|---|---|---|---|
| test_closure | 6/7 | 6/7 | không |
| test_loop | 16/18 | 16/18 | không |
| test_loop.patched | 16/18 | 16/18 | không |
| test_language.patched | 21/28 | **22/28** | `test_destructuring`: tree FAIL, bc PASS (bc đúng hơn, không thấp hơn mốc) |
| test_builtin | 2/20 | 2/20 | không (tree 677 s, bc 663 s; cùng fail `test_rope`, `test_line_column_numbers`) |
Cùng mốc J6d (§17.4) ở cả 5 file, riêng test_language.patched bc +1. Lần đầu chạy song song 10 suite thì test_builtin bc báo out of memory; chạy tuần tự thì ổn (`data/j7-checkpoint.md`).

### 18.4 Microbench một lượt (`js-bench/results-j7.txt`: j0, j2, tree, bc, j6d-bc = jsrun main @01dd4aa; 3 vòng, trung vị; 71 bench có số ở cả 5 chế độ; date_parse, string_build_large1/2, bigint* hỏng ở mọi chế độ như J6d; `sort_bench` j0 trống như J6d)
Trung bình nhân (71 bench): **bc nhanh hơn J0 5,13×, hơn J2 3,08×, hơn tree 2,59×, hơn bc J6d 1,01×** (J6d: 4,96× / 2,83× / 2,27×). J7 không làm chậm đường nóng của J6d: cột bc J7 = bc J6d trong ±1 lượng tử 1 ms ở mọi bench ngoài các ca dưới đây, đều đã soi lại:
- `string_concat` / `string_array_join`: lượt 3 vòng ra 220000 ns ở j2/tree/bc (j2 cũng 220000 ở J6d). Chạy lại riêng (j6d main vs j7c, tree và `--bc`, 3 vòng xen kẽ): tree 280/260, bc 260/240, j6d 280/260 → không hồi quy; cột tree/bc/j6d dùng số chạy lại.
- `arguments_read` (bc 2500 vs J6d 1250), `array_pop` (700 vs 400), `string_to_float` (1000 vs 600): chạy lại 5 vòng xen kẽ j6d vs j7 cùng `--bc` ra đúng bằng nhau (1250/1250, 400/400, 400/400) → nhiễu máy; cột bc dùng số chạy lại.
- Năm lệch lớn nhất còn lại (bc J7 / bc J6d): `empty_do_loop` 100/200, `array_length_decr` 500/750 (cả hai lượng tử/nhiễu 1 ms), `array_for_in` 2000/1500, `string_to_int` 1000/800, `weak_map_set` 17000/18000. Không có bench nào lệch có hệ thống.
- Chưa chạy `corebench.ps1` (N lớn) ở J7; microbench một lượt đủ để kết luận không hồi quy vì J7 không đụng đường `put_field`/`push`/`pop`. Cổng J10 (≥ 10× J0) **chưa đạt** (5,13×).

### 18.5 Test và giới hạn
- `ferra test` gốc **264 passed; 0 failed** (`data/j7-ferra-test-root.txt`, kèm `jst_vm_generators`, `jst_vm_async`, `jst_vm_asyncgen`); shell-windows **43 passed; 0 failed** (`data/j7-ferra-test-shell.txt`).
- ponytail: `yield*` trong async generator vẫn ở tree-walker (codegen từ chối, cả hàm rơi về tree). Top-level/module await ở tree. Chunk của slot generator không co lại (J8 dọn).  Hàm async chứa opcode ngoài whitelist (module, dvar/with/eval, private #x) rơi về tree-walker, ở đó await promise đang pending vẫn báo "not supported" (ghi từ J7b, chưa kiểm lại ở J7c).
- Chưa kiểm: generator/async trên trang thật ngoài `await.html`, `FERB_JSDUAL`, GC ép buộc giữa vòng `for await`, realm/worker khác, `corebench` J7.

## 19. J8: GC trong VM (nhánh `dotJ/j8`, base main @908588a)

### 19.1 Thiết kế
- Vấn đề: biến cục bộ Ferra giữ JsVal (tree-walker, native, host) không scan được, nên GC chỉ chạy ở điểm an toàn của host (`web_gc_point`, cuối `js_run`). Vòng lặp dài trong hàm VM không bao giờ thu rác.
- Giải pháp "mốc sinh" (born-sequence watermark): mỗi hàng object/env có số thứ tự cấp phát (`vx.ob[]`, `vx.eb[]`, `vx.seq` tăng đơn điệu). Mỗi lần vào VM (`jvm_call`, `jvm_gen_exec`, `js_run_microtasks`) đặt `vx.wm = vx.seq` (khôi phục khi ra; `-1` = ngoài VM = GC đầy đủ như cũ). GC khi `wm >= 0` ghim (coi là gốc) mọi hàng sống sinh trước `wm`; chỉ hàng sinh sau lần vào VM trong cùng cuộc gọi mới được thu. Nhờ đó mọi local Ferra bên ngoài lần vào VM an toàn.
- Điểm GC: `jvm_run` mỗi 64 bước (giữa hai lệnh, sau `js_step`) khi `alloc_since_gc > vx.gc_lim`; `js_run_microtasks0` giữa các job. `gc_lim` = max(20000, số object sống sau GC trước).
- Gốc VM: `vs_k/vs_o` đến `sp` (`vs_top`), `rt0..rt2` (fnobj, this nếu tk==5, new.target của frame đang chạy), mọi frame đã lưu `fr_i` (fnobj, this, new.target), slot generator/async (`jvm_gen_mark`), hằng bytecode kiểu object (`ck_o`). Cell/env đi theo closure qua mark hiện có.
- Sửa lỗi có từ trước: `js_collect_run` `truncate(0)` `o_free`/`en_free` trước sweep nên mất hàng trống đã có (rò hàng); bỏ hai truncate.
- `jvm_gen_compact`: dồn chunk slot generator khi `gs_k.len() >= 2*used + 4096` (dọn ponytail §18.5).
- Cờ stress `FERB_JSGC_STRESS=1`: ép GC mỗi ~1000 lệnh VM (kiểm mỗi 64 bước, cộng dồn) và giữa job microtask. Core Ferra **chưa có đọc biến môi trường trên Windows**, nên: Linux đọc `net_env`; Windows đọc **file tên `FERB_JSGC_STRESS` trong thư mục làm việc, byte đầu `1`**. Trong code: `js_gc_stress_set(vm, true)`.
- Đổi tên: thân cũ `jvm_call` -> `jvm_call_in`, `jvm_gen_exec` -> `jvm_gen_exec0`, `js_run_microtasks` -> `js_run_microtasks0` (hàm cũ là wrapper đặt/khôi phục `wm`).

### 19.2 Test bộ nhớ (`jst_gc_vm_closures`, `jst_gc_vm_generators`, `jst_gc_vm_for_await`; `--bc`; thô `data/j8-mem-numbers.txt`)
Mốc = sau 10% vòng lặp (kèm GC host đầy đủ để đếm); cuối = sau 100%. Điều kiện: cuối ≤ 1,2× mốc (+4096 hàng độ lệch bước tăng arena) cho hàng object, object sống, hàng env, chunk slot generator; và `gc_young > 0` (GC chạy trong VM).
| test | vòng | hàng object mốc→cuối | object sống mốc→cuối | hàng env | chunk gen | `gc_young` |
|---|---|---|---|---|---|---|
| closures (closure + object mỗi vòng) | 10⁶ (10⁵ + 9·10⁵) | 20459 → 20481 | 440 → 440 | 2 → 2 | 0 → 0 | 199 |
| generators (tạo generator, next 1–2 lần) | 10⁶ | 20454 → 20454 | 447 → 447 | 2 → 2 | 0 → 0 | 124 |
| for await (stress bật, GC ép giữa chừng) | 10⁵ vòng ngoài × 2 phần tử | 778 → 778 | 440 → 440 | 2 → 2 | 11 → 11 | 9523 |
Trước J8 cùng vòng closure không thu hàng nào trong VM (arena tăng theo số vòng). Với stress ở closure: hàng object 579 → 601, `gc_young` 32226.

### 19.3 `ferra test` (thô `data/j8-ferra-test-{root,shell}-{normal,stress}.txt`)
| | thường | stress (`FERB_JSGC_STRESS`) |
|---|---|---|
| gốc | **267 passed; 0 failed** (47 phút) | **267 passed; 0 failed** (49 phút) |
| shell-windows | **43 passed; 0 failed** (9 phút) | **43 passed; 0 failed** (8 phút) |
Gốc 267 = 264 của J7 + 3 test mới. Cờ stress có hiệu lực ở gốc (kiểm bằng `gc_young` 199 -> 32226). Với shell-windows chưa in số đếm GC ra để chứng minh; file cờ đặt đúng thư mục chạy `ferra test` (`shell-windows/`) và các test đó đi qua `web_page_from_html` -> `js_new`.

### 19.4 Suite 5 file, tuần tự (thô `data/j8-suite-*`)
| file | tree | bc | mốc J7 (tree / bc) |
|---|---|---|---|
| test_closure | 6/7 | 6/7 | 6/7 / 6/7 |
| test_loop | 16/18 | 16/18 | 16/18 / 16/18 |
| test_loop.patched | 16/18 | 16/18 | 16/18 / 16/18 |
| test_language.patched | 21/28 | **22/28** | 21/28 / 22/28 |
| test_builtin | 2/20 (808 s) | 2/20 (719 s) | 2/20 / 2/20 (677 / 663 s) |
Không dưới mốc J7. Trang `await.html` với `--bc`: log `data/j8-await-bc.log` giống hệt `j7c-await-bc.log`.

### 19.5 Microbench một lượt (`js-bench/results-j8.txt`: j7tree/j7bc = `jsrun-j7c`, j8tree/j8bc = jsrun `dotJ/j8`; 3 vòng xen kẽ, trung vị; 65 bench)
- Trung bình nhân J8/J7 (63 bench, bỏ `string_concat`/`string_array_join` lỗi 220000 như J7): **tree 0,985, bc 0,942**. Chi phí thêm: một lần ghi `ob/eb` mỗi lần cấp phát và wrapper `jvm_call`; không đo thấy.
- 13 bench lệch >10% ở vòng đầu (lượng tử 1 ms) đã chạy lại 5 vòng xen kẽ (`results-j8-rerun.txt`, `data/j8-cmp-rerun-stdout.txt`): bc bằng J7 ở tất cả. Còn lệch tree 1 lượng tử (`prop_update` 500→750, `float_arith` 2000→3000) và vài bench tree/bc ở lượng tử 1 ms (`array_length_read`, `array_for_of`, `math_min`, `regexp_replace`); J8 không đổi đường tree ngoài ghi `ob/eb`. Không bench nào chậm >10% ở bc.
- Chưa chạy `corebench.ps1` (N lớn) ở J8.

### 19.6 Giới hạn (ponytail)
- GC giữa VM chỉ thu object sinh **sau** lần vào VM trong cùng cuộc gọi. Rác từ lần vào ngắn trước đó hoặc từ lát async trước là "cũ" với lần vào sau, chỉ GC host đầy đủ mới thu. Nâng cấp: scan được local Ferra (shadow stack) hoặc chỉ đi qua hàm GC an toàn ở mọi native.
- Vòng lặp ở gốc script vẫn chạy trong tree-walker, không có GC giữa script (vòng phải nằm trong hàm VM).
- Chuỗi và symbol không bao giờ bị thu.
- Cờ stress trên Windows qua file trong cwd (xem 19.1); khi core có `std::env` thì đổi sang biến môi trường.
- Chưa kiểm: worker/realm khác, trang thật ngoài `await.html`, `corebench`.
