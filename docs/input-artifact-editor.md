# Edit MoonFlow input artifacts in the graph explorer

MoonFlow is the declared-work orchestration engine. This adds operator editing of each work item's input artifact list to its existing offline graph explorer. Existing prerequisite/timeouts editing stays available.

1. Render a source-backed page with `moon run --target native scripts/authoring -- graph_explorer WORKSPACE/source-graph.json explorer.html --author --cli "$MOONFLOW_CLI" --cli-sha256 "$CLI_SHA256"`.
2. Open the page locally. Select a work item, enter one workspace-relative artifact path per line, and choose **Preview input artifacts**. Blank lines are omitted. At least one unique path is required.
3. Choose **Apply** to retain the proposal locally. Cancel, Undo, and Reset are available. The changes list shows previous and new paths. Download the plan form after applying or cancelling pending edits.
4. Place the form in your chosen workspace and run `moonflow plan from-form WORKSPACE form.json input-study TIMESTAMP`, then `moonflow plan inspect WORKSPACE input-study`.
5. Use the existing `plan prepare WORKSPACE input-study catalog.json TIMESTAMP` workflow. Referenced files must actually exist; native preparation refuses missing inputs. The UI changes only declarations, never copies files or grants execution authority.

Original source JSON is embedded verbatim, including unknown fields and exact numeric spelling. Only the edited input arrays, dependencies and timeouts enter the plan-form edits. No dispatch occurs. Native schema/path/capability checks remain authoritative.

## Focused verification
Run the [native tests and isolated browser journey](../scripts/flowchecks/README.md).
The headless Chrome check uses synthetic fixtures and a private profile.
It exercises the shipped controls and keeps all artifacts local. The test
excludes OS dialogs, visual review, assistive technologies and live dispatch.
