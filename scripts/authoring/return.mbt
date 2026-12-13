///|
const MAX_PACKET : Int32 = 92405760

///|
const MAX_WORKSHEET : Int32 = 2097152

///|
fn select_keys(value : Json, keys : Array[String]) -> Json raise {
  let result = Map([])
  for key in keys {
    result[key] = get(value, key)
  }
  Json(result)
}

///|
// Validate central-directory bounds before decoding. No archive path is ever
// joined to a local path or extracted to the operator's filesystem.
fn unpack(data : Bytes) -> Map[String, Bytes] raise {
  guard data.length() <= MAX_PACKET else { fail("review packet too large") }
  let raw = data.to_fixedarray()
  let entries = @fzip.unzip_list(raw)
  guard entries.length() >= 4 && entries.length() <= 131 else {
    fail("unsupported packet member count")
  }
  let names = Set([])
  let mut total = 0
  for entry in entries {
    guard entry.original_size >= 0 &&
      entry.original_size <= MAX_FILE &&
      portable(entry.name) &&
      !names.contains(entry.name) else {
      fail("unsupported packet member or size")
    }
    total += entry.original_size
    guard total <= MAX_PACKET else {
      fail("review packet exceeds expanded byte limit")
    }
    names.insert(entry.name)
  }
  let files = Map([])
  for pair in @fzip.unzip_sync(raw, opts={ verify_checksum: true, }) {
    files[pair.0] = Bytes::from_array(pair.1)
  }
  guard files.contains("index.html") &&
    files.contains("history.json") &&
    files.contains("manifest.json") else {
    fail("incomplete review packet")
  }
  files
}

///|
fn read_packet(raw : Bytes) -> Json raise {
  let files = unpack(raw)
  let manifest = load(files["manifest.json"])
  guard manifest
    is {
      "contract_id": "moonflow.review-packet.v1",
      "review_decision": Null,
      "artifact_digest_verified": true,
      "head": Object(head),
      "item": item,
      "artifacts": Array(assets),
      ..
    } else {
    fail("expected undecided pending-review packet")
  }
  for name in head_binding() {
    explicit(text(Json(head), name), name)
  }
  let run = text(Json(head), "run_id")
  guard identifier(run) else { fail("invalid packet run ID") }
  let projection = head.copy()
  projection["protocol"] = Json("moonflow.run-projection.v3")
  projection["outcome"] = get(Json(head), "run_outcome")
  projection["items"] = Json([item])
  ignore(select_item(Json(projection), run, text(item, "work_item_id")))
  guard strings(get(item, "acceptance_criteria"), "acceptance_criteria").length() <=
    256 else {
    fail("packet requires 1 through 256 distinct criteria")
  }
  let history = files["history.json"]
  guard history.length() <= MAX_RESPONSE &&
    hash(history) == text(manifest, "history_sha256") else {
    fail("packet history differs from recorded hash")
  }
  let event = result_event(load(history), Json(projection), item)
  guard get(event, "event_id") == get(manifest, "result_event_id") else {
    fail("packet result event differs from history")
  }
  let refs = strings(get(event, "output_artifacts"), "output_artifacts")
  guard assets.length() == refs.length() &&
    assets.length() + 3 == files.length() else {
    fail("unexpected result members")
  }
  let mut total = 0
  for i, asset in assets {
    let name = text(asset, "packet_path")
    let prefix = output_prefix(i)
    guard name.has_prefix(prefix) &&
      extension(name[prefix.length():].to_owned()) &&
      files.get(name) is Some(bytes) else {
      fail("unexpected output member path")
    }
    total += bytes.length()
    guard total <= MAX_TOTAL &&
      hash(bytes) == text(asset, "sha256") &&
      Json(bytes.length()) == get(asset, "size_bytes") else {
      fail("packet output bytes differ from its manifest or exceed the limit")
    }
    guard refs[i] == text(asset, "artifact_ref") && portable(refs[i]) else {
      fail("outputs differ from the exact current result")
    }
  }
  let digest = output_digest(assets)
  guard digest == text(item, "output_digest") &&
    digest == text(manifest, "observed_output_digest") else {
    fail("outputs do not match the recorded result digest")
  }
  manifest
}

///|
fn worksheet_for(manifest : Json, digest : String) -> Json raise {
  let item = get(manifest, "item")
  let criteria : Array[Json] = []
  for c in strings(get(item, "acceptance_criteria"), "acceptance_criteria") {
    criteria.push({
      "criterion": c,
      "satisfied": Json::null(),
      "evidence_refs": Json::array([]),
      "note": "",
    })
  }
  {
    "contract_id": "moonflow.review-worksheet.v1",
    "packet_sha256": digest,
    "head_binding": select_keys(get(manifest, "head"), head_binding()),
    "item_binding": select_keys(item, item_binding()),
    "result_event_id": get(manifest, "result_event_id"),
    "available_evidence": get(manifest, "artifacts"),
    "review_id": "",
    "reviewer_id": "",
    "review_authority_id": "",
    "recorded_at": "",
    "decision": Json::null(),
    "criteria": Json(criteria),
  }
}

///|
fn validate_findings(
  form : Json,
  manifest : Json,
  digest : String,
) -> Array[String] raise {
  let template = worksheet_for(manifest, digest)
  fields(form, 12)
  for
    key in [
      "contract_id", "packet_sha256", "head_binding", "item_binding", "result_event_id",
      "available_evidence",
    ] {
    guard get(form, key) == get(template, key) else {
      fail("worksheet " + key + " no longer matches the selected packet")
    }
  }
  for key in ["review_id", "reviewer_id", "review_authority_id"] {
    explicit(text(form, key), key, limit=256)
  }
  ignore(timestamp(text(form, "recorded_at")))
  let decision = text(form, "decision")
  guard decision == "accepted" || decision == "rejected" else {
    fail("choose an explicit accepted or rejected decision")
  }
  guard get(form, "criteria") is Array(findings) &&
    get(template, "criteria") is Array(originals) &&
    findings.length() == originals.length() else {
    fail("provide one finding for every original criterion")
  }
  guard get(manifest, "artifacts") is Array(assets) else {
    fail("missing evidence")
  }
  let available = Set(assets.map(a => text(a, "artifact_ref")))
  let selected = []
  let mut complete = true
  for i, finding in findings {
    fields(finding, 4)
    guard get(finding, "criterion") == get(originals[i], "criterion") else {
      fail("preserve exact criterion order and text")
    }
    guard get(finding, "satisfied") is (True | False) else {
      fail("every criterion needs an explicit true or false finding")
    }
    explicit(text(finding, "note"), "criterion note", limit=16384)
    let refs : Array[String] = @json.from_json(get(finding, "evidence_refs"))
    guard Set(refs).length() == refs.length() &&
      refs.all(reference => available.contains(reference)) else {
      fail("select distinct original current-output references")
    }
    if get(finding, "satisfied") == Json(true) {
      guard !refs.is_empty() else {
        fail("a satisfied criterion needs at least one evidence reference")
      }
    } else {
      complete = false
    }
    for reference in refs {
      selected.push(reference)
    }
  }
  guard complete == (decision == "accepted") else {
    fail("decision conflicts with the explicit criterion findings")
  }
  selected
}

///|
async fn prepare_review(
  op : Operator,
  reference : String,
  manifest : Json,
  digest : String,
  data : Bytes,
) -> Json {
  let form = load(data)
  let refs = validate_findings(form, manifest, digest)
  let item = get(manifest, "item")
  let run = text(get(manifest, "head"), "run_id")
  let (current, _) = collect_result(
    op,
    run,
    text(item, "work_item_id"),
    text(form, "recorded_at"),
  )
  for pair in [("head", head_binding()), ("item", item_binding())] {
    for key in pair.1 {
      guard get(get(current, pair.0), key) == get(get(manifest, pair.0), key) else {
        fail("result changed since packet export: " + key)
      }
    }
  }
  guard get(current, "result_event_id") == get(manifest, "result_event_id") &&
    get(current, "artifacts") == get(manifest, "artifacts") else {
    fail("current result event or outputs changed since packet export")
  }
  let attached : Array[String] = @json.from_json(
    get(get(current, "item"), "artifacts"),
  )
  guard refs.all(reference => attached.contains(reference)) else {
    fail("evidence no longer attached to current work item")
  }
  let receipt : Map[String, Json] = {
    "contract_id": Json("moonflow.acceptance-review.v1"),
    "run_id": Json(run),
    "attempt_id": get(item, "active_attempt_id"),
    "receipt_artifact": Json(reference),
  }
  for key in ["work_item_id", "declaration_id", "result_id", "output_digest"] {
    receipt[key] = get(item, key)
  }
  for
    key in [
      "review_id", "reviewer_id", "review_authority_id", "recorded_at", "decision",
      "criteria",
    ] {
    receipt[key] = get(form, key)
  }
  let raw = pretty(Json(receipt))
  create(destination(op.root + "/" + reference, op.root, inside=true), raw)
  {
    "contract_id": "moonflow.prepared-review-receipt.v1",
    "receipt_artifact": reference,
    "sha256": hash(raw),
    "packet_sha256": digest,
    "worksheet_sha256": hash(data),
    "observed_head": get(current, "head"),
    "decision": receipt["decision"],
    "submitted": false,
    "reviewer_identity_authenticated": false,
    "review_authority_verified": false,
    "submit_argv": Json([op.cli, "review-outcome", op.root, run, reference]),
  }
}

///|
async fn review_return(
  action : String,
  file : String,
  args : Array[String],
) -> Unit {
  let raw = read(file, max=MAX_PACKET)
  let manifest = read_packet(raw)
  let digest = hash(raw)
  let report : Json = match (action, args) {
    ("worksheet", ["--output", path]) => {
      let data = pretty(worksheet_for(manifest, digest))
      guard data.length() <= MAX_WORKSHEET else {
        fail("generated worksheet exceeds 2 MiB")
      }
      create(path, data)
      {
        "contract_id": "moonflow.review-worksheet-export.v1",
        "output": path,
        "sha256": hash(data),
        "packet_sha256": digest,
        "decision": Json::null(),
      }
    }
    ("prepare", [worksheet, root, .. other]) => {
      let opts = other.to_owned()
      let op = operator(root, opts)
      for i, arg in opts {
        if arg == "--receipt" && i + 1 < opts.length() {
          guard !beneath(opts[i + 1], ".moonsuite") else {
            fail("receipt must stay outside the canonical .moonsuite store")
          }
        }
      }
      let reference = required(opts, "--receipt")
      guard opts.is_empty() && portable(reference) else {
        fail("receipt requires a portable workspace-relative reference")
      }
      ignore(destination(op.root + "/" + reference, op.root, inside=true))
      prepare_review(
        op,
        reference,
        manifest,
        digest,
        read(worksheet, max=MAX_WORKSHEET),
      )
    }
    _ =>
      fail(
        "worksheet PACKET --output FILE | prepare PACKET WORKSHEET WORKSPACE --cli EXE --receipt REF",
      )
  }
  println(json_string(report))
}
