///|
fn composition_safe_id(value : String) -> Bool {
  catalog_safe_identifier(value) && value != "." && !value.contains("..")
}

///|
/// Compose complete declared graphs into new work. No source state or acceptance
/// is carried forward. Inputs remain relative to one shared workspace.
pub fn compose_declared_graph_v1(request : Json) -> Json raise {
  let fields = wire_object(request, "graph composition")
  guard wire_string(fields, "contract_id") ==
    "moonflow.graph-composition-input.v1" else {
    fail("unsupported graph composition contract")
  }
  let graph_id = wire_string(fields, "graph_id")
  let book_id = wire_string(fields, "book_id")
  let recorded_at = wire_string(fields, "recorded_at")
  guard composition_safe_id(graph_id) && composition_safe_id(book_id) else {
    fail("composition graph_id and book_id must be safe identifiers")
  }
  guard catalog_timestamp_is_canonical(recorded_at) else {
    fail("composition recorded_at must be canonical UTC")
  }
  let sources = catalog_json_values(fields, "sources")
  guard sources.length() >= 2 && sources.length() <= 16 else {
    fail("composition requires 2..16 sources")
  }
  let links = catalog_json_values(fields, "links")
  guard links.length() <= 256 else {
    fail("composition supports at most 256 links")
  }
  let identity = plan_digest(request)
  let aliases : Array[String] = []
  let items : Array[Json] = []
  let by_id : Map[String, Json] = Map([])
  let owners : Map[String, String] = Map([])
  let provenance : Array[Json] = []
  for source_value in sources {
    let source = wire_object(source_value, "composition source")
    let source_alias = wire_string(source, "alias")
    guard composition_safe_id(source_alias) && !aliases.contains(source_alias) else {
      fail("composition source alias must be safe and unique: \{source_alias}")
    }
    aliases.push(source_alias)
    let graph = match source.get("graph") {
      Some(value) => @json.parse(value.stringify())
      None => fail("composition source requires graph")
    }
    let original = wire_object(graph, "source graph")
    let source_id = wire_string(original, "graph_id")
    guard source_id != graph_id else {
      fail("composition graph_id must differ from every source graph_id")
    }
    let source_items = catalog_json_values(original, "items")
    guard items.length() + source_items.length() <= 256 else {
      fail("composition supports at most 256 total work items")
    }
    // Reuse the complete existing plan validation, including artifact references,
    // integer timeouts, required editable fields and dependency cycles.
    ignore(
      start_declared_plan_v1(graph, source_alias, "existing-graph", recorded_at),
    )
    let mappings : Array[Json] = []
    for value in source_items {
      let item = wire_object(value, "composition item")
      let old_id = wire_string(item, "work_item_id")
      let new_id = source_alias + "." + old_id
      guard composition_safe_id(new_id) && !by_id.contains(new_id) else {
        fail("composed work_item_id must be safe and unique: \{new_id}")
      }
      mappings.push({
        "source_work_item_id": ToJson::to_json(old_id),
        "source_declaration_id": item["declaration_id"],
        "work_item_id": ToJson::to_json(new_id),
      })
      item["work_item_id"] = ToJson::to_json(new_id)
      item["declaration_id"] = ToJson::to_json(
        "composition:" + identity + ":" + new_id,
      )
      item["depends_on"] = wire_strings(item, "depends_on", required=false).map(id => {
            source_alias + "." + id
          },
        )
        |> ToJson::to_json
      items.push(value)
      by_id[new_id] = value
      owners[new_id] = source_alias
    }
    provenance.push({
      "alias": ToJson::to_json(source_alias),
      "source_graph_id": ToJson::to_json(source_id),
      "source_book_id": original["book_id"],
      "source_declaration_revision": original["declaration_revision"],
      "source_graph_digest": ToJson::to_json(plan_digest(source["graph"])),
      "items": ToJson::to_json(mappings),
    })
  }
  let added_links : Array[Json] = []
  let seen_links : Array[String] = []
  for link_value in links {
    let link = wire_object(link_value, "composition link")
    let prerequisite = wire_string(link, "prerequisite")
    let dependent = wire_string(link, "dependent")
    guard by_id.contains(prerequisite) && by_id.contains(dependent) else {
      fail("composition link endpoints must name composed work items")
    }
    guard owners[prerequisite] != owners[dependent] else {
      fail("composition links must connect different sources")
    }
    let key = prerequisite + ">" + dependent
    guard !seen_links.contains(key) else { fail("duplicate composition link") }
    seen_links.push(key)
    let item = wire_object(by_id[dependent], "dependent item")
    let dependencies = wire_strings(item, "depends_on", required=false)
    dependencies.push(prerequisite)
    item["depends_on"] = ToJson::to_json(dependencies)
    added_links.push({
      "prerequisite": ToJson::to_json(prerequisite),
      "dependent": ToJson::to_json(dependent),
    })
  }
  let graph : Json = {
    "contract_id": ToJson::to_json(protocol_id()),
    "graph_id": ToJson::to_json(graph_id),
    "book_id": ToJson::to_json(book_id),
    "declaration_revision": "composition-v1",
    "source_digest": ToJson::to_json(identity),
    "recorded_at": ToJson::to_json(recorded_at),
    "items": ToJson::to_json(items),
  }
  ignore(start_declared_plan_v1(graph, graph_id, "existing-graph", recorded_at))
  {
    "contract_id": "moonflow.graph-composition-result.v1",
    "composition_digest": ToJson::to_json(identity),
    "sources": ToJson::to_json(provenance),
    "links": ToJson::to_json(added_links),
    "graph": graph,
    "dispatched": false,
  }
}
