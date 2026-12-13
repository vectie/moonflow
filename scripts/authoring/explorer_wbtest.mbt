///|
async test "timeline enforces sequence, run scope and final event, escaping imported text" {
  let raw = read("examples/history-explorer/history.json")
  let page = history_page(raw)
  assert_eq(page, history_page(raw))
  assert_true(
    @utf8.encode(page) == read("examples/history-explorer/history.html"),
  )
  assert_true(
    page.contains("outputs/result.txt") &&
    page.contains("duplicate deliveries omitted: 1") &&
    page.contains(hash(raw)[7:]),
  )
  let doc = load(raw)
  guard doc is Object(report) &&
    doc is { "entries": Array(entries), "head": Object(head), .. } &&
    entries[1] is { "after": Object(after), .. } else {
    fail("bad history example")
  }
  after["blocker"] = Json("</script><img src=x> Ω")
  let escaped = history_page(encode(doc))
  assert_false(escaped.contains("<img src=x>"))
  assert_true(escaped.contains("&lt;img src=x&gt;"))
  entries.rev_in_place()
  assert_true((Some(history_rows(doc)) catch { _ => None }) is None)
  entries.rev_in_place()
  head["last_event_id"] = Json("other")
  assert_true((Some(history_rows(doc)) catch { _ => None }) is None)
  report["selected_work_item_id"] = Json("check")
  ignore(entries.remove(0))
  assert_eq(history_rows(doc).length(), 3)
  entries.clear()
  assert_true(history_page(encode(doc)).contains("No events in this view."))
  report["canonical_event_count"] = Json(9)
  assert_true((Some(history_rows(doc)) catch { _ => None }) is None)
}

///|
async test "graph export keeps labels literal and verifies complete source-ordered topology" {
  let raw = read("examples/graph-explorer/graph-map.json")
  let report = graph_report(raw)
  validate_source(load(read("examples/graph-route/graph.json")), report)
  assert_eq(report.layers, [
    ["capture", "license", "independent"],
    ["model", "texture"],
    ["publish"],
  ])
  let literal = "</script><img src=x> 図"
  let changed = @topology.Report::{ ..report, graph_id: literal, }
  let page = graph_page(changed, hash(raw), Json::null())
  assert_false(page.contains("<img src=x>"))
  assert_true(page.contains("&lt;img src=x&gt;") && page.contains(hash(raw)))
  let doc = load(raw)
  guard doc is Object(obj) &&
    doc is { "nodes": Array(nodes), .. } &&
    nodes[0] is Object(first) else {
    fail("invalid example")
  }
  for
    pair in [
      ("layers", Json::array([])),
      ("edge_count", Json(99)),
      ("leaf_item_ids", Json(["wrong"])),
      ("root_item_ids", Json(["wrong"])),
      ("graph_id", Json("")),
      ("source_graph_digest", Json("wrong")),
    ] {
    let old = obj[pair.0]
    obj[pair.0] = pair.1
    assert_true((Some(graph_report(encode(doc))) catch { _ => None }) is None)
    obj[pair.0] = old
  }
  for
    pair in [
      ("layer", Json(1)),
      ("depends_on", Json(["unknown"])),
      ("depends_on", Json(["publish"])),
      ("depends_on", Json(["capture"])),
      ("work_item_id", Json("license")),
      ("operation", Json("")),
      ("product_id", Json("x".repeat(16385))),
    ] {
    let old = first[pair.0]
    first[pair.0] = pair.1
    assert_true((Some(graph_report(encode(doc))) catch { _ => None }) is None)
    first[pair.0] = old
  }
}

///|
async test "resume preserves arbitrary JSON number tokens and source identity" {
  for
    pair in [
      (b"1", b"1.0"),
      (b"1e5", b"100000"),
      (b"9007199254740993", b"9007199254740992"),
      (b"0", b"false"),
    ] {
    assert_false(exact_match(load(pair.0), load(pair.1)))
  }
  for
    i, bad in [
      b"{",
      b"{\"x\":1,\"x\":2}",
      b"NaN",
      b"\xff",
      @utf8.encode("[".repeat(2000) + "]".repeat(2000)),
    ] {
    assert_true(
      (Some(load(bad)) catch { _ => None }) is None,
      msg=i.to_string(),
    )
  }
  let source = load(read("examples/plan-worksheet/source-graph.json"))
  let saves = read("examples/resume-plan/saved-form.json")
  guard source is { "items": Array(nodes), .. } else { fail("invalid sample") }
  let report = @topology.Report::{
    ..graph_report(read("examples/graph-explorer/graph-map.json")),
    nodes: nodes.map(n => {
      work_item_id: text(n, "work_item_id"),
      product_id: text(n, "product_id"),
      operation: text(n, "operation"),
      layer: 0,
      depends_on: [],
    }),
  }
  let doc = load(saves)
  let resumed = resume_form(saves, source, report)
  guard doc is Object(form) &&
    doc is { "edits": Array(edits), .. } &&
    edits[0] is Object(first) else {
    fail("invalid saved plan")
  }
  for
    pair in [
      ("timeout_ms", Json(0)),
      ("timeout_ms", Json(86400001)),
      ("timeout_ms", Json(0.5)),
      ("depends_on", Json(["join"])),
      ("depends_on", Json(["absent"])),
      ("input_artifacts", Json(["../unsafe"])),
      ("acceptance_criteria", Json(["duplicate", "duplicate"])),
    ] {
    let old = first[pair.0]
    first[pair.0] = pair.1
    assert_true(
      (Some(resume_form(encode(doc), source, report)) catch { _ => None })
      is None,
    )
    first[pair.0] = old
  }
  edits.rev_in_place()
  assert_eq(
    get(resume_form(encode(doc), source, report), "edits"),
    get(resumed, "edits"),
  )
  form["contract_id"] = Json("moonflow.declared-plan-form-input.v2")
  form["added_templates"] = Json::object({})
  assert_eq(get(resume_form(encode(doc), source, report), "edits"), Json(edits))
  for
    template in [
      Json({ "root": "left" }),
      Json({ "copy": "missing" }),
      Json({ "a..b": "left" }),
      Json({ "unused": "right" }),
    ] {
    form["added_templates"] = template
    assert_true(
      (Some(resume_form(encode(doc), source, report)) catch { _ => None })
      is None,
    )
  }
}
