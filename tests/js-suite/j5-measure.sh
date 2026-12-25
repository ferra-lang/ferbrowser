#!/bin/sh
# J5: fallback counts by kind for the 6 regression files. usage: j5-measure.sh <outdir>
R="$(cd "$(dirname "$0")/../.." && pwd)"; J="$R/tests/js-bench/runner/target/jsrun.exe"; Q="C:/Users/Nitro V 15/Desktop/Source/browser-refs/quickjs/tests"
mkdir -p "$1"
"$J" dis "$R/tests/fixtures/js/main-6KP9QECX.js" --module --summary > "$1/j5-main.txt" 2>&1
"$J" dis "$R/tests/fixtures/js/yt-webcomponents-sd.js" --summary > "$1/j5-yt.txt" 2>&1
"$J" dis "$Q/test_closure.js" --summary > "$1/j5-test_closure.txt" 2>&1
"$J" dis "$R/tests/js-suite/test_loop.patched.js" --summary > "$1/j5-test_loop.txt" 2>&1
"$J" dis "$R/tests/js-suite/test_language.patched.js" --summary > "$1/j5-test_language.patched.txt" 2>&1
"$J" dis "$Q/test_builtin.js" --summary > "$1/j5-test_builtin.txt" 2>&1
for f in "$1"/j5-main.txt "$1"/j5-yt.txt "$1"/j5-test_*.txt; do echo "== $(basename $f)"; head -30 "$f" | cut -c1-120; done
