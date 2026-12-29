#!/bin/sh
# Shift-left regression tests for scripts/release.sh, scripts/zig-cc-linux-arm64.sh, and scripts/zig-cc-macos.sh.
# Proves fail-closed blocking of zero-asset drafts, incomplete platform tarballs, missing signatures,
# non-draft releases, and version drift, with zero network calls.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
pkg_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/clot-rel-guard.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

fail() { echo "test-release-guards: FAIL: $1" >&2; exit 1; }

# 1. Verify zig-cc-linux-arm64.sh and zig-cc-macos.sh flag translation with a mock ZIG binary.
cat > "$tmp/mock-zig" <<'EOF'
#!/bin/sh
printf '%s\n' "$*"
EOF
chmod 755 "$tmp/mock-zig"

arm_out=$(ZIG="$tmp/mock-zig" sh "$script_dir/zig-cc-linux-arm64.sh" --target=aarch64-unknown-linux-gnu -mcpu=armv8.2-a -fuse-ld=lld -Wl,--push-state -Wl,--as-needed -lm -Wl,--pop-state -Wl,-z,nopack-relative-relocs -- foo.o -o out)
case "$arm_out" in
  *"cc -target aarch64-linux-gnu.2.28 -mcpu=generic+v8_2a -Wl,--as-needed -lm foo.o -o out"*) ;;
  *) fail "zig-cc-linux-arm64.sh produced unexpected flags: $arm_out" ;;
esac
case "$arm_out" in
  *--push-state*|*--pop-state*|*-fuse-ld=*|*nopack-relative-relocs*) fail "zig-cc-linux-arm64.sh leaked unsupported flag: $arm_out" ;;
esac

mac_out=$(ZIG="$tmp/mock-zig" sh "$script_dir/zig-cc-macos.sh" --target=aarch64-apple-darwin -mcpu=apple-m1 -fuse-ld=lld -- bar.o -o out)
case "$mac_out" in
  *"cc -target aarch64-macos.13.0 -mcpu=apple_m1 bar.o -o out"*) ;;
  *) fail "zig-cc-macos.sh produced unexpected flags: $mac_out" ;;
esac

# 2. Verify release.sh --publish fails closed on zero-asset drafts, incomplete drafts, and non-drafts.
cat > "$tmp/mock-gh" <<'EOF'
#!/bin/sh
case "$*" in
  *"release view"*)
    case "${MOCK_GH_CASE:-}" in
      zero)      echo "ERR:zero-assets" ;;
      notdraft)  echo "ERR:not-draft" ;;
      noarm64)
        printf '%s\n' \
          "clot-linux-x86_64.tar.gz 1024" \
          "clot-macos-arm64.tar.gz 1024" \
          "bloodgate-linux-x86_64.tar.gz 1024" \
          "bloodgate-macos-arm64.tar.gz 1024" \
          "SHA256SUMS 300" \
          "SHA256SUMS.slh.sig 7856" \
          "SHA256SUMS.ed25519.sig 64"
        ;;
      zerosize)
        printf '%s\n' \
          "clot-linux-x86_64.tar.gz 1024" \
          "clot-linux-arm64.tar.gz 0" \
          "clot-macos-arm64.tar.gz 1024" \
          "bloodgate-linux-x86_64.tar.gz 1024" \
          "bloodgate-linux-arm64.tar.gz 1024" \
          "bloodgate-macos-arm64.tar.gz 1024" \
          "SHA256SUMS 300" \
          "SHA256SUMS.slh.sig 7856" \
          "SHA256SUMS.ed25519.sig 64"
        ;;
      nosig)
        printf '%s\n' \
          "clot-linux-x86_64.tar.gz 1024" \
          "clot-linux-arm64.tar.gz 1024" \
          "clot-macos-arm64.tar.gz 1024" \
          "bloodgate-linux-x86_64.tar.gz 1024" \
          "bloodgate-linux-arm64.tar.gz 1024" \
          "bloodgate-macos-arm64.tar.gz 1024" \
          "SHA256SUMS 300"
        ;;
    esac
    ;;
  *"release edit"*)
    echo "FORBIDDEN_PUBLISH_CALLED" >&2
    exit 99
    ;;
esac
EOF
chmod 755 "$tmp/mock-gh"

expect_publish_fail() {
  case_name=$1
  want_msg=$2
  if out=$(MOCK_GH_CASE="$case_name" GH="$tmp/mock-gh" CLOT_RELEASE_REPO="henriquemeireles7/clot" \
    sh "$script_dir/release.sh" v0.11.1 --publish 2>&1); then
    fail "case=$case_name unexpectedly succeeded"
  fi
  printf '%s' "$out" | grep -q "$want_msg" || fail "case=$case_name missing expected message '$want_msg'; got: $out"
  if printf '%s' "$out" | grep -q "FORBIDDEN_PUBLISH_CALLED"; then
    fail "case=$case_name called gh release edit!"
  fi
}

expect_publish_fail zero "0 assets"
expect_publish_fail notdraft "not a draft"
expect_publish_fail noarm64 "clot-linux-arm64.tar.gz"
expect_publish_fail zerosize "clot-linux-arm64.tar.gz"
expect_publish_fail nosig "SHA256SUMS.slh.sig"

# 3. Verify version mismatch fails closed immediately in --build-only mode without creating output dirs.
if ver_out=$(sh "$script_dir/release.sh" v9.9.9 --build-only 2>&1); then
  fail "version drift v9.9.9 unexpectedly succeeded"
fi
printf '%s' "$ver_out" | grep -q "is not version 9.9.9" || fail "version drift gave wrong error: $ver_out"
[ ! -d "$pkg_dir/build/release/v9.9.9" ] || fail "version drift left behind build/release/v9.9.9"

# 4. Verify invalid tag fails closed.
if bad_tag=$(sh "$script_dir/release.sh" "0.11.1" --publish 2>&1); then
  fail "invalid tag 0.11.1 unexpectedly succeeded"
fi
printf '%s' "$bad_tag" | grep -q "invalid tag" || fail "invalid tag gave wrong error: $bad_tag"

# 5. Verify --build-cloud fails closed when CLOT_RELEASE_BUILD_HOST is unset.
if cloud_err=$(CLOT_RELEASE_BUILD_HOST="" sh "$script_dir/release.sh" v0.11.1 --build-cloud 2>&1); then
  fail "--build-cloud without CLOT_RELEASE_BUILD_HOST unexpectedly succeeded"
fi
printf '%s' "$cloud_err" | grep -q "CLOT_RELEASE_BUILD_HOST" || fail "--build-cloud gave wrong error: $cloud_err"

echo "test-release-guards: ok (zig-cc-linux-arm64, zig-cc-macos, zero-asset/incomplete/unsigned publish blocks, version-sync, cloud-fallback)"
