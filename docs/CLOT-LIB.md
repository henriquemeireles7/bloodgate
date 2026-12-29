# Library: `clot.lib`

[← Back to README](../README.md)

Pure Blood helpers for agents and bots, in their own workspace member (`lib/`). The package declares `caps: []`,
so the compiler proves it cannot touch files, the network, processes, the clock or the environment: you feed it
bytes and it hands bytes back. Add `Dep { name: "clot.lib" }` from a package in the same workspace.

## Core Modules

| Module | What it does |
|---|---|
| `charset` | WHATWG labels to decoders: UTF-8/16 with BOM, Latin-1, Windows-125x, ISO-8859-x, KOI8 |
| `filetype` | File kind from magic bytes (images, archives, PDF, audio, video, fonts), plus an extension check |
| `domain` | Public Suffix List lookups (`registrable`, `same_site`), IDNA `to_ascii`/`to_unicode`, punycode |
| `schema` | JSON Schema checks with JSON pointers in each error (types, enums, ranges, patterns, formats, `$ref`) |
| `sanitize` | HTML allow-list cleaner, entity decoding, safe URL check (no `javascript:` or `data:` links) |
| `redact` | Find and mask secrets, emails (`pii`), and Luhn payment cards (`cards`) with `[REDACTED:<kind>]` or plain `[REDACTED]` (`redact_with`, `UrlUserinfoMode.Whole`) |
| `acp` | Agent Client Protocol client: framing, requests, session updates, permission replies |
| `jobq` | Retry queue with an explicit state table, backoff, dedupe and wake times (you pass the clock in) |
| `mime` | Build and parse email: multipart, quoted-printable, base64, RFC 2047 words, RFC 2231 file names |
| `smtp` | SMTP client as a state machine: EHLO/HELO, STARTTLS, AUTH PLAIN/LOGIN, 8BITMIME; you own the socket |
| `qr` | QR codes, versions 1-40, all four error levels, automatic mask, text and SVG output |
| `xlsx` | Read `.xlsx` workbooks: sheet names, shared and rich strings, numbers, bools, errors, cell refs |

## Additional Pure Security, Parsing, Time & Resilience Modules (`v0.10.0`)

| Module | What it does |
|---|---|
| `otel` | Zero-capability OTel payload types, secret + PII redaction, `freewill.otel.v1` JSONL & OTLP/JSON serializers, W3C `traceparent` |
| `authcrypto` | Zero-copy constant-time comparison (`ct_eq`), RFC 2104 HMAC-SHA256, zero-alloc webhook signature verification, JWT HS256, PKCE S256 |
| `cron` | 5-field UTC cron expression parser and next-occurrence scheduler (`*`, `*/n`, ranges, month/weekday names, `@hourly`..`@monthly`, `parse_cron_github`) |
| `datetime` | O(1) calendar math, RFC 3339 format/parse (`parse_rfc3339`, `parse_rfc3339_ms`), RFC 7231 HTTP-date, and RFC 5545 ICS formatter (zero clock access) |
| `markdown_tpl` | HTML-safe Markdown-to-HTML renderer and auto-escaped `{{key}}` / `{{#if key}}` template engine |
| `netguard` | Strict URL parser, SSRF validator, and Host/Origin DNS-rebinding guard |
| `pathguard` | Fail-closed path, slug, git-ref, secret-path, and environment-key validation |
| `ratelimit` | Deterministic `TokenBucket`, O(1) `SlidingWindow`, `CircuitBreaker`, and jittered `backoff_ms` |
| `sqlguard` | Zero-alloc SQL security tokenizer, read-only query guard (`is_safe_readonly_sql`, `is_safe_readonly_sql_with`, `SqlGuardOptions.sqlite_readonly`), strict identifier validator, and `LIKE` escaper |
| `structured` | Pure structured-data helpers (RFC 4180 CSV parser/encoder and related formats) |
| `textsec` | Security text canonicalizer, fail-closed Four Stops (money/spend) detector, and XSS/unsafe-HTML scanner |

## Parity & Benchmarks

Checked against the reference libraries on real output: `mime` parses nodemailer 6.9 messages, `xlsx` reads
ExcelJS 4.4 workbooks, and `qr` matrices match qrcode 1.5 and Nayuki's qrcodegen 1.8 bit for bit. Not included:
xlsx dates and styles, IMAP, and QR decoding. The Public Suffix List data is MPL-2.0 (see [`lib/NOTICE`](../lib/NOTICE)).

Speed: `blood build benchmarks/lib --release -o /tmp/libbench && /tmp/libbench` prints the median time of
each workload in microseconds, with a checksum so two builds can be compared for the same output.
