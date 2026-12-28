#!/usr/bin/env bash
# Clang stand-in for `blood build --target wasm32-unknown-unknown` using `zig cc`.
# Resolves ZIG from $ZIG, PATH, or the local ziglang venv fallback.
set -euo pipefail

resolve_zig() {
  if [ -n "${ZIG:-}" ] && [ -x "${ZIG}" ]; then
    printf '%s\n' "${ZIG}"
    return 0
  fi
  if command -v zig >/dev/null 2>&1; then
    command -v zig
    return 0
  fi
  local fallback="${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig"
  if [ -x "$fallback" ]; then
    printf '%s\n' "$fallback"
    return 0
  fi
  printf 'zig-cc-wasm: unable to locate zig binary (set ZIG or install zig)\n' >&2
  return 1
}

ZIG_BIN="$(resolve_zig)"

out=()
for a in "$@"; do
  case "$a" in
    --|-fuse-ld=*) ;;
    --target=wasm32-unknown-unknown) out+=("-target" "wasm32-freestanding") ;;
    --target=wasm32-wasip1|--target=wasm32-wasi) out+=("-target" "wasm32-wasi") ;;
    *) out+=("$a") ;;
  esac
done

exec "$ZIG_BIN" cc "${out[@]}"
