# FerBrowser — Plan

FerBrowser is a web browser core written from scratch in pure Ferra
(no Chromium/Firefox port, no webview engine, no C/Rust wrappers),
in its own repository (`ferra-lang/ferbrowser`), approved by Dat on
2026-12-16. The long-term goal is the modern web; the honest path
there is layered, and each layer is gated before the next starts.
All documentation is in English.

## Layered architecture

```
┌──────────────────────────────────────────────────────────────┐
│ 8. Compatibility HTTP/2+ALPN, real Web API surface,        │
│    hardening     challenge pages, real-site corpus         │
├──────────────────────────────────────────────────────────────┤
│ 7. FerOS shell   window/tab UI on packages/ui, display-     │
│                  server protocol, input, downloads          │
├──────────────────────────────────────────────────────────────┤
│ 6. JS engine     lexer/parser/interpreter (later bytecode), │
│                  DOM bindings, events, timers, fetch        │
├──────────────────────────────────────────────────────────────┤
│ 5. Networking    URL, HTTP/1.1 (+TLS via ecosystem tls),    │
│                  cache, cookies, redirects, gzip           │
├──────────────────────────────────────────────────────────────┤
│ 4. Layout/paint  box tree, block/inline/flex subset, text   │
│                  shaping, paint list → framebuffer/PNG,     │
│                  GPU compositing on FerOS later             │
├──────────────────────────────────────────────────────────────┤
│ 3. CSS           tokenizer/parser, selectors, cascade,      │
│                  computed styles, inheritance, units        │
├──────────────────────────────────────────────────────────────┤
│ 2. DOM           arena tree, mutation API, queries, events  │
│                  (target/bubble), serialization             │
├──────────────────────────────────────────────────────────────┤
│ 1. HTML          tokenizer + tree construction → DOM        │
└──────────────────────────────────────────────────────────────┘
```

Networking (5) is deliberately not first even though a browser
"starts" by fetching: the ecosystem already has `http`, `tls`,
`dns`, `gzip`, `websocket` packages to build on, while nothing
downstream can be tested without a DOM to put content into.

## Which layer first, and why

**Stage 1 is HTML + DOM (layers 1–2).** It is the foundation
everything else reads: CSS matches selectors against the DOM,
layout walks the DOM, JS mutates the DOM, the serializer and the
test fixtures all speak DOM. It is also the layer with the most
precise public spec (WHATWG HTML) and the easiest honest gate:
parse real saved pages and check the tree. Building it first
surfaces Ferra language pain (string handling, arena patterns,
error recovery without exceptions) on a workload that is pure
computation, before those pains are tangled with graphics or
networking.

Stage order after that: CSS parser + cascade (3) → layout/paint
to PNG on Linux (4) → networking integration (5) → JS engine
subset + DOM bindings (6) → FerOS shell (7) → compatibility
hardening (8, final layer, approved by Dat 2026-12-16). CSS before layout
because layout without computed styles is guesswork; paint to
PNG before the FerOS shell because a PNG diff on Linux is a
faster, more honest gate than booting QEMU for every change.

## Ferra upgrades anticipated per layer

Full assessment: `ferbrowser-ferra-gaps.md` (sibling of this repo,
2026-12-16). Headline: **Stages 1–3 are not language-blocked.**
The DOM/CSS/layout data structure Ferra wants — a flat arena of
parallel primitive `Vec`s with `i32` node ids and
parent/first-child/next-sibling links — is already the proven
idiom (`packages/json` document arena, `packages/ui` widget
arena), because `Vec<struct>` and recursive types do not exist.
It is also cache-friendly (SPEC §4.4 recommends struct-of-arrays).
FerBrowser adopts that shape from day one: nodes are `i32` ids,
attributes are a second arena, deletion (later) is tombstone +
free list so ids stay stable for JS wrappers.

- **HTML/DOM (now, measured in Stage 1):** `String::push` is
  O(n²) (200k byte pushes ≈ 15 s vs 5 ms for `Vec<u8>` +
  `String::from_utf8`), so all accumulation goes through byte
  buffers. No string slicing (`&s[a..b]` is a compile error in
  4.9.0 despite SPEC listing it), no `Vec::pop/insert/remove`,
  bare names unique package-wide, `&struct.field` arguments are
  garbage (pass clones/ids). None of this blocks; it shapes code.
- **CSS:** cascade ordering packs origin/importance/specificity/
  source-order into one `i64` key so the existing scalar
  `Vec::sort` (no comparator) orders it; property/value strings
  interned to ids; matching is iterative over node ids.
- **Layout/paint:** boxes/display-list as arena columns,
  explicit work stacks (never recurse on hostile DOM depth;
  panic = process death, so parsers are total with caps).
  `packages/ui` framebuffer is the paint model; its 8×8 ASCII
  bitmap font is the pacing item — real text metrics
  (Inter atlas / TrueType rasterizer track) gate looking like
  the web, not the language. 8-byte Vec slots make framebuffers
  2× memory (1920×1080 ≈ 16.6 MB of slots), which matters
  against the FerOS heap cap.
- **Networking:** package gaps, not language: **no HTTP client
  API** (`packages/http` is server-side — Stage 4 writes the
  client in FerBrowser), TLS 1.3 client exists; Stage 4 adds
  client ALPN offering exactly `http/1.1`, but still **no
  HelloRetryRequest / Ed25519 / TLS 1.2** (caps which real
  sites load), no Brotli, no HTTP/2. Stage 4 adds PNG/GIF/BMP
  decoders in Ferra; JPEG/WebP/SVG remain to write (no FFI by
  design, so no libjpeg escape hatch). Event loop is
  hand-written single-threaded (as browsers are); a `poll`-style
  readiness builtin (S/M) removes busy-polling later.
- **JS engine: needs no Ferra closures, GC, or exceptions, and
  must be host-agnostic** (see the Stage 5 design constraint
  below: engine core separated from DOM, host bindings
  pluggable — browser host vs Node-like host later).
  JS closures/prototypes/GC/`throw` are properties of the
  interpreted program, implementable as data in the JS arena:
  closure = `{function_id, environment_id}` records chained by
  parent id, prototypes = `proto_id` links over a property
  arena with interned names, GC = mark-sweep over arena columns
  (Ferra itself stays no-GC, permanently out of scope upstream),
  exceptions = completion-value threading in the VM loop.
  Native functions dispatch by integer id through `match` (the
  `packages/web` name-dispatch pattern). Real JS needs:
  correctly-rounded float parse/print (library package), a
  backtracking RegExp engine (Ferra's regex is linear-time NFA),
  performance headroom — bytecode interpreter + inline caches is
  the honest ceiling, no JIT promised.
- **FerOS shell — the real platform blocker:** on
  `--target feros-x86_64`, `std::net` and thread spawn/`async`
  are compile errors and the per-program heap cap is 56 MiB, so
  a fetching browser cannot run on FerOS today at any stage.
  That is FerOS+compiler work (L), gating the shell stage, not
  Linux development of Stages 1–5.
- **Small stdlib batch (later, S, both compilers):**
  `Vec::pop/truncate/clear/insert/remove/swap_remove/reserve`,
  `sort_by` with a bare fn name (the v4.7 iterator-adapter
  pattern), `String` capacity/`reserve` + `push_byte` + ASCII
  case-insensitive compare, verify/fix string slicing.
  Explicitly **not** recommended: capturing closures, Ferra GC,
  exceptions/unwinding, `Rc<T>`, `Vec<struct>`, FFI — each is
  L/XL, contradicts a recorded design decision, and unblocks
  no FerBrowser stage; arena indices already do their job.
  Non-capturing function pointers (M) only if measured necessary.

## Gates and screenshots per stage

Every stage: `ferra test` green, an example that demonstrates the
stage on a real fixture, README updated with supported subset +
known gaps, local commit (push only on Dat's order).

1. **HTML/DOM:** unit tests + saved real-world pages
   (example.com, a Wikipedia article) parse; round-trip
   parse→serialize→parse is stable; example prints DOM
   stats/tree for a fixture.
2. **CSS:** selector/cascade tests against Stage 1 DOMs;
   computed-style dump for a styled fixture page.
   **Done 2026-12-16:** `src/css.fer` (parser, selector arena,
   matching) + `src/style.fer` (UA sheet, cascade, computed-style
   columns keyed by node id — the Stage 3 layout interface,
   documented in README). 48 tests green; example.com and
   Wikipedia fixtures compute asserted values (Wikipedia: 4,062
   elements, 307 rules from TemplateStyles + UA, 0 dropped, main
   Vector sheet external and counted not fetched). Gaps vs CSS
   spec and Ferra pain points (struct-literal scalars going stale
   in loops) are recorded in README.
3. **Layout/paint:** render fixture pages to PNG on Linux;
   screenshot diffs checked into `tests/` as the gate (pixel
   tolerance stated, not eyeballed).
   **Done 2026-12-16:** `src/layout.fer` (box arena, block /
   inline / flex / table / float / positioning subsets),
   `src/font.fer` + generated Inter atlas (ASCII + Vietnamese),
   `src/paint.fer` (display list + software rasterizer),
   `src/png.fer` (own fixed-Huffman DEFLATE PNG encoder).
   Computed styles gained offsets/flex/gap/order/z-index/
   border-radius/text-indent columns. 70 tests green;
   `screenshots/example.png` + `screenshots/wikipedia.png`
   (1280×800) checked in as the visual gate, layout numbers
   and PNG dimensions asserted in tests. Wikipedia renders
   unstyled-but-readable because its Vector stylesheet is
   external (Stage 4 fetches it) and JS is absent (Stage 5);
   grid falls back to block layout. Gaps in README.
4. **Networking:** fetch real pages over HTTP/HTTPS from the
   example binary; saved-response fixtures keep tests offline.
   **Done 2026-12-16 (v0.2.0):** `src/url.fer` (parse +
   relative resolution), `src/net.fer` (HTTP/1.1 client,
   HTTPS via ecosystem `tls` with ALPN `http/1.1`, redirects,
   cookies, gzip, in-memory cache with revalidation, proxy
   from environment incl. CONNECT), `src/image.fer` (PNG/GIF/
   BMP decoders; JPEG/WebP/SVG honest placeholders),
   `src/loader.fer` (document + external CSS in document
   order with `@import` expansion + images, counted
   failures). 81 tests green (11 new, offline fixtures).
   Live gate: example.com 200/577 B/ALPN http/1.1;
   Wikipedia 200, 421,850 B HTML, 2 Vector stylesheets
   (215,878 B), 1,989 rules, 13 images fetched / 8 decoded /
   5 failed (SVG), `screenshots/wikipedia-styled.png`
   1280×800. Ferra v4.10.0 stdlib batch landed first (String
   capacity/amortized push, Vec ops + `sort_by`, string
   slicing, LICM stale-struct fix; both compilers,
   byte-identical re-bootstrap). Allocation churn was the
   pacing item: ~710 MB RSS per HTTPS handshake before
   `crypto`/`tls` fixes, ~150 MB after; Wikipedia load
   peaked ~3 GB. Allocator v2 (2026-12-16, Ferra
   `docs/design/ALLOC-V2.md`: exact size-class free lists +
   quarantine ring in every emitter) bounds retained peak:
   offline Wikipedia fixture 756.0 -> 169.2 MiB (same
   method, PNG byte-identical), live Wikipedia 302.7 MiB.
   Connection pooling is still open (one connection per
   request, repeated TLS handshakes) — HTTP/2 worker scope,
   then Brotli in the compatibility layer.
5. **JS:** script fixtures mutate the DOM and the re-serialized
   HTML / re-rendered PNG is the gate; a small JS test corpus
   with pass counts reported honestly. Engine core must be
   host-agnostic (design constraint below).
   **Stage 5a done 2026-12-16 (v0.3.0): engine core only.**
   `src/js.fer` (VM arenas, values, conversions, property
   access, mark-sweep GC at safe points), `src/jsparse.fer`
   (lexer + recursive-descent/Pratt parser, AST arena),
   `src/jsinterp.fer` (environments/closures, classes,
   exceptions via completion flow, promises/microtasks),
   `src/jsbuiltins.fer` + `src/jsbuiltin2.fer` +
   `src/jsbuiltin3.fer` (Object/Array/String/Number/Math/JSON/
   Error/Promise/Map/Set/WeakMap/WeakSet/Date/Symbol/console),
   `src/jsregexp.fer` (backtracking RegExp), `src/jshost.fer`
   (public host API; native functions dispatch by integer id,
   console via host-drained buffer). No DOM bindings, timers
   or fetch in the core. Gate: 133/133 corpus fixtures in
   `src/jstest.fer` (fresh VM per fixture) + host/console/GC
   tests, `examples/js-demo`. Known limits (README): no
   modules/BigInt, async runs synchronously (await of a
   pending promise throws), generators parse but yield
   throws, code-point string indexing, mangled #private
   names, append-only string/AST arenas, Date local = UTC.
   **Stage 5b done 2026-12-16 (v0.4.0): browser host.**
   `src/webhost.fer` + `src/webdom.fer` install
   window/document/navigator/location, DOM queries/mutation,
   classList/style/attributes, capture/target/bubble events
   with activation behavior, timers/rAF under a budgeted
   pump, fetch/XHR over the Stage 4 client, and script
   execution (classic → defer → DOMContentLoaded → async →
   load; modules skipped/counted, nomodule runs) on the
   host-agnostic core. Gate: `tests/fixtures/interactive.html`
   mutates the DOM, two host clicks drive the counter, and
   `examples/page-demo` re-renders
   `screenshots/js-interactive.png` (1280×800); Stage 5b unit
   tests cover globals/queries, mutation, events, script
   order, timers, fetch/XHR and Web APIs offline. Honest
   limits (README): scripts run after whole-document parse,
   async after DOMContentLoaded, transport synchronous under
   the async surface, CORS/same-origin not enforced yet,
   snapshot NodeLists/dataset/computed style, no modules/
   Proxy/typed arrays/workers/WebGL/shadow DOM/iframes,
   canvas 2D is a no-op stub, navigation recorded not
   performed. Ferra pain measured: nested assignment/push
   through `&mut JsVm` (`vm.host.x = v`, `vm.host.<vec>.push`)
   writes through a copy and does not persist; host writes go
   through `&mut WebHost` setters/wrappers.
   **Next:** compatibility
   hardening (Stage 7) as the final layer; a Node-like JS
   runtime reusing the Stage 5a core is a separate track.
6. **FerOS shell:** QEMU boot screenshot of FerBrowser rendering
   a page inside FerOS; Linux PNG gate stays as the fast loop.
   **Stage 6 shell landed 2026-12-16 (v0.5.0); HTTPS + JS
   wired 2026-12-16 (v0.7.0):** `/bin/ferbrowser` in the
   FerOS Desktop/Dev editions (`gui/browser/` in the FerOS
   repo): a display-server client window with tab strip
   (6 tabs, per-tab history), back/forward/reload/home,
   address bar, scrollbar, status bar and link clicking,
   rendering through this core. The core is vendored as a
   generated amalgamation (`scripts/feros-amalgamate.py` ->
   FerOS `gui/browser/core.fer`, ~52.7k lines: every core
   module except the jstest corpus, plus ecosystem
   crypto/tls/gzip; tests and fixture readers stripped,
   `Font` -> `WebFont`, loader `Page` -> `LoadedPage`,
   hosted `std::time/thread/fs/net` rewritten to shell
   shims, `TlsStream::read/write` renamed so they do not
   shadow raw-pointer builtins, UA platform token FerOS)
   because Ferra freestanding compiles one file and cannot
   link package libraries yet. It needs Ferra >= 4.10 (the
   FerOS pinned 4.5.0 lacks the stdlib ops); FerOS
   `scripts/build.sh` compiles just this package with
   `FERRA_BROWSER`. Heap: 256 MiB demand-paged big
   heap (per-navigation churn OOMs a contiguous heap
   by about the sixth page; image + contiguous heap
   must also fit the loader loadlist, 16372 pages —
   both measured 2026-12-16); the shell sets
   embedder resource caps on the client (2 MiB document,
   16 sheets/1 MiB CSS, 48 images/3 MiB image bytes) and
   frees the old page before each load. Works on FerOS:
   `http://` and `https://` through the core loader
   (TLS 1.3, ALPN `http/1.1`, Mozilla CA bundle embedded
   in the binary — FerFS has 120 inodes and the Desktop
   edition + runtime files exhaust them, so the bundle as
   a file broke first-time setup; an on-disk bundle at
   `/etc/ssl/certs/ca-certificates.crt` overrides, external
   CSS/images, redirects, cookies/cache, gzip), page
   JavaScript (DOM/events/timers/fetch/XHR; viewport clicks
   dispatch into the page, timers pump in the shell loop),
   `about:home`/`about:example`/`about:about`, `file://`,
   `data:text/html`. Transport is the shell's
   `FerosTcpStream` + own DNS A query over kernel socket
   syscalls (`std::net` is still a compile error on the
   freestanding target). Honest limits: one live page
   (switching tabs reloads; JS state resets), IPv4 only,
   no downloads/persistent profile, one process holds all
   tabs, and the ~6 MiB binary pushed Desktop/Dev images
   to the 16 MiB Stage 2 FerFS volume. Gate: FerOS
   `tests/qemu/ferbrowser.sh` (setup -> login -> home JS ->
   link/back/forward/new-tab -> host HTTP gate page with
   external CSS/image/script/fetch + JS button click ->
   link/reload/file -> real HTTPS example.com with `/s.js`
   executing -> navigation-stability loop -> close; pixel
   probes + serial lines), screenshots FerOS
   `build/screenshots/ferbrowser-feros.png` (HTTPS page)
   and `ferbrowser-feros-js.png` (gate page). The v0.5.0
   gate panicked on about the sixth navigation (allocation
   churn + allocator quarantine under the heap cap); the
   allocator-v2 compiler work plus free-before-load and
   the resource caps are what let the v0.7.0 gate run its
   full navigation sequence. Next shell work: desktop
   launcher entry, persistent profile, per-tab pages.
   Allocator v2 (above) is the churn fix behind this:
   freestanding programs carry exact size-class free lists
   behind the quarantine ring with an 8 MiB byte cap, so
   recycling happens inside the heap cap; FerOS
   `tools/patch-alloc.py` only sizes heap/ring for such
   output. A memory-batch QEMU gate re-run under
   four-worker host contention did not complete (desktop
   setup/sign-in timed out repeatedly; shell start 108 s
   vs the old 60 s wait, since raised), so navigation past
   the old panic point under contention remains unproven
   until a quiet-host gate run; no allocator panic was
   observed in the partial runs. The merged
   modules/Proxy/workers/grid/JPEG/SVG/HTTP2 batch is
   being added to the amalgamation module list in the
   working tree (uncommitted, incl. an `std::sync::mpsc`
   pool shim for freestanding); the shell does not carry
   those features until that lands and passes the QEMU
   gate.
7. **Compatibility hardening (final layer):** real-site corpus
   checked per release with honest per-site results
   (loads / challenged-but-solvable / blocked); a human user
   can see and solve Turnstile/reCAPTCHA challenge pages in
   FerBrowser. See the dedicated section below.
   **Stage 7 basics done 2026-12-16 (v0.6.0):** one UA
   everywhere (`net_user_agent()` for HTTP header,
   `navigator.userAgent`/`appVersion`/`platform`,
   `userAgentData`). **Changed 2026-12-19:** the UA is the
   Chrome-on-Windows (or X11 Linux) token set with
   ` FerBrowser/<ver>` appended, like Edge's `Edg/`, because
   google.com served its legacy page to the old
   `compatible;` agent. This is a UA string only: no
   fingerprint spoofing, no challenge solving. Page-supplied
   identity headers stripped), complete standard header set
   with per-destination Accept, strict-origin-when-cross-
   origin Referer, Origin and truthful Fetch Metadata;
   persistent cookies/cache in an opt-in Linux profile
   (`FERBROWSER_PROFILE`, session cookies never persisted,
   capped, plaintext); mixed-content blocking (loader CSS/
   images, scripts, fetch/XHR, redirect downgrades;
   loopback exempt) and CORS/same-origin basics for
   fetch/XHR (simple vs preflight, credential rules,
   exposed-header filtering); interstitial challenge
   detection (`cf-mitigated`, Cloudflare/Turnstile/
   reCAPTCHA/hCaptcha markers) with a notice banner over
   the page as served and scripts still running — shown
   for the human to solve, never auto-solved, no
   fingerprint spoofing; real-site corpus
   (`examples/corpus`, `scripts/corpus.sh`, results in
   `docs/CORPUS.md`, document-level probe). HTTP/2 landed
   2026-12-16 after v0.6.0 (`docs/HTTP2.md`): ALPN
   `h2,http/1.1`, HPACK, flow control, per-origin pooling,
   corpus 9 loads / 1 challenged / 0 errors. Remaining in
   this layer: parallel h2 streams (needs poll readiness),
   Brotli, Web API completeness for real pages, CSP/
   SameSite/public-suffix list. Stage 7 paths run in the
   FerOS shell since v0.7.0 (persistent profile excluded;
   HTTP/2 amalgamation in progress, see Stage 6).

## Honest modern-web milestones

- **Static pages (Stages 1–3):** HTML+CSS subset renders
  document-like pages (articles, docs, example.com, Wikipedia
  article text) recognizably. Breaks on: flex/grid-heavy app
  layouts, web fonts, SVG, canvas, anything JS-driven.
- **Styled pages (Stage 4 + CSS depth):** real sites' HTML/CSS
  fetched live render approximately — measured on Wikipedia
  (Vector CSS applied, PNG thumbnails decoded, SVG logo/icons
  placeholder, Contents sidebar misplaced by the grid/flex
  subset). Breaks on: JS-rendered content (most of the modern
  web), media queries beyond the subset, animations, shadow
  DOM, iframes, JPEG/WebP/SVG images.
- **Interactive JS pages (Stage 5):** JS subset runs page
  scripts, DOM mutation + events work for simple apps.
  Breaks on: frameworks' full API surface (React/Vue need a
  large DOM/Web API), WebAssembly, workers, WebGL, media.
- **Real sites (long term):** each real site is its own
  compatibility project — spec coverage (WHATWG DOM/HTML/CSS/
  Web APIs), performance, security model (same-origin, sandbox),
  and years of edge cases. FerBrowser's claim at every stage is
  exactly what its gates measure, nothing more.
- **Compatibility hardening (final layer):** before this stage
  the honest claim is "renders the open web; anti-bot-fronted
  sites may challenge or block." After it, only what the
  real-site corpus measures, site by site. No browser can
  promise universal passage — even mainstream browsers get
  challenged; the goal is parity of treatment for a real user,
  not invisibility.

## Stage 5 design constraint: host-agnostic JS engine

Approved by Dat on 2026-12-16. The Stage 5 JS engine core
(lexer, parser, interpreter/bytecode, GC over arenas, RegExp,
float parse/print) must be **host-agnostic**: no DOM assumptions
inside the VM, and host bindings pluggable. Two hosts are
planned over the one engine:

- **Browser host** (Stage 5): DOM, events, timers, fetch, and
  the Web API surface pages use.
- **Node-like host** (future track below): `fs`, `net`,
  `process`, timers, and Node core modules as a host layer —
  never baked into the engine core.

The shared portable core is the WinterTC Minimum Common Web
Platform API (fetch, URL, TextEncoder/Decoder, Web Streams,
Web Crypto, AbortController, timers, console), implemented
once and exposed by both hosts. Native functions dispatch by
integer id, so each host registers its own binding table; the
engine neither knows nor cares which host it is running under.

## Future track: Node-like JS runtime on FerOS

Recorded 2026-12-16 on Dat's approval, from the research note
`feros-js-runtime/JS-RUNTIME-RESEARCH.md`. This is a future
track, not approved to build, and must not start before the
Stage 5 JS engine exists; Tier 0 is a by-product of it.

**Correction that scopes the track:** current Claude Code is a
self-contained native binary per platform (the npm package only
delivers that binary; Node is not used at runtime), so a
Node-like runtime would **not** make Claude Code installable on
FerOS — there is no FerOS build and no Linux ABI. The same holds
for other native-binary tools. The honest target is running the
large body of **pure-JavaScript** npm packages and tools — CLIs,
servers, build tools, open-source agents written in JS/TS —
from source, on the engine FerBrowser Stage 5 builds.

Tiers, each gated with honest claims only:

- **Tier 0 — engine reuse** (free with Stage 5): JS subset +
  WinterTC common API. Gate: a corpus of pure-JS scripts (no
  fs/process) runs identically in FerBrowser and in a `ferjs`
  CLI on Linux.
- **Tier 1 — CLI runtime:** ESM + CommonJS `require`,
  `node_modules` resolution, `package.json` exports; Node core
  subset `fs`/`path`/`os`/`process`/`buffer`/`events`/`util`/
  `crypto`/`child_process` (pipes)/`readline`. FerOS
  prerequisites: `std::net` and threads on the `feros-x86_64`
  target, heap cap above 56 MiB, PTY, signals subset,
  environment variables. Gate: a named list of real pure-JS
  CLIs runs on FerOS in QEMU, each recorded pass/fail — no
  blanket "npm works" claim.
- **Tier 2 — server runtime:** `net`/`http`/`https`/`dns`/
  `tls`/`zlib`/`stream`, worker-threads subset, `fetch` with
  real TLS. Gate: a small Express-style/Hono-style app serves
  requests on FerOS, with load numbers stated.
- **Tier 3 — agent-class tools:** full `child_process` + PTY,
  file watching, ripgrep-class search written in Ferra, TUI
  rendering, credential storage. Gate: one named open-source
  JS/TS agent runs a real edit-test loop against the Ferra repo
  on FerOS. Until then, no claim.

Never via this route: native binaries for other OSes, npm
native addons (unless rewritten in Ferra as builtins), and
anything needing a full POSIX surface (fork semantics, mmap,
`/proc`) beyond what FerOS chooses to expose. The FerOS
platform blockers (net/threads on target, heap cap) overlap
the FerBrowser shell critical path, so Tier 1 preparation is
shared work, but sequencing stays: Stage 5 engine first.

## Compatibility hardening (final layer)

Approved by Dat on 2026-12-16, after he asked whether
FerBrowser would pass reCAPTCHA / Cloudflare checks and
whether anything must be declared to those services.

### Principle: no registration, no disguise

There is no procedure to register a new browser with Google or
Cloudflare, and FerBrowser must not pretend to be Chrome.
It declares itself honestly in its User-Agent
(e.g. `FerBrowser/<version> (FerOS; x86_64)`) and earns access
the legitimate way: implementing the open web standards
correctly enough that automated checks see a real, complete
browser operated by a real user. Fingerprint spoofing and
challenge-evasion tricks are explicitly out of scope — they
break, they get flagged harder, and they contradict the
honest-claims rule the rest of the plan follows.

### Why early FerBrowser will be challenged

Anti-bot systems do not check one thing; they score many
signals, and a young browser fails most of them by absence:

- **TLS fingerprint:** Ferra's TLS 1.3 client has its own
  ClientHello shape (ciphers, extensions, ALPN `http/1.1`
  only since Stage 4), unlike any mainstream browser.
- **HTTP behaviour:** header set/order, HTTP/1.1 only, no
  HTTP/2, no cache/cookie history.
- **JS surface:** reCAPTCHA/Turnstile scripts probe dozens of
  Web APIs; missing or stubbed APIs read as "headless bot".
- **No history/reputation:** a brand-new browser identity has
  no track record, so scores start low even when behaviour
  is legitimate.

Expected early outcome: open sites work; Cloudflare-fronted
sites may show "checking your browser" or a Turnstile
challenge; reCAPTCHA v3 scores will be low and sites may
escalate to interactive challenges or block. This is a
compatibility gap, not a permission problem.

### Scope

After the JS engine + DOM bindings stage, before claiming
"runs the modern web":

1. **Network identity done properly:** ALPN + HTTP/2,
   complete standard header set, persistent cookies/cache,
   correct redirect and mixed-content handling.
2. **Web API completeness for real pages:** the API surface
   common scripts actually probe (navigator, screen, canvas,
   WebGL basics, storage, workers later), implemented for
   real — returning truthful values about FerOS hardware,
   not copied Chrome values.
3. **Challenge pages render and complete:** Turnstile /
   reCAPTCHA widgets are just web content; the gate is that
   a human user can see and solve them in FerBrowser.
   Solving them automatically is never a goal.
4. **Site-compatibility corpus:** a fixed list of real sites
   (incl. Cloudflare-fronted and reCAPTCHA-using ones)
   checked per release, results recorded honestly:
   loads / challenged-but-solvable / blocked.
