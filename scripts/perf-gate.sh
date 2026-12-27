#!/bin/sh
# Speed and memory gate on our own tree: median wall time of 7 `check --strict` runs must stay under 100 ms,
# peak RSS under 10 MB, and `check --deep` under 35 MB. These are the numbers the README promises.
set -eu
bin=${1:-./build/bloodgate-next}
[ -x /usr/bin/time ] || { echo "perf-gate: /usr/bin/time missing, skipped"; exit 0; }
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
for _ in 1 2 3 4 5 6 7; do /usr/bin/time -f "%e %M" -a -o "$tmp" "$bin" check . --strict >/dev/null; done
median=$(sort -n "$tmp" | sed -n 4p | cut -d' ' -f1)
rss=$(cut -d' ' -f2 "$tmp" | sort -n | tail -1)
/usr/bin/time -f "%e %M" -o "$tmp" "$bin" check . --deep >/dev/null
deep=$(cut -d' ' -f2 "$tmp")
echo "perf-gate: check median ${median}s, peak ${rss} KB; deep peak ${deep} KB"
awk -v m="$median" -v r="$rss" -v d="$deep" 'BEGIN {
  bad = 0
  if (m > 0.100) { print "perf-gate: check median " m "s is over 0.100s"; bad = 1 }
  if (r > 10240) { print "perf-gate: check peak " r " KB is over 10 MB"; bad = 1 }
  if (d > 35840) { print "perf-gate: deep peak " d " KB is over 35 MB"; bad = 1 }
  exit bad }'
