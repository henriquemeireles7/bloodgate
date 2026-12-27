#!/bin/sh
# Self-hosted release: build a tag that our own CI already passed, for Linux x86-64 and macOS arm64
# (cross-built with zig), have SHA256SUMS signed on the maintainer's machine, and put it on GitHub as a
# draft. Publishing is a separate, explicit step.
#
#   scripts/release.sh v0.6.0            1st run: build, check, write build/release/v0.6.0/SHA256SUMS, stop
#                                        (sign it on the maintainer machine: scripts/sign-release.sh SHA256SUMS,
#                                        then put both .sig files next to it)
#                                        2nd run: verify both signatures with the tag's own bloodgate, upload
#                                        a draft, install it from the draft with signatures required (Linux)
#   scripts/release.sh v0.6.0 --publish  make the verified draft the latest release
#
# Needs: blood 0.0.23, zig (or ZIG=/path/to/zig), gh signed in, and bloodgate on PATH (or BLOODGATE=...).
# The Linux build uses the host's BLOOD_CC; BLOOD_CC_LINUX overrides it (pin an old glibc there).
set -eu

tag=${1:?usage: scripts/release.sh TAG [--publish]}
mode=${2:-draft}
root=$(git rev-parse --show-toplevel)
bloodgate=${BLOODGATE:-bloodgate}
repo=$(git -C "$root" remote get-url origin | sed -E 's#^(https://([^/@]*@)?github\.com/|git@github\.com:)##; s#\.git$##')

if [ "$mode" = --publish ]; then
  gh release view "$tag" --repo "$repo" --json isDraft -q .isDraft | grep -qx true || { echo "release: $tag is not a draft"; exit 1; }
  gh release edit "$tag" --repo "$repo" --draft=false --latest
  echo "release: $tag published"
  exit 0
fi

sha=$(git -C "$root" rev-parse --verify "$tag^{commit}")
want=${tag#v}
"$bloodgate" ci status "$root" --sha "$sha" >/dev/null || {
  echo "release: our CI has no pass for $tag ($sha). Land it, or run: bloodgate ci run --sha $sha"
  exit 1
}

out="$root/build/release/$tag"
assets="$out/assets"
if [ ! -f "$assets/SHA256SUMS" ] || [ "$(cat "$out/sha" 2>/dev/null)" != "$sha" ]; then
  rm -rf "$out"
  mkdir -p "$out"
  git -C "$root" worktree add -q --detach "$out/src" "$sha"
  trap 'git -C "$root" worktree remove --force "$out/src" >/dev/null 2>&1 || true' EXIT
  cd "$out/src"
  grep -q "version: \"$want\"" package.blood || { echo "release: package.blood is not version $want"; exit 1; }
  build() { # build PLATFORM [blood build flags...]
    d="$out/dist/$1"; shift
    mkdir -p "$d"
    blood build bloodgate.main -o "$d/bloodgate" "$@"
    blood build bloodgate.scan.main -o "$d/bloodgate-scan" "$@"
  }
  BLOOD_CC=${BLOOD_CC_LINUX:-${BLOOD_CC:-clang}} build linux
  "$out/dist/linux/bloodgate" version | grep -qx "bloodgate $want" || { echo "release: linux binary is not $want"; exit 1; }
  BLOOD_CC="$root/scripts/zig-cc-macos.sh" build macos --target aarch64-apple-darwin
  for b in bloodgate bloodgate-scan; do
    file "$out/dist/macos/$b" | grep -q 'Mach-O 64-bit.*arm64' || { echo "release: macos $b is not a Mach-O arm64 binary"; exit 1; }
  done
  cp install.sh "$out/install.sh"
  mkdir -p "$assets"
  tar -czf "$assets/bloodgate-linux-x86_64.tar.gz" -C "$out/dist/linux" bloodgate bloodgate-scan
  tar -czf "$assets/bloodgate-macos-arm64.tar.gz" -C "$out/dist/macos" bloodgate bloodgate-scan
  (cd "$assets" && sha256sum *.tar.gz > SHA256SUMS)
  echo "$sha" > "$out/sha"
fi

if [ ! -f "$assets/SHA256SUMS.slh.sig" ] || [ ! -f "$assets/SHA256SUMS.ed25519.sig" ]; then
  cat "$assets/SHA256SUMS"
  echo "release: built. Sign on the maintainer machine (scripts/sign-release.sh SHA256SUMS), put"
  echo "         SHA256SUMS.slh.sig and SHA256SUMS.ed25519.sig in $assets, then run this again."
  exit 3
fi

# The tag's own binary checks both signatures with the public keys compiled into it.
"$out/dist/linux/bloodgate" verify-release "$assets" || { echo "release: signatures do not verify; nothing uploaded"; exit 1; }

# Release notes from our own commit subjects since the previous tag: no hosted PR list needed.
prev=$(git -C "$root" describe --tags --abbrev=0 "$sha^" 2>/dev/null || true)
"$out/dist/linux/bloodgate" changelog "${prev:+$prev..}$sha" > "$out/notes.md"
gh release create "$tag" --repo "$repo" --draft --verify-tag --title "$tag" --notes-file "$out/notes.md" "$assets"/*
rm -rf "$out/check" "$out/prefix"
mkdir -p "$out/check"
gh release download "$tag" --repo "$repo" -D "$out/check"
BLOODGATE_REQUIRE_SIG=1 BLOODGATE_INSTALL_BASE_URL="file://$out/check" sh "$out/install.sh" --prefix "$out/prefix"
"$out/prefix/bin/bloodgate" verify-release "$out/check"
echo "release: signed draft $tag is up and installs on Linux. Smoke-test macOS, then: scripts/release.sh $tag --publish"
