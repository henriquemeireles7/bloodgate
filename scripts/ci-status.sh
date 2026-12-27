#!/bin/sh
# bloodgate `ci_on_result` hook: mirror each CI verdict to GitHub as a commit status (context `bloodgate/ci`),
# so the repo page and the README badge show the self-hosted result. Without `gh` or a GitHub origin it does nothing.
# Args from bloodgate: SHA pass|fail SECONDS FAILED_STEPS ci|land|train|bisect [CULPRIT]
# A "bisect" call names the first red commit of a red main; it runs `git config bloodgate.onRedCmd` (per clone,
# never committed: a work-board job for the culprit's author) with TIP and CULPRIT, and posts no status.
# Token: gh's own login, or a file named by `git config bloodgate.statusTokenFile` (a fine-grained token with
# "Commit statuses: write" on this repo). The setting is per clone and never committed.
set -u
sha=$1 result=$2 secs=$3 failed=${4:-} source=${5:-ci} culprit=${6:-}
if [ "$source" = bisect ]; then
  cmd=$(git config --get bloodgate.onRedCmd 2>/dev/null || true)
  [ -n "$cmd" ] && [ -n "$culprit" ] && sh -c "$cmd" bloodgate-red "$sha" "$culprit"
  exit 0
fi
command -v gh >/dev/null 2>&1 || exit 0
url=$(git remote get-url origin 2>/dev/null) || exit 0
repo=$(printf '%s\n' "$url" | sed -E 's#^(https://([^/@]*@)?github\.com/|git@github\.com:|ssh://git@github\.com/)##; s#\.git$##')
case "$repo" in */*) ;; *) exit 0 ;; esac
if [ "$result" = pass ]; then
  state=success desc="passed in ${secs}s (${source})"
else
  state=failure desc="failed: ${failed:-gate} after ${secs}s"
fi
tf=$(git config --get bloodgate.statusTokenFile 2>/dev/null || true)
if [ -n "$tf" ] && [ -r "$tf" ]; then GH_TOKEN=$(cat "$tf"); export GH_TOKEN; fi
gh api -X POST "repos/$repo/statuses/$sha" -f state="$state" -f context=bloodgate/ci -f description="$desc" >/dev/null 2>&1 || true
