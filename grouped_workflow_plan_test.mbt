///|
fn grouped_spec(unmatched~ : String = "error") -> Json {
  let spec = joined_spec(unmatched~)
  guard spec is Object(fields) else { abort("fixture") }
  fields["cardinality"] = "many"
  spec
}

///|
test "grouped workflow puts ordered line items into each job request" {
  let result = joined_import(
    lookup="{\"models\":[{\"key\":\"wood\",\"part\":\"seat\",\"count\":2},{\"key\":\"other\"},{\"key\":\"wood\",\"part\":\"leg\",\"count\":4}]}",
    spec=grouped_spec(),
  )
  assert_eq(result.workflow.record_ids, ["chair", "table"])
  assert_eq(result.workflow.draft.edits.length(), 8)
  assert_eq(result.unused_lookup_rows, [2])
  guard result.joined_records[0] is Object(record) else { fail("record") }
  assert_eq(record["lookup"], [
    { "key": "wood", "part": "seat", "count": 2 },
    { "key": "wood", "part": "leg", "count": 4 },
  ])
  guard @json.parse(result.workflow.artifacts[0].json_text) is Object(payload) else {
    fail("payload")
  }
  assert_eq(payload["data"], result.joined_records[0])
  assert_eq(result.workflow.draft.edits[3].depends_on, [
    "chair.left", "chair.right",
  ])
  assert_eq(result.workflow.draft.edits[7].depends_on, [
    "table.left", "table.right",
  ])
}

///|
test "grouped workflow keeps unmatched jobs as explicit empty groups" {
  let result = joined_import(
    lookup="{\"models\":[]}",
    spec=grouped_spec(unmatched="empty"),
  )
  assert_eq(result.unmatched_primary_rows, [1, 2])
  assert_eq(result.workflow.draft.edits.length(), 8)
  guard result.joined_records[0] is Object(record) else { fail("record") }
  assert_eq(record["lookup"], ToJson::to_json(([] : Array[Json])))
  joined_refuses(
    "{\"jobs\":[{\"id\":\"one\",\"model\":\"none\"}]}",
    "{\"models\":[]}",
    spec=grouped_spec(),
  )
}

///|
test "grouped workflow preserves exact numeric tokens and typed keys" {
  let result = joined_import(
    primary="{\"jobs\":[{\"id\":\"n\",\"model\":9007199254740993},{\"id\":\"s\",\"model\":\"9007199254740993\"}]}",
    lookup="{\"models\":[{\"key\":9007199254740993,\"v\":1.00000000000000001},{\"key\":\"9007199254740993\",\"v\":false},{\"key\":9007199254740993,\"v\":null}]}",
    spec=grouped_spec(),
  )
  guard result.joined_records[0] is Object(record) &&
    record["lookup"] is Array(group) else {
    fail("group")
  }
  assert_eq(group.length(), 2)
  assert_true(
    result.workflow.artifacts[0].json_text.contains("1.00000000000000001"),
  )
  guard result.joined_records[1] is Object(second) &&
    second["lookup"] is Array(other) else {
    fail("group")
  }
  assert_eq(other.length(), 1)
}

///|
test "grouped workflow opens edits and prepares through ordinary plan APIs" {
  let result = joined_import(spec=grouped_spec())
  let reopened = @moonflow.decode_declared_plan_draft_v1(
    ToJson::to_json(result.workflow.draft),
  )
  let original = reopened.edits[0]
  let edited = @moonflow.edit_declared_plan_item_v1(reopened, {
    ..original,
    acceptance_criteria: ["Inspect all grouped lines"],
  })
  assert_eq(edited.edits[0].acceptance_criteria, ["Inspect all grouped lines"])
  let prepared = @moonflow.prepare_declared_plan_v1(
    edited,
    @moonflow.compile_capability_catalog_v1(conformance_source_bundle()),
    "2026-07-31T00:00:00Z",
  )
  let run = @moonflow.replay(
    prepared.preparation_id,
    @moonflow.conformant_events_from_work_graph_at_v1(
      prepared.graph,
      @moonflow.compile_capability_catalog_v1(conformance_source_bundle()),
      "2026-07-31T00:00:00Z",
    ),
  )
  assert_eq(run.items.length(), 8)
  for item in run.items {
    assert_eq(item.attempt_count, 0)
  }
}

///|
test "grouped workflow selection is explicit and one remains the default" {
  let primary = "{\"jobs\":[{\"id\":\"one\",\"model\":\"wood\"}]}"
  let lookup = "{\"models\":[{\"key\":\"wood\"},{\"key\":\"wood\"}]}"
  joined_refuses(primary, lookup)
  joined_refuses(primary, lookup, spec=grouped_spec(unmatched="null"))
  let explicit = joined_spec()
  guard explicit is Object(fields) else { fail("fixture") }
  fields["cardinality"] = "one"
  assert_eq(
    joined_import().joined_records,
    joined_import(spec=explicit).joined_records,
  )
  fields["cardinality"] = "automatic"
  joined_refuses(primary, lookup, spec=explicit)
}
