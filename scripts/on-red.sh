#!/bin/sh
# clot `ci_on_result` hook. Args: SHA pass|fail SECONDS FAILED_STEPS ci|land|train|bisect [CULPRIT]
# Only a finished red-main bisect does anything: it runs `git config clot.onRedCmd` (or the older
# bloodgate.onRedCmd; per clone, never committed; ours opens a work-board job for the culprit's author)
# with TIP and CULPRIT.
[ "${5:-}" = bisect ] && [ -n "${6:-}" ] || exit 0
cmd=$(git config --get clot.onRedCmd || git config --get bloodgate.onRedCmd) || exit 0
exec sh -c "$cmd" clot-red "$1" "$6"
