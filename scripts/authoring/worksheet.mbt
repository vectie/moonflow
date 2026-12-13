///|
priv struct Sheet {
  header : Array[String]
  digest : String
  source : String
  rows : Map[String, Map[String, String]]
  inputs : Map[String, Array[String]]
}

///|
fn identity() -> Array[String] {
  ["source_graph_digest", "work_item_id", "product_id", "operation"]
}

///|
fn editable() -> Array[String] {
  ["input_artifacts", "depends_on", "acceptance_criteria", "timeout_ms"]
}

///|
fn cell(row : Map[String, String], name : String) -> Json raise {
  if name == "timeout_ms" {
    let token = row[name].trim()
    guard !token.is_empty() && token.iter().all(c => c is ('0'..<='9')) else {
      fail("invalid timeout_ms")
    }
    let n = @string.parse_int(token, radix=10)
    guard n >= 1 && n <= 86400000 else {
      fail("timeout_ms must be 1..86400000")
    }
    Json(n)
  } else {
    @json.parse(row[name], reject_duplicate_keys=true)
  }
}

///|
fn sheet(raw : Bytes) -> Sheet raise {
  let records = @moonflow.plan_csv_records(
    @utf8.decode(raw),
    preserve_quoted_cr=true,
  )
  let header = records[0]
  let names = header.map(s => s.trim().to_owned())
  guard names.length() == 8 && Set(names) == Set(identity() + editable()) else {
    fail("expected eight native worksheet columns")
  }
  let rows = Map([])
  let inputs = Map([])
  let mut source = ""
  for record in records[1:] {
    guard record.length() == names.length() else {
      fail("worksheet row has wrong cell count")
    }
    let row = Map([])
    for i, name in names {
      row[name] = record[i]
    }
    let id = row["work_item_id"]
    guard !id.trim().is_empty() && !rows.contains(id) else {
      fail("blank or duplicate work_item_id")
    }
    let digest = row["source_graph_digest"]
    guard valid_hash(digest) && (source.is_empty() || source == digest) else {
      fail("invalid or mixed source graph identities")
    }
    source = digest
    guard !row["product_id"].trim().is_empty() &&
      !row["operation"].trim().is_empty() else {
      fail("blank product or operation")
    }
    for name in editable() {
      let value = cell(row, name)
      if name != "timeout_ms" {
        let values = strings(value, name)
        if name == "input_artifacts" {
          guard values.all(valid_ref) else {
            fail("invalid workspace relative input")
          }
          inputs[id] = values
        }
      }
    }
    rows[id] = row
  }
  { header, digest: hash(raw), source, rows, inputs, }
}

///|
fn write_line(out : CsvOutput, cells : Array[String]) -> Unit raise {
  for i, c in cells {
    if i > 0 {
      out.sink.write_char(',')
    }
    out.sink.write_char('"')
    let escaped = c.replace_all(old="\"", new="\"\"")
    out.units += escaped.length() + 3
    out.sink.write_string(escaped)
    out.sink.write_char('"')
    guard out.units <= 1048576 else {
      fail("worksheet exceeds 1,048,576 UTF-16 units")
    }
  }
  out.sink.write_char('\n')
}

///|
fn render(
  header : Array[String],
  rows : Map[String, Map[String, String]],
) -> Bytes raise {
  let out = CsvOutput::{ sink: StringBuilder(), units: 0, }
  write_line(out, header)
  for _, row in rows {
    write_line(out, header.map(name => row[name.trim().to_owned()]))
  }
  let bytes = @utf8.encode(out.sink.to_string())
  ignore(sheet(bytes))
  bytes
}

///|
fn inventory(s : Sheet) -> Json {
  let grouped : Map[String, (Array[String], Array[String])] = Map([])
  let mut count = 0
  for id, refs in s.inputs {
    for artifact in refs {
      count += 1
      if !grouped.contains(artifact) {
        grouped[artifact] = ([], [])
      }
      let (ids, products) = grouped[artifact]
      ids.push(id)
      let product = s.rows[id]["product_id"]
      if !products.contains(product) {
        products.push(product)
      }
    }
  }
  let entries : Array[Json] = []
  let mut shared = 0
  for artifact, group in grouped {
    let (ids, products) = group
    if ids.length() > 1 {
      shared += 1
    }
    entries.push({
      "artifact_ref": artifact,
      "work_item_ids": Json(ids),
      "product_ids": Json(products),
      "shared": ids.length() > 1,
    })
  }
  {
    "contract_id": "moonflow.worksheet-input-inventory.v1",
    "worksheet_sha256": s.digest,
    "source_graph_digest": s.source,
    "work_item_count": s.rows.length(),
    "reference_count": count,
    "unique_input_count": entries.length(),
    "shared_input_count": shared,
    "inputs": Json(entries),
    "payloads_read": false,
    "dispatched": false,
  }
}

///|
fn rebind(s : Sheet, raw : Bytes) -> (Json, Bytes) raise {
  let spec = load(raw)
  fields(spec, 3)
  guard text(spec, "contract_id") == "moonflow.input-rebindings.v1" &&
    text(spec, "worksheet_sha256") == s.digest else {
    fail("worksheet bytes changed; update mapping identity")
  }
  guard get(spec, "replacements") is Array(items) &&
    !items.is_empty() &&
    items.length() <= 256 else {
    fail("expected 1..256 replacements")
  }
  let known = Set([])
  for _, refs in s.inputs {
    for artifact in refs {
      known.insert(artifact)
    }
  }
  let selected = Map([])
  for item in items {
    fields(item, 2)
    let old = text(item, "from")
    let next = text(item, "to")
    guard known.contains(old) && !selected.contains(old) else {
      fail("replacement source is absent or repeated")
    }
    guard next != old && valid_ref(next) else {
      fail("invalid replacement target")
    }
    selected[old] = next
  }
  let out = CsvOutput::{ sink: StringBuilder(), units: 0, }
  write_line(out, s.header)
  let ids = []
  let changes : Array[Json] = []
  for id, before in s.inputs {
    let after = before.map(artifact => {
      selected.get(artifact).unwrap_or(artifact)
    })
    guard Set(after).length() == after.length() else {
      fail("duplicate inputs for " + id)
    }
    let row = s.rows[id].copy()
    if before != after {
      row["input_artifacts"] = json_string(Json(after))
      ids.push(id)
      changes.push({
        "work_item_id": id,
        "product_id": row["product_id"],
        "before": Json(before),
        "after": Json(after),
      })
    }
    write_line(out, s.header.map(name => row[name.trim().to_owned()]))
  }
  let data = @utf8.encode(out.sink.to_string())
  ignore(sheet(data))
  (
    {
      "contract_id": "moonflow.worksheet-input-rebind-preview.v1",
      "worksheet_sha256": s.digest,
      "mapping_sha256": hash(raw),
      "source_graph_digest": s.source,
      "output_sha256": hash(data),
      "output_bytes": data.length(),
      "changed_item_ids": Json(ids),
      "replacement_count": selected.length(),
      "changes": Json(changes),
      "payloads_read": false,
      "dispatched": false,
    },
    data,
  )
}

///|
fn pretty_report(report : Json) -> String raise {
  let quote = fn(v : Json) { ascii(json_string(v)) }
  let list = fn(v : Json) raise {
    let items : Array[String] = @json.from_json(v)
    items.map(s => quote(Json(s))).join(", ")
  }
  let lines = [
    "Worksheet: " + text(report, "worksheet_sha256"),
    "Reported source graph: " + text(report, "source_graph_digest"),
  ]
  if report is { "inputs": Array(inputs), .. } {
    lines.push(
      inputs.length().to_string() +
      " distinct inputs; " +
      json_string(get(report, "shared_input_count")) +
      " shared",
    )
    for item in inputs {
      lines.push(
        quote(get(item, "artifact_ref")) +
        " -> " +
        list(get(item, "work_item_ids")),
      )
    }
  } else {
    guard get(report, "changes") is Array(changes) else { fail("bad changes") }
    lines.push(
      changes.length().to_string() +
      " changed work items; output " +
      text(report, "output_sha256"),
    )
    for item in changes {
      lines.push(
        quote(get(item, "work_item_id")) +
        ": [" +
        list(get(item, "before")) +
        "] -> [" +
        list(get(item, "after")) +
        "]",
      )
    }
    if report is { "output": v, .. } {
      lines.push("Created worksheet: " + quote(v))
    }
  }
  lines.push(
    "Planning only. No payload read, file move, plan import, readiness check or dispatch.",
  )
  lines.join("\n")
}

///|
priv struct CsvOutput {
  sink : StringBuilder
  mut units : Int32
}
