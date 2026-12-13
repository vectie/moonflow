# MoonFlow CLI checks

Run these from the repository root with the pinned modules in `moon.mod`. Set
`BUILD` to an absolute private build directory and `OUT` to an absolute
existing directory for evidence. Each new child must be absent. Select only
trusted native executables.

```sh
moon build --target native --target-dir "$BUILD" cmd/main scripts/authoring
AUTHORING="$BUILD/native/debug/build/vectie/moonflow/scripts/authoring/authoring.exe"
CLI="$BUILD/native/debug/build/vectie/moonflow/cmd/main/main.exe"
moon test --target native --target-dir "$BUILD" scripts/authoring
moon run --target native --target-dir "$BUILD/checks" scripts/verify_operator.mbtx -- "$AUTHORING" "$OUT/operator"
moon run --target native --target-dir "$BUILD/checks" scripts/verify.mbtx -- --cli "$CLI" --workspace-parent "$OUT/planner"
"$AUTHORING" verify_shared_table_plan --cli "$CLI" --workspace-parent "$OUT/shared" --fresh-build
```

The paths shown use the workspace build layout. A standalone module build
can omit the `vectie/moonflow/` segment. The operator check serves its own
test-only status, selected history and pause responses. The fixture runs
only under a fresh private directory. It verifies exclusive receipts,
request-before-mutation ordering, lost acknowledgements, timeouts after
persistence, exact review evidence bytes, explicit decisions and stale heads.
It never invokes a live host. The shared-table check uses the real planner,
including its 256-item edge and synthetic catalog health window. It never
dispatches. Its historical binary pin is a separate qualification.

## Frozen planner cases

The baseline for these cases is MoonFlow
`52c74969b62b88fe3fe073ac9069991dbb89f5f0`, with the existing CSV reader
made public. Native CLI SHA-256 was
`cc9497349582502e71df585980217aef0155976c41d0d2e18ff29684635135ce`.
The original verification suites ran their independent checks on real
planner results, including exhaustive graph timing, worksheet cell values,
workspace preservation, file selection, DAG closure and failure conditions.
The worksheet harness on macOS used POSIX text writes and collected the
native refusal from either output stream. The merge examples in
`examples/worksheet-merge` came from the original conflict and resolution
workflow. The authoring tests check those artifacts independently of CLI replay.

`cases/*.jsonl` records 212 labeled probes, 104 expected refusals and 20
expected workspace changes. `inputs.zip` stores one initial tree per case
and content-addressed objects. Its SHA-256 is pinned in `verify.mbtx`.
The verifier creates isolated trees including symlinks and a FIFO, compares
the complete input inventory, executes only the listed planner operations,
then checks exit status, output length and SHA-256, diagnostic SHA-256 and
the full final tree. Paths use `@WORKSPACE@`. Source locations in native
failure prefixes are excluded from diagnostic hashes. Raw stdout and stderr
remain in the evidence directory. The CLI cases do not include the old
test harness's own log files.

Pass one suite stem as the final argument to select a subset, for example
`graph_timing`. These frozen results intentionally stop on changed behavior.
Review new expectations independently before changing a fixture or its digest.

## Browser generation and tests

The graph and history scripts are compiler output from `scripts/browser`.
Build from the checkout with Moon 0.1.20261126, then compare against the
published files. The exporter verifies each SHA-256 before embedding it.
A changed compiler or source can change bytes. Review differences before
updating the released JS and the corresponding native digest.

```sh
moon build --target js --release --target-dir "$BUILD" scripts/browser/graph scripts/browser/history scripts/browser/checks
WEB="$BUILD/js/release/build/vectie/moonflow/scripts/browser"
cmp "$WEB/graph/graph.js" scripts/generated/graph.js
cmp "$WEB/history/history.js" scripts/generated/history.js
moon run --target native --target-dir "$BUILD/checks" scripts/verify_resume_editor.mbtx -- "$CLI" "$PWD" "$OUT/editor" "$AUTHORING" "$CHROME" "$WEB/checks/checks.js" --fresh-build
```

Use the absolute Chrome executable as `CHROME`. The verifier creates a
private profile, disables background networking and directs external requests
to an unused local proxy. Only the synthetic test copies include the generated
check driver. It clicks the shipped controls and reads their actual Blob bytes
before any OS dialog. It checks timeline filters and graph closure, dependency,
timeout, criteria and input edits, undo, reset, v1/v2 download and resume. The
native planner verifies imports, synthetic health, edited declaration identity
and stored preparations. Missing files and invalid edits must fail. Test output
includes the profile, input fixtures and logs. Use a fresh private directory.

For interactive authoring, `--author --cli "$MOONFLOW_CLI" --cli-sha256 "$CLI_SHA256"`
selects a trusted local build by its expected 64-character lowercase SHA-256.
Without the explicit local binary digest, export requires the unchanged historical
R760 manifest. The old R700 verification receipt is separate and cannot be
combined with the R760 source manifest. Omitting `--fresh-build` on the verifier
keeps the original historical checks, native lock and free-space requirements.

## Recovery qualification

Use a dedicated private output directory. The fixture owner creates a new
workspace under MOONFLOW_HARNESS_ROOT/harness-work for each case, retaining
previous evidence. The default parent is ~/moonsuite/qualification. Budget
for fresh workspaces before a long run.

    moon run --target native scripts/recovery -- harness "$CLI"
    moon run --target native scripts/recovery -- soak "$CLI" --cycles 2 --interval-seconds 0 --output "$OUT/qualification"

The supervisor kills its own MoonFlow test child only after an actor persists
its receipt. Two more launches validate restart and duplicate delivery. The
fixture uses synthetic decisions, with both physical and external effects
disabled. A cycle also checks source binding refusal and pause/resume. Add
--moonbook-binary for observer-backed revision, product restart and combined
lineage. Add --moongate-binary for attempt budget refusal. These integrations
use explicit local executable paths. Individual probes also accept their
original mode names via scripts/recovery.

The optional --moonclaw-binary probes require the historical flow-adapter
protocol. Current MoonClaw retires that protocol and cannot pass them. Only
use an isolated compatible test environment with an unavailable model.
No checks are skipped when this option is set.

Without --cycles the target duration is 72 hours with --interval-seconds
900. Set --duration-hours explicitly for shorter runs. Each cycle appends
checks and diagnostic tails to cycles.jsonl and publishes state.json.
Interruption is recorded after the current cycle. A failed check stops
the run and is never counted as a successful qualification.
