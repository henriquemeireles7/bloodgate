# Agent Contract (`clot`)

Read [`skills/clot/SKILL.md`](skills/clot/SKILL.md) first for safe read-only diagnostics, exit codes (`0`/`1`/`2`), and zero-worktree CI rules. For human contributor guidelines and fork PR workflow, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Build & Verify Commands

Toolchain: Blood version pinned in [`blood-toolchain.toml`](blood-toolchain.toml) + Clang 16+.

```sh
blood check
blood test
sh scripts/build-all.sh
./build/clot check . --strict --format json
./build/clot secrets . --format json
./build/clot gate . --format json
```

## Non-Negotiable Invariants

1. **Zero `.Net` capability everywhere.** Never add `.Net` to any `package.blood` or [`workspace.blood`](workspace.blood).
2. **Zero `.Process` in scanner and library packages.** `clot.core` and `clot.scan` must never gain `.Process`; `clot.lib` must remain pure (`caps: []`).
3. **Never weaken checks to pass.** Do not lower `min_tests` floors, disable rules, add `.skip(`, or silence warnings without fixing the root cause.
4. **Zero-leak secrets output.** `clot secrets` must never emit raw matched secret bytes in text, JSON, or SARIF output.
5. **Deterministic `--json` & `--sarif` contracts.** Preserve stable JSON field names, deterministic sort order, and documented exit codes.
6. **Safe Git invocations.** Always use `-z` for git path listings and `--end-of-options` / `--` before user-controlled refs or paths.

## Pull Requests & Commits

- Use Conventional Commits (`feat:`, `fix:`, `perf:`, `refactor:`, `docs:`, `test:`, `chore:`).
- Add a regression test for every bug fix and verify CLI changes against a clean temporary Git repository.
- Open pull requests from a fork branch; never rewrite shared `main` history.
