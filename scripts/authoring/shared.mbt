///|
fn column(name : String) -> Bool {
  !name.is_empty() &&
  name.iter().all(c => c is ('0'..<='9' | 'a'..<='z' | 'A'..<='Z' | '_'))
}

///|
fn identifier(name : String) -> Bool {
  @topology.safe_id(name)
}

///|
fn variants(data : Bytes) -> Array[Map[String, String]] raise {
  let records = @moonflow.plan_csv_records(@utf8.decode(data))
  let header = records[0].map(c => c.trim().to_owned())
  guard header.contains("key") &&
    header.all(column) &&
    Set(header).length() == header.length() else {
    fail("expected key and distinct ASCII column identifiers")
  }
  let rows = []
  let seen = Set([])
  for cells in records[1:] {
    guard cells.length() == header.length() else {
      fail("CSV row has wrong cell count")
    }
    let values = Map([])
    for i, name in header {
      values[name] = cells[i].trim().to_owned()
    }
    let key = values["key"]
    guard identifier(key) && !key.contains("--") && !seen.contains(key) else {
      fail("CSV key must be unique, safe and contain neither .. nor --")
    }
    seen.insert(key)
    rows.push(values)
  }
  rows
}

///|
// Replacements are literal. Never rescan text supplied by the worksheet.
fn substitute(template : String, row : Map[String, String]) -> String raise {
  let result = StringBuilder()
  let mut start = 0
  let mut i = 0
  let mut length = 0
  while i + 1 < template.length() {
    let pair = template[i:i + 2]
    guard pair != "}}" else { fail("unmatched table placeholder close") }
    if pair == "{{" {
      let literal = template[start:i]
      result.write_stringview(literal)
      i += 2
      let begin = i
      while i + 1 < template.length() && template[i:i + 2] != "}}" {
        i += 1
      }
      guard i + 1 < template.length() else {
        fail("unclosed table placeholder")
      }
      let name = template[begin:i].to_owned()
      guard column(name) && row.get(name) is Some(value) else {
        fail("unknown table column: " + name)
      }
      guard !value.is_empty() else { fail("blank table column: " + name) }
      length += literal.length() + value.length()
      guard length <= MAX_BYTES else {
        fail("expanded text exceeds output bound")
      }
      result.write_string(value)
      i += 2
      start = i
    } else {
      i += 1
    }
  }
  guard length + template.length() - start <= MAX_BYTES else {
    fail("expanded text exceeds output bound")
  }
  result.write_stringview(template[start:])
  result.to_string()
}

///|
fn expand_list(
  items : Json,
  name : String,
  row : Map[String, String]?,
) -> Array[String] raise {
  let templates = strings(items, name)
  let result = []
  let mut size = 0
  for template in templates {
    let value = match row {
      Some(cells) => substitute(template, cells)
      None => template
    }
    size += value.length()
    guard size <= MAX_BYTES else { fail("expanded form too large") }
    result.push(value)
  }
  guard Set(result).length() == result.length() else {
    fail("duplicate expanded " + name)
  }
  if name == "input_artifacts" && !result.all(valid_ref) {
    fail("invalid expanded input artifact")
  }
  result
}

///|
fn expand(source : Json, spec : Json, data : Bytes) -> Json raise {
  guard source
    is { "contract_id": "moonsuite.work-model.v1", "items": Array(items), .. } &&
    !items.is_empty() &&
    items.length() <= 256 else {
    fail("expected a work-model graph with 1..256 steps")
  }
  let graph = Map([])
  for item in items {
    let id = text(item, "work_item_id")
    guard identifier(id) && !graph.contains(id) else {
      fail("source step ID must be unique and safe")
    }
    graph[id] = strings(get(item, "depends_on"), "depends_on")
    ignore(expand_list(get(item, "input_artifacts"), "input_artifacts", None))
    ignore(strings(get(item, "acceptance_criteria"), "acceptance_criteria"))
    let value = get(item, "timeout_ms")
    let timeout : Int32 = @json.from_json(value)
    guard timeout >= 1 &&
      timeout <= 86400000 &&
      json_string(value).iter().all(c => c is ('0'..<='9')) else {
      fail("timeout_ms must be an integer in 1..86400000")
    }
  }
  validate_dag(graph)
  fields(spec, 3)
  guard spec
    is {
      "contract_id": "moonflow.shared-table-template.v1",
      "item_bindings": Array(bindings),
      ..
    } else {
    fail("expected a shared table template")
  }
  let repeated = Set(
    strings(get(spec, "repeated_work_item_ids"), "repeated_work_item_ids"),
  )
  let by_id = Map([])
  for binding in bindings {
    let id = text(binding, "template_work_item_id")
    guard graph.contains(id) && repeated.contains(id) && !by_id.contains(id) else {
      fail("binding must name one distinct repeated step")
    }
    ignore(strings(get(binding, "input_artifacts"), "input_artifacts"))
    if binding is { "acceptance_criteria": values, .. } {
      fields(binding, 3)
      ignore(strings(values, "acceptance_criteria"))
    } else {
      fields(binding, 2)
    }
    by_id[id] = binding
  }
  guard by_id.length() == repeated.length() else {
    fail("provide exactly one binding per repeated step")
  }
  let rows = variants(data)
  guard items.length() + repeated.length() * (rows.length() - 1) <= 256 else {
    fail("expanded plan exceeds 256 total work items")
  }
  let added = Map([])
  for id, _ in graph {
    if repeated.contains(id) {
      for row in rows {
        let key = row["key"] + "--" + id
        guard identifier(key) && !graph.contains(key) && !added.contains(key) else {
          fail("invalid or colliding generated ID")
        }
        added[key] = id
      }
    }
  }
  let edits : Array[Json] = []
  let form : Json = {
    "contract_id": "moonflow.declared-plan-form-input.v2",
    "source_kind": "existing-graph",
    "source_graph": source,
    "edits": Json::array(edits),
    "added_templates": Json(added),
  }
  let mut size = encode(form).length()
  for item in items {
    let id = text(item, "work_item_id")
    let repeated_item = repeated.contains(id)
    let settings = by_id.get(id).unwrap_or(item)
    let parts = if repeated_item { rows.length() } else { 1 }
    for i in 0..<parts {
      let row = if repeated_item { Some(rows[i]) } else { None }
      let name = if repeated_item { rows[i]["key"] + "--" + id } else { id }
      let inputs = expand_list(
        get(settings, "input_artifacts"),
        "input_artifacts",
        row,
      )
      let criteria = if settings is { "acceptance_criteria": values, .. } {
        expand_list(values, "acceptance_criteria", row)
      } else {
        strings(get(item, "acceptance_criteria"), "acceptance_criteria")
      }
      let dependencies = []
      for parent in graph[id] {
        if !repeated.contains(parent) {
          dependencies.push(parent)
        } else if repeated_item {
          dependencies.push(rows[i]["key"] + "--" + parent)
        } else {
          for cells in rows {
            dependencies.push(cells["key"] + "--" + parent)
          }
        }
      }
      let edit : Json = {
        "work_item_id": name,
        "input_artifacts": Json(inputs),
        "depends_on": Json(dependencies),
        "acceptance_criteria": Json(criteria),
        "timeout_ms": get(item, "timeout_ms"),
      }
      size += encode(edit).length() + 1
      guard size <= MAX_BYTES else { fail("form exceeds 4 MiB output bound") }
      edits.push(edit)
    }
  }
  form
}

///|
async fn shared_command(args : Array[String]) -> Int32 {
  let dest = match args {
    ["preview", _, _, _] => None
    ["save", _, _, _, path] => Some(path)
    _ =>
      fail("preview GRAPH TEMPLATE ROWS | save GRAPH TEMPLATE ROWS FRESH_FORM")
  }
  let form = expand(load(read(args[1])), load(read(args[2])), read(args[3]))
  let bytes = encode(form)
  guard bytes.length() <= MAX_BYTES else { fail("form exceeds 4 MiB bound") }
  if dest is Some(path) {
    guard form
      is { "edits": Array(edits), "added_templates": Object(added), .. } else {
      fail("invalid generated form")
    }
    create(path, bytes)
    println(
      json_string({
        "form_ref": path,
        "work_item_count": edits.length(),
        "shared_item_count": edits.length() - added.length(),
        "dispatched": false,
        "native_validation_pending": true,
      }),
    )
  } else {
    @stdio.stdout.write(bytes)
  }
  0
}
