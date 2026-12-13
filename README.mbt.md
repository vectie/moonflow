# MoonFlow

[中文文档](README_CN.md)

> **Platform · local alpha orchestration engine.** Read the
> [product contract](docs/PRODUCT_CONTRACT.md) for the non-agent boundary,
> adapter requirements, recovery model and release gates.

MoonFlow is Moon Suite's generic durable orchestration capability and engine.

To continue an earlier offline editing session, [resume a saved plan](docs/RESUME_PLAN_EDITOR.md).
Restore its complete declared edits, keep editing, and pass the new download
through the existing native planner without rewriting the original source.

For jobs that share model or catalog data, [joined workflow plans](docs/JOINED_WORKFLOW_PLANS.md)
match two explicit JSON exports, preview the paired data and generate every
step's typed request before saving an ordinary editable plan.

To explore hypothetical overlap under shared resource limits, use
[capacity scenarios](docs/GRAPH_CAPACITY.md). Compare explicit pool capacities
and per-item estimates, then export allocation offsets and resource waits as CSV
without changing the graph or running adapters.

For explicit draft editing and immutable child-graph preparation, see
[`docs/DECLARED_PLAN_AUTHORING.md`](docs/DECLARED_PLAN_AUTHORING.md).
To expand one step into a reusable multi-step workflow, [graph splicing](docs/GRAPH_SPLICE.md)
previews the complete replacement and reconnects surrounding dependencies before
ordinary plan preparation and explicit import.
For spreadsheet workloads, [CSV batch plans](docs/CSV_BATCH_PLANS.md) expand one
exact declared operation into a previewable, editable batch with explicit input
files and dependencies. A [complete sample](examples/csv-plan/README.md) is included.
For repeated multi-step workflows, [table workflow plans](docs/TABLE_WORKFLOW_PLANS.md)
substitute row values into artifact paths and review criteria while preserving
each row's complete dependency graph. Try the [paired study sample](examples/table-plan/README.md).
To generate the actual JSON requests for every repeated step, use
[workflow payload plans](docs/WORKFLOW_PAYLOAD_PLANS.md): typed record bindings
materialize each step's request and retain the complete same-record dependency graph.
For shared setup and a final all-row join, [selected-step table plans](docs/SHARED_TABLE_PLANS.md)
repeat only named steps and retain the rest once through the native v2 plan form.
To prepare only selected deliverables, [subgraph plans](docs/SUBGRAPH_PLANS.md)
retain their complete prerequisite closure and omit unrelated branches. Try the
[chair-only sample](examples/subgraph-plan/README.md).

The governed reinforcement and capability-activation loop is documented in
[`docs/REINFORCEMENT_CAPABILITY_LOOP.md`](docs/REINFORCEMENT_CAPABILITY_LOOP.md).
The executable ownership boundaries and pure test seams are documented in
[`docs/RESPONSIBILITY_AND_TESTABILITY.md`](docs/RESPONSIBILITY_AND_TESTABILITY.md).
MoonClaw is the suite's single agent runtime: it owns the model loop, personas,
reasoning lifecycle, and agent execution, and may call MoonFlow to durably
advance declared work. MoonBook owns source intent. MoonFlow imports a
versioned Work graph, preserves its source linkage, evaluates dependencies,
records attempts and evidence, and projects recoverable orchestration state.

MoonFlow is not an agent and does not have a model loop, persona, autonomous
reasoning lifecycle, or self-scheduling behavior. Its library and command-line
surfaces perform explicit orchestration operations when invoked by MoonClaw or
an operator/developer.

## Constitutional boundary

- MoonFlow advances durable orchestration for declared intent when invoked. It
  does not author MoonBook goals or independently decide to run work.
- MoonFlow owns run events, attempts, policy decisions, and recovery state.
- Product adapters own their domain effects and return typed receipts.
- MoonTown may propose work but cannot mark MoonFlow items complete.
- Physical effects always require separately granted physical authority.

## Event stream v3

`moonflow.event-stream.v3` adds governed checkpoint reuse without weakening the
fresh execution contract. A
Work graph must provide:

- `book_id`, `declaration_revision`, and `source_digest`
- a unique `declaration_id` for every Work item
- canonical `requested_authority` values
- non-empty `acceptance_criteria`
- known, acyclic dependencies

The importer fails closed instead of creating permanently waiting work when a
dependency is unknown or cyclic. Every event carries the immutable source
context, so replay rejects events from a different book revision or digest.

Canonical authority classes are `observe`, `cognitive-maintenance`,
`sandbox-execution`, `workspace-mutation`, `external-effect`, and
`physical-effect`.

## Adapter contract

The adapter boundary records capability, request, attempt, idempotency key,
input digest, requested authority, external job identity, terminal status,
output digest, artifacts, error classification, and compensability. Production
adapters must support reconciliation. Result import fails closed when request,
attempt, idempotency, or product identity differs.

Capability records also declare health, operations, authority classes,
input/output contracts, and a claim ceiling. The director selects an adapter
only when all dimensions match. Unknown outcomes reconcile before any retry.
Quality rejection revises the input or procedure instead of repeating it.

For cross-product execution, capability truth is compiled instead of
hand-authored. A `moonflow.capability-source-bundle.v1` combines the
product-owned `pack.json`, a version-bound adapter declaration, and expiring
health evidence. It produces canonical operation identities such as
`moonmold/spatial.operation.execute@0.2.0` and versioned schema identities.
The existing director consumes that catalog directly. Graph compilation fails
closed on phantom products, invented/unversioned operations, schema or
authority drift, unhealthy adapters, and claims above the declared ceiling.
Dispatch and unattended execution re-evaluate the health validity window at
their recorded execution time.
See [`docs/CAPABILITY_TRUTH.md`](docs/CAPABILITY_TRUTH.md).

Ready Work items that require a pack-owned operator surface use the generic,
digest-bound receiver loop documented in
[`docs/OPERATOR_RECEIVER_LOOP.md`](docs/OPERATOR_RECEIVER_LOOP.md). It carries
run, attempt, operation, input, evidence, authority, and review identity into a
configured manifest entrypoint and accepts only a correlated durable receipt.
An accepted receipt advances the existing event stream and unlocks declared
dependencies. It does not create another runtime.

`prepare-next` removes hand-authored dispatch requests. It derives each ready
item's requirement from its MoonBook execution binding, selects a healthy
compatible adapter, verifies and hashes the declared input artifacts, writes a
durable decision/request pair, and submits the attempt event. A rejected
selection is retained as a decision receipt and does not start work.
`complete-artifacts` performs the symmetric return path for local adapters: it
verifies workspace-relative output artifacts, derives their aggregate digest,
materializes the typed result receipt, and reconciles it into review state.

For a read-only event-by-event explanation of a run, use
[`run-history`](docs/RUN_HISTORY.md). It exports canonical events with before/after
item, attempt and review state as JSON or a readable text timeline.

For editable graph files before import, [`compare-graphs`](docs/GRAPH_COMPARISON.md)
shows declaration field changes and potential downstream effects in both versions.
It records exact input-file digests and writes only JSON or readable text.

For a paired view of two revisions, [`compare-runs`](docs/RUN_COMPARISON.md)
shows added/removed declarations and exact changes to recorded inputs, outcomes,
artifacts, attempts and review evidence.

## Native revision and evidence lineage

`revise-run` creates a child run and never rewrites its parent. It reuses an
accepted checkpoint only when declaration identity, owner, authority,
acceptance criteria, evidence identity, and every dependency revalidate.
Changed checkpoints are explicitly marked invalidated in a
`moonflow.run-migration.v1` receipt. Reuse is represented by a durable
`checkpoint-reused` event and remains distinct from new execution.

`bundle-evidence` reads a workspace-relative descriptor, verifies every source
before mutation, hashes and stores immutable content-addressed objects, writes a
manifest, and verifies workspace containment again after mutation. The command
removes manual copying and hash transcription while retaining producer,
contract, claim, and result provenance.

## CLI

For a pending result that needs offline inspection, [review packets](docs/REVIEW_PACKETS.md)
export original criteria, exact current output bytes and a readable index to one
local ZIP. The Python operator client uses the existing native read commands.
Exporting is not an approval or a sharing action.

For an adapter incident affecting several imported runs, the dependency-free
[batch-pause operator client](docs/BATCH_PAUSE.md) previews an explicit selection,
then invokes the existing native pause command and retains per-run outcomes.
It requires an existing trusted native CLI and coordinated exclusive control.
It does not interrupt in-flight effects or add an execution runtime.

The CLI is an operator/developer surface for inspecting, driving, and
diagnosing the engine. It is not a separate agent process or agent runtime.

```text
moonflow import-graph <workspace> <graph.json>
moonflow graph-splice <workspace> <manifest-ref> <--json|--graph>
moonflow plan preview-workflow-payloads <workspace> <source-graph-ref> <workflow-ref> <records-ref> <draft-id> <recorded-at>
moonflow plan from-workflow-payloads <workspace> <source-graph-ref> <workflow-ref> <records-ref> <draft-id> <recorded-at>
moonflow plan preview-csv <workspace> <source-graph-ref> <template-item-id> <csv-ref> <draft-id> <recorded-at>
moonflow plan from-csv <workspace> <source-graph-ref> <template-item-id> <csv-ref> <draft-id> <recorded-at>
moonflow plan preview-table <workspace> <source-graph-ref> <template-ref> <csv-ref> <draft-id> <recorded-at>
moonflow plan from-table <workspace> <source-graph-ref> <template-ref> <csv-ref> <draft-id> <recorded-at>
moonflow plan preview-subgraph <workspace> <source-graph-ref> <draft-id> <recorded-at> <target-item-id>...
moonflow plan from-subgraph <workspace> <source-graph-ref> <draft-id> <recorded-at> <target-item-id>...
moonflow status <workspace> <run-id>
moonflow compare-runs <workspace> <before-run-id> <after-run-id> <--json|--text>
moonflow run-history <workspace> <run-id> <--json|--text> [work-item-id]
moonflow owner-summary <workspace> <run-id> [--text]
moonflow transition <workspace> <run-id> <work-item-id> <action> <recorded-at> [detail]
moonflow advance <workspace> <run-id> <recorded-at>
moonflow submit-attempt <workspace> <run-id> <request.json>
moonflow reconcile-attempt <workspace> <run-id> <result.json>
moonflow review-outcome <workspace> <run-id> <workspace-relative-review-receipt>
moonflow revise-run <workspace> <parent-run-id> <child-graph-artifact> <proposal-artifact> <migration-id> <recorded-at>
moonflow select-adapter <workspace> <capabilities-artifact> <requirement-artifact>
moonflow prepare-next <workspace> <run-id> <capabilities-artifact> <recorded-at>
moonflow complete-artifacts <workspace> <run-id> <work-item-id> <recorded-at> <artifact>...
moonflow bundle-evidence <workspace> <bundle-spec-artifact> <recorded-at>
moonflow run-unattended <workspace> <graph-artifact> <capabilities-artifact> <manifest-artifact> <envelope-artifact> <usage-artifact> <recorded-at>
moonflow validate-capability <capability.json>
moonflow compile-capability-catalog <source-bundle.json>
moonflow validate-work-graph-capabilities <graph.json> <catalog.json> <evaluated-at>
moonflow import-conformant-graph <workspace> <graph.json> <catalog.json> <evaluated-at>
moonflow receive-operator-receipt <workspace> <run-id> <handoff-token> <submission-artifact>
moonflow recover-operator-receipts <workspace> <run-id>
moonflow operator-receiver-status <workspace> <run-id> <handoff-token>
```

`run-unattended` requires a v3 manifest. Every attempt is authorized by
MoonGate before execution, its declared artifacts are digest-verified, a
distinct product attestor must turn the isolated agent draft into a separately
declared final artifact, and an independent reviewer must decide the immutable
criteria against that product-owned final path. Durable request, draft result,
attestation, and review receipts are recovery checkpoints: restarting after any
one of them does not repeat completed work or create a second attempt.

Install the cross-product unattended runtime reproducibly instead of copying
development build paths into a manifest:

```sh
scripts/install_moonsuite_runtime.sh ~/moonsuite
```

The installer builds the owning products, installs only runtime executables
under `~/moonsuite/bin`, and writes a content-addressed source/binary manifest
at `~/moonsuite/.moonsuite/runtime/installed-runtime.json`. Set
`MOON_SUITE_SOURCE_ROOT` only when the source repositories are not sibling
directories under `~/Workspace`.

The restart invariant is fault-injected at all three post-action boundaries:

```text
moon run --target native scripts/recovery -- harness \
  _build/native/debug/build/vectie/moonflow/cmd/main/main.exe
```

The first three launches are deliberately killed after result, product
attestation, and review persistence. The fourth resumes to accepted state and
the fifth proves terminal duplicate delivery is a no-op. The smoke test also
requires an unattended-qualified intervention scorecard and exactly one
attempt identity.

### Ordered HTTP JSON transport

The operator/developer CLI includes one domain-neutral transport utility for
transferring selected top-level fields from a fetched JSON object in a declared
order. The utility performs no reasoning and does not create an agent loop:

```bash
moon run cmd/main -- ordered-http-json \
  fixtures/ordered-http-json.config.json \
  /path/to/new-receipt.json
```

The configuration contract is `moonflow.ordered_http_json.v2`:

```json
{
  "contract_version": "moonflow.ordered_http_json.v2",
  "transfer_id": "example-ordered-transfer-v1",
  "source_url": "http://127.0.0.1:4100/api/bundles/example",
  "expected_source_digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "max_response_bytes": 1048576,
  "max_attempts": 3,
  "retry_delay_ms": 250,
  "steps": [
    {"field": "record", "destination_url": "http://127.0.0.1:4200/api/ingress/records"},
    {"field": "envelope", "destination_url": "http://127.0.0.1:4200/api/ingress/envelopes"}
  ]
}
```

The transport performs exactly one GET, requires its raw response digest to
match `expected_source_digest`, requires a top-level JSON object, and then
serializes and POSTs each configured field in array order. It accepts no header,
token, secret, cookie, username, password, query, or fragment configuration.
Every response is streamed under `max_response_bytes`, must be UTF-8 JSON with
a 2xx status, and must not carry a generic error signal (`error`, non-empty
`errors`, or false `ok`, `success`, or `accepted`).

Each POST is retried at most `max_attempts` times with `retry_delay_ms` between
failures. Every attempt for one step carries the same `Idempotency-Key`, derived
only from the transfer ID, step ordinal, selected field, destination, and exact
request digest. Re-running the same immutable transfer therefore uses the same
keys, while changing the source bytes, payload, destination, or order changes them.

On complete success the command refuses to overwrite the receipt path, writes
one compact canonical receipt with mode `0600`, and prints the same value. The
receipt binds the source response digest and every ordered request body,
destination, idempotency key, attempt count, status, and exact raw response
digest. `receipt_digest` hashes the canonical receipt core. A failed step stops
later steps and emits no success receipt. Because later steps cannot start until
the prior step returns a successful JSON receipt, `record` followed by
`envelope` in the configuration is a strict delivery boundary.
See `fixtures/ordered-http-json.config.schema.json` for the strict schema.

Adapter success moves Work to review and never implies acceptance. The only
CLI acceptance path is `review-outcome`, whose typed receipt must match the
persisted run, declaration, result, attempt, and output digest, review every
original criterion in order, and cite evidence already attached to the Work
item.

If execution reveals that a criterion belongs to the wrong product, MoonBook
compiles a new declaration revision and `revise-run` performs checkpoint
migration. The old event history remains unchanged, and invalid evidence is never
reinterpreted in place.

All durable orchestration state is stored under
`<workspace>/.moonsuite/products/moonflow/runs/<run-id>`. Artifact transitions
accept only existing workspace-relative paths and reject canonical path escape.

## Verification

```text
moon check --target native --deny-warn
moon test --target native --deny-warn
moon info
moon fmt
```

## Request-template batch plans

Generate per-job JSON requests from a supplied template and typed record mappings,
preview exact bytes, and save an editable declared batch. See
[request-template plans](docs/PAYLOAD_TEMPLATE_PLANS.md) and the
[synthetic example](examples/payload-plan/README.md). No adapter runs during import.

## Compare result values

`result-data <workspace> <mapping-ref> <--csv|--json> <run-id>...` extracts
explicit JSON Pointer columns from current successful attempt outputs. It keeps
recorded result/review identities alongside observed file hashes and typed
values. See [the result-data guide](docs/RESULT_DATA.md) and
[synthetic sample](examples/result-data/README.md).

## Request-folder batch plans

`plan preview-directory` selects existing request files by explicit folder,
literal suffixes and recursion, while `plan from-directory` saves an ordinary editable
batch with stable path-derived IDs. See [directory intake](docs/DIRECTORY_PLANS.md)
and the [synthetic sample](examples/directory-plan/README.md).

### Pairwise dependency routes

Use `moonflow graph-route WORKSPACE graph.json FROM TO --text` to locate all
connecting declared links, one shortest witness, and other incoming prerequisites.
See [Graph routes](docs/GRAPH_ROUTES.md) for the JSON report and read-only limits.

### Offline dependency explorer

Render an existing `graph-map --json` export as a single HTML page with work
search, product filters and selected prerequisite/downstream closure views:

```sh
moon run --target native scripts/authoring -- graph_explorer graph-map.json graph-explorer.html
```

See [offline graph exploration](docs/GRAPH_EXPLORER.md) and the
[synthetic publication example](examples/graph-explorer/README.md). This
read-only report viewer requires no native invocation, Graphviz or network.
Its declarations are not runtime readiness or acceptance evidence.

### Rebind shared worksheet inputs

Find which steps share an exact input reference, preview simultaneous path
replacements, and write a new source-bound CSV for the existing native worksheet
planner:

```sh
moon run --target native scripts/authoring -- input_rebindings inventory worksheet.csv --text
moon run --target native scripts/authoring -- input_rebindings preview worksheet.csv rebindings.json --text
moon run --target native scripts/authoring -- input_rebindings rebind worksheet.csv rebindings.json rebound.csv
```

See [shared input rebindings](docs/INPUT_REBINDINGS.md) for the exact mapping and
native preview/save commands. No payloads are read, files moved, or plans run.

## Input artifact editing

See [the local workflow guide](docs/input-artifact-editor.md) for the new offline editor and existing native consumer.
