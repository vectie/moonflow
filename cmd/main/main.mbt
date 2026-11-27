///|
fn safe_id(id : String, label : String) -> String raise {
  if id.trim().is_empty() ||
    id.contains("/") ||
    id.contains("\\") ||
    id.contains("..") {
    fail("\{label} must be a safe identifier")
  }
  id
}

///|
fn run_dir(workspace : String, run_id : String) -> String raise {
  let safe_run_id = safe_id(run_id, "run_id")
  let root = @moonflow.normalize_workspace_path(workspace)
  let path = "\{root}/.moonsuite/products/moonflow/runs/\{safe_run_id}"
  if !@moonflow.path_is_within_workspace(root, path) {
    fail("MoonFlow run directory escapes workspace")
  }
  path
}

///|
async fn read_json(path : String) -> Json {
  let text = @fs.read_file(path).text()
  @json.parse(text)
}

///|
async fn write_json(path : String, value : Json) -> Unit {
  @fs.write_file(
    path,
    @utf8.encode(value.stringify(indent=2) + "\n"),
    create_mode=CreateOrTruncate,
    permission=0o644,
  )
}

///|
fn collaboration_snapshot_path(
  workspace : String,
  workspace_id : String,
) -> String raise {
  let safe_workspace_id = safe_id(workspace_id, "workspace_id")
  let root = @moonflow.normalize_workspace_path(workspace)
  let path = root +
    "/.moonsuite/products/moonflow/collaboration/" +
    safe_workspace_id +
    ".json"
  if !@moonflow.path_is_within_workspace(root, path) {
    fail("MoonFlow collaboration snapshot escapes workspace")
  }
  path
}

///|
fn collaboration_snapshot_directory(workspace : String) -> String {
  @moonflow.normalize_workspace_path(workspace) +
  "/.moonsuite/products/moonflow/collaboration"
}

///|
async fn inspect_collaboration_command(
  workspace : String,
  workspace_id : String,
) -> Unit {
  let path = collaboration_snapshot_path(workspace, workspace_id)
  if !@fs.exists(path) {
    fail("MoonFlow collaboration snapshot does not exist: \{workspace_id}")
  }
  let projection = @collaboration.decode_collaboration_snapshot_v1(
    read_json(path),
  )
  println(
    @collaboration.encode_collaboration_snapshot_v1(projection).stringify(
      indent=2,
    ),
  )
}

///|
async fn apply_collaboration_command(
  workspace : String,
  workspace_id : String,
  mutation_path : String,
) -> Unit {
  let safe_workspace_id = safe_id(workspace_id, "workspace_id")
  let directory = collaboration_snapshot_directory(workspace)
  let writer_lock = @flow_host.acquire_named_writer_lock_v1(
    directory, safe_workspace_id,
  )
  defer @flow_host.release_named_writer_lock_v1(writer_lock)
  let snapshot_path = collaboration_snapshot_path(workspace, safe_workspace_id)
  let current = if @fs.exists(snapshot_path) {
    Some(
      @collaboration.decode_collaboration_snapshot_v1(read_json(snapshot_path)),
    )
  } else {
    None
  }
  let result = @collaboration.apply_collaboration_operator_mutation_v1(
    current,
    read_json(mutation_path),
  )
  match result {
    OperatorApplied(projection, receipt) => {
      if projection.workspace().workspace_id() != safe_workspace_id {
        fail("collaboration mutation produced a different workspace")
      }
      let snapshot = @collaboration.encode_collaboration_snapshot_v1(projection)
      @flow_host.atomic_replace_named_json_v1(
        directory,
        safe_workspace_id + ".json",
        snapshot.stringify(indent=2),
      )
      println(
        (
          {
            "status": "applied",
            "receipt": @collaboration.encode_collaboration_operator_receipt_v1(
              receipt,
            ),
            "snapshot": snapshot,
          } : Json).stringify(indent=2),
      )
    }
    OperatorIdempotent(projection, receipt) =>
      println(
        (
          {
            "status": "idempotent",
            "receipt": @collaboration.encode_collaboration_operator_receipt_v1(
              receipt,
            ),
            "snapshot": @collaboration.encode_collaboration_snapshot_v1(
              projection,
            ),
          } : Json).stringify(indent=2),
      )
    OperatorConflict(receipt) => {
      println(
        @collaboration.encode_collaboration_conflict_v1(receipt).stringify(
          indent=2,
        ),
      )
      fail("collaboration expected-head conflict")
    }
    OperatorDenied(reason) => fail("collaboration mutation denied: \{reason}")
  }
}

///|
fn handover_snapshot_path(
  workspace : String,
  handover_id : String,
) -> String raise {
  let safe_handover_id = safe_id(handover_id, "handover_id")
  let root = @moonflow.normalize_workspace_path(workspace)
  let path = root +
    "/.moonsuite/products/moonflow/handovers/" +
    safe_handover_id +
    ".json"
  if !@moonflow.path_is_within_workspace(root, path) {
    fail("MoonFlow handover snapshot escapes workspace")
  }
  path
}

///|
fn handover_snapshot_directory(workspace : String) -> String {
  @moonflow.normalize_workspace_path(workspace) +
  "/.moonsuite/products/moonflow/handovers"
}

///|
async fn inspect_handover_command(
  workspace : String,
  handover_id : String,
) -> Unit {
  let path = handover_snapshot_path(workspace, handover_id)
  if !@fs.exists(path) {
    fail("MoonFlow handover snapshot does not exist: \{handover_id}")
  }
  let projection = @collaboration.decode_handover_snapshot_v1(read_json(path))
  println(
    @collaboration.encode_handover_snapshot_v1(projection).stringify(indent=2),
  )
}

///|
async fn list_handovers_command(workspace : String) -> Unit {
  let directory = handover_snapshot_directory(workspace)
  let entries : Array[Json] = []
  if @fs.exists(directory) {
    for name in @fs.readdir(directory) {
      if !name.has_suffix(".json") {
        continue
      }
      let handover_id = name[0:name.length() - 5].to_owned()
      if handover_id.trim().is_empty() ||
        handover_id.contains("/") ||
        handover_id.contains("\\") ||
        handover_id.contains("..") {
        continue
      }
      let entry : Json = try {
        let projection = @collaboration.decode_handover_snapshot_v1(
          read_json(directory + "/" + name),
        )
        {
          "handover_id": handover_id,
          "state": projection.state().id(),
          "head_digest": projection.head_digest().text(),
          "envelope_digest": projection.envelope().envelope_digest().text(),
          "valid": true,
        }
      } catch {
        _ =>
          { "handover_id": handover_id, "state": "quarantined", "valid": false }
      }
      entries.push(entry)
    }
  }
  entries.sort_by(fn(left, right) {
    left.stringify().compare(right.stringify())
  })
  println(
    (
      { "contract_id": "moonflow.handover-catalog.v1", "handovers": entries } :
      Json).stringify(indent=2),
  )
}

///|
async fn apply_handover_command(
  workspace : String,
  handover_id : String,
  mutation_path : String,
) -> Unit {
  let safe_handover_id = safe_id(handover_id, "handover_id")
  let directory = handover_snapshot_directory(workspace)
  let writer_lock = @flow_host.acquire_named_writer_lock_v1(
    directory, safe_handover_id,
  )
  defer @flow_host.release_named_writer_lock_v1(writer_lock)
  let snapshot_path = handover_snapshot_path(workspace, safe_handover_id)
  let current = if @fs.exists(snapshot_path) {
    Some(@collaboration.decode_handover_snapshot_v1(read_json(snapshot_path)))
  } else {
    None
  }
  match
    @collaboration.apply_handover_operator_mutation_v1(
      current,
      read_json(mutation_path),
    ) {
    HandoverOperatorApplied(projection, receipt) => {
      let snapshot = @collaboration.encode_handover_snapshot_v1(projection)
      @flow_host.atomic_replace_named_json_v1(
        directory,
        safe_handover_id + ".json",
        snapshot.stringify(indent=2),
      )
      println(
        (
          {
            "status": "applied",
            "receipt": @collaboration.encode_handover_operator_receipt_v1(
              receipt,
            ),
            "snapshot": snapshot,
          } : Json).stringify(indent=2),
      )
    }
    HandoverOperatorIdempotent(projection, receipt) =>
      println(
        (
          {
            "status": "idempotent",
            "receipt": @collaboration.encode_handover_operator_receipt_v1(
              receipt,
            ),
            "snapshot": @collaboration.encode_handover_snapshot_v1(projection),
          } : Json).stringify(indent=2),
      )
    HandoverOperatorConflict(receipt) => {
      println(
        @collaboration.encode_handover_conflict_v1(receipt).stringify(indent=2),
      )
      fail("handover expected-head conflict")
    }
    HandoverOperatorDenied(reason) =>
      fail("handover mutation denied: \{reason}")
  }
}

///|
async fn persist_run(
  workspace : String,
  run_id : String,
  events : Array[@moonflow.RuntimeEvent],
) -> @moonflow.RunProjection {
  let directory = run_dir(workspace, run_id)
  if !@fs.exists(directory) {
    @fs.mkdir(directory, permission=0o755, recursive=true)
  }
  let projection = @moonflow.replay(run_id, events)
  write_json("\{directory}/events.json", @moonflow.event_array_json(events))
  write_json(
    "\{directory}/projection.json",
    @moonflow.projection_json(projection),
  )
  publish_operator_handoffs(workspace, directory, projection)
  projection
}

///|
async fn load_events(
  workspace : String,
  run_id : String,
) -> Array[@moonflow.RuntimeEvent] {
  let path = "\{run_dir(workspace, run_id)}/events.json"
  @moonflow.decode_event_array(read_json(path))
}

///|
async fn validate_artifact_ref(
  workspace : String,
  artifact_ref : String,
) -> Unit {
  if !@moonflow.artifact_ref_is_workspace_relative(artifact_ref) {
    fail("MoonFlow artifact must be a workspace-relative path")
  }
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let artifact_path = root + "/" + artifact_ref
  if !@fs.exists(artifact_path) {
    fail("MoonFlow artifact does not exist: \{artifact_ref}")
  }
  let canonical_artifact = @fs.realpath(artifact_path)
  if !@moonflow.path_is_within_workspace(root, canonical_artifact) {
    fail("MoonFlow artifact resolves outside workspace: \{artifact_ref}")
  }
}

///|
fn hex_digit(value : Int32) -> Char {
  if value < 10 {
    ('0'.to_int() + value).unsafe_to_char()
  } else {
    ('a'.to_int() + value - 10).unsafe_to_char()
  }
}

///|
fn sha256_hex(bytes : Bytes) -> String {
  let digest = @crypto.sha256(bytes)
  let builder = StringBuilder()
  for byte in digest {
    let value = byte.to_int()
    builder.write_char(hex_digit(value / 16))
    builder.write_char(hex_digit(value % 16))
  }
  builder.to_string()
}

///|
async fn ensure_directory(path : String) -> Unit {
  if !@fs.exists(path) {
    @fs.mkdir(path, permission=0o755, recursive=true)
  }
}

///|
async fn revise_run_command(
  workspace : String,
  parent_run_id : String,
  child_graph_ref : String,
  proposal_ref : String,
  migration_id : String,
  recorded_at : String,
) -> Unit {
  validate_artifact_ref(workspace, child_graph_ref)
  validate_artifact_ref(workspace, proposal_ref)
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let parent = @moonflow.replay(
    parent_run_id,
    load_events(workspace, parent_run_id),
  )
  let result = @moonflow.revise_run(
    parent,
    read_json(root + "/" + child_graph_ref),
    migration_id,
    proposal_ref,
    recorded_at,
  )
  let child_directory = run_dir(workspace, result.receipt.child_run_id)
  let event_path = child_directory + "/events.json"
  let migration_path = child_directory + "/migration.json"
  let mut events_to_persist = result.events
  if @fs.exists(event_path) {
    let existing_events = @moonflow.decode_event_array(read_json(event_path))
    if result.events.any(expected => {
        !existing_events.any(persisted => persisted == expected)
      }) {
      fail("child run identity already exists with different migrated events")
    }
    events_to_persist = existing_events
  }
  if @fs.exists(migration_path) {
    if read_json(migration_path).stringify() !=
      ToJson::to_json(result.receipt).stringify() {
      fail("migration identity already exists with different content")
    }
  }
  let projection = persist_run(
    workspace,
    result.receipt.child_run_id,
    events_to_persist,
  )
  if !@fs.exists(migration_path) {
    write_json(migration_path, ToJson::to_json(result.receipt))
  }
  println(
    Json::object({
      "projection": @moonflow.projection_json(projection),
      "migration": ToJson::to_json(result.receipt),
    }).stringify(indent=2),
  )
}

///|
async fn select_adapter_command(
  workspace : String,
  capabilities_ref : String,
  requirement_ref : String,
) -> Unit {
  validate_artifact_ref(workspace, capabilities_ref)
  validate_artifact_ref(workspace, requirement_ref)
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let decision = @moonflow.select_adapter(
    @moonflow.decode_adapter_capabilities(
      read_json(root + "/" + capabilities_ref),
    ),
    @moonflow.decode_director_requirement(
      read_json(root + "/" + requirement_ref),
    ),
  )
  println(ToJson::to_json(decision).stringify(indent=2))
}

///|
async fn declared_input_digest(
  workspace : String,
  artifacts : Array[String],
) -> String {
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let identities : Array[String] = []
  for artifact_ref in artifacts {
    validate_artifact_ref(root, artifact_ref)
    let bytes = @fs.read_file(root + "/" + artifact_ref).binary()
    identities.push("\{artifact_ref}|sha256:\{sha256_hex(bytes)}")
  }
  "sha256:" + sha256_hex(@utf8.encode(identities.join("\n")))
}

///|
async fn prepare_next(
  workspace : String,
  run_id : String,
  capabilities_ref : String,
  recorded_at : String,
) -> Unit {
  validate_artifact_ref(workspace, capabilities_ref)
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let capabilities = @moonflow.decode_adapter_capabilities_at_v1(
    read_json(root + "/" + capabilities_ref),
    recorded_at,
  )
  let events = load_events(workspace, run_id)
  let mut projection = @moonflow.replay(run_id, events)
  let dispatch_ref = ".moonsuite/products/moonflow/runs/" + run_id + "/dispatch"
  let dispatch_dir = root + "/" + dispatch_ref
  ensure_directory(dispatch_dir)
  let prepared : Array[Json] = []
  for item_id in projection.runnable_item_ids() {
    guard projection.find_item(item_id) is Some(item) else { continue }
    let requirement = @moonflow.director_requirement_for_item(item)
    let decision = @moonflow.select_adapter(capabilities, requirement)
    let decision_path = dispatch_dir +
      "/" +
      requirement.requirement_id +
      ".decision.json"
    write_json(decision_path, ToJson::to_json(decision))
    if !decision.accepted {
      prepared.push({
        "work_item_id": item.work_item_id,
        "prepared": false,
        "decision": ToJson::to_json(decision),
      })
      continue
    }
    let input_digest = declared_input_digest(
      root,
      @moonflow.director_input_artifacts(projection, item),
    )
    let request = @moonflow.director_request_for_item(
      projection, item, input_digest, recorded_at,
    )
    let request_path = dispatch_dir + "/" + request.request_id + ".request.json"
    let request_ref = dispatch_ref + "/" + request.request_id + ".request.json"
    write_json(request_path, ToJson::to_json(request))
    let event = @moonflow.adapter_submission_event(projection, request)
    events.push(event)
    projection = @moonflow.replay(run_id, events)
    prepared.push({
      "work_item_id": item.work_item_id,
      "prepared": true,
      "selected_adapter_id": decision.selected_adapter_id,
      "request_artifact": request_ref,
      "input_digest": input_digest,
    })
  }
  projection = persist_run(workspace, run_id, events)
  println(
    (
      {
        "contract_id": "moonflow.dispatch-preparation.v1",
        "run_id": run_id,
        "prepared": Json::array(prepared),
        "projection": @moonflow.projection_json(projection),
      } : Json).stringify(indent=2),
  )
}

///|
async fn complete_artifacts(
  workspace : String,
  run_id : String,
  work_item_id : String,
  recorded_at : String,
  output_artifacts : Array[String],
) -> Unit {
  if output_artifacts.is_empty() {
    fail("complete-artifacts requires at least one output artifact")
  }
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  guard projection.find_item(work_item_id) is Some(item) else {
    fail("MoonFlow work item does not exist: \{work_item_id}")
  }
  let output_digest = declared_input_digest(workspace, output_artifacts)
  if item.status.id() != "active" || item.request_id.trim().is_empty() {
    if item.attempt_status == "succeeded" &&
      item.output_digest == output_digest &&
      output_artifacts.all(artifact => item.artifacts.contains(artifact)) &&
      !item.result_id.trim().is_empty() {
      let result_ref = ".moonsuite/products/moonflow/runs/" +
        run_id +
        "/dispatch/" +
        item.result_id +
        ".result.json"
      let result = read_json(
        @fs.realpath(@moonflow.normalize_workspace_path(workspace)) +
        "/" +
        result_ref,
      )
      println(
        (
          {
            "contract_id": "moonflow.artifact-completion.v1",
            "idempotent_replay": true,
            "result_artifact": result_ref,
            "result": result,
            "projection": @moonflow.projection_json(projection),
          } : Json).stringify(indent=2),
      )
      return
    }
    fail("MoonFlow work item has no active governed attempt")
  }
  let result = @moonflow.director_success_result_for_item(
    item, output_digest, output_artifacts, recorded_at,
  )
  let result_ref = ".moonsuite/products/moonflow/runs/" +
    run_id +
    "/dispatch/" +
    result.result_id +
    ".result.json"
  write_json(
    @fs.realpath(@moonflow.normalize_workspace_path(workspace)) +
    "/" +
    result_ref,
    ToJson::to_json(result),
  )
  events.push(@moonflow.adapter_reconciliation_event(projection, result))
  let updated = persist_run(workspace, run_id, events)
  println(
    (
      {
        "contract_id": "moonflow.artifact-completion.v1",
        "result_artifact": result_ref,
        "result": ToJson::to_json(result),
        "projection": @moonflow.projection_json(updated),
      } : Json).stringify(indent=2),
  )
}

///|
async fn bundle_evidence(
  workspace : String,
  spec_ref : String,
  recorded_at : String,
) -> Unit {
  validate_artifact_ref(workspace, spec_ref)
  let root = @fs.realpath(@moonflow.normalize_workspace_path(workspace))
  let spec = @moonflow.decode_evidence_bundle_spec(
    read_json(root + "/" + spec_ref),
  )
  ignore(safe_id(spec.bundle_id, "bundle_id"))
  let evidence_root = root + "/.moonsuite/products/moonflow/evidence"
  let objects_dir = evidence_root + "/objects"
  let bundle_dir = evidence_root + "/bundles/" + spec.bundle_id
  ensure_directory(objects_dir)
  ensure_directory(bundle_dir)
  let entries : Array[@moonflow.EvidenceBundleEntry] = []
  for source in spec.sources {
    validate_artifact_ref(root, source.artifact_ref)
    let source_path = @fs.realpath(root + "/" + source.artifact_ref)
    let data = @fs.read_file(source_path)
    let bytes = data.binary()
    let digest_hex = sha256_hex(bytes)
    let object_ref = ".moonsuite/products/moonflow/evidence/objects/" +
      digest_hex
    entries.push({
      artifact_ref: source.artifact_ref,
      object_ref,
      producer_product_id: source.producer_product_id,
      contract_id: source.contract_id,
      claim_class: source.claim_class,
      result_id: source.result_id,
      sha256: "sha256:" + digest_hex,
      size_bytes: bytes.length(),
    })
  }
  let digest_seed = entries
    .map(entry => {
      "\{entry.artifact_ref}|\{entry.sha256}|\{entry.producer_product_id}|\{entry.contract_id}|\{entry.claim_class}|\{entry.result_id}"
    })
    .join("\n")
  let content_digest = "sha256:" + sha256_hex(@utf8.encode(digest_seed))
  let manifest = @moonflow.evidence_bundle_manifest(
    spec, entries, content_digest, recorded_at,
  )
  let manifest_path = bundle_dir + "/bundle.json"
  if @fs.exists(manifest_path) {
    if read_json(manifest_path).stringify() !=
      ToJson::to_json(manifest).stringify() {
      fail("evidence bundle identity already exists with different content")
    }
  }
  for entry in entries {
    let source_data = @fs.read_file(root + "/" + entry.artifact_ref)
    if "sha256:" + sha256_hex(source_data.binary()) != entry.sha256 {
      fail("evidence source changed while constructing its bundle")
    }
    let object_path = root + "/" + entry.object_ref
    if @fs.exists(object_path) {
      if "sha256:" + sha256_hex(@fs.read_file(object_path).binary()) !=
        entry.sha256 {
        fail("content-addressed evidence object failed digest verification")
      }
    } else {
      @fs.write_file(
        object_path,
        source_data,
        create_mode=OpenOrCreate,
        permission=0o444,
      )
    }
    if !@moonflow.path_is_within_workspace(root, @fs.realpath(object_path)) {
      fail("evidence object escaped workspace after mutation")
    }
  }
  if !@fs.exists(manifest_path) {
    write_json(manifest_path, ToJson::to_json(manifest))
  }
  if !@moonflow.path_is_within_workspace(root, @fs.realpath(manifest_path)) {
    fail("evidence manifest escaped workspace after mutation")
  }
  println(ToJson::to_json(manifest).stringify(indent=2))
}

///|
fn transition_kind(action : String) -> @moonflow.EventKind raise {
  match action {
    "ready" => ItemReady
    "start" => ItemStarted
    "waiting" => ItemWaiting
    "block" => ItemBlocked
    "review" => ItemReviewRequested
    "fail" => ItemFailed
    "cancel" => ItemCancelled
    "supersede" => ItemSuperseded
    "artifact" => ArtifactAttached
    "approve" => ApprovalGranted
    _ => fail("unsupported transition: \{action}")
  }
}

///|
async fn import_graph(workspace : String, graph_path : String) -> Unit {
  let graph = read_json(graph_path)
  let events = @moonflow.events_from_work_graph(graph)
  let run_id = events[0].run_id
  let projection = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(projection).stringify(indent=2))
}

///|
async fn show_status(workspace : String, run_id : String) -> Unit {
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  println(@moonflow.projection_json(projection).stringify(indent=2))
}

///|
async fn show_owner_summary(
  workspace : String,
  run_id : String,
  text : Bool,
) -> Unit {
  let summary = @moonflow.owner_summary_v1(
    @moonflow.replay(run_id, load_events(workspace, run_id)),
  )
  println(
    if text {
      @moonflow.owner_summary_text_v1(summary)
    } else {
      ToJson::to_json(summary).stringify(indent=2)
    },
  )
}

///|
async fn append_transition(
  workspace : String,
  run_id : String,
  work_item_id : String,
  action : String,
  detail : String,
  recorded_at : String,
) -> Unit {
  ignore(safe_id(work_item_id, "work_item_id"))
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  guard projection.find_item(work_item_id) is Some(item) else {
    fail("MoonFlow work item does not exist: \{work_item_id}")
  }
  let kind = transition_kind(action)
  let mut artifact_id = ""
  let mut authority_id = ""
  if kind == ArtifactAttached {
    validate_artifact_ref(workspace, detail)
    artifact_id = detail
  } else if kind == ApprovalGranted {
    authority_id = detail
  }
  events.push({
    sequence: projection.last_sequence + 1,
    event_id: "event-\{run_id}-\{action}-\{work_item_id}-\{projection.last_sequence + 1}",
    run_id,
    work_item_id,
    kind,
    product_id: item.product_id,
    declaration_id: item.declaration_id,
    book_id: projection.book_id,
    declaration_revision: projection.declaration_revision,
    source_digest: projection.source_digest,
    requested_authority: item.requested_authority,
    acceptance_criteria: item.acceptance_criteria.copy(),
    operation: item.operation,
    input_contracts: item.input_contracts.copy(),
    output_contracts: item.output_contracts.copy(),
    required_claim: item.required_claim,
    input_artifacts: item.input_artifacts.copy(),
    timeout_ms: item.timeout_ms,
    request_id: "",
    result_id: "",
    attempt_id: "",
    idempotency_key: "",
    external_job_id: "",
    attempt_status: "",
    input_digest: "",
    output_digest: "",
    output_artifacts: [],
    error_kind: "",
    compensable: false,
    depends_on: [],
    detail,
    artifact_id,
    authority_id,
    recorded_at,
  })
  let updated = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(updated).stringify(indent=2))
}

///|
async fn write_run_control(
  workspace : String,
  run_id : String,
  action : String,
  recorded_at : String,
  detail : String,
) -> Unit {
  ignore(safe_id(run_id, "run_id"))
  let directory = run_dir(workspace, run_id)
  if !@fs.exists(directory + "/events.json") {
    fail("MoonFlow control requires an imported run")
  }
  let projection = @moonflow.replay(run_id, load_events(workspace, run_id))
  if ["accepted", "blocked", "failed"].contains(projection.outcome) {
    fail("MoonFlow cannot control a terminal run")
  }
  let control_path = directory + "/control.json"
  let existing = if @fs.exists(control_path) {
    read_json(control_path)
  } else {
    (
      {
        "contract_id": "moonflow.run-control.v1",
        "run_id": run_id,
        "state": "running",
        "authority_ceiling": "",
        "reason": "",
        "recorded_at": recorded_at,
      } : Json)
  }
  let fields = match existing {
    Object(values) => values
    _ => fail("MoonFlow run control is not an object")
  }
  let mut state = match fields.get("state") {
    Some(String(value)) => value
    _ => "running"
  }
  let mut ceiling = match fields.get("authority_ceiling") {
    Some(String(value)) => value
    _ => ""
  }
  match action {
    "pause" => state = "paused"
    "resume" => {
      if state == "cancelled" {
        fail("MoonFlow cannot resume a cancelled run")
      }
      state = "running"
    }
    "cancel" => state = "cancelled"
    "narrow-authority" => {
      let proposed = @pipeline.authority_class_from_id(detail)
      if !ceiling.is_empty() {
        let current = @pipeline.authority_class_from_id(ceiling)
        if !current.allows(proposed) {
          fail("MoonFlow control may narrow but never widen authority")
        }
      }
      ceiling = proposed.id()
    }
    _ => fail("unsupported MoonFlow control action: \{action}")
  }
  write_json(control_path, {
    "contract_id": "moonflow.run-control.v1",
    "run_id": run_id,
    "state": state,
    "authority_ceiling": ceiling,
    "reason": if action == "narrow-authority" {
      ""
    } else {
      detail
    },
    "recorded_at": recorded_at,
  })
  println(read_json(control_path).stringify(indent=2))
}

///|
async fn advance(
  workspace : String,
  run_id : String,
  recorded_at : String,
) -> Unit {
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  for ready in @moonflow.ready_events(projection, recorded_at) {
    events.push(ready)
  }
  let updated = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(updated).stringify(indent=2))
}

///|
async fn submit_attempt(
  workspace : String,
  run_id : String,
  request_path : String,
) -> Unit {
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  let request = @moonflow.decode_adapter_request(read_json(request_path))
  let event = @moonflow.adapter_submission_event(projection, request)
  if projection.applied_event_ids.contains(event.event_id) {
    println(@moonflow.projection_json(projection).stringify(indent=2))
    return
  }
  events.push(event)
  let updated = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(updated).stringify(indent=2))
}

///|
async fn reconcile_attempt(
  workspace : String,
  run_id : String,
  result_path : String,
) -> Unit {
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  let result = @moonflow.decode_adapter_result(read_json(result_path))
  let event = @moonflow.adapter_reconciliation_event(projection, result)
  if projection.applied_event_ids.contains(event.event_id) {
    println(@moonflow.projection_json(projection).stringify(indent=2))
    return
  }
  events.push(event)
  let updated = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(updated).stringify(indent=2))
}

///|
async fn review_outcome(
  workspace : String,
  run_id : String,
  receipt_artifact : String,
) -> Unit {
  validate_artifact_ref(workspace, receipt_artifact)
  let events = load_events(workspace, run_id)
  let projection = @moonflow.replay(run_id, events)
  let root = @moonflow.normalize_workspace_path(workspace)
  let receipt = @moonflow.decode_acceptance_review_receipt(
    read_json("\{root}/\{receipt_artifact}"),
  )
  if receipt.receipt_artifact != receipt_artifact {
    fail(
      "acceptance receipt artifact identity does not match its workspace path",
    )
  }
  let event = @moonflow.acceptance_review_event(projection, receipt)
  if projection.applied_event_ids.contains(event.event_id) {
    println(@moonflow.projection_json(projection).stringify(indent=2))
    return
  }
  events.push(event)
  let updated = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(updated).stringify(indent=2))
}

///|
async fn validate_capability(capability_path : String) -> Unit {
  let capability = @moonflow.validate_adapter_capability(
    read_json(capability_path),
  )
  println(ToJson::to_json(capability).stringify(indent=2))
}

///|
async fn compile_capability_catalog(bundle_path : String) -> Unit {
  let catalog = @moonflow.compile_capability_catalog_json_v1(
    read_json(bundle_path),
  )
  println(catalog.stringify(indent=2))
}

///|
async fn validate_work_graph_capabilities(
  graph_path : String,
  catalog_path : String,
  evaluated_at : String,
) -> Unit {
  let catalog = @moonflow.decode_capability_catalog_v1(read_json(catalog_path))
  let report = @moonflow.compile_work_graph_capabilities_at_v1(
    read_json(graph_path),
    catalog,
    evaluated_at,
  )
  println(ToJson::to_json(report).stringify(indent=2))
}

///|
async fn import_conformant_graph(
  workspace : String,
  graph_path : String,
  catalog_path : String,
  evaluated_at : String,
) -> Unit {
  let graph = read_json(graph_path)
  let catalog = @moonflow.decode_capability_catalog_v1(read_json(catalog_path))
  let events = @moonflow.conformant_events_from_work_graph_at_v1(
    graph, catalog, evaluated_at,
  )
  let run_id = events[0].run_id
  persist_operator_capability_catalog(workspace, run_id, catalog)
  let projection = persist_run(workspace, run_id, events)
  println(@moonflow.projection_json(projection).stringify(indent=2))
}

///|
fn capability_projection_dir(workspace : String) -> String {
  let root = @moonflow.normalize_workspace_path(workspace)
  "\{root}/.moonsuite/products/moonflow/capabilities"
}

///|
fn capability_projection_path(
  workspace : String,
  scope_id : String,
) -> String raise {
  let safe_scope_id = safe_id(scope_id, "scope_id")
  let root = @moonflow.normalize_workspace_path(workspace)
  let path = "\{capability_projection_dir(workspace)}/\{safe_scope_id}.json"
  guard @moonflow.path_is_within_workspace(root, path) else {
    fail("MoonFlow capability projection escapes workspace")
  }
  path
}

///|
async fn activate_capability(
  workspace : String,
  request_path : String,
  activation_id : String,
  activated_at : String,
) -> Unit {
  let request = @moonflow.decode_capability_activation_request_v1(
    read_json(request_path),
  )
  let projection = @moonflow.activate_capability_v1(
    request,
    activation_id~,
    activated_at=@json.from_json(ToJson::to_json(activated_at)),
  )
  let path = capability_projection_path(workspace, projection.scope_id)
  guard !@fs.exists(path) else {
    fail(
      "capability projection already exists for scope: \{projection.scope_id}",
    )
  }
  ensure_directory(capability_projection_dir(workspace))
  write_json(path, ToJson::to_json(projection))
  println(ToJson::to_json(projection).stringify(indent=2))
}

///|
async fn resolve_capability(
  workspace : String,
  scope_id : String,
  participant_id : String,
) -> Unit {
  let projection = @moonflow.decode_capability_activation_projection_v1(
    read_json(capability_projection_path(workspace, scope_id)),
  )
  let resolution = @moonflow.resolve_capability_v1(
    projection,
    scope_id~,
    participant_id~,
  )
  println(ToJson::to_json(resolution).stringify(indent=2))
}

///|
async fn observe_capability(
  workspace : String,
  scope_id : String,
  observation_path : String,
) -> Unit {
  let path = capability_projection_path(workspace, scope_id)
  let projection = @moonflow.decode_capability_activation_projection_v1(
    read_json(path),
  )
  let observation = @moonflow.decode_capability_observation_v1(
    read_json(observation_path),
  )
  let updated = projection.record_observation(observation)
  write_json(path, ToJson::to_json(updated))
  println(ToJson::to_json(updated).stringify(indent=2))
}

///|
async fn settle_capability(
  workspace : String,
  scope_id : String,
  settlement_path : String,
) -> Unit {
  let path = capability_projection_path(workspace, scope_id)
  let projection = @moonflow.decode_capability_activation_projection_v1(
    read_json(path),
  )
  let settlement = @moonflow.decode_capability_settlement_request_v1(
    read_json(settlement_path),
  )
  let updated = projection.settle(settlement)
  write_json(path, ToJson::to_json(updated))
  println(ToJson::to_json(updated).stringify(indent=2))
}

///|
async fn validate_pack_handoff(input_path : String) -> Unit {
  let envelope = @orchestration.decode_pack_handoff_envelope_v1(
    read_json(input_path),
  )
  println(envelope.to_json().stringify())
}

///|
async fn materialize_operator_projection(
  run_root : String,
  run_id : String,
  input_path : String,
) -> Unit {
  let materialization = @orchestration.decode_operator_projection_materialization_json_v1(
    read_json(input_path),
  )
  let receipt = @flow_host.materialize_operator_projection_v1(
    run_root, run_id, materialization,
  )
  println(receipt.to_json().stringify())
}

///|
async fn materialize_operator_actions(
  run_root : String,
  run_id : String,
  input_path : String,
) -> Unit {
  let materialization = @orchestration.decode_operator_action_catalog_materialization_v1(
    read_json(input_path),
  )
  let receipt = @flow_host.materialize_operator_actions_v1(
    run_root, run_id, materialization,
  )
  println(receipt.to_json().stringify())
}

///|
async fn commit_pack_handoff(config_path : String, input_path : String) -> Unit {
  let receipt = @flow_host.commit_configured_pack_handoff_json_v1(
    read_json(config_path),
    @fs.read_file(input_path).binary(),
  )
  println(receipt.canonical_json())
}

///|
async fn advance_pack_run(config_path : String, input_path : String) -> Unit {
  let receipt = @flow_host.advance_configured_pack_run_json_v1(
    read_json(config_path),
    @fs.read_file(input_path).binary(),
  )
  println(receipt.canonical_json())
}

///|
async fn run_ordered_http_json(
  config_path : String,
  receipt_path : String,
) -> Unit {
  guard !@fs.exists(receipt_path) else {
    fail("ordered HTTP JSON receipt already exists: \{receipt_path}")
  }
  let config = @ordered_http_json.decode_ordered_http_json_config(
    read_json(config_path),
  )
  let receipt = @ordered_http_json.execute_ordered_http_json(config)
  guard receipt.valid() else { fail("ordered HTTP JSON receipt is invalid") }
  guard !@fs.exists(receipt_path) else {
    fail("ordered HTTP JSON receipt was concurrently created: \{receipt_path}")
  }
  let canonical = receipt.canonical_json()
  @fs.write_file(
    receipt_path,
    @utf8.encode(canonical + "\n"),
    sync=Full,
    create_mode=OpenOrCreate,
    permission=0o600,
  )
  println(canonical)
}

///|
fn usage() -> Unit {
  println(
    "MoonFlow usage:\n" +
    "  moonflow execute-one <workspace> <run-id> <item-id> <request-id> <configuration-ref> <recorded-at>\n" +
    "  moonflow reconcile-one <workspace> <run-id> <item-id> <request-id> <configuration-ref> <recorded-at>\n" +
    "  moonflow plan start <workspace> <source-graph-ref> <draft-id> <existing-graph|product-preset> <recorded-at>\n" +
    "  moonflow plan inspect <workspace> <draft-id>\n" +
    "  moonflow plan from-form <workspace> <form-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-directory <workspace> <source-graph-ref> <selection-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-directory <workspace> <source-graph-ref> <selection-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan export-worksheet <workspace> <source-graph-ref>\n" +
    "  moonflow plan preview-worksheet <workspace> <source-graph-ref> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-worksheet <workspace> <source-graph-ref> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-csv <workspace> <source-graph-ref> <template-item-id> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-csv <workspace> <source-graph-ref> <template-item-id> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-mermaid <workspace> <source-graph-ref> <bindings-ref> <diagram-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-mermaid <workspace> <source-graph-ref> <bindings-ref> <diagram-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-queue <workspace> <source-graph-ref> <mapping-ref> <queue-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-queue <workspace> <source-graph-ref> <mapping-ref> <queue-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-matrix <workspace> <source-graph-ref> <matrix-ref> <request-template-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-matrix <workspace> <source-graph-ref> <matrix-ref> <request-template-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-joined-workflow <workspace> <source-graph-ref> <workflow-ref> <join-ref> <primary-ref> <lookup-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-joined-workflow <workspace> <source-graph-ref> <workflow-ref> <join-ref> <primary-ref> <lookup-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-workflow-payloads <workspace> <source-graph-ref> <workflow-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-workflow-payloads <workspace> <source-graph-ref> <workflow-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-payloads <workspace> <source-graph-ref> <mapping-ref> <request-template-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-payloads <workspace> <source-graph-ref> <mapping-ref> <request-template-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-records <workspace> <source-graph-ref> <mapping-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-records <workspace> <source-graph-ref> <mapping-ref> <records-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan preview-table <workspace> <source-graph-ref> <template-ref> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan from-table <workspace> <source-graph-ref> <template-ref> <csv-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan impact <workspace> <source-graph-ref> <changed-item-id>...\n" +
    "  moonflow plan preview-waves <workspace> <source-graph-ref> <draft-id> <recorded-at> <max-parallel>\n" +
    "  moonflow plan from-waves <workspace> <source-graph-ref> <draft-id> <recorded-at> <max-parallel>\n" +
    "  moonflow plan preview-subgraph <workspace> <source-graph-ref> <draft-id> <recorded-at> <target-item-id>...\n" +
    "  moonflow plan from-subgraph <workspace> <source-graph-ref> <draft-id> <recorded-at> <target-item-id>...\n" +
    "  moonflow plan export <workspace> <draft-id>\n" +
    "  moonflow plan edit <workspace> <draft-id> <edit-artifact>\n" +
    "  moonflow plan prepare <workspace> <draft-id> <catalog-ref> <evaluated-at>\n" +
    "  moonflow plan prepare-form <workspace> <form-ref> <catalog-ref> <draft-id> <recorded-at>\n" +
    "  moonflow plan apply-prepared <workspace> <preparation-id> <catalog-ref> <evaluated-at>\n" +
    "  moonflow import-graph <workspace> <graph.json>\n" +
    "  moonflow status <workspace> <run-id>\n" +
    "  moonflow compare-runs <workspace> <before-run-id> <after-run-id> <--json|--text>\n" +
    "  moonflow run-history <workspace> <run-id> <--json|--text> [work-item-id]\n" +
    "  moonflow graph-timing <workspace> <source-graph-ref> <estimates-ref> <--json|--csv>\n" +
    "  moonflow graph-capacity <workspace> <source-graph-ref> <scenario-ref> <--json|--csv>\n" +
    "  moonflow compare-graphs <workspace> <before-graph-ref> <after-graph-ref> <--json|--text>\n" +
    "  moonflow graph-route <workspace> <source-graph-ref> <from-item-id> <to-item-id> <--json|--text>\n" +
    "  moonflow graph-map <workspace> <source-graph-ref> <--json|--dot>\n" +
    "  moonflow graph-compose <workspace> <manifest-ref> <--json|--graph>\n" +
    "  moonflow graph-splice <workspace> <manifest-ref> <--json|--graph>\n" +
    "  moonflow result-data <workspace> <mapping-ref> <--csv|--json> <run-id>...\n" +
    "  moonflow results-table <workspace> <--csv|--json> <run-id>...\n" +
    "  moonflow owner-summary <workspace> <run-id> [--text]\n" +
    "  moonflow responsibility <workspace> <run-id> <change.json>\n" +
    "    Coordination only; stop other runtime writers before assigning.\n" +
    "  moonflow control <workspace> <run-id> <pause|resume|cancel|narrow-authority> <recorded-at> [reason-or-authority]\n" +
    "  moonflow transition <workspace> <run-id> <work-item-id> <action> <recorded-at> [detail]\n" +
    "  moonflow advance <workspace> <run-id> <recorded-at>\n" +
    "  moonflow submit-attempt <workspace> <run-id> <request.json>\n" +
    "  moonflow reconcile-attempt <workspace> <run-id> <result.json>\n" +
    "  moonflow review-outcome <workspace> <run-id> <receipt-artifact>\n" +
    "  moonflow revise-run <workspace> <parent-run-id> <child-graph-artifact> <proposal-artifact> <migration-id> <recorded-at>\n" +
    "  moonflow select-adapter <workspace> <capabilities-artifact> <requirement-artifact>\n" +
    "  moonflow prepare-next <workspace> <run-id> <capabilities-artifact> <recorded-at>\n" +
    "  moonflow complete-artifacts <workspace> <run-id> <work-item-id> <recorded-at> <artifact>...\n" +
    "  moonflow bundle-evidence <workspace> <bundle-spec-artifact> <recorded-at>\n" +
    "  moonflow run-unattended <workspace> <graph-artifact> <capabilities-artifact> <manifest-artifact> <envelope-artifact> <usage-artifact> <recorded-at>\n" +
    "  moonflow validate-capability <capability.json>\n" +
    "  moonflow compile-capability-catalog <source-bundle.json>\n" +
    "  moonflow validate-work-graph-capabilities <graph.json> <catalog.json> <evaluated-at>\n" +
    "  moonflow import-conformant-graph <workspace> <graph.json> <catalog.json> <evaluated-at>\n" +
    "  moonflow activate-capability <workspace> <request.json> <activation-id> <activated-at>\n" +
    "  moonflow resolve-capability <workspace> <scope-id> <participant-id>\n" +
    "  moonflow observe-capability <workspace> <scope-id> <observation.json>\n" +
    "  moonflow settle-capability <workspace> <scope-id> <settlement.json>\n" +
    "  moonflow validate-pack-handoff <handoff.json>\n" +
    "  moonflow materialize-operator <run-root> <run-id> <materialization.json>\n" +
    "  moonflow materialize-operator-actions <run-root> <run-id> <catalog.json>\n" +
    "  moonflow commit-pack-handoff <host-config.json> <handoff.json>\n" +
    "  moonflow advance-pack-run <application-config.json> <handoff.json>\n" +
    "  moonflow receive-operator-receipt <workspace> <run-id> <handoff-token> <submission-artifact>\n" +
    "  moonflow recover-operator-receipts <workspace> <run-id>\n" +
    "  moonflow operator-receiver-status <workspace> <run-id> <handoff-token>\n" +
    "  moonflow collaboration inspect <workspace> <workspace-id>\n" +
    "  moonflow collaboration apply <workspace> <workspace-id> <typed-mutation.json>\n" +
    "  moonflow handover inspect <workspace> <handover-id>\n" +
    "  moonflow handover list <workspace>\n" +
    "  moonflow handover apply <workspace> <handover-id> <typed-mutation.json>\n" +
    "  moonflow ordered-http-json <transport-config.json> <new-receipt.json>",
  )
}

///|
async fn main {
  let args = @env.args()
  match args[1:] {
    [
      "execute-one",
      workspace,
      run_id,
      item_id,
      request_id,
      config_ref,
      recorded_at,
    ] =>
      single_step_command(
        workspace, run_id, item_id, request_id, config_ref, recorded_at, false,
      )
    [
      "reconcile-one",
      workspace,
      run_id,
      item_id,
      request_id,
      config_ref,
      recorded_at,
    ] =>
      single_step_command(
        workspace, run_id, item_id, request_id, config_ref, recorded_at, true,
      )
    ["plan", "impact", workspace, source_ref, .. changed_ids] =>
      plan_change_impact_command(workspace, source_ref, changed_ids.to_owned())
    ["plan", "start", workspace, source_ref, draft_id, source_kind, recorded_at] =>
      plan_start_command(
        workspace, source_ref, draft_id, source_kind, recorded_at,
      )
    ["plan", "inspect", workspace, draft_id] =>
      plan_inspect_command(workspace, draft_id)
    ["plan", "from-form", workspace, form_ref, draft_id, recorded_at] =>
      plan_from_form_command(workspace, form_ref, draft_id, recorded_at)
    [
      "plan",
      "preview-directory",
      workspace,
      source_ref,
      selection_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_directory_command(
        workspace, source_ref, selection_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-directory",
      workspace,
      source_ref,
      selection_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_directory_command(
        workspace, source_ref, selection_ref, draft_id, recorded_at, true,
      )
    ["plan", "export-worksheet", workspace, source_ref] =>
      plan_export_worksheet_command(workspace, source_ref)
    [
      "plan",
      "preview-worksheet",
      workspace,
      source_ref,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_worksheet_command(
        workspace, source_ref, csv_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-worksheet",
      workspace,
      source_ref,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_worksheet_command(
        workspace, source_ref, csv_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-csv",
      workspace,
      source_ref,
      template_id,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_csv_command(
        workspace, source_ref, template_id, csv_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-csv",
      workspace,
      source_ref,
      template_id,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_csv_command(
        workspace, source_ref, template_id, csv_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-mermaid",
      workspace,
      source_ref,
      bindings_ref,
      diagram_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_mermaid_command(
        workspace, source_ref, bindings_ref, diagram_ref, draft_id, recorded_at,
        false,
      )
    [
      "plan",
      "from-mermaid",
      workspace,
      source_ref,
      bindings_ref,
      diagram_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_mermaid_command(
        workspace, source_ref, bindings_ref, diagram_ref, draft_id, recorded_at,
        true,
      )
    ["plan", "export", workspace, draft_id] =>
      plan_export_command(workspace, draft_id)
    [
      "plan",
      "preview-queue",
      workspace,
      source_ref,
      mapping_ref,
      queue_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_queue_command(
        workspace, source_ref, mapping_ref, queue_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-queue",
      workspace,
      source_ref,
      mapping_ref,
      queue_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_queue_command(
        workspace, source_ref, mapping_ref, queue_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-matrix",
      workspace,
      source_ref,
      matrix_ref,
      template_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_matrix_command(
        workspace, source_ref, matrix_ref, template_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-matrix",
      workspace,
      source_ref,
      matrix_ref,
      template_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_matrix_command(
        workspace, source_ref, matrix_ref, template_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-joined-workflow",
      workspace,
      source_ref,
      workflow_ref,
      join_ref,
      primary_ref,
      lookup_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_joined_workflow_command(
        workspace, source_ref, workflow_ref, join_ref, primary_ref, lookup_ref, draft_id,
        recorded_at, false,
      )
    [
      "plan",
      "from-joined-workflow",
      workspace,
      source_ref,
      workflow_ref,
      join_ref,
      primary_ref,
      lookup_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_joined_workflow_command(
        workspace, source_ref, workflow_ref, join_ref, primary_ref, lookup_ref, draft_id,
        recorded_at, true,
      )
    [
      "plan",
      "preview-workflow-payloads",
      workspace,
      source_ref,
      workflow_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_workflow_payloads_command(
        workspace, source_ref, workflow_ref, records_ref, draft_id, recorded_at,
        false,
      )
    [
      "plan",
      "from-workflow-payloads",
      workspace,
      source_ref,
      workflow_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_workflow_payloads_command(
        workspace, source_ref, workflow_ref, records_ref, draft_id, recorded_at,
        true,
      )
    [
      "plan",
      "preview-payloads",
      workspace,
      source_ref,
      mapping_ref,
      template_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_payloads_command(
        workspace, source_ref, mapping_ref, template_ref, records_ref, draft_id,
        recorded_at, false,
      )
    [
      "plan",
      "from-payloads",
      workspace,
      source_ref,
      mapping_ref,
      template_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_payloads_command(
        workspace, source_ref, mapping_ref, template_ref, records_ref, draft_id,
        recorded_at, true,
      )
    [
      "plan",
      "preview-records",
      workspace,
      source_ref,
      mapping_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_records_command(
        workspace, source_ref, mapping_ref, records_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-records",
      workspace,
      source_ref,
      mapping_ref,
      records_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_records_command(
        workspace, source_ref, mapping_ref, records_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-table",
      workspace,
      source_ref,
      template_ref,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_table_command(
        workspace, source_ref, template_ref, csv_ref, draft_id, recorded_at, false,
      )
    [
      "plan",
      "from-table",
      workspace,
      source_ref,
      template_ref,
      csv_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_table_command(
        workspace, source_ref, template_ref, csv_ref, draft_id, recorded_at, true,
      )
    [
      "plan",
      "preview-waves",
      workspace,
      source_ref,
      draft_id,
      recorded_at,
      max_parallel,
    ] =>
      plan_waves_command(
        workspace, source_ref, draft_id, recorded_at, max_parallel, false,
      )
    [
      "plan",
      "from-waves",
      workspace,
      source_ref,
      draft_id,
      recorded_at,
      max_parallel,
    ] =>
      plan_waves_command(
        workspace, source_ref, draft_id, recorded_at, max_parallel, true,
      )
    ["plan", "edit", workspace, draft_id, edit_ref] =>
      plan_edit_command(workspace, draft_id, edit_ref)
    [
      "plan",
      "preview-subgraph",
      workspace,
      source_ref,
      draft_id,
      recorded_at,
      .. targets,
    ] =>
      plan_subgraph_command(
        workspace,
        source_ref,
        draft_id,
        recorded_at,
        targets.to_owned(),
        false,
      )
    [
      "plan",
      "from-subgraph",
      workspace,
      source_ref,
      draft_id,
      recorded_at,
      .. targets,
    ] =>
      plan_subgraph_command(
        workspace,
        source_ref,
        draft_id,
        recorded_at,
        targets.to_owned(),
        true,
      )
    ["plan", "prepare", workspace, draft_id, catalog_ref, evaluated_at] =>
      plan_prepare_command(workspace, draft_id, catalog_ref, evaluated_at)
    [
      "plan",
      "prepare-form",
      workspace,
      form_ref,
      catalog_ref,
      draft_id,
      recorded_at,
    ] =>
      plan_prepare_form_command(
        workspace, form_ref, catalog_ref, draft_id, recorded_at,
      )
    [
      "plan",
      "apply-prepared",
      workspace,
      preparation_id,
      catalog_ref,
      evaluated_at,
    ] =>
      plan_apply_prepared_command(
        workspace, preparation_id, catalog_ref, evaluated_at,
      )
    ["import-graph", workspace, graph_path] =>
      import_graph(workspace, graph_path)
    ["graph-compose", workspace, manifest_ref, format] =>
      compose_graph_command(workspace, manifest_ref, format)
    ["graph-splice", workspace, manifest_ref, format] =>
      splice_graph_command(workspace, manifest_ref, format)
    ["graph-timing", workspace, source_ref, estimates_ref, format] =>
      show_graph_timing(workspace, source_ref, estimates_ref, format)
    ["graph-capacity", workspace, source_ref, scenario_ref, format] =>
      show_graph_capacity(workspace, source_ref, scenario_ref, format)
    ["compare-graphs", workspace, before_ref, after_ref, format] =>
      show_graph_comparison(workspace, before_ref, after_ref, format)
    ["graph-route", workspace, source_ref, from_id, to_id, format] =>
      show_graph_route(workspace, source_ref, from_id, to_id, format)
    ["graph-map", workspace, source_ref, format] =>
      show_graph_map(workspace, source_ref, format)
    ["result-data", workspace, mapping_ref, format, .. run_ids] =>
      show_result_data(workspace, mapping_ref, format, run_ids.to_owned())
    ["results-table", workspace, format, .. run_ids] =>
      show_results_table(workspace, format, run_ids.to_owned())
    ["compare-runs", workspace, before_run_id, after_run_id, format] =>
      show_run_comparison(workspace, before_run_id, after_run_id, format)
    ["run-history", workspace, run_id, format] =>
      show_run_history(workspace, run_id, format, None)
    ["run-history", workspace, run_id, format, item_id] =>
      show_run_history(workspace, run_id, format, Some(item_id))
    ["status", workspace, run_id] => show_status(workspace, run_id)
    ["responsibility", workspace, run_id, change_path] =>
      change_responsibility(workspace, run_id, change_path)
    ["owner-summary", workspace, run_id] =>
      show_owner_summary(workspace, run_id, false)
    ["owner-summary", workspace, run_id, "--text"] =>
      show_owner_summary(workspace, run_id, true)
    ["control", workspace, run_id, action, recorded_at, detail] =>
      write_run_control(workspace, run_id, action, recorded_at, detail)
    ["control", workspace, run_id, action, recorded_at] =>
      write_run_control(workspace, run_id, action, recorded_at, "")
    ["transition", workspace, run_id, work_item_id, action, recorded_at, detail] =>
      append_transition(
        workspace, run_id, work_item_id, action, detail, recorded_at,
      )
    ["transition", workspace, run_id, work_item_id, action, recorded_at] =>
      append_transition(
        workspace, run_id, work_item_id, action, "", recorded_at,
      )
    ["advance", workspace, run_id, recorded_at] =>
      advance(workspace, run_id, recorded_at)
    ["submit-attempt", workspace, run_id, request_path] =>
      submit_attempt(workspace, run_id, request_path)
    ["reconcile-attempt", workspace, run_id, result_path] =>
      reconcile_attempt(workspace, run_id, result_path)
    ["review-outcome", workspace, run_id, receipt_artifact] =>
      review_outcome(workspace, run_id, receipt_artifact)
    [
      "revise-run",
      workspace,
      parent_run_id,
      child_graph_ref,
      proposal_ref,
      migration_id,
      recorded_at,
    ] =>
      revise_run_command(
        workspace, parent_run_id, child_graph_ref, proposal_ref, migration_id, recorded_at,
      )
    ["select-adapter", workspace, capabilities_ref, requirement_ref] =>
      select_adapter_command(workspace, capabilities_ref, requirement_ref)
    ["prepare-next", workspace, run_id, capabilities_ref, recorded_at] =>
      prepare_next(workspace, run_id, capabilities_ref, recorded_at)
    [
      "complete-artifacts",
      workspace,
      run_id,
      work_item_id,
      recorded_at,
      .. artifacts,
    ] =>
      complete_artifacts(
        workspace,
        run_id,
        work_item_id,
        recorded_at,
        artifacts.to_owned(),
      )
    ["bundle-evidence", workspace, spec_ref, recorded_at] =>
      bundle_evidence(workspace, spec_ref, recorded_at)
    [
      "run-unattended",
      workspace,
      graph_ref,
      capabilities_ref,
      manifest_ref,
      envelope_ref,
      usage_ref,
      recorded_at,
    ] =>
      run_unattended(
        workspace, graph_ref, capabilities_ref, manifest_ref, envelope_ref, usage_ref,
        recorded_at,
      )
    ["validate-capability", capability_path] =>
      validate_capability(capability_path)
    ["compile-capability-catalog", bundle_path] =>
      compile_capability_catalog(bundle_path)
    ["validate-work-graph-capabilities", graph_path, catalog_path, evaluated_at] =>
      validate_work_graph_capabilities(graph_path, catalog_path, evaluated_at)
    [
      "import-conformant-graph",
      workspace,
      graph_path,
      catalog_path,
      evaluated_at,
    ] =>
      import_conformant_graph(workspace, graph_path, catalog_path, evaluated_at)
    [
      "activate-capability",
      workspace,
      request_path,
      activation_id,
      activated_at,
    ] =>
      activate_capability(workspace, request_path, activation_id, activated_at)
    ["resolve-capability", workspace, scope_id, participant_id] =>
      resolve_capability(workspace, scope_id, participant_id)
    ["observe-capability", workspace, scope_id, observation_path] =>
      observe_capability(workspace, scope_id, observation_path)
    ["settle-capability", workspace, scope_id, settlement_path] =>
      settle_capability(workspace, scope_id, settlement_path)
    ["validate-pack-handoff", input_path] => validate_pack_handoff(input_path)
    ["materialize-operator", run_root, run_id, input_path] =>
      materialize_operator_projection(run_root, run_id, input_path)
    ["materialize-operator-actions", run_root, run_id, input_path] =>
      materialize_operator_actions(run_root, run_id, input_path)
    ["commit-pack-handoff", config_path, input_path] =>
      commit_pack_handoff(config_path, input_path)
    ["advance-pack-run", config_path, input_path] =>
      advance_pack_run(config_path, input_path)
    ["receive-operator-receipt", workspace, run_id, token, submission_ref] =>
      receive_operator_receipt(workspace, run_id, token, submission_ref)
    ["recover-operator-receipts", workspace, run_id] =>
      recover_operator_receipts(workspace, run_id)
    ["operator-receiver-status", workspace, run_id, token] =>
      show_operator_receiver_status(workspace, run_id, token)
    ["collaboration", "inspect", workspace, workspace_id] =>
      inspect_collaboration_command(workspace, workspace_id)
    ["collaboration", "apply", workspace, workspace_id, mutation_path] =>
      apply_collaboration_command(workspace, workspace_id, mutation_path)
    ["handover", "inspect", workspace, handover_id] =>
      inspect_handover_command(workspace, handover_id)
    ["handover", "list", workspace] => list_handovers_command(workspace)
    ["handover", "apply", workspace, handover_id, mutation_path] =>
      apply_handover_command(workspace, handover_id, mutation_path)
    ["ordered-http-json", config_path, receipt_path] =>
      run_ordered_http_json(config_path, receipt_path)
    ["version"] => println("MoonFlow \{@moonflow.runtime_protocol_id()}")
    _ => usage()
  }
}
