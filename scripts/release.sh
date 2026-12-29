#!/bin/sh
# Self-hosted release: build a tag that our own CI already passed, for Linux x86-64, Linux arm64
# (cross-built with zig), and macOS arm64 (cross-built with zig), have SHA256SUMS signed on the
# maintainer's machine, and put it on GitHub as a draft. Publishing is a separate, explicit step
# that fails closed if any required binary or signature asset is missing.
#
#   scripts/release.sh v0.11.1               1st run: build all 3 platforms, write build/release/v0.11.1/assets/SHA256SUMS, stop
#                                            (sign on maintainer machine: scripts/sign-release.sh SHA256SUMS,
#                                            put SHA256SUMS.slh.sig and SHA256SUMS.ed25519.sig next to it)
#                                            2nd run: verify signatures + asset completeness, upload draft,
#                                            re-download and install with CLOT_REQUIRE_SIG=1
#   scripts/release.sh v0.11.1 --build-only  build current checkout (monorepo or standalone) into build/release/v0.11.1/assets
#   scripts/release.sh v0.11.1 --build-cloud build all 3 platforms on remote Linux host (CLOT_RELEASE_BUILD_HOST, zero Mac required)
#   scripts/release.sh v0.11.1 --publish     fail-closed check of draft assets + signatures on GitHub, then mark Latest
#
# Non-Mac fallback env vars (all optional, fail-closed):
#   CLOT_RELEASE_BUILD_HOST      SSH target (e.g. user@cloud-vps) used by --build-cloud or fallback when local zig is absent
#   CLOT_RELEASE_BUILD_SSH_KEY   Optional SSH private key path for CLOT_RELEASE_BUILD_HOST
#   CLOT_RELEASE_SIGN_HOST       Optional remote SSH signing host fallback when local signing keys are absent
#   CLOT_RELEASE_SIGN_SSH_KEY    Optional SSH private key path for CLOT_RELEASE_SIGN_HOST
#
# Needs: blood 0.0.23, zig (or ZIG=/path/to/zig or ~/.local/share/zig/zig), gh signed in, clot on PATH (or CLOT=...).
# The Linux x86-64 build uses BLOOD_CC_LINUX or BLOOD_CC or clang.
set -eu

tag=${1:?usage: scripts/release.sh TAG [--build-only | --build-cloud | --publish]}
mode=${2:-draft}
case "$mode" in
  draft|--build-only|--build-cloud|--publish) ;;
  *) echo "release: unknown mode '$mode' (expected --build-only, --build-cloud, or --publish)" >&2; exit 2 ;;
esac
case "$tag" in
  v[0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "release: invalid tag '$tag' (expected vMAJOR.MINOR.PATCH)" >&2; exit 2 ;;
esac

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
pkg_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
git_root=$(git -C "$pkg_dir" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$pkg_dir")
clot=${CLOT:-${BLOODGATE:-clot}}
gh_bin=${GH:-gh}
ssh_bin=${SSH_BIN:-ssh}
scp_bin=${SCP_BIN:-scp}

ssh_run_host() { # ssh_run_host HOST KEY_PATH REMOTE_CMD
  h=$1; k=$2; cmd=$3
  if [ -n "$k" ]; then
    "$ssh_bin" -i "$k" -o BatchMode=yes -o ConnectTimeout=10 "$h" "$cmd"
  else
    "$ssh_bin" -o BatchMode=yes -o ConnectTimeout=10 "$h" "$cmd"
  fi
}

try_auto_sign() { # try_auto_sign ASSETS_DIR -> returns 0 if both sigs now present, 1 otherwise
  dir=$1
  if [ -f "$dir/SHA256SUMS.slh.sig" ] && [ -f "$dir/SHA256SUMS.ed25519.sig" ]; then
    return 0
  fi
  keys_dir=${CLOT_RELEASE_KEYS:-${BLOODGATE_RELEASE_KEYS:-$HOME/.bloodgate-release}}
  if [ -f "$keys_dir/slh.pem" ] && [ -f "$keys_dir/ed25519.pem" ]; then
    sh "$pkg_dir/scripts/sign-release.sh" "$dir/SHA256SUMS" && return 0
  fi
  if [ -n "${CLOT_RELEASE_SIGN_HOST:-}" ]; then
    skey=${CLOT_RELEASE_SIGN_SSH_KEY:-${CLOT_RELEASE_BUILD_SSH_KEY:-}}
    rdir="/tmp/clot-sign-${tag}-$$"
    echo "release: local signing keys absent; falling back to remote signing host $CLOT_RELEASE_SIGN_HOST" >&2
    ssh_run_host "$CLOT_RELEASE_SIGN_HOST" "$skey" "mkdir -p '$rdir'" || return 1
    if [ -n "$skey" ]; then
      "$scp_bin" -q -i "$skey" -o BatchMode=yes "$dir/SHA256SUMS" "$pkg_dir/scripts/sign-release.sh" "$CLOT_RELEASE_SIGN_HOST:$rdir/" || return 1
    else
      "$scp_bin" -q -o BatchMode=yes "$dir/SHA256SUMS" "$pkg_dir/scripts/sign-release.sh" "$CLOT_RELEASE_SIGN_HOST:$rdir/" || return 1
    fi
    ssh_run_host "$CLOT_RELEASE_SIGN_HOST" "$skey" "sh '$rdir/sign-release.sh' '$rdir/SHA256SUMS'" || {
      ssh_run_host "$CLOT_RELEASE_SIGN_HOST" "$skey" "rm -rf '$rdir'" >/dev/null 2>&1 || true
      return 1
    }
    if [ -n "$skey" ]; then
      "$scp_bin" -q -i "$skey" -o BatchMode=yes "$CLOT_RELEASE_SIGN_HOST:$rdir/SHA256SUMS.slh.sig" "$CLOT_RELEASE_SIGN_HOST:$rdir/SHA256SUMS.ed25519.sig" "$dir/" || return 1
    else
      "$scp_bin" -q -o BatchMode=yes "$CLOT_RELEASE_SIGN_HOST:$rdir/SHA256SUMS.slh.sig" "$CLOT_RELEASE_SIGN_HOST:$rdir/SHA256SUMS.ed25519.sig" "$dir/" || return 1
    fi
    ssh_run_host "$CLOT_RELEASE_SIGN_HOST" "$skey" "rm -rf '$rdir'" >/dev/null 2>&1 || true
    [ -s "$dir/SHA256SUMS.slh.sig" ] && [ -s "$dir/SHA256SUMS.ed25519.sig" ] && return 0
  fi
  return 1
}

if [ -n "${CLOT_RELEASE_REPO:-}" ]; then
  repo="$CLOT_RELEASE_REPO"
else
  origin_url=$(git -C "$git_root" remote get-url origin 2>/dev/null || true)
  case "$origin_url" in
    *github.com*)
      repo=$(printf '%s' "$origin_url" | sed -E 's#^(https://([^/@]*@)?github\.com/|git@github\.com:)##; s#\.git$##')
      ;;
    *)
      repo="henriquemeireles7/clot"
      ;;
  esac
fi

REQUIRED_TARBALLS="
clot-linux-x86_64.tar.gz
clot-linux-arm64.tar.gz
clot-macos-arm64.tar.gz
bloodgate-linux-x86_64.tar.gz
bloodgate-linux-arm64.tar.gz
bloodgate-macos-arm64.tar.gz
"
REQUIRED_SIGS="
SHA256SUMS
SHA256SUMS.slh.sig
SHA256SUMS.ed25519.sig
"

check_required_assets() {
  dir=$1
  require_sigs=${2:-1}
  count=0
  for f in $REQUIRED_TARBALLS; do
    if [ ! -s "$dir/$f" ]; then
      echo "release: missing or empty required release asset: $f (in $dir)" >&2
      return 1
    fi
    count=$((count + 1))
  done
  if [ ! -s "$dir/SHA256SUMS" ]; then
    echo "release: missing or empty SHA256SUMS in $dir" >&2
    return 1
  fi
  for f in $REQUIRED_TARBALLS; do
    if ! awk -v name="$f" '$2 == name && length($1) == 64 { ok=1 } END { exit ok ? 0 : 1 }' "$dir/SHA256SUMS"; then
      echo "release: SHA256SUMS is missing checksum entry for $f" >&2
      return 1
    fi
  done
  if [ "$require_sigs" = "1" ]; then
    for f in $REQUIRED_SIGS; do
      if [ ! -s "$dir/$f" ]; then
        echo "release: missing or empty required signature/checksum file: $f (in $dir)" >&2
        return 1
      fi
    done
  fi
  [ "$count" -ge 6 ] || { echo "release: insufficient release tarballs ($count)" >&2; return 1; }
}

check_github_draft_assets() {
  # Fail closed on GitHub API state before downloading or flipping --latest (blocks zero-asset Latest releases).
  raw=$("$gh_bin" release view "$tag" --repo "$repo" --json isDraft,assets -q '
    if .isDraft != true then "ERR:not-draft"
    elif (.assets | length) == 0 then "ERR:zero-assets"
    else (.assets[] | "\(.name) \(.size)")
    end
  ') || { echo "release: failed to inspect GitHub draft $tag in $repo" >&2; return 1; }

  case "$raw" in
    "") echo "release: GitHub release $tag returned empty asset metadata; refusing to publish" >&2; return 1 ;;
    ERR:not-draft) echo "release: $tag is not a draft" >&2; return 1 ;;
    ERR:zero-assets) echo "release: GitHub release $tag has 0 assets; refusing to publish an asset-less Latest release" >&2; return 1 ;;
  esac

  for f in $REQUIRED_TARBALLS $REQUIRED_SIGS; do
    if ! printf '%s\n' "$raw" | awk -v name="$f" '$1 == name && ($2 + 0) > 0 { ok=1 } END { exit ok ? 0 : 1 }'; then
      echo "release: GitHub draft $tag is missing non-empty asset '$f'; refusing to publish" >&2
      return 1
    fi
  done
}

check_version_sync() {
  src=$1
  want_ver=$2
  for mf in package.blood core/package.blood scan/package.blood issue/package.blood lib/package.blood benchmarks/lib/package.blood; do
    if [ -f "$src/$mf" ] && ! grep -q "version: \"$want_ver\"" "$src/$mf"; then
      echo "release: $mf is not version $want_ver" >&2
      return 1
    fi
  done
  if ! grep -q "pub const VERSION: str = \"$want_ver\"" "$src/core/src/types.blood"; then
    echo "release: core/src/types.blood VERSION is not $want_ver" >&2
    return 1
  fi
  if [ -f "$src/lib/src/lib.blood" ] && ! grep -q "pub fn version() -> str { \"$want_ver\" }" "$src/lib/src/lib.blood"; then
    echo "release: lib/src/lib.blood version() is not $want_ver" >&2
    return 1
  fi
}

if [ "$mode" = "--publish" ]; then
  check_github_draft_assets
  # Check the draft as it is on GitHub now, not as it was uploaded: assets can change in between.
  pub="$pkg_dir/build/release/$tag/publish-check"
  rm -rf "$pub"
  mkdir -p "$pub"
  "$gh_bin" release download "$tag" --repo "$repo" -D "$pub"
  check_required_assets "$pub" 1
  "$clot" verify-release "$pub" || { echo "release: the draft on GitHub does not verify; not publishing" >&2; exit 1; }
  "$gh_bin" release edit "$tag" --repo "$repo" --draft=false --latest
  echo "release: $tag published as Latest on $repo (all 6 platform tarballs + SLH-DSA + Ed25519 verified)"
  exit 0
fi

if [ "$mode" = "--build-cloud" ]; then
  [ -n "${CLOT_RELEASE_BUILD_HOST:-}" ] || {
    echo "release: --build-cloud requires CLOT_RELEASE_BUILD_HOST (e.g. ubi@cloud-vps)" >&2
    exit 2
  }
  want=${tag#v}
  check_version_sync "$pkg_dir" "$want"
  bkey=${CLOT_RELEASE_BUILD_SSH_KEY:-}
  out="$pkg_dir/build/release/$tag"
  assets="$out/assets"
  rm -rf "$assets"
  mkdir -p "$assets"
  rwork="/tmp/clot-cloud-release-${tag}-$$"
  echo "release: offloading 3-platform build ($tag) to cloud server $CLOT_RELEASE_BUILD_HOST (zero Mac dependency)"
  ssh_run_host "$CLOT_RELEASE_BUILD_HOST" "$bkey" "rm -rf '$rwork' && mkdir -p '$rwork'"
  tar -C "$pkg_dir" --exclude='.git' --exclude='build' --exclude='.blood' --exclude='target' -cf - . \
    | ssh_run_host "$CLOT_RELEASE_BUILD_HOST" "$bkey" "tar -C '$rwork' -xf -"
  ssh_run_host "$CLOT_RELEASE_BUILD_HOST" "$bkey" \
    "export PATH=\"\$HOME/.local/bin:\$HOME/.blood/bin:\$HOME/.local/share/zig:/usr/local/bin:\$PATH\"; cd '$rwork' && sh scripts/release.sh '$tag' --build-only"
  ssh_run_host "$CLOT_RELEASE_BUILD_HOST" "$bkey" "tar -C '$rwork/build/release/$tag/assets' -cf - ." \
    | tar -C "$assets" -xf -
  ssh_run_host "$CLOT_RELEASE_BUILD_HOST" "$bkey" "rm -rf '$rwork'" >/dev/null 2>&1 || true
  check_required_assets "$assets" 0
  sha=$(git -C "$git_root" rev-parse --verify HEAD 2>/dev/null || echo "cloud-build")
  echo "$sha" > "$out/sha"
  cat "$assets/SHA256SUMS"
  echo "release: cloud build complete for all 3 platforms (linux-x86_64, linux-arm64, macos-arm64) -> $assets"
  exit 0
fi

want=${tag#v}
out="$pkg_dir/build/release/$tag"
assets="$out/assets"

if [ "$mode" = "--build-only" ]; then
  sha=$(git -C "$git_root" rev-parse --verify HEAD 2>/dev/null || echo "working-tree")
  src_dir="$pkg_dir"
else
  sha=$(git -C "$git_root" rev-parse --verify "$tag^{commit}")
  if [ "${CLOT_RELEASE_SKIP_CI_CHECK:-0}" != "1" ]; then
    "$clot" ci status "$git_root" --sha "$sha" >/dev/null || {
      echo "release: our CI has no pass for $tag ($sha). Land it, or run: clot ci run --sha $sha" >&2
      exit 1
    }
  fi
  src_dir="$out/src"
fi

if [ ! -f "$assets/SHA256SUMS" ] || [ "$(cat "$out/sha" 2>/dev/null || true)" != "$sha" ] || [ "$mode" = "--build-only" ]; then
  if [ "$mode" = "--build-only" ]; then
    check_version_sync "$src_dir" "$want"
  fi
  rm -rf "$out/dist" "$out/legacy" "$out/src" "$assets"
  mkdir -p "$out" "$assets"
  db_root="${XDG_CACHE_HOME:-$HOME/.cache}/clot-release-db/$tag"
  if [ "$mode" != "--build-only" ]; then
    mkdir -p "$out/src"
    rel_sub=""
    if [ "$pkg_dir" != "$git_root" ]; then
      rel_sub="${pkg_dir#$git_root/}"
      git -C "$git_root" archive "$sha:$rel_sub" | tar -x -C "$out/src"
    else
      git -C "$git_root" archive "$sha" | tar -x -C "$out/src"
    fi
    check_version_sync "$src_dir" "$want"
  fi

  build_plat() { # build_plat PLAT_NAME CC_VAL [blood build flags...]
    plat=$1
    cc_val=$2
    shift 2
    d="$out/dist/$plat"
    db="$db_root/$plat"
    mkdir -p "$d" "$db"
    (
      cd "$src_dir"
      BLOOD_LOCAL=1 BLOOD_DB="$db/clot" BLOOD_CC="$cc_val" blood build clot.main -o "$d/clot" "$@"
      BLOOD_LOCAL=1 BLOOD_DB="$db/scan" BLOOD_CC="$cc_val" blood build clot.scan.main -o "$d/clot-scan" "$@"
      BLOOD_LOCAL=1 BLOOD_DB="$db/issue" BLOOD_CC="$cc_val" blood build clot.issue.main -o "$d/clot-issue" --opt z "$@"
    )
  }

  linux_cc=${BLOOD_CC_LINUX:-${BLOOD_CC:-clang}}
  build_plat linux-x86_64 "$linux_cc"
  "$out/dist/linux-x86_64/clot" version | grep -qx "clot $want" || { echo "release: linux-x86_64 clot binary is not $want" >&2; exit 1; }
  "$out/dist/linux-x86_64/clot-scan" --version | grep -qx "clot-scan $want" || { echo "release: linux-x86_64 clot-scan binary is not $want" >&2; exit 1; }
  for b in clot clot-scan clot-issue; do
    file "$out/dist/linux-x86_64/$b" | grep -q 'ELF 64-bit.*x86-64' || { echo "release: linux-x86_64 $b is not an ELF x86-64 binary" >&2; exit 1; }
  done

  build_plat linux-arm64 "$pkg_dir/scripts/zig-cc-linux-arm64.sh" --target aarch64-unknown-linux-gnu
  for b in clot clot-scan clot-issue; do
    file "$out/dist/linux-arm64/$b" | grep -q 'ELF 64-bit.*ARM aarch64' || { echo "release: linux-arm64 $b is not an ELF aarch64 binary" >&2; exit 1; }
  done

  build_plat macos-arm64 "$pkg_dir/scripts/zig-cc-macos.sh" --target aarch64-apple-darwin
  for b in clot clot-scan clot-issue; do
    file "$out/dist/macos-arm64/$b" | grep -q 'Mach-O 64-bit.*arm64' || { echo "release: macos-arm64 $b is not a Mach-O arm64 binary" >&2; exit 1; }
  done

  cp "$src_dir/install.sh" "$out/install.sh"
  for p in linux-x86_64 linux-arm64 macos-arm64; do
    tar -czf "$assets/clot-$p.tar.gz" -C "$out/dist/$p" clot clot-scan clot-issue
    # Installers fetched before the rename ask for bloodgate-*.tar.gz holding bloodgate + bloodgate-scan + clot-issue.
    mkdir -p "$out/legacy/$p"
    cp "$out/dist/$p/clot" "$out/legacy/$p/bloodgate"
    cp "$out/dist/$p/clot-scan" "$out/legacy/$p/bloodgate-scan"
    cp "$out/dist/$p/clot-issue" "$out/legacy/$p/clot-issue"
    tar -czf "$assets/bloodgate-$p.tar.gz" -C "$out/legacy/$p" bloodgate bloodgate-scan clot-issue
  done

  (cd "$assets" && sha256sum *.tar.gz > SHA256SUMS)
  check_required_assets "$assets" 0
  echo "$sha" > "$out/sha"
fi

if [ "$mode" = "--build-only" ]; then
  cat "$assets/SHA256SUMS"
  echo "release: built all 3 platforms (linux-x86_64, linux-arm64, macos-arm64) into $assets"
  echo "         Sign on the maintainer machine: scripts/sign-release.sh SHA256SUMS"
  exit 0
fi

if ! try_auto_sign "$assets"; then
  cat "$assets/SHA256SUMS"
  echo "release: built. Sign with local keys, set CLOT_RELEASE_SIGN_HOST=<cloud-vps>, or run scripts/sign-release.sh SHA256SUMS,"
  echo "         put SHA256SUMS.slh.sig and SHA256SUMS.ed25519.sig in $assets, then run this again."
  exit 3
fi

check_required_assets "$assets" 1

# The tag's own binary checks both signatures with the public keys compiled into it.
"$out/dist/linux-x86_64/clot" verify-release "$assets" || { echo "release: signatures do not verify; nothing uploaded" >&2; exit 1; }

# Release notes from our own commit subjects since the previous tag: no hosted PR list needed.
prev=$(git -C "$git_root" describe --tags --abbrev=0 "$sha^" 2>/dev/null || true)
"$out/dist/linux-x86_64/clot" changelog "${prev:+$prev..}$sha" > "$out/notes.md"
"$gh_bin" release create "$tag" --repo "$repo" --draft --verify-tag --title "$tag" --notes-file "$out/notes.md" "$assets"/*
rm -rf "$out/check" "$out/prefix"
mkdir -p "$out/check"
"$gh_bin" release download "$tag" --repo "$repo" -D "$out/check"
check_required_assets "$out/check" 1
CLOT_REQUIRE_SIG=1 CLOT_INSTALL_BASE_URL="file://$out/check" sh "$out/install.sh" --prefix "$out/prefix"
"$out/prefix/bin/clot" verify-release "$out/check"
echo "release: signed draft $tag is up on $repo and installs on Linux. Smoke-test macOS/arm64, then: scripts/release.sh $tag --publish"
