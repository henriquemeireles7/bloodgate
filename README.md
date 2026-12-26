# bloodgate

**The sub-100 ms local gate, tech-debt ratchet, and serialized merge-queue engine for AI-coded repositories — written in [Blood](https://blood-lang.org).**

[![License: MIT](https://img.shields.io/badge/license-MIT-dc1f3a)](LICENSE)
[![Blood 0.0.23](https://img.shields.io/badge/Blood-0.0.23-dc1f3a)](https://blood-lang.org)
[![Offline](https://img.shields.io/badge/network-disabled%20at%20compile%20time-18191b)](package.blood)

AI coding agents (Claude Code, Codex, Gemini, Cursor) write 10x more commits per day than humans — and when 5 to 20 agents push simultaneously on one machine, Node/Bun lint scripts and parallel CI runs quickly blow through RAM and swap.

`bloodgate` compiles to a **~1.1 MB native binary** with **zero garbage collector**, **zero runtime dependencies**, and **no network capability at compile time** (`caps: [.Fs, .Env, .Stdio, .Clock, .Process, .Scheduler]`).

---

## Real-World Speed & Memory (5,687–6,601 file TypeScript monorepo, 57 MB)

Measured across 7 rounds on an 8-core Linux x86-64 machine:

| Mode | Files / Size | Median Wall Time | Pure Scan Time | Total CPU | Peak RAM |
|---|---:|---:|---:|---:|---:|
| Baseline JS/TS text linter (Bun) | 5,687 files (52.6 MB) | 1,242.0 ms | 1,242.0 ms | 1.75 s | 82.8 MB |
| **`bloodgate check --files`** (8 workers) | 5,687 files (52.6 MB) | **31.5 ms** (**39.4x faster**) | **27.1 ms** | **0.19 s** (9.2x less) | **6.4 MB** (12.9x less) |
| **`bloodgate check .`** (full dir walk, 8 workers) | 6,601 files (57.3 MB) | **71.7 ms** (min **48.6 ms**) | **64.6 ms** | **0.35 s** | **7.0 MB** |
| **`bloodgate queue enqueue --dry-run`** (parallel AVX2 SHA-256) | 6,601 files (57.3 MB) | **~100 ms** (min **53.2 ms**) | — | **0.12 s** | **7.9 MB** |

---

## What It Does

1. **Zero-Config Anti-AI-Slop & Secret Scanner (`bloodgate check`):**
   - `size/file-lines` — flags oversized AI-generated files (default >800 lines, exact LF/CRLF/Unicode line-break counting).
   - `deslop/junk-drawer-file` — catches `utils.ts`, `helpers.js`, `misc.py`, `common.ts`, `stuff.go`.
   - `deslop/untracked-todo` — catches `TODO`/`FIXME`/`XXX`/`HACK` comments without a ticket (`#123`, `PROJ-1`, `issues/1`).
   - `deslop/debug-output` — catches `console.debug(`, `breakpoint()`, `pdb.set_trace(`, `console.log("debug"|"here"|"xxx")`.
   - `deslop/swallowed-error` — catches empty `catch (e) {}` blocks.
   - `security/hardcoded-secret` — catches PEM private keys (`-----BEGIN ... PRIVATE KEY-----`), Stripe live keys, GitHub tokens, Slack tokens, and AWS access keys (**non-escapable**).
   - Supports explicit inline escapes (`bloodgate-ok: <reason >= 8 chars>` or `deslop-ok: <reason >= 8 chars>`) on non-security rules.
2. **Custom Policy & Architecture Boundary Rules (`bloodgate.json`):**
   - Define literal/case-insensitive `pattern` rules or `arch` rules that inspect `import`/`export`/`from`/`require(` lines to stop agents from importing private internal layers across package boundaries.
3. **Monotonic Tech-Debt Ratchets (`bloodgate ratchet`):**
   - Locks existing baseline counts in `.bloodgate-baseline.json`.
   - Fails CI (`exit 1`) if any agent increases a rule count above its baseline.
   - `bloodgate ratchet --update` lowers ceilings as debt is paid down and **refuses to raise them** unless `--force` is passed.
4. **Local Serialized Merge Queue & Fork-Point Receipt Cache (`bloodgate queue`):**
   - Enqueue submissions from multiple concurrent agent worktrees (`bloodgate queue enqueue --branch feat/x --cmd "bun test"`).
   - `bloodgate queue run` executes queued gates **strictly serialized** (preventing push-storm OOMs) and hashes the repo tree with parallel **AVX2 SHA-256** keyed to the fork point — reusing verified receipts in **0.1 ms** when unchanged.
5. **Agent-Native Output (`--format json | sarif | text`):**
   - Every finding and CLI error returns compact, token-efficient `violation / why / fix` fields for AI agents, plus **SARIF 2.1.0** for GitHub Code Scanning.

---

## Quickstart

### Install prebuilt binary (Linux x86-64 / macOS Apple Silicon)

No Blood compiler or Clang required:

```sh
curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
bloodgate version
bloodgate doctor .
bloodgate check .
```

### Build from source (Blood 0.0.23 + Clang 16+)

```sh
git clone https://github.com/henriquemeireles7/bloodgate.git
cd bloodgate
blood check
blood test
blood build -o build/bloodgate
./build/bloodgate check .
```

---

## Commands

```sh
# Zero-config scan of the current repository
bloodgate check .

# Compact JSON for AI agents (violation / why / fix)
bloodgate check . --format json

# Only scan files changed since origin/main (+ untracked files)
bloodgate check . --changed origin/main --strict

# GitHub Code Scanning SARIF 2.1.0 output
bloodgate check . --format sarif > bloodgate.sarif

# Lock a monotonic baseline and tighten it over time
bloodgate ratchet . --update --dry-run
bloodgate ratchet . --update

# Local serialized merge queue with fork-point SHA-256 receipt cache
bloodgate queue enqueue . --branch feat/fast-scan --cmd "npm test"
bloodgate queue run .
bloodgate queue status . --json

# Generate a starter bloodgate.json (preview with --dry-run)
bloodgate init . --dry-run

# Read-only environment & config health check
bloodgate doctor . --json
```

Exit codes: `0` pass, `1` blocking findings or ratchet/queue failure, `2` usage or config error.

---

## Configuration (`bloodgate.json`)

See [`examples/bloodgate.json`](examples/bloodgate.json) for a complete config with `arch` import boundaries and `pattern` migration rules.

---

## GitHub Actions

```yaml
- name: Run bloodgate
  run: |
    curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/bloodgate/main/install.sh | sh
    ~/.local/bin/bloodgate check . --format sarif > bloodgate.sarif
```

---

## Benchmarks

Run the included 7-round benchmark against any repository on your machine:

```sh
BLOODGATE_BIN=./build/bloodgate bun benchmarks/bench.ts /path/to/your/repo
```

## License

[MIT](LICENSE)
