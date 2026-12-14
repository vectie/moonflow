# MoonFlow Architecture

MoonFlow (`vectie/moonflow`) is Moon Suite's generic durable orchestration engine. It runs as a MoonBit library and native operator CLI (`preferred_target = "native"`). MoonFlow imports versioned work graphs, tracks append-only event streams, selects conformant adapters, reconciles execution receipts, records independent review decisions, and recovers runs across restarts.

For product scope and release gates, see [Product Contract](PRODUCT_CONTRACT.md). For ownership boundaries and pure test seams, see [Responsibility and Testability](RESPONSIBILITY_AND_TESTABILITY.md).

## Architectural Boundaries

MoonFlow enforces a strict non-agent boundary across Moon Suite:

- **MoonBook** owns source intent, declaration revisions, and acceptance criteria. MoonFlow imports the exact revision and digest without rewriting them.
- **MoonClaw** is the sole agent runtime. It owns the model loop, personas, and reasoning lifecycle, calling MoonFlow explicitly to advance durable work.
- **Product adapters** execute typed domain operations and return correlated receipts. MoonFlow never embeds pack manifests, domain templates, or product-specific branching.
- **MoonGate and operators** grant execution authority. MoonFlow checks declared canonical authority classes (`observe`, `cognitive-maintenance`, `sandbox-execution`, `workspace-mutation`, `external-effect`, `physical-effect`) and fails closed when authority is missing or exceeded.
- **Independent reviewers** decide acceptance against immutable criteria. Adapter success moves a work item to `review`, never directly to `accepted`.
- **MoonDesk** projects visual canvases and operator controls from MoonFlow outputs. MoonFlow ships no standalone end-user GUI.

## Module and Package Structure

| Path | Responsibility |
| --- | --- |
| Root package (`vectie/moonflow`) | Public work graph, event stream v3, adapter contract, capability catalog compilation, revision migration, evidence bundling, review receipts, and declarative plan authoring (CSV, table, JSONL, JSON record, matrix, directory, Mermaid, subgraph, splice, composition, route, timing, and capacity analysis) |
| `closed_loop/contracts` | Generic closed-loop identities, wire records, and versioned contract types |
| `closed_loop/storage` | Durable append/replay persistence and guarded registry commitments (see `closed_loop/storage/GUARDED_REGISTRY.md`) |
| `closed_loop/governance` | Pure policy evaluation decoupled from provider logic and domain vocabulary |
| `closed_loop/effects` | Effect intents, observations, and strict replay verification |
| `closed_loop/effects_authorization` | Authorization checks guarding effect execution |
| `closed_loop/retry_authority` | Retry eligibility and authority bounds for failed or unknown attempts |
| `closed_loop/orchestration` | Scheduling, attempt lifecycles, leases, reconciliation, and restart recovery |
| `closed_loop/host` | Host wiring that connects storage, governance, effects, and orchestration |
| `collaboration` | Multi-person workspace policy, membership, assignments, comments, reviews, and handover lifecycle snapshots |
| `ordered_http_json` | Bounded, domain-neutral HTTP JSON transport (`moonflow.ordered_http_json.v2`) with deterministic idempotency keys |
| `cmd/main` | Native CLI composition root for inspection, plan preparation, dispatch, reconciliation, unattended runs, collaboration, and handovers |
| `conformance` | Boundary scanners, compile-fail fixtures, negative/positive suites, and golden v2 replay gates (`conformance/gate`, `conformance/v2`) |
| `integration/company_return` | Cross-product return integration tests |
| `scripts/` | Authoring utilities (`scripts/authoring`), restart fault-injection harness (`scripts/recovery`), topology helpers (`scripts/topology`), runtime installer (`scripts/install_moonsuite_runtime.sh`), and `.mbtx` verification scripts |
| `verification/grouped_workflow` | Grouped workflow verification package |

## Core Data and Control Flow

### 1. Capability Compilation and Graph Import

Cross-product execution compiles capability truth from `moonflow.capability-source-bundle.v1` inputs combining product `pack.json` files, adapter declarations, and expiring health attestations into `moonflow.capability-catalog.v1`. Operation and schema identities follow `product/tool@pack-version` and `product/schema@schema-version`.

`import-conformant-graph` validates acyclic dependencies, unique `declaration_id` values, non-empty `acceptance_criteria`, canonical `requested_authority`, and catalog conformance. Any missing dependency, cycle, phantom product, schema drift, or claim above ceiling fails closed before a run is created. See [Executable Capability Truth](CAPABILITY_TRUTH.md).

### 2. Event Stream v3, Execution, and Review

Every run persists append-only state under `<workspace>/.moonsuite/products/moonflow/runs/<run-id>`. Events bind the immutable `book_id`, `declaration_revision`, and `source_digest`, rejecting mismatched replay inputs.

1. `prepare-next` selects a healthy, compatible adapter for a ready item, hashes declared workspace-relative inputs, persists a decision/request pair, and records the attempt event.
2. External or local execution produces artifacts. `complete-artifacts` or `reconcile-attempt` verifies workspace containment, checks request/attempt/idempotency/product correlation, and transitions the item to `review`.
3. Pack-owned operator surfaces use the digest-bound receiver loop (`receive-operator-receipt`, `recover-operator-receipts`, `operator-receiver-status`) documented in [Operator Receiver Loop](OPERATOR_RECEIVER_LOOP.md).
4. `review-outcome` validates a typed review receipt against the exact run, declaration, attempt, output digest, original criteria order, and attached evidence before marking an item `accepted`.

### 3. Unattended Execution and Restart Recovery

`run-unattended` consumes a v3 manifest and enforces four durable checkpoints per attempt: MoonGate authorization, isolated agent draft output, product-owned final artifact attestation, and independent review. Restarting after any persisted checkpoint resumes without duplicating completed work or allocating a second attempt identity.

Unknown external outcomes must reconcile before retry. Non-compensable effects never retry automatically.

### 4. Revisions, Evidence, and Collaboration

- **Revisions**: `revise-run` creates a child run without mutating parent history. Accepted checkpoints reuse via explicit `checkpoint-reused` events only when declaration identity, owner, authority, criteria, evidence, and all upstream dependencies revalidate. Invalidated checkpoints appear in `moonflow.run-migration.v1`.
- **Evidence**: `bundle-evidence` verifies workspace-relative sources before and after writing content-addressed objects and a provenance manifest.
- **Collaboration and Handovers**: The `collaboration` package persists validated snapshots under `.moonsuite/products/moonflow/collaboration/<workspace-id>.json` and `.moonsuite/products/moonflow/handovers/<handover-id>.json` with process-scoped writer locks, optimistic head checks, and replayable transition logs. See [Collaboration and Handover](COLLABORATION_AND_HANDOVER.md).

### 5. Declarative Plan Authoring and Read-Only Analysis

Plan authoring commands (`plan from-csv`, `plan from-table`, `plan from-workflow-payloads`, `plan from-subgraph`, `plan from-directory`, `graph-splice`, and related editors) transform external sheets, JSON/JSONL records, or Mermaid diagrams into editable declared plans without invoking adapters. Read-only inspection tools (`status`, `run-history`, `compare-runs`, `compare-graphs`, `graph-map`, `graph-route`, `result-data`, `owner-summary`) project authoritative event streams without mutating run state.

## Conformance and Isolation Enforcement

The `conformance/` suite enforces package boundaries mechanically. Rules `DOM001` through `DOM004` forbid external product identifiers, pack-owned contract IDs, product-identity branching, and domain-specific vocabulary in production code. Compile-fail fixtures verify that internal storage registry bindings and activation receipts stay opaque to callers.
