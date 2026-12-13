///|
const MAX_FILE : Int32 = 16777216

///|
const MAX_TOTAL : Int32 = 67108864

///|
const MAX_RESPONSE : Int32 = 8388608

///|
fn item_binding() -> Array[String] {
  [
    "work_item_id", "declaration_id", "product_id", "operation", "request_id", "active_attempt_id",
    "idempotency_key", "input_digest", "result_id", "output_digest", "acceptance_criteria",
  ]
}

///|
fn head_binding() -> Array[String] {
  ["run_id", "book_id", "declaration_revision", "source_digest"]
}

///|
fn pretty(doc : Json) -> Bytes {
  @utf8.encode(doc.stringify(escape_slash=false, indent=2) + "\n")
}

///|
fn portable(path : String) -> Bool {
  !path.contains("\\") &&
  !path.iter().any(c => c.to_int() < 32 || c.to_int() == 127) &&
  path.split("/").all(part => part != "" && part != "." && part != "..")
}

///|
fn explicit(value : String, key : String, limit~ : Int32 = 4096) -> Unit raise {
  guard !value.trim().is_empty() && value.iter().count() <= limit else {
    fail(key + " must be explicit nonblank text")
  }
}

///|
fn select_item(doc : Json, run : String, key : String) -> Json raise {
  let items = projection_items(doc, run)
  let matches = items.filter(item => {
    item is { "work_item_id": String(id), .. } && id == key
  })
  guard matches is [item] else { fail("select exactly one recorded work item") }
  guard item is { "status": "review", "attempt_status": "succeeded", .. } else {
    fail("item must be awaiting review with a succeeded current attempt")
  }
  for name in item_binding() {
    if name != "acceptance_criteria" {
      explicit(text(item, name), name)
    }
  }
  let criteria : Array[String] = @json.from_json(
    get(item, "acceptance_criteria"),
  )
  guard !criteria.is_empty() && criteria.all(s => !s.trim().is_empty()) else {
    fail("item has no complete original acceptance criteria")
  }
  item
}

///|
fn result_event(history : Json, projection : Json, item : Json) -> Json raise {
  guard history
    is {
      "contract_id": "moonflow.run-history.v1",
      "selected_work_item_id": selected,
      "head": head,
      "entries": Array(entries),
      ..
    } &&
    selected == get(item, "work_item_id") else {
    fail("history is not the selected item's canonical timeline")
  }
  for name in head_binding() + ["last_sequence"] {
    guard get(head, name) == get(projection, name) else {
      fail("status and history have different run revisions or event heads")
    }
  }
  guard get(head, "run_outcome") == get(projection, "outcome") else {
    fail("status and history have different outcomes")
  }
  let found = []
  for entry in entries {
    let event = get(entry, "event")
    guard get(event, "work_item_id") == selected else {
      fail("history includes unselected item events")
    }
    if event
      is {
        "kind": "attempt-reconciled",
        "attempt_status": "succeeded",
        "attempt_id": attempt,
        "result_id": result,
        ..
      } &&
      attempt == get(item, "active_attempt_id") &&
      result == get(item, "result_id") {
      for
        name in [
          "request_id", "idempotency_key", "input_digest", "output_digest", "declaration_id",
          "product_id", "acceptance_criteria",
        ] {
        guard get(event, name) == get(item, name) else {
          fail("current result history differs in " + name)
        }
      }
      for name in head_binding() {
        guard get(event, name) == get(head, name) else {
          fail("current result history differs in " + name)
        }
      }
      found.push(event)
    }
  }
  guard found is [event] else {
    fail("one current successful result event is required")
  }
  guard strings(get(event, "output_artifacts"), "output_artifacts").length() <=
    128 else {
    fail("at most 128 result outputs")
  }
  event
}

///|
fn escape_html(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#x27;")
}

///|
fn index_page(manifest : Json) -> Bytes raise {
  let item = get(manifest, "item")
  let head = get(manifest, "head")
  let event_id = match head {
    { "last_event_id": String(s), .. } => s
    _ => ""
  }
  let details = [
    ("Run", text(head, "run_id")),
    ("Work item", text(item, "work_item_id")),
    ("Book", text(head, "book_id")),
    ("Declaration revision", text(head, "declaration_revision")),
    ("Event head", json_string(get(head, "last_sequence")) + ": " + event_id),
    ("Attempt", text(item, "active_attempt_id")),
    ("Result", text(item, "result_id")),
    ("Recorded output digest", text(item, "output_digest")),
    ("Packet recorded at", text(manifest, "recorded_at")),
  ]
  let html = StringBuilder()
  html.write_string(
    (
      #|<!doctype html><html lang="en"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'"><title>MoonFlow pending result review</title><style>body{font:16px system-ui;max-width:850px;margin:3em auto;padding:0 1em}dd{margin-bottom:.7em;overflow-wrap:anywhere}li{margin:.8em 0}small{overflow-wrap:anywhere}</style></head><body><h1>Pending result review</h1><p>This result is awaiting internal review. Exporting or opening this packet does not accept the work, grant authority, establish customer approval, or record payment.</p><h2>Identity</h2><dl>
    ),
  )
  for pair in details {
    html.write_string(
      "<dt>" + pair.0 + "</dt><dd>" + escape_html(pair.1) + "</dd>",
    )
  }
  html.write_string("</dl><h2>Original acceptance criteria</h2><ol>")
  let criteria : Array[String] = @json.from_json(
    get(item, "acceptance_criteria"),
  )
  for value in criteria {
    html.write_string("<li>" + escape_html(value) + "</li>")
  }
  html.write_string("</ol><h2>Current result outputs</h2><ol>")
  guard get(manifest, "artifacts") is Array(items) else {
    fail("missing artifacts")
  }
  for asset in items {
    html.write_string(
      "<li><a href=\"" +
      escape_html(text(asset, "packet_path")) +
      "\">" +
      escape_html(text(asset, "artifact_ref")) +
      "</a> (" +
      json_string(get(asset, "size_bytes")) +
      " bytes)<br><small>" +
      escape_html(text(asset, "sha256")) +
      "</small></li>",
    )
  }
  html.write_string(
    (
      #|</ol><p>The original bytes above match the recorded ordered output digest. Treat adapter outputs as untrusted files. Inspect them with an appropriate viewer and do not execute them.</p><h2>Evidence and next step</h2><p><a href="manifest.json">Packet manifest</a> · <a href="history.json">Selected item timeline</a></p><p>Keep notes separately. Return to the canonical MoonFlow host and reload this exact run, attempt and result before using its existing governed review-outcome action. This packet is an observation and may now be stale. It contains no review decision or importable approval.</p></body></html>
    ),
  )
  @utf8.encode(html.to_string() + "\n")
}

///|
fn output_prefix(index : Int32) -> String {
  let number = (index + 1).to_string()
  "artifacts/output-" + "0".repeat(4 - number.length()) + number + "."
}

///|
fn extension(name : String) -> Bool {
  name.length() > 0 &&
  name.length() <= 12 &&
  name.iter().all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9'))
}

///|
fn packet_name(index : Int32, path : String) -> String {
  let name = path.split("/").to_array().last().unwrap().to_owned()
  let suffix = match name.rev_find(".") {
    Some(i) if i > 0 => name[i + 1:].to_owned()
    _ => ""
  }
  output_prefix(index) + (if extension(suffix) { suffix } else { "bin" })
}

///|
fn output_digest(artifacts : Array[Json]) -> String raise {
  hash(
    @utf8.encode(
      artifacts
      .map(a => text(a, "artifact_ref") + "|" + text(a, "sha256"))
      .join("\n"),
    ),
  )
}

///|
async fn collect_result(
  op : Operator,
  run : String,
  key : String,
  stamp : String,
) -> (Json, Map[String, Bytes]) {
  let (before, _) = op.invoke(["status", op.root, run])
  let item = select_item(before, run, key)
  let (history, raw) = op.invoke(["run-history", op.root, run, "--json", key])
  let event = result_event(history, before, item)
  let assets : Array[Json] = []
  let members = Map([])
  let mut total = 0
  for i, path in strings(get(event, "output_artifacts"), "output_artifacts") {
    guard portable(path) else { fail("output must be a portable reference") }
    let file = @fs.realpath(op.root + "/" + path)
    guard beneath(file, op.root) else { fail("output escapes the workspace") }
    let data = read(file, max=MAX_FILE)
    total += data.length()
    guard total <= MAX_TOTAL else {
      fail("current result outputs exceed 64 MiB")
    }
    let name = packet_name(i, path)
    members[name] = data
    assets.push({
      "artifact_ref": path,
      "packet_path": name,
      "size_bytes": data.length(),
      "sha256": hash(data),
    })
  }
  let observed = output_digest(assets)
  guard observed == text(item, "output_digest") else {
    fail("output bytes do not match the recorded result digest")
  }
  guard op.invoke(["status", op.root, run]).0 == before else {
    fail("run changed during export")
  }
  let manifest : Json = {
    "contract_id": "moonflow.review-packet.v1",
    "recorded_at": stamp,
    "head": get(history, "head"),
    "item": item,
    "result_event_id": get(event, "event_id"),
    "artifact_digest_verified": true,
    "observed_output_digest": observed,
    "history_sha256": hash(raw),
    "artifacts": Json(assets),
    "review_decision": Json::null(),
    "limits": "Local observation only; not a review receipt, backup, authority, customer acceptance or payment.",
  }
  members["history.json"] = raw
  members["manifest.json"] = pretty(manifest)
  members["index.html"] = index_page(manifest)
  (manifest, members)
}

///|
fn packet_zip(members : Map[String, Bytes]) -> Bytes raise {
  let entries = []
  for name, data in members {
    guard data.length() <= MAX_FILE else {
      fail("packet member exceeds 16 MiB")
    }
    entries.push((name, data.to_fixedarray()))
  }
  let opts : @fzip.ZipEntryOptions = {
    ..@fzip.ZipEntryOptions::default(),
    level: 0,
    mtime: 0x00210000,
    os: 3,
    attrs: 0o100600 << 16,
  }
  Bytes::from_array(@fzip.zip_sync_checked(entries, opts~))
}

///|
async fn export_packet(root : String, args : Array[String]) -> Unit {
  let op = operator(root, args)
  let run = required(args, "--run")
  let key = required(args, "--item")
  let stamp = recorded_at(args)
  let output = destination(required(args, "--output"), op.root)
  guard args.is_empty() && identifier(run) else {
    fail("expected one safe run ID and one item")
  }
  explicit(key, "work item", limit=256)
  let (manifest, members) = collect_result(op, run, key, stamp)
  let data = packet_zip(members)
  create(output, data)
  println(
    json_string({
      "contract_id": "moonflow.review-packet-export.v1",
      "output": output,
      "sha256": hash(data),
      "run_id": run,
      "work_item_id": key,
      "result_id": get(get(manifest, "item"), "result_id"),
      "artifact_count": members.length() - 3,
      "review_decision": Json::null(),
    }),
  )
}
