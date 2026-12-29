# Changelog

All notable changes to `clot` (formerly `bloodgate` through `v0.6.0`) are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.12.0] - 2026-12-29

### Added
- `clot fix`: deterministic 100% Apache-2.0 auto-fixer with safe read-only `--dry-run` preview by default (`--apply` to write, `--json` / `--format json`, `--path <dir>`). Deterministically repairs `test.skip`/`it.skip`/`describe.skip`, `test.only`/`it.only`/`describe.only`, removes standalone JS/TS `debugger;` lines, and strips trailing whitespace on modified files while skipping `.git/`, `node_modules/`, `target/`, `build/`, symlinks, and binary files.
- `clot badge` and `clot report --share`: measured local proof badge and shareable receipt in Markdown (`--format markdown`, default), standalone SVG (`--format svg`), and JSON (`--format json`).
- `clot completions <bash|zsh|fish>`: native shell completion scripts covering top-level subcommands and flags.
- `NO_COLOR=1` support: strips all ANSI escape sequences across text reports when `NO_COLOR` is set and non-empty.
- `clot init --editor <cursor|claude|codex|vscode|zed|neovim>`: read-only preview by default (`--apply` to write) plus copy-paste editor and GitHub Actions snippets in `docs/INTEGRATIONS.md`.
- Checked-in JSON Schemas (`schemas/check.schema.json`, `schemas/doctor.schema.json`, `schemas/fix.schema.json`, `schemas/badge.schema.json`).
- Animated terminal demo SVG (`assets/demo-animated.svg`) and Homebrew tap install documentation (`brew install henriquemeireles7/tap/clot`).
- 12 native Blood SIMD correctness rules in `clot check` (`482cebc`).
- Standard open-source community files (`CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, and GitHub issue templates).

### Fixed
- Hardened `clot` git invocations with NUL-delimited (`-z`) output handling (`482cebc`).

### Performance
- Eliminated `O(N^2)` backtracking in `clot.lib` `redact`, `sanitize`, and MIME `decode_words` (`7de62c4`).

## [0.11.0] - 2026-12-28

> Note: `v0.10.0` was skipped; `v0.11.0` was tagged as a source milestone prior to the signed binary bundle refresh.

### Added
- Pure `caps: []` `clot.lib.html` module.
- `clot.lib.search` (SIMD `f32x4` cosine similarity, BM25/RRF, evals) and `clot.lib.structured` (`json_merge_3way`).

### Performance
- 3 measured speed rounds and `ten-rounds` hardening across `clot.lib` and core checks (550/550 tests passing, 0 findings).

## [0.9.0] - 2026-12-27

### Added
- `clot.lib`: 12 pure-Blood (`caps: []`) helper modules with benchmarks (`redact`, `sanitize`, `schema`, `mime`, `qr`, `xlsx`, and more).
- `clot secrets`: gitleaks parity with config import, 226 rules, decoding, composite rules, and archive scanning.
- `clot check`: `size/function-complexity` per-function cyclomatic complexity limit.
- `clot pulse`: unified health view with alerts, timeline, and `--heal` self-healing.
- `clot queue` & `clot train`: parallel merge-queue windows, batching, partitions, retries, pause, `post_land_cmd`, and `gate_max_load`.
- `clot wt`: branch, sparse, and no-checkout opens plus lock, move, repair, config, and orphan cleanup.
- `clot hooks`: offline stand-ins for 22 additional `pre-commit-hooks` IDs.
- `clot coverage diff` (LCOV/Cobertura changed-line coverage), `clot tools check` (offline pinned tool versions), and `clot lint` (SARIF, Checkstyle, and regex parsers).
- Atomic local installer (`scripts/install-local.sh`) and Linux `arm64` target support in `install.sh`.

### Fixed
- Hardened `clot secrets` for non-repo folders, large files, long lines, bounded archive unpack budgets, and explicit `--verify` states.
- Hardened `clot queue`, `clot submit`, and `clot wt` for detached worktree commits, raced cars, and stale Blood workspace cache cleanup.
- Added `--help` coverage across every subcommand.

### Performance
- Major speedups across `clot secrets` (literal pre-filtering, in-place case-blind matching, nibble-table byte classes, zero-copy valid UTF-8 scanning, vector encoded-run scan), `clot queue` (42% fewer git calls), `clot hooks` (10x faster tree stand-ins), and `clot issue` SQL paging.

## [0.8.0] - 2026-12-27

### Added
- `clot issue`: 5-state work engine with retries, waits, heal, stats, events, and audit trail, split into a dedicated `clot-issue` binary.
- `clot act`: offline GitHub Actions parity with self-hosted runner workflows.
- `clot task`: Turborepo-style task runner with filters, `pkg#task`, `--only`, `watch`, `graph`, `summary`, `ls`, and `prune`.
- Native `arch`/boundary gate and 18 parity features (`act` inputs, lint baselines, worktree leases, `gate explain`).

### Fixed
- Hardened git listings (`-z`), ref injection guards, fail-closed refs, parallel per-checkout Blood build stores, and macOS `clot-issue` lookup.

### Performance
- Signed per-file and per-directory `stat` cache in `clot check`, zero-alloc sharded duplication detector, flat probe table for `--unused-exports`, and 5 measured speed rounds on `clot act`.

## [0.7.0] - 2026-12-27

### Changed
- **Breaking (with full compatibility shims):** Renamed `bloodgate` to `clot`. Existing `bloodgate` binaries/symlinks, `bloodgate.json`, `BLOODGATE_*` environment variables, and `.git/bloodgate` state remain readable and working.

### Added
- `clot issue`: local SQLite issue tracker with atomic claims and commit index in `.git/clot/issues.db`.
- `clot test`: `strace`-backed test-file caching keyed by files read.
- `clot x`: run Blood scripts from a source-hashed build cache.

### Fixed
- Restored `curl | sh` flow while refusing releases stripped of signatures; hardened trust key checks and `wt finish` commit protection.

### Performance
- Reduced `clot dup` memory footprint (327 MB -> 119 MB on 9M tokens) and cut warm `clot gate` to a single git process.

## [0.6.0] - 2026-12-27

### Added
- Post-quantum dual-signed releases (`SLH-DSA-SHAKE-128s` + `Ed25519`) and offline verification.
- Signed gate receipts (HMAC-SHA-256), hashed step outputs, and signed `ci.jsonl` ledger.
- `clot submit` merge queue, `Task:` trailer auto-fill, land-time commit audit, red-main bisect, and `clot changelog`.
- Flaky-step tracking, train conflict prediction, stacked branches, worktree conflict warnings, token copy-paste detection, `rules --fix`, and `hooks` migration from `pre-commit`/`lefthook`/`husky`.

## [0.5.0] - 2026-12-27

- Incremental gate, worktree, and scanner refinements (`v0.4.0...v0.5.0`).

## [0.4.0] - 2026-12-26

- Scanner and merge-queue improvements (`v0.3.0...v0.4.0`).

## [0.3.0] - 2026-12-26

- Rule and CLI improvements (`v0.2.0...v0.3.0`).

## [0.2.0] - 2026-12-26

- Early parity and performance updates (`v0.1.1...v0.2.0`).

## [0.1.1] - 2026-12-26

- Follow-up fixes for initial release (`v0.1.0...v0.1.1`).

## [0.1.0] - 2026-12-26

### Added
- Initial open-source release (as `bloodgate`): sub-100 ms local gate, monotonic baseline ratchets, hardcoded-secret detection, custom `pattern`/`arch` rules, serialized local merge queue with SHA-256 receipt caching, and JSON/SARIF/text output with zero `.Net` capability.

[Unreleased]: https://github.com/henriquemeireles7/clot/compare/v0.12.0...HEAD
[0.12.0]: https://github.com/henriquemeireles7/clot/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/henriquemeireles7/clot/compare/v0.9.0...v0.11.0
[0.9.0]: https://github.com/henriquemeireles7/clot/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/henriquemeireles7/clot/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/henriquemeireles7/clot/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/henriquemeireles7/clot/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/henriquemeireles7/clot/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/henriquemeireles7/clot/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/henriquemeireles7/clot/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/henriquemeireles7/clot/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/henriquemeireles7/clot/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/henriquemeireles7/clot/releases/tag/v0.1.0
