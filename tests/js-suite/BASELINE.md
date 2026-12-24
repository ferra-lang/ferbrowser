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
| test_loop.js | **0/18** — cả 18 hỏng vì 1 dòng prelude `for(var k = 2 in {...})` (SyntaxError line 144); số pass thật chưa biết |
| test_builtin.js | **2/20** (pass: enum, symbol; thiếu std/os, Float16Array, WeakRef, BigInt toán tử, generator…; chạy 696 s, `test_rope` 693 s) |
| Tổng | 27/74 |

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

CHƯA đo: `load` bằng `shell-windows.exe` với dòng `mark` như Đợt 1 (PLAN ghi ivivu 22.2 s, youtube 7.7 s tại `c5a833c`). Lý do: giới hạn tiết kiệm RAM/khoá build và hội thoại; số trên là đường `web_page_load` (không có luồng song song/tải ảnh của shell) nên KHÔNG so trực tiếp với 22.2 s. Việc đo lại bằng shell cần làm trước J1 nếu muốn mốc chính xác. Số ivivu trên Linux (50 s) lớn hơn Đợt 1 vì chuỗi tải tuần tự + TLS trong `web_page_load`.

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
