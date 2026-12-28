<div align="center">

<img src="assets/clot-logo.svg" alt="clot" width="190">

<p><strong>GitHub CI breaks when AI agents ship 100 commits an hour.</strong><br>
The sub-100 ms local gate, anti-cheat linter, warm worktree pool, and serialized merge queue.<br>
Written in <a href="https://blood-lang.org">Blood</a>. No package grants <code>.Net</code>, and the 0.8 MB <code>clot-scan</code> cannot even start a process: the compiler proves both.</p>
<p><em>clot was called bloodgate up to 0.6. The <code>bloodgate</code> command, <code>bloodgate.json</code>, <code>BLOODGATE_*</code> variables and <code>bloodgate-ok:</code> tags all keep working, and existing state (<code>.git/bloodgate</code>, <code>~/.cache/bloodgate-wt</code>, trust key, <code>.bloodgate-wt.env</code>) is reused automatically.</em></p>

<p>
  <a href="https://github.com/henriquemeireles7/clot/commits/main"><img alt="CI: self-hosted clot" src="https://img.shields.io/badge/CI-self--hosted%20clot-dc1f3a"></a>
  <a href="https://github.com/henriquemeireles7/clot/releases/latest"><img alt="Release v0.10.0" src="https://img.shields.io/badge/release-v0.10.0-dc1f3a"></a>
  <img alt="Blood 0.0.23" src="https://img.shields.io/badge/Blood-0.0.23-dc1f3a">
  <img alt="No .Net capability" src="https://img.shields.io/badge/.Net%20cap-none-18191b">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-18191b"></a>
</p>

<p>
  <a href="#quickstart">Quickstart</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#local-issue-board--health-pulse">Issues &amp; pulse</a> ·
  <a href="#command-index--docs">Commands &amp; docs</a> ·
  <a href="#the-blood-stack">The Blood Stack</a> ·
  <a href="#good-to-know">Good to know</a>
</p>

<br>

<img src="assets/demo.svg" alt="clot scanning 6,607 files in 66.8 ms, opening a warm worktree in 2.6 ms, and hitting a 0.1 ms AVX2 suite receipt" width="820">

</div>

GitHub CI was built for humans opening 3 PRs a day. When 5 to 20 AI coding agents (Claude Code, Codex, Gemini, Cursor) ship commits in parallel on one machine, JS/TS linters and duplicate `node_modules` worktrees eat gigabytes of RAM and push the host into swap. `clot` replaces the hot local gate, worktree, and merge-queue layer with one compiled Blood binary:

- **Sub-100 ms full-repo gate.** Scans 6,607 TypeScript files (57.3 MB) in **66.8 ms** using **7.2 MB RAM** with a signed per-file and per-directory `stat` cache on repeat runs (~80% less CPU), plus broken-path (`clot paths`), line-budget (`clot loc`), and AVX2 SHA-256 (`clot hash`) checks.
- **AI anti-cheat, secrets & hygiene.** Catches `.skip(`, `.only(`, `@ts-ignore`, `eslint-disable`, `# noqa`, 226 gitleaks-compatible secret rules + Shannon entropy, swallowed `catch {}` blocks, blast-radius and protected-path edits, and non-conventional commits.
- **Instant warm worktree pool (`clot wt`).** Recycles clean worktrees under OS `flock` in **2.6 ms** on Linux `ext4` with content-addressed `bun.lock` -> `node_modules` symlinks (0 extra dependency bytes) and macOS APFS support.
- **Serialized merge train & self-hosted CI (`gate` / `land` / `submit` / `ci`).** Runs declared steps in parallel waves with signed HMAC-SHA-256 receipts, enforces `min_tests` floors so agents cannot delete tests, batches queued branches on one train, and bisects/reverts red `main`.
- **Compiler-proven zero `.Net` & zero-`.Process` `clot-scan`.** No package in [`workspace.blood`](workspace.blood) grants `.Net`. The 0.8 MB `clot-scan` binary ([`core`](core/package.blood) + [`scan`](scan/package.blood)) omits both `.Net` and `.Process`, verified by `blood check`.
- **Post-quantum signed releases.** Every release's `SHA256SUMS` is dual-signed with **SLH-DSA-SHAKE-128s** (FIPS 205) and **Ed25519**, verified offline by `install.sh` and `clot verify-release`.

## Quickstart

### AGENT | TERMINAL

**AGENT** (paste straight into Claude Code, Codex, Gemini, or Cursor):

```text
Install clot from https://github.com/henriquemeireles7/clot, run `clot hooks install .`, and run `clot check . --format json` before every commit.
```

**TERMINAL** (prebuilt Linux x86-64 and macOS Apple Silicon binaries, SHA-256 + signature verified, no Blood/Clang needed):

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
sh scripts/build-all.sh          # builds build/clot, build/clot-scan, build/clot-issue
./build/clot gate .              # full local CI: check, test, bandage, builds, self-check, perf, install
```

</details>

## Benchmarks

Measured across 7 rounds on a real 6,607-file (57.32 MB) TypeScript monorepo on 8-core Linux x86-64:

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

## Local Issue Board & Health Pulse

`clot issue` stores tasks, dependencies, atomic claims, and landed commits in one shared SQLite file (`.git/clot/issues.db` via `bsqlite`, beads JSONL compatible) across every worktree. `clot pulse` rolls CI verdicts, board health, flaky tests, caches, worktrees, and Blood compiler caches into one ~75 ms check:

```sh
clot issue create "Rate-limit /login" --priority 1 --kind bug --label auth
clot ready                                       # unblocked work, most urgent first (--json for agents)
clot issue claim                                 # atomic claim for this worktree (auto-fills Task: trailer)
clot wt open . --name fix-login                  # isolated checkout from the warm pool (~2.6 ms)
clot wt open --name fix-login --exec claude      # ...and start an agent inside it (no shell; exit code passes through)
git commit -m 'fix(auth): limit logins'
clot submit --wait                               # gate & land on the serialized merge train
clot issue close --proof <sha> && clot pulse --heal
```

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

Full reference: [docs/ISSUES-AND-PULSE.md](docs/ISSUES-AND-PULSE.md) (5-state queue, retries/waits, `--events`, beads JSONL import/export).

### MCP server for agents

`clot mcp` is a Model Context Protocol server on stdin/stdout (JSON-RPC 2.0, one message per line, protocol `2025-06-18`). It has no network code: no HTTP, no sockets. Its tools are `ready`, `issue_show`, `issue_claim`, `issue_done`, `issue_create`, `check`, `wt_open`, `wt_finish`, `submit_status` and `pulse`. Each tool returns the same JSON as the matching `--json` command. Every tool takes an optional `root`, which must be a worktree of the repository the server started in (outside a repository, `root` is required). Add it to Claude Code (`.mcp.json` or `claude mcp add clot -- clot mcp`):

```json
{"mcpServers":{"clot":{"command":"clot","args":["mcp"]}}}
```

### Editor diagnostics

`clot lsp` is a Language Server Protocol server on stdin/stdout. It scans the open buffer (not the saved file) with the same `check` rules and `secrets` pack as the gate, so a finding shows as a red or yellow underline while you type, offline. It reads `clot.json`, `.clot-secrets-ignore` and the secrets baseline from the workspace root once at start. Point any LSP client at the command `clot lsp`; in Neovim:

```lua
vim.lsp.start({ name = "clot", cmd = { "clot", "lsp" }, root_dir = vim.fs.root(0, ".git") })
```

It only publishes diagnostics: no completion, hover or formatting.

## Command Index & Docs

Every command supports `--json`; finding commands also support `--sarif`. Generate a starter config with `clot init .` or copy [`examples/clot.json`](examples/clot.json).

| Command / Area | Purpose | Reference |
|---|---|---|
| `check`, `paths`, `loc`, `hash` | Anti-cheat, anti-slop, hygiene, broken paths, line budgets, AVX2 digests | [docs/RULES.md](docs/RULES.md) |
| `gate`, `land`, `submit`, `ci` | Parallel input-cached steps, signed receipts, merge train, red-main bisect | [docs/GATE-LAND-CI.md](docs/GATE-LAND-CI.md) |
| `verify-release`, `changelog` | SLH-DSA + Ed25519 release verification, Conventional Commit release notes | [docs/GATE-LAND-CI.md](docs/GATE-LAND-CI.md) |
| `issue`, `ready`, `pulse` | Local SQLite task board (beads JSONL), 5-state work queue, self-healing pulse | [docs/ISSUES-AND-PULSE.md](docs/ISSUES-AND-PULSE.md) |
| `wt` (`pool`, `open`, `finish`, `env`, `conflicts`, `gc`) | Warm worktree pool, shared dep symlinks, isolated DBs, checkpoints, leases | [docs/PARITY-TOOLKIT.md](docs/PARITY-TOOLKIT.md) |
| `secrets`, `rules`, `lint`, `dup`, `boundaries` | 226 secret rules + archives, Semgrep-style rules/fixes, cached repo linters | [docs/PARITY-TOOLKIT.md](docs/PARITY-TOOLKIT.md) |
| `act`, `hooks`, `task`, `graph`, `affected`, `prune` | Offline GitHub Actions, pre-commit/lefthook runner, Turborepo-style task cache | [docs/PARITY-TOOLKIT.md](docs/PARITY-TOOLKIT.md) |
| `train`, `stack`, `queue`, `flaky` | Speculative parallel merge trains, stacked branches, pause/priority lanes | [docs/PARITY-TOOLKIT.md](docs/PARITY-TOOLKIT.md) |
| `test`, `x`, `tools check`, `coverage diff` | `strace`-cached test files, 4 ms Blood scripts, pinned tool & diff-coverage gates | [docs/PARITY-TOOLKIT.md](docs/PARITY-TOOLKIT.md) |
| `clot.lib` (`caps: []`) | Pure zero-I/O Blood helpers (`redact`, `sanitize`, `schema`, `mime`, `qr`, `xlsx`, ...) | [docs/CLOT-LIB.md](docs/CLOT-LIB.md) |

## In GitHub Actions or any other CI

```yaml
- name: Run clot
  run: |
    curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
    ~/.local/bin/clot check . --format sarif > clot.sarif
    ~/.local/bin/clot gate . --no-receipts   # your declared steps, same as local
```

`clot` itself runs zero GitHub Actions and gates every commit locally via `clot ci watch` (see [docs/GATE-LAND-CI.md](docs/GATE-LAND-CI.md#how-clot-tests-and-releases-itself)).

## The Blood Stack

Compiled native [Blood](https://blood-lang.org) (`0.0.23`) tools for autonomous engineering—zero Electron, zero Node/Python runtime bloat, embedded `bsqlite`.

| Project | Role | Access / License |
|---|---|---|
| [**`clot`**](https://github.com/henriquemeireles7/clot) | Sub-100 ms local CI gate, anti-cheat linter, warm worktree pool, merge queue & `clot issue` board | Public OSS · MIT |
| [`bloodkit`](https://github.com/henriquemeireles7/bloodkit) | Shared native runtime & I/O libraries (`http`, `sqlite`, `mcp`, `proc`, `vault`, `otel_sink`, `browser`, `visual`, `resilience`) | Public OSS · MIT |
| [`bloodbot`](https://github.com/henriquemeireles7/bloodbot) | Subscription-native AI Agent OS (Claude, Codex, Gemini, OpenCode) with Mission Control & MCP bridge | Public OSS · MIT |
| [`freewill`](https://github.com/henriquemeireles7/freewill) | Headless autonomous MCP orchestrator, OTel collector, sequential A/B engine & Four-Stops governor | Public · BSL 1.1 → AGPLv3 |
| [`bloodspine`](https://github.com/henriquemeireles7/bloodspine) | Production Blood app spine (`packages/*`), live deploy pack (`ops/`), and `starter-app` scaffolder | Public OSS · *(confirm license)* |
| [`decisions`](https://github.com/henriquemeireles7/decisions) | Standalone Blood + macOS Decision & Taste cockpit powered by headless `freewill` | Private · Commercial |

## Good to know

`clot` is `v0.10.0` built on Blood `0.0.23` (early pre-alpha). Honest boundaries:

- **Not a replacement for `oxlint`, `biome`, or `tsc`.** Those already do deep AST and type checks. `clot lint` runs them on the right files and caches their results; it does not reimplement them.
- **Token patterns, not a full parser.** `check` custom rules use SIMD literal matching; `rules` balances tokens and runs linear-time regexes without type information or `pattern-inside`, reporting any skipped rules.
- **Offline `act` and `.Process` scope.** Remote `uses:` actions and remote reusable workflows need the network and are skipped, never fetched. The full `clot` binary holds `.Process` to invoke `git` and the commands you declare in `clot.json`; use `clot-scan` when you want zero `.Net` and zero `.Process`.
- **Platform floor.** Prebuilt binaries target Linux x86-64 (AVX2, glibc 2.28+) and macOS 15+ Apple Silicon.

## License

[MIT](LICENSE)
