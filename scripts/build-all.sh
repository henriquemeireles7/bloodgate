#!/bin/sh
# Build clot, clot-scan and clot-issue: sh scripts/build-all.sh [OUT_DIR] [clot|scan|issue ...]
# With no targets it builds all three at once.
#
# Blood lets one process own a build store at a time; a second one fails with
# "source was superseded by a newer owner". So each target gets its own store
# (BLOOD_DB) and none touches the default store that `blood check` and
# `blood test` use. The stores are kept per checkout, so a rebuild after an edit
# only recompiles what changed (a one-line edit: ~5 s and ~5 CPU-s instead of
# ~40 s and ~150 CPU-s cold). A lock per store keeps two runs from sharing one.
set -eu
out=${1:-build}
[ $# -gt 0 ] && shift
targets=${*:-clot scan issue}
mkdir -p "$out"
# Each store is ~200 MB, so it goes to the disk cache, not a RAM-backed /tmp.
base=${XDG_CACHE_HOME:-$HOME/.cache}/clot-build
root=$(pwd -P)
key=$(printf '%s' "$root" | cksum | cut -d' ' -f1)
dir=$base/$key
mkdir -p "$dir"
printf '%s\n' "$root" >"$dir/origin"
# Drop stores whose checkout is gone, and throwaway stores of older versions.
for d in "$base"/*/; do
  d=${d%/}
  [ -d "$d" ] || continue
  case $d in
  "$base"/run.*) find "$d" -maxdepth 0 -mmin +60 -exec rm -rf {} + || true ;;
  *) [ -f "$d/origin" ] && [ ! -d "$(cat "$d/origin")" ] && rm -rf "$d" || true ;;
  esac
done

run_locked() {
  lockfile=$1; shift
  if command -v flock >/dev/null 2>&1; then
    flock "$lockfile" "$@"
  else
    "$@"
  fi
}

one() { # one TARGET: build it in its own locked store
  case $1 in
  clot) mod=clot.main bin=clot-next opt= ;;
  scan) mod=clot.scan.main bin=clot-scan-next opt= ;;
  # SQLite-bound, so it is built for size: -25%, no measurable cost.
  issue) mod=clot.issue.main bin=clot-issue-next opt="--opt z" ;;
  *) echo "build-all: unknown target $1 (clot, scan or issue)" >&2 && return 2 ;;
  esac
  log=$dir/$1.log
  # shellcheck disable=SC2086
  BLOOD_DB="$dir/$1" run_locked "$dir/$1.lock" blood build "$mod" -o "$out/$bin" $opt 2>"$log" && cat "$log" >&2 && return 0
  cat "$log" >&2
  # A kept store that Blood cannot open is a store fault, not a code error: start it over once.
  grep -q "query engine is unavailable" "$log" || return 1
  echo "build-all: $1 store fault; rebuilding it from scratch" >&2
  # shellcheck disable=SC2086
  run_locked "$dir/$1.lock" sh -c 'd=$1 && shift && rm -rf "$d" && BLOOD_DB="$d" exec "$@"' _ "$dir/$1" blood build "$mod" -o "$out/$bin" $opt
}

pids=
for t in $targets; do
  one "$t" &
  pids="$pids $!"
done
rc=0
for p in $pids; do
  wait "$p" || rc=$?
done
exit "$rc"
