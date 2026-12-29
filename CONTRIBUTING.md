# Contributing to `clot`

Thank you for your interest in contributing to `clot`. Bug reports, documentation improvements, real-world benchmarks, and Pull Requests from outside contributors are welcome.

## Ways to Contribute

- **Report bugs or edge cases** using the [Bug Report](.github/ISSUE_TEMPLATE/bug_report.yml) form (include `clot version`, OS/architecture, and a minimal reproduction).
- **Propose features or rule packs** using the [Feature Request](.github/ISSUE_TEMPLATE/feature_request.yml) form or start a thread in [GitHub Discussions](https://github.com/henriquemeireles7/clot/discussions).
- **Improve docs and recipes** in `docs/` or `examples/`.
- **Submit code via Pull Request** from a fork.

## Prerequisites (Building from Source)

Prebuilt binaries do not require a compiler, but building from source requires:

- **Blood toolchain** pinned in [`blood-toolchain.toml`](blood-toolchain.toml) (`0.0.23`)
- **Clang 16+**
- **Git 2.30+**

## Local Development Workflow

1. Fork and clone the repository:
   ```sh
   git clone https://github.com/<your-handle>/clot.git
   cd clot
   ```
2. Run type checks and unit tests:
   ```sh
   blood check
   blood test
   ```
3. Build all three binaries (`build/clot`, `build/clot-scan`, `build/clot-issue`):
   ```sh
   sh scripts/build-all.sh
   CLOT_INSTALL_DIR="$PWD/build" sh scripts/install-local.sh
   ```
4. Run `clot` against itself before opening a PR:
   ```sh
   ./build/clot check . --strict
   ./build/clot secrets .
   ./build/clot gate .
   ```
5. For scanner, linter, or queue changes, verify performance stays within the sub-100 ms target using the benchmark harness:
   ```sh
   CLOT_BIN=./build/clot bun benchmarks/bench.ts /path/to/repo
   ```

## Engineering Invariants

Every change must uphold these core rules (enforced automatically by [`clot.json`](clot.json)):

1. **Zero `.Net` capability everywhere.** No package in [`workspace.blood`](workspace.blood) may request `.Net`. `clot` must prove at compile time that it cannot make network calls.
2. **Zero `.Process` in `clot.core`, `clot.scan`, and `clot.lib`.** `clot.lib` must remain pure (`caps: []`).
3. **Never weaken checks to pass.** Do not lower `min_tests` floors, disable rules, or add unjustified ignore pragmas.
4. **Zero-leak secret output.** `clot secrets` must never emit raw matched secret bytes in text, JSON, or SARIF output.
5. **Deterministic `--json` contracts.** New or updated commands should support `--json` with deterministic ordering and stable exit codes.
6. **Clean cross-platform git handling.** Quote and NUL-delimit (`-z`) git path listings and never assume hardcoded maintainer paths.

## Commit Style & Pull Requests

- Use **Conventional Commits** (`feat:`, `fix:`, `perf:`, `refactor:`, `docs:`, `test:`, `chore:`).
- Keep PRs focused on one logical change with tests covering the behavior or regression.
- **How fork PRs are checked:** `clot` intentionally runs zero GitHub Actions workflows so untrusted fork code never runs automatically on maintainer infrastructure. A maintainer reviews your diff and runs `clot gate` locally against your commit before merging.

## License

By contributing to `clot`, you agree that your contributions will be licensed under the repository's [LICENSE](LICENSE).
