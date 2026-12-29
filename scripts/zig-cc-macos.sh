#!/bin/sh
# Clang stand-in for `blood build --target aarch64-apple-darwin` on Linux: zig cc links and ad-hoc signs Mach-O.
# Resolves zig from $ZIG, PATH, ~/.local/share/zig/zig, or the local ziglang venv. Used by scripts/release.sh.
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
  printf 'zig-cc-macos: unable to locate zig binary (set ZIG or install zig)\n' >&2
  exit 1
fi

n=$#
while [ "$n" -gt 0 ]; do
  a=$1
  shift
  n=$((n - 1))
  case "$a" in
    --|-fuse-ld=*) ;;
    -mcpu=apple-m1) set -- "$@" "-mcpu=apple_m1" ;;
    --target=arm64-apple-macosx*|--target=aarch64-apple-darwin*) set -- "$@" "-target" "aarch64-macos.13.0" ;;
    *) set -- "$@" "$a" ;;
  esac
done

exec "$ZIG_BIN" cc "$@"
