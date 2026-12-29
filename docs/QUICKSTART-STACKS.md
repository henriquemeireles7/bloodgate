# Run your first test suite with Clot

Use [the current source build](../README.md#build-from-source) on your `PATH`, Git and one test runner below. Older releases may generate an empty `suites` list. Each example starts in its own temporary directory. If you have a project already, skip to [Run the checks](#run-the-checks) from its root.

## TypeScript with Node

Use Node 22.18+ and npm. This test needs no packages.

```sh
cd "$(mktemp -d)" && git init -q
printf '%s\n' '{"scripts":{"test":"node --test sum.test.ts"}}' > package.json
cat > sum.test.ts <<'TS'
import { test } from 'node:test'
import { strictEqual } from 'node:assert'
const sum = (a: number, b: number) => a + b
test('sum', () => strictEqual(sum(2, 3), 5))
TS
```

Clot suggests `npm run test`. With a test script and a Bun, pnpm or Yarn lockfile, it uses that package manager. Without a test script it suggests `node --test` or `bun test`. Specify file names in your test script if your runner needs them.

## TypeScript with Bun

Use Bun with a text lockfile. This example has no dependencies.

```sh
cd "$(mktemp -d)" && git init -q
printf '%s\n' '{"name":"example","private":true}' > package.json
printf '%s\n' '{"lockfileVersion":1,"workspaces":{"":{"name":"example"}},"packages":{}}' > bun.lock
cat > sum.test.ts <<'TS'
import { test, expect } from 'bun:test'
test('sum', () => expect(2 + 3).toBe(5))
TS
```

This minimal lockfile selects `bun test`. In a real project keep your own lockfile. Without one, add a `test` script and choose your runner in `clot.json`.

## Python

Activate an environment with `pytest` on the path. A root `pyproject.toml` selects `pytest`.

```sh
cd "$(mktemp -d)" && git init -q
printf '%s\n' '[tool.pytest.ini_options]' > pyproject.toml
printf '%s\n' 'def test_sum():' '    assert 2 + 3 == 5' > test_sum.py
```

## Go

With Go installed, create a local module. A root `go.mod` selects `go test ./...`.

```sh
cd "$(mktemp -d)" && git init -q
go mod init example.org/sum
cat > sum_test.go <<'GO'
package sum
import "testing"
func TestSum(t *testing.T) {
    if 2 + 3 != 5 { t.Fatal("wrong sum") }
}
GO
```

## Rust

Use Cargo and a local Rust toolchain. A root `Cargo.toml` selects `cargo test`.

```sh
cd "$(mktemp -d)" && git init -q
cargo init --lib --name example_sum --vcs none .
```

## Run the checks

Run this block after any one example. `doctor` prints the next step when the configuration is missing. The preview only reads manifests. Inspect the proposed commands before executing anything in an unfamiliar project.

```sh
clot doctor .
clot init . --dry-run
clot init .
clot check .
clot doctor .
clot pulse .
clot run . --format json
```

Look for `"ok":true`, `"suites_run":1` and the expected command in `results`. A suite counts a command, and Clot may not recognize every runner’s individual test count. A first run should have `cached_hits` equal to zero. Change the expected sum to 6 and repeat `clot run .` to see a failure.

For existing repositories, `init` refuses to overwrite `clot.json`. Merge the preview’s `suites` entries by hand. Multiple root manifests can select several suites. For subprojects, choose explicit working directories and commands. An older binary can use the same format, for example in a trusted Go project.

```json
{"suites":[{"id":"go-test","cmd":"go test ./..."}]}
```

See [Zero-worktree CI](ZERO-WORKTREE-CI.md) to check one folder without switching branches.
