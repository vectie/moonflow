///|
async fn control(root : String, run : String) -> Json {
  let mut path = root
  for
    part in [".moonsuite", "products", "moonflow", "runs", run, "control.json"] {
    path = path + "/" + part
    if !@fs.exists(path) {
      guard (Some(@fs.kind(path, follow_symlink=false)) catch { _ => None })
        is None else {
        fail("invalid run control link")
      }
      return {
        "contract_id": "moonflow.run-control.v1",
        "run_id": run,
        "state": "running",
        "authority_ceiling": "",
      }
    }
    path = @fs.realpath(path)
    guard beneath(path, root) else {
      fail("run control path escapes the workspace")
    }
  }
  let doc = load(read(path))
  guard doc
    is {
      "contract_id": "moonflow.run-control.v1",
      "run_id": String(id),
      "state": "paused"
      | "running"
      | "cancelled",
      "authority_ceiling": String(_),
      ..
    } &&
    id == run else {
    fail("invalid or mismatched native run control")
  }
  doc
}

///|
async fn record(file : @fs.File?, event : Json) -> Unit {
  if file is Some(out) {
    out.write(json_string(event) + "\n")
    out.sync()
  }
}

///|
async fn pause_one(
  op : Operator,
  run : String,
  stamp : String,
  reason : String,
  file : @fs.File?,
) -> Json {
  let row : Map[String, Json] = { "run_id": Json(run) }
  let mut attempted = false
  let action = try {
    let (projection, _) = op.invoke(["status", op.root, run])
    ignore(projection_items(projection, run))
    guard projection is Object(info) &&
      projection is { "outcome": String(outcome), .. } &&
      [
        "accepted", "blocked", "failed", "proposed", "active", "review", "ready",
        "waiting",
      ].contains(outcome) else {
      fail("unsupported run outcome")
    }
    let before = control(op.root, run)
    row["outcome_before"] = Json(outcome)
    for
      key in [
        "last_sequence", "book_id", "declaration_revision", "source_digest",
      ] {
      row[key] = info.get(key).unwrap_or(Json::null())
    }
    row["control_before"] = before
    if before is { "state": "cancelled", .. } {
      "cancelled"
    } else if before is { "state": "paused", .. } {
      "already-paused"
    } else if ["accepted", "blocked", "failed"].contains(outcome) {
      "terminal"
    } else if file is None {
      "would-pause"
    } else {
      let intent = row.copy()
      intent["event"] = Json("pause-requested")
      record(file, Json(intent))
      attempted = true
      let (response, _) = op.invoke([
        "control",
        op.root,
        run,
        "pause",
        stamp,
        reason,
      ])
      let after = control(op.root, run)
      let expected : Json = {
        "contract_id": "moonflow.run-control.v1",
        "run_id": run,
        "state": "paused",
        "authority_ceiling": get(before, "authority_ceiling"),
        "reason": reason,
        "recorded_at": stamp,
      }
      guard response == expected && after == expected else {
        fail("pause response or retained control differs, inspect the run")
      }
      row["control_after"] = after
      "paused"
    }
  } catch {
    e => {
      row["detail"] = Json(e.to_string())
      if attempted {
        "unconfirmed"
      } else {
        "blocked"
      }
    }
  }
  row["result"] = Json(action)
  let event = row.copy()
  event["event"] = Json("run-result")
  record(file, Json(event))
  Json(row)
}

///|
async fn batch(mode : String, path : String, args : Array[String]) -> Int32 {
  let mut acknowledged = false
  if args.search("--controls-quiesced") is Some(i) {
    ignore(args.remove(i))
    acknowledged = true
  }
  let receipt = option(args, "--receipt")
  guard (mode == "apply" && receipt is Some(_) && acknowledged) ||
    (mode == "preview" && receipt is None && !acknowledged) else {
    fail(
      "apply requires --receipt and --controls-quiesced, preview accepts neither",
    )
  }
  let reason = required(args, "--reason")
  guard !reason.trim().is_empty() && reason.iter().count() <= 4096 else {
    fail("reason must contain 1 through 4096 characters")
  }
  let stamp = recorded_at(args)
  let op = operator(path, args)
  let runs = []
  while !args.is_empty() {
    guard args.length() >= 2 &&
      args[0] == "--run" &&
      identifier(args[1]) &&
      !runs.contains(args[1]) &&
      runs.length() < 128 else {
      fail("select 1 through 128 distinct safe run IDs")
    }
    runs.push(args[1])
    ignore(args.remove(0))
    ignore(args.remove(0))
  }
  guard !runs.is_empty() else { fail("at least one --run is required") }
  let file = match receipt {
    Some(value) =>
      Some(
        @fs.create(
          destination(value, op.root),
          permission=0o600,
          allow_existing=false,
          sync=Full,
        ),
      )
    None => None
  }
  defer (if file is Some(f) { f.close() })
  record(file, {
    "event": "batch-started",
    "contract_id": "moonflow.batch-pause-journal.v1",
    "workspace": op.root,
    "cli": op.cli,
    "run_ids": Json(runs),
    "reason": reason,
    "recorded_at": stamp,
  })
  let results = []
  let counts : Map[String, Int32] = Map([])
  let mut success = true
  let mut paused = mode == "apply"
  for run in runs {
    let result = pause_one(op, run, stamp, reason, file)
    results.push(result)
    let action = text(result, "result")
    counts[action] = counts.get(action).unwrap_or(0) + 1
    if action == "blocked" || action == "unconfirmed" {
      success = false
    }
    if action != "paused" && action != "already-paused" {
      paused = false
    }
  }
  let report : Json = {
    "contract_id": "moonflow.batch-pause-report.v1",
    "mode": mode,
    "workspace": op.root,
    "reason": reason,
    "recorded_at": stamp,
    "results": Json(results),
    "counts": Json(counts),
    "completed_without_errors": success,
    "all_selected_paused": paused,
  }
  record(file, { "event": "batch-finished", "report": report })
  println(display(report))
  if success {
    0
  } else {
    2
  }
}
