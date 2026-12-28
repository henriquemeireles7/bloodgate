#!/bin/sh
# Layer 1 wall for `clot` (bloodgate):
# Enforces zero GitHub Actions, zero .Net across the workspace, zero .Process in
# core/scan/lib, zero capabilities in clot.lib, and zero upward dependencies on
# higher Blood stack layers (bloodkit, bloodspine, getzeny, bloodbot, freewill, apps).
set -eu

ROOT=${1:-.}
FAIL=0

fail() {
  printf 'layer-wall FAIL: %s\n' "$1" >&2
  FAIL=$((FAIL + 1))
}

# 1. Zero .github/workflows/ directory (or file/symlink)
if [ -e "$ROOT/.github/workflows" ] || [ -L "$ROOT/.github/workflows" ]; then
  fail ".github/workflows/ is forbidden in Layer 1 (clot uses local clot ci only)"
fi

# Required Layer 1 manifests that must exist
REQUIRED_MANIFESTS="
package.blood
workspace.blood
core/package.blood
scan/package.blood
issue/package.blood
lib/package.blood
benchmarks/lib/package.blood
"

for rel in $REQUIRED_MANIFESTS; do
  if [ ! -f "$ROOT/$rel" ]; then
    fail "missing required manifest: $rel"
  fi
done

# Collect all package.blood and workspace.blood manifests under $ROOT (excluding build/cache dirs)
MANIFESTS=$(
  find "$ROOT" \
    \( -name .git -o -name .blood -o -name .cache -o -name build -o -name node_modules -o -name dist -o -name target \) -prune \
    -o \( -type f \( -name 'package.blood' -o -name 'workspace.blood' \) -print \) | sort
)

# Helper: print matching line numbers/content after stripping // comments
check_no_token() {
  file=$1
  regex=$2
  label=$3
  hits=$(awk -v re="$regex" '
    {
      line = $0
      sub(/\/\/.*/, "", line)
      if (line ~ re) {
        printf "%d:%s\n", NR, $0
      }
    }
  ' "$file")
  if [ -n "$hits" ]; then
    fail "$label in $file: $hits"
  fi
}

# 2. Zero .Net capability across all manifests (including all 7 required manifests)
for f in $MANIFESTS; do
  check_no_token "$f" '[.]Net([^A-Za-z0-9_]|$)' "forbidden .Net capability"
done

# 3. Zero .Process capability in core, scan, and lib
for rel in core/package.blood scan/package.blood lib/package.blood; do
  if [ -f "$ROOT/$rel" ]; then
    check_no_token "$ROOT/$rel" '[.]Process([^A-Za-z0-9_]|$)' "forbidden .Process capability"
  fi
done

# 4. lib/package.blood (clot.lib) MUST remain zero-capability (no caps: with any cap, or caps: [] only)
if [ -f "$ROOT/lib/package.blood" ]; then
  lib_bad=$(awk '
    {
      line = $0
      sub(/\/\/.*/, "", line)
      buf = buf " " line
    }
    END {
      rest = buf
      while (match(rest, /caps[[:space:]]*:/)) {
        after = substr(rest, RSTART + RLENGTH)
        if (after !~ /^[[:space:]]*\[[[:space:]]*\]/) {
          # Trim snippet for readable error output
          gsub(/^[[:space:]]+/, "", after)
          print substr(after, 1, 80)
          exit 0
        }
        rest = after
      }
    }
  ' "$ROOT/lib/package.blood")
  if [ -n "$lib_bad" ]; then
    fail "lib/package.blood (clot.lib) must remain zero-capability (caps: [] or omitted), found: caps: $lib_bad"
  fi
fi

# 5. Zero dependencies on upward repos/packages across all package.blood / workspace.blood files
UPWARD_RE='(^|[^a-z0-9_])(bloodkit|bloodspine|getzeny|bloodbot|freewill|decisions|eddy|stucky|yaptocash|scaly)([^a-z0-9_]|$)'
for f in $MANIFESTS; do
  hits=$(awk -v re="$UPWARD_RE" '
    {
      line = $0
      sub(/\/\/.*/, "", line)
      if (tolower(line) ~ re) {
        printf "%d:%s\n", NR, $0
      }
    }
  ' "$f")
  if [ -n "$hits" ]; then
    fail "forbidden upward dependency in $f: $hits"
  fi
done

if [ "$FAIL" -ne 0 ]; then
  printf 'layer-wall: FAILED (%d violation(s))\n' "$FAIL" >&2
  exit 1
fi

count=$(printf '%s\n' "$MANIFESTS" | sed '/^$/d' | wc -l | tr -d ' ')
printf 'layer-wall: OK (%s manifests checked, 0 violations)\n' "$count"
