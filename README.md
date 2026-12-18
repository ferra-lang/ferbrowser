# FerBrowser

A web browser core written from scratch in pure [Ferra](https://github.com/ferra-lang/ferra).

FerBrowser parses HTML into a DOM, runs the CSS cascade, lays out and paints pages to PNG, fetches live sites over HTTP/1.1 and HTTPS, and runs page JavaScript in its own interpreter. It is not a Chromium or Firefox port, not a webview wrapper, and has no C/Rust bindings. The long-term goal is the modern web; the path there is a series of layered stages, each gated before the next one starts. See [PLAN.md](PLAN.md) for the architecture, stage order and milestones.

Current version: **v0.7.0**, Stage 7 (compatibility hardening basics), plus ES modules, Proxy/Reflect, cooperative Web Workers, CSS grid, JPEG/SVG and HTTP/2.

## Status

| Stage | Scope | State |
| --- | --- | --- |
| 1 | HTML tokenizer, tree construction, DOM arena, serializer | Done |
| 2 | CSS parser, selectors, cascade, computed styles | Done |
| 3 | Layout (block/inline/flex/table/float/positioning subsets), paint, PNG | Done |
| 4 | Networking: URL, HTTP/1.1, HTTPS, cookies, cache, proxy, images | Done |
| 5a | Host-agnostic JavaScript engine core | Done |
| 5b | Browser host: DOM bindings, events, timers, fetch/XHR, scripts | Done |
| 6 | FerOS shell (`/bin/ferbrowser`, lives in the FerOS repo) | Partial gate |
| 7 | Compatibility hardening: identity, profile, mixed content, CORS, challenges, corpus | Basics done |

Stage 6 vendors this core into FerOS as a generated single-file amalgamation (`scripts/feros-amalgamate.py`) because Ferra freestanding cannot link package libraries yet. Since v0.7.0 the amalgamation carries the whole core — networking, loader, JS engine and browser host — plus the ecosystem `crypto`/`tls`/`gzip` libraries, so on FerOS the shell loads `http://` and `https://` (TLS 1.3) with external CSS/images, cookies/cache and page JavaScript, plus `about:` pages, `file://` and `data:text/html`. Honest limits there: one live page (switching tabs reloads, JS state resets), IPv4 only, no downloads or persistent profile yet. Its QEMU gate is FerOS `tests/qemu/ferbrowser.sh`. A pure-Ferra Windows desktop shell lives in `shell-windows/` (Win32 window, tabs, address bar; build with `shell-windows/build.sh`, needs Ferra with Windows `std::net`). Details are in [PLAN.md](PLAN.md).

## Features

### HTML and DOM

- WHATWG tokenizer subset: tags, attributes, character references (~200 named, numeric, legacy, C1 remapping), comments, doctype, raw-text and RCDATA elements, `plaintext`.
- Tree construction with the error recovery real pages rely on: implied `html`/`head`/`body`, auto-closing, implied `tbody`/`tr`, misnested and stray end tags.
- Arena DOM: nodes are `i32` ids into parallel `Vec` columns, ids are stable, and every traversal is iterative so hostile nesting cannot overflow the stack.
- Serializer with WHATWG-style escaping; parse, serialize, parse is a fixed point on every fixture.

### CSS

- Parser with `@media`, `@import`, approximate `@supports`, `@layer` contents, error recovery, `!important` and shorthand expansion.
- Selectors: type, universal, class, id, attribute (all operators, `i` modifier), all four combinators, structural pseudo-classes, `:not(compound)`, specificity, right-to-left matching.
- Cascade: built-in UA stylesheet, author `<style>` and external sheets, inline styles, inheritance, `inherit`/`initial`/`unset`, `var()` with fallback.
- Values: absolute, relative and viewport lengths, hex/`rgb()`/`hsl()`/named colors, `currentColor`, `light-dark()`.

### Layout and paint

- Block layout with margin collapsing and auto-margin centering; inline layout with line breaking, `text-align`, `white-space` modes and `vertical-align` basics.
- Flexbox (direction, wrap, gap, justify/align, grow/shrink/basis, `order`), tables (auto column sizing, colspan, captions), floats, relative/absolute/fixed positioning.
- Replaced elements: images, form controls, `iframe`/`video`/`canvas`/`svg` placeholder boxes.
- Text from an Inter 4.1 glyph atlas (Regular and SemiBold, printable ASCII plus precomposed Vietnamese).
- Software rasterizer with clipping, opacity and z-index ordering, plus a PNG encoder with its own DEFLATE compressor.

### Networking

- URL parsing and relative resolution for http/https.
- HTTP/1.1 client; HTTPS through the ecosystem `tls` package (TLS 1.3, SNI, certificate verification, ALPN `http/1.1`).
- Redirects, chunked bodies, gzip, charset decoding, timeouts and body caps.
- RFC 6265 cookie subset and an HTTP cache with revalidation; optional on-disk persistence through a profile.
- `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` support, including CONNECT with proxy credentials.
- Page loader: document, external stylesheets in cascade order (`@import` expanded), and images. Subresource failures are counted and never fail the page.
- Image decoders: PNG (own inflate), GIF first frame, uncompressed BMP.

### JavaScript

- Tree-walking interpreter over flat arenas with mark-sweep GC. The core knows nothing about the DOM; hosts register native functions by integer id.
- Language: `let`/`const` with TDZ, closures, arrows, destructuring, spread, template literals, optional chaining, classes (fields, getters/setters, `#private`), exceptions, `for-in`/`for-of`, `eval`, strict mode.
- Library: Object, Function, Array, String, Number, Boolean, Math, JSON, Error family, Promise with a microtask queue, Map/Set, WeakMap/WeakSet, Symbol, Date (UTC), RegExp (own backtracking engine), URI functions.

### Browser host APIs

- `window`, `document`, `navigator`, `location`, `history`, `screen`, `performance`, `crypto`, in-memory `localStorage`/`sessionStorage`.
- DOM queries (`querySelector*`, `getElementBy*`, `matches`, `closest`), mutation (`appendChild` family, `innerHTML`/`outerHTML`, `insertAdjacent*`), attributes, `classList`, inline `style`, `dataset`, `getComputedStyle`, geometry.
- Form controls with activation behavior (`click()`, checkbox/radio, labels, submit/reset).
- Events with capture, target and bubble phases; timers and `requestAnimationFrame` pumped under a time budget.
- `fetch`, `XMLHttpRequest`, `Headers`, `Response`, `URL`, `URLSearchParams`, `FormData`, `Blob`, `TextEncoder`/`TextDecoder`, `MutationObserver`.
- Script execution: classic, `defer` and `async` scripts, `DOMContentLoaded`, `load`, then re-rendering of the mutated DOM.

### Compatibility and security basics

- One identity everywhere: `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36 FerBrowser/0.7.0` (Linux build: `X11; Linux x86_64`). Chrome tokens first, our name last, as Edge appends `Edg/`; google.com serves a legacy page to an unknown agent. Pages cannot override identity headers.
- A complete standard request header set, including per-destination `Accept`, a strict-origin-when-cross-origin `Referer`, `Origin` and Fetch Metadata.
- Opt-in persistent cookies and cache through `FERBROWSER_PROFILE=<dir>`.
- Mixed-content blocking for subresources, with loopback exempt.
- CORS and same-origin checks for fetch/XHR: simple requests, preflights, credential rules and exposed-header filtering.
- Challenge interstitials (Cloudflare, Turnstile, reCAPTCHA, hCaptcha) are detected and shown to the user with a notice banner. They are never solved automatically and FerBrowser does no fingerprint spoofing.

## Requirements

- Ferra >= 4.10.
- Sibling checkouts of the ecosystem `tls` and `gzip` repositories (`../tls`, `../gzip`). `dns` is fetched as a git dependency. These path dependencies will become git dependencies once the ecosystem `crypto`/`tls` fixes are pushed, so a standalone clone needs the siblings for now.

## Quick start

```sh
ferra build
ferra test
```

Library usage (there is no `pub use` in Ferra, so items are addressed as `ferbrowser::<module>::<item>`):

```ferra
// Parse and query
let doc = ferbrowser::parser::html_parse(html);
let title = ferbrowser::dom::dom_title(&doc);
let cs = ferbrowser::style::sty_compute(&doc, 1024.0, 800.0);

// Fetch a live page with external CSS and images, then render it
let font = ferbrowser::font::fnt_load();
let mut client = ferbrowser::net::net_client_new();
let page = ferbrowser::loader::lod_load(&mut client, "https://example.com/", 1280.0, 800.0);
let lay = ferbrowser::layout::lay_document_images(&page.doc, &page.cs, &font, 1280.0, 800.0, &page.images);
let png = ferbrowser::paint::pai_render_png_images(&page.doc, &page.cs, &font, &lay, 1280, 800, 0.0, &page.images);

// Run JavaScript in the engine core
let mut vm = ferbrowser::jshost::js_new();
let result = ferbrowser::jshost::js_run(&mut vm, "console.log([3,1,2].sort().join(',')); 6 * 7;");
let lines = ferbrowser::jshost::js_console_drain(&mut vm); // ["1,2,3"]

// Load a page, run its scripts, click, re-render
let mut page = ferbrowser::webhost::web_page_load("https://example.com/", 1280.0, 800.0, 3000);
let clicked = ferbrowser::webhost::web_page_click_selector(&mut page, "#inc");
let png = ferbrowser::webhost::web_page_render_png(&mut page, 1280, 800, 0.0);
```

Example programs, one per stage gate:

```sh
ferra run --manifest-path examples/parse-demo/ferra.toml
examples/parse-demo/target/parse-demo tests/fixtures/wikipedia-web-browser.html
ferra run --manifest-path examples/style-demo/ferra.toml
examples/style-demo/target/style-demo tests/fixtures/wikipedia-web-browser.html 1280 800
ferra run --manifest-path examples/render-demo/ferra.toml
examples/render-demo/target/render-demo tests/fixtures/wikipedia-web-browser.html screenshots/wikipedia.png 1280 800
ferra run --manifest-path examples/js-demo/ferra.toml
examples/js-demo/target/js-demo '[1,2,3].map(x => x * 2).join("-")'
ferra run --manifest-path examples/fetch-demo/ferra.toml
examples/fetch-demo/target/fetch-demo https://en.wikipedia.org/wiki/Web_browser screenshots/wikipedia-styled.png 1280 800
ferra run --manifest-path examples/page-demo/ferra.toml
examples/page-demo/target/page-demo https://news.ycombinator.com/ /tmp/hn-js.png 1280 800 '' 0
```

Real-site corpus (builds `examples/corpus` and writes [docs/CORPUS.md](docs/CORPUS.md)):

```sh
scripts/corpus.sh [ferra-binary]
```

## Project layout

| Path | Contents |
| --- | --- |
| `src/` | Core modules: `tokenizer`, `parser`, `dom`, `serialize`, `css`, `style`, `layout`, `paint`, `png`, `font`, `url`, `net`, `loader`, `image`, `compat`, `js*` (engine), `webhost`/`webdom` (browser host) |
| `examples/` | Stage demos: `parse-demo`, `style-demo`, `render-demo`, `fetch-demo`, `js-demo`, `page-demo`, `corpus` |
| `tests/fixtures/` | HTML fixtures used by the test suite |
| `scripts/` | `corpus.sh` (real-site corpus), `feros-amalgamate.py` (FerOS single-file vendoring) |
| `docs/` | `CORPUS.md` (corpus results), `HTTP2.md` (HTTP/2 design), `Inter-LICENSE.txt` |
| `PLAN.md` | Architecture, stage gates, milestones |

## Testing

`ferra test` runs 100 tests, all offline: Stage 1 (32), CSS and cascade (17), font/layout/paint/PNG (22), networking on saved-response fixtures (11), the JS engine corpus (4 tests covering 133 fixtures in `src/jstest.fer`), the browser host (8), and Stage 7 compatibility, network and host policy (6).

Fixtures in `tests/fixtures/`:

- `example.html`: https://example.com/, fetched verbatim on 2026-12-16.
- `wikipedia-web-browser.html`: https://en.wikipedia.org/wiki/Web_browser, fetched verbatim on 2026-12-16 (421,856 bytes, 7,678 DOM nodes).
- `malformed.html`, `entities.html`: hand-written parser edge cases.
- `interactive.html`: the Stage 5b gate. Inline scripts mutate the DOM, the host clicks a counter button twice, a timer fetches a `data:` URL, and the page re-renders.

Layout numbers and PNG dimensions and pixels are asserted in the tests. Live-network behavior is exercised through the example programs and `scripts/corpus.sh`, whose results depend on the egress IP reputation of the machine running them.

## Current limitations

FerBrowser claims exactly what its gates measure. Known gaps by area:

- **HTML:** no adoption agency algorithm or formatting-element reconstruction, no foster parenting, no `template`/frameset/`select` insertion modes, and `noscript` is parsed as markup. Foreign content is shallow (`svg`/`math` names are lowercased, so `viewBox` breaks). Only ~200 of ~2231 named character references are supported, script-data escaped states are not modelled, and there is no encoding sniffing (UTF-8 is assumed).
- **CSS:** no `calc()`/`min()`/`max()`/`clamp()`, cascade layer ordering, shadow DOM, `@font-face` loading, animations/transitions or generated content (`::before`/`::after`). No `:is()`/`:where()`/`:has()`; `:not()` takes a single compound; dynamic pseudo-classes never match. `@supports` is approximated, and media features beyond width/height/orientation never match. Named colors are a subset, `ex`/`ch` are approximated, `line-height: normal` is 1.2, and restyle is whole-document.
- **Layout and paint:** no grid (falls back to block), multi-column, `border-collapse`, transforms, shadows, gradients or background images. Flex has no `align-content`, and baseline alignment is treated as center. `rowspan` does not reserve space. Painting order has no stacking contexts, and `border-radius` is one uniform radius. Text uses one family (Inter) with no kerning, ligatures, shaping, bidi or hyphenation. CJK, Cyrillic and emoji render as `.notdef`. Layout is always LTR and never incremental.
- **Networking:** no HTTP/2 (design only, see [docs/HTTP2.md](docs/HTTP2.md)), Brotli, WebSocket, HTTP authentication or connection pooling. TLS 1.3 only, with no HelloRetryRequest, Ed25519, resumption or client certificates. There is no `Vary`, SameSite, partitioned cookies, CSP, sandboxing, public-suffix list or preflight cache, and the HTTP cache is not partitioned. The profile is plaintext. No JPEG/WebP/SVG/AVIF decoding (placeholders are shown), GIF shows only its first frame, and there is no CSS `background-image`, web fonts or `<picture>`. Proxy environment variables are read via `/proc/self/environ` because Ferra has no `std::env::var` yet.
- **JavaScript engine:** no ES modules, BigInt or Proxy. Async functions run synchronously and `yield` throws. Strings are indexed by code point rather than UTF-16 unit. `#private` names are mangled properties. Date local time is UTC. RegExp has no `\p{...}`, and lookbehind is approximated. String and AST arenas are not collected. Property lookup is linear, with no bytecode or JIT.
- **Web platform:** no typed arrays, DOMParser, WebAssembly, workers, WebGL, media, shadow DOM or iframes. Canvas 2D is a no-op stub. Fetch/XHR transport is synchronous under the async surface, and fetch ignores `AbortController`. `FormData` is sent URL-encoded rather than multipart. NodeLists and `dataset` are snapshots. Navigation, `history.back/forward` and dialogs are recorded or stubbed. Script ordering is a documented simplification (the document is parsed whole first). `type=module` scripts are skipped, scripts set through `innerHTML` do not run, and dynamically inserted images are not fetched.
- **Challenge detection** is marker-based, so a novel interstitial may be classified as blocked. The corpus probe is document-level only.
- **Memory:** Ferra arena blocks are never reused, so allocation churn is the pacing item. A live Wikipedia load peaked around 3 GB RSS in the dev VM, and the same article with scripts was OOM-killed. In the FerOS shell, the same churn causes a heap panic at about the sixth navigation.
- **Measured real-page rendering:** on Wikipedia, SVG logos show as placeholders and the Contents sidebar renders above the title. On Hacker News, the table renders centred or overlapping instead of left-aligned.

Several items are worked around because of Ferra language gaps (no `Vec<struct>`, closures or function pointers). Those workarounds account for the parallel-column arena style used throughout `src/`.

## Roadmap

Remaining work, tracked in [PLAN.md](PLAN.md):

- Reduce allocation churn with connection pooling and allocator free-list or arena reuse.
- HTTP/2 (pooling, HPACK and a frame layer behind their own gate) and Brotli.
- Web API completeness for real pages, plus CSP, SameSite and a public-suffix list.
- FerOS shell: HTTPS, the JS engine and web host, external subresources, and the Stage 7 paths.
- A per-release real-site corpus where a human can see and solve challenge pages.
- A separate track: a Node-like JS runtime reusing the engine core.

## Contributing

Issues and pull requests are welcome. Each change should keep `ferra test` green, and new behavior should land with a test or fixture. Keep claims honest: document gaps instead of hiding them. FerBrowser does no impersonation or challenge evasion (see the compatibility section of [PLAN.md](PLAN.md)).

## License

See [LICENSE](LICENSE).
