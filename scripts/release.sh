#!/bin/sh
# Self-hosted release: build a tag that our own CI already passed, for Linux x86-64 and macOS arm64
# (cross-built with zig), have SHA256SUMS signed on the maintainer's machine, and put it on GitHub as a
# draft. Publishing is a separate, explicit step.
#
#   scripts/release.sh v0.6.0            1st run: build, check, write build/release/v0.6.0/SHA256SUMS, stop
#                                        (sign it on the maintainer machine: scripts/sign-release.sh SHA256SUMS,
#                                        then put both .sig files next to it)
#                                        2nd run: verify both signatures with the tag's own clot, upload
#                                        a draft, install it from the draft with signatures required (Linux)
#   scripts/release.sh v0.6.0 --publish  make the verified draft the latest release
#
# Needs: blood 0.0.23, zig (or ZIG=/path/to/zig), gh signed in, and clot on PATH (or CLOT=...).
# The Linux build uses the host's BLOOD_CC; BLOOD_CC_LINUX overrides it (pin an old glibc there).
set -eu

tag=${1:?usage: scripts/release.sh TAG [--publish]}
mode=${2:-draft}
root=$(git rev-parse --show-toplevel)
clot=${CLOT:-${BLOODGATE:-clot}}
repo=$(git -C "$root" remote get-url origin | sed -E 's#^(https://([^/@]*@)?github\.com/|git@github\.com:)##; s#\.git$##')

if [ "$mode" = --publish ]; then
  gh release view "$tag" --repo "$repo" --json isDraft -q .isDraft | grep -qx true || { echo "release: $tag is not a draft"; exit 1; }
  # Check the draft as it is on GitHub now, not as it was uploaded: assets can change in between.
  pub="$root/build/release/$tag/publish-check"
  rm -rf "$pub"; mkdir -p "$pub"
  gh release download "$tag" --repo "$repo" -D "$pub"
  "$clot" verify-release "$pub" || { echo "release: the draft on GitHub does not verify; not publishing"; exit 1; }
  gh release edit "$tag" --repo "$repo" --draft=false --latest
  echo "release: $tag published"
  exit 0
fi

sha=$(git -C "$root" rev-parse --verify "$tag^{commit}")
want=${tag#v}
"$clot" ci status "$root" --sha "$sha" >/dev/null || {
  echo "release: our CI has no pass for $tag ($sha). Land it, or run: clot ci run --sha $sha"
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
    blood build clot.main -o "$d/clot" "$@"
    blood build clot.scan.main -o "$d/clot-scan" "$@"
    blood build clot.issue.main -o "$d/clot-issue" --opt z "$@"   # SQLite-bound: -25% size, no measurable cost
  }
  BLOOD_CC=${BLOOD_CC_LINUX:-${BLOOD_CC:-clang}} build linux
  "$out/dist/linux/clot" version | grep -qx "clot $want" || { echo "release: linux binary is not $want"; exit 1; }
  BLOOD_CC="$root/scripts/zig-cc-macos.sh" build macos --target aarch64-apple-darwin
  for b in clot clot-scan clot-issue; do
    file "$out/dist/macos/$b" | grep -q 'Mach-O 64-bit.*arm64' || { echo "release: macos $b is not a Mach-O arm64 binary"; exit 1; }
  done
  cp install.sh "$out/install.sh"
  mkdir -p "$assets"
  tar -czf "$assets/clot-linux-x86_64.tar.gz" -C "$out/dist/linux" clot clot-scan clot-issue
  tar -czf "$assets/clot-macos-arm64.tar.gz" -C "$out/dist/macos" clot clot-scan clot-issue
  # Installers fetched before the rename ask for bloodgate-*.tar.gz holding bloodgate + bloodgate-scan.
  for p in linux macos; do
    mkdir -p "$out/legacy/$p"
    cp "$out/dist/$p/clot" "$out/legacy/$p/bloodgate"; cp "$out/dist/$p/clot-scan" "$out/legacy/$p/bloodgate-scan"; cp "$out/dist/$p/clot-issue" "$out/legacy/$p/clot-issue"
  done
  tar -czf "$assets/bloodgate-linux-x86_64.tar.gz" -C "$out/legacy/linux" bloodgate bloodgate-scan clot-issue
  tar -czf "$assets/bloodgate-macos-arm64.tar.gz" -C "$out/legacy/macos" bloodgate bloodgate-scan clot-issue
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
"$out/dist/linux/clot" verify-release "$assets" || { echo "release: signatures do not verify; nothing uploaded"; exit 1; }

# Release notes from our own commit subjects since the previous tag: no hosted PR list needed.
prev=$(git -C "$root" describe --tags --abbrev=0 "$sha^" 2>/dev/null || true)
"$out/dist/linux/clot" changelog "${prev:+$prev..}$sha" > "$out/notes.md"
gh release create "$tag" --repo "$repo" --draft --verify-tag --title "$tag" --notes-file "$out/notes.md" "$assets"/*
rm -rf "$out/check" "$out/prefix"
mkdir -p "$out/check"
gh release download "$tag" --repo "$repo" -D "$out/check"
CLOT_REQUIRE_SIG=1 CLOT_INSTALL_BASE_URL="file://$out/check" sh "$out/install.sh" --prefix "$out/prefix"
"$out/prefix/bin/clot" verify-release "$out/check"
echo "release: signed draft $tag is up and installs on Linux. Smoke-test macOS, then: scripts/release.sh $tag --publish"
