# ES modules, Proxy/Reflect, and Web Workers

This batch (unreleased, on top of v0.6.0) adds three pieces
of the modern web platform to FerBrowser's JavaScript engine
and browser host:

1. **ES modules** — static `import`/`export`, dynamic
   `import()`, `import.meta`, import maps, JSON modules.
2. **Proxy + Reflect** — all 13 traps with an invariant
   subset, and all 13 `Reflect` methods.
3. **Web Workers** — classic and module workers,
   `postMessage` with structured clone, `importScripts`,
   nested workers, error events.

Demo gate: `tests/fixtures/module-proxy-worker.html`
(import-map module + Proxy state + Blob worker) rendered by
`examples/page-demo` to `screenshots/js-module-proxy-worker.png`.

## ES modules

Engine core (`src/jsmodule.fer`, host-agnostic):

- Static imports: default, named (incl. `as` and string
  names), namespace, side-effect, and combinations.
  Exports: declarations (`const`/`let`/`var`/`function`/
  `class`/`async function`), `export default` expression and
  declaration (named or anonymous), export lists, re-export
  from, `export * from`, `export * as ns from`.
- Module graph loading is depth-first; records are created
  before recursing, so **cycles** terminate. Instantiation
  (all bindings created, function declarations initialized)
  happens for the whole graph before any module evaluates,
  and evaluation is post-order. Imported names are **live
  bindings** (getter bindings reading through to the
  exporting module); assigning to an import is a TypeError;
  `let`/`const`/`class` bindings throw on TDZ access,
  including across cycles.
- Link errors are `SyntaxError`: missing export, ambiguous
  star export (excluded from the namespace object, importing
  it fails), duplicate export name, duplicate lexical/import
  binding. Star exports do not re-export `default`.
- Module namespace objects: null prototype, sorted keys,
  read-only live properties, `Symbol.toStringTag === "Module"`,
  non-extensible, not iterable.
- Modules are strict, top-level `this === undefined`, and a
  module is evaluated once per (realm, URL); an errored
  module rethrows its stored error on later import.
- Dynamic `import(specifier, options?)` returns a promise
  for the namespace and never throws synchronously
  (specifier/options errors reject). `options.with.type`
  of `"json"` selects a JSON module.
- `import.meta.url` and `import.meta.resolve(specifier)`.
- Top-level `await` parses and works for settled promises
  (including `await import(...)`); see limits below.
- JSON modules via import attributes
  (`with { type: "json" }`, legacy `assert` accepted);
  importing a `.json` URL without the attribute is an error.
- **Import maps**: top-level `imports` only, exact mappings
  and trailing-slash prefix mappings; later maps do not
  override earlier keys. `scopes` are rejected with an
  honest TypeError instead of being silently ignored.
- **Bare specifiers** resolve only through an import map.
  Otherwise resolution fails with a TypeError naming the
  specifier (`Failed to resolve module specifier "...":
  bare specifiers are not supported without an import map`).
  There is no `node_modules` guessing and no `#imports`
  package-imports support.
- Specifier resolution: `data:`/`blob:` as identity,
  absolute `http:`/`https:`/`file:`, and `./`/`../`/`/`/
  protocol-relative against the referrer. Unsupported
  schemes throw a TypeError naming the specifier.

Browser host (`src/webhost.fer`):

- `<script type="module">` (inline and `src`) is deferred
  and runs in document order interleaved with `defer`
  scripts, before `DOMContentLoaded`; `async` module
  scripts run with the async queue. `<script type="importmap">`
  registers as encountered during the classic-script pass.
  `nomodule` scripts are now skipped. Dynamically inserted
  module scripts execute on insertion.
- Inline modules get a synthetic URL derived from the page
  base (`?fer-inline-module=<node id>`), so relative imports
  resolve against the page and `import.meta.url` shows the
  synthetic URL.
- Module fetching: defined-source registry (tests/embedders),
  `data:` (JavaScript/JSON media type required), `blob:`
  (Blob type checked when present), `file:` (only when the
  page itself is `file:`), and `http:`/`https:` through the
  Stage 4 client with the existing mixed-content and CORS
  checks. A present-but-wrong `Content-Type` is an error;
  an absent one is accepted (documented leniency).
- Classic external scripts additionally accept `blob:` and
  `file:` (file pages only) sources.

Host API: `js_run_module(vm, url)`, `js_module_define_source`,
`js_module_add_importmap`, `js_module_set_base_url` in
`src/jshost.fer` / `src/jsmodule.fer`.

### Module limits

- Loading is synchronous under the hood (like fetch/XHR in
  this stage); the async surface and ordering are preserved
  except for one documented deviation: dynamic `import()`
  during module evaluation loads synchronously and returns a
  settled promise, so top-level `await import(...)` works
  even though the engine cannot suspend. Outside module
  evaluation, dynamic import is queued as a microtask.
- Top-level `await` on a pending promise throws (the
  interpreter unwraps settled promises only; true suspension
  needs a stack machine). `await` inside a nested non-async
  arrow at module top level may parse when it should not.
- No import-map `scopes`, no `#imports`, no CSS/Wasm/text
  modules (non-JSON import attribute types are a syntax
  error), no modulepreload/preload semantics, no
  `import.meta` properties beyond `url`/`resolve`.
- Module scripts are counted in `scripts_run`/`scripts_failed`
  like classic scripts; an import map counts as run on
  success. The 128-script cap applies to the deferred queue
  as a whole.

## Proxy + Reflect

Engine core (`src/jsproxy.fer`): `Proxy` constructor
(requires `new`, no own `prototype`), `Proxy.revocable`
(revoke is idempotent; revoked proxies throw TypeError on
any trap operation, while `typeof` still reflects the
target), and all 13 traps: `get`, `set`, `has`,
`deleteProperty`, `ownKeys`, `getOwnPropertyDescriptor`,
`defineProperty`, `getPrototypeOf`, `setPrototypeOf`,
`isExtensible`, `preventExtensions`, `apply`, `construct`.
Absent/null/undefined traps forward to the target; a
non-callable trap is a TypeError. Callable proxies work
with `typeof`, `instanceof`, `Array.isArray` (proxy of an
array), `Object.keys`/spread/`Object.assign`/`JSON.stringify`
through the traps, and proxies in prototype position.

`Reflect` has all 13 methods with receiver semantics
(`Reflect.get`/`set` with a distinct receiver define/read
through the receiver, returning `false` instead of throwing
where the spec says so).

Invariant subset enforced (violations throw TypeError):

- `get`/`set`: non-writable non-configurable data properties
  and setterless/getterless non-configurable accessors
  cannot be misreported or silently written.
- `has`/`deleteProperty`: non-configurable (and, for `has`,
  non-extensible own) properties cannot be hidden or
  reported deleted.
- `ownKeys`: result must be an object of string/symbol keys
  with no duplicates, must include non-configurable keys,
  and must match exactly for non-extensible targets.
- `getOwnPropertyDescriptor`: result type, absent-property
  and non-extensible rules, reported non-configurable
  descriptors must exist as non-configurable on the target;
  descriptor fields are completed.
- `defineProperty`: cannot add to a non-extensible target,
  define an absent/configurable property as
  non-configurable, make a non-configurable property
  configurable, or change its enumerability.
- `getPrototypeOf`/`setPrototypeOf`: non-extensible targets
  keep their prototype. `isExtensible` must match the
  target; `preventExtensions` returning true requires the
  target to actually be non-extensible. `construct` must
  return an object.

### Proxy limits

- The invariant checks are a subset: e.g. the full
  descriptor-compatibility matrix for `defineProperty`
  (writable/value/getter/setter changes on non-configurable
  properties reported through a trap) is only partially
  checked, although the same checks on plain objects were
  tightened in this batch.
- `Reflect.construct` newTarget handling and proxy
  subclassing follow target-prototype semantics; there is
  no special subclass-prototype handling.
- Private-name (`#x`) brand checks through proxies follow
  the engine's mangled-name model (see Stage 5a gaps).

## Web Workers

Browser host (`src/webhost.fer`, `src/webdom.fer`):
`new Worker(url, { type: "classic" | "module", name })`.
The constructor only queues an init task; the script runs
from the host pump (`web_pump`), so messages posted
immediately after construction are delivered after the
worker script runs, FIFO. Worker tasks (init, messages,
errors) are delivered before timers and even with a zero
timer budget, bounded by the pump's task cap.

- **Cooperative realm model**: each worker gets its own
  global object, global/declarative environments, and module
  registry realm inside the same VM. There is no parallelism
  and no hard isolation boundary: intrinsics and prototypes
  are shared with the page (prototype pollution crosses
  realms), and a long worker script blocks the page like a
  long main-thread script. This is the documented trade-off
  that keeps the engine single-file/amalgamable and
  deterministic in tests; a thread-per-worker model would
  need a separate VM per worker.
- Worker scope (`DedicatedWorkerGlobalScope`): `self`,
  `globalThis`, `name`, `origin`, `isSecureContext`,
  `postMessage`, `close`, `importScripts` (classic only),
  `addEventListener`/`removeEventListener`/`dispatchEvent`,
  `onmessage`/`onerror`/`onmessageerror`, timers (owned by
  the worker realm; `this` is the worker global; string-code
  timers evaluate in worker scope; timer ids are per-realm),
  `fetch`, `structuredClone`, `atob`/`btoa`, `reportError`,
  ECMAScript intrinsics (incl. `Proxy`/`Reflect`), and web
  constructors: `Event` family, `MessageEvent`, `ErrorEvent`,
  `XMLHttpRequest`, `Headers`, `Request`, `Response`, `URL`,
  `URLSearchParams`, `FormData`, `Blob`, `TextEncoder`,
  `TextDecoder`, `AbortController`, `DOMException`,
  `Worker` (nested workers), `EventTarget`,
  `DedicatedWorkerGlobalScope`. `navigator` subset
  (userAgent/language/onLine via the shared prototype;
  `hardwareConcurrency` is 1, truthful for cooperative
  execution) and `location` (`WorkerLocation` components of
  the worker script URL). No `window`, `document`,
  `localStorage`, or `requestAnimationFrame` in worker scope;
  undeclared assignment, indirect `eval`, the `Function`
  constructor, and dynamic `import()` resolve against the
  worker realm, not the page.
- `worker.postMessage(data, transfer?)` and scope
  `postMessage` structured-clone at send time (see below)
  and queue a `MessageEvent` (`data`, `origin`, `source` =
  the Worker object on the parent side and `null` inside the
  worker, `ports` = `[]`). `worker.terminate()` and scope
  `close()` drop queued init/messages to the worker and
  cancel the worker's timers (replies/errors already queued
  for the parent still deliver); later posts are dropped.
- `importScripts(...urls)` (classic workers only; module
  workers get a TypeError) resolves against the worker URL,
  loads synchronously, and evaluates in order in worker
  scope; errors propagate to the worker error reporting.
- Uncaught errors (init, module load, `importScripts`,
  message/timer/microtask handlers) fire a cancelable
  `error` `ErrorEvent` (`message`, `filename`, `lineno`,
  `colno`, `error`) at the worker scope, then at the parent
  `Worker` object unless `preventDefault()`ed; uncancelled
  errors are also recorded in the host error list/console.
  Line/column are 0 (the engine does not track them here).
- Worker script URLs: same-origin `http:`/`https:` (mixed
  content blocked, cross-origin rejected with
  `SecurityError`), `data:`, `blob:`, and `file:` on file
  pages. Relative URLs resolve against the parent realm
  (page base or parent worker script). Nested workers are
  supported to depth 4; at most 32 workers per page
  (documented caps, TypeError beyond).
- `URL.createObjectURL(blob)` / `URL.revokeObjectURL(url)`
  are implemented with a blob-URL registry; `blob:` URLs
  work for workers, modules, classic scripts, `fetch`, and
  XHR. Revoked/unknown blob URLs fail honestly.

### Structured clone subset

`structuredClone(value, options?)` and worker `postMessage`
share `src/jsclone.fer`. Supported: `undefined`, `null`,
booleans, numbers (incl. NaN/Infinity/-0), strings, plain
objects and arrays (own enumerable string-keyed properties;
symbol keys dropped; getters read; array length/holes/extra
properties preserved), `Date`, `RegExp` (source + flags,
`lastIndex` resets), `Map`/`Set` (insertion order, cloned
keys/values), `Error` family (prototype, `name`, `message`,
`stack`, `cause`), boxed `String`/`Number`/`Boolean`, and
`Blob` (new Blob with same body/type). Cycles and shared
references are preserved through a memo table; nesting
deeper than 512 is rejected.

Rejected with a `DataCloneError`-named error, like
browsers: functions, symbols and symbol wrappers, `Proxy`,
module namespace objects, `Promise`, `WeakMap`/`WeakSet`,
DOM nodes, and other platform objects (detected via host
prototypes / hidden `__fer*` state). A non-empty transfer
list is rejected honestly: there are no
`ArrayBuffer`/typed-array objects in the engine core yet, so
nothing is transferable and nothing binary can be cloned.

### Worker limits

- No parallelism or isolation (see cooperative model
  above); no `SharedArrayBuffer`/`Atomics`, no
  `MessageChannel`/`MessagePort` (`ports` is always `[]`),
  no `BroadcastChannel`, no service/shared workers, no
  `Worker` `credentials` effect (accepted and ignored), no
  `messageerror` generation (clone failures throw
  synchronously at `postMessage`, as in browsers).
- Worker `fetch`/XHR/module loads use the page origin for
  CORS/mixed-content policy (workers are same-origin with
  the page here, except opaque `data:`/`blob:` workers,
  whose relative references resolve against the page base —
  a documented approximation).
- `importScripts` and classic worker scripts are not
  MIME-checked (module loads are); cross-origin
  `importScripts` goes through the same CORS checks as
  fetch and may be blocked where browsers allow it.
- Timers scheduled by a worker only run while the host
  pumps; a worker cannot keep the page alive on its own.

## Tests

- `src/jstest.fer`: `jst_proxy_reflect` (35 fixtures: all
  traps, Reflect, invariants, revocable), `jst_modules_*`
  (graph/bindings/live bindings/namespace shape, cycles +
  TDZ, re-exports/star ambiguity, JSON modules, bare
  specifier + import maps, dynamic import, top-level await,
  errored modules, string-named exports).
- `src/webhost.fer`: module scripts + import map + dynamic
  import + `nomodule` ordering, Blob worker round-trip with
  `importScripts` and structured clone (cycle/Map/Date),
  module worker, nested worker, init/handler error events,
  terminate/close, cross-origin/invalid-type rejection,
  `structuredClone` subset + `DataCloneError` cases, Proxy
  driving the DOM, blob URL fetch/revoke.
- Demo fixture + screenshot as above. The real-site corpus
  (`docs/CORPUS.md`) remains document-level only; this batch
  is gated by offline fixtures and does not claim full
  real-site app compatibility.
