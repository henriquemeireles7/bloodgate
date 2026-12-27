#!/bin/sh
# Atomically install locally built clot binaries into CLOT_INSTALL_DIR (default: $HOME/.local/bin).
# Usage: sh scripts/install-local.sh [CLOT_BIN] [SCAN_BIN] [ISSUE_BIN]
set -eu

bin=${1:-./build/clot-next}
scan=${2:-./build/clot-scan-next}
issue=${3:-./build/clot-issue-next}
dest=${CLOT_INSTALL_DIR:-$HOME/.local/bin}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{ print tolower($1) }'
  else
    shasum -a 256 "$1" | awk '{ print tolower($1) }'
  fi
}

stage_dir=""
current_tmp=""
cleanup() {
  if [ -n "$current_tmp" ]; then rm -f "$current_tmp"; fi
  if [ -n "$stage_dir" ]; then rm -rf "$stage_dir"; fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

smoke_check() {
  kind=$1
  path=$2
  case "$kind" in
    clot)
      out=$("$path" version) || return 1
      printf '%s\n' "$out" | grep -q "^clot "
      ;;
    clot-scan)
      out=$("$path" --version) || return 1
      printf '%s\n' "$out" | grep -q "^clot-scan "
      ;;
    clot-issue)
      [ -n "$stage_dir" ] || stage_dir=$(mktemp -d "${TMPDIR:-/tmp}/clot-install-smoke.XXXXXX")
      out=$(CLOT_DB="$stage_dir/issues.db" "$path" ready --json) || return 1
      printf '%s\n' "$out" | grep -q '^\['
      ;;
    *)
      return 1
      ;;
  esac
}

installed=0
unchanged=0

install_one() {
  src=$1
  name=$2
  [ -f "$src" ] || { echo "install-local: missing binary $src" >&2; exit 1; }
  target="$dest/$name"
  src_sum=$(sha256_of "$src")
  if [ -f "$target" ] && [ ! -L "$target" ] && [ -x "$target" ]; then
    dst_sum=$(sha256_of "$target")
    if [ "$src_sum" = "$dst_sum" ]; then
      unchanged=$((unchanged + 1))
      return 0
    fi
  fi
  current_tmp=$(mktemp "$dest/.${name}.tmp.XXXXXX")
  cp "$src" "$current_tmp"
  chmod 755 "$current_tmp"
  tmp_sum=$(sha256_of "$current_tmp")
  [ "$tmp_sum" = "$src_sum" ] || {
    echo "install-local: SHA-256 mismatch staging $name" >&2
    exit 1
  }
  smoke_check "$name" "$current_tmp" || {
    echo "install-local: smoke check failed for $name ($src)" >&2
    exit 1
  }
  mv -f "$current_tmp" "$target"
  current_tmp=""
  installed=$((installed + 1))
}

ensure_symlink() {
  link_target=$1
  link_path=$2
  if [ "$(readlink "$link_path" 2>/dev/null || true)" != "$link_target" ]; then
    ln -sf "$link_target" "$link_path"
  fi
}

mkdir -p "$dest"
install_one "$bin" clot
ensure_symlink clot "$dest/bloodgate"

if [ $# -ge 2 ] || [ -e "$scan" ]; then
  install_one "$scan" clot-scan
  ensure_symlink clot-scan "$dest/bloodgate-scan"
fi

if [ $# -ge 3 ] || [ -e "$issue" ]; then
  install_one "$issue" clot-issue
fi

echo "install-local: $dest (installed=$installed unchanged=$unchanged, $("$dest/clot" version))"
