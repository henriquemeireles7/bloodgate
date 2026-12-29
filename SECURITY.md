# Security Policy

## Supported Versions

Security fixes are backported to the latest released minor version and `main`.

| Version | Supported |
| --- | --- |
| Latest release & `main` | Yes |
| Older releases | No |

## Reporting a Vulnerability

**Do not report security vulnerabilities in public GitHub issues or discussions.**

Please use GitHub's Private Vulnerability Reporting flow:

- [Open a private security advisory](https://github.com/henriquemeireles7/clot/security/advisories/new)

Include:

- Affected `clot` version (`clot version`) and OS/architecture
- Steps to reproduce or a minimal proof of concept
- Potential impact (for example: sandbox/capability escape, signature verification bypass, secret redaction leak, command/ref injection, or receipt forgery)
- Suggested fix or mitigation, if you have one

### Response Targets

- **Acknowledgement:** within 48 hours
- **Triage & remediation plan:** within 7 days for high or critical severity issues
- **Coordinated disclosure:** once a fix is published in a signed release, we will credit reporters who wish to be acknowledged

## Security Architecture & Honest Boundaries

`clot` is designed to be auditable and fail-closed by default:

- **Compiler-proven zero network access:** No package in [`workspace.blood`](workspace.blood) grants the `.Net` capability. `clot.core`, `clot-scan` ([`scan/package.blood`](scan/package.blood)), and `clot.lib` ([`lib/package.blood`](lib/package.blood)) also omit `.Process` (`clot.lib` declares `caps: []`).
- **Post-quantum dual-signed releases:** Release `SHA256SUMS` manifests are signed offline with both **SLH-DSA-SHAKE-128s** (FIPS 205) and **Ed25519**. Public keys live in [`keys/release-slh-dsa-shake-128s.pub`](keys/release-slh-dsa-shake-128s.pub) and [`keys/release-ed25519.pub`](keys/release-ed25519.pub), and are verified by [`install.sh`](install.sh) and `clot verify-release`. Unsigned or tampered releases are refused by default.
- **Zero-leak secret scanning:** `clot secrets` reports rule ID, file, line, column, and entropy class without printing raw secret values into stdout, JSON, or SARIF.
- **Signed local receipts and CI ledger:** Cached gate receipts and `ci.jsonl` entries are authenticated with HMAC-SHA-256 using a per-machine key at `~/.local/state/clot/trust.key` (mode `0600`). Any process running as the same OS user can read that key; for stronger isolation, run the CI watcher under a dedicated OS user.
- **No automated CI on untrusted forks:** `clot` runs zero GitHub Actions workflows. External Pull Requests are reviewed before any code is executed on maintainer machines.
