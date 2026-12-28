#!/bin/sh
# One-command reproducible benchmark + 1-output-flip mutation-control parity gate.
# Usage: sh scripts/repro.sh [CAND_BIN] [BASE_BIN] [OUT_DIR]
set -eu

DEFAULT_BIN=./build/clot-next
if [ ! -x "$DEFAULT_BIN" ]; then
  DEFAULT_BIN=$(command -v clot 2>/dev/null || true)
fi

CAND_BIN=${1:-$DEFAULT_BIN}
BASE_BIN=${2:-$CAND_BIN}
OUT_DIR=${3:-build/repro}

if [ -z "$CAND_BIN" ] || [ ! -x "$CAND_BIN" ]; then
  printf 'repro: candidate binary not executable: %s\n' "${CAND_BIN:-<none>}" >&2
  exit 2
fi
if [ -z "$BASE_BIN" ] || [ ! -x "$BASE_BIN" ]; then
  printf 'repro: baseline binary not executable: %s\n' "${BASE_BIN:-<none>}" >&2
  exit 2
fi

case "$OUT_DIR" in
  ""|*".."*|*"\""*|*"\\"*|*"'"*)
    printf 'repro: unsafe OUT_DIR: %s\n' "$OUT_DIR" >&2
    exit 2
    ;;
esac

case "$CAND_BIN$BASE_BIN" in
  *"\""*|*"\\"*|*"'"*)
    printf 'repro: unsafe characters in binary path\n' >&2
    exit 2
    ;;
esac

TMP_WORK=$(mktemp -d "${TMPDIR:-/tmp}/clot-repro.XXXXXX")
cleanup() {
  rm -rf "$TMP_WORK"
}
trap cleanup EXIT INT TERM

mkdir -p "$OUT_DIR"

INPUTS_CSV="clot.json,package.blood,workspace.blood"
SUMS_FILE="$OUT_DIR/SHA256SUMS.inputs"
AB_JSON="$OUT_DIR/ab-receipt.json"
AB_TSV="$OUT_DIR/ab-receipt.tsv"
PARITY_REF="$OUT_DIR/parity-ref.txt"
MUTATE_JSON="$OUT_DIR/mutate-receipt.json"

for target in "$SUMS_FILE" "$AB_JSON" "$AB_TSV" "$PARITY_REF" "$MUTATE_JSON"; do
  if [ -L "$target" ]; then
    printf 'repro: refusing to overwrite symlink: %s\n' "$target" >&2
    exit 2
  fi
done

# 1. Freeze input SHA-256 checksums atomically via private temp dir
TMP_SUMS="$TMP_WORK/SHA256SUMS.inputs"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum clot.json package.blood workspace.blood > "$TMP_SUMS"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 clot.json package.blood workspace.blood > "$TMP_SUMS"
else
  printf 'repro: neither sha256sum nor shasum found\n' >&2
  exit 2
fi
mv "$TMP_SUMS" "$SUMS_FILE"

# 2. Alternating A/B benchmark with frozen input manifest and atomic JSON/TSV receipts
"$CAND_BIN" bench ab \
  --name "clot-check-strict" \
  --base-cmd "\"$BASE_BIN\" check . --strict" \
  --cand-cmd "\"$CAND_BIN\" check . --strict" \
  --runs "${REPRO_RUNS:-5}" \
  --warmup "${REPRO_WARMUP:-1}" \
  --inputs "$INPUTS_CSV" \
  --max-regression-pct "${REPRO_MAX_REG_PCT:-20}" \
  --max-rss-regression-pct "${REPRO_MAX_RSS_PCT:-20}" \
  --out-json "$AB_JSON" \
  --out-tsv "$AB_TSV"

# 3. Live 1-output-flip mutation-control parity gate proving a 1-byte flip is caught
TMP_PARITY="$TMP_WORK/parity-ref.txt"
TMP_MUTATE="$TMP_WORK/mutate-receipt.json"
cp "$SUMS_FILE" "$TMP_PARITY"
mv "$TMP_PARITY" "$PARITY_REF"
"$CAND_BIN" bench mutate \
  --cmd "cmp -s \"$PARITY_REF\" {expected}" \
  --expected "$PARITY_REF" \
  --mode byte \
  --json > "$TMP_MUTATE"
mv "$TMP_MUTATE" "$MUTATE_JSON"

printf 'repro: OK\n'
printf '  inputs: %s\n' "$SUMS_FILE"
printf '  ab-json: %s\n' "$AB_JSON"
printf '  ab-tsv: %s\n' "$AB_TSV"
printf '  mutate: %s\n' "$MUTATE_JSON"
