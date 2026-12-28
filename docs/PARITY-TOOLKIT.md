# Worktrees, Merge Queue, Caching & Parity Toolkit

[← Back to README](../README.md)

## Fast Worktrees (`wt`)

Keep a warm pool of clean worktrees with content-addressed `bun.lock` -> `node_modules` symlinks (installed once per lockfile blob SHA, 0 extra bytes per worktree, coordinated via OS `flock`):

```sh
# Pre-warm 4 clean worktrees + shared node_modules cache
clot wt pool . --size 4

# Claim a warm worktree in ~3 ms (instant if SHA matches; resets cleanly if SHA moved)
clot wt open . --name feat-payments --json

# Open one and start a command in it: cwd is the worktree, env adds CLOT_WT_PATH, CLOT_WT_NAME,
# CLOT_WT_BRANCH and the `wt env` ports/.env; stdio is the terminal's; clot exits with its code
clot wt open --name feat-payments --exec claude
clot wt open --name feat-payments --exec "claude --resume" -- --model opus

# Finish: recycles into the warm pool while it has room (keeps the folder, so build caches stay
# warm), else removes; --recycle / --remove force either. Refuses if dirty, if it holds commits no
# branch, remote or tag has, or if pointed at the main repo root; --force overrides
clot wt finish /path/to/worktree

# Reap stale clean worktrees automatically
clot wt pool . --prune --max-age-min 60
```

## Merge Queue & Affected Suites

```sh
# Install pre-commit, prepare-commit-msg, commit-msg, and pre-push git hooks (backs up existing hooks)
clot hooks install .

# Validate a commit message and required trailers
clot commit-msg .git/COMMIT_EDITMSG

# Run only affected test suites, enforce test-count floors, and reuse 0.1 ms AVX2 receipts
clot run . --changed origin/main --json

# Enqueue agent branches into the flock-serialized local merge queue
clot queue enqueue . --branch feat/payments --cmd "bun test"
clot queue run .
clot queue status . --json
```

## Test files cached by what they actually read (`clot test`)

`clot test` runs each test file on its own and, on Linux, under `strace`. The trace says which files the run read,
which directories it listed and which paths it probed and found missing. A pass becomes a signed receipt with those paths
and their states. Next time, if every one still holds, the file's JUnit result is replayed in about a millisecond.

```sh
clot test --files-from suite.txt --junit report.xml                  # bun test by default, 8 workers
clot test tests/a.test.ts --run 'vitest run {file} --reporter=junit --outputFile={junit}'
clot test --files-from suite.txt --shadow                             # run everything anyway; flags any hit that would have lied
```

What keeps a hit honest:
- Only passes are cached. A run that writes inside the repository, or whose trace cannot be resolved, is never cached.
- A dependency changed in the 2 seconds before its run started is not trusted (the racy-clean rule git uses).
- `--key FILE`, `--key-cmd CMD` and `--key-env NAME` add inputs a trace cannot see, such as a toolchain version.
- System paths (/usr, /etc, /proc, temp dirs) and `node_modules` are left out; `--ignore PATH` adds more, `--trace never` turns caching off.
- A file that fails to cache is not traced again for its next 10 misses, so a test that can never be cached stops paying for the trace.

A test runner that sends work to another machine hides those reads from the trace, so trace the local run.

## Blood scripts that start in milliseconds (`clot x`)

`clot x` runs a one-file Blood script from a build cached by its source and the compiler's identity. A cached run
starts the binary straight away, with no compiler process in between; the first run, or any edit, builds once.

```sh
clot x tools/report.blood --since 7d     # flags before the script are clot's, the rest are the script's
clot x --where tools/report.blood        # build if needed, print the cached binary's path
clot x --dev --rebuild tools/report.blood
```

Make a script executable with `#!/usr/bin/env -S clot x` as its first line. A script that does not build is handed
to `blood run`, so its errors point at your file. The cache lives in `$XDG_CACHE_HOME/clot/x` (`CLOT_CACHE_DIR`
moves it, `CLOT_BLOOD` picks the compiler). On this server, a cached hello world took 4 ms with `clot x`, 11-19 ms
with `blood run` and 19-24 ms for `bun -e 1`.

## Parity Toolkit

The jobs teams usually spread over `act`, pre-commit/lefthook, Turborepo/Nx, gitleaks, Semgrep, a lint runner and a merge queue, in the same binary and with the same zero-network rule. Each command takes `--json`, and the finding commands also take `--sarif`.

```sh
# GitHub Actions on this machine: needs order, matrix, if:, GITHUB_ENV/OUTPUT, containers when docker/podman exist
clot act --list
clot act --workflow ci --job test --event push
clot act --ref refs/tags/v1.2.0 --base main --var region=eu --var-file .vars
clot act schedule                     # every on.schedule cron and its next fire time (UTC)

# Your existing .pre-commit-config.yaml or lefthook.yml, run on the staged snapshot
clot hooks run pre-commit            # --all-files, --no-fix, --no-stash, --jobs N
clot hooks list

# Workspace graph and affected packages (package.json, pnpm, tsconfig references, workspace.blood)
clot graph --dot
clot affected --changed origin/main --run "bun test"
clot cache log test                  # replay the log of a cached gate step

# Secrets: gitleaks-level rule pack, entropy, git history, baseline and .gitleaksignore
clot secrets                         # --staged, --changed, PATHS
clot secrets --history --since v0.2.0 --update-baseline
clot secrets --config .gitleaks.toml --max-decode-depth 3 --max-archive-depth 2
clot secrets --verify                # runs your own checker per secret; clot stays offline

# Structural rules: Semgrep-style patterns with $X metavariables and ... ellipses
clot rules --pattern 'eval(...)' --lang ts
clot rules list

# The repo's own linters (eslint, oxlint, biome, tsc, ruff), changed files, one finding format
clot lint                            # --all-files, --tool oxlint,tsc, --fix, --no-cache
clot lint list

# Pinned tool versions against what is installed, offline (.tool-versions, mise.toml, .nvmrc, .python-version, rust-toolchain, go.mod, package.json engines)
clot tools check                     # exit 1 on a mismatch or a missing tool; tools list shows the pins

# Diff coverage: the share of changed lines the tests ran (lcov or Cobertura report)
clot coverage diff --lcov coverage/lcov.info --min 80   # --cobertura coverage.xml, --base REF

# Worktrees for many agents: own ports + .env, listing, safe cleanup, copy-on-write outputs
clot wt env . --owner claude-1 --task payments && set -a && . ./.clot-wt.env && set +a
clot wt list
clot wt gc --max-age-h 24 --dry-run
clot wt cow                          # node_modules, dist, ... from the main worktree

# Merge train: gate branches together, bisect a red batch, fast-forward the green ones
clot train feat/a feat/b feat/c --batch 4
clot train feat/a feat/b --predict      # which queued branches clash (git merge-tree), lands nothing
clot queue approve feat/a --by alice

# Stacked branches: each one on top of the last, restacked and landed in order
clot stack new feat/part-2            # --parent feat/part-1
clot stack list
clot stack restack                    # after a parent moved: rebase --onto, parents first
clot stack land                       # the current branch and the ones under it, through the train

# Workflows: lint them, re-run only what failed, real services: containers
clot act lint                         # keys, expressions, contexts, needs cycles, unpinned actions
clot act --failed                     # failed jobs from the last run plus their dependents

# Hooks: move off pre-commit, lefthook or husky, see which job is slow
clot hooks migrate --dry-run
clot hooks stats
clot branch-check                     # branch_rules: naming pattern, protected names, length

# Tasks across workspace packages, cached by inputs, ^build runs dependencies first (Turborepo-style)
clot task build test --affected --explain
clot task build --filter '...[origin/main]' --filter '!docs'   # changed since main, plus dependents
clot task web#build --only -- --minify   # one package's task, no deps, extra args to the script
clot task test --fail-fast --summarize   # stop on the first failure; run JSON under the state dir
clot task build --graph --mermaid        # the task graph (dot without --mermaid); runs nothing
clot task test --watch                   # run again whenever an input file changes
clot ls --filter 'web...'                # packages, dirs, dependencies and tasks
clot prune web --docker --out out        # web + its workspace deps + root files: out/json, out/full
clot boundaries                          # imports that leave their package or skip package.json

# Copy-paste by tokens (formatting-proof), and structural rules that repair
clot dup --renamed --threshold 3      # also matches renamed variables; fails over 3%
clot rules --fix --dry-run

# Many agents at once: clashing edits, their own database, a disk budget
clot wt conflicts                     # same file or same lines changed in two worktrees
clot wt env --isolate-db              # DATABASE_URL, REDIS_URL, ... get this worktree's own db
clot wt gc --max-disk 20G --dry-run   # removes the oldest clean worktrees until under budget

# Flaky steps: retried, ranked, quarantined while being fixed
clot flaky                            # --window 50, flaky clear

# Workflows with inputs, an event payload and secrets that never reach the logs
clot act --input env=prod --eventpath event.json --secret-file .secrets

# Lint only what you changed, or freeze today's findings and fail only on new ones
clot lint --new-only                  # findings on changed lines only (--staged in pre-commit)
clot lint --update-baseline && clot lint --baseline lint-baseline.json
clot hooks doctor                     # why a hook did not run

# Caches: what they hold and how to trim them; diffs from the last green CI run
clot cache stats
clot cache prune --max-size 2G --max-age-d 30 --dry-run
clot affected --base last-green --run "bun test"

# Many agents: save work without stash, claim paths, keep every branch current
clot wt checkpoint --message "before refactor" && clot wt restore latest
clot wt lease src/api --owner claude-1 --note "auth rewrite"   # --list, --release
clot wt sync --dry-run                # rebase clean worktrees that are behind origin/main

# Worktree shapes and upkeep (git's own worktree features, kept in step with the pool)
clot wt open . --name fix --branch fix/login     # on a new branch (default: detached)
clot wt open . --name docs --sparse docs,site    # only these folders; --no-checkout for none
clot wt lock <path> --reason "long build" && clot wt unlock <path>   # gc and pool prune skip locked
clot wt move <from> <to> && clot wt repair <path>
clot wt orphans --apply              # pool folders git forgot, stale .git/*.lock files
clot wt config core.hooksPath .githooks --path <worktree>   # one worktree only

# Gate: why each step ran, and how it has done lately
clot gate --explain
clot gate --stats

# Merge queue: jump the line, leave it, and see when you land
clot submit --priority high
clot submit --cancel
clot submit --status                  # position and ETA from recent train times

# Merge queue: speculative windows, partitions, merge methods, a freeze
clot train feat/a feat/b feat/c feat/d --parallel 4   # four stacked tips gated side by side
clot train feat/a --merge-method squash                # rebase (default) | squash | merge
clot submit --merge-method merge
clot queue pause --reason release --for 2h            # --allow-high keeps the hotfix lane open
clot queue resume
```

### Detailed behavior

- **`act --input`** fills `inputs.*` and `github.event.inputs.*` (defaults come from the workflow's `workflow_dispatch` inputs) and switches the event to `workflow_dispatch`. **`--eventpath`** loads a JSON payload into `github.event.*` and `$GITHUB_EVENT_PATH`. **`--secret-file`** reads `NAME=value` lines and is then the only source of `secrets.*`: every secret value, and anything a step prints with `::add-mask::`, shows as `***` in logs, tails and the JSON report (values of 2+ characters). Without it, act keeps mapping your environment to `secrets.*`, unmasked.
- **Reusable workflows:** a job with `uses: ./.github/workflows/x.yml` runs that workflow's jobs in its place (named `caller / job`), with its `with:` as inputs and only the secrets it maps (or all of them with `secrets: inherit`). A job that `needs:` the caller waits for all of them. Its `on.workflow_call.outputs` come back as `needs.<caller>.outputs.*`. A remote reusable workflow needs the network and is skipped.
- **`act`** runs `run:` steps natively. `actions/checkout`, `upload-artifact`/`download-artifact` and `setup-node`/`python`/`go`/`java` have local stand-ins; any other remote `uses:` step is reported as skipped, never fetched. Local actions run as composite (with their own `steps.*` and `inputs.*`, outputs passed back), node (`pre`, `main`, `post` with `pre-if`/`post-if` and `STATE_*`) or docker actions.
- **`actions/cache`** (and `cache/restore`, `cache/save`) keeps caches in the state dir: exact `key` hit, then the newest `restore-keys` prefix match, `cache-hit` output, saved after the job only on a miss. **`hashFiles()`** hashes the matching files (globs, `!` excludes) as GitHub does, so keys match between runs.
- **Workflow commands:** `::error`/`::warning`/`::notice` with `file`, `line` and `title` show up as annotations in the report, `$GITHUB_STEP_SUMMARY` as the job summary, plus `::group::`, `::add-mask::`, `::stop-commands::` and `$GITHUB_STATE`.
- **Matrix and concurrency:** `include`/`exclude`, `fail-fast` (a failed matrix job cancels its siblings, on by default), `max-parallel`, `continue-on-error`, and `concurrency:` groups on workflows and jobs (`cancel-in-progress` cancels the older run, across terminals, under a file lock).
- **Events and filters:** `--ref` and `--base` set the branch, tag or pull-request base that `branches`, `tags` and `paths` filters see (GitHub glob rules: `*`, `**`, `?`, `+`, `[a-z]`, `!` negation). `--var NAME=value` and `--var-file` fill `vars.*`. `run-name`, `environment` and expression functions such as `fromJSON`, `toJSON`, `format`, `join`, `contains` and `startsWith` are evaluated.
- **`on: schedule`** crons follow POSIX rules (when both day fields are set, either one fires; names such as `MON` and `JAN`; `7` is Sunday). **`on: workflow_run`** runs after the named workflows finish, with `types` and `branches` filters and `github.event.workflow_run.conclusion`, up to 3 levels, as on GitHub. With `"ci_workflows": true` in `clot.json`, the CI watcher runs push workflows on each new tip, fires due crons (catching up at most the last 60 minutes after downtime), and a failing workflow job turns that commit red.
- **Containers:** with docker or podman on PATH, `container:` starts the image once per job with the work tree mounted at the same path, and every `run:` step runs inside it (bash when the image has it, else sh). With `services:`, the job gets its own network, so the job container reaches `postgres:5432` by service id. `uses: docker://image` steps and local Docker actions (an image or a Dockerfile) run with `INPUT_*`, `args` and `entrypoint`. Without an engine, or with `--no-services`, the job runs here and the report says so.
- **Remote runners:** `"act_runners": [{ "labels": ["macos", "arm64"], "exec": "ssh mac" }]` in `clot.json` sends a job whose `runs-on` labels all match (plus the implicit `self-hosted`) to that machine. clot copies the work tree there with tar over `exec`, runs `clot act remote-job` with a job ticket on stdin (only the secrets the job names), and brings back the result, outputs, log and summary. `exec` is your own command (`ssh host`, `sh -c` for this machine); clot itself opens no connection, and `clot` must be installed on the runner.
- **`hooks run`** saves unstaged edits to a patch, runs fixers one at a time and checkers in parallel, then puts the patch back. If the patch conflicts, it keeps the file and prints its path, so no edit is lost. Hooks from remote pre-commit repos run through built-in stand-ins for 28 of the pre-commit-hooks ids, with upstream's flags, file filters and messages: text fixers (`trailing-whitespace`, `end-of-file-fixer`, `mixed-line-ending`, `fix-byte-order-marker`, `file-contents-sorter`, `pretty-format-json`), format checks (`check-json`, `check-yaml`, `check-toml`, `check-xml`), Python checks (`debug-statements`, `check-docstring-first`, `name-tests-test`), git checks (`check-added-large-files`, `check-case-conflict`, `check-executables-have-shebangs`, `check-shebang-scripts-are-executable`, `check-symlinks`, `destroyed-symlinks`, `forbid-new-submodules`, `forbid-submodules`, `no-commit-to-branch`) and the rest (`check-merge-conflict`, `detect-private-key`, `detect-aws-credentials`, `check-byte-order-marker`, `check-illegal-windows-names`, `check-vcs-permalinks`). `check-yaml` checks structure (indentation, duplicate keys, aliases, tags, flow brackets, documents) rather than building values; `pretty-format-json` keeps numbers longer than 15 digits as written. As upstream, `check-merge-conflict` looks only while a merge or rebase is under way (or with `--assume-in-merge`), and `detect-private-key` matches only the exact key headers, so code or docs that mention keys pass. Read-only stand-ins share one pass over the files, so each file is read once. A remote hook without a stand-in (for example `check-ast`, `requirements-txt-fixer`, `double-quote-string-fixer`) is reported as "needs network" and is not run.
- **`affected`** marks the packages under the changed files plus everything that depends on them. A root lockfile or shared manifest marks every package. `--run` runs a command in each one, in dependency waves, and a failure blocks only its dependents.
- **`secrets`** skips placeholders, code expressions and test fixtures in its generic entropy, JWT and Stripe test-key rules. Other known-format tokens (cloud keys, GitHub/Slack tokens, live Stripe keys, private keys) still fire everywhere.
- **`secrets` and gitleaks configs:** 226 built-in rules, most of them gitleaks' own. An existing `.gitleaks.toml` (or `$GITLEAKS_CONFIG`, or `--config`) is read as-is: `[[rules]]` with `regex`, `secretGroup`, `entropy`, `keywords`, `path`; per-rule and global `[[allowlists]]` (`regexes` with `regexTarget`, `paths`, `stopwords`, `commits`, `condition = "AND"`, `targetRules`); and `[extend]` with `useDefault`, `path` and `disabledRules`. As in gitleaks, a file with rules and no `useDefault = true` replaces the built-in pack. Composite rules use `[[rules.required]]` (`withinLines`, `withinColumns`) and `skipReport = true` for parts that only feed another rule. The same fields go in `clot.json` under `secrets` (`rules`, `allowlists`, `disabled_rules`, `use_default`); a rule there with a built-in id changes only the fields it sets. A rule with only a `path` reports the file itself.
- **`secrets` decoding and archives:** base64, hex and `%XX` runs that decode to printable text are scanned again, layer by layer, up to `max_decode_depth` (default 5, `0` = off); a finding says the depth it came from, and a secret already visible is not reported twice. zip (stored and deflate), jar/whl/docx-style zips, tar and gzip/tgz files are opened and their members scanned as `archive!member`, archives inside archives down to `max_archive_depth` (default 2). Archives over 64 MB, members over 4 MB, encrypted and zip64 entries are skipped, and one file unpacks at most 64 MB in total across all its nesting levels (sizes in archive headers are not trusted). Archives are opened in work-tree scans, not in `--staged` or `--history`. Text files of any size are scanned (over 4 MB in pieces cut at line ends, never inside a line, with the file's own line numbers), long lines included; only the `generic-high-entropy` guess skips lines over 4 KB, which are mostly minified code. A folder that is not a git repository is walked whole (`.git` folders left out), and a folder or file named on the command line that does not exist is an error (exit 2), not a pass.
- **`secrets --verify`** never goes online itself: it runs the command you set (`secrets.verify` in `clot.json`, or a rule's own `verify`) once per distinct secret, with `$CLOT_SECRET`, `$CLOT_SECRET_RULE`, `$CLOT_SECRET_FILE` and `$CLOT_SECRET_LINE` set. Exit 0 tags the finding `verified: live`, exit 1 `inactive`, anything else (or a 10 s timeout) `verify error`. `--only-verified` keeps only the live findings and counts the rest as `not live`.
- **`rules`** reads `structural_rules` from `clot.json` and Semgrep YAML files listed in `semgrep_rule_files`. A rule that uses a Semgrep feature clot does not support, such as `pattern-inside` or more than one positive pattern, is skipped and listed with the reason. It is never half-applied. Silence one hit with `nosemgrep` or `clot-ok:` on the line or the line above.
- **`lint`** finds each linter by its config file and its binary in `node_modules/.bin` or `.venv/bin`, and it never installs anything. It caches results by the content of the files and config, so an unchanged tree returns in about 0.1 s. A linter that crashes or is missing shows up as a `tool-failed` finding; it does not count as a pass. Any other linter joins through `lint_tools`: `parser` is `gnu` (`file:line:col: message`), `tsc`, `github` (`::error file=...`), `eslint-json`, `sarif` (SARIF 2.1.0 on stdout, as semgrep, CodeQL, bandit, hadolint and tflint print), `checkstyle` (checkstyle XML, as ktlint, detekt, phpcs and swiftlint print), or `regex` with a `pattern` whose named groups `file`, `line`, `col`, `severity`, `rule` and `message` pick out each finding.
- **`tools check`** reads the versions a repo pins (`.tool-versions`, `mise.toml`, `.nvmrc`, `.node-version`, `.python-version`, `.ruby-version`, `.terraform-version`, `.bun-version`, `.java-version`, `rust-toolchain(.toml)`, the `go` and `toolchain` lines of `go.mod`, and `package.json` `engines` and `packageManager`) and runs each tool's version command once in the repo root, so asdf and mise shims, nvm and rustup answer as they would there. A version or its prefix (`20` matches 20.11.1), npm ranges (`^`, `~`, `>=`, `x`, `-`, `||`) and go.mod minimums are compared; `lts/*`, `stable` and other aliases only need the tool to be installed. It never downloads: `GOTOOLCHAIN=local`, corepack, rustup and mise network switches are set off for the probe. A mismatch or a missing tool exits 1 with the install command to run, so it fits as a gate step.
- **`coverage diff`** reads an lcov tracefile (jest, vitest, bun, c8, nyc, gcov, cargo-llvm-cov) or a Cobertura XML report (coverage.py, JaCoCo converters, go-cobertura) and counts only the lines added since the base (`git diff -U0` against the merge base, the working tree and untracked files included) that the report instruments. It prints each file's share and its uncovered line ranges, lists changed files the report never mentions, and exits 1 under `--min` (default 80). Paths are matched relative to the repo, the report's `<source>` dirs, or the report's own package. `diff_coverage: { "report": "web/coverage/lcov.info", "min": 85 }` in clot.json sets the defaults.
- **`train`** reads the policy of the target branch (`queue_policies`: required steps, test floor, review paths, CODEOWNERS) from the target branch, never from the branch under test. Before it gates, it merges every pair of queued branches in memory and lands the ones that clash with the fewest others first (`--no-reorder` keeps queue order). A branch that contains an earlier car's commits, such as a stacked one, lands only its own.
- **`stack`** keeps each branch's parent in git config (`branch.NAME.bgParent`), so plain git keeps working. `restack` replays only a branch's own commits onto its parent's new tip. A branch checked out in a worktree with uncommitted changes is skipped, not touched. After `stack land`, the children move onto the trunk; run `stack restack` to rebase them.
- **Flaky steps:** a step with `"retries": 2` that fails is run again; a later pass is reported as `flaky` and still passes. `"quarantine": true` reports a failing step without failing the gate, but a `queue_policies` entry that requires the step still blocks. Every run is appended to `flaky.jsonl` in the state dir; `clot flaky` ranks steps by flake rate.
- **`act lint`** exits 1 on errors (`--strict` also on warnings). **`act --failed`** reads the last run from the act ledger. **`services:`** start with docker or podman when one is installed, wait for their health check, and are always removed; without either, the job runs without them and the report says so.
- **`hooks migrate`** writes your existing hooks into `hook_jobs` in `clot.json`. Remote pre-commit hooks without a built-in stand-in are listed, not dropped silently. `hooks run --jobs auto` starts the slowest jobs first, from the timings `hooks stats` shows.
- **`task`** reads `tasks` from `clot.json`. A task's key hashes its command, input files, `env` values, root lockfiles and its dependencies' keys. A hit restores `outputs` copy-on-write and replays the log. `--explain` names the file or dependency that caused each miss.
- **`dup`** hashes tokens, not lines, so reformatting does not hide a copy. `--renamed` also folds names and literals. Minified and generated files are skipped. A first pass keeps only windows that occur twice, so a 9-million-token repo needs about 120 MB, not 330 MB.
- **`rules --fix`** applies a rule's `fix` template (`$X` from the match). Overlapping fixes in one file are applied once, then the file is scanned again.
- **`secrets`** checks the built-in CRC-32 checksum of GitHub and npm tokens. A token whose checksum does not match is a made-up example and is reported as info, not as an error.
- **`lint --new-only`** keeps findings on lines changed since the base (`--changed`, `--base`, or HEAD with `--staged`), plus all of a new file. **`--update-baseline`** writes today's findings to `lint-baseline.json`; **`--baseline`** then hides those, counted by tool, rule, file and message, so a copy of a known finding still shows.
- **`hooks doctor`** checks each hook script (installed, ours, executable, a leftover backup), `core.hooksPath`, that the clot binary is on PATH, and that every job's tool can be found. It exits 1 on a failure.
- **`cache stats`** shows the step and lint caches by size and last use; **`cache prune`** removes entries older than `--max-age-d`, then the least recently used until the rest fits `--max-size`. **`--base last-green`** (affected, task, lint) diffs from the newest commit the local CI ledger marks green.
- **Strict task env:** `"env_mode": "strict"` runs a task with only PATH, HOME, TMPDIR, LANG, TERM, USER, SHELL, its `env` and `pass_env` names, so an undeclared variable cannot change a cached result.
- **`task --filter`** takes Turborepo's selectors: a name or `@scope/*`, a dir (`./apps/*` or `{./apps/*}`), `web...` (with its dependencies), `...web` (with its dependents), `^` to leave the package itself out, `[ref]` or `[a...b]` for packages a git range changed, and `!` to exclude. Selectors combine (`...{./apps/*}[main]`); a plain name that matches no package is an error, not an empty run. `pkg#task` runs one package's task, in `depends_on` too, and `//#task` is a root package.json script. `env` and `pass_env` take `NEXT_PUBLIC_*` wildcards and `!NAME`; `inputs` takes `$default` (all package files) and `!` globs. `task_global_inputs` and `task_global_env` in `clot.json` go into every task's key. A package can replace a task for itself with `"clot": { "tasks": [...] }` in its package.json. Tasks get `CLOT_TASK_HASH`. `--force` skips cache reads (results are still saved); `--continue never|dependencies-successful|always` (default: dependencies-successful, `--fail-fast` = never).
- **`prune`** copies the named packages, every workspace package they depend on and the files at the repo root, and cuts `workspace.blood` members down to them. `--docker` splits it into `json/` (manifests and lockfiles, for the install layer) and `full/`. Lockfiles are copied whole, not pruned. **`boundaries`** reads every JS/TS file in a workspace package and reports relative imports that reach into another package and imports of a workspace package that its package.json does not list. Neither has tags yet.
- **`gate --explain`** prints why each step ran: the files that changed since its last pass, a new command, no earlier pass, an audit sample, or receipts being off on a dirty tree. **`gate --stats`** reads the last 100 runs: p50/p95 per step and overall, cache-hit rate and failures. Step logs stored in the cache have known-format secrets replaced by `***`.
- **Merge queue settings** come from `merge_queue` in the target branch's `clot.json`:
  - **`parallel`** (default 1) splits the queue into that many groups and gates them as stacked speculative tips at once (group 2 is built on group 1's tip), each in its own worktree and its own `clot gate` process. A green prefix lands in one push. After a red group, the groups behind it are requeued, and the red group is cut into one part per slot (halved when `parallel` is 1 or 2), so a wide window finds the bad branch in one round.
  - **`batch_min`, `batch_max`, `batch_wait_s`** size the groups. The watcher waits for `batch_min` submitted branches, at most `batch_wait_s` (300 s when it is 0); a high-priority branch never waits.
  - **`partition: "affected"`** gives each set of cars whose workspace packages overlap a queue of its own, so a red package does not hold up another. A change to a root manifest or a file outside every package joins all queues. When another queue landed first, a car is replayed on the new tip and gated again before its push, so what is pushed is always what was gated.
  - **`pending_failure_depth`** (default 0) lets a red tip be cleared by a green tip up to that many groups later that contains it, as with a flaky step: the green tip is what lands.
  - **`retry_red`** gates a lone red car again that many times before it fails. With **`retry_flaky`** (default true) a failed step that `flaky.jsonl` shows has flaked before adds one more try.
  - **`merge_method`**: `rebase` replays each commit, `squash` lands one commit (the first message, a list of every subject, and a `Co-authored-by` for each other author), and `merge` lands `Merge branch 'x'` with two parents. `--merge-method` on `train` or `submit` picks one per run or branch. A `queue_policies` entry with `merge_method` is enforced: a car that asks for another is refused.
- **`queue pause`** freezes the queue (`--for 90s|15m|2h|1d` ends it on its own, zero is refused, `--status` shows it). While paused the watcher takes nothing and `train` refuses unless `--ignore-pause`; with `--allow-high` the hotfix lane still lands. The red-main revert train always runs.
- **`submit --priority high`** puts a branch ahead of the normal lane; **`--cancel`** removes your queued branch; **`--status`** shows each queued branch's position and an ETA from the last train times. A branch whose train lost the push race to another pusher, or stopped before deciding it (a failed fetch), goes back in line with its pinned head, up to 3 trains; a newer submit of the same branch replaces it. A plain-pick chain is replayed in one `git cherry-pick` and falls back to car by car on a clash.
- **`wt checkpoint`** saves staged, unstaged and untracked work as a commit under `refs/clot/checkpoints/<branch>/` through a throwaway index: HEAD, the index and the stash are not touched. **`wt restore`** (latest, a name, or a commit) writes the files back without moving HEAD, and checkpoints a dirty tree first, so nothing is lost. **`wt lease`** records advisory path leases in the shared git dir (TTL `--ttl-h`, default 24); taking a path someone else holds is refused unless `--force`, and `wt conflicts` and the pre-commit hook print a warning when a change touches one. Leases never block. **`wt sync`** fetches once and rebases each clean linked worktree that is behind; dirty, detached and mid-rebase worktrees are skipped, a conflicting rebase is aborted so the branch stays as it was, and the main worktree is never touched. After every **`wt open`**, submodules are initialised when `.gitmodules` lists any, LFS files are pulled when `.gitattributes` uses `filter=lfs`, and a worktree-scoped `core.hooksPath` is copied over (it lives in `config.worktree`, which git does not share); a failed step is reported in `post` and never fails the open. Then each `wt_post_open` command from `clot.json` runs there (for example `["bun install", "make db"]`, killed after `wt_post_open_timeout_s`, default 120), with the same env as `--exec`; a failure lands in `post` as `"<cmd> failed: <first line>"` and the worktree stays. **`wt open --exec CMD [-- ARGS...]`** then starts CMD in the worktree on the terminal's stdin, stdout and stderr and exits with its code; the worktree stays open for `clot wt finish`. CMD and `wt_post_open` entries are split into argv without a shell (blanks split words, `'...'` and `"..."` quote, `\` escapes one byte; `$`, `;`, `|`, backticks are plain bytes) and each arg after `--` is passed as one argv entry, so a name, branch or argument can never run as a command. For shell syntax, ask for it: `--exec sh -- -c 'pwd; make dev'`. With `--json` the open report prints before CMD starts. Recycling a branch slot detaches it first, so the branch never moves.
- **`wt conflicts`** compares each worktree's changes against its merge base with main, plus untracked files, and exits 1 when another worktree changed the same lines as this one (`--all` for any pair). Two worktrees that end with the same bytes in a file are only a same-file note, since identical changes merge cleanly. **`wt env --isolate-db`** (or `wt_isolate_db: true`) rewrites the database URLs in untracked env files: postgres/mysql get `_wtN`, redis gets its own index, sqlite files get `.wtN`. It does not create the database; run your migrations per worktree. **`wt gc --max-disk`** never removes the main worktree, a dirty one, or one used in the last hour (`--min-idle-h`).

### Example `clot.json` parity configuration

```json
{
  "structural_rules": [
    { "id": "no-eval", "languages": ["ts", "js"], "pattern": "eval(...)", "message": "eval runs untrusted code" },
    { "id": "self-compare", "pattern": "$X === $X", "paths": ["src/**", "!src/**/*.test.ts"] }
  ],
  "lint_tools": [
    { "id": "shellcheck", "cmd": "shellcheck -f gcc {files}", "glob": ["**/*.sh"], "parser": "gnu" },
    { "id": "semgrep", "cmd": "semgrep scan --sarif --config p/ci {files}", "glob": ["**/*.py"], "parser": "sarif" },
    { "id": "mylint", "cmd": "mylint {files}", "parser": "regex", "pattern": "^(?P<file>[^:]+):(?P<line>\\d+) (?P<severity>\\w+) (?P<rule>\\S+) (?P<message>.*)$" }
  ],
  "queue_policies": [
    { "branch": "main", "required": ["test"], "min_tests": 400, "require_review_paths": ["payments/**"], "merge_method": "squash" }
  ],
  "merge_queue": { "parallel": 4, "batch_max": 8, "partition": "affected", "pending_failure_depth": 1, "retry_red": 1 },
  "tasks": [
    { "name": "build", "cmd": "bun run build", "depends_on": ["^build"], "inputs": ["src/**"], "outputs": ["dist/"], "env_mode": "strict", "pass_env": ["NPM_TOKEN"] }
  ],
  "branch_rules": { "patterns": ["feat/*", "fix/*"], "protected": ["main"], "max_length": 60 },
  "commit_rules": { "scopes": ["api", "web"], "subject_max": 72, "no_period": true },
  "wt_isolate_db": true,
  "wt_port_base": 20000,
  "wt_copy_env": [".env", ".env.local"]
}
```
