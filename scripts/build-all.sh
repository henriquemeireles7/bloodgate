#!/bin/sh
# Build clot, clot-scan and clot-issue at once: sh scripts/build-all.sh [OUT_DIR]
# Blood lets one process own a build store at a time; a second one fails with
# "source was superseded by a newer owner". So each build gets its own throwaway
# store (BLOOD_DB) and none touches the default store that `blood check` and
# `blood test` use. A fresh store builds as fast as the shared one here.
set -eu
out=${1:-build}
mkdir -p "$out"
# Each store is ~150 MB, so it goes to the disk cache, not a RAM-backed /tmp.
base=${XDG_CACHE_HOME:-$HOME/.cache}/clot-build
mkdir -p "$base"
st=$(mktemp -d "$base/run.XXXXXX")
trap 'rm -rf "$st"' EXIT INT TERM
BLOOD_DB="$st/clot" blood build clot.main -o "$out/clot-next" &
a=$!
BLOOD_DB="$st/scan" blood build clot.scan.main -o "$out/clot-scan-next" &
b=$!
# SQLite-bound, so it is built for size: -25%, no measurable cost.
c=0
BLOOD_DB="$st/issue" blood build clot.issue.main -o "$out/clot-issue-next" --opt z || c=$?
ra=0
wait "$a" || ra=$?
rb=0
wait "$b" || rb=$?
[ "$ra" = 0 ] && [ "$rb" = 0 ] && [ "$c" = 0 ]
