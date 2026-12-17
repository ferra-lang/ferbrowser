# ferbrowser

A web browser core written from scratch in pure Ferra — no
Chromium/Firefox port, no webview engine, no C/Rust wrappers.
Long-term goal: the modern web. Honest path: layered stages,
each gated before the next starts. See [PLAN.md](PLAN.md) for
the architecture, stage order, and milestones.

**Current stage: 7 — compatibility hardening basics (v0.6.0).** Stage 1 parses
real pages (example.com, a 422 KB Wikipedia article) into a
DOM arena and serializes back with a stable round trip.
Stage 2 parses CSS (UA stylesheet, `<style>` elements, inline
styles), matches selectors against the DOM, and runs the
cascade. Stage 3 lays the page out (block/inline/flex/table/
float/positioning subsets), paints a display list with a
software rasterizer and an Inter glyph atlas, and encodes PNG
with its own DEFLATE compressor. Stage 4 fetches live pages
over HTTP/1.1 and HTTPS (ecosystem `tls`, ALPN `http/1.1`),
with redirects, cookies, gzip, an in-memory cache, proxy
support, external stylesheet fetching in document order
(including `@import` expansion), and PNG/GIF/BMP image
decoding — see `screenshots/wikipedia-styled.png`, the live
Wikipedia article with its real Vector CSS applied.
Stage 5a adds a host-agnostic JavaScript interpreter core
(lexer/parser/AST arena, closures, prototypes, classes,
exceptions, promises/microtasks, core builtins, backtracking
RegExp, mark-sweep GC) with pluggable native-function
dispatch by integer id. Stage 5b builds the browser host on
that core: `window`/`document`/`navigator`/`location`, DOM
queries and mutation, `classList`/`style`/attributes, events
with capture/target/bubble propagation, timers and
`requestAnimationFrame`, `fetch`/XHR over the Stage 4 client,
and script execution (classic/defer/async, `DOMContentLoaded`,
`load`) followed by re-rendering the mutated DOM. The gate
fixture is `tests/fixtures/interactive.html`; after two
host-driven clicks it renders as
`screenshots/js-interactive.png`.
Stage 6 puts the browser on FerOS itself: `/bin/ferbrowser`
(FerOS repo `gui/browser/`, Desktop/Dev editions) is a
display-server client with tabs (6, per-tab history),
back/forward/reload/home, an address bar, scrolling and link
clicking, rendering pages through this core vendored as a
generated single-file amalgamation
(`scripts/feros-amalgamate.py`; Ferra freestanding cannot link
package libraries yet, and the core needs Ferra >= 4.10 while
FerOS pins 4.5.0 for everything else). On FerOS it loads
`about:` pages (including the embedded example.com fixture),
`file://`, `data:text/html` and plain `http://` over kernel
socket syscalls with its own DNS query. HTTPS, page
JavaScript and external subresources are **not wired in the
FerOS shell yet** (they work in the core on Linux); an
`https://` address shows an honest error page. The QEMU gate
is FerOS `tests/qemu/ferbrowser.sh`; screenshot in FerOS
`build/screenshots/ferbrowser-feros.png`.
Stage 7 (final layer, basics) makes the network identity
complete and honest, persists cookies/cache in an opt-in
Linux profile, enforces mixed-content and CORS/same-origin
basics, detects interstitial challenge pages and shows them
to the user to solve (never auto-solved, no fingerprint
spoofing), and records a real-site corpus
(`docs/CORPUS.md`, `scripts/corpus.sh`). HTTP/2 is design
only (`docs/HTTP2.md`); ALPN still offers exactly
`http/1.1`. The FerOS shell does not yet use the Stage 7
core paths (its heap panic on ~the sixth navigation is
still the pacing item there).

## Usage

```ferra
let doc = ferbrowser::parser::html_parse(html);
let title = ferbrowser::dom::dom_title(&doc);
let links = ferbrowser::dom::dom_by_tag(&doc, "a");
let main = ferbrowser::dom::dom_by_id(&doc, "main");
let text = ferbrowser::dom::dom_text_content(&doc, doc.body);
let out = ferbrowser::serialize::ser_serialize(&doc);
// Stage 2: computed styles at a 1024x800 viewport
let cs = ferbrowser::style::sty_compute(&doc, 1024.0, 800.0);
let body_margin = cs.margin_top[doc.body];   // px, f64
let link_color = cs.color[links[0]];         // packed 0xRRGGBBAA
// Stage 3: layout + PNG screenshot
let font = ferbrowser::font::fnt_load();
let lay = ferbrowser::layout::lay_document(&doc, &cs, &font, 1024.0, 800.0);
let png = ferbrowser::paint::pai_render_png(&doc, &cs, &font, &lay, 1024, 800, 0.0);
// Stage 4: fetch a live page with external CSS + images
let mut client = ferbrowser::net::net_client_new();
let page = ferbrowser::loader::lod_load(&mut client, "https://example.com/", 1280.0, 800.0);
let lay = ferbrowser::layout::lay_document_images(&page.doc, &page.cs, &font, 1280.0, 800.0, &page.images);
let png = ferbrowser::paint::pai_render_png_images(&page.doc, &page.cs, &font, &lay, 1280, 800, 0.0, &page.images);
// Stage 5a: run JavaScript in the host-agnostic engine core
let mut vm = ferbrowser::jshost::js_new();
let result = ferbrowser::jshost::js_run(&mut vm, "console.log([3,1,2].sort().join(',')); 6 * 7;");
let lines = ferbrowser::jshost::js_console_drain(&mut vm); // ["1,2,3"]
// result.ok, result.value (42), result.error on uncaught throw
// Stage 5b: load a page, run its scripts, click, re-render
let mut page = ferbrowser::webhost::web_page_load("https://example.com/", 1280.0, 800.0, 3000);
let clicked = ferbrowser::webhost::web_page_click_selector(&mut page, "#inc");
let png = ferbrowser::webhost::web_page_render_png(&mut page, 1280, 800, 0.0);
// page.vm.host: scripts_run/failed/skipped, fetch_count,
// mutation_count, errors, nav_url (recorded, not performed)
```

There is no `pub use` in Ferra, so items are addressed as
`ferbrowser::<module>::<item>`: `bytes` (`byt_*`), `entities`
(`ent_*`), `dom` (`Document`, `dom_*`), `tokenizer` (`Tokens`,
`tok_*`), `parser` (`html_parse`), `serialize` (`ser_*`), `css`
(`Stylesheet`, `css_*`), `style` (`ComputedStyles`, `sty_*`),
`font`/`fontdata`, `layout` (`lay_*`), `paint` (`pai_*`),
`png`, `url` (`url_*`), `net` (`net_*`), `image` (`img_*`),
`loader` (`lod_*`), and the Stage 5a JS engine: `js` (VM
arenas/values/GC), `jsparse` (lexer/parser), `jsinterp`
(interpreter), `jsbuiltins`/`jsbuiltin2`/`jsbuiltin3`
(ECMAScript library), `jsregexp`, `jshost` (public host API:
`js_new` / `js_run` / `js_host_define_fn` /
`js_console_drain`), and the Stage 5b browser host:
`webhost` (install, window/timers/fetch/XHR, script loading,
page API) and `webdom` (DOM wrappers, queries, mutation,
classList/style, events).

## DOM shape

Nodes are `i32` ids into parallel `Vec` columns (the proven
Ferra arena idiom from `packages/json` / `packages/ui`;
`Vec<struct>` and recursive types do not exist). Kinds:
0 document, 1 doctype, 2 element, 3 text, 4 comment,
5 document fragment (Stage 5b; appending one moves its
children). Children are a doubly-linked sibling list; attributes are a second arena
(`attr_first`/`attr_count` per node). Ids are stable for the
document's life. Traversal, text content, dump, and
serialization are iterative — never recursive — so deeply
nested hostile markup cannot overflow the stack.

## Supported subset (Stage 1)

Tokenizer (WHATWG subset):

- Tags, attributes (double/single-quoted, unquoted, boolean;
  duplicate attributes keep the first; names lowercased)
- Text with character references: named (common subset,
  ~200 entries), numeric decimal/hex, legacy semicolon-less
  names, C1 remapping, invalid code points → U+FFFD
- Comments (incl. abrupt `<!-->` and `--!>` closings), bogus
  comments (`<?...>`, `</ x>`, `<![CDATA[` in HTML content),
  doctype, `</>` dropped, EOF-in-tag dropped
- Raw-text elements (`script`, `style`, `xmp`, `iframe`,
  `noembed`, `noframes`), RCDATA (`title`, `textarea`),
  `plaintext`
- Input preprocessing: CRLF/CR → LF, NUL → U+FFFD; input is
  assumed UTF-8, invalid sequences become U+FFFD

Tree construction (error recovery real pages rely on):

- Implied `html`/`head`/`body`; head elements routed to `head`
  even after `</head>`; explicit tags merge attributes
- Void elements; `</br>` treated as `<br>`; self-closing flag
  ignored on HTML elements, honored inside `svg`/`math`
- Auto-closing: `p` (by block starts), `li`, `dt`/`dd`, `tr`,
  `td`/`th`, table sections, `option`/`optgroup`, headings,
  `a`, `button`; nested `form` ignored; nested `table` outside
  a cell closes the previous table
- Implied `tbody`/`tr` for loose table rows/cells
- Misnested end tags pop through the match; stray end tags
  ignored; `</p>` with no open `p` inserts an empty `p`;
  content after `</body>` is reprocessed into the body;
  first newline stripped in `pre`/`listing`/`textarea`

Serializer: WHATWG-style escaping (text `&`/`<`/`>`/`&nbsp;`,
attributes `&`/`"`/`&nbsp;`), raw-text content unescaped, void
elements without end tags. Parse → serialize → parse is a
fixed point, asserted on every fixture.

Queries: `dom_by_tag`, `dom_by_id`, `dom_children`,
`dom_get_attr`/`dom_has_attr`, `dom_text_content`, `dom_title`,
`dom_dump` (indented tree for debugging).

## Supported subset (Stage 2: CSS)

Parser (`src/css.fer`): qualified rules, declaration blocks,
comments, `@media` (type + min/max-width/height, width/height,
orientation; comma = OR, nesting combines), `@import` recorded
in `imports` (expanded by the Stage 4 loader for fetched
sheets), `@supports` approximated
(known property = true, `not` negates), `@layer` contents apply
(layer order not modelled), unknown at-rules (`@font-face`,
`@keyframes`, …) skipped with their block. Error recovery: bad
declaration skipped to `;`/`}`, a rule with any invalid selector
in its list is dropped whole, unterminated constructs end at
EOF. `!important` (including `! important`). Shorthand expansion
at parse time: `margin`, `padding`, `border`/`border-<side>`/
`border-width`/`-style`/`-color`, `background` (color only),
`font` (style/weight/size/line-height/family), `overflow`,
`list-style`. Custom properties (`--*`) keep their case; vendor
prefixes map onto the standard property.

Selectors: type, universal, class, id, attribute
(`[a] [a=v] [a~=v] [a|=v] [a^=v] [a$=v] [a*=v]`, `i` modifier),
descendant/child/adjacent/general-sibling combinators,
`:first-child`, `:last-child`, `:nth-child(an+b)`, `:only-child`,
`:nth-of-type`, `:first-of-type`, `:last-of-type`, `:root`,
`:empty`, `:link`, `:checked`, `:disabled`, `:enabled`,
`:not(compound)`. Dynamic pseudos (`:hover`, `:focus`, …) and
pseudo-elements (`::before`, …) parse — so they do not poison a
selector list — but never match an element in a static pass.
Specificity is computed per selector (`:not` counts its
argument, pseudo-elements count as type); comma lists expand to
one rule per selector sharing declarations. Matching is
right-to-left with backtracking, indexed by the rightmost
compound's id/class/type key.

Cascade (`src/style.fer`): built-in UA stylesheet (WHATWG
rendering defaults: display per element, body margin 8px,
h1–h6 sizes/margins, link color/underline, list styles, table
display types, `[hidden]`, …) parsed by our own parser at UA
origin; author `<style>` elements in document order; extra CSS
via `sty_compute_css`; inline `style` attributes. Tier order UA
normal < author normal < inline normal < author `!important` <
inline `!important` < UA `!important`, then specificity, then
source order, packed into one `i64` key. Invalid values for
known properties are dropped before the cascade so the next
candidate wins; unknown properties are ignored and counted.
Inheritance for inherited properties (color, font-*, line-height,
text-align, visibility, white-space, list-style-type, direction,
custom properties); `inherit`/`initial`/`unset` honored
(`revert` treated as `unset`). `var()` substituted per element
with fallback; unresolvable `var()` makes the property unset.
External stylesheets (`<link rel=stylesheet>`) are fetched by
the Stage 4 loader and applied at their document position;
`sty_compute` without the loader still only counts them.

Values: lengths `px em rem % vw vh vmin vmax pt pc in cm mm
ex ch` (ex/ch ≈ 0.5em until font metrics exist), colors
`#rgb/#rgba/#rrggbb/#rrggbbaa`, `rgb()`/`rgba()` (comma and
space/slash, % channels), `hsl()`/`hsla()`, a named-color subset
(~50), `transparent`, `currentColor`, `light-dark()` resolved
to the light value. Properties computed: display, visibility,
color, background-color, font-size/weight/family/style,
line-height, text-align, white-space, list-style-type,
direction, margin/padding (per side), border width/style/color
(per side), width/height/max-/min-width/height, box-sizing,
position, float, clear, overflow-x/y, opacity,
text-decoration (bitmask), vertical-align.

### Computed-style interface (for Stage 3 layout)

`ComputedStyles` is parallel `Vec` columns keyed by DOM node id,
every column length = node count. Elements hold their computed
style; text/comment nodes copy their parent's (display forced
inline) so layout can read font/color off a text node directly.
Lengths are px `f64`, resolved against em/rem/viewport/absolute
units; percentages stay symbolic in a companion `*_pct` column
(50 = 50%) because their base is the containing block: used =
px + pct/100 × containing-block width (height for
height/max-height/min-height). `width`/`height`/`max-*` use -1
for auto/none; margins have `*_auto` flags (px = -1 when auto).
Colors are packed `i64` `0xRRGGBBAA` (`css_color_r/g/b/a`);
`background_color` 0 = transparent. Border widths are used
widths (0 when style is none/hidden). `line_height` is px;
`line_height_factor` is the unitless multiplier when specified
as a number/`normal` (inherits as a multiplier), else -1. Enum
columns use documented code tables (`sty_display_name` etc. in
`src/style.fer`). Custom properties live in the `cust_*` arena
per element. Stats fields report rules/declarations/dropped/
unknown/invalid/external-sheet counts and rule–element matches.


## Supported subset (Stage 3: layout + paint)

Layout (`src/layout.fer`) produces a box arena (parallel
columns; border box + content box + used margins per box, text
runs and list markers in their own arenas) from DOM + computed
styles. Computed styles gained the columns layout needs:
`top/right/bottom/left`, flex direction/wrap/justify/align/
grow/shrink/basis, `row-gap`/`column-gap`, `order`, `z-index`,
`border-radius`, `text-indent` (plus `flex`/`flex-flow`/`gap`/
`inset` shorthand expansion in the CSS parser).

- Block: width/height, % against containing block, min/max
  clamping, `box-sizing`, auto-margin centering (including the
  max-width-clamped case), margin collapsing (siblings,
  parent/first/last-child, empty-block self-collapse subset),
  BFC float containment
- Inline: greedy line breaking (long-word splitting, hyphen and
  CJK break opportunities), `text-align` incl. justify,
  `white-space` modes (normal/nowrap/pre/pre-wrap/pre-line),
  `<br>`/`<wbr>`, inline margin/padding glue, atomic boxes
  (inline-block, inline-flex/table, replaced elements),
  `vertical-align` basics (baseline/top/middle/bottom/sub/super)
- Flex: row/column (+reverse), wrap, gap, justify-content,
  align-items/align-self (stretch/start/end/center), grow,
  shrink, basis, `order`, anonymous text items
- Tables: auto column sizing (specified or preferred widths,
  scaled to fit), colspan, captions, 2px border-spacing,
  middle-aligned cells; rowspan cells lay out in their first
  row and may overflow; no border-collapse
- Floats: left/right placement with stacking, line-box
  intrusion, `clear`; positioning: relative, absolute (incl.
  left+right stretch and auto-margin centering), fixed,
  sticky as relative; `display: none/contents`, `visibility`,
  `overflow` clipping at paint, list markers (disc/circle/
  square shapes, decimal/alpha/roman ordinals with start/value)
- Replaced placeholders: `img` (width/height attributes or CSS,
  aspect-ratio preservation, alt text), `input`/`button`/
  `select`/`textarea` form controls with labels, `iframe`/
  `video`/`canvas`/`svg` boxes (300×150 default). Decoded
  images (Stage 4) use their intrinsic size and paint for
  real; unsupported formats keep the placeholder

Text (`src/font.fer` + generated `src/fontdata.fer`): Inter
4.1 glyph atlas (SIL OFL 1.1, `docs/Inter-LICENSE.txt`)
extracted from the FerOS desktop atlas — Regular and SemiBold
faces at 13px em, scaled linearly to any CSS font-size with
bilinear alpha sampling at paint. Charset is printable ASCII
plus 134 precomposed Vietnamese codepoints (NFC); everything
else (CJK, Cyrillic, emoji, combining marks) measures and
paints as `.notdef`. Every CSS family maps to Inter (monospace
families measure at 0.6em advance); weight ≥ 600 uses SemiBold
(≥ 700 adds slight emboldening), italic is a shear. No kerning,
ligatures, shaping, or bidi.

Paint (`src/paint.fer`): display list (backgrounds, borders
incl. dashed/dotted, text runs with inline backgrounds and
text-decoration, markers, placeholders; per-item clip rect and
accumulated opacity, positioned children sorted by z-index)
rasterized in software to an RGB framebuffer at a viewport +
scroll offset. PNG (`src/png.fer`): own encoder — Sub filter,
zlib stream, fixed-Huffman DEFLATE with LZ77 hash chains
(stored-block fallback), CRC-32/Adler-32.

## Supported subset (Stage 4: networking)

URL (`src/url.fer`): absolute http/https URLs (scheme, host —
hostname/IPv4/bracketed IPv6 — port, path, query, fragment;
userinfo parsed and dropped, never sent), relative resolution
(protocol-relative, absolute-path, relative merge with
dot-segment removal, query-only, fragment-only, empty),
percent-escapes preserved.

HTTP client (`src/net.fer`): HTTP/1.1 with the honest
identity of Stage 7 below (no browser impersonation —
see PLAN.md compatibility section); HTTPS via ecosystem `tls`
(TLS 1.3, SNI, certificate verification against the system CA
bundle, ALPN offering exactly `http/1.1` and recording the
selected protocol); redirects 301/302/303/307/308 (limit 10,
cookies stored per hop); chunked and Content-Length bodies;
gzip content-encoding via ecosystem `gzip`; charset decoding
(UTF-8 default, ISO-8859-1/windows-1252 converted, `<meta
charset>` sniffed when the header omits it); socket timeouts
(30 s) and body caps (32 MiB). Saved-response parsing is
separate from transport, so tests run offline.

Cookies: RFC 6265 subset — Domain/Path/Secure/Max-Age/Expires,
host-only vs domain cookies, path-match boundary, secure
cookies only over HTTPS, deletion via expiry. Persistent
across runs with a Stage 7 profile directory (below).

Cache: in-memory, GET 200 only — `Cache-Control`
max-age/no-store/no-cache, `Expires`, ETag/Last-Modified
revalidation (`If-None-Match`/`If-Modified-Since`, 304 serves
the cached body). Disk persistence via the Stage 7 profile;
no Vary handling.

Proxy: `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` from the process
environment (read via `/proc/self/environ` on Linux — Ferra
has no `std::env::var` yet, a documented gap). HTTPS uses
CONNECT with `Proxy-Authorization` when the proxy URL carries
userinfo; plain HTTP uses absolute-form. Credentials are never
logged or stored in responses. This is what makes live
fetching work in sandboxes with an egress proxy.

Loader (`src/loader.fer`): fetch document → decode → parse →
base URL (final URL, `<base href>` override) → external
stylesheets fetched in document order and applied at their
`<link>` cascade position (`@import` expanded recursively,
depth cap 3, cycle guard) → computed styles → `<img>` images
(`src`, `srcset` width pick, `data:` URLs) fetched and
decoded. Subresource failures never fail the page; they are
counted in the returned `Page` stats. Caps: 32 stylesheets,
96 images, 8 MiB CSS, 16 MiB image bytes.

Images (`src/image.fer`): PNG decoder with its own DEFLATE
inflate (gray/RGB/palette/gray+alpha/RGBA, bit depths
1/2/4/8/16, Adam7 interlace, tRNS), GIF first frame (LZW,
transparency, interlace), BMP (8/24/32 bpp uncompressed).
Decoded intrinsic size drives layout (aspect ratio preserved
when one dimension is specified); paint scales
nearest-neighbour into the content box with alpha blending
and clipping. **JPEG, WebP, SVG and AVIF are not decoded
yet** — those images keep the alt-text placeholder and are
counted as failed.

### Known gaps vs networking/image specs (Stage 4)

- No HTTP/2 (ALPN offers only `http/1.1`), no Brotli
  (`Accept-Encoding: gzip` only), no WebSocket, no HTTP
  authentication, no connection reuse/keep-alive pooling
  (one connection per request — see the memory note below).
  Mixed-content blocking landed in Stage 7 (below)
- TLS limits inherited from ecosystem `tls`: TLS 1.3 only, no
  HelloRetryRequest, no Ed25519, no resumption/PSK, no client
  certificates, presented chain capped at 3 certificates;
  client key shares are x25519 + secp256r1 only
- No `Vary`, no partitioned cookies, no SameSite enforcement
  yet; profile persistence is opt-in and plaintext (Stage 7)
- No CSS `background-image` or web-font fetching, no
  `<picture>`/`<source>` selection, `srcset` density
  descriptors ignored, `object-fit` ignored at paint
- No JPEG/WebP/SVG/AVIF decoding (above); GIF animation shows
  the first frame only
- Allocation churn is the pacing item for real pages: Ferra
  arena blocks are never reused, so every allocation in a
  long pipeline is permanent RSS. Measured Stage 4: one
  HTTPS handshake churned ~710 MB before fixes in ecosystem
  `crypto` (ECDSA mod-n multiply in place) and `tls` (CA
  bundle offset scan, no P-384/P-521 ephemeral key shares),
  ~150 MB after; a live Wikipedia load peaks around 3 GB
  RSS in this VM. Connection pooling and an allocator
  free-list are the honest next fixes, in that order.

## Known gaps vs CSS layout/paint (Stage 3)

- No grid layout (grid containers fall back to block), no
  multi-column, no `border-collapse`, no generated content
  (`::before`/`::after` produce no boxes), no transforms,
  shadows, gradients, or background images (background colour
  only, from Stage 2)
- Flex: no `align-content` distribution for wrapped lines
  (lines pack at cross-start), baseline alignment treated as
  center, min-content sizing is approximated by preferred
  width clamped to available space, `flex-basis: content`
  computes as auto
- Floats inside inline formatting contexts and abs boxes
  inside inline content use static-position approximations;
  margin collapsing does not cover clearance/empty-block
  through-collapse chains in full spec detail; table
  `rowspan` does not reserve space in later rows
- Painting order is an approximation (no stacking contexts;
  negative z-index does not go behind parent backgrounds);
  inline element borders/padding paint as background extent
  only; `border-radius` is a single uniform radius (% ignored)
- Text: one family (Inter), scaled bitmaps soften at large
  sizes, no hyphenation dictionary, `text-overflow` ignored,
  direction is always LTR in layout even for `direction: rtl`
- No incremental layout: whole-document pass, like Stage 2
  styles (fine until JS mutation lands in Stage 5)

## Known gaps vs the CSS spec

- No `calc()`/`min()`/`max()`/`clamp()` (declaration invalid,
  next candidate wins), no cascade layers ordering, no shadow
  DOM, no `@font-face` loading, no animations/transitions
  (properties ignored), no generated content (`::before` rules
  parse but produce no boxes yet)
- Selectors: no `:is()`/`:where()`/`:has()`, `:not()` takes a
  single compound only (no complex/list arguments), no
  `:nth-child(... of S)`, dynamic pseudos never match (no
  interaction state yet)
- Properties beyond the computed set are parsed and counted as
  unknown (grid layout properties, transforms, backgrounds
  beyond color, `content`, …); flex/offset/gap properties
  joined the computed set in Stage 3
- `@supports` is an approximation (first term, known-property
  check); media features beyond width/height/orientation and
  negated conditions never match; `color-scheme` assumed light
- Named colors are a subset; `ex`/`ch` approximated; unitless
  non-zero lengths accepted as px (spec allows only 0);
  `line-height: normal` = 1.2 × font-size (font-dependent in
  spec); intrinsic sizing keywords (`fit-content` etc.) compute
  to auto for layout to resolve
- No incremental restyle: computed styles are a whole-document
  pass (fine until JS mutation lands in Stage 5)

## Known gaps vs the WHATWG spec (Stage 1)

- No adoption agency algorithm / active formatting element
  reconstruction: `<b><i>x</b>y</i>` yields `b>i` then text,
  where browsers reconstruct the `i` around `y`
- No foster parenting: text/elements directly inside `<table>`
  stay inside the table instead of moving before it
- No `template` contents, frameset, or `select` insertion
  modes; `noscript` parsed as ordinary markup (scripting off)
- Foreign content is shallow: `svg`/`math` subtrees parse, but
  names/attributes are lowercased (`viewBox` breaks) and there
  are no integration-point or breakout rules
- Named character reference table is a subset (~200 of ~2231);
  script-data escaped states (`<!--` inside `<script>`) are not
  modelled; encoding sniffing is absent (UTF-8 assumed)
- No DOM mutation API yet (append/remove/move) beyond what the
  parser uses; no fragment parsing (`innerHTML`) yet

## Ferra pain points hit in Stage 1 (evidence)

Measured/observed on Ferra 4.9.0, not speculation. **Update
2026-12-16:** Ferra v4.10.0 (both compilers, byte-identical
re-bootstrap) fixed items 1–3 and 8 below — `String`
capacity/`reserve`/amortized `push` (200k pushes: 15.2 s →
0.002 s), string slicing `s[a..b]` (owned copy, bounds
checked), `Vec::pop/insert/remove/truncate/clear/swap_remove/
reserve` + `sort_by` with a bare fn, and the LICM
stale-struct-scalar bug (regression-tested). The Stage 4
memory note above is the current pacing item.

1. **`String::push` is O(n²).** Building a 200k string byte by
   byte took ~15.1 s; the same bytes via `Vec<u8>` +
   `String::from_utf8` took ~5 ms; `push_str` of 64-byte chunks
   took ~0.24 s. Every accumulation in this package therefore
   goes through `Vec<u8>` buffers converted once. A `String`
   capacity/`reserve` (or amortized push) is the single most
   valuable stdlib fix for browser work.
2. **No string slicing.** `&s[a..b]` is a compile error in
   4.9.0 (`string index must be an integer, found Range<i32>`)
   despite SPEC listing it as supported. Substrings are
   hand-rolled byte copies (`byt_substr`).
3. **No `Vec::pop/insert/remove/clear/truncate`.** Open-element
   stacks, serializer work stacks, and text buffers all carry a
   manual length cursor and reuse slots; clearing a buffer
   means replacing it with a fresh `Vec`.
4. **`&mut` does not coerce to `&`, and forwarding a `&mut`
   parameter moves it.** Call sites are full of `&*doc` /
   `&mut *doc` reborrows; reading `doc.head` in the same call
   that takes `&mut doc` is a borrow error, so ids are hoisted
   into locals first. The borrow checker is also
   flow-insensitive across `if`/`else` branches in places:
   reading `doc.head` in a later branch after an earlier branch
   mutably borrowed `doc` is rejected.
5. **No `Vec<struct>`, no recursive types, bare names unique
   package-wide** — hence parallel-column arenas and prefixed
   function names (`dom_*`, `tok_*`, …). This shape is actually
   good for a browser (cache-friendly, stable ids); the cost is
   boilerplate: every column is a separate push, and struct
   literals need pre-annotated `Vec` locals because
   `Vec::new()` in a struct literal defaults to `Vec<i32>`.
6. **No closures** — the tokenizer materializes a token arena
   instead of emitting via callback. Acceptable here (and it
   makes the tokenizer independently testable); the JS stage
   will model closures as arena data, per PLAN.md.
7. **`&struct.field` arguments are garbage** (known ecosystem
   issue): pass clones or ids. `char` variables print as their
   numeric code, so byte-oriented code compares against integer
   codes or char literals carefully.
8. **Struct-literal scalar fields go stale in a loop (Stage 2,
   measured).** `let mut sub = CssParser { src: inner_copy,
   pos: 0 };` inside the `@media` query loop kept `pos = 22`
   from the previous iteration's parser, so the second query's
   rules silently never parsed. Workaround: assign scalar
   fields explicitly after construction (`sub.pos = 0;`).
   Related flow-insensitivity: returning a struct variable in
   one branch makes later uses a moved-value error even on
   paths that never took that branch (clone on early return),
   and an immutable borrow in a later `else if` condition is
   rejected if an earlier branch mutably borrowed the same
   variable (hoist the peek, or read fields directly).
9. **Negative `%` stored into a `Vec<u8>` stays negative
   (Stage 3, measured).** `((-3) % 256) as u8` pushed into a
   byte buffer read back as a negative `i32`, which sent the
   PNG compressor's hash negative and indexed out of bounds;
   the Sub filter now normalizes with `((d % 256) + 256) % 256`.
10. **Column boilerplate is the tax (Stage 2).** 69 computed-style
   columns (98 after Stage 3) means 69 declarations, 69 default fills, 69 parent
   reads, 69 assignments — generated once from a column list
   during development, but the committed source carries it all.
   A `Vec<struct>` or even struct-update syntax would cut
   `style.fer` roughly in half; the arena shape itself remains
   the right call for layout.

## Supported subset (Stage 5a: JavaScript engine core)

A tree-walking interpreter over flat arenas (parallel `Vec`
columns, `i32` ids), host-agnostic by design: the core knows
nothing about the DOM. A host registers native functions by
integer id (`js_host_define_fn(&mut vm, "setTimeout", 1, 2)`)
and implements them in the `js_host_dispatch` match in
`src/jshost.fer` (Ferra has no function pointers). The browser
host (Stage 5b) and a possible Node-like host share the core.
`console.*` output goes to a buffer the host drains
(`js_console_drain`), or straight to stdout with
`js_console_set_print`. Timers, fetch, DOM, fs are host
concerns and are not installed by the core.

Language: `var`/`let`/`const` with TDZ and per-iteration
`let` bindings, closures, arrows, destructuring with
defaults/rest, spread, template literals + tagged templates,
optional chaining, nullish/logical assignment, classes
(extends, `super`, static/instance fields and methods,
getters/setters, computed names, `#private` names mangled to
`#Class.name`), exceptions with `try`/`catch`/`finally`,
labels, `switch`, `for-in`/`for-of`, generators/async syntax,
direct and indirect `eval`, strict mode. Library: Object
(incl. descriptors, freeze/seal, `groupBy`), Function
(call/apply/bind), Array (incl. `flat`, `at`, `with`,
`toSorted` family, stable sort), String, Number (exact
shortest-round-trip `Number::toString` — Ferra 4.10.0's own
f64 printing is wrong for some values, e.g. `120.0` prints
as `129`, so digits are expanded exactly from the binary
mantissa), Boolean, Math, JSON (reviver/replacer/indent,
circular detection), Error family + AggregateError, Promise
(then/catch/finally, `all`/`race`/`allSettled`/`any`/
`withResolvers`, microtask queue, `queueMicrotask`), Map/Set
(incl. set operations), WeakMap/WeakSet, Symbol (registry,
well-known symbols, `Symbol.iterator` protocol), Date (UTC;
local time = UTC, no timezone database), RegExp (own
backtracking engine: captures, named groups, backreferences,
lookahead, lookbehind approximation, `lastIndex`), URI
encode/decode, `parseInt`/`parseFloat`.

GC is mark-sweep over the object/property/entry/environment
arenas with free lists, run only at safe points (end of
`js_run` when allocation passes a threshold, microtask drain,
explicit `js_collect`) because Ferra locals holding JS values
are not scannable roots mid-expression.

Gate: a 133-fixture JS corpus in `src/jstest.fer` (fresh VM
per fixture, exact completion-value comparison, honest
pass/total printed) plus host/console/GC tests — 133/133
fixtures pass; see Tests below. `examples/js-demo` runs a
script (or a built-in demo) from the command line.

### Known gaps vs ECMAScript (Stage 5a)

- No static ES modules (`import`/`export` are a syntax error,
  dynamic `import()` rejects — no host module loader yet).
- No BigInt (literals are a syntax error).
- Async functions run synchronously and return a settled
  promise; `await` unwraps settled promises and throws on a
  pending one. Generators parse but `yield` throws. Both need
  stack suspension (a later engine stage).
- String length/indexing is by Unicode code point, not
  UTF-16 code unit (astral characters count 1, not 2);
  case conversion is ASCII/Latin-1 oriented, `normalize` is
  identity, `localeCompare` is plain ordering.
- `#private` names are mangled property names, not true
  private names (no brand checks, visible via own-keys
  search tricks).
- String/symbol/AST arenas are append-only (not GC'd);
  WeakMap/WeakSet values are marked by the GC (keys are not).
- Date local time is UTC; `Date.parse` covers an ISO subset.
- RegExp: no Unicode property escapes (`\p{...}` throws),
  case folding is ASCII/Latin-1, lookbehind is approximated
  by trying start positions, match indices (`d` flag) are
  accepted but not produced, indices are code-point based.
- Number parsing accumulates the mantissa in f64, so very
  long literals may differ by 1 ulp from correctly-rounded
  parsing; `toFixed`/`toPrecision`/`toExponential` may differ
  in exact binary rounding edge cases.
- `Function.prototype.toString` returns native-code style
  text; `arguments` is not linked to parameters; `for-of`
  drains the iterable before running the body; collection
  iterators snapshot entries; property lookup is linear (no
  inline caches, bytecode or JIT yet).


## Supported subset (Stage 5b: browser host)

`src/webhost.fer` + `src/webdom.fer` install the browser host
on the host-agnostic engine core. Host state lives in the
VM's opaque `host` slot; the interpreter never reads it, and
native getters/setters/methods dispatch by integer id through
`js_host_dispatch`. One JS wrapper per DOM node id (cached and
rooted for the page's life), so `el === el` and listener
identity hold. The User-Agent is honestly
`Mozilla/5.0 (compatible; FerBrowser/0.6.0; Linux x86_64)
FerBrowser/0.6.0` (the single `NET_USER_AGENT` constant,
shared with the HTTP header); there is no browser impersonation or
challenge evasion.

Globals and DOM:

- `window`/`self`/`globalThis`/`top`/`parent`/`frames`,
  `document`, `navigator` (honest FerBrowser UA and
  `userAgentData`), `location`, `history`, `screen`
  (host viewport), `performance`, `crypto`
  (`getRandomValues` over a byte Array, `randomUUID`),
  `localStorage`/`sessionStorage` (in-memory), `customElements`
  (define/get recorded; elements are not upgraded).
- Queries: `querySelector`/`querySelectorAll` (CSS engine,
  `:scope` supported), `getElementById`,
  `getElementsByTagName`/`ClassName`/`Name`, `matches`,
  `closest`. Results are real JS Array snapshots with
  `.item(i)`, not live NodeList/HTMLCollection objects.
- Mutation: `appendChild`/`insertBefore`/`removeChild`/
  `replaceChild`, `append`/`prepend`/`before`/`after`/
  `replaceWith`/`remove`, `cloneNode`, DocumentFragment
  insertion (moves children), `innerHTML`/`outerHTML`
  get/set, `insertAdjacentHTML`/`Element`/`Text`,
  `textContent`, attributes (`get`/`set`/`remove`/`has`/
  `toggle`/`getAttributeNames`, `attributes` snapshot with
  `getNamedItem`), reflected properties (`id`, `className`,
  `href`, `src`, `title`, `name`, `type`, form `action`/
  `method`, `htmlFor`, `tabIndex`, …), tree navigation
  (`parentNode`, `childNodes`, `children`, siblings,
  `ownerDocument`, `isConnected`, …), and document
  properties/methods (`documentElement`/`head`/`body`,
  `title`, `readyState`, `URL`, `cookie`, `activeElement`,
  `currentScript`, `forms`/`images`/`links`/`scripts`,
  `createElement`/`TextNode`/`Comment`/`DocumentFragment`,
  `createTreeWalker`/`createNodeIterator` snapshots).
- `classList` (add/remove/toggle/contains/replace/item/
  forEach, synced to the `class` attribute), inline `style`
  backed by the `style` attribute (`cssText`, `length`,
  `getPropertyValue`/`setProperty`/`removeProperty`, common
  camelCase accessors), `dataset` snapshot from `data-*`,
  `getComputedStyle` snapshot, `matchMedia` (width/height
  features; dark/reduced-motion/print report false), and
  geometry (`getBoundingClientRect`, `offset*`/`client*`/
  `scroll*`) forcing a synchronous style+layout pass cached
  until the next mutation.
- Form controls keep property state separate from attributes
  (`value`/`checked`/`disabled`, select `value`/
  `selectedIndex`/`options`, form `elements`, label
  `control`). `element.click()` runs activation behavior:
  checkbox/radio toggling with `input`/`change`, label
  forwarding, submit/reset buttons, `javascript:` links, and
  form submission recording the navigation URL (GET query
  built from successful controls). Navigation itself is
  recorded in `host.nav_url`, not performed.

Events, timers, network:

- `addEventListener`/`removeEventListener` (boolean or
  `{capture, once, passive}` options, dedupe, `handleEvent`
  objects), `on*` property handlers, inline `on*` attributes
  (compiled lazily on first dispatch; `event` and `this`
  work, the element/document scope chain does not),
  `dispatchEvent`, Event/CustomEvent/mouse/keyboard/focus/
  input/pointer/wheel constructors, capture → target →
  bubble propagation through ancestors, document and window,
  `preventDefault`/`stopPropagation`/
  `stopImmediatePropagation`/`composedPath`. Listener
  exceptions are reported and dispatch continues; microtasks
  drain at host task boundaries (script end, lifecycle
  events, timer pump, host click), not inside nested
  dispatch.
- `setTimeout`/`setInterval`/`clearTimeout`/
  `clearInterval` (extra arguments and string code),
  `requestAnimationFrame`/`cancelAnimationFrame`,
  `requestIdleCallback` approximated as a timer. The host
  pumps timers under a wall-clock budget and task cap, so a
  page with `setInterval` cannot hang the host.
- `fetch` (string or `Request` input, method/headers/body,
  `data:` URLs, HTTP/HTTPS through the Stage 4 client with
  cookies/cache/redirects/gzip) returning a real Promise, and
  `XMLHttpRequest` (async completion as a timer task, sync
  mode, `responseType` text/json/arraybuffer/blob,
  readystatechange/load/error/loadend). `Headers`,
  `Response` (`text`/`json`/`arrayBuffer`/`blob`/`clone`),
  `URL`, `URLSearchParams`, `FormData`, `Blob`,
  `TextEncoder`/`TextDecoder`, `MutationObserver`
  (childList/attributes/characterData/subtree, delivered
  after scripts/tasks), one-shot
  `IntersectionObserver`/`ResizeObserver` approximations,
  and a basic `AbortController` (fetch does not honor the
  signal yet).

Script execution order is a documented simplification of the
spec (which interleaves parsing): the document is parsed
whole, classic scripts run in document order, then `defer`
scripts, then `readyState = interactive` +
`readystatechange` + `DOMContentLoaded`, then `async`
scripts in document order, then `readyState = complete` +
`load` on window, then timers are pumped for the caller's
budget. External scripts are fetched through the shared
Stage 4 client (cap: 128 executed scripts); `data:` script
URLs work; load failures and uncaught errors are counted and
reported, later scripts still run. `type=module` and
import maps are skipped and counted, so `nomodule` scripts
run. Dynamically inserted connected `<script>` elements
execute on insertion; scripts set via `innerHTML` do not.
Dynamically inserted stylesheet `<link>` elements are
fetched into the cascade; dynamically inserted images are
not fetched or decoded yet.

### Known gaps vs the web platform (Stage 5b)

- No ES modules/import maps, Proxy, typed arrays/ArrayBuffer
  (`arrayBuffer()` and `TextEncoder.encode` return byte
  Arrays), DOMParser, WebAssembly, workers, WebGL, media,
  shadow DOM, or iframes. Canvas 2D `getContext` returns a
  no-op stub (no rasterization); other contexts return
  `null`.
- Fetch/XHR transport is synchronous under the async surface.
  CORS/same-origin and mixed-content basics are enforced
  since Stage 7 (below), but this is not yet a complete
  security model (no CSP, no sandboxing, no SameSite).
  `FormData` bodies are encoded
  `application/x-www-form-urlencoded`, not multipart.
  Web storage is in-memory only.
- NodeList/HTMLCollection/`attributes`/`dataset`/computed
  style are snapshots, not live objects; assigning a new
  `dataset` key does not reflect to an attribute.
  `URL.searchParams` mutations do not reflect back into the
  URL. Per-tag `HTML*Element` constructors share the
  HTMLElement prototype, so `instanceof` is permissive.
- `alert` logs to the console buffer; `confirm` returns
  false and `prompt` returns null (no UI yet). Location/
  history are partial (push/replace update URL/state;
  back/forward/go are no-ops). Service worker, geolocation,
  clipboard and permissions are honest stubs.
  `IntersectionObserver` always reports intersecting;
  MutationObserver records carry `oldValue`/siblings as
  `null`. Geometry and re-render recompute style+layout for
  the whole document per invalidation.
- Ferra measured pain (Stage 5b): nested field assignment
  through `&mut JsVm` (`vm.host.x = v`) does not persist —
  the nested place is written through a copy — and pushing
  through `vm.host.<vec>` loses the length/capacity update
  (an infinite loop in grow-until-length code). All host
  scalar/struct/Vec-column writes therefore go through
  setters taking `&mut WebHost` directly, and mutating
  `host.doc`/`host.client` calls go through `&mut WebHost`
  wrappers for the same reason at one more nesting level.

## Supported subset (Stage 7: compatibility hardening basics)

Policy lives in `src/compat.fer` (`cmp_*`, pure and offline
testable); enforcement is wired into the loader and the web
host. Principle (PLAN.md): no registration, no disguise.

- **Honest identity everywhere.** One constant,
  `net::NET_USER_AGENT` =
  `Mozilla/5.0 (compatible; FerBrowser/0.6.0; Linux x86_64)
  FerBrowser/0.6.0`, is the HTTP `User-Agent` (including
  proxy CONNECT), `navigator.userAgent`, and the
  `userAgentData` brand (`FerBrowser`/`0.6`, platform
  `Linux`). No Chrome/Safari tokens anywhere. Pages cannot
  override identity/policy headers: fetch/XHR strip `Host`,
  `Cookie`, `User-Agent`, `Referer`, `Origin`, `Sec-*` and
  `Proxy-*` from page-supplied headers.
- **Complete standard header set.** Per request context
  (document/style/image/script/fetch): `Host`, `User-Agent`,
  `Accept` per destination (truthful image types),
  `Accept-Language: en`, `Accept-Encoding: gzip` (no Brotli
  decoder, so none claimed), `Referer` under
  strict-origin-when-cross-origin (full same-origin,
  origin-only cross-origin, none on https→http downgrade),
  `Origin` for CORS and non-GET/HEAD requests,
  `Upgrade-Insecure-Requests` on navigation, Fetch Metadata
  (`Sec-Fetch-Dest/Mode/Site`, `Sec-Fetch-User: ?1` on
  navigation; same-site is reported as cross-site — no
  public-suffix list yet), `Cookie`, cache validators, and
  `Connection: close` (truthful: no pooling yet).
- **Persistent cookies/cache (Linux profile).** Opt-in via
  `FERBROWSER_PROFILE=<dir>` or
  `net_client_load_profile`/`net_client_save_profile`:
  `cookies.txt` + `cache.txt`, versioned tab-separated text
  (percent-escaped fields, base64 cache bodies). Session
  cookies are never persisted, expired cookies are dropped,
  `no-store` never enters the cache, caps are 512 cookies /
  128 cache entries / 1 MiB per body / 8 MiB total, and
  malformed profile lines are skipped. Saved after document
  and fetch/XHR request chains. Plaintext on disk — a
  first-generation profile, not an encrypted vault.
- **Mixed content.** An https page's http subresources
  (stylesheet + `@import`, image, script, dynamic
  stylesheet, fetch/XHR) are blocked before any network
  traffic and counted (`Page.mixed_blocked`); https→http
  redirect downgrades are blocked for subresource/fetch
  requests. Loopback (`localhost`, `127.0.0.1`, `::1`) is
  exempt as potentially trustworthy. Top-level navigation
  is never blocked by this rule.
- **CORS / same-origin (fetch/XHR).** Cross-origin simple
  requests are sent without cookies unless credentialed
  (fetch `credentials: "include"`, XHR `withCredentials`;
  `"omit"` also suppresses same-origin cookies), and the
  response body is only exposed when
  `Access-Control-Allow-Origin` permits the page origin
  (exact echo + `Access-Control-Allow-Credentials: true`
  when credentialed, `*` never suffices there).
  Non-simple requests (method or non-safelisted headers,
  incl. `application/json`) require a successful `OPTIONS`
  preflight first. Redirects landing cross-origin are
  re-checked. Cross-origin pages only read CORS-safelisted
  response headers plus `Access-Control-Expose-Headers`.
- **Challenge pages: detect and display, never solve.**
  `cmp_challenge_kind` labels interstitials (Cloudflare via
  `cf-mitigated: challenge` / challenge-platform markers,
  Turnstile/reCAPTCHA/hCaptcha widgets gating a
  403/429/503 document, generic captcha gates); a widget
  embedded on a normally-loaded page is not an
  interstitial. The loader records `Page.challenge`,
  inserts a notice banner above the page exactly as
  served, and scripts still run so a human user can
  complete the check. No auto-solving, no fingerprint
  spoofing, no evasion.
- **Real-site corpus.** `examples/corpus` probes one
  document per process; `scripts/corpus.sh` runs the fixed
  10-site list (including Cloudflare-fronted sites) and
  writes `docs/CORPUS.md` with loads / challenged /
  blocked / error per site. Document-level only:
  subresources and page JS are not exercised, and results
  depend on the egress IP reputation of the machine.
- **HTTP/2: design only** (`docs/HTTP2.md`). ALPN offers
  exactly `http/1.1` until connection pooling, HPACK and
  the frame layer land behind their own gate; offering
  `h2` earlier would be a false capability claim.

Known limits of this layer: no CSP/SameSite/sandboxing, no
public-suffix list (same-site ≈ cross-site in Fetch
Metadata and cookie Domain scoping), no preflight cache, no
`Vary`, plaintext profile, challenge detection is
marker-based (a novel interstitial may classify as
blocked), the HTTP cache is not partitioned by origin or
credentials, and the FerOS shell does not use these paths
yet.

## Tests and gate

```
ferra test        # 100 tests: Stage 1 (32) + CSS/cascade (17)
                  # + font/layout/paint/PNG (22) + Stage 4
                  # URL/HTTP/cookies/cache/gzip/image/loader
                  # (11, offline saved-response fixtures)
                  # + Stage 5a JS corpus (4 tests, 133 fixtures)
                  # + Stage 5b browser host (8 tests, offline)
                  # + Stage 7 compat/net/host policy (6 tests)
```

Fixtures in `tests/fixtures/`: `example.html`
(https://example.com/, fetched 2026-12-16, verbatim),
`wikipedia-web-browser.html`
(https://en.wikipedia.org/wiki/Web_browser, fetched
2026-12-16, verbatim, 421,856 bytes → 7,678 DOM nodes), plus
hand-written `malformed.html`, `entities.html`, and
`interactive.html` (Stage 5b gate: inline scripts mutate the
DOM, a counter button is clicked twice by the host, a timer
fetches a `data:` URL, then the page re-renders).

Examples (stage gates):

```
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

Screenshots (1280×800, checked in as visual gates):
`screenshots/example.png` (centred column on #eee, matching
the real page), `screenshots/wikipedia.png` (Stage 3, top
viewport, unstyled because the Vector stylesheet was not yet
fetched), `screenshots/wikipedia-styled.png` (Stage 4, live
fetch with real Vector CSS — the screenshot shows the truth,
not a mock), and `screenshots/js-interactive.png` (Stage 5b,
the interactive fixture after script mutation and two host
clicks: counter at 2, script-built list, status updated by
the click handler). Layout numbers (body/h1 boxes, centred
example.com column) and PNG dimensions/pixels are asserted
in tests.

Measured 2026-12-16 on the dev VM with the Ferra 4.9.0 release
binary: `ferra test` 70/70 green; parse-demo on the Wikipedia
fixture (tokenize + tree-build + serialize, whole process)
~0.17 s; style-demo on Wikipedia (parse + cascade over 4,062
elements, 307 rules, 5,171 rule–element matches, whole process)
~0.8 s. On that fixture the main Vector stylesheet is external
(2 `<link>` sheets, counted not fetched), so computed styles
come from the UA sheet, 11 TemplateStyles `<style>` blocks
(0 rules dropped) and inline styles: body margin 8px, h1 32px
bold, link color `rgba(0,0,238,255)`, `.hatnote` italic from
author CSS. example.com computes body font 16px/1.6
system-ui, max-width 416px, margin auto, padding-top 25vh,
centered text, html background `#eee` via `light-dark()`.

Stage 3 measured the same day: render-demo on example.com
(parse + cascade + layout + paint + PNG, whole process) ~1.1 s,
46,537-byte PNG; on Wikipedia ~2.7 s, 93,166-byte PNG — 1,643
live boxes, 5,090 text runs, 646 lines, 4 floats, page height
13,973px at 1280 wide, body box x=8 y=8 w=1264, h1 box
y=1519.26 h=38.4. example.com body box x=400 w=480 (416px
content column centred by auto margins), first text line at
the 25vh padding edge. PNG output verified by decoding with
Pillow; a synthetic Vietnamese flex/table/float/form page was
rendered and eyeballed during development (Vietnamese
precomposed glyphs render with correct tone marks).

Stage 4 measured live 2026-12-16 in the dev VM (egress via
the environment proxy, honest `FerBrowser/0.2.0` UA):
`https://example.com/` → 200, ALPN `http/1.1`, 577 HTML
bytes, title "Example Domain", rendered 1280×800 in ~3 s.
`https://en.wikipedia.org/wiki/Web_browser` → 200, ALPN
`http/1.1`, 421,850 HTML bytes, 2 external stylesheets
fetched (215,878 CSS bytes, `@import` none), 1,989 rules
(44 dropped), 4,062 elements, 13 images fetched / 8 decoded
(PNG thumbnails incl. the protection-lock icon) / 5 failed
(SVG logo/icons and the CentralAutoLogin pixel), 1,889 live
boxes, 4,928 text runs, 159,239-byte PNG in ~33 s at ~3 GB
peak RSS (allocation churn, above). What breaks in the
screenshot, honestly: the Wikipedia logo/wordmark are SVG
(black placeholder squares), the Contents sidebar renders
above the title instead of beside it (grid/flex subset),
search-button text sits high, `page_height` reports the
800px viewport (Vector's height/overflow model vs our
layout), and JS-driven UI is absent. Transient subresource
failures were also observed (one run lost both stylesheets
to connection timeouts and rendered unstyled; a retry
succeeded) — failures are counted, never hidden.

Stage 5b measured live 2026-12-16 in the dev VM (honest
`FerBrowser/0.4.0` UA): the interactive fixture runs 2
scripts with 0 failures, 16 DOM mutations, console order
`head,body,dcl`, and re-renders 1280×800 after two host
clicks (`screenshots/js-interactive.png`, 115,249 bytes).
Real-page trial: `https://news.ycombinator.com/` → 200,
32,652 HTML bytes, 1 stylesheet fetched, 2 images fetched /
1 decoded / 1 failed, 1 external script fetched and run with
0 failures and 0 DOM mutations, rendered 1280×800 in ~23 s.
What breaks there, honestly: the table layout renders
centred/overlapping instead of HN's left-aligned table, the
logo is a placeholder box, and the script's vote/hide
interactions were not exercised. The Wikipedia article with
scripts (`https://en.wikipedia.org/wiki/Web_browser` via
page-demo) was OOM-killed in this VM before rendering —
allocation churn in the loader/TLS/script path remains the
pacing item, exactly as measured in Stage 4.

Dependencies: `tls`/`gzip` are sibling path deps and `dns` a
git dep until the ecosystem `crypto`/`tls` fixes from this
stage are pushed; then all three switch to git deps like the
other ecosystem repos (push order: crypto → tls →
ferbrowser). A standalone clone therefore needs the sibling
ecosystem checkouts for now.

## License

MIT. See [LICENSE](LICENSE).
