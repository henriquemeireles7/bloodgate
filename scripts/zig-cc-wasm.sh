#!/bin/sh
# Clang stand-in for `blood build --target wasm32-unknown-unknown` using `zig cc`.
# Resolves ZIG from $ZIG, PATH, or the local ziglang venv fallback.
# Strictly POSIX sh (dash-compatible) and safe for arguments/paths containing spaces.
set -eu

ZIG_BIN=""
if [ -n "${ZIG:-}" ] && [ -x "${ZIG}" ]; then
  ZIG_BIN="${ZIG}"
elif command -v zig >/dev/null 2>&1; then
  ZIG_BIN="$(command -v zig)"
elif [ -x "${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig" ]; then
  ZIG_BIN="${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig"
fi

if [ -z "$ZIG_BIN" ]; then
  printf 'zig-cc-wasm: unable to locate zig binary (set ZIG or install zig)\n' >&2
  exit 1
fi

n=$#
while [ "$n" -gt 0 ]; do
  a=$1
  shift
  n=$((n - 1))
  case "$a" in
    --|-fuse-ld=*) ;;
    --target=wasm32-unknown-unknown) set -- "$@" "-target" "wasm32-freestanding" ;;
    --target=wasm32-wasip1|--target=wasm32-wasi) set -- "$@" "-target" "wasm32-wasi" ;;
    *) set -- "$@" "$a" ;;
  esac
done

exec "$ZIG_BIN" cc "$@"
