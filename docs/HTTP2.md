# HTTP/2 — design (Stage 7, not yet implemented)

Status: **design only.** FerBrowser offers exactly `http/1.1`
in ALPN today and records the selected protocol on every
response. Offering `h2` before the client below exists would
be a false capability claim, so ALPN stays `http/1.1` until
the whole stack lands and is gated. HTTP/1.1 remains fully
supported by the open web; HTTP/2 is a performance and
fingerprint-completeness item, not a correctness blocker for
loading pages.

## Why it did not fit the Stage 7 basics scope

HTTP/2 is not a header tweak; it replaces the transport:

1. **Connection pooling first.** HTTP/2 multiplexes many
   streams over one connection, but FerBrowser currently
   opens one connection per request (`Connection: close`,
   truthfully). A pool keyed by origin (with TLS session
   reuse) is a prerequisite, and it is also the fix for the
   measured per-handshake allocation churn. Pooling changes
   the client's ownership model: `net_fetch_once` currently
   consumes a stream per request; a pooled connection must
   outlive requests inside `HttpClient`, with idle timeout,
   GOAWAY handling, and retry rules for idempotent requests
   on a dead pooled connection.
2. **Frame layer.** 9-byte frame headers, SETTINGS exchange
   and acknowledgement, PING, WINDOW_UPDATE flow control at
   both connection and stream level, RST_STREAM, GOAWAY,
   CONTINUATION, and strict error handling (a malformed frame
   is a connection error, not a page error). The TLS package
   exposes a byte stream (`read`/`write`), which is enough,
   but reads must be buffered exactly: frames split across
   TLS records are normal.
3. **HPACK.** Header compression with static + dynamic tables,
   Huffman coding (the full 257-symbol table), integer
   encoding, and the security caps (dynamic table size,
   header list size) that keep a hostile server from
   exhausting the FerOS heap cap. This is a self-contained
   codec, testable against RFC 7541 examples offline.
4. **Stream multiplexing vs the synchronous client.** The
   loader fetches CSS/images sequentially and fetch/XHR is
   synchronous under an async surface. A minimal HTTP/2
   client can stay synchronous per request (one stream at a
   time per connection, reading frames until END_STREAM,
   handling interleaved PING/SETTINGS/WINDOW_UPDATE), which
   gets protocol correctness without an event loop. Real
   multiplexing (parallel subresources) needs the poll-style
   readiness work already noted in PLAN.md.
5. **Semantics mapping.** Pseudo-headers (`:method`, `:path`,
   `:scheme`, `:authority`), no `Connection`/`Keep-Alive`/
   `Transfer-Encoding` headers, trailers, 103 Early Hints,
   server push (decline via SETTINGS_ENABLE_PUSH=0, the
   modern-browser behaviour), and priority signals
   (RFC 9218 `priority` header only; the old dependency tree
   is deprecated).
6. **ALPN and fallback.** Offer `h2, http/1.1`; if the server
   selects `h2`, speak HTTP/2; `http/1.1` or no ALPN falls
   back to the current client. Cleartext `h2c` upgrade is
   out of scope (browsers do not use it). The tls package
   must accept `h2` as a selected protocol instead of
   failing the handshake.

## Gated implementation order

1. Connection pool for HTTP/1.1 keep-alive (origin key,
   idle/GOAWAY-equivalent handling, idempotent retry) —
   measured against the Wikipedia load memory/time.
2. HPACK codec as its own module with RFC 7541 test vectors.
3. Frame layer + synchronous single-stream HTTP/2 request
   path behind ALPN, offline saved-frame fixtures first,
   then live gates (example.com, Wikipedia, a Cloudflare-
   fronted site) with ALPN recorded in the corpus table.
4. Flow-control tuning and parallel subresource streams
   only after an event-loop/poll readiness primitive exists.

Each step keeps the honest-claims rule: the corpus records
the negotiated ALPN per site, and `h2` is only offered once
step 3 passes its gate.
