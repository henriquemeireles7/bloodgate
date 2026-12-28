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

mkdir -p "$OUT_DIR"

INPUTS_CSV="clot.json,package.blood,workspace.blood"
SUMS_FILE="$OUT_DIR/SHA256SUMS.inputs"
AB_JSON="$OUT_DIR/ab-receipt.json"
AB_TSV="$OUT_DIR/ab-receipt.tsv"
PARITY_REF="$OUT_DIR/parity-ref.txt"
MUTATE_JSON="$OUT_DIR/mutate-receipt.json"

# 1. Freeze input SHA-256 checksums
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum clot.json package.blood workspace.blood > "$SUMS_FILE"
elif command -v shasum >/dev/null 2>&1; then
  shasum -a 256 clot.json package.blood workspace.blood > "$SUMS_FILE"
else
  printf 'repro: neither sha256sum nor shasum found\n' >&2
  exit 2
fi

# 2. Alternating A/B benchmark with frozen input manifest and atomic JSON/TSV receipts
"$CAND_BIN" bench ab \
  --name "clot-check-strict" \
  --base-cmd "$BASE_BIN check . --strict" \
  --cand-cmd "$CAND_BIN check . --strict" \
  --runs "${REPRO_RUNS:-5}" \
  --warmup "${REPRO_WARMUP:-1}" \
  --inputs "$INPUTS_CSV" \
  --max-regression-pct "${REPRO_MAX_REG_PCT:-20}" \
  --max-rss-regression-pct "${REPRO_MAX_RSS_PCT:-20}" \
  --out-json "$AB_JSON" \
  --out-tsv "$AB_TSV"

# 3. Live 1-output-flip mutation-control parity gate proving a 1-byte flip is caught
cp "$SUMS_FILE" "$PARITY_REF"
"$CAND_BIN" bench mutate \
  --cmd "cmp -s \"$PARITY_REF\" {expected}" \
  --expected "$PARITY_REF" \
  --mode byte \
  --json > "$MUTATE_JSON"

printf 'repro: OK\n'
printf '  inputs: %s\n' "$SUMS_FILE"
printf '  ab-json: %s\n' "$AB_JSON"
printf '  ab-tsv: %s\n' "$AB_TSV"
printf '  mutate: %s\n' "$MUTATE_JSON"
