///|
// Json equality compares numbers by their floating value. A saved plan must
// retain every number token, including unknown annotations beyond 2^53.
fn exact_match(left : Json, right : Json) -> Bool {
  match (left, right) {
    (Number(_, repr=a), Number(_, repr=b)) => a == b && left == right
    (Object(a), Object(b)) => {
      if a.length() != b.length() {
        return false
      }
      for name, item in a {
        if !(b.get(name) is Some(value) && exact_match(item, value)) {
          return false
        }
      }
      true
    }
    (Array(a), Array(b)) => {
      if a.length() != b.length() {
        return false
      }
      for i, item in a {
        if !exact_match(item, b[i]) {
          return false
        }
      }
      true
    }
    _ => left == right
  }
}

///|
fn graph_report(data : Bytes) -> @topology.Report raise {
  let doc = load(data)
  guard doc
    is {
      "contract_id": "moonflow.declared-graph-map.v1",
      "nodes": Array(nodes),
      ..
    } else {
    fail("expected moonflow.declared-graph-map.v1")
  }
  guard nodes.length() > 0 && nodes.length() <= 256 else {
    fail("graph map must contain 1..256 nodes")
  }
  explicit(text(doc, "graph_id"), "graph_id", limit=16384)
  guard valid_hash(text(doc, "source_graph_digest")) else {
    fail("invalid source_graph_digest")
  }
  for node in nodes {
    for name in ["work_item_id", "product_id", "operation"] {
      explicit(text(node, name), name, limit=16384)
    }
    ignore(integer(node, "layer", limit=nodes.length() - 1))
    guard get(node, "depends_on") is Array(deps) &&
      deps.length() <= nodes.length() else {
      fail("too many prerequisites")
    }
  }
  ignore(integer(doc, "edge_count", limit=65536))
  let report : @topology.Report = @json.from_json(doc)
  guard @topology.graph(report.nodes).report(report) == report else {
    fail("report disagrees with declared topology")
  }
  report
}

///|
fn validate_source(source : Json, report : @topology.Report) -> Unit raise {
  guard source
    is {
      "contract_id": "moonsuite.work-model.v1",
      "graph_id": String(id),
      "items": Array(items),
      ..
    } &&
    id == report.graph_id &&
    items.length() == report.nodes.length() else {
    fail("native report differs from full source")
  }
  for i, item in items {
    let node = Json(report.nodes[i])
    for key in ["work_item_id", "product_id", "operation", "depends_on"] {
      guard get(item, key) == get(node, key) else {
        fail("native report differs from full source declarations")
      }
    }
    for key in ["input_artifacts", "acceptance_criteria"] {
      let values : Array[String] = @json.from_json(get(item, key))
      guard !values.is_empty() && values.all(s => !s.trim().is_empty()) else {
        fail("full source requires " + key + " string arrays")
      }
    }
    guard integer(item, "timeout_ms", limit=86400000) > 0 else {
      fail("invalid timeout")
    }
  }
}

///|
fn resume_form(
  data : Bytes,
  source : Json,
  report : @topology.Report,
) -> Json raise {
  let doc = load(data)
  guard doc
    is {
      "contract_id": String(contract),
      "source_kind": "existing-graph",
      "source_graph": saved,
      "edits": Array(edits),
      ..
    } &&
    edits.length() > 0 &&
    edits.length() <= 256 else {
    fail("expected existing-graph plan form with 1..256 items")
  }
  let v2 = contract == "moonflow.declared-plan-form-input.v2"
  guard v2 || contract == "moonflow.declared-plan-form-input.v1" else {
    fail("expected v1 or v2 form")
  }
  fields(doc, if v2 { 5 } else { 4 })
  guard exact_match(saved, source) else {
    fail("saved plan source differs from the selected full graph")
  }
  let ids = report.nodes.map(n => n.work_item_id)
  let templates : Map[String, String] = if v2 {
    @json.from_json(get(doc, "added_templates"))
  } else {
    Map([])
  }
  for name, base in templates {
    guard identifier(name) && !ids.contains(name) && ids.contains(base) else {
      fail("added template must name an original source item and use a new ID")
    }
  }
  let by_id = Map([])
  let deps = Map([])
  for edit in edits {
    fields(edit, 5)
    let id = text(edit, "work_item_id")
    guard !by_id.contains(id) && (ids.contains(id) || templates.contains(id)) else {
      fail("unknown or duplicate work item")
    }
    for name in ["input_artifacts", "acceptance_criteria", "depends_on"] {
      let values = strings(get(edit, name), name)
      for value in values {
        explicit(value, name, limit=16384)
      }
      if name == "depends_on" {
        deps[id] = values
      }
      if name == "input_artifacts" && !values.all(@topology.valid_path) {
        fail(
          "saved input artifacts must be workspace-relative without empty or parent segments",
        )
      }
    }
    guard integer(edit, "timeout_ms", limit=86400000) > 0 else {
      fail("invalid timeout")
    }
    by_id[id] = edit
  }
  for id, _ in templates {
    guard by_id.contains(id) else { fail("added template has no edited item") }
  }
  guard v2 || by_id.length() == ids.length() else {
    fail("v1 plans must retain every source item")
  }
  validate_dag(deps)
  {
    "edits": Json(if v2 { edits } else { ids.map(id => by_id[id]) }),
    "added_templates": Json(templates),
    "form_sha256": hash(data),
  }
}

///|
async fn graph_export(
  path : String,
  out : String,
  args : Array[String],
) -> Unit {
  let author = if args.search("--author") is Some(i) {
    ignore(args.remove(i))
    true
  } else {
    false
  }
  let executable = option(args, "--cli")
  let saved = option(args, "--resume")
  let pin = option(args, "--cli-sha256")
  guard args.is_empty() &&
    author == (executable is Some(_)) &&
    (author || (saved is None && pin is None)) else {
    fail("--author and --cli must be supplied together for editing or --resume")
  }
  let raw = read(path, max=if author { MAX_BYTES } else { MAX_WORKSHEET })
  let mut metadata : Json = Json::null()
  let mut prior = None
  let mut form_digest : Json = Json::null()
  let (report, digest) = if executable is Some(bin) {
    let cli = @fs.realpath(bin)
    let expected = match pin {
      Some(value) => {
        guard valid_hash("sha256:" + value) &&
          hash(read(cli, max=268435456)) == "sha256:" + value else {
          fail("trusted native executable pin verification failed")
        }
        value
      }
      None => text(retained(".", cli), "cli_sha256")
    }
    let source = load(raw)
    guard source is { "contract_id": "moonsuite.work-model.v1", .. } else {
      fail("authoring requires a full source graph")
    }
    let absolute = @fs.realpath(path)
    let index = absolute.rev_find("/").unwrap()
    let root = absolute[:index.max(1)].to_owned()
    let name = absolute[index + 1:].to_owned()
    let output = @shell.Cmd(
      cli,
      ["graph-map", root, name, "--json"],
      stdin=Binary(b""),
    ).output(timeout_ms=60000, max_output_bytes=MAX_WORKSHEET)
    guard read(path) == raw && @fs.realpath(path) == absolute else {
      fail("source graph bytes changed during graph-map")
    }
    guard output.exit_code() == 0 else {
      fail("native graph-map refused the source graph")
    }
    let report = graph_report(output.stdout_bytes())
    validate_source(source, report)
    let info : Map[String, Json] = {
      "source_text": Json(@utf8.decode(raw)),
      "source_bytes_sha256": Json(hash(raw)),
      "native_cli_sha256": Json(expected),
    }
    if saved is Some(file) {
      let bytes = read(file)
      info["resume"] = resume_form(bytes, source, report)
      prior = Some((file, bytes))
      form_digest = Json(hash(bytes))
    }
    guard hash(read(cli, max=268435456)) == "sha256:" + expected else {
      fail("executable changed during graph export")
    }
    metadata = Json(info)
    (report, hash(output.stdout_bytes()))
  } else {
    (graph_report(raw), hash(raw))
  }
  let data = @utf8.encode(graph_page(report, digest, metadata))
  guard read(path) == raw else {
    fail("source graph bytes changed before output")
  }
  if prior is Some((file, bytes)) {
    guard read(file) == bytes else {
      fail("saved plan bytes changed before output")
    }
  }
  create(out, data)
  println(
    json_string({
      "contract_id": "moonflow.graph-explorer-export.v1",
      "output": out,
      "graph_id": report.graph_id,
      "report_sha256": digest,
      "html_sha256": hash(data),
      "node_count": report.nodes.length(),
      "authoring": author,
      "resumed_form_sha256": form_digest,
      "dispatched": false,
    }),
  )
}
