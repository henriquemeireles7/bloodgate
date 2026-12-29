---
name: clot
description: Run sub-100 ms local CI gates, AI anti-cheat checks, secret scans, and zero-worktree per-folder verification with the native clot binary.
---

# `clot` Agent Skill

Use this skill whenever you need to inspect a repository for anti-cheat findings, leaked secrets, hygiene issues, or CI readiness with `clot`.

## When to Use

- Before committing or opening a PR to verify code hygiene, test integrity, and secret safety in `<100 ms`.
- When onboarding an unfamiliar repository to inspect detected test suites without modifying files.
- When running parallel coding agents on disjoint folders using zero-worktree per-folder CI.
- When managing local `clot issue` work items or inspecting repo health via `clot pulse`.

## Install & Verify

Check whether `clot` is already installed first:

```sh
clot version
```

If missing, install prebuilt binaries (or ask the user before downloading on restricted hosts):

```sh
# Homebrew tap (macOS / Linux)
brew install henriquemeireles7/tap/clot

# Standard checksum + signature verified install
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
clot version

# Strict signature enforcement (SLH-DSA-SHAKE-128s + Ed25519 via OpenSSL 3.5+)
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh -o install-clot.sh
CLOT_REQUIRE_SIG=1 sh install-clot.sh
```

## Read-Only Diagnostics (Always Start Here)

Run these read-only commands first. They write nothing to the repository and return deterministic JSON:

```sh
clot version
clot doctor . --json
clot check . --format json
clot fix . --dry-run --json
clot secrets . --format json
clot badge . --format json
clot init . --dry-run --json
clot init --editor claude --dry-run
```

Summarize any findings by file, line, rule ID, severity, and fix before proposing edits. JSON schemas live in [`schemas/`](../../schemas/check.schema.json).

## Deterministic Auto-Fix & Shareable Receipts

- Preview high-confidence repairs safely (read-only): `clot fix . --dry-run --json` (exits `1` when fixes exist, `0` when clean).
- Apply repairs only after user approval: `clot fix . --apply --json` (fixes `test.skip`/`it.only`/`describe.skip`/`describe.only`, removes standalone JS/TS `debugger;` lines, and trims trailing whitespace on modified files).
- Emit a measured proof badge or PR receipt: `clot badge . --format markdown` (or `--format svg` / `--format json`, alias `clot report --share`).
- Generate shell completions: `clot completions bash|zsh|fish`. Set `NO_COLOR=1` to guarantee zero ANSI escape sequences in logs.

## Exit Codes

| Code | Meaning | Agent Action |
|---:|---|---|
| `0` | Clean / passed | Safe to proceed. |
| `1` | Policy, lint, anti-cheat, or secret finding | Report exact file, line, rule, and fix; resolve root cause and re-run. |
| `2` | Invalid CLI usage, bad config, or runtime error | Fix command flags or `clot.json` syntax; never treat exit `2` as clean. |

## Zero-Worktree Per-Folder CI Recipe

When multiple agents edit disjoint folders in one checkout without git worktrees:

1. Build an atomic commit for only your folder using a private `GIT_INDEX_FILE` initialized from `HEAD`, guarded by a short `flock` around index update and commit.
2. Wake a single Linux `inotify` verifier (never a `sleep` polling loop) to export the changed folder into `/dev/shm` RAM.
3. Run `clot check . --strict --format json && clot secrets . --format json` once on the affected folder and clean up `/dev/shm`.

See [`docs/ZERO-WORKTREE-CI.md`](../../docs/ZERO-WORKTREE-CI.md) for the complete runnable Bash recipe. Use `clot wt open` only when tasks edit overlapping files.

## Strict Safety Rules

- **Never install git hooks (`clot hooks install`), write `clot.json`, or run untrusted test suites** until the user explicitly approves.
- **Never suppress lint, anti-cheat, or secret findings** (no `--no-verify`, no `.clot-secrets-ignore` additions, no weakening `min_tests`, no `.skip(`/`.only(`/lint-disable comments) without explicit user approval and root-cause explanation.
- **Never print or commit raw secret values.** `clot secrets` redacts matched bytes; keep outputs redacted in summaries and logs.
- **Keep `.Net` absent** from `clot` packages (`clot-scan` also keeps `.Process` absent; `clot.lib` keeps `caps: []`).
