///|
fn integer(
  doc : Json,
  key : String,
  limit~ : Int32 = 2147483647,
) -> Int32 raise {
  let value = get(doc, key)
  guard json_string(value).iter().all(c => c is ('0'..<='9')) else {
    fail("expected non-negative integer " + key)
  }
  let n : Int32 = @json.from_json(value)
  guard n >= 0 && n <= limit else { fail("out of range " + key) }
  n
}

///|
fn snapshot(value : Json) -> Map[String, Json] raise {
  match value {
    Null => Map([])
    Object(row) if row.get("status") is Some(String(_)) => row
    _ => fail("invalid item snapshot")
  }
}

///|
fn history_rows(report : Json) -> Array[Json] raise {
  guard report
    is {
      "contract_id": "moonflow.run-history.v1",
      "head": head,
      "entries": Array(entries),
      "selected_work_item_id": selection,
      ..
    } else {
    fail("expected run-history.v1 export")
  }
  for
    name in [
      "book_id", "declaration_revision", "source_digest", "last_event_id", "recorded_at",
      "run_outcome",
    ] {
    ignore(text(head, name))
  }
  let run = text(head, "run_id")
  guard !run.trim().is_empty() else { fail("blank run ID") }
  let last = integer(head, "last_sequence")
  guard selection == Json::null() ||
    (selection is String(s) && !s.trim().is_empty()) else {
    fail("invalid selection")
  }
  let count = integer(report, "canonical_event_count", limit=4096)
  guard count + integer(report, "duplicate_event_count", limit=4096) ==
    integer(report, "input_event_count", limit=4096) &&
    entries.length() <= count &&
    (selection != Json::null() || entries.length() == count) else {
    fail("inconsistent event counts")
  }
  let mut seq = -1
  let mut id = ""
  let seen = Set([])
  for entry in entries {
    let event = get(entry, "event")
    ignore(text(event, "kind"))
    ignore(text(event, "recorded_at"))
    let key = text(event, "work_item_id")
    guard text(event, "run_id") == run &&
      (selection == Json::null() || selection == Json(key)) else {
      fail("event outside selected run or item")
    }
    id = text(event, "event_id")
    guard !id.is_empty() && !seen.contains(id) else {
      fail("duplicate or empty event ID")
    }
    seen.insert(id)
    let n = integer(event, "sequence", limit=last)
    guard n > seq else { fail("events must be in canonical sequence") }
    seq = n
    for side in ["before", "after"] {
      ignore(snapshot(get(entry, side)))
      ignore(text(entry, "run_outcome_" + side))
    }
  }
  guard entries.is_empty() ||
    selection != Json::null() ||
    (seq == last && text(head, "last_event_id") == id) else {
    fail("head differs from final event")
  }
  entries
}

///|
fn escaped(doc : Json, name : String) -> String raise {
  escape_html(text(doc, name))
}

///|
fn options(values : Map[String, Int32]) -> String {
  let output = StringBuilder()
  for name, index in values {
    output.write_string(
      "<option value=\"" +
      index.to_string() +
      "\">" +
      escape_html(if name == "" { "Run-level" } else { name }) +
      "</option>",
    )
  }
  output.to_string()
}

///|
fn card(index : Int32, entry : Json) -> String raise {
  let event = get(entry, "event")
  let before = snapshot(get(entry, "before"))
  let after = snapshot(get(entry, "after"))
  let status = fn(state : Map[String, Json]) {
    match state.get("status") {
      Some(String(s)) => escape_html(s)
      _ => "No item snapshot"
    }
  }
  let changed = StringBuilder()
  let keys = Set([])
  for row in [before, after] {
    for key, _ in row {
      if before.get(key) == after.get(key) || keys.contains(key) {
        continue
      }
      keys.insert(key)
      changed.write_string("<tr><th>" + escape_html(key) + "</th>")
      for state in [before, after] {
        changed.write_string(
          "<td><pre>" +
          escape_html(display(state.get(key).unwrap_or(Json::null()))) +
          "</pre></td>",
        )
      }
      changed.write_string("</tr>")
    }
  }
  let key = escaped(event, "work_item_id")
  let name = if key == "" { "Run-level" } else { key }
  let html =
    $|<article id="event-\{index}" data-index="\{index}"><h2><a href="#event-\{index}">#\{integer(event,"sequence")}</a> \{escaped(event,"kind")} · \{name}</h2>
    $|<p>Event \{escaped(event,"event_id")} · Recorded \{escaped(event,"recorded_at")}</p>
    $|<p>Item \{status(before)} → \{status(after)}. Run \{escaped(entry,"run_outcome_before")} → \{escaped(entry,"run_outcome_after")}</p>
    $|<table><caption>Changed snapshot fields. JSON null may represent an absent field. See complete snapshots below.</caption><thead><tr><th>Field</th><th>Before</th><th>After</th></tr></thead><tbody>\{changed.to_string()}</tbody></table>
    $|<details><summary>This event only</summary><pre>\{escape_html(display(event))}</pre></details>
    $|<details><summary>Complete before snapshot</summary><pre>\{escape_html(display(get(entry,"before")))}</pre></details>
    $|<details><summary>Complete after snapshot</summary><pre>\{escape_html(display(get(entry,"after")))}</pre></details></article>
  html
}

///|
async fn history_page(data : Bytes) -> String {
  let report = load(data)
  let rows = history_rows(report)
  let head = get(report, "head")
  let items = Map([])
  let kinds = Map([])
  let cards = StringBuilder()
  let search : Array[Json] = []
  for i, row in rows {
    let event = get(row, "event")
    let key = text(event, "work_item_id")
    let kind = text(event, "kind")
    if !items.contains(key) {
      items[key] = items.length()
    }
    if !kinds.contains(kind) {
      kinds[kind] = kinds.length()
    }
    cards.write_string(card(i, row))
    search.push({
      "item": items[key],
      "kind": kinds[kind],
      "text": json_string(row),
    })
  }
  let payload = ascii(json_string(Json(search))).replace_all(
    old="<",
    new="\\u003c",
  )
  let script = read("scripts/generated/history.js")
  guard hash(script) ==
    "sha256:4bddb51ab3f2bd65a2f2c8585e2dacf46f1b1c1a43fd311e6e5b31c0c3a22139" else {
    fail("history bundle differs from reviewed build")
  }
  let selection = match get(report, "selected_work_item_id") {
    String(s) => escape_html(s)
    _ => "All items"
  }
  let empty = if rows.is_empty() { "" } else { "hidden" }
  let html =
    $|<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
    $|<title>MoonFlow recorded timeline</title><style>body{font:16px system-ui;max-width:1100px;margin:2rem auto;padding:1rem}article{border-top:2px solid #888;margin-top:2rem}pre{white-space:pre-wrap;overflow-wrap:anywhere}td,th{border:1px solid #aaa;padding:.4rem;vertical-align:top}table{border-collapse:collapse;width:100%}label{display:inline-block;margin:.5rem}[hidden]{display:none}@media print{article[hidden]{display:block}nav{display:none}}</style>
    $|<h1>\{escaped(head,"run_id")} recorded timeline</h1><p>Read-only exported evidence. No replay, execution, current-state verification or acceptance is performed. Order follows canonical sequence.</p>
    $|<p>Exact report SHA-256 \{hash(data)[7:]}</p><p>Selected export scope \{selection}. Supplied events \{integer(report,"input_event_count")}. Canonical \{integer(report,"canonical_event_count")}, duplicate deliveries omitted: \{integer(report,"duplicate_event_count")}.</p>
    $|<details><summary>Complete recorded run head</summary><pre>\{escape_html(display(head))}</pre></details>
    $|<p>Retained artifacts and approvals in snapshots are cumulative. References are displayed as text and never opened.</p>
    $|<nav hidden><label>Item <select id="item"><option value="">All items</option>\{options(items)}</select></label><label>Event kind <select id="kind"><option value="">All kinds</option>\{options(kinds)}</select></label><label>Search event and snapshots <input id="search" type="search"></label><button id="reset">Reset</button></nav>
    $|<p id="count" aria-live="polite">\{rows.length()} events</p><p id="empty" \{empty}>No events in this view.</p>\{cards.to_string()}
    $|<script id="timeline-data" type="application/json">\{payload}</script><script>\{@utf8.decode(script)}</script></html>
  html
}

///|
async fn history_export(path : String, output : String) -> Unit {
  let raw = read(path, max=MAX_RESPONSE)
  let html = @utf8.encode(history_page(raw))
  create(output, html)
  println(
    json_string({
      "report_sha256": hash(raw)[7:].to_owned(),
      "output_sha256": hash(html)[7:].to_owned(),
      "dispatched": false,
    }),
  )
}
