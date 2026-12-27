#!/bin/sh
# Self-hosted release: build a tag that our own CI already passed, for Linux x86-64 and macOS arm64
# (cross-built with zig), and put it on GitHub as a draft. Publishing is a second, explicit step.
#
#   scripts/release.sh v0.5.0            build, check, upload a draft, install it from the draft (Linux)
#   scripts/release.sh v0.5.0 --publish  make the verified draft the latest release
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

work=$(mktemp -d)
trap 'git -C "$root" worktree remove --force "$work/src" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
git -C "$root" worktree add -q --detach "$work/src" "$sha"
cd "$work/src"
grep -q "version: \"$want\"" package.blood || { echo "release: package.blood is not version $want"; exit 1; }

build() { # build PLATFORM [blood build flags...]
  out="$work/dist/$1"; shift
  mkdir -p "$out"
  blood build bloodgate.main -o "$out/bloodgate" "$@"
  blood build bloodgate.scan.main -o "$out/bloodgate-scan" "$@"
}
BLOOD_CC=${BLOOD_CC_LINUX:-${BLOOD_CC:-clang}} build linux
"$work/dist/linux/bloodgate" version | grep -qx "bloodgate $want" || { echo "release: linux binary is not $want"; exit 1; }
BLOOD_CC="$root/scripts/zig-cc-macos.sh" build macos --target aarch64-apple-darwin
for b in bloodgate bloodgate-scan; do
  file "$work/dist/macos/$b" | grep -q 'Mach-O 64-bit.*arm64' || { echo "release: macos $b is not a Mach-O arm64 binary"; exit 1; }
done

mkdir -p "$work/assets"
tar -czf "$work/assets/bloodgate-linux-x86_64.tar.gz" -C "$work/dist/linux" bloodgate bloodgate-scan
tar -czf "$work/assets/bloodgate-macos-arm64.tar.gz" -C "$work/dist/macos" bloodgate bloodgate-scan
(cd "$work/assets" && sha256sum *.tar.gz > SHA256SUMS && cat SHA256SUMS)

# Release notes from our own commit subjects since the previous tag: no hosted PR list needed.
prev=$(git -C "$root" describe --tags --abbrev=0 "$sha^" 2>/dev/null || true)
"$work/dist/linux/bloodgate" changelog "${prev:+$prev..}$sha" > "$work/notes.md"
gh release create "$tag" --repo "$repo" --draft --verify-tag --title "$tag" --notes-file "$work/notes.md" "$work/assets"/*
mkdir -p "$work/check"
gh release download "$tag" --repo "$repo" -D "$work/check"
BLOODGATE_INSTALL_BASE_URL="file://$work/check" sh install.sh --prefix "$work/prefix"
"$work/prefix/bin/bloodgate" check . --strict >/dev/null
echo "release: draft $tag is up and installs on Linux. Smoke-test macOS, then: scripts/release.sh $tag --publish"
