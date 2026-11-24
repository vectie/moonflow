# R799 MoonFlow grouped reference workflows

Source: `../moonflow`, copied from restored October 20 authoritative baseline.
Current source map had no accepted MoonFlow override. No baseline tree changed.

Feature: optional `cardinality: "many"` on the existing joined-workflow spec;
one job receives all matching reference records, in lookup order, as its lookup
array. Existing omitted/explicit `one` behavior remains. `many` explicitly
chooses unmatched `error` or `empty`. All generated requests, editable drafts,
prepare and conformant import use the ordinary existing engine/CLI.

Focused native tests: 11/11 passed (`focused-final.log`), including five new
grouped cases and six existing single-reference cases. Targeted `moon check`
passed (`check.log`); root `moon info` passed (`info.log`). Native CLI build
passed (`cli-build.log`). `cli-journey.log` records the actual 16-command journey
and `cli-journey/logs/commands.json` records exit codes. Preview, save, exact
request bytes/digests, reopen, edit, prepare, import and status passed; imported
items have zero attempts and no approvals. Fixture health dates are historical
synthetic July dates and make no present production readiness claim.

Full root test compilation was attempted and failed on unrelated historical
`try?` syntax (`grouped-test.log`). It was not passed or weakened. A retained
focused verification subpackage imports production code and carries the relevant
test/fixture functions; original root tests remain intact. No live adapter,
provider, browser, release suite or signed MoonProj service ran.

Build reconstruction: MOON_HOME is the restored `moonbit-toolchain-20261020`.
`moon.work` binds ordinary sibling `../moonlib` (version0.1.23 from the same
source handoff). Locally R799/moonlib is a symlink to retained R794/moonlib,
resolving exactly the previously tested source. Portable focused rerun passed
11/11 (`portable-focused.log`). Users extract MoonFlow and MoonLib side by side.
Resolved retained dependencies: async0.22.4 and x0.5.5. Exact async0.19.4 is
present in the toolchain registry cache but sibling MoonLib requires0.22.4.
Seven write_file call sites across cmd/main/main.mbt,
cmd/main/unattended_cli.mbt, closed_loop/host/operator_materialization_native_v1.mbt
and closed_loop/host/operator_action_materialization_native_v1.mbt were updated
to equivalent create_mode/permission arguments after checking both dependency
implementations. CreateOrTruncate replaces create+truncate=true; OpenOrCreate
replaces create+truncate=false, with identical mode values. No permissions were
broadened. Formatting emits Int32 spellings and regenerated root mbti reflects
that compiler change; no public function signature was added for this feature.

Operator guide: docs/GROUPED_WORKFLOW_PLANS.md. Complete fixture:
examples/grouped-workflow. Reproduction script: scripts/verify_grouped_workflow.mbtx.

No cleanup performed by this worker. Retain source, dependencies, fixtures,
all evidence and native CLI binary. `_build` is about120MiB before final checks;
parent must inspect individual reproducible intermediates under shared lock,
review a recovery plan and preserve unique binaries before any cleanup.
