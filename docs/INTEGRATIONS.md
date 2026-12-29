# Integrations — Editors, AI Agents & CI

`clot` ships zero-network MCP (`clot mcp`), Language Server Protocol (`clot lsp`), deterministic auto-fixing (`clot fix`), and SARIF/JSON output so it drops cleanly into every major editor, coding agent, and CI pipeline.

> [!TIP]
> Preview any editor config without modifying files first using `clot init --editor <name> --dry-run`. Pass `--apply` only when you want `clot` to write the file.

---

## GitHub Actions

Run `clot check` (with SARIF upload to GitHub Code Scanning), verify zero fixable anti-cheat issues with `clot fix --dry-run`, and emit a shareable receipt with `clot badge`:

```yaml
name: Clot Gate
on: [push, pull_request]

permissions:
  contents: read
  security-events: write

jobs:
  clot:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install clot (verified)
        run: |
          curl -fsSL https://raw.githubusercontent.com/henriquemeireles7/clot/main/install.sh | sh
          echo "$HOME/.local/bin" >> "$GITHUB_PATH"

      - name: Run clot check (SARIF + summary)
        run: |
          clot version
          clot check . --format sarif > clot.sarif
          clot secrets . --format json > /dev/null
          clot fix . --dry-run

      - name: Upload SARIF to GitHub Code Scanning
        if: always()
        uses: github/codeql-action/upload-sarif@v3
        with:
          sarif_file: clot.sarif

      - name: Emit proof receipt to Job Summary
        if: always()
        run: clot badge . --format markdown >> "$GITHUB_STEP_SUMMARY"
```

---

## Cursor

Preview or write `.cursor/mcp.json`:

```sh
clot init --editor cursor --dry-run
# clot init --editor cursor --apply
```

```json
{
  "mcpServers": {
    "clot": {
      "command": "clot",
      "args": ["mcp"]
    }
  }
}
```

Optional `.cursor/rules/clot.mdc` rule:

```markdown
---
description: Run clot local gate and deterministic fixes before committing
alwaysApply: true
---
- Run `clot check . --format json` and `clot secrets . --format json` after edits.
- Preview deterministic fixes with `clot fix . --dry-run --json` before running `clot fix . --apply`.
- Never suppress `guard/*` or `secrets/*` findings without explicit user approval.
```

---

## Claude Code

One-command CLI registration or `.mcp.json`:

```sh
claude mcp add clot -- clot mcp
# or preview/write repo-scoped .mcp.json:
clot init --editor claude --dry-run
```

```json
{
  "mcpServers": {
    "clot": {
      "command": "clot",
      "args": ["mcp"]
    }
  }
}
```

Add to `CLAUDE.md` (or run `clot setup-agent`):

```markdown
## Local checks with Clot
- Run `clot doctor . --json`, `clot check . --format json`, and `clot secrets . --format json`.
- Preview auto-fixes with `clot fix . --dry-run --json`; apply only with `clot fix . --apply`.
```

---

## OpenAI Codex CLI

Preview or write `.codex/config.toml`:

```sh
clot init --editor codex --dry-run
# clot init --editor codex --apply
```

```toml
[mcp_servers.clot]
command = "clot"
args = ["mcp"]
```

---

## VS Code

Preview or write `.vscode/mcp.json`:

```sh
clot init --editor vscode --dry-run
# clot init --editor vscode --apply
```

```json
{
  "servers": {
    "clot": {
      "type": "stdio",
      "command": "clot",
      "args": ["mcp"]
    }
  }
}
```

Optional `.vscode/tasks.json` task for one-shortcut local checks:

```json
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "clot: check",
      "type": "shell",
      "command": "clot check .",
      "problemMatcher": []
    },
    {
      "label": "clot: fix (dry-run)",
      "type": "shell",
      "command": "clot fix . --dry-run",
      "problemMatcher": []
    }
  ]
}
```

---

## Zed

Preview or write `.zed/settings.json` (wires both MCP context server and live LSP diagnostics):

```sh
clot init --editor zed --dry-run
# clot init --editor zed --apply
```

```json
{
  "context_servers": {
    "clot": {
      "command": {
        "path": "clot",
        "args": ["mcp"]
      }
    }
  },
  "lsp": {
    "clot": {
      "binary": {
        "path": "clot",
        "arguments": ["lsp"]
      }
    }
  }
}
```

---

## Neovim

Preview or write `.nvim/clot.lua` (or paste directly into your `init.lua`):

```sh
clot init --editor neovim --dry-run
# clot init --editor neovim --apply
```

```lua
vim.api.nvim_create_autocmd("FileType", {
  callback = function(ev)
    local root = vim.fs.root(ev.buf, { "clot.json", ".git" })
    if root then
      vim.lsp.start({
        name = "clot",
        cmd = { "clot", "lsp" },
        root_dir = root,
      })
    end
  end,
})
```

---

## Shell Completions & `NO_COLOR`

Generate native tab completions for `bash`, `zsh`, or `fish`:

```sh
# Bash
clot completions bash >> ~/.bashrc

# Zsh
mkdir -p ~/.zfunc
clot completions zsh > ~/.zfunc/_clot

# Fish
clot completions fish > ~/.config/fish/completions/clot.fish
```

`clot` respects [`NO_COLOR`](https://no-color.org/): when `NO_COLOR` is set and non-empty (e.g. `NO_COLOR=1 clot check .`), zero ANSI escape sequences are emitted.
