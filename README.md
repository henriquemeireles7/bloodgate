<!-- standalone-oss-split: henriquemeireles7/clot (Apache-2.0) from getzenyOS -->
<div align="center">

<img src="assets/clot-logo.svg" alt="clot" width="160">

<p><strong>GitHub CI breaks when AI agents ship 100 commits an hour.</strong><br>
Sub-100 ms local gate, AI anti-cheat linter, secret scanner, issue board, and merge queue.<br>
Written in <a href="https://blood-lang.org">Blood</a>. Zero <code>.Net</code> capability anywhere; the 0.8 MB <code>clot-scan</code> binary has no network or process permissions, proven by the compiler.</p>

<p>
  <a href="https://github.com/henriquemeireles7/clot/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/henriquemeireles7/clot?color=dc1f3a"></a>
  <img alt="No .Net capability" src="https://img.shields.io/badge/.Net%20cap-none-18191b">
  <a href="LICENSE"><img alt="License: Apache 2.0" src="https://img.shields.io/badge/license-Apache--2.0-18191b"></a>
</p>

<p>
  <a href="#quickstart-60-seconds">Quickstart</a> ·
  <a href="#zero-worktree-ci">Zero-worktree CI</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#local-issue-board--health-pulse">Issues &amp; pulse</a> ·
  <a href="#command-index--docs">Commands &amp; docs</a> ·
  <a href="#good-to-know">Good to know</a>
</p>

</div>

## Quickstart (60 seconds)

### 1. Install (choose 1-line or inspectable strict-signature route)

**One-line install** (prebuilt binaries, no Blood or Clang needed):

```sh
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
clot version
```

**Inspectable & signature-enforced install** (review the script, then enforce SLH-DSA-SHAKE-128s + Ed25519 via OpenSSL 3.5+):

```sh
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh -o install-clot.sh
less install-clot.sh
CLOT_REQUIRE_SIG=1 sh install-clot.sh
export PATH="$HOME/.local/bin:$PATH"
clot version
```

| Platform | Prebuilt status | Requirements |
|---|---|---|
| Linux x86-64 | Shipped (`v0.9.0`+) | AVX2, glibc 2.28+ |
| macOS Apple Silicon (`arm64`) | Shipped (`v0.9.0`+) | macOS 15+ |
| Linux ARM64 (`aarch64`) | Source (`0.11.1`, next release) | Build from source until `v0.11.1` ships |
| Windows | Use WSL2 (Linux binary) | WSL2 x86-64 with AVX2 |

- **Uninstall:** `rm -f ~/.local/bin/clot ~/.local/bin/clot-scan ~/.local/bin/clot-issue` (per-repo state lives only in `.git/clot` and optional `clot.json`).
- **Release vs. source honesty:** Latest prebuilt release **`v0.9.0`** runs `check`, `secrets`, `paths`, `loc`, `hash`, `gate`, `land`, `submit`, `wt`, `issue`, and `pulse`. Source `main` (**`0.11.1`**) adds `clot mcp`, `clot lsp`, `clot explain --json`, and enhanced multi-stack `init --dry-run` suite detection (labeled `(source / 0.11.1)` below).

### 2. First Value in 10 seconds (reversible, zero changes to your repo)

Creates a disposable directory, writes a skipped test, proves `clot check .` catches `guard/test-tamper` with exit `1`, fixes it, reruns clean with exit `0`, and removes the temp directory automatically on exit:

```sh
(
  demo=$(mktemp -d) || exit 2
  trap 'rm -rf -- "$demo"' EXIT
  cd "$demo" || exit 2
  git init -q || exit 2
  printf '%s\n' "test.skip('demo', () => {})" > demo.test.ts
  status=0
  clot check . || status=$?
  [ "$status" -eq 1 ] || exit 2      # catches demo.test.ts:1 [guard/test-tamper]
  printf '%s\n' "test('demo', () => {})" > demo.test.ts
  clot check .                       # PASS (exit 0)
)
```

### 3. Run on your own repo (read-only first)

```sh
clot check .                  # anti-cheat, secrets, hygiene in <100 ms (exit 0 clean, 1 finding, 2 bad usage)
clot doctor . --json          # inspect environment & next setup step without writing files
clot init . --dry-run --json  # preview auto-detected Node, Bun, Python, Go, or Rust suites (0.11.1 expands stack detection)
```

### AI Agent prompt (paste into Claude Code, Codex, Gemini, or Cursor — read-only first)

```text
Use the installed clot binary. Run `clot version`, `clot doctor . --json`, `clot check . --format json`, and `clot init . --dry-run --json`. Summarize any findings with file, line, rule, and fix, plus the detected version. Stop before modifying files, writing clot.json, running test suites, or installing git hooks until I confirm.
```

- Try a [5-minute Node, Bun, Python, Go, or Rust quickstart](docs/QUICKSTART-STACKS.md).
- Want to contribute? Read [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md) (PRs from forks are welcome).

<br>

<div align="center">
<img src="assets/demo.svg" alt="clot scanning 6,607 files in 66.8 ms, opening a warm worktree in 2.6 ms, and hitting a 0.1 ms AVX2 suite receipt" width="820">
</div>

GitHub Actions was designed for humans opening 3 PRs a day. When 5 to 24 coding agents (Claude Code, Codex, Gemini, Cursor) ship nonstop on one machine, slow cloud runners, JS/TS linters, and duplicate `node_modules` worktrees burn minutes and gigabytes of RAM. `clot` replaces the hot local gate with one native compiled binary:

- **Sub-100 ms full-repo gate.** Scans 6,607 TypeScript files (57.3 MB) in **66.8 ms** using **7.2 MB RAM** with a signed `stat` cache on repeat runs (~80% less CPU), plus broken-path (`clot paths`), line-budget (`clot loc`), and AVX2 SHA-256 (`clot hash`) checks.
- **AI anti-cheat, secrets & hygiene.** Catches `.skip(`, `.only(`, `@ts-ignore`, `eslint-disable`, `# noqa`, 226 gitleaks-compatible secret rules + Shannon entropy, swallowed `catch {}` blocks, blast-radius and protected-path edits, and non-conventional commits.
- **Single-checkout OR instant warm worktrees.** Run agents on disjoint folders in one checkout (`GIT_INDEX_FILE` + `flock` + `/dev/shm` RAM verify), or recycle isolated worktrees (`clot wt`) in **2.6 ms** on Linux `ext4` with shared dependency symlinks.
- **Serialized merge train & self-hosted CI (`gate` / `land` / `submit` / `ci`).** Runs declared steps in parallel waves with signed HMAC-SHA-256 receipts, enforces `min_tests` floors so agents cannot delete tests, batches queued branches, and bisects/reverts red `main`.
- **Compiler-proven zero `.Net` & zero-`.Process` `clot-scan`.** No package in [`workspace.blood`](workspace.blood) grants `.Net`. The 0.8 MB `clot-scan` binary ([`core`](core/package.blood) + [`scan`](scan/package.blood)) omits both `.Net` and `.Process`, verified by `blood check`.
- **Post-quantum signed releases.** Every release's `SHA256SUMS` is dual-signed with **SLH-DSA-SHAKE-128s** (FIPS 205) and **Ed25519**, verified by `install.sh` and offline via `clot verify-release`.

## Zero-worktree CI

When multiple coding agents edit disjoint folders in the same repo, you do not need dozens of git worktrees or branches:

1. Give each agent a private `GIT_INDEX_FILE` scoped to its folder against `HEAD`.
2. Protect the atomic commit/queue handoff with a short `flock`.
3. Wake one single Linux `inotify` worker (zero polling loops) to export only the changed folder into `/dev/shm` RAM and verify it once with `clot check . --strict && clot secrets .`.

Use separate worktrees (`clot wt`) only when two tasks edit overlapping files.

-> [Full runnable recipe: Zero-worktree per-folder CI in Bash + Linux `inotify`](docs/ZERO-WORKTREE-CI.md).

## Build from source

<details>
<summary>Build from source (Blood 0.0.23 + Clang 16+)</summary>

```sh
git clone https://github.com/henriquemeireles7/clot.git
cd clot
blood check
blood test
sh scripts/build-all.sh
CLOT_INSTALL_DIR="$PWD/build" sh scripts/install-local.sh
export PATH="$PWD/build:$PATH"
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
clot issue done --proof "$(git rev-parse HEAD)" && clot pulse .
```

```text
  ci      pass f01834c26b (land, 4 min ago); 7 d: 58 runs, 0 red, p50 87 s; watcher on
  board   0 open, 0 in progress, 0 waiting, 0 stopped, 0 dead; fail rate 0%; cycle p50 55 min; 0 rule breaks
  flaky   no flaky steps
  cache   576 entries, 525.6 MiB
  wt      8 worktrees, 0 older than 3 days
clot pulse: healthy
```

Full reference: [docs/ISSUES-AND-PULSE.md](docs/ISSUES-AND-PULSE.md) (5-state queue, retries/waits, `--events`, beads JSONL import/export).

### MCP server for agents _(source / `0.11.1`)_

`clot mcp` is a Model Context Protocol server on stdin/stdout (JSON-RPC 2.0, one message per line, protocol `2025-06-18`; available on `main` / `0.11.1`, not yet in the `v0.9.0` archive). It has no network code: no HTTP, no sockets. Call `tools/list` to discover all 16 tools (`ready`, `issue_list`, `issue_show`, `issue_claim`, `issue_done`, `issue_create`, `check`, `secrets`, `explain`, `wt_open`, `wt_finish`, `submit`, `submit_status`, `lineage`, `pulse`, `fleet_status`). Each tool returns the same JSON as the matching `--json` command. Every tool takes an optional `root`, which must be a worktree of the repository the server started in (outside a repository, `root` is required). Add it to Claude Code (`.mcp.json` or `claude mcp add clot -- clot mcp`):

```json
{"mcpServers":{"clot":{"command":"clot","args":["mcp"]}}}
```

### Editor diagnostics _(source / `0.11.1`)_

`clot lsp` is a Language Server Protocol server on stdin/stdout (available on `main` / `0.11.1`, not yet in the `v0.9.0` archive). It scans the open buffer (not the saved file) with the same `check` rules and `secrets` pack as the gate, so a finding shows as a red or yellow underline while you type, offline. It reads `clot.json`, `.clot-secrets-ignore` and the secrets baseline from the workspace root once at start. Point any LSP client at the command `clot lsp`; in Neovim:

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

On a runner with a verified installation, scan first. Run configured steps only for trusted changes.

```yaml
- name: Run Clot
  run: |
    clot check . --format sarif > clot.sarif
    clot gate . --no-receipts
```

## The Blood Stack

| Component | What it does |
|---|---|
| [Blood](https://blood-lang.org) | Compiles the source. Prebuilt binaries run without the compiler. |
| [`clot`](package.blood) | Checks projects, runs suites and manages the merge queue. |
| [`clot-scan`](scan/package.blood) | Scans files without launching subprocesses. |
| [`clot-issue`](issue/package.blood) | Stores the local board in SQLite. |
| [`clot.lib`](docs/CLOT-LIB.md) | Provides reusable helpers without I/O permissions. |

## Good to know

Run `clot version` to identify your installed build. See the [toolchain file](blood-toolchain.toml) for the source compiler version.

- **Not a replacement for `oxlint`, `biome`, or `tsc`.** Those already do deep AST and type checks. `clot lint` runs them on the right files and caches their results; it does not reimplement them.
- **Token patterns, not a full parser.** `check` custom rules use SIMD literal matching; `rules` balances tokens and runs linear-time regexes without type information or `pattern-inside`, reporting any skipped rules.
- **Offline `act` and `.Process` scope.** Remote `uses:` actions and remote reusable workflows need the network and are skipped, never fetched. The full `clot` binary holds `.Process` to invoke `git` and the commands you declare in `clot.json`; use `clot-scan` when you want zero `.Net` and zero `.Process`.
- **Platform support.** Prebuilt binaries target **Linux x86-64** (AVX2, glibc 2.28+) and **macOS 15+ Apple Silicon**, with **Linux ARM64** added for the next release (`v0.11.1`). Windows users can run the Linux binary under **WSL2**; other targets can build from source with Blood + Clang 16+.

## License

Current source (`0.11.1`+) is licensed under [Apache License 2.0](LICENSE). Earlier `v0.9.0` archives shipped under the MIT License; see [NOTICE](NOTICE) for retained MIT attribution.
