///|
test "timestamps and portable paths exclude invalid calendar dates and traversal" {
  for
    failure in [
      "2026-02-29T00:00:00Z", "2024-01-01T25:00:00Z", "2026-04-10T10:00:00+01:00",
      "0000-01-01T00:00:00Z",
    ] {
    assert_true((Some(timestamp(failure)) catch { _ => None }) is None)
  }
  assert_eq(timestamp("2024-02-29T00:00:00Z"), "2024-02-29T00:00:00Z")
  ignore(timestamp(recorded_at([])))
  for path in ["../x", "/private", "a//b", "./x", "x\\..\\file", "\nname"] {
    assert_false(portable(path))
  }
  assert_eq(packet_name(9, "folder/name.ext"), "artifacts/output-0010.ext")
  assert_eq(packet_name(0, "folder/name.<script>"), "artifacts/output-0001.bin")
  assert_eq(escape_html("<script>\"&'"), "&lt;script&gt;&quot;&amp;&#x27;")
}

///|
async test "review packet requires exact succeeded attempt and event identity" {
  let projection = load(read("fixtures/review-packet/projection.json"))
  let history = load(read("fixtures/review-packet/history.json"))
  let item = select_item(projection, "prototype-r1", "inspect-prototype")
  let event = result_event(history, projection, item)
  guard item is Object(fields) &&
    event is Object(data) &&
    projection is Object(row) else {
    fail("invalid fixture")
  }
  for
    name in [
      "active_attempt_id", "output_digest", "input_digest", "result_id", "declaration_id",
      "product_id", "acceptance_criteria", "request_id",
    ] {
    let old = fields[name]
    fields[name] = Json("other")
    assert_true(
      (Some(result_event(history, projection, item)) catch { _ => None })
      is None,
    )
    fields[name] = old
  }
  data["output_artifacts"] = Json(["repeat", "repeat"])
  assert_true(
    (Some(result_event(history, projection, item)) catch { _ => None }) is None,
  )
  row["last_sequence"] = Json(-1)
  assert_true(
    (Some(select_item(projection, "prototype-r1", "inspect-prototype")) catch {
      _ => None
    })
    is None,
  )
}

///|
async test "review findings bind packet, reviewer, exact criteria and evidence" {
  let raw = load(read("fixtures/review-packet/projection.json"))
  let history = load(read("fixtures/review-packet/history.json"))
  let item = select_item(raw, "prototype-r1", "inspect-prototype")
  let manifest : Json = {
    "item": item,
    "head": get(history, "head"),
    "result_event_id": "example",
    "artifacts": [{ "artifact_ref": "outputs/metrics.json" }],
  }
  let form = worksheet_for(manifest, "packet")
  guard form is Object(doc) &&
    form is { "criteria": [Object(first), Object(second)], .. } else {
    fail("invalid fixture")
  }
  for field in ["review_id", "reviewer_id", "review_authority_id"] {
    doc[field] = Json("explicit")
  }
  doc["recorded_at"] = Json("2024-08-31T01:01:01Z")
  doc["decision"] = Json("accepted")
  for row in [first, second] {
    row["satisfied"] = Json(true)
    row["evidence_refs"] = Json(["outputs/metrics.json"])
    row["note"] = Json("checked")
  }
  assert_eq(validate_findings(form, manifest, "packet").length(), 2)
  assert_true(
    (Some(validate_findings(form, manifest, "other")) catch { _ => None })
    is None,
  )
  for
    key in [
      "review_id", "reviewer_id", "review_authority_id", "packet_sha256", "head_binding",
      "item_binding", "result_event_id", "available_evidence",
    ] {
    let old = doc[key]
    doc[key] = Json("")
    assert_true(
      (Some(validate_findings(form, manifest, "packet")) catch { _ => None })
      is None,
    )
    doc[key] = old
  }
  for
    pair in [
      ("criterion", second["criterion"]),
      ("note", Json("")),
      ("satisfied", Json::null()),
      ("satisfied", Json(false)),
      ("evidence_refs", Json(["extra"])),
      ("evidence_refs", Json::array([])),
      ("evidence_refs", Json(["outputs/metrics.json", "outputs/metrics.json"])),
    ] {
    let old = first[pair.0]
    first[pair.0] = pair.1
    assert_true(
      (Some(validate_findings(form, manifest, "packet")) catch { _ => None })
      is None,
    )
    first[pair.0] = old
  }
}

///|
async test "native protocol fields match source contracts" {
  let main = @utf8.decode(read("cmd/main/main.mbt"))
  for
    pattern in [
      "[\"status\", workspace, run_id] => show_status(workspace, run_id)", "[\"control\", workspace, run_id, action, recorded_at, detail]",
      "[\"accepted\", \"blocked\", \"failed\"].contains(projection.outcome)", "\"pause\" => state = \"paused\"",
      "[\"review-outcome\", workspace, run_id, receipt_artifact]", "[\"run-history\", workspace, run_id, format, item_id]",
    ] {
    assert_true(main.contains(pattern))
  }
}
