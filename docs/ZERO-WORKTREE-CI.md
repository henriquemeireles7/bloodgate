# Check one folder in a shared Git checkout

This Linux example stages a single top-level folder in a private Git index, queues a snapshot and scans it in RAM. It leaves the normal index and branch untouched. The queue is a Bash example built around Clot. It does not merge or publish code.

Use one writer per folder. A private index separates staging, but two people editing the same file can still overwrite each other. Use separate checkouts when edits overlap. Run this in a trusted, ordinary Git checkout with Bash, Git, `flock`, `inotifywait` from inotify-tools, tar, Clot and enough free space in `/dev/shm`.

## Try it in a temporary project

```bash
cd "$(mktemp -d)" && git init -q
mkdir api web
echo 'export const total = 5' > api/sum.ts
echo 'export const name = "demo"' > web/title.ts
git add api web
git -c user.name=Example -c user.email=example@example.invalid commit -qm 'Seed project'
echo 'export const total = 2 + 3' > api/sum.ts
echo 'export const name = "preview"' > web/title.ts
git add web
```

## Enqueue a folder

Paste both function blocks in Bash at the repository root. The private `GIT_INDEX_FILE` starts from `HEAD`. `git add` sees changes, deletions and new files in the chosen folder only. A short `flock` checks the base and publishes a complete job with one rename.

```bash
enqueue() (
  set -euo pipefail
  folder=$1
  [[ $folder =~ ^[a-zA-Z0-9_][a-zA-Z0-9_-]*$ && -d $folder && ! -L $folder ]]
  queue=$(git rev-parse --absolute-git-dir)/folder-ci
  mkdir -p "$queue"
  scratch=$(mktemp -d "$queue/tmp.XXXXXXXX")
  trap 'rm -rf -- "$scratch"' EXIT
  export GIT_INDEX_FILE="$scratch/index"
  base=$(git rev-parse HEAD)
  git read-tree "$base"
  git add -A -- "$folder"
  tree=$(git write-tree)
  printf '%s %s %s\n' "$base" "$tree" "$folder" > "$scratch/job"
  (
    flock -x 9
    [[ $(git rev-parse HEAD) == "$base" ]] || { echo "Base moved. Queue again." >&2; exit 1; }
    mv "$scratch/job" "$queue/$folder-$tree-${scratch##*.}.ready"
  ) 9>"$queue/write.lock"
)
```

## Verify the queued snapshot

A single worker drains existing jobs before waiting for `inotify`. A timeout catches jobs that arrived between the directory scan and the watch. `git archive` expands the folder into a fresh RAM directory. Clot checks the snapshot for suppressed tests, other rule violations and secrets. Jobs move to `.passed` or `.failed` so a failure remains visible. An interrupted worker leaves a `.ready` file for retry.

```bash
verify_jobs() (
  set -euo pipefail
  queue=$(git rev-parse --absolute-git-dir)/folder-ci
  mkdir -p "$queue"
  exec 8>"$queue/worker.lock"
  flock -n 8 || { echo "Worker already running" >&2; exit 1; }
  shopt -s nullglob
  ram=$(mktemp -d /dev/shm/clot.XXXXXXXX)
  trap 'rm -rf -- "$ram"' EXIT
  while :; do
    for job in "$queue"/*.ready; do
      read -r base tree folder < "$job"
      dest=$(mktemp -d "$ram/run.XXXXXXXX")
      if git archive "$tree" -- "$folder" | tar -xf - -C "$dest" &&
         (cd "$dest/$folder" && clot check . --strict && clot secrets .) &&
         [[ $(git rev-parse HEAD) == "$base" ]]; then
        mv "$job" "${job%.ready}.passed"
        echo "PASS $folder $tree"
      else
        mv "$job" "${job%.ready}.failed"
        echo "FAIL $folder $tree (check findings and base)" >&2
        exit 1
      fi
      rm -rf -- "$dest"
    done
    [[ ${1:-} == once ]] && exit 0
    inotifywait -q -t 5 -e moved_to "$queue" || [[ $? == 2 ]]
  done
)
```

## Check isolation and a real failure

```bash
enqueue api
verify_jobs once
git diff --cached --name-only
```

Expect `PASS api` and only `web/title.ts` staged. To demonstrate the anti-cheat rule, run this in the disposable example.

```bash
echo "test.skip('sum', () => {})" > api/sum.test.ts
enqueue api
verify_jobs once
```

Expect `guard/test-tamper` and a nonzero exit. Fix the test and enqueue it again. Run `verify_jobs` without `once` in a second Bash session with the function defined to listen for new jobs.

## Before using this on a team

- This short-lived queue stores Git tree IDs. Drain it before pruning unreachable objects. Retain the snapshots separately for a durable service.
- The example uses folder-local rules and Git archive semantics. Include shared configuration, dependencies and build inputs when your checks rely on them. Review archive exclusions. Add project tests to the check chain before treating it as a release gate.
- For integration, accept only the verified tree against the same base. Reject stale work atomically if the branch moves. Use your existing review and [merge process](GATE-LAND-CI.md).
