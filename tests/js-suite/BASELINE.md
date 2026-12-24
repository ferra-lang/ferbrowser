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
