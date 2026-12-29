## What & Why

<!-- Describe the problem solved, design choice, and user-facing impact. -->

## Verification Commands Run

```sh
blood check
blood test
sh scripts/build-all.sh
./build/clot check . --strict --format json
./build/clot secrets . --format json
```

<!-- Paste concise pass/fail results or note any additional test commands run. -->

## Checklist

- [ ] Added or updated a focused regression test for the change
- [ ] `blood check` and `blood test` pass cleanly
- [ ] `clot check . --strict` and `clot secrets .` pass with zero new suppressions
- [ ] Zero local home paths, secrets, private repo links, or build artifacts included
- [ ] Updated relevant docs (`README.md`, `docs/`, or `skills/clot/SKILL.md`) if CLI flags or contracts changed
