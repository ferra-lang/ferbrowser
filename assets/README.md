# assets

`ca-certificates.crt` — Mozilla CA root bundle (121 roots)
via Debian `ca-certificates`, MPL-2.0. Embedded into the
FerOS shell binary by `scripts/feros-amalgamate.py`
(`feros_ca_bundle()`), because FerFS has 120 inodes and the
FerOS Desktop edition plus runtime files exhaust them:
shipping the bundle as `/etc/ssl/certs/ca-certificates.crt`
in the image left first-time setup unable to create
`/etc/hostname` (measured 2026-12-16). On Linux the core
reads the system bundle as usual; on FerOS an on-disk
bundle, if installed, overrides the embedded one.

Refresh: copy a current Debian/Ubuntu
`/etc/ssl/certs/ca-certificates.crt` over this file and
regenerate the FerOS amalgamation.
