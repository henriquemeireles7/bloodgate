# Runnable change contract v1

`clot.lib` evaluates one required check at a time with zero capabilities.
The caller supplies the requirement independently, authenticates receipts and
their provenance, and resolves run references. A fingerprint alone grants no
authority. Existing formats and readers are unchanged.

## Frozen bytes

Append each row to the preceding rows. Join all 22 fields with ASCII `|`
without quoting, whitespace or final newline. Version 1 covers all four records.

| Record | Fields in order |
| --- | --- |
| DeliveryChange | schema_version, project, issue, target, resolved_revision, combined_tree, base_revision |
| DeliveryAttempt | input_fingerprint, recipe_digest, policy_digest, fixture_clock, artifact_digest, environment, runner, attempt |
| DeliveryRequiredCheck | proof, selected_count |
| DeliveryRun | run_ref, disposition, original_run_ref, executed_count, reason |

Every field is mandatory. Tokens contain 1–256 visible ASCII bytes (33–126)
excluding the separator. Use opaque, public identifiers for revisions, digests,
clock and reason. Only original_run_ref accepts the sentinel `-` for no link.
References must differ. Version is exactly `1`. Attempt and counts are canonical
unsigned decimal u64 without leading zeros. Attempt and selection start at one.
Execution cannot exceed selection. Requested and reused runs execute zero.
Passed and verified runs execute the entire selection.

`delivery_wire` and `parse_delivery` reject invalid records with None.
Parsing also requires exact re-encoding. `delivery_fingerprint` returns lowercase
hex SHA-256 of fields 1–17 joined as above, without a trailing separator.
The evaluator compares those bytes directly, including attempt and proof.
Changing any requirement invalidates both live and cached evidence.

## Evaluation

`evaluate_delivery(required, run, original)` returns disposition, code, message
and next_action. Require exact proof equality among `source`, `runtime`,
`staged` and `production`. Only a matching passed or verified runtime run
provides fresh runtime proof. Keep the verdict with its requirement.

Invalid records block with `invalid_record / correct_record`. A different proof
kind yields `held / wrong_proof / run_required`, even for a green source scan.
Other input differences block with `input_mismatch / request`.
A historical link has no effect outside reuse. Reuse requires a supplied
original with matching reference, identical requirement and a valid passed
or verified disposition. Missing, stale, chained or failed originals block
with `invalid_origin / run_fresh`. A cache hit remains reused.

| Disposition | Code | Next action |
| --- | --- | --- |
| requested | queued | start |
| running | active | wait |
| reused | cache_hit | run_fresh |
| passed | complete | review |
| failed | failure | repair |
| blocked | blocked | resolve |
| held | hold | review |
| canceled | canceled | request |
| reconciling | uncertain | reconcile |
| observing | pending | observe |
| recovering | recovery | wait |
| restored | restored | request |
| superseded | obsolete | inspect_successor |
| verified | verified | record |

## Canonical vectors

The first line is fresh. The second refers to the first. Both bind to
`75a366ba1a70b1090c051ea26071674308e6d4fff9ebe8ea13902f920fc3f317`.

```text
1|demo|cl-57a8|main|rev|tree|base|inputs|recipe|policy|42|artifact|local|worker|1|runtime|2|r1|passed|-|2|ok
1|demo|cl-57a8|main|rev|tree|base|inputs|recipe|policy|42|artifact|local|worker|1|runtime|2|r2|reused|r1|0|hit
```

With the same runtime requirement, substituting `source` on line one yields
`wrong_proof`. Substituting version `2` rejects the record during parsing.
