# Repeat selected steps with shared setup and a final join

A workflow operator can now repeat an explicit subset of an existing graph per
CSV row while retaining every other step once. A shared setup can feed each
variant's diamond-shaped work, and a shared final step can wait for every
variant. No operations, dependencies, payloads or approvals are inferred.

The MoonBit authoring client writes the existing
`moonflow.declared-plan-form-input.v2` contract. Native `plan from-form`,
`plan inspect` and `plan prepare` remain the authoritative engine boundary.
The client does actual graph expansion. It does not replace the engine's
capability validation, filesystem checks, declaration lineage or preparation.

## Declare what repeats

A `moonflow.shared-table-template.v1` document contains:

```json
{
  "contract_id": "moonflow.shared-table-template.v1",
  "repeated_work_item_ids": ["left", "right", "rowjoin"],
  "item_bindings": [
    {"template_work_item_id": "left", "input_artifacts": ["requests/{{key}}-left.json"], "acceptance_criteria": ["Review {{label}} left result"]},
    {"template_work_item_id": "right", "input_artifacts": ["requests/{{key}}-right.json"]},
    {"template_work_item_id": "rowjoin", "input_artifacts": ["requests/{{key}}-rowjoin.json"]}
  ]
}
```

Supply exactly one binding for each selected step. Bindings for shared steps,
unknown selections, duplicate selections and unrecognized template fields are
errors. An omitted `acceptance_criteria` retains the source criteria exactly.
Inputs for repeated steps are explicit. Shared inputs and criteria remain
unchanged. Substitution happens only in the two binding text arrays. Inserted
CSV values are never interpreted again as placeholders.

CSV uses a unique `key` column and ASCII letters, digits, or underscores in column
names. Keys use safe IDs of at most 128 ASCII characters and cannot contain
`..` or `--`. `key--source-id` must also fit 128 characters and cannot collide
with any original ID, including one selected for replacement. UTF-8 BOM,
commas, doubled quotes and LF/CRLF are supported, including quoted multiline
cells. CRLF becomes LF and cell edges are trimmed. Malformed quoting, duplicate
headers/keys, wrong cell counts and blank values used by a binding are refused.

## Exact edge rules

For each original dependency from a step to a prerequisite:

- Repeated step → repeated prerequisite: the same row only
- Repeated step → shared prerequisite: the original prerequisite ID
- Shared step → repeated prerequisite: every CSV row's corresponding step
- Shared step → shared prerequisite: the original prerequisite ID

All unselected steps remain, including unrelated shared branches. The source
need not be topologically ordered. Output follows original step order, expanding
each selected step in CSV row order. Selection-list order has no effect. Reordering
rows preserves work item IDs and native declaration lineage, but can change the
ordered graph and prepared child identity.

For rows `compact` and `wide`, the supplied sample keeps `setup`, `audit` and
`final` once. Each row's `rowjoin` waits on its own `left` and `right`.
`final` waits on `compact--rowjoin`, `wide--rowjoin` and the shared `setup`.

## Review, save and use the native engine

Run from the checkout and set `WORKSPACE` to an isolated directory containing
the [shared study example](../examples/shared-table-plan/README.md). Use a trusted,
compatible native MoonFlow executable as `MOONFLOW_CLI`.

```sh
moon run --target native scripts/authoring -- shared_table_plan preview "$WORKSPACE/source-graph.json" "$WORKSPACE/template.json" "$WORKSPACE/variants.csv"
moon run --target native scripts/authoring -- shared_table_plan save "$WORKSPACE/source-graph.json" "$WORKSPACE/template.json" "$WORKSPACE/variants.csv" "$WORKSPACE/shared-form.json"
"$MOONFLOW_CLI" plan from-form "$WORKSPACE" shared-form.json shared-study 2026-07-31T00:00:00Z
"$MOONFLOW_CLI" plan inspect "$WORKSPACE" shared-study
"$MOONFLOW_CLI" plan prepare "$WORKSPACE" shared-study catalog.json 2026-07-31T00:00:00Z
```

`preview` prints the complete native form. `save` creates a new form file and
refuses any existing target. It reports that native validation is still pending.
Neither command reads domain payload files or dispatches anything. Native
`from-form` validates the graph and saves a normal editable draft. It does not
prove input files exist or validate current catalog health. `prepare` checks
current capability identity/health and input existence/containment before writing
a child graph/proposal. It still dispatches nothing. Use actual current catalog
health and timestamps for real work. The fixed date above is the synthetic
example's deliberately fixed health window.

The form retains an unchanged copy of the source graph and an `added_templates`
entry for each repeated copy. Native MoonFlow assigns fresh declaration IDs to
copies and retains original declaration IDs for shared steps. Identical native
imports are idempotent. Changed content under an existing draft ID is refused.
Existing `plan export` and `plan edit` remain available. The source graph and
input files are never rewritten by the authoring client.

## Limits and evidence

- 1–256 source steps, 1–256 CSV rows and at least one explicitly repeated step
- At most 256 total output steps, counting shared steps once
- At most 4 MiB per input file and emitted form. At most 1,048,576 CSV UTF-16 units
- Every bound is checked before opening a save target. Existing output files are never replaced
- Source dependencies must be acyclic and known. Native validation remains authoritative for full product contracts
- No Cartesian expansion, generated domain requests, inferred sharing, future-output binding, adapter dispatch, host canvas or scheduler

Use `moon test --target native scripts/authoring` for pure authoring checks.
For a trusted fresh build run
`moon run --target native scripts/authoring -- verify_shared_table_plan --cli "$MOONFLOW_CLI" --workspace-parent "$FRESH_DIR" --fresh-build`.
It checks import, reopen, export, preparation, the 256-item edge, idempotency, reordered rows, lineage and refused preparations.
Omit `--fresh-build` to enforce the original study binary digest and `MOON_NATIVE_LOCK`.
The separate `verify_retained --source ROOT --cli FILE` command checks all 1,089 native files in `shared_table_native_inputs.json` and its own executable digest. Changes in this checkout invalidate that historical source pin.

PRD mapping: MOONFLOW-B02 / MF-W01 is exercised at the graph import/preparation
boundary with exact declarations and zero attempts. MOONFLOW-B09 / MF-W04 is
supported by immutable source retention, fresh copy lineage and distinct prepared
child identity after input edits. These tests do not qualify checkpoint reuse,
accepted parent event history, restart recovery or a live external adapter journey.
