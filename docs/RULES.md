# Rules, Scanning & Configuration

[← Back to README](../README.md)

## What `clot check` catches

| Rule | Severity | What it catches | Escapable? |
|---|---|---|---|
| `guard/test-tamper` | error | `.skip(`, `.only(`, `xit(`, `xdescribe(`, `t.Skip(`, `#[ignore]`, `@ts-ignore`, `@ts-expect-error`, `eslint-disable`, `oxlint-disable`, `biome-ignore`, `# noqa` | `clot-ok:` |
| `security/hardcoded-secret` | error | PEM private keys, Stripe live keys, GitHub/Slack tokens, AWS `AKIA` keys | **No** |
| `security/high-entropy` | error | Shannon-entropy >= 4.5 secret/token/Bearer values (24 to 128 chars) | `clot-ok:` |
| `hygiene/conflict-marker` | error | Unresolved `<<<<<<<`, `=======`, `>>>>>>>` merge conflict markers | **No** |
| `hygiene/sensitive-file` | error | Committed `.env`, `.env.local`, `.pem`, `.p12`, `.pfx`, `.key`, `id_rsa` (allows `.env.example`) | **No** |
| `hygiene/oversized-binary` | warn | Binary files over `max_binary_bytes` (default 1 MB) | Config |
| `guard/protected-path` | error | Diffs touching `protected_paths` (checked on all git paths, including binaries) | `--allow-protected` |
| `guard/blast-radius-*` | error | Diffs exceeding `max_changed_files` or `max_changed_lines` | Config / CLI |
| `commit/*` | error | Non-conventional subjects, `WIP`/`fixup!` commits, subjects > 100 chars, missing trailers | Config |
| `deslop/swallowed-error` | error | Empty `catch (e) {}` blocks in JS/TS | `clot-ok:` |
| `deslop/untracked-todo` | warn | `TODO`, `FIXME`, `XXX`, `HACK` comments without `#123` / `PROJ-1` / `issues/1` | `clot-ok:` |
| `deslop/debug-output` | warn | `console.debug(`, `breakpoint()`, `pdb.set_trace(`, `console.log("debug"\|"here"\|"xxx")` | `clot-ok:` |
| `deslop/junk-drawer-file` | warn | `util(s)`, `helper(s)`, `misc`, `common`, `stuff` filenames | Config |
| `size/file-lines` | warn | Files over 800 lines (exact LF, CRLF, and Unicode line breaks) | Config (`--max-lines`) |
| `size/function-complexity` | warn | JS/TS/Python functions above `max_function_complexity` (off by default): ESLint `complexity` counts for JS/TS, Ruff `C901` counts for Python | Config (`--max-complexity`) |
| `deslop/duplication` | warn | Copy-pasted 12+ line blocks across files (`--duplication` or `--deep`) | Config (`--dup-lines`) |
| `deslop/unused-export` | warn | Exported functions/types/consts never referenced in another file (`--unused-exports` or `--deep`) | `clot-ok:` |
| `drift/missing-path` | warn | Quoted repo paths naming no tracked file (`clot paths`; test files are skipped unless named in `--files`) | `clot-ok:` |
| Custom `pattern` & `arch` | custom | Literal/case-insensitive rules or forbidden `import`/`require(` layer boundaries in `clot.json` | Configurable |

Inline escapes require a reason of at least 8 characters: `// clot-ok: intentional benchmark fixture` (also accepts `deslop-ok:` and `bloodgate-ok:`).

## Incremental Scan Cache & Capability Proof

- **Signed stat-based scan cache.** On repeat runs of `clot check .`, a signed per-file cache (size, mtime, ctime, inode) replaces each unchanged file's read and scan with one `stat`, and a signed directory cache replaces each unchanged directory's listing with one `stat` (adding, removing, or renaming an entry moves its mtime and ctime), cutting repeat-check CPU by about 80%. An edit that restores an old mtime still moves ctime; a forged or foreign cache is ignored; a new config or clot build starts empty. Set `CLOT_NO_SCAN_CACHE=1` to disable it. `--duplication`, `--unused-exports`, and `clot-scan` always read every file.
- **Broken repo-path & line-budget gates (`paths`, `loc`, `hash`).** Catches AI-hallucinated or stale quoted file paths across thousands of files in ~48 ms (`clot paths`), counts exact splitlines budgets (`clot loc`), and computes parallel AVX2 SHA-256 file & tree digests (`clot hash`).
- **Diff blast-radius, protected paths & commit gates.** Blocks runaway edits over N files/lines, guards `payments/`/`auth/`/`.github/workflows/` on all file types, checks `--staged` files in <20 ms, enforces Conventional Commits + required trailers + `--max-chars`, and installs `pre-commit`/`commit-msg`/`pre-push` hooks in one command.
- **No `.Net` capability, scoped honestly.** No package in [`workspace.blood`](../workspace.blood) grants `.Net`, so clot's own code cannot open a socket. The full `clot` binary holds `.Process` to run `git` and the commands you declare in `clot.json`.
- **`clot-scan`: zero `.Net` and zero `.Process` by compiler proof.** Built from [`core`](../core/package.blood) and [`scan`](../scan/package.blood), whose caps leave out both `.Process` and `.Net`. If any reachable code could spawn a program or open a socket, `blood check` refuses to build it. Use it for untrusted PRs, sandboxes, and pre-receive hooks.

## Configuration

Generate a starter config with `clot init .` or copy [`examples/clot.json`](../examples/clot.json).

```sh
clot check .
clot check . --deep --format json
clot check . --staged
clot paths .
clot loc .
clot hash .
```
