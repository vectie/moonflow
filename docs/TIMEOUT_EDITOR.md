# Source-backed timeout editing

Requirement evidence: MF-W01 / MF-W05. This is a bounded development workflow, not closure of either full requirement.

Generate the shipped offline editor from an original full graph:

    moon run --target native scripts/authoring -- graph_explorer graph.json editor.html --author --cli "$MOONFLOW_CLI" --cli-sha256 "$CLI_SHA256"

Open editor.html locally. Select a work item, enter milliseconds (1–86400000), click Preview timeout, inspect the pending value, and Apply pending changes. The changes list compares original and applied timeout. Cancel discards pending edits; switching selection discards them too. Undo reverses the entire applied edit, including simultaneous prerequisite changes. Reset restores the original declarations and can itself be undone. Download uses the existing plan-form contract and preserves original full source JSON verbatim. The page writes no workspace files and invokes no services.

Use the actual downloaded JSON with native commands:

    moonflow plan from-form WORKSPACE downloaded.json timeout-study RECORDED_AT
    moonflow plan inspect WORKSPACE timeout-study
    moonflow plan prepare WORKSPACE timeout-study catalog.json RECORDED_AT

Preparation requires valid capability catalog health and authority, and creates declarations/proposals without dispatch. This is declared timeout editing, not measured runtime timing. The source file remains unchanged. Reopening the HTML starts from its original source snapshot; save the downloaded form to retain edits.

## Evidence

Run the [native tests and isolated browser journey](../scripts/flowchecks/README.md).
The headless Chrome check uses synthetic fixtures and a private profile.
It exercises the shipped controls and keeps all artifacts local. The test
excludes OS dialogs, visual review, assistive technologies and live dispatch.
