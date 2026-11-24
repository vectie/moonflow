# Prepare one workflow with all its line items

MoonFlow declares and prepares work. When a jobs export and a separate line-item
or observation export share a key, explicitly choose a grouped join to put every
matching reference record into each job's requests. This supports the authored
MF-W01 declared graph import and MF-W04 editable revision journeys. It does not
change authored requirements or create an autonomous scheduler.

Previously the join admitted one lookup record per key and rejected duplicates.
That default is unchanged. Set `cardinality` to `many` in the existing join file:

```json
{
  "contract_id": "moonflow.workflow-record-join.v1",
  "cardinality": "many",
  "primary_records_pointer": "/jobs",
  "lookup_records_pointer": "/lines",
  "primary_key_pointer": "/order",
  "lookup_key_pointer": "/order",
  "unmatched": "empty"
}
```

The result for each primary row is `{ "primary": originalJob, "lookup": [...] }`.
Bind `/record/lookup` into a request's array field using the existing workflow
payload specification. All rows with that key are retained, including identical
rows; lookup order determines array order. One match still produces an array.
Several jobs with the same key each receive the full group. Primary order and
the original workflow dependency graph are preserved. The number of workflows
is the number of jobs, not the number of matched lines; there is no fan-out,
deduplication, arithmetic, field merging or inferred grouping key.

Choose `unmatched: "error"` when every job must have lines, or `"empty"` to
retain unmatched jobs with `lookup: []`. Preview lists those primary row numbers
and unused reference row numbers. `null` is only for the default one-reference
join. A group with no matching records cannot use an indexed child binding;
binding the whole array supports empty groups directly.

## Try the ordinary preview, save, edit and prepare path

Copy `examples/grouped-workflow` into a fresh workspace. These synthetic fixtures
describe two jobs, three line records and a four-step diamond. `chair` receives
the seat and leg records in order. `stool` receives an empty array. Reference row
2 is unused. Each request shows its exact generated JSON during preview.

```sh
moonflow plan preview-joined-workflow WORKSPACE source-graph.json workflow.json join.json jobs.json lines.json grouped 2026-07-31T00:00:00Z
moonflow plan from-joined-workflow WORKSPACE source-graph.json workflow.json join.json jobs.json lines.json grouped 2026-07-31T00:00:00Z
moonflow plan inspect WORKSPACE grouped
moonflow plan export WORKSPACE grouped
moonflow plan edit WORKSPACE grouped edit.json
moonflow compile-capability-catalog WORKSPACE/capability-source-bundle.json > WORKSPACE/catalog.json
moonflow plan prepare WORKSPACE grouped catalog.json 2026-07-31T00:00:00Z
```

For `edit.json`, use the exact exported draft as `expected_draft` and an
`item_edit` object with the selected work item ID, input artifacts, dependencies,
acceptance criteria and timeout. See [plan authoring](DECLARED_PLAN_AUTHORING.md).
Edit is optional; preparing the imported plan directly also works. Preview
writes nothing, save materializes normal request files and a normal editable
draft, and prepare returns the existing graph/revision proposal. The synthetic
July dates match the fixture health only. Use actual timestamps and current
capability health for real work. Fixture requests are not executable product
requests. No execution, approval or artifact acceptance is performed here.

Keys retain existing exact typed scalar matching: numeric token spelling is
preserved, and string `"1"`, number `1`, number `1.0` and boolean `true` remain
distinct. Nested values and unknown fields stay in each original record. The
existing input, generated-payload and plan limits still apply to the whole
materialized result; grouping is not a way around those limits. This reads
explicit saved exports and does not connect to their originating services.

## Focused verification

The normal root tests are retained. With the restored October 16 compiler,
unrelated historical root tests containing removed `try?` syntax prevent that
test package from compiling. `verification/grouped_workflow` therefore imports
the production package and retains the six existing join tests, five grouped
tests and their three required fixture helpers, with current formatter spelling
for optional parameters. Their assertions are unchanged. Run:

```sh
moon test --target native --strip --jobs 2 --package vectie/moonflow/verification/grouped_workflow
```

This covers grouped order and request values, empty/error choice, typed numeric
identity, existing one-reference behavior, draft reopen/edit/prepare and original
per-job dependency edges. It is focused functional evidence, not a full suite,
live adapter, graphical browser or production release qualification.

The retained `scripts/verify_grouped_workflow.mbtx` also drives the actual native
CLI through 16 commands: preview, save, saved request bytes/digests, reopen, edit,
prepare and explicit conformant import/status, with zero dispatched attempts.
It accepts CLI path, repository root and a fresh absolute workspace path. The
completed fixture run passed on the restored October 16 toolchain. Compilation
uses ordinary sibling `../moonlib` (MoonLib 0.1.23 from the same source handoff)
through the included `moon.work`, and resolved async 0.22.4/x 0.5.5. Extract
MoonFlow and MoonLib beside each other before building. Seven old
`write_file` call sites across four CLI/host files needed exact argument-name
compatibility updates: `create`/`truncate` became equivalent `create_mode` and
`permission`. File modes and create/truncate choices are unchanged. Root
`moon info` passed; its generated `Int` to `Int32` spelling changes are compiler
output, not new public operations.
