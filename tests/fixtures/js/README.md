# JS fixtures (Dot J, J0)

Real-site bundles, downloaded 2026-12-24 with a desktop Chrome User-Agent. Third-party code, kept only as
measurement input for the JS engine (not redistributed as FerBrowser code). Do not edit.

| File | Bytes | Source |
|---|---|---|
| `main-6KP9QECX.js` | 526040 | https://res.ivivu.com/hotelclient/main-6KP9QECX.js (Angular bundle of https://www.ivivu.com/) |
| `yt-webcomponents-sd.js` | 78940 | https://www.youtube.com/s/desktop/10f48ce7/jsbin/webcomponents-sd.vflset/webcomponents-sd.js (external script of https://www.youtube.com/) |

`yt-base.js` (the 3 MB player, `/s/player/e03ac44d/player_es6_tcl.vflset/vi_VN/base.js`) is not stored: the home
page does not execute it at load, and it is too large to keep in git. youtube's other scripts are inline in
the HTML (917 KB) and are measured through the real page `load` instead.
