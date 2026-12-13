///|
fn validate_edges(rows : Map[String, Map[String, String]]) -> Unit raise {
  let graph = Map([])
  for id, row in rows {
    graph[id] = strings(cell(row, "depends_on"), "depends_on")
  }
  validate_dag(graph)
}

///|
fn merge(
  base : Sheet,
  left : Sheet,
  right : Sheet,
  resolution : Bytes?,
) -> (Json, Bytes?) raise {
  for branch in [base, left, right] {
    guard branch.rows.length() == base.rows.length() else {
      fail("branches must retain the base IDs")
    }
    for id, row in base.rows {
      guard branch.rows.get(id) is Some(other) &&
        identity().all(k => row[k] == other[k]) else {
        fail("read-only identity changed for " + json_string(Json(id)))
      }
    }
    validate_edges(branch.rows)
  }
  let conflicts : Array[Json] = []
  let templates : Array[Json] = []
  let rows = Map([])
  let known = Set([])
  for id, row in base.rows {
    let next = row.copy()
    let first = left.rows[id]
    let second = right.rows[id]
    for name in editable() {
      let old = cell(row, name)
      let a = cell(first, name)
      let b = cell(second, name)
      if a == b {
        if a != old {
          next[name] = first[name]
        }
      } else if a == old {
        next[name] = second[name]
      } else if b == old {
        next[name] = first[name]
      } else {
        known.insert((id, name))
        conflicts.push({
          "work_item_id": id,
          "field": name,
          "base": row[name],
          "left": first[name],
          "right": second[name],
        })
        templates.push({
          "work_item_id": id,
          "field": name,
          "choice": Json::null(),
        })
      }
    }
    rows[id] = next
  }
  let template : Json = {
    "contract_id": "moonflow.worksheet-merge-resolution.v1",
    "base_sha256": base.digest,
    "left_sha256": left.digest,
    "right_sha256": right.digest,
    "resolutions": Json(templates),
  }
  if resolution is Some(bytes) {
    let spec = load(bytes)
    fields(spec, 5)
    for name in ["contract_id", "base_sha256", "left_sha256", "right_sha256"] {
      guard get(spec, name) == get(template, name) else {
        fail("worksheet bytes changed; preview again")
      }
    }
    guard get(spec, "resolutions") is Array(choices) &&
      choices.length() == conflicts.length() else {
      fail("resolve every conflict exactly once")
    }
    for choice in choices {
      let action = text(choice, "choice")
      fields(choice, if action == "custom" { 4 } else { 3 })
      let id = text(choice, "work_item_id")
      let name = text(choice, "field")
      guard known.contains((id, name)) else {
        fail("unknown or repeated conflict resolution")
      }
      known.remove((id, name))
      rows[id][name] = match action {
        "custom" => text(choice, "value")
        "left" => left.rows[id][name]
        "right" => right.rows[id][name]
        "base" => base.rows[id][name]
        _ => fail("choose base, left, right or custom")
      }
    }
  }
  let mut blocker : Json = Json::null()
  let mut output : Bytes? = None
  let changes : Array[Json] = []
  if known.is_empty() {
    try {
      let bytes = render(base.header, rows)
      validate_edges(rows)
      output = Some(bytes)
    } catch {
      e => {
        let message = e
          .to_string()
          .split(" FAILED: ")
          .to_array()
          .last()
          .unwrap()
          .to_owned()
        blocker = Json(message)
      }
    }
  }
  if output is Some(_) {
    for id, row in base.rows {
      for name in editable() {
        if cell(row, name) != cell(rows[id], name) {
          changes.push({
            "work_item_id": id,
            "field": name,
            "before": row[name],
            "after": rows[id][name],
          })
        }
      }
    }
  }
  let report : Json = {
    "contract_id": "moonflow.worksheet-merge-preview.v1",
    "base_sha256": base.digest,
    "left_sha256": left.digest,
    "right_sha256": right.digest,
    "source_graph_digest": base.source,
    "conflicts": Json(conflicts),
    "conflicts_resolved": resolution is Some(_),
    "resolution_template": template,
    "ready_to_save": output is Some(_),
    "blocker": blocker,
    "changes": Json(changes),
    "output_sha256": match output {
      Some(b) => Json(hash(b))
      None => Json::null()
    },
    "output_bytes": match output {
      Some(b) => b.length()
      None => 0
    },
    "native_validated": false,
    "dispatched": false,
  }
  if resolution is Some(bytes) && report is Object(map) {
    map["resolution_sha256"] = Json(hash(bytes))
  }
  (report, output)
}

///|
async fn merge_command(args : Array[String]) -> Int32 {
  let resolution = match option(args, "--resolutions") {
    Some(path) => Some(read(path))
    None => None
  }
  let dest = match args {
    ["save", _, _, _, path] => Some(path)
    ["preview", _, _, _] => None
    _ =>
      fail(
        "preview BASE LEFT RIGHT | save BASE LEFT RIGHT FRESH_OUTPUT [--resolutions JSON]",
      )
  }
  let (report, output) = merge(
    sheet(read(args[1])),
    sheet(read(args[2])),
    sheet(read(args[3])),
    resolution,
  )
  if dest is Some(path) {
    guard output is Some(data) else {
      fail(
        "unresolved conflicts or invalid output; preview the current worksheet",
      )
    }
    publish(report, data, path)
  }
  println(display(report))
  if output is Some(_) {
    0
  } else {
    2
  }
}
