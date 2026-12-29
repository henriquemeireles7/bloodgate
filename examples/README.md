# `clot` Examples

Starter configuration and runnable guides for integrating `clot` into any repository.

| Example / Guide | What it demonstrates | How to run |
|---|---|---|
| [`clot.json`](clot.json) | Complete starter policy: line budgets, anti-cheat rules, custom architecture rule, protected paths, commit trailers, worktree pool, and `min_tests` suite | Copy into a repo root or preview auto-detection with `clot init . --dry-run --json` |
| [5-Minute Stack Quickstarts](../docs/QUICKSTART-STACKS.md) | End-to-end setup for Node, Bun, Python, Go, and Rust repositories | Follow stack commands in `docs/QUICKSTART-STACKS.md` |
| [Zero-Worktree Per-Folder CI](../docs/ZERO-WORKTREE-CI.md) | Atomic `GIT_INDEX_FILE` + `flock` + Linux `inotify` + `/dev/shm` RAM verification for multi-agent repos | Copy the runnable Bash pipeline from `docs/ZERO-WORKTREE-CI.md` |
| [`clot` Agent Skill](../skills/clot/SKILL.md) | Read-only diagnostic workflow, exit codes (`0/1/2`), and safety rules for AI coding agents | Point Claude Code, Codex, Gemini, or Cursor at `skills/clot/SKILL.md` |

## Try `examples/clot.json` in a Disposable Repo

```sh
(
  demo=$(mktemp -d) || exit 2
  trap 'rm -rf -- "$demo"' EXIT
  cp examples/clot.json "$demo/clot.json"
  cd "$demo" || exit 2
  git init -q
  clot doctor . --json
  clot check . --format json
)
```
