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

Run: 2026-12-16T12:47:39Z (UTC)

| Site | Result | Status | Challenge | Widget | Bytes | ALPN | ms | Title / error |
|---|---|---:|---|---|---:|---|---:|---|
| https://example.com/ | loads | 200 | - | - | 577 | http/1.1 | 1201 | Example Domain |
| https://en.wikipedia.org/wiki/Web_browser | loads | 200 | - | - | 421850 | http/1.1 | 1566 | Web browser - Wikipedia |
| https://news.ycombinator.com/ | loads | 200 | - | - | 32850 | http/1.1 | 1067 | Hacker News |
| https://developer.mozilla.org/ | loads | 200 | - | - | 122434 | http/1.1 | 3218 | MDN Web Docs |
| https://www.rust-lang.org/ | loads | 200 | - | - | 18595 | http/1.1 | 2849 | Rust Programming Language |
| https://github.com/ | loads | 200 | - | - | 537842 | http/1.1 | 1700 | GitHub �� Change is constant. GitHub keeps you ahead. �� GitHub �� GitHub |
| https://www.cloudflare.com/ | loads | 200 | - | - | 1374958 | http/1.1 | 4198 | Cloudflare: Build for the agent era |
| https://discord.com/ | error | 0 | - | - | 0 | - | 20236 | proxy connect: timed out |
| https://stackoverflow.com/ | error | 0 | - | - | 0 | http/1.1 | 22521 | timed out |
| https://www.google.com/ | loads | 200 | - | - | 95258 | http/1.1 | 2310 | Google |
