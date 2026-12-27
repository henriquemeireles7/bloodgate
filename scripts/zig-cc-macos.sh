#!/usr/bin/env bash
# Clang stand-in for `blood build --target aarch64-apple-darwin` on Linux: zig cc links and ad-hoc signs Mach-O.
# Set ZIG to the zig binary when it is not on PATH. Used by scripts/release.sh.
out=()
for a in "$@"; do
  case "$a" in
    --|-fuse-ld=*) ;;
    -mcpu=apple-m1) out+=("-mcpu=apple_m1") ;;
    --target=arm64-apple-macosx*|--target=aarch64-apple-darwin*) out+=("-target" "aarch64-macos.13.0") ;;
    *) out+=("$a") ;;
  esac
done
exec "${ZIG:-zig}" cc "${out[@]}"
