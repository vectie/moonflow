///|
test "graph comparison discovers edits and impacts without importing runs" {
  let before = plan_diamond_graph()
  let after = plan_diamond_graph()
  guard after is Object(graph) &&
    graph["items"] is Array(items) &&
    items[1] is Object(left) else {
    fail("fixture")
  }
  graph["graph_id"] = ToJson::to_json("diamond-r2")
  graph["declaration_revision"] = ToJson::to_json("r2")
  left["input_artifacts"] = ToJson::to_json(["requests/left-v2.json"])
  left["timeout_ms"] = ToJson::to_json((90000 : Int32))
  let before_bytes = before.stringify()
  let after_bytes = after.stringify()
  let report = @moonflow.compare_declared_graphs_v1(before, after)
  assert_eq(report.items.map(item => item.change), [
    "unchanged", "changed", "unchanged", "unchanged",
  ])
  assert_eq(report.items[1].fields.map(field => field.field), [
    "input_artifacts", "timeout_ms",
  ])
  assert_eq(report.graph_fields.map(field => field.field), [
    "declaration_revision", "graph_id",
  ])
  assert_eq(report.before_impact.changed_item_ids, ["left"])
  assert_eq(report.after_impact.affected_items.map(item => item.work_item_id), [
    "join",
  ])
  assert_eq(report.after_impact.unaffected_item_ids, ["root", "right"])
  assert_true(report.before_graph_digest != report.after_graph_digest)
  assert_eq(before.stringify(), before_bytes)
  assert_eq(after.stringify(), after_bytes)
  left["input_artifacts"] = ToJson::to_json(["caller-changed.json"])
  assert_true(
    report.items[1].after
    is { "input_artifacts": ["requests/left-v2.json"], .. },
  )
  assert_true(
    @moonflow.declared_graph_comparison_text_v1(report).contains(
      "requests/left-v2.json",
    ),
  )
}

///|
test "graph comparison preserves lineage across rename and reused names" {
  let before = plan_diamond_graph()
  let after = plan_diamond_graph()
  guard after is Object(graph) &&
    graph["items"] is Array(items) &&
    items[1] is Object(left) &&
    items[2] is Object(right) &&
    items[3] is Object(join) else {
    fail("fixture")
  }
  left["work_item_id"] = ToJson::to_json("renamed")
  right["declaration_id"] = ToJson::to_json("replacement")
  join["depends_on"] = ToJson::to_json(["renamed", "right"])
  let report = @moonflow.compare_declared_graphs_v1(before, after)
  assert_eq(report.items.map(item => item.change), [
    "unchanged", "changed", "removed", "changed", "added",
  ])
  assert_eq(report.items[1].declaration_id, "left")
  assert_true(report.items[2].after is Null)
  assert_true(report.items[4].before is Null)
  assert_eq(report.before_impact.changed_item_ids, ["left", "right", "join"])
  assert_eq(report.after_impact.changed_item_ids, ["renamed", "right", "join"])
  assert_true(report.declaration_order_changed)
}

///|
test "graph comparison distinguishes null absent unknown metadata and ordered arrays" {
  let before = plan_diamond_graph()
  let after = plan_diamond_graph()
  guard before is Object(old) &&
    old["items"] is Array(old_items) &&
    old_items[0] is Object(root_before) &&
    after is Object(next) &&
    next["items"] is Array(items) &&
    items[0] is Object(root_after) else {
    fail("fixture")
  }
  root_before["extension"] = { "b": 2, "a": 1 }
  root_after["extension"] = { "a": 1, "b": 2 }
  root_after["notes"] = Json::null()
  next["items"] = ToJson::to_json([items[3], items[2], items[1], items[0]])
  let report = @moonflow.compare_declared_graphs_v1(before, after)
  assert_eq(report.items[0].fields.map(field => field.field), ["notes"])
  assert_eq(report.items[0].fields[0].before_present, false)
  assert_eq(report.items[0].fields[0].after_present, true)
  assert_true(report.items[0].fields[0].before is Null)
  assert_true(report.items[0].fields[0].after is Null)
  assert_true(report.declaration_order_changed)
  assert_true(
    @moonflow.declared_graph_comparison_text_v1(report).contains(
      "<absent> -> null",
    ),
  )
  let same = @moonflow.compare_declared_graphs_v1(before, before)
  assert_true(same.items.all(item => item.change == "unchanged"))
  assert_eq(same.before_impact.changed_item_ids, [])
  assert_eq(same.before_graph_digest, same.after_graph_digest)
}

///|
test "graph comparison tracks removal in old edges and added downstream in new edges" {
  let before = plan_diamond_graph()
  let after = plan_diamond_graph()
  guard after is Object(graph) &&
    graph["items"] is Array(items) &&
    items[3] is Object(join) else {
    fail("fixture")
  }
  join["depends_on"] = ToJson::to_json(["right"])
  graph["items"] = ToJson::to_json([items[0], items[2], items[3]])
  let report = @moonflow.compare_declared_graphs_v1(before, after)
  assert_eq(report.items[1].change, "removed")
  assert_eq(report.before_impact.changed_item_ids, ["left", "join"])
  assert_eq(report.after_impact.changed_item_ids, ["join"])
  assert_eq(report.after_impact.unaffected_item_ids, ["root", "right"])
}

///|
test "graph comparison refuses unrelated ambiguous malformed and oversized declarations" {
  let before = plan_diamond_graph()
  for mode in ["book", "duplicate", "cycle", "missing", "timeout", "many"] {
    let after = plan_diamond_graph()
    guard after is Object(graph) &&
      graph["items"] is Array(items) &&
      items[0] is Object(root) &&
      items[1] is Object(left) else {
      fail("fixture")
    }
    match mode {
      "book" => graph["book_id"] = ToJson::to_json("other")
      "duplicate" => left["declaration_id"] = ToJson::to_json("root")
      "cycle" => root["depends_on"] = ToJson::to_json(["join"])
      "missing" => left["depends_on"] = ToJson::to_json(["absent"])
      "timeout" => left["timeout_ms"] = ToJson::to_json((1.5 : Double))
      _ => graph["items"] = ToJson::to_json(Array::make(257, items[0]))
    }
    assert_true(
      (Ok(@moonflow.compare_declared_graphs_v1(before, after)) catch {
        e => Err(e)
      })
      is Err(_),
    )
    assert_true(
      (Ok(@moonflow.compare_declared_graphs_v1(after, before)) catch {
        e => Err(e)
      })
      is Err(_),
    )
  }
}
