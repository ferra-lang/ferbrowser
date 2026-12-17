#!/bin/sh
# Build the FerBrowser Windows shell (cross-compile to
# a Windows PE32+ .exe). Set FERRA to the compiler
# path if `ferra` is not on PATH.
set -e
cd "$(dirname "$0")"
FERRA="${FERRA:-ferra}"
"$FERRA" check
"$FERRA" build --target windows-x86_64
echo "built target/ferbrowser.exe"
