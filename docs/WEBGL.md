# WebGL in FerBrowser — assessment (not implemented)

Status as of the batch-integrated merge into master
(modules/Proxy/workers/grid/JPEG/SVG/HTTP2) plus the
uncommitted FerOS amalgamation work: **WebGL is not
implemented, and is not stubbed.** This document records
what exists, what a real implementation needs, and the
order prerequisites should land in. Assessment only; no
code was written for this.

## Current behaviour (honest)

- `canvas.getContext("webgl")`, `"webgl2"` and
  `"experimental-webgl"` return `null`
  (`src/webdom.fer`, method code 245: only `"2d"` returns
  an object, everything else is `null`). Pages that
  feature-detect WebGL therefore take their no-WebGL
  fallback path, which is the correct failure mode.
- `getContext("2d")` returns a no-op stub: the common
  method names exist and do nothing, `measureText` /
  `getImageData` / gradients are placeholders, nothing is
  rasterized, and `toDataURL()` returns `"data:,"`.
  Canvas is laid out as a replaced element (300x150
  default) and painted as an empty box.
- There are **no typed arrays / ArrayBuffer** in the JS
  engine (`src/jsclone.fer`, `src/webhost.fer` note this
  explicitly; `arrayBuffer()` and `TextEncoder.encode`
  return plain byte Arrays, structured-clone transfer
  lists are rejected). This alone blocks WebGL: vertex
  data, uniforms and pixel readback are all typed arrays
  in the API.
- Painting is a software rasterizer (`src/paint.fer`,
  packed XRGB framebuffer, display list). There is no GPU
  path in the core; FerOS GPU compositing is shell-side
  and exposes no shader/3D API to the core. The FerOS
  amalgamation (`scripts/feros-amalgamate.py`) carries the
  same canvas behaviour as Linux.

## What a real implementation requires

WebGL 1.0 is effectively OpenGL ES 2.0 in the browser.
A pure-Ferra implementation needs, in dependency order:

1. **Typed arrays / ArrayBuffer / DataView** in the JS
   engine core (all integer/float views, clamped array,
   byte-offset/length semantics, structured-clone
   integration). This is a prerequisite for WebGL and
   independently unblocks real pages (binary fetch,
   crypto, codecs, wasm-adjacent code). It should land
   first regardless of the WebGL decision.
2. **A real Canvas 2D** on the existing software
   rasterizer (paths, fills, gradients, drawImage,
   ImageData). Smaller than WebGL, shares the
   framebuffer/texture plumbing, and is probed by far
   more pages than WebGL.
3. **GLSL ES 1.00 compiler**: lexer/parser/type checker
   for shaders plus either an interpreter or a
   transpiler to Ferra-level operations. This is a second
   language front end next to the JS engine, with its own
   conformance surface (precision qualifiers, built-in
   functions, swizzles, matrices).
4. **The GL pipeline**: buffers/attributes, uniforms,
   textures (the JPEG/PNG/GIF/BMP decoders already
   exist), framebuffers/renderbuffers, depth/stencil,
   blending, viewport/scissor, `readPixels`, context
   creation attributes, `webglcontextlost` handling, and
   compositing the drawing buffer into page paint
   (preserveDrawingBuffer semantics included).
5. **Performance reality**: a software fragment pipeline
   interpreting GLSL per pixel will run simple demos and
   fingerprinting probes, not real 3D apps. On FerOS the
   honest long-term path is a shell GPU API the core can
   target; until that exists, WebGL would be
   correctness-first and slow, like the rest of the
   renderer under QEMU.

Scale reference from this repo: SVG is ~3.6k lines,
HTTP/2+HPACK ~2.7k, JS modules+Proxy+clone ~2.8k.
Typed arrays + Canvas 2D + a WebGL 1.0 subset with GLSL
is several times the largest of those — a multi-stage
track of its own, not a batch item. WebGL 2.0 (GLSL ES
3.00, VAOs, transform feedback, MRT) is a further step
and should not be attempted before 1.0.

## Explicitly not doing

- **No fake context.** Returning a context object whose
  methods no-op (like the 2D stub) would be worse than
  `null` for WebGL: feature detection would pass, pages
  would skip their fallback, and render blank or crash
  on `getParameter`/`getExtension` results that cannot
  be truthful. The honest identity rule (PLAN.md: no
  registration, no disguise) also rules out copying
  Chrome's `UNMASKED_RENDERER_WEBGL` strings if/when a
  context exists; it must report FerBrowser's own
  renderer truthfully.
- **No fingerprinting surface first.** Some challenge
  scripts probe WebGL parameters; implementing just
  enough to look like a GPU, without rendering, is
  disguise, not compatibility.

## Recommendation

Keep returning `null`. Land typed arrays first (general
compatibility win), then real Canvas 2D, then decide
WebGL 1.0 as its own gated stage with a fixture gate
(rendered triangle/textured quad PNGs asserted like the
existing screenshot gates), ideally once FerOS exposes a
GPU API so the work is not software-only forever.
