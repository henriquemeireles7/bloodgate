#!/bin/sh
# Clang stand-in for `blood build --target aarch64-unknown-linux-gnu` using `zig cc`.
# Resolves zig from $ZIG, PATH, ~/.local/share/zig/zig, or the local ziglang venv.
# Targets glibc 2.28 floor and strips GNU-ld-only flags unsupported by zig's ELF linker.
set -eu

ZIG_BIN=""
if [ -n "${ZIG:-}" ] && [ -x "${ZIG}" ]; then
  ZIG_BIN="${ZIG}"
elif command -v zig >/dev/null 2>&1; then
  ZIG_BIN="$(command -v zig)"
elif [ -x "${HOME:-}/.local/share/zig/zig" ]; then
  ZIG_BIN="${HOME:-}/.local/share/zig/zig"
elif [ -x "${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig" ]; then
  ZIG_BIN="${HOME:-}/.local/toolchains/zigenv/lib/python3.12/site-packages/ziglang/zig"
fi

if [ -z "$ZIG_BIN" ]; then
  printf 'zig-cc-linux-arm64: unable to locate zig binary (set ZIG or install zig)\n' >&2
  exit 1
fi

n=$#
while [ "$n" -gt 0 ]; do
  a=$1
  shift
  n=$((n - 1))
  case "$a" in
    --|-fuse-ld=*|-Wl,--push-state|-Wl,--pop-state|-Wl,-z,nopack-relative-relocs) ;;
    -mcpu=armv8.2*|-march=armv8.2*) set -- "$@" "-mcpu=generic+v8_2a" ;;
    --target=aarch64-unknown-linux-gnu*|--target=aarch64-linux-gnu*) set -- "$@" "-target" "aarch64-linux-gnu.2.28" ;;
    *) set -- "$@" "$a" ;;
  esac
done

exec "$ZIG_BIN" cc "$@"
