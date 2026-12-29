# Gate, Land, CI & Signed Releases

[← Back to README](../README.md)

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
- **`after`** orders steps; independent steps run in parallel (`--workers N`, default 4). A failed step blocks the steps after it. Chain steps that share one tool's cache or lock (Blood syncs edited sources into its build cache, and two commands syncing at once fail with "source was superseded". clot gives each `blood build` its own store per checkout (`BLOOD_DB`, see [`scripts/build-all.sh`](../scripts/build-all.sh)), so the builds run beside `blood test` and a rebuild after an edit takes seconds.) A step starts as soon as its own `after` steps finish; it does not wait for unrelated slow steps.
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

## The agent loop: task, commit, queue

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

## What makes a cached pass trustworthy

A cache that skips work is only as good as its proof that the work was done. clot signs that proof.

- **Signed receipts.** Each receipt carries an HMAC-SHA-256 tag under a 256-bit machine key in `~/.local/state/clot/trust.key` (mode 0600, outside every repo; `CLOT_KEY_FILE` moves it). The tag covers the receipt's own key, time, test count and output digest, so an edited test count, a hand-written receipt or one copied from another step is ignored and the step runs.
- **Outputs are hashed, not just found.** A cached step needs outputs that hash to the digest its receipt signed. A stale or swapped binary is replaced from the cache, never trusted in place.
- **Verified restores.** Each cache entry has a signed SHA-256 manifest. A restore that does not hash back to it is deleted and the step runs.
- **Signed CI ledger.** Every `ci.jsonl` line is tagged the same way. An unsigned or edited "pass" is ignored, so it cannot turn main green or unlock a release.
- **Spot audits.** `--audit 5` (or `"audit_pct": 5`) re-runs 5% of receipt hits. A hit that no longer passes fails the gate, loses its receipt and cache entry, and is logged in `audit.jsonl`.
- **Hash-only, so post-quantum.** Fingerprints are clot's own SHA-256 of file contents, not git's SHA-1 object ids, and the tags are HMAC-SHA-256. A quantum computer leaves both with 128-bit security.
- **The honest limit.** Any process running as your OS user can read the key. This stops agents and scripts from faking passes through the repo and catches corruption. It does not stop someone who already runs code as you. For that boundary, run the CI watcher as its own OS user.

## Signed, post-quantum releases

Every release's `SHA256SUMS` is signed twice on the maintainer's own machine, where the private keys stay: once with **SLH-DSA-SHAKE-128s** (FIPS 205, built only from hashes, so a quantum computer does not break it) and once with **Ed25519**. Both must verify.

- **`install.sh` checks both** with OpenSSL 3.5+ when one is installed (macOS: `brew install openssl`), else with a clot already on the machine. A bad signature always stops the install, and so does a release whose signatures are missing, so nobody can strip them off a download. The tags made before signing (v0.1.0 to v0.5.0) install only when their `SHA256SUMS` matches a hash pinned in `install.sh`. `CLOT_REQUIRE_SIG=1` also refuses when nothing on the machine can check signatures.
- **`clot verify-release DIR`** checks a downloaded release with its own SLH-DSA verifier, written in Blood and tested against OpenSSL, and the public keys compiled into it. It then checks every file in the folder against the signed `SHA256SUMS`, and fails if none of the listed files is there.
- **Public keys** are in [`keys/`](../keys), in `install.sh` and in [`src/release_sig.blood`](../src/release_sig.blood). Maintainers sign with [`scripts/sign-release.sh`](../scripts/sign-release.sh).
- **What stays classical, honestly.** GitHub's TLS certificates, SSH host keys and git's SHA-1 object ids are GitHub's to change. A quantum attacker who could forge those still cannot forge a release that passes both signatures. Pushes over SSH already agree keys with ML-KEM (`mlkem768x25519-sha256`).

## How clot tests and releases itself

clot runs no GitHub Actions. Its own `clot.json` is the CI: it checks that no package asks for `.Net`, runs `blood check`, the test suite (with a `min_tests` floor), `bandage`, all three builds, a strict self-check, a speed and memory gate (median `check` under 100 ms, under 10 MB, `--deep` under 35 MB), and an offline installer test that also proves a tampered download, a bad signature or a stripped one is refused.

- **Landing:** `clot submit` / `clot land` on our server runs the gate and pushes. The watcher covers anything else that reaches main.
- **GitHub is a mirror:** we push there for discovery and backup only, so there are no Actions, checks or statuses. Verdicts live in the signed ledger `.git/clot/ci.jsonl` (`clot ci status`). `ci_on_result` runs [`scripts/on-red.sh`](../scripts/on-red.sh), which only acts on a red-main bisect.
- **Releases:** [`scripts/release.sh`](../scripts/release.sh) builds a tag only when our CI passed it. It builds Linux x86-64 natively and cross-builds Linux arm64 ([`scripts/zig-cc-linux-arm64.sh`](../scripts/zig-cc-linux-arm64.sh)) and macOS arm64 ([`scripts/zig-cc-macos.sh`](../scripts/zig-cc-macos.sh)) with zig, verifies version sync across manifests and binaries, stops for `SHA256SUMS` to be signed on the maintainer machine, checks both signatures with the tag's own binary, uploads a signed draft, and installs it through `install.sh` with signatures required. Before marking a draft as Latest, `--publish` fails closed if GitHub reports zero assets or any missing/empty platform tarball or signature file.
- **Forks:** pull requests from forks get no automatic CI, so the server never runs untrusted code. A maintainer runs `clot ci run --sha <commit>` after reading the change.

On clot itself, a cold `clot gate .` takes about 30 s of wall time on 8 cores; the same tree again takes about 10 ms.

## In GitHub Actions or any other CI

```yaml
- name: Run clot
  run: |
    curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
    ~/.local/bin/clot check . --format sarif > clot.sarif
    ~/.local/bin/clot gate . --no-receipts   # your declared steps, same as local
```
