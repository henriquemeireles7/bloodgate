# Issues & Health Pulse

[← Back to README](../README.md)

## Issues: one local tracker for tasks and commits

Agents need a queue of work they can read and claim in milliseconds, without a hosted tracker or a network call. `clot issue` keeps issues, dependencies, claims, comments and an index of landed commits in one SQLite file under the clone's git dir (`.git/clot/issues.db`, written by [bsqlite](https://github.com/anomalyco/blood), SQLite in Blood), shared by every worktree. The idea comes from [beads](https://github.com/steveyegge/beads) and [beads_rust](https://github.com/Dicklesworthstone/beads_rust), and the export is their JSONL format. The tracker ships as its own binary, `clot-issue`, installed next to `clot`, so the SQLite engine (about half the code) stays out of every other command. The release signature check (`clot verify-release`, about 220 KB of SLH-DSA and Ed25519 code) runs there too, because it is needed once per install. `clot` is 4.0 MB instead of 9 MB. It is built with `--opt z` (size first): its commands wait on the disk, not the CPU, so that costs nothing measurable and saves another 1.5 MB.

```sh
clot issue create "Rate-limit the login route" --priority 1 --kind bug --label auth
clot issue create "Add the limiter store" --blocks cl-3f2a     # or: --needs ID, --parent EPIC, --discovered-from ID
clot ready                                  # unblocked work, most urgent first (--json for agents)
clot issue claim                            # takes the top ready issue for this worktree (2 h lease, --lease 30m)
git commit -m 'fix(auth): limit logins'     # prepare-commit-msg adds `Task: <id>` from the claim
clot issue close --reason "limiter on /login"   # prints what became ready
clot issue show cl-3f2a                     # deps both ways, history, and the commits that name it
clot issue log                              # landed commits: sha, CI verdict, task, issues
clot issue prime                            # a short brief for an agent starting a session
clot issue export > issues.jsonl            # beads JSONL, sorted; `clot issue import` reads bd/br exports
```

- **Ready is computed, not stored.** An issue is ready when it is open (or its claim's lease ran out), it is not an epic, and nothing it or its parent needs is still open. `dep add` refuses a loop. `ready` walks the priority index and stops once it has enough, so a pile of blocked work does not slow it down.
- **A claim is one conditional `UPDATE`.** Two agents asking at once get one winner; the loser moves on to the next ready issue. A claim names the worktree, so commits there get `Task: <id>` and `clot issue close` with no id closes the one you hold.
- **A refused command changes nothing.** Each write runs in one transaction, so `update --title X --kind bogus` keeps the old title too. Outside a clone the commands refuse instead of making a `.git` folder; `CLOT_DB` points them at a store anywhere.
- **Commits index themselves.** Every CI verdict (watcher, `land`, `train`) records the commits it covers with their `Task:` trailer and verdict; a passing verdict closes issues named in `Closes:` or `Fixes:`. The signed `ci.jsonl` ledger stays the authority on "is main green".
- **No git spawn, few fsyncs.** The repo root and git config are read natively, the store opens without a whole-file walk, and a commit skips its fsync (WAL with `synchronous=NORMAL`: a power cut can drop the last writes, never the file). On 2,000 issues `clot ready` costs about 9 ms of CPU, `show` 4 ms and the commit hook 4 ms.
- **Private by default.** Nothing leaves the machine: no sync, no push. `CLOT_DB=/path/all.db` points several repos at one file (rows name their repo; `--all` lists across them). `CLOT_ACTOR` names the agent, default `$USER`.

## Work queue: retries, waits, and one log for everything

The same store runs background jobs and boards. A card is in one of five states, and every move between them is one conditional `UPDATE` plus one event row:

| From | Command | To |
|---|---|---|
| open | `claim` | in_progress (holder + lease) |
| in_progress | `beat` | in_progress (lease pushed out, no event) |
| in_progress | `fail`, or `watch --heal` on a dead lease | open (tries + 1), or stopped at `--max-tries` (default 3) |
| open, in_progress | `wait --on EVENT` | waiting |
| waiting | `fire EVENT` | open |
| any but closed | `close --proof SHA` | closed |
| closed, stopped | `reopen` | open (tries back to 0) |

```sh
clot issue create "Nightly export" --max-tries 5
clot issue claim && clot issue beat --lease 10m     # a long job keeps its claim
clot issue fail --reason "S3 timed out"             # back to open, try 1 of 5
clot issue wait --on deploy-done                    # park it until something happens
clot issue fire deploy-done                         # resumes every card waiting on it
clot issue close --proof 3f2a9c1                    # what proves it is done
clot issue watch --heal                             # dead claims become failed tries (exit 1 while any are left)
clot issue stats --since 7d                         # counts, failure rate, lead and cycle time p50/p90
clot issue events --kind failed --limit 20          # the event log, oldest first
clot issue audit                                    # cards that break a rule; exit 1 when any do
```

- **Observability is the event log.** Metrics (`stats`), logs and audit trail (`events`), monitoring (`watch`), self-healing (`watch --heal`) and integrity checks (`audit`) all read the same `events` table, so they cannot disagree. Nothing extra runs in the background.
- **Fast on a big store.** On 2,000 cards and 6,000 events, `stats`, `events` and `audit` each cost 6 to 10 ms of CPU, about 5 ms of which is process start and store open. The event log walks a time index and a kind index instead of sorting, and `audit` judges every card in one scan.
- **Upgrade every binary together.** Stores upgrade in place to schema 3 on first open. An older `clot-issue` can still read them, but it would claim waiting or stopped cards.

## One health view: `clot pulse`

Metrics, logs, audit, events, monitoring and self-healing come from one place. `clot pulse` reads the
records clot already keeps (the CI ledger, the work board's event log and audit, the flaky ledger, the
step cache, the worktrees and the Blood compiler caches) and prints one view, in about 75 ms:

```text
  ci      pass f01834c26b (land, 4 min ago); 7 d: 58 runs, 0 red, p50 87 s; watcher on
  board   0 open, 0 in progress, 0 waiting, 0 stopped, 0 dead; fail rate 0%; cycle p50 55 min; 0 rule breaks
  flaky   no flaky steps
  cache   576 entries, 525.6 MiB
  wt      8 worktrees, 0 older than 3 days
  blood   13 compiler caches, 2 for folders that are gone
ALERT 2 Blood compiler cache(s) for folders that are gone (heal drops them)
clot pulse: 1 alert(s)
```

- Each problem is an alert, and the exit code is 1 while any alert stands, so a cron line or an agent can watch it.
- `clot pulse --heal` fixes what needs no person: it frees dead claims as failed tries, starts the CI watcher, and drops compiler caches of removed folders. Then it reads everything again. A red main, stopped cards and audit breaks stay alerts for a person.
- The CI watcher runs the same heal every 10 minutes, so the repository heals itself while the watcher is on.
- `clot pulse --events 50` is one timeline of CI verdicts and board events, newest first. `--json` works on both.
