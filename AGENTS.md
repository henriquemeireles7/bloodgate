# Repository Rules (`bloodgate`)

This repository uses **direct-to-`main` serialized landing via `bloodgate`** — **never open GitHub Pull Requests** here.

## Workflow (Mandatory for All Agents)
1. **Install hooks once per clone:** `bloodgate hooks install .`
   - `pre-commit` runs `bloodgate hooks run pre-commit`
   - `prepare-commit-msg` adds the `Task:` trailer of the job in hand (`$BLOODGATE_TASK`, or `git config bloodgate.taskCmd` set once per clone; never commit board commands)
   - `commit-msg` enforces Conventional Commits (`feat:`, `fix:`, `perf:`, `refactor:`, `docs:`, `test:`, `chore:`, `ci:`) plus required trailers: `Task:`, `Why:`, `Verified:`, `Unchecked:`
   - `pre-push` runs `bloodgate check . --changed origin/main` and `bloodgate gate .`
2. **Work in an isolated worktree (never edit dirty `main` directly):**
   ```sh
   bloodgate wt open --name <slug>
   ```
3. **Gate locally before committing:**
   ```sh
   bloodgate check . --strict
   bloodgate secrets .
   bloodgate gate .
   ```
   All configured steps (`caps`, `blood-check`, `blood-test` with `min_tests` floor, `bandage`, `build`, `self-check`, `perf`, `install`) must pass with 0 errors.
4. **Speed rounds before landing:**
   - Every build/fix runs at least 2 measured speed rounds (measure -> fix hottest bottleneck -> re-measure, twice).
   - Every numbered release runs 5 measured speed rounds + `ten-rounds` hardening.
5. **Land directly on `main` (NO PRs):**
   ```sh
   bloodgate land .
   bloodgate wt finish <worktree-path>
   ```
   Or queue it and move on: `bloodgate submit` (the CI watcher lands it through the merge train; `bloodgate submit --wait` follows it). `land`, `train` and `submit` refuse commits that break the commit rules, even ones made with `--no-verify`.
   A full-gate `land` records its commit green in the CI ledger, so do not re-run `ci run` after it. The CI watcher (`bloodgate ci alive . --start`; `land` restarts it when it is down) tests anything else that reaches `main`. GitHub is only a mirror: no statuses or checks are posted there.
   `bloodgate land` fetches `origin/main`, refuses red `main` (unless `--allow-red` for a fix-forward), rebases cleanly, runs `bloodgate gate` with AVX2 SHA-256 receipts, acquires the local `flock` slot, re-verifies if `main` moved, and pushes fast-forward only.
6. **Red main:** the watcher bisects a red tip to its first red commit, reruns it to rule out a flake, and lands `git revert` of it (`ci_revert_red`). The hook runs `git config bloodgate.onRedCmd` with tip and culprit so the author gets a board job. Fix forward on a new branch; never re-land the reverted commit unchanged.
7. **No GitHub Actions.** CI runs on our server through bloodgate itself. Release with `scripts/release.sh vX.Y.Z` (tag must be CI-green; uploads a draft), smoke-test the draft on a real Mac, then `scripts/release.sh vX.Y.Z --publish`.
8. **Hard safety lines:**
   - Never weaken a check, test, or `min_tests` floor to pass.
   - Never force-push or rewrite `main`.
   - Never commit secrets, tokens, or private company/personal data.
   - Keep `.Net` absent from `package.blood`, `core/package.blood`, and `scan/package.blood`.
