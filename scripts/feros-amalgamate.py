#!/usr/bin/env python3
"""Amalgamate the FerBrowser core + ecosystem TLS stack into
one freestanding file for the FerOS shell.

FerOS user programs are single-file (prelude + includes +
body); Ferra freestanding cannot link package libraries yet.
The core modules already use package-wide unique prefixed
names, so concatenation works with these transforms:

  - strip #[test] functions (they read host fixtures via
    std::fs) and the *_read_fixture helpers
  - rename core `Font` -> `WebFont` (toolkit owns `Font`)
  - rename loader `Page` -> `LoadedPage` (shell owns `Page`)
  - drop `pub ` (single file, no modules)
  - ecosystem crypto/tls/gzip single-file libs are included
    verbatim except: `crypto::`/`tls::`/`gzip::`/`dns::`
    prefixes dropped, colliding names renamed (MASK32 per
    package, gzip Inflater/inf_*/le32 -> gz_*; the FerOS
    toolkit vendors its own inflate), and crypto's
    `random_bytes` stripped (the shell provides it over
    SYS_GETRANDOM; the hosted one reads /dev/urandom)
  - hosted std calls are rewritten to shell shims the FerOS
    body provides: std::time::* -> feros_* clock functions,
    std::thread::sleep -> feros_sleep_ms, std::fs::* ->
    feros_fs_* over FerOS file syscalls, and
    std::net::TcpStream -> the shell's FerosTcpStream over
    kernel socket syscalls (tcp_connect for the hosted
    associated fn, read_up_to/write_all/write_all_str/
    set_*_timeout methods, same shapes as hosted)
  - dns::lookup_host/join_host_port resolve to shell
    functions of the same name (own DNS A query; IPv4 only)
  - the User-Agent platform token becomes FerOS (honest
    identity: the generated core only ever runs there)
  - the Mozilla CA root bundle (assets/ca-certificates.crt,
    via Debian ca-certificates, MPL-2.0) is embedded as
    feros_ca_bundle(): the FerOS image cannot carry it as a
    file — FerFS has 120 inodes and the Desktop edition plus
    runtime files (service logs, host keys, the first user)
    exhaust them, so /etc/ssl/certs/ca-certificates.crt as a
    file left setup unable to create /etc/hostname
    (measured 2026-12-16). The shell shim serves the
    embedded bundle for the CA paths when no file exists;
    an on-disk bundle still wins.

Usage: feros-amalgamate.py <ferbrowser-src-dir> <out.fer>
       <ferbrowser-commit> [ecosystem-dir]
Ecosystem dir defaults to the ferbrowser repo's parent and
must contain crypto/, tls/, gzip/ checkouts. Their commits
are recorded in the generated header when git can read them.
"""
import re, sys, os, subprocess

MODS = ("bytes entities dom tokenizer parser serialize css "
        "style fontdata fontnfc font layout png url hpack http2 net "
        "compat jpeg svg image paint loader js jsparse "
        "jsinterp jsbuiltins jsbuiltin2 jsbuiltin3 jsregexp "
        "jsproxy jsmodule jsclone jshost webhost webdom").split()
# Excluded: jstest (corpus gate), lib (mod list).
ECO = ["crypto", "tls", "gzip"]
STRIP_FNS = {"lay_read_fixture", "html_read_fixture",
             "sty_read_fixture"}
ECO_STRIP_FNS = {"crypto": {"random_bytes"}}
# Per-file word renames for names that collide across the
# amalgamation or with the FerOS toolkit/prelude/shell.
RENAMES = {
    "png": {"png_crc32": "fb_png_crc32",
            "png_adler32": "fb_png_adler32",
            "BitWriter": "PngBitWriter"},  # gzip has one  # toolkit has one
    "crypto": {"MASK32": "CRYPTO_MASK32"},
    "gzip": {"MASK32": "GZIP_MASK32", "Inflater": "GzInflater",
             "inf_bits": "gz_inf_bits", "inf_block": "gz_inf_block",
             "inf_build": "gz_inf_build",
             "inf_decode": "gz_inf_decode",
             "inf_run": "gz_inf_run", "le32": "gz_le32"},
}
# Hosted std surface -> FerOS shell shims (see header).
STD_REWRITES = [
    ("std::time::unix_now_millis", "feros_unix_now_millis"),
    ("std::time::unix_now", "feros_unix_now"),
    ("std::time::monotonic_nanos", "feros_monotonic_nanos"),
    ("std::thread::sleep", "feros_sleep_ms"),
    ("std::fs::read_bytes", "feros_fs_read_bytes"),
    ("std::fs::read_to_string", "feros_fs_read_to_string"),
    ("std::fs::create_dir_all", "feros_fs_create_dir_all"),
    ("std::fs::write", "feros_fs_write"),
    ("std::net::TcpStream::connect", "tcp_connect"),
    # console.* also lands in vm.console_buf, which the shell
    # drains to serial itself; freestanding has no println!.
    ('println!("{}", line);', 'let _console_line = &line;'),
    ("std::net::TcpStream", "FerosTcpStream"),
]
PREFIX_DROP = ["crypto::", "tls::", "gzip::", "dns::"]
# TlsStream::read/write shadow the raw-pointer read/write
# builtins the FerOS prelude uses (method resolution is by
# name), so they are renamed in the amalgamation.
METHOD_RENAMES = {
    "tls": [("pub fn read(&mut self", "fn tls_read(&mut self"),
            ("pub fn write(&mut self", "fn tls_write(&mut self"),
            ("self.write(", "self.tls_write("),
            # Handshake breadcrumbs (shell serial): the FerOS
            # gate needs to see where a handshake stops.
            ("    if hello.len() == 0 {",
             "    print_str(\"ferbrowser: tls hello \");"
             " print_num(hello.len() as usize); print_str(\" t=\"); print_num(ticks());"
             " print_str(\"\\r\\n\");"
             "\n    if hello.len() == 0 {"),
            ("    // 2. Read ServerHello.",
             "    print_str(\"ferbrowser: tls hello sent\\r\\n\");"
             "\n    // 2. Read ServerHello.")],
    "http2": [(".stream.write(", ".stream.tls_write("),
              (".stream.read(", ".stream.tls_read(")],
    # TcpStream (a shell struct) cannot be a Result payload
    # in Ferra codegen, so tcp_connect returns (fd, error)
    # and the one hosted match site is rewritten to match.
    # Hosted TcpStream closes on drop; the shell struct has
    # no Drop, and FerOS has 8 kernel sockets total, so the
    # shell wraps net_fetch_on_stream and closes the fd on
    # every exit path (leaked fds exhaust the table within
    # one page load, measured 2026-12-16).
    "net": [("ts.read(", "ts.tls_read("),
            # HTTP/2 pool channel: user structs are multi-slot
            # and cannot cross a channel, so the pool carries
            # the packed i64 handle instead of the struct.
            ("Sender<FerosTcpStream>", "H2PoolChan"),
            ("Receiver<FerosTcpStream>", "H2PoolChan"),
            ("let (h2_tx, h2_rx): (H2PoolChan,\n                         H2PoolChan) =\n        std::sync::mpsc::channel(8);",
             "let h2_tx = h2_pool_chan_new();\n    let h2_rx = h2_pool_chan_new();"),
            ("client.h2_pool_tx.send(tcp);",
             "client.h2_pool_tx.pool_send(tcp.packed);"),
            ("let stream = match client.h2_pool_rx.try_recv() {\n            Some(v) => v,",
             "let stream = match client.h2_pool_tx.pool_try_recv() {\n            Some(v) => FerosTcpStream { packed: v },"),
            ("        let conn = connect(&mut ts, &url.host.clone(), &ca);",
             "        print_str(\"ferbrowser: tls connect ca=\");"
             " print_num(ca.len() as usize); print_str(\" t=\"); print_num(ticks());"
             " print_str(\"\\r\\n\");"
             "\n        let conn = connect(&mut ts, &url.host.clone(), &ca);"),
            ("fn net_fetch_on_stream(",
             "fn net_fetch_on_stream_inner("),
            ("""    match tcp_connect(&addr) {
        Ok(stream) => {
            let mut stream = stream;""",
             """    let connected = tcp_connect(&addr);
    if connected.0 >= 0 {
        {
            let mut stream = FerosTcpStream {
                packed: (connected.0 as i64) | (30000i64 << 32) };"""),
            ("""        Err(e) => {
            if idx + 1 < addrs.len() {""",
             """    } else {
        {
            let e = connected.1.clone();
            if idx + 1 < addrs.len() {"""),
            ("""            resp.error = e;
            return net_clone_response(&resp);
        },
    }
}""",
             """            resp.error = e;
            return net_clone_response(&resp);
        }
    }
}""")],
}


def strip_fn(src, name):
    m = re.search(r'^(?:pub )?fn %s\b' % re.escape(name), src, re.M)
    if not m:
        return src
    i = src.index('{', m.start())
    depth, j, instr, esc = 0, i, False, False
    while j < len(src):
        c = src[j]
        if instr:
            if esc: esc = False
            elif c == '\\': esc = True
            elif c == '"': instr = False
        elif c == '"': instr = True
        elif c == '{': depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return src[:m.start()] + src[j+1:]
        j += 1
    raise SystemExit(f"unbalanced {name}")


def strip_tests(src):
    while True:
        m = re.search(r'^#\[test\]\n', src, re.M)
        if not m:
            return src
        fn = re.search(r'^(?:pub )?fn ([A-Za-z_][A-Za-z0-9_]*)',
                       src[m.end():], re.M)
        src = src[:m.start()] + src[m.end():]
        src = strip_fn(src, fn.group(1))


def transform(src, renames, method_renames=()):
    src = strip_tests(src)
    for fn in STRIP_FNS:
        src = strip_fn(src, fn)
    for old, new in STD_REWRITES:
        src = src.replace(old, new)
    for p in PREFIX_DROP:
        src = src.replace(p, "")
    src = re.sub(r'\bFont\b', 'WebFont', src)
    # TcpStream is a compiler-known hosted type; the shell
    # struct must not shadow it.
    src = re.sub(r'\bTcpStream\b', 'FerosTcpStream', src)
    src = re.sub(r'\bPage\b', 'LoadedPage', src)
    for old, new in renames.items():
        src = re.sub(r'\b%s\b' % re.escape(old), new, src)
    for old, new in method_renames:
        src = src.replace(old, new)
    src = re.sub(r'^pub ', '', src, flags=re.M)
    src = re.sub(r'^(\s+)pub fn ', r'\1fn ', src, flags=re.M)
    return src


def git_head(path):
    try:
        out = subprocess.run(
            ["git", "-C", path, "rev-parse", "--short", "HEAD"],
            capture_output=True, text=True, timeout=10)
        return out.stdout.strip() or "unknown"
    except Exception:
        return "unknown"


def ca_bundle_fn(src_dir):
    path = os.path.join(os.path.dirname(os.path.abspath(src_dir)),
                        "assets", "ca-certificates.crt")
    pem = open(path).read()
    assert pem.count("BEGIN CERTIFICATE") > 100, path
    lines = ["\n// ===== embedded Mozilla CA root bundle "
             "(assets/ca-certificates.crt) =====\n"
             "// Served by the shell shim for the CA paths "
             "when no\n// on-disk bundle exists (FerFS inode "
             "budget; see script header).\n"
             "fn feros_ca_bundle() -> String {\n"
             "    let mut s = String::from(\"\");\n"]
    # ~3 KiB escaped chunks: one push_str per chunk keeps
    # source lines and lexer work bounded.
    chunk = ""
    for line in pem.splitlines(keepends=True):
        esc = (line.replace("\\", "\\\\").replace('"', '\\"')
               .replace("\n", "\\n"))
        if len(chunk) + len(esc) > 3072:
            lines.append(f'    s.push_str("{chunk}");\n')
            chunk = ""
        chunk += esc
    if chunk:
        lines.append(f'    s.push_str("{chunk}");\n')
    lines.append("    return s;\n}\n")
    return "".join(lines)


def main(src_dir, out_path, commit, eco_dir):
    eco_commits = ", ".join(
        f"{p} {git_head(os.path.join(eco_dir, p))}" for p in ECO)
    parts = [f"""// core.fer — GENERATED by ferbrowser
// scripts/feros-amalgamate.py from ferra-lang/ferbrowser
// src/ at {commit} plus ecosystem {eco_commits}.
// Do not edit; regenerate there and copy.
// Modules: {' '.join(MODS)} + crypto/tls/gzip.
// Excluded: jstest corpus. Transforms: tests + fixture
// readers stripped, Font ->
// WebFont, loader Page -> LoadedPage, pub dropped,
// crypto::/tls::/gzip::/dns:: prefixes dropped, MASK32 and
// gzip inflate names renamed (toolkit collisions), crypto
// random_bytes stripped (shell provides it), hosted
// std::time/thread/fs/net calls rewritten to FerOS shell
// shims (feros_* + FerosTcpStream over kernel sockets), UA
// platform token FerOS, Mozilla CA bundle embedded as
// feros_ca_bundle(). See the script header for detail.
""", """
// Shell socket handle (impl in the FerOS body). Declared
// here, before net.fer, so the type checker knows its
// plain-data fields when net pools streams in a channel
// (Send is structural; an unknown name is not Send).
// HTTP/2 pool queue: freestanding has no mpsc channels
// (threads, FerOS F2), and the shell is single-threaded,
// so the pool is a plain Vec queue. Both HttpClient pool
// fields have this type; rewrites route send/recv through
// the tx field so they share one queue.
struct H2PoolChan {
    q: Vec<i64>,
}

impl H2PoolChan {
    fn pool_send(&mut self, v: i64) {
        self.q.push(v);
    }

    fn pool_try_recv(&mut self) -> Option<i64> {
        if self.q.len() == 0 {
            return None;
        }
        let v = self.q[0];
        let mut nq: Vec<i64> = Vec::new();
        let mut i = 1;
        while i < self.q.len() {
            nq.push(self.q[i]);
            i += 1;
        }
        self.q = nq;
        return Some(v);
    }
}

fn h2_pool_chan_new() -> H2PoolChan {
    let q: Vec<i64> = Vec::new();
    return H2PoolChan { q: q };
}

struct FerosTcpStream {
    // fd in low 32 bits, timeout_ms in high 32: one slot,
    // so streams can cross the HTTP/2 pool channel (only
    // single-slot values can be sent through a channel).
    packed: i64,
}
"""]
    for mod in MODS:
        src = open(os.path.join(src_dir, mod + ".fer")).read()
        src = transform(src, RENAMES.get(mod, {}),
                        METHOD_RENAMES.get(mod, ()))
        if mod == "net":
            src = src.replace("; Linux x86_64)", "; FerOS x86_64)")
            assert "FerOS x86_64" in src, "UA rewrite missed"
            assert "connected.0" in src, "connect rewrite missed"
        parts.append(f"\n// ===== ferbrowser src/{mod}.fer =====\n"
                     + src)
    for pkg in ECO:
        src = open(os.path.join(eco_dir, pkg, "src",
                                "lib.fer")).read()
        src = strip_tests(src)
        for fn in ECO_STRIP_FNS.get(pkg, set()):
            src = strip_fn(src, fn)
        src = transform(src, RENAMES.get(pkg, {}),
                        METHOD_RENAMES.get(pkg, ()))
        parts.append(f"\n// ===== ecosystem {pkg}/src/lib.fer "
                     f"=====\n" + src)
    parts.append(ca_bundle_fn(src_dir))
    open(out_path, "w").write("".join(parts))
    print(f"wrote {out_path}: "
          f"{sum(p.count(chr(10)) for p in parts)} lines")


if __name__ == "__main__":
    src_dir, out_path, commit = sys.argv[1], sys.argv[2], sys.argv[3]
    eco_dir = sys.argv[4] if len(sys.argv) > 4 else os.path.dirname(
        os.path.dirname(os.path.abspath(src_dir)))
    main(src_dir, out_path, commit, eco_dir)
