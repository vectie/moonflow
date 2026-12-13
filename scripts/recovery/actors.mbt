///|
/// Signal the supervising harness only after the durable receipt exists.
/// The supervisor owns the child handle. Actors never address a process ID.
async fn checkpoint(root : String, stage : String) -> Unit {
  let marker = root + "/.faults/" + stage
  if @fs.exists(marker) {
    return
  }
  create(marker, "fault injected after durable receipt\n")
  for _ in 0..<250 {
    if @fs.exists(marker + ".ack") {
      return
    }
    @async.sleep(20)
  }
  fail("no harness acknowledged " + stage)
}

///|
async fn review(mode : String, args : Array[String], root : String) -> Unit {
  let packet = read(relative(root, option(args, "--review-packet")))
  let revision = mode != "reviewer"
  let accepted = !revision || text(packet, "run_id").contains("auto-recovery")
  let note = if !revision {
    "fixture evidence is identity-bound"
  } else if accepted {
    "bounded recovery evidence accepted"
  } else {
    "seeded review rejection requires diagnostic revision"
  }
  let receipt = text(packet, "receipt_artifact")
  let criteria : Array[Json] = []
  for criterion in list(packet, "acceptance_criteria") {
    criteria.push({
      "criterion": criterion,
      "satisfied": accepted,
      "evidence_refs": get(packet, "evidence_refs"),
      "note": note,
    })
  }
  let result : Json = {
    "contract_id": "moonflow.acceptance-review.v1",
    "review_id": "review-" + text(packet, "attempt_id"),
    "decision": if accepted {
      "accepted"
    } else {
      "rejected"
    },
    "criteria": criteria,
  }
  for
    key in [
      "run_id", "work_item_id", "declaration_id", "result_id", "attempt_id", "output_digest",
      "reviewer_id", "review_authority_id", "receipt_artifact", "recorded_at",
    ] {
    fields(result)[key] = get(packet, key)
  }
  write(relative(root, receipt), result)
  if mode != "revision-reviewer" {
    checkpoint(root, "after-review")
  }
}

///|
async fn actor(mode : String, args : Array[String]) -> Unit {
  let root = @fs.realpath(option(args, "--workspace"))
  check(
    @fs.exists(root + "/.faults/fixture-v1"),
    "requires an isolated recovery fixture",
  )
  if mode.has_suffix("reviewer") {
    return review(mode, args, root)
  }
  let request = read(relative(root, option(args, "--request")))
  let result = relative(root, option(args, "--result"))
  if mode == "attestor" {
    let data = read(result)
    publish(
      relative(root, option(args, "--final")),
      read(relative(root, option(args, "--draft"))),
    )
    write(relative(root, option(args, "--attestation")), {
      "contract_id": "moonflow.product-attestation.v1",
      "attestor_id": option(args, "--attestor-id"),
      "product_id": get(request, "product_id"),
      "request_id": get(request, "request_id"),
      "result_id": get(data, "result_id"),
      "output_digest": get(data, "output_digest"),
      "accepted": true,
    })
    return checkpoint(root, "after-attestation")
  }
  let recovery = text(request, "run_id").contains("auto-recovery")
  let failed = root + "/.faults/product-adapter-failed-once"
  let delayed = root + "/.faults/delayed-child-result"
  if mode == "flaky-adapter" && !recovery && !@fs.exists(failed) {
    create(failed, "seeded product process crash\n")
    @env.exit(17)
  }
  if mode == "lineage-adapter" && recovery && !@fs.exists(delayed) {
    create(delayed, "child adapter deliberately delayed before result\n")
    @async.sleep(250)
  }
  let artifact = option(args, "--artifact")
  let path = relative(root, artifact)
  publish(path, {
    "contract_id": first(request, "output_contracts"),
    "product_id": get(request, "product_id"),
    "evidence": [{ "fact": "durable recovery", "source": "fixture" }],
    "limitations": ["fault-injection fixture; not domain evidence"],
  })
  let identity = digest(
    @utf8.encode(artifact + "|" + digest(@fs.read_file(path).binary())),
  )
  let attempt = text(request, "attempt_id")
  write(result, {
    "result_id": "result-" + attempt + "-succeeded",
    "request_id": get(request, "request_id"),
    "attempt_id": attempt,
    "idempotency_key": get(request, "idempotency_key"),
    "product_id": get(request, "product_id"),
    "external_job_id": "fixture-" + attempt,
    "status": "succeeded",
    "output_digest": identity,
    "output_artifacts": [artifact],
    "error_kind": "",
    "compensable": true,
    "recorded_at": get(request, "created_at"),
  })
  checkpoint(root, "after-result")
}
