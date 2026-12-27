<div align="center">

<img src="assets/clot-logo.svg" alt="clot" width="190">

<p><strong>GitHub CI breaks when AI agents ship 100 commits an hour.</strong><br>
The sub-100 ms local gate, anti-cheat linter, warm worktree pool, and serialized merge queue.<br>
Written in <a href="https://blood-lang.org">Blood</a>. No package grants <code>.Net</code>, and the 0.8 MB <code>clot-scan</code> cannot even start a process: the compiler proves both.</p>
<p><em>clot was called bloodgate up to 0.6. The <code>bloodgate</code> command, <code>bloodgate.json</code>, <code>BLOODGATE_*</code> variables and <code>bloodgate-ok:</code> tags all keep working, and state an older version left (<code>.git/bloodgate</code>, <code>~/.cache/bloodgate-wt</code>, the trust key, <code>.bloodgate-wt.env</code>) is still used where it exists.</em></p>

<p>
  <a href="https://github.com/henriquemeireles7/clot/commits/main"><img alt="CI: self-hosted clot" src="https://img.shields.io/badge/CI-self--hosted%20clot-dc1f3a"></a>
  <a href="https://github.com/henriquemeireles7/clot/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/henriquemeireles7/clot?color=dc1f3a&amp;label=release"></a>
  <img alt="Blood 0.0.23" src="https://img.shields.io/badge/Blood-0.0.23-dc1f3a">
  <img alt="No .Net capability" src="https://img.shields.io/badge/.Net%20cap-none-18191b">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-18191b"></a>
</p>

<p>
  <a href="#quickstart">Quickstart</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#what-it-catches">What it catches</a> ·
  <a href="#fast-worktrees-wt">Worktree pool</a> ·
  <a href="#gate-land--ci">Gate, land &amp; CI</a> ·
  <a href="#merge-queue--affected-suites">Merge queue &amp; suites</a> ·
  <a href="#parity-toolkit">Parity toolkit</a> ·
  <a href="#good-to-know">Good to know</a>
</p>

<br>

<img src="assets/demo.svg" alt="clot 0.1.1 scanning 6,607 files in 66.8 ms, opening a warm worktree in 2.6 ms, and hitting a 0.1 ms AVX2 suite receipt" width="820">

</div>

GitHub CI was built for humans opening 3 PRs a day. When 5 to 20 AI coding agents (Claude Code, Codex, Gemini, Cursor) ship commits in parallel on one machine, JS/TS linters and duplicate `node_modules` worktrees eat gigabytes of RAM and push the host into swap.

`clot` replaces the entire hot local gate and worktree layer with one compiled Blood binary:

- **Sub-100 ms full-repo gate.** Scans 6,607 TypeScript files (57.3 MB) in **66.8 ms** using **7.2 MB RAM** (39x faster and 13x less RAM on matched file lists vs. Bun/TS). Run again, it reads only what changed: a signed per-file cache (size, mtime, ctime, inode) replaces each unchanged file's read and scan with one `stat`, and a signed directory cache replaces each unchanged directory's listing with one `stat` (adding, removing or renaming an entry moves its mtime and ctime), which cuts the CPU of a repeat check by about 80% (an edit that puts the old mtime back still moves ctime; a forged or foreign cache is ignored; a new config or clot build starts it empty; `CLOT_NO_SCAN_CACHE=1` turns it off; `--duplication`, `--unused-exports` and `clot-scan` always read every file).
- **AI anti-cheat gate.** Catches agents sneaking in `.skip(`, `.only(`, `xit(`, `t.Skip(`, `#[ignore]`, `@ts-ignore`, `@ts-expect-error`, `eslint-disable`, `oxlint-disable`, `biome-ignore`, or `# noqa` to pass CI.
- **Anti-slop, repo hygiene, secrets & boundaries.** Catches oversized files, junk-drawer filenames, untracked TODOs, debug prints, swallowed `catch {}` blocks, merge-conflict markers, committed `.env`/`.pem` files, hardcoded + Shannon-entropy secrets, oversized binaries, copy-paste duplication (`--duplication`), unused exports (`--unused-exports`), and forbidden `import` layers.
- **Broken repo-path & line-budget gates (`paths`, `loc`, `hash`).** Catches AI-hallucinated or stale quoted file paths across thousands of files in **~48 ms** (`clot paths`), counts exact splitlines budgets (`clot loc`), and computes parallel AVX2 SHA-256 file & tree digests (`clot hash`).
- **Diff blast-radius, protected paths & commit gates.** Blocks runaway edits over N files/lines, guards `payments/`/`auth/`/`.github/workflows/` on all file types, checks `--staged` files in <20 ms, enforces Conventional Commits + required trailers + `--max-chars`, and installs `pre-commit`/`commit-msg`/`pre-push` hooks in one command.
- **Instant warm worktree pool (`clot wt`).** Recycles clean worktrees under OS `flock` in **2.6 ms** on Linux `ext4` (with content-addressed `bun.lock` -> `node_modules` symlink caching for 0 extra dependency bytes) and supports macOS APFS.
- **Serialized merge queue & affected suites (`queue` / `run`).** Runs affected test suites serially, verifies test-count floors so agents cannot delete tests, and reuses AVX2 SHA-256 receipts in **0.1 ms**.
- **Self-hosted gate, land and CI (`gate` / `land` / `ci`).** Declared steps run in parallel waves and are skipped when git says their inputs did not change; `land` rebases, gates, takes one `flock` slot and fast-forwards main; `ci` keeps a per-commit ledger so "is main green" is a file read. clot's own CI is `clot gate`.
- **No network capability, scoped honestly.** No package in [`workspace.blood`](workspace.blood) grants `.Net`, so clot's own code cannot open a socket. The full `clot` binary does hold `.Process`: it runs `git`, and `gate`, `land`, `ci`, `run` and `queue --cmd` run the commands *you* declare. Those commands (`bun install`, a test suite) can use the network; clot cannot vouch for them.
- **`clot-scan`: the scanner with no process access, by proof.** It is built from the [`core`](core/package.blood) and [`scan`](scan/package.blood) packages, whose caps leave out `.Process` and `.Net`. If any code reachable from it could spawn a program or open a socket, `blood check` refuses to build it. Use it where you only want scanning: untrusted PRs, sandboxes, pre-receive hooks.

## Quickstart

### AGENT | TERMINAL

**AGENT** (paste straight into Claude Code, Codex, Gemini, or Cursor):

```text
Install clot from https://github.com/henriquemeireles7/clot, run `clot hooks install .`, and run `clot check . --format json` before every commit.
```

**TERMINAL** (prebuilt binary for Linux x86-64 and macOS Apple Silicon, SHA-256 verified, no Blood/Clang needed):

```sh
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
```

Zero-config check on any repo:

```sh
clot doctor .
clot check .
clot check . --deep --format json
clot setup-agent
```

<details>
<summary>Build from source (Blood 0.0.23 + Clang 16+)</summary>

```sh
git clone https://github.com/henriquemeireles7/clot.git
cd clot
blood check
blood test
blood build clot.main -o build/clot
blood build clot.scan.main -o build/clot-scan
blood build clot.issue.main -o build/clot-issue --opt z # the issue tracker and release check; `clot issue` and `clot verify-release` run it
# or all three at once, rebuilt incrementally after the first run: sh scripts/build-all.sh
./build/clot gate .   # what CI runs: check, test, bandage, build, self-check
```

</details>

## Benchmarks

Measured across 7 rounds on a real 6,607-file (57.32 MB) TypeScript monorepo on 8-core Linux x86-64 (after 5 speed optimization rounds + `ten-rounds` hardening):

| Workload | Files / Size | Wall p50 | Wall Min | CPU | Peak RAM |
|---|---:|---:|---:|---:|---:|
| Baseline JS/TS linter (Bun, v0.1 parity set) | 5,687 files (52.6 MB) | 1,242.0 ms | | 1.75 s | 82.8 MB |
| **`clot check .`** (anti-slop + anti-cheat + hygiene + entropy) | 6,607 files (57.3 MB) | **66.8 ms** | **53.2 ms** | **0.34 s** | **7.2 MB** |
| **`clot check . --duplication`** (O(1) Rabin-Karp) | 6,607 files (57.3 MB) | **122.0 ms** | **101.8 ms** | **0.43 s** | **29.8 MB** |
| **`clot check . --unused-exports`** (zero-alloc u64 pass) | 6,607 files (57.3 MB) | **133.9 ms** | **114.1 ms** | **0.71 s** | **13.8 MB** |
| **`clot check . --deep`** (all rules + dup + unused exports) | 6,607 files (57.3 MB) | **176.7 ms** | **163.9 ms** | **0.85 s** | **33.8 MB** |
| **`clot queue enqueue --dry-run`** (parallel AVX2 SHA-256) | 6,607 files (57.3 MB) | **44.8 ms** | **38.6 ms** | **0.14 s** | **8.1 MB** |
| **`clot wt open`** (warm recycled pool slot, Linux ext4) | isolated checkout | **2.6 ms** | **2.6 ms** | **<0.01 s** | **~4 MB** |

Run the benchmark on your own repo:

```sh
CLOT_BIN=./build/clot bun benchmarks/bench.ts /path/to/your/repo
```

## What it catches

| Rule | Severity | What it catches | Escapable? |
|---|---|---|---|
| `guard/test-tamper` | error | `.skip(`, `.only(`, `xit(`, `xdescribe(`, `t.Skip(`, `#[ignore]`, `@ts-ignore`, `@ts-expect-error`, `eslint-disable`, `oxlint-disable`, `biome-ignore`, `# noqa` | `clot-ok:` |
| `security/hardcoded-secret` | error | PEM private keys, Stripe live keys, GitHub/Slack tokens, AWS `AKIA` keys | **No** |
| `security/high-entropy` | error | Shannon-entropy >= 4.5 secret/token/Bearer values (24 to 128 chars) | `clot-ok:` |
| `hygiene/conflict-marker` | error | Unresolved `<<<<<<<`, `=======`, `>>>>>>>` merge conflict markers | **No** |
| `hygiene/sensitive-file` | error | Committed `.env`, `.env.local`, `.pem`, `.p12`, `.pfx`, `.key`, `id_rsa` (allows `.env.example`) | **No** |
| `hygiene/oversized-binary` | warn | Binary files over `max_binary_bytes` (default 1 MB) | Config |
| `guard/protected-path` | error | Diffs touching `protected_paths` (checked on all git paths, including binaries) | `--allow-protected` |
| `guard/blast-radius-*` | error | Diffs exceeding `max_changed_files` or `max_changed_lines` | Config / CLI |
| `commit/*` | error | Non-conventional subjects, `WIP`/`fixup!` commits, subjects > 100 chars, missing trailers | Config |
| `deslop/swallowed-error` | error | Empty `catch (e) {}` blocks in JS/TS | `clot-ok:` |
| `deslop/untracked-todo` | warn | `TODO`, `FIXME`, `XXX`, `HACK` comments without `#123` / `PROJ-1` / `issues/1` | `clot-ok:` |
| `deslop/debug-output` | warn | `console.debug(`, `breakpoint()`, `pdb.set_trace(`, `console.log("debug"\|"here"\|"xxx")` | `clot-ok:` |
| `deslop/junk-drawer-file` | warn | `util(s)`, `helper(s)`, `misc`, `common`, `stuff` filenames | Config |
| `size/file-lines` | warn | Files over 800 lines (exact LF, CRLF, and Unicode line breaks) | Config (`--max-lines`) |
| `size/function-complexity` | warn | JS/TS/Python functions above `max_function_complexity` (off by default): ESLint `complexity` counts for JS/TS, Ruff `C901` counts for Python | Config (`--max-complexity`) |
| `deslop/duplication` | warn | Copy-pasted 12+ line blocks across files (`--duplication` or `--deep`) | Config (`--dup-lines`) |
| `deslop/unused-export` | warn | Exported functions/types/consts never referenced in another file (`--unused-exports` or `--deep`) | `clot-ok:` |
| `drift/missing-path` | warn | Quoted repo paths naming no tracked file (`clot paths`; test files are skipped unless named in `--files`) | `clot-ok:` |
| Custom `pattern` & `arch` | custom | Literal/case-insensitive rules or forbidden `import`/`require(` layer boundaries in `clot.json` | Configurable |

Inline escapes require a reason of at least 8 characters: `// clot-ok: intentional benchmark fixture` (also accepts `deslop-ok:`).

## Fast Worktrees (`wt`)

Keep a warm pool of clean worktrees with content-addressed `bun.lock` -> `node_modules` symlinks (installed once per lockfile blob SHA, 0 extra bytes per worktree, coordinated via OS `flock`):

```sh
# Pre-warm 4 clean worktrees + shared node_modules cache
clot wt pool . --size 4

# Claim a warm worktree in ~3 ms (instant if SHA matches; resets cleanly if SHA moved)
clot wt open . --name feat-payments --json

# Finish: recycles into the warm pool while it has room (keeps the folder, so build caches stay
# warm), else removes; --recycle / --remove force either. Refuses if dirty, if it holds commits no
# branch, remote or tag has, or if pointed at the main repo root; --force overrides
clot wt finish /path/to/worktree

# Reap stale clean worktrees automatically
clot wt pool . --prune --max-age-min 60
```

## Gate, Land & CI

Declare the steps that must pass before code reaches main once, in `clot.json`. Laptops, `land` and `ci` all run the same list.

```json
{
  "steps": [
    { "id": "types", "cmd": "bun run tsc --noEmit", "inputs": ["src/", "tsconfig.json"] },
    { "id": "test", "cmd": "bun test", "inputs": ["src/", "test/"], "min_tests": 400 },
    { "id": "build", "cmd": "bun run build", "inputs": ["src/"], "outputs": ["dist/index.js"] },
    { "id": "smoke", "cmd": "node dist/index.js --version", "after": ["build"] }
  ]
}
```

- **`inputs`** are git paths. A step that passed on the same content of its inputs (SHA-256 of every tracked file under them, or the whole tree when empty) is not run again. The receipt lives in the git common dir, so every worktree of a clone shares it. A dirty tree never reads or writes receipts.
- **`after`** orders steps; independent steps run in parallel (`--workers N`, default 4). A failed step blocks the steps after it. Chain steps that share one tool's cache or lock (Blood syncs edited sources into its build cache, and two commands syncing at once fail with "source was superseded". clot gives each `blood build` its own store per checkout (`BLOOD_DB`, see `scripts/build-all.sh`), so the builds run beside `blood test` and a rebuild after an edit takes seconds.) A step starts as soon as its own `after` steps finish; it does not wait for unrelated slow steps.
- **`min_tests`** refuses a pass when the suite shrank below the floor; **`outputs`** must exist after a pass.

```sh
clot gate .                     # all steps; --only test,types; --changed origin/main; --no-receipts; --json
clot land .                     # rebase on origin/main, gate, take the slot, fast-forward push
clot land . --allow-red         # the fix-forward when CI recorded main red
clot ci run .                   # gate the origin/main tip in its own worktree, append to the ledger
clot ci watch . --interval 15   # keep doing that for every new tip
clot ci alive . --start         # is a watcher running? start one in the background if not
clot ci status .                # exit 0 green, 1 red, 3 never ran
clot ci latest-green .          # newest green first-parent commit: what to deploy
```

`land` runs the gate *before* taking the slot, so many agents pre-flight in parallel. Inside the slot it makes no network call before the push: when a land from another worktree of the same clone moved main, it rebases and re-gates, and unaffected steps come back from receipts. A push that another clone beat is refused by the remote and goes round again from a fresh fetch (`--tries N`, then exit 4). After a full gate the push skips the pre-push hook, which would only repeat it; a partial `--only` gate keeps it. The merge train pushes from the repo root, so it never runs that hook either: the hook would check the root's working tree, not the tip being pushed. Every attempt is one line in `<git-common-dir>/clot/lands.jsonl`; CI verdicts go to `ci.jsonl` next to it.

**Tip: reuse the SSH connection.** Most of the time `land` spends in the slot is the SSH handshake of the push. Add `-o ControlMaster=auto -o ControlPath=~/.ssh/cm/%C -o ControlPersist=120` to `core.sshCommand` (after `mkdir -m 700 ~/.ssh/cm`) and later pushes reuse it: about 1.7 s down to 0.6 s here, and the key exchange is still the post-quantum one.

**Each commit is tested once.** A full-gate `land` already ran every step on the exact commit it pushed, so it records that commit green in `ci.jsonl` and the watcher skips it. The watcher only runs commits that reached main some other way, such as a plain `git push` or a partial `--only` gate.

- **One watcher per clone.** `ci watch` holds `ci-watch.lock`; a second one exits 3. `ci alive --start` runs it under a restart loop, detached, logging to `ci-watch.log`.
- **Upgrades hand over.** When the clot binary changes on disk, the watcher exits and the loop starts the new one.
- **`ci_autostart: true`** in `clot.json` makes every `land` start the watcher when none runs, so it self-heals without cron.
- **`ci_on_result`** is a shell hook run after each verdict with `$1` sha, `$2` pass|fail, `$3` seconds, `$4` failed steps, `$5` ci|land|train|bisect, `$6` the culprit of a bisect. To pass them on to a script, write `"sh my-hook.sh \"$@\""`. A failing hook never changes the verdict.
- **Red main is traced.** When the watcher sees a red tip it bisects the first-parent commits since the newest green one, then runs the first red commit again so a flaky step is not blamed. The verdict goes to `bisect.jsonl` and to the hook (`$5` = bisect). With **`ci_revert_red: true`** it also lands `git revert <culprit>` through the merge train, so the gate proves main is green again.

### The agent loop: task, commit, queue

```sh
git config clot.taskCmd 'my-board current-task'   # per clone: prints the job in hand
clot hooks install .           # prepare-commit-msg adds `Task: <job>`, commit-msg checks the rules
git commit -m 'feat: x' -m 'Why: ...'
clot submit                    # queue this branch; the CI watcher lands it, so the agent moves on
clot submit --wait             # or follow it to landed / failed (exit 0 / 1)
clot submit --status           # the queue and recent verdicts
clot changelog v0.5.0..HEAD    # release notes from Conventional Commit subjects
```

- **Task trailers fill themselves.** `prepare-commit-msg` adds `Task: <id>` from `$CLOT_TASK` or the first line `git config clot.taskCmd` prints (5 s cap), before any `Co-authored-by:` line. It never blocks a commit; `CLOT_SKIP_PREPARE=1` turns it off. `git config clot.taskTrailer Ticket` renames the key.
- **`--no-verify` does not get past the rules.** With `commit_rules.land_check: true`, `land`, `train` and `submit` check every commit they would push against the target branch's own rules (`required_trailers`, `commit_rules.ticket`, `commit_rules.max_chars`, ...) and refuse with the commit and the reason.
- **`submit` is the merge queue.** It checks the commits, pins the head under `refs/bloodgate/submit/`, and makes sure the watcher runs. On its next tick (it wakes within 0.1 s of a submit) the watcher puts every queued branch on one train: one gate for all of them, a red batch halved until the bad branch is found, a green tip recorded in `ci.jsonl` as source `train`.

### What makes a cached pass trustworthy

A cache that skips work is only as good as its proof that the work was done. clot signs that proof.

- **Signed receipts.** Each receipt carries an HMAC-SHA-256 tag under a 256-bit machine key in `~/.local/state/clot/trust.key` (mode 0600, outside every repo; `CLOT_KEY_FILE` moves it). The tag covers the receipt's own key, time, test count and output digest, so an edited test count, a hand-written receipt or one copied from another step is ignored and the step runs.
- **Outputs are hashed, not just found.** A cached step needs outputs that hash to the digest its receipt signed. A stale or swapped binary is replaced from the cache, never trusted in place.
- **Verified restores.** Each cache entry has a signed SHA-256 manifest. A restore that does not hash back to it is deleted and the step runs.
- **Signed CI ledger.** Every `ci.jsonl` line is tagged the same way. An unsigned or edited "pass" is ignored, so it cannot turn main green or unlock a release.
- **Spot audits.** `--audit 5` (or `"audit_pct": 5`) re-runs 5% of receipt hits. A hit that no longer passes fails the gate, loses its receipt and cache entry, and is logged in `audit.jsonl`.
- **Hash-only, so post-quantum.** Fingerprints are clot's own SHA-256 of file contents, not git's SHA-1 object ids, and the tags are HMAC-SHA-256. A quantum computer leaves both with 128-bit security.
- **The honest limit.** Any process running as your OS user can read the key. This stops agents and scripts from faking passes through the repo and catches corruption. It does not stop someone who already runs code as you. For that boundary, run the CI watcher as its own OS user.

### Signed, post-quantum releases

Every release's `SHA256SUMS` is signed twice on the maintainer's own machine, where the private keys stay: once with **SLH-DSA-SHAKE-128s** (FIPS 205, built only from hashes, so a quantum computer does not break it) and once with **Ed25519**. Both must verify.

- **`install.sh` checks both** with OpenSSL 3.5+ when one is installed (macOS: `brew install openssl`), else with a clot already on the machine. A bad signature always stops the install, and so does a release whose signatures are missing, so nobody can strip them off a download. The tags made before signing (v0.1.0 to v0.5.0) install only when their `SHA256SUMS` matches a hash pinned in `install.sh`. `CLOT_REQUIRE_SIG=1` also refuses when nothing on the machine can check signatures.
- **`clot verify-release DIR`** checks a downloaded release with its own SLH-DSA verifier, written in Blood and tested against OpenSSL, and the public keys compiled into it. It then checks every file in the folder against the signed `SHA256SUMS`, and fails if none of the listed files is there.
- **Public keys** are in [`keys/`](keys), in `install.sh` and in [`src/release_sig.blood`](src/release_sig.blood). Maintainers sign with [`scripts/sign-release.sh`](scripts/sign-release.sh).
- **What stays classical, honestly.** GitHub's TLS certificates, SSH host keys and git's SHA-1 object ids are GitHub's to change. A quantum attacker who could forge those still cannot forge a release that passes both signatures. Pushes over SSH already agree keys with ML-KEM (`mlkem768x25519-sha256`).

### How clot tests and releases itself

clot runs no GitHub Actions. Its own `clot.json` is the CI: it checks that no package asks for `.Net`, runs `blood check`, the test suite (with a floor of 250 tests), `bandage`, both builds, a strict self-check, a speed and memory gate (median `check` under 100 ms, under 10 MB, `--deep` under 35 MB), and an offline installer test that also proves a tampered download, a bad signature or a stripped one is refused.

- **Landing:** `clot land` on our server runs the gate and pushes. The watcher covers anything else that reaches main.
- **GitHub is a mirror:** we push there for discovery and backup only, so there are no Actions, checks or statuses. Verdicts live in the signed ledger `.git/clot/ci.jsonl` (`clot ci status`). `ci_on_result` runs [`scripts/on-red.sh`](scripts/on-red.sh), which only acts on a red-main bisect.
- **Releases:** [`scripts/release.sh`](scripts/release.sh) builds a tag only when our CI passed it. It builds Linux x86-64 natively and cross-builds macOS arm64 with zig ([`scripts/zig-cc-macos.sh`](scripts/zig-cc-macos.sh)), stops for `SHA256SUMS` to be signed on the maintainer machine, checks both signatures with the tag's own binary, uploads a signed draft, and installs it through `install.sh` with signatures required. After a smoke test on a real Mac, `--publish` makes it the latest release.
- **Forks:** pull requests from forks get no automatic CI, so the server never runs untrusted code. A maintainer runs `clot ci run --sha <commit>` after reading the change.

On clot itself, a cold `clot gate .` (check, 250 tests, bandage, both builds, self-check, perf, installer) takes about 30 s of wall time on 8 cores; the same tree again takes about 10 ms.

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

### Work queue: retries, waits, and one log for everything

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

### One health view: `clot pulse`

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


## Merge Queue & Affected Suites

```sh
# Install pre-commit, prepare-commit-msg, commit-msg, and pre-push git hooks (backs up existing hooks)
clot hooks install .

# Validate a commit message and required trailers
clot commit-msg .git/COMMIT_EDITMSG

# Run only affected test suites, enforce test-count floors, and reuse 0.1 ms AVX2 receipts
clot run . --changed origin/main --json

# Enqueue agent branches into the flock-serialized local merge queue
clot queue enqueue . --branch feat/payments --cmd "bun test"
clot queue run .
clot queue status . --json
```

### Test files cached by what they actually read (`clot test`)

`clot test` runs each test file on its own and, on Linux, under `strace`. The trace says which files the run read,
which directories it listed and which paths it probed and found missing. A pass becomes a signed receipt with those paths
and their states. Next time, if every one still holds, the file's JUnit result is replayed in about a millisecond.

```sh
clot test --files-from suite.txt --junit report.xml                  # bun test by default, 8 workers
clot test tests/a.test.ts --run 'vitest run {file} --reporter=junit --outputFile={junit}'
clot test --files-from suite.txt --shadow                             # run everything anyway; flags any hit that would have lied
```

What keeps a hit honest:
- Only passes are cached. A run that writes inside the repository, or whose trace cannot be resolved, is never cached.
- A dependency changed in the 2 seconds before its run started is not trusted (the racy-clean rule git uses).
- `--key FILE`, `--key-cmd CMD` and `--key-env NAME` add inputs a trace cannot see, such as a toolchain version.
- System paths (/usr, /etc, /proc, temp dirs) and `node_modules` are left out; `--ignore PATH` adds more, `--trace never` turns caching off.
- A file that fails to cache is not traced again for its next 10 misses, so a test that can never be cached stops paying for the trace.

A test runner that sends work to another machine hides those reads from the trace, so trace the local run.

### Blood scripts that start in milliseconds (`clot x`)

`clot x` runs a one-file Blood script from a build cached by its source and the compiler's identity. A cached run
starts the binary straight away, with no compiler process in between; the first run, or any edit, builds once.

```sh
clot x tools/report.blood --since 7d     # flags before the script are clot's, the rest are the script's
clot x --where tools/report.blood        # build if needed, print the cached binary's path
clot x --dev --rebuild tools/report.blood
```

Make a script executable with `#!/usr/bin/env -S clot x` as its first line. A script that does not build is handed
to `blood run`, so its errors point at your file. The cache lives in `$XDG_CACHE_HOME/clot/x` (`CLOT_CACHE_DIR`
moves it, `CLOT_BLOOD` picks the compiler). On this server, a cached hello world took 4 ms with `clot x`, 11-19 ms
with `blood run` and 19-24 ms for `bun -e 1`.

## Parity Toolkit

The jobs teams usually spread over `act`, pre-commit/lefthook, Turborepo/Nx, gitleaks, Semgrep, a lint runner and a merge queue, in the same binary and with the same zero-network rule. Each command takes `--json`, and the finding commands also take `--sarif`.

```sh
# GitHub Actions on this machine: needs order, matrix, if:, GITHUB_ENV/OUTPUT, containers when docker/podman exist
clot act --list
clot act --workflow ci --job test --event push
clot act --ref refs/tags/v1.2.0 --base main --var region=eu --var-file .vars
clot act schedule                     # every on.schedule cron and its next fire time (UTC)

# Your existing .pre-commit-config.yaml or lefthook.yml, run on the staged snapshot
clot hooks run pre-commit            # --all-files, --no-fix, --no-stash, --jobs N
clot hooks list

# Workspace graph and affected packages (package.json, pnpm, tsconfig references, workspace.blood)
clot graph --dot
clot affected --changed origin/main --run "bun test"
clot cache log test                  # replay the log of a cached gate step

# Secrets: gitleaks-level rule pack, entropy, git history, baseline and .gitleaksignore
clot secrets                         # --staged, --changed, PATHS
clot secrets --history --since v0.2.0 --update-baseline
clot secrets --config .gitleaks.toml --max-decode-depth 3 --max-archive-depth 2
clot secrets --verify                # runs your own checker per secret; clot stays offline

# Structural rules: Semgrep-style patterns with $X metavariables and ... ellipses
clot rules --pattern 'eval(...)' --lang ts
clot rules list

# The repo's own linters (eslint, oxlint, biome, tsc, ruff), changed files, one finding format
clot lint                            # --all-files, --tool oxlint,tsc, --fix, --no-cache
clot lint list

# Pinned tool versions against what is installed, offline (.tool-versions, mise.toml, .nvmrc, .python-version, rust-toolchain, go.mod, package.json engines)
clot tools check                     # exit 1 on a mismatch or a missing tool; tools list shows the pins

# Diff coverage: the share of changed lines the tests ran (lcov or Cobertura report)
clot coverage diff --lcov coverage/lcov.info --min 80   # --cobertura coverage.xml, --base REF

# Worktrees for many agents: own ports + .env, listing, safe cleanup, copy-on-write outputs
clot wt env . --owner claude-1 --task payments && set -a && . ./.clot-wt.env && set +a
clot wt list
clot wt gc --max-age-h 24 --dry-run
clot wt cow                          # node_modules, dist, ... from the main worktree

# Merge train: gate branches together, bisect a red batch, fast-forward the green ones
clot train feat/a feat/b feat/c --batch 4
clot train feat/a feat/b --predict      # which queued branches clash (git merge-tree), lands nothing
clot queue approve feat/a --by alice

# Stacked branches: each one on top of the last, restacked and landed in order
clot stack new feat/part-2            # --parent feat/part-1
clot stack list
clot stack restack                    # after a parent moved: rebase --onto, parents first
clot stack land                       # the current branch and the ones under it, through the train

# Workflows: lint them, re-run only what failed, real services: containers
clot act lint                         # keys, expressions, contexts, needs cycles, unpinned actions
clot act --failed                     # failed jobs from the last run plus their dependents

# Hooks: move off pre-commit, lefthook or husky, see which job is slow
clot hooks migrate --dry-run
clot hooks stats
clot branch-check                     # branch_rules: naming pattern, protected names, length

# Tasks across workspace packages, cached by inputs, ^build runs dependencies first (Turborepo-style)
clot task build test --affected --explain
clot task build --filter '...[origin/main]' --filter '!docs'   # changed since main, plus dependents
clot task web#build --only -- --minify   # one package's task, no deps, extra args to the script
clot task test --fail-fast --summarize   # stop on the first failure; run JSON under the state dir
clot task build --graph --mermaid        # the task graph (dot without --mermaid); runs nothing
clot task test --watch                   # run again whenever an input file changes
clot ls --filter 'web...'                # packages, dirs, dependencies and tasks
clot prune web --docker --out out        # web + its workspace deps + root files: out/json, out/full
clot boundaries                          # imports that leave their package or skip package.json

# Copy-paste by tokens (formatting-proof), and structural rules that repair
clot dup --renamed --threshold 3      # also matches renamed variables; fails over 3%
clot rules --fix --dry-run

# Many agents at once: clashing edits, their own database, a disk budget
clot wt conflicts                     # same file or same lines changed in two worktrees
clot wt env --isolate-db              # DATABASE_URL, REDIS_URL, ... get this worktree's own db
clot wt gc --max-disk 20G --dry-run   # removes the oldest clean worktrees until under budget

# Flaky steps: retried, ranked, quarantined while being fixed
clot flaky                            # --window 50, flaky clear

# Workflows with inputs, an event payload and secrets that never reach the logs
clot act --input env=prod --eventpath event.json --secret-file .secrets

# Lint only what you changed, or freeze today's findings and fail only on new ones
clot lint --new-only                  # findings on changed lines only (--staged in pre-commit)
clot lint --update-baseline && clot lint --baseline lint-baseline.json
clot hooks doctor                     # why a hook did not run

# Caches: what they hold and how to trim them; diffs from the last green CI run
clot cache stats
clot cache prune --max-size 2G --max-age-d 30 --dry-run
clot affected --base last-green --run "bun test"

# Many agents: save work without stash, claim paths, keep every branch current
clot wt checkpoint --message "before refactor" && clot wt restore latest
clot wt lease src/api --owner claude-1 --note "auth rewrite"   # --list, --release
clot wt sync --dry-run                # rebase clean worktrees that are behind origin/main

# Worktree shapes and upkeep (git's own worktree features, kept in step with the pool)
clot wt open . --name fix --branch fix/login     # on a new branch (default: detached)
clot wt open . --name docs --sparse docs,site    # only these folders; --no-checkout for none
clot wt lock <path> --reason "long build" && clot wt unlock <path>   # gc and pool prune skip locked
clot wt move <from> <to> && clot wt repair <path>
clot wt orphans --apply              # pool folders git forgot, stale .git/*.lock files
clot wt config core.hooksPath .githooks --path <worktree>   # one worktree only

# Gate: why each step ran, and how it has done lately
clot gate --explain
clot gate --stats

# Merge queue: jump the line, leave it, and see when you land
clot submit --priority high
clot submit --cancel
clot submit --status                  # position and ETA from recent train times

# Merge queue: speculative windows, partitions, merge methods, a freeze
clot train feat/a feat/b feat/c feat/d --parallel 4   # four stacked tips gated side by side
clot train feat/a --merge-method squash                # rebase (default) | squash | merge
clot submit --merge-method merge
clot queue pause --reason release --for 2h            # --allow-high keeps the hotfix lane open
clot queue resume
```

- **`act --input`** fills `inputs.*` and `github.event.inputs.*` (defaults come from the workflow's `workflow_dispatch` inputs) and switches the event to `workflow_dispatch`. **`--eventpath`** loads a JSON payload into `github.event.*` and `$GITHUB_EVENT_PATH`. **`--secret-file`** reads `NAME=value` lines and is then the only source of `secrets.*`: every secret value, and anything a step prints with `::add-mask::`, shows as `***` in logs, tails and the JSON report (values of 2+ characters). Without it, act keeps mapping your environment to `secrets.*`, unmasked.
- **Reusable workflows:** a job with `uses: ./.github/workflows/x.yml` runs that workflow's jobs in its place (named `caller / job`), with its `with:` as inputs and only the secrets it maps (or all of them with `secrets: inherit`). A job that `needs:` the caller waits for all of them. Its `on.workflow_call.outputs` come back as `needs.<caller>.outputs.*`. A remote reusable workflow needs the network and is skipped.
- **`act`** runs `run:` steps natively. `actions/checkout`, `upload-artifact`/`download-artifact` and `setup-node`/`python`/`go`/`java` have local stand-ins; any other remote `uses:` step is reported as skipped, never fetched. Local actions run as composite (with their own `steps.*` and `inputs.*`, outputs passed back), node (`pre`, `main`, `post` with `pre-if`/`post-if` and `STATE_*`) or docker actions.
- **`actions/cache`** (and `cache/restore`, `cache/save`) keeps caches in the state dir: exact `key` hit, then the newest `restore-keys` prefix match, `cache-hit` output, saved after the job only on a miss. **`hashFiles()`** hashes the matching files (globs, `!` excludes) as GitHub does, so keys match between runs.
- **Workflow commands:** `::error`/`::warning`/`::notice` with `file`, `line` and `title` show up as annotations in the report, `$GITHUB_STEP_SUMMARY` as the job summary, plus `::group::`, `::add-mask::`, `::stop-commands::` and `$GITHUB_STATE`.
- **Matrix and concurrency:** `include`/`exclude`, `fail-fast` (a failed matrix job cancels its siblings, on by default), `max-parallel`, `continue-on-error`, and `concurrency:` groups on workflows and jobs (`cancel-in-progress` cancels the older run, across terminals, under a file lock).
- **Events and filters:** `--ref` and `--base` set the branch, tag or pull-request base that `branches`, `tags` and `paths` filters see (GitHub glob rules: `*`, `**`, `?`, `+`, `[a-z]`, `!` negation). `--var NAME=value` and `--var-file` fill `vars.*`. `run-name`, `environment` and expression functions such as `fromJSON`, `toJSON`, `format`, `join`, `contains` and `startsWith` are evaluated.
- **`on: schedule`** crons follow POSIX rules (when both day fields are set, either one fires; names such as `MON` and `JAN`; `7` is Sunday). **`on: workflow_run`** runs after the named workflows finish, with `types` and `branches` filters and `github.event.workflow_run.conclusion`, up to 3 levels, as on GitHub. With `"ci_workflows": true` in `clot.json`, the CI watcher runs push workflows on each new tip, fires due crons (catching up at most the last 60 minutes after downtime), and a failing workflow job turns that commit red.
- **Containers:** with docker or podman on PATH, `container:` starts the image once per job with the work tree mounted at the same path, and every `run:` step runs inside it (bash when the image has it, else sh). With `services:`, the job gets its own network, so the job container reaches `postgres:5432` by service id. `uses: docker://image` steps and local Docker actions (an image or a Dockerfile) run with `INPUT_*`, `args` and `entrypoint`. Without an engine, or with `--no-services`, the job runs here and the report says so.
- **Remote runners:** `"act_runners": [{ "labels": ["macos", "arm64"], "exec": "ssh mac" }]` in `clot.json` sends a job whose `runs-on` labels all match (plus the implicit `self-hosted`) to that machine. clot copies the work tree there with tar over `exec`, runs `clot act remote-job` with a job ticket on stdin (only the secrets the job names), and brings back the result, outputs, log and summary. `exec` is your own command (`ssh host`, `sh -c` for this machine); clot itself opens no connection, and `clot` must be installed on the runner.
- **`hooks run`** saves unstaged edits to a patch, runs fixers one at a time and checkers in parallel, then puts the patch back. If the patch conflicts, it keeps the file and prints its path, so no edit is lost. Hooks from remote pre-commit repos run through built-in stand-ins for 28 of the pre-commit-hooks ids, with upstream's flags, file filters and messages: text fixers (`trailing-whitespace`, `end-of-file-fixer`, `mixed-line-ending`, `fix-byte-order-marker`, `file-contents-sorter`, `pretty-format-json`), format checks (`check-json`, `check-yaml`, `check-toml`, `check-xml`), Python checks (`debug-statements`, `check-docstring-first`, `name-tests-test`), git checks (`check-added-large-files`, `check-case-conflict`, `check-executables-have-shebangs`, `check-shebang-scripts-are-executable`, `check-symlinks`, `destroyed-symlinks`, `forbid-new-submodules`, `forbid-submodules`, `no-commit-to-branch`) and the rest (`check-merge-conflict`, `detect-private-key`, `detect-aws-credentials`, `check-byte-order-marker`, `check-illegal-windows-names`, `check-vcs-permalinks`). `check-yaml` checks structure (indentation, duplicate keys, aliases, tags, flow brackets, documents) rather than building values; `pretty-format-json` keeps numbers longer than 15 digits as written. As upstream, `check-merge-conflict` looks only while a merge or rebase is under way (or with `--assume-in-merge`), and `detect-private-key` matches only the exact key headers, so code or docs that mention keys pass. Read-only stand-ins share one pass over the files, so each file is read once. A remote hook without a stand-in (for example `check-ast`, `requirements-txt-fixer`, `double-quote-string-fixer`) is reported as "needs network" and is not run.
- **`affected`** marks the packages under the changed files plus everything that depends on them. A root lockfile or shared manifest marks every package. `--run` runs a command in each one, in dependency waves, and a failure blocks only its dependents.
- **`secrets`** skips placeholders, code expressions and test fixtures in its generic entropy, JWT and Stripe test-key rules. Other known-format tokens (cloud keys, GitHub/Slack tokens, live Stripe keys, private keys) still fire everywhere.
- **`secrets` and gitleaks configs:** 226 built-in rules, most of them gitleaks' own. An existing `.gitleaks.toml` (or `$GITLEAKS_CONFIG`, or `--config`) is read as-is: `[[rules]]` with `regex`, `secretGroup`, `entropy`, `keywords`, `path`; per-rule and global `[[allowlists]]` (`regexes` with `regexTarget`, `paths`, `stopwords`, `commits`, `condition = "AND"`, `targetRules`); and `[extend]` with `useDefault`, `path` and `disabledRules`. As in gitleaks, a file with rules and no `useDefault = true` replaces the built-in pack. Composite rules use `[[rules.required]]` (`withinLines`, `withinColumns`) and `skipReport = true` for parts that only feed another rule. The same fields go in `clot.json` under `secrets` (`rules`, `allowlists`, `disabled_rules`, `use_default`); a rule there with a built-in id changes only the fields it sets. A rule with only a `path` reports the file itself.
- **`secrets` decoding and archives:** base64, hex and `%XX` runs that decode to printable text are scanned again, layer by layer, up to `max_decode_depth` (default 5, `0` = off); a finding says the depth it came from, and a secret already visible is not reported twice. zip (stored and deflate), jar/whl/docx-style zips, tar and gzip/tgz files are opened and their members scanned as `archive!member`, archives inside archives down to `max_archive_depth` (default 2). Archives over 64 MB, members over 4 MB, encrypted and zip64 entries are skipped, and one file unpacks at most 64 MB in total across all its nesting levels (sizes in archive headers are not trusted). Archives are opened in work-tree scans, not in `--staged` or `--history`. Text files of any size are scanned (over 4 MB in pieces cut at line ends, never inside a line, with the file's own line numbers), long lines included; only the `generic-high-entropy` guess skips lines over 4 KB, which are mostly minified code. A folder that is not a git repository is walked whole (`.git` folders left out), and a folder or file named on the command line that does not exist is an error (exit 2), not a pass.
- **`secrets --verify`** never goes online itself: it runs the command you set (`secrets.verify` in `clot.json`, or a rule's own `verify`) once per distinct secret, with `$CLOT_SECRET`, `$CLOT_SECRET_RULE`, `$CLOT_SECRET_FILE` and `$CLOT_SECRET_LINE` set. Exit 0 tags the finding `verified: live`, exit 1 `inactive`, anything else (or a 10 s timeout) `verify error`. `--only-verified` keeps only the live findings and counts the rest as `not live`.
- **`rules`** reads `structural_rules` from `clot.json` and Semgrep YAML files listed in `semgrep_rule_files`. A rule that uses a Semgrep feature clot does not support, such as `pattern-inside` or more than one positive pattern, is skipped and listed with the reason. It is never half-applied. Silence one hit with `nosemgrep` or `clot-ok:` on the line or the line above.
- **`lint`** finds each linter by its config file and its binary in `node_modules/.bin` or `.venv/bin`, and it never installs anything. It caches results by the content of the files and config, so an unchanged tree returns in about 0.1 s. A linter that crashes or is missing shows up as a `tool-failed` finding; it does not count as a pass. Any other linter joins through `lint_tools`: `parser` is `gnu` (`file:line:col: message`), `tsc`, `github` (`::error file=...`), `eslint-json`, `sarif` (SARIF 2.1.0 on stdout, as semgrep, CodeQL, bandit, hadolint and tflint print), `checkstyle` (checkstyle XML, as ktlint, detekt, phpcs and swiftlint print), or `regex` with a `pattern` whose named groups `file`, `line`, `col`, `severity`, `rule` and `message` pick out each finding.
- **`tools check`** reads the versions a repo pins (`.tool-versions`, `mise.toml`, `.nvmrc`, `.node-version`, `.python-version`, `.ruby-version`, `.terraform-version`, `.bun-version`, `.java-version`, `rust-toolchain(.toml)`, the `go` and `toolchain` lines of `go.mod`, and `package.json` `engines` and `packageManager`) and runs each tool's version command once in the repo root, so asdf and mise shims, nvm and rustup answer as they would there. A version or its prefix (`20` matches 20.11.1), npm ranges (`^`, `~`, `>=`, `x`, `-`, `||`) and go.mod minimums are compared; `lts/*`, `stable` and other aliases only need the tool to be installed. It never downloads: `GOTOOLCHAIN=local`, corepack, rustup and mise network switches are set off for the probe. A mismatch or a missing tool exits 1 with the install command to run, so it fits as a gate step.
- **`coverage diff`** reads an lcov tracefile (jest, vitest, bun, c8, nyc, gcov, cargo-llvm-cov) or a Cobertura XML report (coverage.py, JaCoCo converters, go-cobertura) and counts only the lines added since the base (`git diff -U0` against the merge base, the working tree and untracked files included) that the report instruments. It prints each file's share and its uncovered line ranges, lists changed files the report never mentions, and exits 1 under `--min` (default 80). Paths are matched relative to the repo, the report's `<source>` dirs, or the report's own package. `diff_coverage: { "report": "web/coverage/lcov.info", "min": 85 }` in clot.json sets the defaults.
- **`train`** reads the policy of the target branch (`queue_policies`: required steps, test floor, review paths, CODEOWNERS) from the target branch, never from the branch under test. Before it gates, it merges every pair of queued branches in memory and lands the ones that clash with the fewest others first (`--no-reorder` keeps queue order). A branch that contains an earlier car's commits, such as a stacked one, lands only its own.
- **`stack`** keeps each branch's parent in git config (`branch.NAME.bgParent`), so plain git keeps working. `restack` replays only a branch's own commits onto its parent's new tip. A branch checked out in a worktree with uncommitted changes is skipped, not touched. After `stack land`, the children move onto the trunk; run `stack restack` to rebase them.
- **Flaky steps:** a step with `"retries": 2` that fails is run again; a later pass is reported as `flaky` and still passes. `"quarantine": true` reports a failing step without failing the gate, but a `queue_policies` entry that requires the step still blocks. Every run is appended to `flaky.jsonl` in the state dir; `clot flaky` ranks steps by flake rate.
- **`act lint`** exits 1 on errors (`--strict` also on warnings). **`act --failed`** reads the last run from the act ledger. **`services:`** start with docker or podman when one is installed, wait for their health check, and are always removed; without either, the job runs without them and the report says so.
- **`hooks migrate`** writes your existing hooks into `hook_jobs` in `clot.json`. Remote pre-commit hooks without a built-in stand-in are listed, not dropped silently. `hooks run --jobs auto` starts the slowest jobs first, from the timings `hooks stats` shows.
- **`task`** reads `tasks` from `clot.json`. A task's key hashes its command, input files, `env` values, root lockfiles and its dependencies' keys. A hit restores `outputs` copy-on-write and replays the log. `--explain` names the file or dependency that caused each miss.
- **`dup`** hashes tokens, not lines, so reformatting does not hide a copy. `--renamed` also folds names and literals. Minified and generated files are skipped. A first pass keeps only windows that occur twice, so a 9-million-token repo needs about 120 MB, not 330 MB.
- **`rules --fix`** applies a rule's `fix` template (`$X` from the match). Overlapping fixes in one file are applied once, then the file is scanned again.
- **`secrets`** checks the built-in CRC-32 checksum of GitHub and npm tokens. A token whose checksum does not match is a made-up example and is reported as info, not as an error.
- **`lint --new-only`** keeps findings on lines changed since the base (`--changed`, `--base`, or HEAD with `--staged`), plus all of a new file. **`--update-baseline`** writes today's findings to `lint-baseline.json`; **`--baseline`** then hides those, counted by tool, rule, file and message, so a copy of a known finding still shows.
- **`hooks doctor`** checks each hook script (installed, ours, executable, a leftover backup), `core.hooksPath`, that the clot binary is on PATH, and that every job's tool can be found. It exits 1 on a failure.
- **`cache stats`** shows the step and lint caches by size and last use; **`cache prune`** removes entries older than `--max-age-d`, then the least recently used until the rest fits `--max-size`. **`--base last-green`** (affected, task, lint) diffs from the newest commit the local CI ledger marks green.
- **Strict task env:** `"env_mode": "strict"` runs a task with only PATH, HOME, TMPDIR, LANG, TERM, USER, SHELL, its `env` and `pass_env` names, so an undeclared variable cannot change a cached result.
- **`task --filter`** takes Turborepo's selectors: a name or `@scope/*`, a dir (`./apps/*` or `{./apps/*}`), `web...` (with its dependencies), `...web` (with its dependents), `^` to leave the package itself out, `[ref]` or `[a...b]` for packages a git range changed, and `!` to exclude. Selectors combine (`...{./apps/*}[main]`); a plain name that matches no package is an error, not an empty run. `pkg#task` runs one package's task, in `depends_on` too, and `//#task` is a root package.json script. `env` and `pass_env` take `NEXT_PUBLIC_*` wildcards and `!NAME`; `inputs` takes `$default` (all package files) and `!` globs. `task_global_inputs` and `task_global_env` in `clot.json` go into every task's key. A package can replace a task for itself with `"clot": { "tasks": [...] }` in its package.json. Tasks get `CLOT_TASK_HASH`. `--force` skips cache reads (results are still saved); `--continue never|dependencies-successful|always` (default: dependencies-successful, `--fail-fast` = never).
- **`prune`** copies the named packages, every workspace package they depend on and the files at the repo root, and cuts `workspace.blood` members down to them. `--docker` splits it into `json/` (manifests and lockfiles, for the install layer) and `full/`. Lockfiles are copied whole, not pruned. **`boundaries`** reads every JS/TS file in a workspace package and reports relative imports that reach into another package and imports of a workspace package that its package.json does not list. Neither has tags yet.
- **`gate --explain`** prints why each step ran: the files that changed since its last pass, a new command, no earlier pass, an audit sample, or receipts being off on a dirty tree. **`gate --stats`** reads the last 100 runs: p50/p95 per step and overall, cache-hit rate and failures. Step logs stored in the cache have known-format secrets replaced by `***`.
- **Merge queue settings** come from `merge_queue` in the target branch's `clot.json`:
  - **`parallel`** (default 1) splits the queue into that many groups and gates them as stacked speculative tips at once (group 2 is built on group 1's tip), each in its own worktree and its own `clot gate` process. A green prefix lands in one push. After a red group, the groups behind it are requeued, and the red group is cut into one part per slot (halved when `parallel` is 1 or 2), so a wide window finds the bad branch in one round.
  - **`batch_min`, `batch_max`, `batch_wait_s`** size the groups. The watcher waits for `batch_min` submitted branches, at most `batch_wait_s` (300 s when it is 0); a high-priority branch never waits.
  - **`partition: "affected"`** gives each set of cars whose workspace packages overlap a queue of its own, so a red package does not hold up another. A change to a root manifest or a file outside every package joins all queues. When another queue landed first, a car is replayed on the new tip and gated again before its push, so what is pushed is always what was gated.
  - **`pending_failure_depth`** (default 0) lets a red tip be cleared by a green tip up to that many groups later that contains it, as with a flaky step: the green tip is what lands.
  - **`retry_red`** gates a lone red car again that many times before it fails. With **`retry_flaky`** (default true) a failed step that `flaky.jsonl` shows has flaked before adds one more try.
  - **`merge_method`**: `rebase` replays each commit, `squash` lands one commit (the first message, a list of every subject, and a `Co-authored-by` for each other author), and `merge` lands `Merge branch 'x'` with two parents. `--merge-method` on `train` or `submit` picks one per run or branch. A `queue_policies` entry with `merge_method` is enforced: a car that asks for another is refused.
- **`queue pause`** freezes the queue (`--for 90s|15m|2h|1d` ends it on its own, zero is refused, `--status` shows it). While paused the watcher takes nothing and `train` refuses unless `--ignore-pause`; with `--allow-high` the hotfix lane still lands. The red-main revert train always runs.
- **`submit --priority high`** puts a branch ahead of the normal lane; **`--cancel`** removes your queued branch; **`--status`** shows each queued branch's position and an ETA from the last train times. A branch whose train lost the push race to another pusher, or stopped before deciding it (a failed fetch), goes back in line with its pinned head, up to 3 trains; a newer submit of the same branch replaces it. A plain-pick chain is replayed in one `git cherry-pick` and falls back to car by car on a clash.
- **`wt checkpoint`** saves staged, unstaged and untracked work as a commit under `refs/clot/checkpoints/<branch>/` through a throwaway index: HEAD, the index and the stash are not touched. **`wt restore`** (latest, a name, or a commit) writes the files back without moving HEAD, and checkpoints a dirty tree first, so nothing is lost. **`wt lease`** records advisory path leases in the shared git dir (TTL `--ttl-h`, default 24); taking a path someone else holds is refused unless `--force`, and `wt conflicts` and the pre-commit hook print a warning when a change touches one. Leases never block. **`wt sync`** fetches once and rebases each clean linked worktree that is behind; dirty, detached and mid-rebase worktrees are skipped, a conflicting rebase is aborted so the branch stays as it was, and the main worktree is never touched. After every **`wt open`**, submodules are initialised when `.gitmodules` lists any, LFS files are pulled when `.gitattributes` uses `filter=lfs`, and a worktree-scoped `core.hooksPath` is copied over (it lives in `config.worktree`, which git does not share); a failed step is reported in `post` and never fails the open. Recycling a branch slot detaches it first, so the branch never moves.
- **`wt conflicts`** compares each worktree's changes against its merge base with main, plus untracked files, and exits 1 when another worktree changed the same lines as this one (`--all` for any pair). Two worktrees that end with the same bytes in a file are only a same-file note, since identical changes merge cleanly. **`wt env --isolate-db`** (or `wt_isolate_db: true`) rewrites the database URLs in untracked env files: postgres/mysql get `_wtN`, redis gets its own index, sqlite files get `.wtN`. It does not create the database; run your migrations per worktree. **`wt gc --max-disk`** never removes the main worktree, a dirty one, or one used in the last hour (`--min-idle-h`).

```json
{
  "structural_rules": [
    { "id": "no-eval", "languages": ["ts", "js"], "pattern": "eval(...)", "message": "eval runs untrusted code" },
    { "id": "self-compare", "pattern": "$X === $X", "paths": ["src/**", "!src/**/*.test.ts"] }
  ],
  "lint_tools": [
    { "id": "shellcheck", "cmd": "shellcheck -f gcc {files}", "glob": ["**/*.sh"], "parser": "gnu" },
    { "id": "semgrep", "cmd": "semgrep scan --sarif --config p/ci {files}", "glob": ["**/*.py"], "parser": "sarif" },
    { "id": "mylint", "cmd": "mylint {files}", "parser": "regex", "pattern": "^(?P<file>[^:]+):(?P<line>\\d+) (?P<severity>\\w+) (?P<rule>\\S+) (?P<message>.*)$" }
  ],
  "queue_policies": [
    { "branch": "main", "required": ["test"], "min_tests": 400, "require_review_paths": ["payments/**"], "merge_method": "squash" }
  ],
  "merge_queue": { "parallel": 4, "batch_max": 8, "partition": "affected", "pending_failure_depth": 1, "retry_red": 1 },
  "tasks": [
    { "name": "build", "cmd": "bun run build", "depends_on": ["^build"], "inputs": ["src/**"], "outputs": ["dist/"], "env_mode": "strict", "pass_env": ["NPM_TOKEN"] }
  ],
  "branch_rules": { "patterns": ["feat/*", "fix/*"], "protected": ["main"], "max_length": 60 },
  "commit_rules": { "scopes": ["api", "web"], "subject_max": 72, "no_period": true },
  "wt_isolate_db": true,
  "wt_port_base": 20000,
  "wt_copy_env": [".env", ".env.local"]
}
```

## Library: `clot.lib`

Pure Blood helpers for agents and bots, in their own workspace member (`lib/`). The package declares `caps: []`,
so the compiler proves it cannot touch files, the network, processes, the clock or the environment: you feed it
bytes and it hands bytes back. Add `Dep { name: "clot.lib" }` from a package in the same workspace.

| Module | What it does |
|---|---|
| `charset` | WHATWG labels to decoders: UTF-8/16 with BOM, Latin-1, Windows-125x, ISO-8859-x, KOI8 |
| `filetype` | File kind from magic bytes (images, archives, PDF, audio, video, fonts), plus an extension check |
| `domain` | Public Suffix List lookups (`registrable`, `same_site`), IDNA `to_ascii`/`to_unicode`, punycode |
| `schema` | JSON Schema checks with JSON pointers in each error (types, enums, ranges, patterns, formats, `$ref`) |
| `sanitize` | HTML allow-list cleaner, entity decoding, safe URL check (no `javascript:` or `data:` links) |
| `redact` | Find and mask secrets in text: provider token shapes plus a Shannon entropy check |
| `acp` | Agent Client Protocol client: framing, requests, session updates, permission replies |
| `jobq` | Retry queue with an explicit state table, backoff, dedupe and wake times (you pass the clock in) |
| `mime` | Build and parse email: multipart, quoted-printable, base64, RFC 2047 words, RFC 2231 file names |
| `smtp` | SMTP client as a state machine: EHLO/HELO, STARTTLS, AUTH PLAIN/LOGIN, 8BITMIME; you own the socket |
| `qr` | QR codes, versions 1-40, all four error levels, automatic mask, text and SVG output |
| `xlsx` | Read `.xlsx` workbooks: sheet names, shared and rich strings, numbers, bools, errors, cell refs |

Checked against the reference libraries on real output: `mime` parses nodemailer 6.9 messages, `xlsx` reads
ExcelJS 4.4 workbooks, and `qr` matrices match qrcode 1.5 and Nayuki's qrcodegen 1.8 bit for bit. Not included:
xlsx dates and styles, IMAP, and QR decoding. The Public Suffix List data is MPL-2.0 (see [`lib/NOTICE`](lib/NOTICE)).

Speed: `blood build benchmarks/lib --release -o /tmp/libbench && /tmp/libbench` prints the median time of
each workload in microseconds, with a checksum so two builds can be compared for the same output.

## Configuration

Generate a starter config with `clot init .` or copy [`examples/clot.json`](examples/clot.json).

## In GitHub Actions or any other CI

```yaml
- name: Run clot
  run: |
    curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
    ~/.local/bin/clot check . --format sarif > clot.sarif
    ~/.local/bin/clot gate . --no-receipts   # your declared steps, same as local
```

clot itself does not use Actions: see [How clot tests and releases itself](#how-clot-tests-and-releases-itself).

## Good to know

`clot` is v0.9 built on Blood `0.0.23` (early pre-alpha). A few honest boundaries:

- **Not a replacement for `oxlint`, `biome`, or `tsc`.** Those already do deep AST and type checks. `clot lint` runs them on the right files and caches their results; it does not reimplement them.
- **Token patterns, not a full parser.** `check` custom rules use SIMD literal matching. `rules` matches tokens with bracket balancing, so it handles the common Semgrep patterns. It has no type information and no `pattern-inside`, and it says which rules it skipped. Its regexes run in linear time.
- **`act` runs here, not on GitHub's images.** Jobs use this machine's tools (or a job container, when docker or podman is installed, or a runner from `act_runners`). Remote `uses:` actions and remote reusable workflows need the network and are skipped, never fetched; vendor them under `.github/actions` to run them.
- **Platform floor.** Prebuilt binaries target Linux x86-64 (AVX2, glibc 2.28+) and macOS 15+ Apple Silicon.

## License

[MIT](LICENSE)
