#!/bin/sh
# Stage 7 real-site corpus: one process per site (memory
# isolation), honest FerBrowser identity, document-level
# probe. Writes a Markdown table to docs/CORPUS.md.
# Usage: scripts/corpus.sh [ferra-binary]
set -eu
cd "$(dirname "$0")/.."
FERRA="${1:-ferra}"
"$FERRA" build --manifest-path examples/corpus/ferra.toml >/dev/null
BIN=examples/corpus/target/corpus
SITES="
https://example.com/
https://en.wikipedia.org/wiki/Web_browser
https://news.ycombinator.com/
https://developer.mozilla.org/
https://www.rust-lang.org/
https://github.com/
https://www.cloudflare.com/
https://discord.com/
https://stackoverflow.com/
https://www.google.com/
"
OUT=docs/CORPUS.md
{
  echo "# FerBrowser real-site corpus"
  echo
  echo "Document-level probe (scripts/corpus.sh, one process per"
  echo "site): the document is fetched with the honest"
  echo "FerBrowser identity; subresources and page JavaScript are"
  echo "not exercised, so **loads** means the document itself was"
  echo "served to FerBrowser, not that the full app works."
  echo "**challenged** = an interstitial verification page was"
  echo "served (shown to the user to solve; never auto-solved)."
  echo "**blocked** = refused without a solvable challenge."
  echo "**error** = transport/TLS failure. Results depend on the"
  echo "network egress (IP reputation) of the machine running it."
  echo
  echo "Run: $(date -u +%Y-%m-%dT%H:%M:%SZ) (UTC)"
  echo
  echo "| Site | Result | Status | Challenge | Widget | Bytes | ALPN | ms | Title / error |"
  echo "|---|---|---:|---|---|---:|---|---:|---|"
  for url in $SITES; do
    row=$(timeout 120 "$BIN" "$url" 2>/dev/null || printf '%s\terror\t0\t-\t-\t0\t-\t0\t\t\tprobe timeout/crash' "$url")
    echo "$row" | awk -F'\t' '{
      note = ($11 != "" ? $11 : $10);
      gsub(/\|/, "\\|", note);
      gsub(/[ \t]+/, " ", note);
      sub(/^ /, "", note); sub(/ $/, "", note);
      printf "| %s | %s | %s | %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5, $6, $7, $8, note
    }'
  done
} > "$OUT"
cat "$OUT"
