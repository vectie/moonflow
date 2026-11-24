# Retained R799 evidence

These files copy the original worker evidence without removing or altering the
outer originals. HANDOFF.md's original relative source reference `../moonflow`
was relative to the outer evidence directory; in this delivered layout the
product root is `../..`. Its other referenced logs are beside it here.

`cli-journey/logs/commands.json` lists the actual 16 native CLI invocations and
exit statuses. Numbered stdout/stderr files retain receipts. The synthetic
workspace also retains its request objects, editable draft, prepared graph and
zero-attempt imported run evidence. Absolute paths describe the original test
workspace, not an installation path requirement. Reproduce with the shipped
`.mbtx` script and a fresh workspace as described in the guide.

The four compat patches are baseline-to-tested-source diffs for the seven
write_file argument adaptations. Formatter Int32 spelling changes are visible.
`grouped-test.log` records the failed whole-root test compilation; this failure
is retained separately from the passing focused test/check and CLI evidence.
