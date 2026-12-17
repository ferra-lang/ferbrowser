# FerBrowser real-site corpus

Document-level probe (scripts/corpus.sh, one process per
site): the document is fetched with the honest
FerBrowser identity; subresources and page JavaScript are
not exercised, so **loads** means the document itself was
served to FerBrowser, not that the full app works.
**challenged** = an interstitial verification page was
served (shown to the user to solve; never auto-solved).
**blocked** = refused without a solvable challenge.
**error** = transport/TLS failure. Results depend on the
network egress (IP reputation) of the machine running it.

Run: 2026-12-17T06:38:55Z (UTC)

| Site | Result | Status | Challenge | Widget | Bytes | ALPN | ms | Title / error |
|---|---|---:|---|---|---:|---|---:|---|
| https://example.com/ | loads | 200 | - | - | 577 | h2 | 970 | Example Domain |
| https://en.wikipedia.org/wiki/Web_browser | loads | 200 | - | - | 421857 | h2 | 1477 | Web browser - Wikipedia |
| https://news.ycombinator.com/ | loads | 200 | - | - | 32429 | h2 | 1305 | Hacker News |
| https://developer.mozilla.org/ | loads | 200 | - | - | 117756 | http/1.1 | 3318 | MDN Web Docs |
| https://www.rust-lang.org/ | loads | 200 | - | - | 18595 | h2 | 1760 | Rust Programming Language |
| https://github.com/ | loads | 200 | - | - | 538097 | h2 | 1710 | GitHub · Change is constant. GitHub keeps you ahead. · GitHub · GitHub |
| https://www.cloudflare.com/ | loads | 200 | - | - | 1374958 | h2 | 2208 | Cloudflare: Build for the agent era |
| https://discord.com/ | loads | 200 | - | - | 164160 | h2 | 1191 | Discord - Group Chat That’s All Fun & Games |
| https://stackoverflow.com/ | challenged | 403 | cloudflare | - | 5634 | http/1.1 | 2117 | Just a moment... |
| https://www.google.com/ | loads | 200 | - | - | 94836 | h2 | 1324 | Google |
