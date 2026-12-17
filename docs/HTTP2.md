# HTTP/2 client

Status: **implemented and gated** (2026-12-16, batch
`batch-h2`, on top of v0.6.0). HTTPS offers `h2,http/1.1`
in ALPN (`tls::connect_alpn`, tls 0.1.2); when the server
selects `h2` the request runs on the HTTP/2 client,
otherwise it falls back to HTTP/1.1 on the same
connection. Plain HTTP stays HTTP/1.1 (no cleartext h2c —
browsers do not use it). `FERBROWSER_NO_H2=1` or
`client.h2_enabled = 0` forces HTTP/1.1.

Code: `src/hpack.fer` (RFC 7541), `src/http2.fer`
(RFC 9113 frame layer + connection), pool/retry/header
integration in `src/net.fer`. The loader and the
fetch/XHR host need no changes: they already go through
`net_fetch`/`net_request`, so document, subresources and
page fetches all reuse pooled connections.

## What is implemented

- **HPACK** (`hpk_*`): static + dynamic tables with
  eviction, integer coding, Huffman encode/decode (full
  257-symbol table from RFC 7541 Appendix B, hex-encoded
  constants), indexed / incremental / without-indexing /
  never-indexed representations, dynamic table size
  updates in both directions. Cookie and Authorization
  are sent never-indexed and never enter the dynamic
  table. Decoder caps: dynamic table bounded by our
  advertised 4096, header list ≤ 64 KiB (sum of
  name+value+32), ≤ 256 fields, bounded integer
  continuations, EOS/padding rejection.
- **Frame layer** (`h2_*`): connection preface, SETTINGS
  exchange/ACK with validation (first frame must be
  SETTINGS; invalid INITIAL_WINDOW_SIZE / MAX_FRAME_SIZE
  / ENABLE_PUSH are connection errors), PING ACK,
  HEADERS + CONTINUATION assembly and splitting both
  ways, DATA with padding, trailers, 1xx interim
  responses consumed (103 included), RST_STREAM,
  GOAWAY, unknown frame types ignored, PUSH_PROMISE is a
  connection error (we advertise ENABLE_PUSH=0).
- **Flow control** both directions: we advertise a 1 MiB
  stream window and a 16 MiB connection window
  (WINDOW_UPDATE after the preface), replenished as DATA
  is consumed (batched; connection window flushed at the
  end of each exchange so pooled connections keep their
  window). Request DATA respects the peer's stream +
  connection windows and MAX_FRAME_SIZE, pumping inbound
  frames while waiting for window; the response may
  complete early (e.g. 413) and stops the upload.
- **Header validation**: exactly one `:status`,
  pseudo-headers first, no uppercase field names, no
  connection-specific fields (`connection`, `keep-alive`,
  `proxy-connection`, `transfer-encoding`, `upgrade`,
  `host`; `te` only `trailers`), Content-Length must
  match DATA received (HEAD/204/304 exempt). Malformed
  responses reset the stream; HPACK errors are
  COMPRESSION_ERROR connection errors. Every header
  block is HPACK-decoded even for other streams, so the
  dynamic table cannot desync.
- **Connection pooling**: 4 slots keyed by exact origin
  in `HttpClient`, 60 s idle timeout, oldest evicted
  when full. Ferra cannot store an `H2Conn` in a
  Vec/Option, so slots are plain-data `H2Slot` structs
  (HPACK tables, windows, stream counter, TLS state via
  `tls::split`/`join`) and the raw `TcpStream`s live in
  a channel. HPACK/flow-control state carries over, so a
  pooled connection resumes exactly.
- **Retry semantics** (one retry): GOAWAY with
  last-stream-id below ours and REFUSED_STREAM mean
  "not processed" and retry on a fresh connection for
  any method; a pooled connection that dies with no
  response bytes (stale idle close) retries only
  idempotent methods. A REFUSED retry opens a fresh
  connection even though the pooled one is still healthy
  (it stays pooled for later requests).

## Honest limits

- **Synchronous, one stream at a time per connection.**
  Multiplexing today means connection reuse across
  sequential requests, not parallel subresource streams.
  Parallel streams need the poll/event-loop readiness
  work noted in PLAN.md.
- **Server push declined** (ENABLE_PUSH=0, like modern
  browsers). **No prioritization**: no PRIORITY frames
  sent, received ones ignored, no RFC 9218 `priority`
  header.
- **103 Early Hints** are consumed and discarded; no
  preload from them.
- **No connection coalescing** across origins (pool key
  is the exact origin, no certificate-SAN sharing), no
  Alt-Svc, no HTTP/3.
- HTTP/1.1 connections are still one-per-request
  (`Connection: close`, truthfully); pooling is
  HTTP/2-only.
- First HEADERS may be sent before the peer's SETTINGS
  is read (legal, browser-like): the encoder table is
  the RFC default 4096 until SETTINGS lowers it, then a
  size update is emitted. Our encoder table is capped
  at 64 KiB even if the peer allows more.
- Per-read socket timeout only (30 s default, same as
  HTTP/1.1); no total-download deadline.
- Peer flow-control violations are not policed: our
  windows are large and replenished as DATA is consumed,
  and the body cap (32 MiB) still bounds memory.

## Gates (2026-12-16)

1. **Unit tests** (`ferra test`): HPACK RFC 7541
   Appendix C vectors — C.3/C.4 requests and C.5/C.6
   responses, with and without Huffman, dynamic-table
   evolution and eviction at capacity 256 — plus integer
   coding (C.1), Huffman round-trip/EOS/padding
   rejection, hostile-decoder rejection, frame/SETTINGS
   codecs, response-header validation, and HTTP/2
   request-header shaping in `net.fer`.
2. **Offline server gate** (`examples/http2-gate/run.sh`,
   local Python h2 server with manual frames): GET with
   PING + trailers, pooled reuse (same connection,
   stream ids 1→3→5→7), 200 KB POST echo under flow
   control, GOAWAY retry on a fresh connection,
   REFUSED_STREAM retry, 2 MiB response with window
   replenishment, HTTP/1.1 ALPN fallback — 18/18 checks.
3. **Live fetch**: example.com over h2 (200, 577 B);
   pooled reuse measured in one process:
   example.com 1685 ms → 131 ms, Wikipedia second article
   385 ms after a 2297 ms first load. `FERBROWSER_NO_H2=1`
   falls back to HTTP/1.1 (200, ALPN `http/1.1`).
4. **Corpus** (`scripts/corpus.sh`, `docs/CORPUS.md`,
   run 2026-12-16T14:45Z): **9 loads / 1 challenged /
   0 errors** (was 8 loads / 2 timeouts). ALPN `h2` on
   8 sites (example.com, Wikipedia, Hacker News,
   rust-lang.org, github.com, cloudflare.com,
   discord.com — previously a proxy timeout — and
   google.com); MDN and Stack Overflow selected
   `http/1.1` (fallback path; Stack Overflow served a
   Cloudflare challenge, 403). Document-level probe,
   one process per site, so pooling is not exercised
   there.
