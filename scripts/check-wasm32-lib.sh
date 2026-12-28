#!/bin/sh
# Verifies zero-capability (`caps: []`) wasm32-unknown-unknown freestanding arena
# build compatibility for `clot.lib` (all 25 modules + transitive pure deps).
# Uses an isolated temporary workspace in mktemp -d with zero repo pollution.
set -eu

ROOT=${1:-.}
ROOT_ABS=$(cd "$ROOT" && pwd)

fail() {
  printf 'wasm32-lib FAIL: %s\n' "$1" >&2
  exit 1
}

# 1. Verify lib/package.blood exists and enforces caps: [] (zero host I/O, net, or process)
LIB_MANIFEST="$ROOT_ABS/lib/package.blood"
if [ ! -f "$LIB_MANIFEST" ]; then
  fail "missing manifest: $LIB_MANIFEST"
fi

caps_check=$(awk '
  {
    line = $0
    sub(/\/\/.*/, "", line)
    buf = buf " " line
  }
  END {
    if (buf !~ /caps[[:space:]]*:[[:space:]]*\[[[:space:]]*\]/) {
      print "missing_empty_caps"
      exit 0
    }
    rest = buf
    while (match(rest, /caps[[:space:]]*:/)) {
      after = substr(rest, RSTART + RLENGTH)
      if (after !~ /^[[:space:]]*\[[[:space:]]*\]/) {
        print "non_empty_caps"
        exit 0
      }
      rest = after
    }
    print "ok"
  }
' "$LIB_MANIFEST")

if [ "$caps_check" != "ok" ]; then
  fail "lib/package.blood must declare caps: [] only (got: $caps_check)"
fi

if ! command -v blood >/dev/null 2>&1; then
  fail "blood compiler not found on PATH"
fi

if [ ! -f "$ROOT_ABS/package.lock" ]; then
  fail "missing $ROOT_ABS/package.lock"
fi

# 2. Build an isolated temporary workspace with caps: [] consumer calling all clot.lib modules
TMP=$(mktemp -d "${TMPDIR:-/tmp}/clot-wasm32-lib.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/ws/probe/src" "$TMP/db" "$TMP/out"
cp -R "$ROOT_ABS/lib" "$TMP/ws/lib"

# Keep only zero-cap transitive locks (omit bsqlite, which belongs to clot-issue)
awk '
  /LockedDep[[:space:]]*\{/ { in_dep = 1; buf = $0 "\n"; skip = 0; next }
  in_dep {
    buf = buf $0 "\n"
    if ($0 ~ /name:[[:space:]]*"bsqlite"/) skip = 1
    if ($0 ~ /^[[:space:]]*\}[[:space:]]*$/) {
      if (!skip) printf "%s", buf
      in_dep = 0; buf = ""; skip = 0
    }
    next
  }
  { print }
' "$ROOT_ABS/package.lock" > "$TMP/ws/package.lock"

cat > "$TMP/ws/workspace.blood" <<'EOF'
Workspace {
    members: ["lib", "probe"]
    toolchain: "0.0.23"
}
EOF

cat > "$TMP/ws/probe/package.blood" <<'EOF'
Package {
    name: "wasm_probe"
    version: "0.1.0"
    caps: []
    deps: [
        Dep { name: "clot.lib", source: .Workspace }
    ]
}
EOF

cat > "$TMP/ws/probe/src/probe.blood" <<'EOF'
namespace wasm_probe

pub fn probe_all() -> i32 {
    provide { std.mem.Arena } {
        let score: i32 = 0
        if clot.lib.version().len() > 0u64 && clot.lib.otel_schema() == "freewill.otel.v1" { score += 1 }
        let scratch = clot.lib.FixedScratch.new()
        if scratch.push_ascii_lower("WASM32") && clot.lib.ascii_eq_ci_bytes(scratch.as_slice(), "wasm32") { score += 1 }
        if clot.lib.deterministic_trace_id("seed").len() == 32u64 { score += 1 }
        if !clot.lib.redact.has_secret("ordinary clean text") { score += 1 }
        let png: [u8; 8] = [0x89u8, 0x50u8, 0x4Eu8, 0x47u8, 0x0Du8, 0x0Au8, 0x1Au8, 0x0Au8]
        if clot.lib.filetype.detect(png) is .Some(_) { score += 1 }
        let part = clot.lib.mime.parse("Content-Type: text/plain\r\n\r\nhello")
        if clot.lib.mime.content_type(part) == "text/plain" { score += 1 }
        if clot.lib.sanitize.clean("<b>hi</b><script>x</script>") == "<b>hi</b>" { score += 1 }
        if clot.lib.schema.format_ok("email", "a@example.com") { score += 1 }
        if clot.lib.schema.validate_text("{\"type\":\"string\"}", "\"ok\"").is_empty() { score += 1 }
        if clot.lib.schema.pattern_matches("^[a-z]+$", "abc") == .Some(true) { score += 1 }
        if clot.lib.pathguard.is_safe_slug("hello-world") { score += 1 }
        if clot.lib.pathguard.normalize_rel_path("a/b/c.txt") is .Some(_) { score += 1 }
        if clot.lib.sqlguard.is_safe_readonly_sql("SELECT 1") { score += 1 }
        if clot.lib.netguard.is_safe_http_url("https://example.com/a") { score += 1 }
        if !clot.lib.textsec.has_unsafe_html_or_xss("plain text") { score += 1 }
        if clot.lib.authcrypto.hmac_sha256_hex("key", "msg").len() == 64u64 { score += 1 }
        if clot.lib.cron.parse_cron("*/5 * * * *") is .Some(_) { score += 1 }
        if clot.lib.datetime.format_rfc3339(0i64).len() > 0u64 { score += 1 }
        let psl = clot.lib.domain.Psl.new()
        if psl.registrable("sub.example.com") == "example.com" { score += 1 }
        let ex = clot.lib.html.html_to_markdown("<h1>Title</h1><p>Body</p>")
        if ex.markdown.len() > 0u64 { score += 1 }
        let pol = clot.lib.html.parse_robots_txt("User-agent: *\nDisallow: /priv", "bot")
        if clot.lib.html.robots_allows(pol, "/pub") { score += 1 }
        let vec_a = clot.lib.search.pack_f32_le([1.0, 0.0])
        if clot.lib.search.validate_f32_le(vec_a, 2u64) { score += 1 }
        let rows = clot.lib.structured.parse_csv("a,b\n1,2\n")
        if rows.len() == 2u64 { score += 1 }
        let tb = clot.lib.ratelimit.TokenBucket.new(10.0, 1.0, 0u64)
        if tb.allow(0u64, 1.0) { score += 1 }
        if clot.lib.jobq.transition(clot.lib.jobq.JobState.Queued, clot.lib.jobq.Event.Start) is .Some(_) { score += 1 }
        if clot.lib.acp.frame(clot.lib.acp.Framing.Lines, "{}").len() > 0u64 { score += 1 }
        let acp_c = clot.lib.acp.Client.new()
        let _ev = acp_c.receive("{\"jsonrpc\":\"2.0\",\"method\":\"ping\"}")
        if clot.lib.qr.encode("hello") is .Some(_) { score += 1 }
        if clot.lib.smtp.dot_stuff(".line").len() > 0u64 { score += 1 }
        if clot.lib.charset.canonical("UTF-8") == "utf-8" { score += 1 }
        if clot.lib.markdown_tpl.render_markdown_safe("# hi").len() > 0u64 { score += 1 }
        if clot.lib.xlsx.parse_ref("B2") is .Some(_) { score += 1 }
        let junk: [u8] = "not a zip"
        let _ = clot.lib.xlsx.open(junk) catch { _ => return score }
        score
    }
}
EOF

cat > "$TMP/ws/probe/src/main.blood" <<'EOF'
namespace wasm_probe

pub fn main() -> u8 {
    if probe_all() == 31 { 0u8 } else { 1u8 }
}
EOF

# 3. Emit wasm32-unknown-unknown LLVM IR and verify freestanding arena symbols & zero host calls
IR_DIR="$TMP/out/ir"
(
  cd "$TMP/ws"
  BLOOD_DB="$TMP/db" blood build probe/src/main.blood \
    --target wasm32-unknown-unknown --emit ir -o "$IR_DIR"
)

if [ ! -d "$IR_DIR" ]; then
  fail "expected LLVM IR shard directory at $IR_DIR"
fi

SHARD_COUNT=$(find "$IR_DIR" -maxdepth 1 -type f -name '*.ll' | wc -l | tr -d ' ')
if [ "$SHARD_COUNT" -eq 0 ]; then
  fail "no .ll IR shards emitted"
fi

BAD_TRIPLE=$(grep -h -m 1 '^target triple =' "$IR_DIR"/*.ll | grep -v 'target triple = "wasm32-unknown-unknown"' || true)
if [ -n "$BAD_TRIPLE" ]; then
  fail "unexpected LLVM target triple in IR: $BAD_TRIPLE"
fi

TRIPLE_COUNT=$(grep -l '^target triple = "wasm32-unknown-unknown"$' "$IR_DIR"/*.ll | wc -l | tr -d ' ')
if [ "$TRIPLE_COUNT" -ne "$SHARD_COUNT" ]; then
  fail "only $TRIPLE_COUNT/$SHARD_COUNT IR shards declared target triple = wasm32-unknown-unknown"
fi

for sym in __blood_arena_base __blood_arena_wm __blood_arena_cap __blood_arena_restore; do
  if ! grep -q "$sym" "$IR_DIR"/*.ll; then
    fail "missing Blood freestanding wasm32 arena symbol in IR: $sym"
  fi
done

FORBIDDEN_IR=$(grep -E 'declare[[:space:]].*@(socket|connect|getaddrinfo|dlopen|execve|popen)\(' "$IR_DIR"/*.ll || true)
if [ -n "$FORBIDDEN_IR" ]; then
  fail "forbidden host/network symbol declared in wasm32 IR: $FORBIDDEN_IR"
fi

printf 'wasm32-lib IR: OK (%s shards, triple=wasm32-unknown-unknown, arena runtime present, 0 forbidden host symbols)\n' "$SHARD_COUNT"

# 4. If zig or wasm-ld is available, link a real .wasm cdylib binary and inspect header + imports
HAS_LINKER=0
if [ -n "${BLOOD_WASM_LD_BIN:-}" ] && [ -x "${BLOOD_WASM_LD_BIN}" ]; then
  HAS_LINKER=1
elif command -v wasm-ld >/dev/null 2>&1; then
  HAS_LINKER=1
elif [ -n "${ZIG:-}" ] && [ -x "${ZIG}" ]; then
  HAS_LINKER=1
elif command -v zig >/dev/null 2>&1; then
  HAS_LINKER=1
elif [ -x "${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig" ]; then
  HAS_LINKER=1
fi

if [ "$HAS_LINKER" -eq 0 ]; then
  printf 'wasm32-lib cdylib: SKIP (zig / wasm-ld not installed)\n'
  exit 0
fi

# Add an exported entry symbol in the temp probe so wasm-ld links all 25 clot.lib modules live
cat > "$TMP/ws/probe/package.blood" <<'EOF'
Package {
    name: "wasm_probe"
    version: "0.1.0"
    caps: []
    ffi: Ffi { symbols: ["clot_lib_wasm_probe"] }
    deps: [
        Dep { name: "clot.lib", source: .Workspace }
    ]
}
EOF

cat > "$TMP/ws/probe/src/export.blood" <<'EOF'
namespace wasm_probe

@export("clot_lib_wasm_probe")
pub fn clot_lib_wasm_probe() -> i32 {
    probe_all()
}
EOF

WASM_OUT="$TMP/out/clot-lib-probe.wasm"
(
  cd "$TMP/ws"
  BLOOD_DB="$TMP/db" \
    BLOOD_CC="$ROOT_ABS/scripts/zig-cc-wasm.sh" \
    BLOOD_WASM_LD="$ROOT_ABS/scripts/zig-wasm-ld.sh" \
    blood build wasm_probe --target wasm32-unknown-unknown --emit cdylib --opt z -o "$WASM_OUT"
)

if [ ! -f "$WASM_OUT" ]; then
  fail "expected .wasm binary at $WASM_OUT"
fi

WASM_MAGIC=$(od -An -tx1 -N 8 "$WASM_OUT" | tr -s ' \n' ' ' | sed 's/^ //;s/ $//')
if [ "$WASM_MAGIC" != "00 61 73 6d 01 00 00 00" ]; then
  fail "invalid WebAssembly magic/version header: '$WASM_MAGIC'"
fi

WASM_BYTES=$(wc -c < "$WASM_OUT" | tr -d ' ')

# Inspect WebAssembly binary sections for zero unexpected host imports and presence of our export
if command -v python3 >/dev/null 2>&1; then
  python3 - "$WASM_OUT" <<'PY'
import sys

data = open(sys.argv[1], "rb").read()
assert data[:8] == b"\x00asm\x01\x00\x00\x00", "bad wasm header"

def read_leb(buf, pos):
    val, shift = 0, 0
    while True:
        b = buf[pos]
        pos += 1
        val |= (b & 0x7F) << shift
        if (b & 0x80) == 0:
            return val, pos
        shift += 7

pos = 8
imports = []
exports = []
while pos < len(data):
    sec_id = data[pos]
    pos += 1
    sec_len, pos = read_leb(data, pos)
    sec = data[pos : pos + sec_len]
    pos += sec_len
    if sec_id == 2:
        count, j = read_leb(sec, 0)
        for _ in range(count):
            ml, j = read_leb(sec, j)
            mod = sec[j : j + ml].decode("utf-8", "replace")
            j += ml
            nl, j = read_leb(sec, j)
            name = sec[j : j + nl].decode("utf-8", "replace")
            j += nl
            kind = sec[j]
            j += 1
            if kind == 0:
                _, j = read_leb(sec, j)
            elif kind == 1:
                j += 1
                fl, j = read_leb(sec, j)
                _, j = read_leb(sec, j)
                if fl:
                    _, j = read_leb(sec, j)
            elif kind == 2:
                fl, j = read_leb(sec, j)
                _, j = read_leb(sec, j)
                if fl:
                    _, j = read_leb(sec, j)
            elif kind == 3:
                j += 2
            imports.append(f"{mod}.{name}")
    elif sec_id == 7:
        count, j = read_leb(sec, 0)
        for _ in range(count):
            nl, j = read_leb(sec, j)
            name = sec[j : j + nl].decode("utf-8", "replace")
            j += nl
            kind = sec[j]
            j += 1
            _, j = read_leb(sec, j)
            exports.append(name)

if imports:
    sys.stderr.write(f"wasm32-lib FAIL: unexpected host imports in .wasm: {imports}\n")
    sys.exit(1)
if "clot_lib_wasm_probe" not in exports:
    sys.stderr.write(f"wasm32-lib FAIL: missing exported probe in .wasm (exports={exports})\n")
    sys.exit(1)
PY
fi

# Opportunistically execute the .wasm module live with empty host imports ({}) when bun or node is available
LIVE_NOTE="0 host imports"
if command -v bun >/dev/null 2>&1; then
  SCORE=$(bun -e "const b = await Bun.file(process.argv[1]).arrayBuffer(); const { instance } = await WebAssembly.instantiate(b, {}); if (instance.exports.__wasm_call_ctors) instance.exports.__wasm_call_ctors(); console.log(instance.exports.clot_lib_wasm_probe());" "$WASM_OUT")
  if [ "$SCORE" != "31" ]; then
    fail "live wasm32 execution returned unexpected score '$SCORE' (expected 31)"
  fi
  LIVE_NOTE="0 host imports, live VM score=${SCORE}/31"
elif command -v node >/dev/null 2>&1; then
  SCORE=$(node -e "const fs = require('fs'); const b = fs.readFileSync(process.argv[1]); WebAssembly.instantiate(b, {}).then(({instance}) => { if (instance.exports.__wasm_call_ctors) instance.exports.__wasm_call_ctors(); console.log(instance.exports.clot_lib_wasm_probe()); });" "$WASM_OUT")
  if [ "$SCORE" != "31" ]; then
    fail "live wasm32 execution returned unexpected score '$SCORE' (expected 31)"
  fi
  LIVE_NOTE="0 host imports, live VM score=${SCORE}/31"
fi

printf 'wasm32-lib cdylib: OK (%s bytes, magic=%s, %s)\n' "$WASM_BYTES" "$WASM_MAGIC" "$LIVE_NOTE"
