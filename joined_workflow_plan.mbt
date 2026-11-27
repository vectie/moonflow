///|
/// A left-preserving keyed dataset join and the ordinary editable workflow it
/// prepares. All data is detached; this function performs no effects.
#derive(Debug, Eq, ToJson)
pub(all) struct JoinedWorkflowPlanImportV1 {
  contract_id : String
  primary_digest : String
  lookup_digest : String
  join_digest : String
  joined_records : Array[Json]
  unmatched_primary_rows : Array[Int32]
  unused_lookup_rows : Array[Int32]
  workflow : WorkflowPayloadPlanImportV1
}

///|
fn joined_workflow_key(
  value : Json,
  pointer : String,
  label : String,
) -> String raise {
  let selected = records_plan_select(value, pointer, label)
  match selected {
    String(_) | Number(_) | True | False => selected.stringify()
    _ => fail("\{label} join key must be a string, number or boolean")
  }
}

///|
/// Enrich each primary record with one reference or an explicitly selected group before
/// generating a complete per-record workflow. Keys are typed scalar identities;
/// numbers use exact source spelling, never floating rounding or string coercion.
/// Missing cardinality defaults to one. Many keeps lookup order in an array.
/// Unmatched primary rows either reject the batch or retain null (one) or an
/// explicitly requested empty array (many), according to the join spec.
pub fn declared_plan_from_joined_workflow_v1(
  source_graph : Json,
  workflow_value : Json,
  join_value : Json,
  primary_json : String,
  lookup_json : String,
  draft_id : String,
  recorded_at : String,
) -> JoinedWorkflowPlanImportV1 raise {
  guard primary_json.length() <= 1048576 && lookup_json.length() <= 1048576 else {
    fail("each join dataset must be at most 1,048,576 characters")
  }
  let fields = wire_object(join_value, "workflow join specification")
  let known = [
    "contract_id", "primary_records_pointer", "lookup_records_pointer", "primary_key_pointer",
    "lookup_key_pointer", "unmatched", "cardinality",
  ]
  for key, _ in fields {
    guard known.contains(key) else {
      fail("unknown workflow join field: \{key}")
    }
  }
  guard wire_string(fields, "contract_id") == "moonflow.workflow-record-join.v1" else {
    fail("unsupported workflow join contract")
  }
  let unmatched = wire_string(fields, "unmatched")
  let cardinality = match fields.get("cardinality") {
    None => "one"
    Some(String(value)) => value
    _ => fail("cardinality must be one or many")
  }
  guard cardinality == "one" || cardinality == "many" else {
    fail("cardinality must be one or many")
  }
  guard unmatched == "error" ||
    (cardinality == "one" && unmatched == "null") ||
    (cardinality == "many" && unmatched == "empty") else {
    fail("unmatched must be error or null for one, error or empty for many")
  }
  let primary_pointer = payload_pointer_field(fields, "primary_records_pointer")
  let lookup_pointer = payload_pointer_field(fields, "lookup_records_pointer")
  let primary_key = payload_pointer_field(fields, "primary_key_pointer")
  let lookup_key = payload_pointer_field(fields, "lookup_key_pointer")
  ignore(records_plan_pointer_tokens(primary_key))
  ignore(records_plan_pointer_tokens(lookup_key))
  // Share the established raw JSON reader: ordinary floating parsing can merge
  // distinct decimal keys before the join gets a chance to compare them.
  let primary_value = mermaid_parse_json(primary_json)
  let lookup_value = mermaid_parse_json(lookup_json)
  guard records_plan_select(primary_value, primary_pointer, "primary dataset")
    is Array(primary) &&
    !primary.is_empty() &&
    primary.length() <= 256 else {
    fail("primary dataset must select 1..256 records")
  }
  guard records_plan_select(lookup_value, lookup_pointer, "lookup dataset")
    is Array(lookup) &&
    lookup.length() <= 4096 else {
    fail("lookup dataset must select at most 4096 records")
  }
  let workflow_fields = wire_object(
    workflow_value, "workflow payload specification",
  )
  guard payload_pointer_field(workflow_fields, "records_pointer") == "" else {
    fail("joined workflow records_pointer must select the joined root array")
  }
  let index : Map[String, Array[Int32]] = Map([])
  for row, record in lookup {
    guard record is Object(_) else {
      fail("lookup row \{row + 1} must be an object")
    }
    let key = joined_workflow_key(record, lookup_key, "lookup row \{row + 1}")
    match index.get(key) {
      Some(rows) => {
        guard cardinality == "many" else {
          fail(
            "lookup row \{row + 1} duplicates an earlier join key; select one reference row explicitly",
          )
        }
        rows.push(row)
      }
      None => index[key] = [row]
    }
  }
  let records : Array[Json] = []
  let unmatched_rows : Array[Int32] = []
  let used : Map[Int32, Bool] = Map([])
  for row, record in primary {
    guard record is Object(_) else {
      fail("primary row \{row + 1} must be an object")
    }
    let key = joined_workflow_key(record, primary_key, "primary row \{row + 1}")
    let selected = match index.get(key) {
      Some(positions) => {
        let matches : Array[Json] = []
        for position in positions {
          used[position] = true
          matches.push(lookup[position])
        }
        if cardinality == "many" {
          ToJson::to_json(matches)
        } else {
          matches[0]
        }
      }
      None => {
        guard unmatched != "error" else {
          fail("primary row \{row + 1} has no matching lookup record")
        }
        unmatched_rows.push(row + 1)
        if cardinality == "many" {
          ToJson::to_json(([] : Array[Json]))
        } else {
          Json::null()
        }
      }
    }
    records.push({ "primary": record, "lookup": selected })
  }
  let unused : Array[Int32] = []
  for row in 0..<lookup.length() {
    if !used.contains(row) {
      unused.push(row + 1)
    }
  }
  let workflow = declared_plan_from_workflow_payloads_v1(
    source_graph,
    workflow_value,
    ToJson::to_json(records).stringify(),
    draft_id,
    recorded_at,
  )
  {
    contract_id: "moonflow.joined-workflow-plan-import.v1",
    primary_digest: "sha256:" +
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(primary_json))),
    lookup_digest: "sha256:" +
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(lookup_json))),
    join_digest: plan_digest(join_value),
    joined_records: records,
    unmatched_primary_rows: unmatched_rows,
    unused_lookup_rows: unused,
    workflow,
  }
}
