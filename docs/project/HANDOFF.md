# MoonFlow Engineering Handoff

This document captures repository entry points, verification commands, runtime storage layouts, and known operational constraints for engineers working on `vectie/moonflow`.

## Key Entry Points

- **Module definition**: `moon.mod` (`vectie/moonflow`, `preferred_target = "native"`)
- **CLI composition root**: `cmd/main/main.mbt` (subcommands for graph import, plan authoring, adapter selection, attempt submission/reconciliation, review, revisions, unattended runs, operator receiver loop, collaboration, handovers, and `ordered-http-json`)
- **Core orchestration contracts**: root package `*.mbt` files (`engine.mbt`, `adapter.mbt`, `director.mbt`, `capability_catalog.mbt`, `capability_loop.mbt`, `acceptance_review.mbt`, `migration.mbt`, `evidence_bundle.mbt`)
- **Closed-loop subsystem**: `closed_loop/{contracts,storage,governance,effects,effects_authorization,retry_authority,orchestration,host}`
- **Collaboration and handover state**: `collaboration/`
- **Conformance gate**: `conformance/run.sh`, `conformance/gate/`, `conformance/v2/`
- **Cross-product runtime installer**: `scripts/install_moonsuite_runtime.sh`
- **Documentation index**: `docs/README.md`, `docs/PRODUCT_CONTRACT.md`, `docs/ARCHITECTURE.md`, `docs/RESPONSIBILITY_AND_TESTABILITY.md`

## Standard Verification Commands

Run these core checks on the native target after code changes:

```sh
moon check --target native --deny-warn
moon test --target native --deny-warn
moon info
moon fmt
```

Inspect `.mbti` diffs after `moon info` to confirm every public interface change is intentional.

### Conformance and Architecture Gates

Run the full release-relevant architecture and isolation gate whenever changing contracts, storage, governance, effects, orchestration, or package imports:

```sh
./conformance/run.sh
```

To audit the historical FLOW-2 snapshot scanner or verify its negative fixtures independently:

```sh
moon run --target native conformance/gate -- scan
moon run --target native conformance/gate -- fixture-test
```

### Restart Recovery Harness

Verify the post-action crash and duplicate-delivery invariants against a compiled native binary:

```sh
moon build --target native cmd/main
moon run --target native scripts/recovery -- harness \
  _build/native/debug/build/vectie/moonflow/cmd/main/main.exe
```

This harness kills the first three launches after result, product attestation, and review persistence, then confirms the fourth launch reaches `accepted` and the fifth launch is a terminal no-op with one attempt identity.

### Targeted `.mbtx` Verifiers

Feature-specific end-to-end CLI verifiers live in `scripts/` (for example `scripts/verify.mbtx`, `scripts/verify_operator.mbtx`, `scripts/verify_responsibility.mbtx`, `scripts/verify_resume_editor.mbtx`, `scripts/verify_graph_capacity.mbtx`, `scripts/verify_graph_splice.mbtx`, `scripts/verify_grouped_workflow.mbtx`, `scripts/verify_joined_workflow.mbtx`, `scripts/verify_mermaid_plan.mbtx`, and `scripts/verify_workflow_payload_plan.mbtx`). Run the relevant verifier when touching its CLI flow.

### Reproducible Runtime Installation

Build and install cross-product runtime executables under `~/moonsuite/bin` with a content-addressed manifest at `~/moonsuite/.moonsuite/runtime/installed-runtime.json`:

```sh
scripts/install_moonsuite_runtime.sh ~/moonsuite
```

Set `MOON_SUITE_SOURCE_ROOT` when sibling source repositories are outside `~/Workspace`.

## Durable State Layout

All workspace state stays strictly inside workspace-relative paths under `.moonsuite/products/moonflow/`:

- **Run event streams and projections**: `<workspace>/.moonsuite/products/moonflow/runs/<run-id>`
- **Collaboration snapshots**: `<workspace>/.moonsuite/products/moonflow/collaboration/<workspace-id>.json`
- **Handover snapshots**: `<workspace>/.moonsuite/products/moonflow/handovers/<handover-id>.json`

Artifact transitions reject canonical path escapes outside the workspace.

## Known Constraints and Pitfalls

1. **Release mode for native orchestration conformance**: `conformance/run.sh` runs native orchestration tests in release mode to match the shipped runtime and avoid a known debug-codegen toolchain stall.
2. **Mixed-writer concurrency on runs**: `moonflow responsibility` serializes concurrent responsibility commands via a lock, but older execution, transition, and import commands do not share that lock. Stop other runtime writers for a run before issuing responsibility updates. See `docs/RESPONSIBILITY.md`.
3. **Strict domain isolation (`DOM001`-`DOM004`)**: Production packages must stay free of pack-owned contract IDs, external product names, product-identity branching, and finance/media/MoonMold domain tokens. New isolation policy belongs in `conformance/check_current_isolation.sh`, never by mutating frozen FLOW-2 evidence.
4. **Sealed storage and governance surfaces**: `closed_loop/storage` (`moonflow.flow4a-storage-surface.v2`) and `closed_loop/governance` (`moonflow.flow5a-governance-surface.v1`) have hashed file and public-symbol rules checked by `conformance/run.sh`. Update conformance inventories deliberately when modifying those surfaces.
5. **No agent loop or standalone app**: Do not add model loops, self-scheduling, `pack.json`, or standalone Rabbita end-user UIs inside MoonFlow. Keep agent behavior in MoonClaw and visual canvases in MoonDesk.
6. **Child revisions never inherit responsibility**: `revise-run` creates a child run and never copies parent responsibility assignments or mutates parent event history.
7. **Quarantined collaboration/handover snapshots**: Missing snapshots mean unconfigured state, whereas decode or digest failures surface as quarantined errors. Never treat corrupt files as empty state. See `docs/COLLABORATION_AND_HANDOVER.md`.
