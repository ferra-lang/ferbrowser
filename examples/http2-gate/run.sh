#!/bin/sh
# Offline HTTP/2 gate: local Python h2 server (manual
# frames, HPACK tables extracted from RFC 7541) + the
# FerBrowser client. Needs python3, openssl, curl (RFC
# text for the HPACK tables, cached in /tmp) and a ferra
# binary (arg 1, default: ferra on PATH).
# Scenarios: GET + PING + trailers, pooled reuse, 200 KB
# POST echo, GOAWAY retry, REFUSED_STREAM retry, 2 MiB
# response, HTTP/1.1 ALPN fallback. See docs/HTTP2.md.
set -eu
cd "$(dirname "$0")"
FERRA="${1:-ferra}"
WORK="$(mktemp -d)"
trap 'kill $SERVER_PID 2>/dev/null || true; rm -rf "$WORK"' EXIT
# HPACK tables (static + Huffman) from RFC 7541.
if [ ! -f /tmp/hpack_tables.json ]; then
  curl -s --max-time 30 -o "$WORK/rfc7541.txt" \
    https://www.rfc-editor.org/rfc/rfc7541.txt
  python3 - "$WORK/rfc7541.txt" <<'PYEOF'
import re, json, sys
txt = open(sys.argv[1]).read()
codes = {}
for m in re.finditer(r'\(\s*(\d+)\)\s+\|[01|]+\s+([0-9a-f]+)\s+\[\s*(\d+)\]', txt):
    codes[int(m.group(1))] = (int(m.group(2), 16), int(m.group(3)))
app = txt[txt.index('Appendix A.  Static Table'):txt.index('Appendix B.  Huffman')]
static = sorted({(int(m.group(1)), m.group(2).strip(), m.group(3).strip())
                 for m in re.finditer(r'\|\s*(\d+)\s*\|\s*([^|]*?)\s*\|\s*([^|]*?)\s*\|', app)})
json.dump({'codes': codes, 'static': static},
          open('/tmp/hpack_tables.json', 'w'))
PYEOF
fi
# Throwaway CA + localhost server cert (client ca_pem).
openssl req -x509 -newkey rsa:2048 -keyout "$WORK/ca-key.pem" \
  -out "$WORK/ca.pem" -days 2 -nodes \
  -subj "/CN=FerBrowser Test CA" 2>/dev/null
openssl req -newkey rsa:2048 -keyout "$WORK/server-key.pem" \
  -out "$WORK/server.csr" -nodes -subj "/CN=localhost" 2>/dev/null
printf "subjectAltName=IP:127.0.0.1,DNS:localhost\n" > "$WORK/ext.cnf"
openssl x509 -req -in "$WORK/server.csr" -CA "$WORK/ca.pem" \
  -CAkey "$WORK/ca-key.pem" -CAcreateserial \
  -out "$WORK/server.pem" -days 2 -extfile "$WORK/ext.cnf" 2>/dev/null
"$FERRA" build --manifest-path ferra.toml >/dev/null
H2GATE_CERT_DIR="$WORK" python3 server.py > "$WORK/server.log" 2>&1 &
SERVER_PID=$!
sleep 1
set +e
./target/http2-gate 18443 18444 "$WORK/ca.pem" | tee "$WORK/gate.out"
set -e
cat "$WORK/server.log"
if grep -q FAIL "$WORK/gate.out"; then
  echo "http2 gate: FAILED"
  exit 1
fi
echo "http2 gate: all ok"
