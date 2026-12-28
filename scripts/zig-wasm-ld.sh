#!/bin/sh
# wasm-ld stand-in for `blood build --target wasm32-unknown-unknown --emit cdylib`.
# Uses $BLOOD_WASM_LD_BIN, wasm-ld on PATH, or `zig wasm-ld`.
# Safe for paths and arguments containing spaces.
set -eu

if [ -n "${BLOOD_WASM_LD_BIN:-}" ] && [ -x "${BLOOD_WASM_LD_BIN}" ]; then
  exec "${BLOOD_WASM_LD_BIN}" "$@"
fi

if command -v wasm-ld >/dev/null 2>&1; then
  exec wasm-ld "$@"
fi

ZIG_BIN=""
if [ -n "${ZIG:-}" ] && [ -x "${ZIG}" ]; then
  ZIG_BIN="${ZIG}"
elif command -v zig >/dev/null 2>&1; then
  ZIG_BIN="$(command -v zig)"
elif [ -x "${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig" ]; then
  ZIG_BIN="${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig"
fi

if [ -z "$ZIG_BIN" ]; then
  printf 'zig-wasm-ld: unable to locate wasm-ld or zig (set BLOOD_WASM_LD_BIN or ZIG)\n' >&2
  exit 1
fi

exec "$ZIG_BIN" wasm-ld "$@"
