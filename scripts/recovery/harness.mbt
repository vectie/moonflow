///|
let refs : Array[String] = [
  "runtime/graph.json", "runtime/capabilities.json", "runtime/manifest.json", "runtime/envelope.json",
  "runtime/usage.json",
]

///|
let stages : Array[String] = [
  "after-result", "after-attestation", "after-review",
]

///|
const AT : String = "2026-07-12T10:02:00Z"

///|
const RUN : String = "/.moonsuite/products/moonflow/runs/recovery-smoke-r1/"

///|
async fn prepare(
  root : String,
  mode : String,
  exe : String,
  book : String,
) -> Unit {
  let data = fixtures()
  create(root + "/.faults/fixture-v1", "isolated recovery test\n")
  create(
    root + "/books/recovery/goal.txt",
    "Prove restart recovery without domain work.\n",
  )
  let manifest = get(data, refs[2])
  let driver = first(manifest, "drivers")
  for key in ["gate_executable", "observer_executable"] {
    fields(manifest)[key] = Json(exe)
  }
  for key in ["executable", "attestor_executable", "reviewer_executable"] {
    fields(driver)[key] = Json(exe)
  }
  fields(get(data, refs[3]))["workspace_root"] = Json(root)
  if book != "" {
    let combined = mode == "combined-lineage-harness"
    if !combined {
      for stage in stages {
        create(
          root + "/.faults/" + stage,
          "revision harness disables crash injection\n",
        )
      }
    }
    fields(manifest)["observer_executable"] = Json(book)
    fields(manifest)["observer_arguments"] = Json([
      "bookkeeper", "reconcile-run", "{workspace}/books/{book_id}", "{projection}",
      "{recorded_at}",
    ])
    list(driver, "reviewer_arguments")[0] = Json(
      if combined {
        "combined-reviewer"
      } else {
        "revision-reviewer"
      },
    )
    if combined || mode == "product-restart-harness" {
      list(driver, "arguments")[0] = Json(
        if combined {
          "lineage-adapter"
        } else {
          "flaky-adapter"
        },
      )
    }
  }
  if mode == "binding-mutation-harness" {
    fields(get(data, refs[0]))["source_digest"] = Json(
      "sha256:" + "b".repeat(64),
    )
  }
  if mode == "budget-harness" {
    fields(get(data, refs[4]))["attempts"] = Json(10)
    write(root + "/runtime/event.json", get(data, "budget/runtime/event.json"))
  }
  for reference in refs {
    write(root + "/" + reference, get(data, reference))
  }
}

///|
async fn restart(
  binary : String,
  args : Array[String],
  root : String,
) -> Array[Int32] {
  let codes = []
  for stage in stages {
    let marker = root + "/.faults/" + stage
    check(!@fs.exists(marker), "fault marker already exists")
    let code = @async.with_task_group(group => {
      let child = @process.spawn(
        group,
        binary,
        args[:],
        cancel_handler=@process.hard_cancel(),
      )
      while !@fs.exists(marker) {
        if child.try_wait() is Some(status) {
          fail("exited before " + stage + " with status " + status.to_string())
        }
        @async.sleep(5)
      }
      child.cancel()
      child.wait()
    })
    create(marker + ".ack", "receipt observed\n")
    check(
      code == -9,
      "expected a process kill after " +
      stage +
      ", observed " +
      code.to_string(),
    )
    codes.push(code)
  }
  for _ in 0..<2 {
    codes.push(@process.run(binary, args[:]))
  }
  check(
    codes == [-9, -9, -9, 0, 0],
    "unexpected restart sequence " + Json(codes).stringify(),
  )
  codes
}

///|
async fn smoke(root : String, codes : Array[Int32]) -> Json {
  let projection = read(root + RUN + "projection.json")
  let scorecard = read(root + RUN + "intervention-scorecard.json")
  check(
    text(projection, "outcome") == "accepted" &&
    get(scorecard, "unattended_qualified") == Json(true),
    "recovered run did not finish as unattended-qualified",
  )
  let item = first(projection, "items")
  check(
    get(item, "attempt_count") == Json(1),
    "recovery created a duplicate attempt",
  )
  let lease = read(
    relative(
      root + RUN,
      "dispatch/lease-" + text(item, "active_attempt_id") + ".json",
    ),
  )
  check(
    text(lease, "stage") == "reviewed",
    "recovery did not close the durable adapter lease",
  )
  { "return_codes": codes, "projection": projection, "scorecard": scorecard }
}

///|
async fn evidence(root : String, item : Json) -> String {
  guard first(item, "artifacts") is String(reference) &&
    @fs.exists(relative(root, reference)) else {
    fail("missing evidence snapshot")
  }
  reference
}

///|
async fn revision(root : String, mode : String, codes : Array[Int32]) -> Json {
  let continuation = read(root + RUN + "continuation.json")
  let dir = relative(
      root + "/.moonsuite/products/moonflow/runs",
      text(continuation, "child_run_id"),
    ) +
    "/"
  let parent = read(root + RUN + "projection.json")
  let child = read(dir + "projection.json")
  let migration = read(dir + "migration.json")
  let usage = read(root + "/" + refs[4])
  check(
    text(parent, "outcome") == "blocked" && text(child, "outcome") == "accepted",
    "automatic revision failed to progress blocked parent to accepted child",
  )
  check(
    get(migration, "invalidated_count") == Json(1) &&
    get(usage, "attempts") == Json(2),
    "unexpected revision migration or usage",
  )
  let proof = evidence(root, first(child, "items"))
  let item = first(parent, "items")
  if mode == "product-restart-harness" {
    check(
      text(item, "blocker").contains("adapter process failed"),
      "missing seeded adapter process failure",
    )
  } else {
    check(
      evidence(root, item) != proof,
      "revision overwrote rejected evidence identity",
    )
  }
  let result : Json = {
    "parent": parent,
    "continuation": continuation,
    "child": child,
    "migration": migration,
    "usage": usage,
  }
  if mode == "combined-lineage-harness" {
    check(
      @fs.exists(root + "/.faults/delayed-child-result"),
      "missing delayed child result",
    )
    fields(result)["return_codes"] = Json(codes)
    fields(result)["delayed_result"] = Json(true)
    fields(result)["duplicate_terminal_delivery"] = Json(true)
  }
  result
}

///|
async fn exercise(
  mode : String,
  binary : String,
  book : String,
  exe : String,
) -> Json {
  let root = fresh("moonflow-" + mode)
  prepare(root, mode, exe, book)
  let args = ["run-unattended", root, ..refs, AT]
  match mode {
    "control-harness" => {
      @shell.Cmd(binary, ["import-graph", root, root + "/" + refs[0]])
      .output()
      .check()
      @shell.Cmd(binary, [
        "control", root, "recovery-smoke-r1", "pause", "2026-07-12T10:03:00Z", "qualification inspection",
      ])
      .output()
      .check()
      @shell.Cmd(binary, [
        "control", root, "recovery-smoke-r1", "resume", "2026-07-12T10:04:00Z",
      ])
      .output()
      .check()
      let control = read(root + RUN + "control.json")
      check(
        text(control, "state") == "running",
        "pause/resume did not restore running state",
      )
      { "control": control }
    }
    "binding-mutation-harness" => {
      let code = @shell.Cmd(binary, args[:]).output().exit_code()
      check(code != 0, "mutated graph unexpectedly passed envelope binding")
      let receipt = read(root + RUN + "autonomy-binding-rejection.json")
      check(
        text(receipt, "field") == "source_digest" &&
        get(receipt, "actual") != get(receipt, "expected"),
        "mutation left no precise durable refusal",
      )
      { "return_code": code, "receipt": receipt }
    }
    "budget-harness" => {
      let code = @shell.Cmd(binary, [
          "suite",
          "autonomy-check",
          "--root",
          root,
          "--envelope",
          root + "/" + refs[3],
          "--event",
          root + "/runtime/event.json",
          "--usage",
          root + "/" + refs[4],
          "--decision",
          "budget-exhaustion-decision",
          "--checked-at",
          AT,
        ])
        .output()
        .exit_code()
      check(code != 0, "exhausted attempt budget unexpectedly passed")
      let decision = read(
        root +
        "/.moonsuite/products/moongate/autonomy/recovery-envelope/decisions/budget-exhaustion-decision.json",
      )
      check(
        get(decision, "accepted") == Json(false) &&
        list(decision, "findings").any(f => {
          f is String(s) &&
          s.to_lower().contains("attempt") &&
          s.to_lower().contains("budget")
        }),
        "missing persisted attempt budget refusal",
      )
      { "return_code": code, "decision": decision }
    }
    "harness" => smoke(root, restart(binary, args, root))
    "combined-lineage-harness" =>
      revision(root, mode, restart(binary, args, root))
    "revision-harness" | "product-restart-harness" => {
      @shell.Cmd(binary, args[:]).output().check()
      revision(root, mode, [])
    }
    _ => fail("unknown harness " + mode)
  }
}
