///|
test "unattended manifest requires independent reviewer and scoped outputs" {
  let invalid : @moonflow.UnattendedManifest = {
    contract_id: "moonflow.unattended-manifest.v3",
    gate_executable: "moongate",
    gate_arguments: ["suite", "autonomy-check"],
    max_cycles: 10,
    observer_executable: "",
    observer_arguments: [],
    drivers: [
      {
        adapter_id: "builder",
        executable: "moonrobo",
        arguments: [],
        draft_output_artifacts: ["drafts/result.json"],
        expected_output_artifacts: ["../escape"],
        attestor_id: "builder",
        attestor_executable: "moonrobo",
        attestor_arguments: [],
        reviewer_id: "builder",
        reviewer_executable: "moonrobo",
        reviewer_arguments: [],
        review_authority_id: "reviewer",
        budget_request: {
          model_tokens: 0,
          tool_calls: 1,
          storage_bytes: 1,
          attempts: 1,
          concurrency: 1,
        },
      },
    ],
  }
  let issues = invalid.quality_issues()
  assert_true(issues.contains("reviewer identity must be independent: builder"))
  assert_true(
    issues.contains("product attestor identity must be distinct: builder"),
  )
  assert_true(issues.contains("invalid expected output artifact: ../escape"))
}

///|
test "unattended arguments use argv placeholders without a shell" {
  assert_true(
    @moonflow.render_unattended_arguments(
      ["run", "{workspace}", "{request}", "{result}", "{receipt}", "{review}"],
      "/tmp/work",
      "request.json",
      "result.json",
      "receipt.json",
      "review.json",
    ) ==
    [
      "run", "/tmp/work", "request.json", "result.json", "receipt.json", "review.json",
    ],
  )
}
