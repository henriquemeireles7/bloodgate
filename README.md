<div align="center">

<img src="assets/bloodgate-logo.svg" alt="bloodgate" width="340">

<p><strong>The sub-100 ms local gate, tech-debt ratchet, and serialized merge queue for AI-coded repos.</strong><br>
Written in <a href="https://blood-lang.org">Blood</a>. One 1.1 MB binary. Zero network access at compile time.</p>

<p>
  <a href="https://github.com/henriquemeireles7/bloodgate/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/henriquemeireles7/bloodgate/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/henriquemeireles7/bloodgate/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/henriquemeireles7/bloodgate?color=dc1f3a&amp;label=release"></a>
  <img alt="Blood 0.0.23" src="https://img.shields.io/badge/Blood-0.0.23-dc1f3a">
  <img alt="No Network Cap" src="https://img.shields.io/badge/network-none%20at%20compile%20time-18191b">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-18191b"></a>
</p>

<p>
  <a href="#quickstart">Quickstart</a> ·
  <a href="#benchmarks">Benchmarks</a> ·
  <a href="#what-it-catches">What it catches</a> ·
  <a href="#merge-queue--receipts">Merge queue</a> ·
  <a href="#configuration">Config</a> ·
  <a href="#good-to-know">Good to know</a>
</p>

<br>

<img src="assets/demo.svg" alt="bloodgate scanning 6,601 files in 71.7 ms and running the local serialized merge queue" width="820">

</div>

When 5 to 20 AI coding agents (Claude Code, Codex, Gemini, Cursor) push commits on the same machine, JS/TS linters and parallel pre-push hooks quickly eat gigabytes of RAM and push the host into swap.

`bloodgate` replaces the hot local gate layer with one compiled Blood binary:

- **Fast enough to run on every save or commit.** Scans 5,687 files (52.6 MB) in **31.5 ms** using **6.4 MB RAM** (**39.4x faster** and **12.9x less RAM** than our previous Bun/TS linter).
- **Stops AI slop and cross-layer leaks.** Built-in checks for oversized files, junk-drawer filenames, untracked TODOs, leftover debug calls, swallowed `catch {}` blocks, hardcoded secrets, custom patterns, and forbidden `import` boundaries.
- **Ratchets that only move down.** Locks existing debt in `.bloodgate-baseline.json`, fails if an agent adds 1 more violation, and tightens ceilings automatically as debt shrinks.
- **Serialized local merge queue.** Runs queued agent branches one at a time and caches verified fork-point receipts with parallel AVX2 SHA-256 (0.1 ms cache hits).
- **Token-efficient output.** Emits compact `violation / why / fix` JSON for agents, plus SARIF 2.1.0 for GitHub Code Scanning.
- **Offline by construction.** [`package.blood`](package.blood) grants `[.Fs, .Env, .Stdio, .Clock, .Process, .Scheduler]` with no `.Net` capability.

## Quickstart

### Install prebuilt binary (Linux x86-64 and macOS Apple Silicon)

No Blood compiler or Clang needed. The installer verifies SHA-256 before placing `bloodgate` in `~/.local/bin`:

```sh
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
```

Run it on any repo with zero config:

```sh
bloodgate doctor .
bloodgate check .
bloodgate check . --format json
```

<details>
<summary>Build from source (Blood 0.0.23 + Clang 16+)</summary>

```sh
git clone https://github.com/henriquemeireles7/bloodgate.git
cd bloodgate
blood check
blood test
blood build -o build/bloodgate
./build/bloodgate check . --strict
```

</details>

## Benchmarks

Measured across 7 rounds on a real 57.3 MB TypeScript monorepo (8-core Linux x86-64, parity verified finding-for-finding against the original Bun/TS linter):

| Mode | Files / Size | Median Wall | Pure Scan | Total CPU | Peak RAM |
|---|---:|---:|---:|---:|---:|
| Baseline JS/TS linter (Bun) | 5,687 files (52.6 MB) | 1,242.0 ms | 1,242.0 ms | 1.75 s | 82.8 MB |
| **`bloodgate check --files`** (8 workers) | 5,687 files (52.6 MB) | **31.5 ms** (**39.4x faster**) | **27.1 ms** | **0.19 s** (9.2x less) | **6.4 MB** (12.9x less) |
| **`bloodgate check .`** (full dir walk, 8 workers) | 6,601 files (57.3 MB) | **71.7 ms** (min **48.6 ms**) | **64.6 ms** | **0.35 s** | **7.0 MB** |
| **`bloodgate queue enqueue --dry-run`** (AVX2 SHA-256) | 6,601 files (57.3 MB) | **~100 ms** (min **53.2 ms**) | | **0.12 s** | **7.9 MB** |

Run the benchmark on your own repo:

```sh
BLOODGATE_BIN=./build/bloodgate bun benchmarks/bench.ts /path/to/your/repo
```

## What it catches

| Rule | Severity | What it catches | Escapable? |
|---|---|---|---|
| `size/file-lines` | warn | Files over 800 lines (exact LF, CRLF, and Unicode line breaks) | Config (`--max-lines`) |
| `deslop/junk-drawer-file` | warn | `util(s)`, `helper(s)`, `misc`, `common`, `stuff` filenames | Config |
| `deslop/untracked-todo` | warn | `TODO`, `FIXME`, `XXX`, `HACK` comments without `#123` / `PROJ-1` / `issues/1` | `bloodgate-ok:` |
| `deslop/debug-output` | warn | `console.debug(`, `breakpoint()`, `pdb.set_trace(`, `console.log("debug"\|"here"\|"xxx")` | `bloodgate-ok:` |
| `deslop/swallowed-error` | error | Empty `catch (e) {}` blocks in JS/TS | `bloodgate-ok:` |
| `security/hardcoded-secret` | error | PEM private keys, Stripe live keys, GitHub/Slack tokens, AWS `AKIA` keys | **No** |
| Custom `pattern` & `arch` | custom | Any literal/case-insensitive rule or forbidden `import`/`require(` boundary in `bloodgate.json` | Configurable |

Inline escapes require a real reason of at least 8 characters: `// bloodgate-ok: intentional benchmark fixture` (also accepts `deslop-ok:`).

## Merge queue & receipts

Multiple agents pushing at once can enqueue into a single local queue file so gates run one at a time instead of spiking RAM:

```sh
# Enqueue a branch with a fork-point SHA-256 tree hash
bloodgate queue enqueue . --branch feat/payments --cmd "bun test"

# Run queued gates strictly serialized (reuses matching fork-point receipts in 0.1 ms)
bloodgate queue run .

# Check pending jobs, pass/fail counts, and cache hits
bloodgate queue status . --json
```

## Commands

```sh
bloodgate check .                          # Zero-config scan
bloodgate check . --changed origin/main    # Only git-changed + untracked files
bloodgate check . --format json            # Compact violation/why/fix JSON for agents
bloodgate check . --format sarif           # SARIF 2.1.0 for GitHub Code Scanning
bloodgate ratchet . --update --dry-run     # Preview monotonic baseline tightening
bloodgate ratchet . --update               # Lock ceilings lower (refuses to raise without --force)
bloodgate init . --dry-run                 # Preview starter bloodgate.json
bloodgate doctor . --json                  # Read-only environment and config check
```

Exit codes: `0` pass, `1` blocking findings or ratchet/queue failure, `2` usage or config error.

## Configuration

Generate a starter config with `bloodgate init .` or copy [`examples/bloodgate.json`](examples/bloodgate.json).

## GitHub Actions

```yaml
- name: Run bloodgate
  run: |
    curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
    ~/.local/bin/bloodgate check . --format sarif > bloodgate.sarif
```

## Good to know

`bloodgate` is v0.1 and built on Blood `0.0.23` (early pre-alpha). A few honest boundaries:

- **Not a replacement for `oxlint`, `biome`, or `tsc`.** Those already run in Rust/Go/TS for deep AST and type checks. `bloodgate` handles fast repo-wide anti-slop rules, ratchets, architecture boundaries, and local merge-queue gating alongside them.
- **Literal matching for custom rules.** Custom rules use fast SIMD literal/substring matching (`any_of`, `unless`, `case_insensitive`) rather than backtracking regexes.
- **Platform floor.** Prebuilt binaries target Linux x86-64 (AVX2, glibc 2.28+) and macOS 15+ Apple Silicon.

## License

[MIT](LICENSE)
