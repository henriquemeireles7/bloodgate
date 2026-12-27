#!/bin/sh
# Atomically install locally built clot binaries into CLOT_INSTALL_DIR (default: $HOME/.local/bin).
# Usage: sh scripts/install-local.sh [CLOT_BIN] [SCAN_BIN] [ISSUE_BIN]
set -eu

bin=${1:-./build/clot-next}
scan=${2:-./build/clot-scan-next}
issue=${3:-./build/clot-issue-next}
dest=${CLOT_INSTALL_DIR:-$HOME/.local/bin}

stage_dir=""
tmp_clot=""
tmp_scan=""
tmp_issue=""
tmp_link=""
ver_file=""
cmp_pid_clot=""
cmp_pid_scan=""
cmp_pid_issue=""
pid_clot=""
pid_scan=""
pid_issue=""

kill_bg() {
  for p in "$cmp_pid_clot" "$cmp_pid_scan" "$cmp_pid_issue" "$pid_clot" "$pid_scan" "$pid_issue"; do
    if [ -n "$p" ]; then kill "$p" 2>/dev/null || true; fi
  done
  for p in "$cmp_pid_clot" "$cmp_pid_scan" "$cmp_pid_issue" "$pid_clot" "$pid_scan" "$pid_issue"; do
    if [ -n "$p" ]; then wait "$p" 2>/dev/null || true; fi
  done
  cmp_pid_clot=""; cmp_pid_scan=""; cmp_pid_issue=""
  pid_clot=""; pid_scan=""; pid_issue=""
}

cleanup() {
  kill_bg
  if [ -n "$tmp_clot" ]; then rm -f -- "$tmp_clot"; tmp_clot=""; fi
  if [ -n "$tmp_scan" ]; then rm -f -- "$tmp_scan"; tmp_scan=""; fi
  if [ -n "$tmp_issue" ]; then rm -f -- "$tmp_issue"; tmp_issue=""; fi
  if [ -n "$tmp_link" ]; then rm -f -- "$tmp_link"; tmp_link=""; fi
  if [ -n "$ver_file" ]; then rm -f -- "$ver_file"; ver_file=""; fi
  if [ -n "$stage_dir" ]; then rm -rf -- "$stage_dir"; stage_dir=""; fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

check_source() {
  if [ ! -f "$1" ] || [ ! -r "$1" ] || [ ! -s "$1" ]; then
    echo "install-local: missing, unreadable, or empty binary $1" >&2
    exit 1
  fi
}

check_dest_slot() {
  if [ -d "$1" ] && [ ! -L "$1" ]; then
    echo "install-local: destination path is a directory: $1" >&2
    exit 1
  fi
}

atomic_replace() {
  src_tmp=$1
  dst_path=$2
  if [ -d "$dst_path" ] && [ ! -L "$dst_path" ]; then
    echo "install-local: destination path is a directory: $dst_path" >&2
    return 1
  fi
  if mv -Tf -- "$src_tmp" "$dst_path" 2>/dev/null; then
    return 0
  fi
  # BSD/macOS mv lacks -T: unlink a symlink-to-directory so mv -f never descends into it.
  if [ -L "$dst_path" ] && [ -d "$dst_path" ]; then
    rm -f -- "$dst_path"
  fi
  mv -f -- "$src_tmp" "$dst_path"
}

smoke_check() {
  kind=$1
  path=$2
  case "$kind" in
    clot)
      out=$("$path" version) || return 1
      case "$out" in
        "clot "*)
          if [ -n "$ver_file" ]; then printf '%s\n' "$out" > "$ver_file"; fi
          ;;
        *) return 1 ;;
      esac
      ;;
    clot-scan)
      out=$("$path" --version) || return 1
      case "$out" in "clot-scan "*) ;; *) return 1 ;; esac
      ;;
    clot-issue)
      out=$(CLOT_DB="$stage_dir/issues.db" "$path" ready --json) || return 1
      case "$out" in "["*) ;; *) return 1 ;; esac
      ;;
    *)
      return 1
      ;;
  esac
}

stage_one() {
  src=$1
  name=$2
  tmp_path=$3
  cp -- "$src" "$tmp_path" || return 1
  chmod 755 -- "$tmp_path" || return 1
  cmp -s -- "$src" "$tmp_path" || {
    echo "install-local: byte mismatch staging $name" >&2
    return 1
  }
  smoke_check "$name" "$tmp_path" || {
    echo "install-local: smoke check failed for $name ($src)" >&2
    return 1
  }
}

ensure_symlink() {
  link_target=$1
  link_path=$2
  if [ -L "$link_path" ]; then
    if [ "$(readlink -- "$link_path" 2>/dev/null || true)" = "$link_target" ]; then
      return 0
    fi
  fi
  tmp_link="$dest/.${link_target}.link.$$"
  if [ -e "$tmp_link" ] || [ -L "$tmp_link" ]; then rm -f -- "$tmp_link"; fi
  ln -s -- "$link_target" "$tmp_link"
  atomic_replace "$tmp_link" "$link_path"
  tmp_link=""
}

want_scan=0
if [ $# -ge 2 ] || [ -e "$scan" ] || [ -L "$scan" ]; then want_scan=1; fi
want_issue=0
if [ $# -ge 3 ] || [ -e "$issue" ] || [ -L "$issue" ]; then want_issue=1; fi

check_source "$bin"
if [ "$want_scan" -eq 1 ]; then check_source "$scan"; fi
if [ "$want_issue" -eq 1 ]; then check_source "$issue"; fi

[ -d "$dest" ] || mkdir -p -- "$dest"
check_dest_slot "$dest/clot"
check_dest_slot "$dest/bloodgate"
if [ "$want_scan" -eq 1 ]; then
  check_dest_slot "$dest/clot-scan"
  check_dest_slot "$dest/bloodgate-scan"
fi
if [ "$want_issue" -eq 1 ]; then
  check_dest_slot "$dest/clot-issue"
fi

installed=0
unchanged=0
need_clot=0
need_scan=0
need_issue=0

# Phase 1: check unchanged binaries concurrently via byte-exact cmp -s.
if [ -f "$dest/clot" ] && [ ! -L "$dest/clot" ] && [ -x "$dest/clot" ]; then
  cmp -s -- "$bin" "$dest/clot" 2>/dev/null &
  cmp_pid_clot=$!
else
  need_clot=1
fi

if [ "$want_scan" -eq 1 ]; then
  if [ -f "$dest/clot-scan" ] && [ ! -L "$dest/clot-scan" ] && [ -x "$dest/clot-scan" ]; then
    cmp -s -- "$scan" "$dest/clot-scan" 2>/dev/null &
    cmp_pid_scan=$!
  else
    need_scan=1
  fi
fi

if [ "$want_issue" -eq 1 ]; then
  if [ -f "$dest/clot-issue" ] && [ ! -L "$dest/clot-issue" ] && [ -x "$dest/clot-issue" ]; then
    cmp -s -- "$issue" "$dest/clot-issue" 2>/dev/null &
    cmp_pid_issue=$!
  else
    need_issue=1
  fi
fi

if [ -n "$cmp_pid_clot" ]; then
  if wait "$cmp_pid_clot"; then unchanged=$((unchanged + 1)); else need_clot=1; fi
  cmp_pid_clot=""
fi
if [ -n "$cmp_pid_scan" ]; then
  if wait "$cmp_pid_scan"; then unchanged=$((unchanged + 1)); else need_scan=1; fi
  cmp_pid_scan=""
fi
if [ -n "$cmp_pid_issue" ]; then
  if wait "$cmp_pid_issue"; then unchanged=$((unchanged + 1)); else need_issue=1; fi
  cmp_pid_issue=""
fi

# Phase 2: stage, verify bytes, and smoke-check all changed binaries concurrently.
if [ "$need_clot" -eq 1 ]; then
  tmp_clot=$(mktemp "$dest/.clot.tmp.XXXXXX")
  ver_file="$dest/.clot.ver.$$"
  ( trap - EXIT INT TERM; stage_one "$bin" clot "$tmp_clot" ) &
  pid_clot=$!
fi
if [ "$need_scan" -eq 1 ]; then
  tmp_scan=$(mktemp "$dest/.clot-scan.tmp.XXXXXX")
  ( trap - EXIT INT TERM; stage_one "$scan" clot-scan "$tmp_scan" ) &
  pid_scan=$!
fi
if [ "$need_issue" -eq 1 ]; then
  tmp_issue=$(mktemp "$dest/.clot-issue.tmp.XXXXXX")
  if [ -d /dev/shm ] && [ -w /dev/shm ]; then
    smoke_base=/dev/shm
  else
    smoke_base=${TMPDIR:-/tmp}
  fi
  stage_dir=$(mktemp -d "$smoke_base/clot-install-smoke.XXXXXX")
  ( trap - EXIT INT TERM; stage_one "$issue" clot-issue "$tmp_issue" ) &
  pid_issue=$!
fi

failed=0
if [ -n "$pid_clot" ]; then wait "$pid_clot" || failed=1; pid_clot=""; fi
if [ -n "$pid_scan" ]; then wait "$pid_scan" || failed=1; pid_scan=""; fi
if [ -n "$pid_issue" ]; then wait "$pid_issue" || failed=1; pid_issue=""; fi
if [ "$failed" -ne 0 ]; then exit 1; fi

# Phase 3: all staged binaries verified and smoke-checked; atomically swap into place.
if [ -n "$tmp_clot" ]; then
  atomic_replace "$tmp_clot" "$dest/clot"
  tmp_clot=""
  installed=$((installed + 1))
fi
ensure_symlink clot "$dest/bloodgate"

if [ -n "$tmp_scan" ]; then
  atomic_replace "$tmp_scan" "$dest/clot-scan"
  tmp_scan=""
  installed=$((installed + 1))
fi
if [ "$want_scan" -eq 1 ]; then
  ensure_symlink clot-scan "$dest/bloodgate-scan"
fi

if [ -n "$tmp_issue" ]; then
  atomic_replace "$tmp_issue" "$dest/clot-issue"
  tmp_issue=""
  installed=$((installed + 1))
fi

clot_ver=""
if [ -n "$ver_file" ] && [ -r "$ver_file" ]; then
  IFS= read -r clot_ver < "$ver_file" || clot_ver=""
fi
if [ -z "$clot_ver" ]; then
  clot_ver=$("$dest/clot" version)
fi

echo "install-local: $dest (installed=$installed unchanged=$unchanged, $clot_ver)"
