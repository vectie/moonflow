///|
async fn claw(binary : String, helper : Bool) -> Json {
  let root = fresh("moonclaw-qualification")
  let prefix = if helper { "helper/" } else { "model/" }
  for path, value in fields(fixtures()) {
    if path.has_prefix(prefix) {
      write(relative(root, path[prefix.length():].to_owned()), value)
    }
  }
  let args = [
    "flow-adapter",
    if helper {
      "attest"
    } else {
      "execute"
    },
    "--workspace",
    root,
    "--request",
    "runtime/request.json",
    "--result",
    "runtime/result.json",
  ]
  if helper {
    @shell.Cmd(
      binary,
      [
        ..args, "--attestation", "runtime/attestation.json", "--attestor-id", "moonclaw-native-helper-soak-v1",
        "--draft", "drafts/reserve.json", "--final", "outputs/reserve.json",
      ],
    )
    .output()
    .check()
    let output = read(root + "/outputs/reserve.json")
    let attestation = read(root + "/runtime/attestation.json")
    check(
      get(attestation, "accepted") == Json(true) &&
      get(output, "criteria_preserved") == Json(true),
      "native helper attestation failed",
    )
    let results = list(output, "test_results")
    check(
      results.length() == 2 && get(output, "physical_readiness") == Json(false),
      "helper evidence incomplete or overclaimed",
    )
    for result in results {
      check(get(result, "passed") == Json(true), "native helper vector failed")
    }
    return { "attestation": attestation, "output": output }
  }
  let code = @shell.Cmd(
      binary,
      [
        ..args, "--model", "qualification/model-deliberately-unavailable", "--artifact",
        "books/model-loss/draft.json", "--max-trials", "1",
      ],
    )
    .output()
    .exit_code()
  check(code != 0, "missing model unexpectedly produced a successful result")
  let result = read(root + "/runtime/result.json")
  check(
    text(result, "status") == "failed" &&
    list(result, "output_artifacts").is_empty(),
    "model loss produced evidence",
  )
  check(
    !@fs.exists(root + "/books/model-loss/draft.json"),
    "model loss fabricated a draft artifact",
  )
  { "return_code": code, "result": result }
}

///|
async fn main {
  let args = @env.args()
  let exe = @fs.realpath(args[0])
  match args[1:] {
    ["soak", flow, .. opts] => soak(exe, parse_soak(flow, opts))
    ["gate", ..] | ["observer", ..] => ()
    ["adapter", ..]
    | ["flaky-adapter", ..]
    | ["lineage-adapter", ..]
    | ["attestor", ..]
    | ["reviewer", ..]
    | ["revision-reviewer", ..]
    | ["combined-reviewer", ..] => actor(args[1], args[2:].to_owned())
    ["helper-harness", binary] | ["model-loss-harness", binary] =>
      println(
        claw(@fs.realpath(binary), args[1] == "helper-harness").stringify(
          indent=2,
        ),
      )
    ["harness", binary]
    | ["binding-mutation-harness", binary]
    | ["control-harness", binary]
    | ["budget-harness", binary] =>
      println(
        exercise(args[1], @fs.realpath(binary), "", exe).stringify(indent=2),
      )
    ["revision-harness", binary, book]
    | ["product-restart-harness", binary, book]
    | ["combined-lineage-harness", binary, book] =>
      println(
        exercise(args[1], @fs.realpath(binary), @fs.realpath(book), exe).stringify(
          indent=2,
        ),
      )
    _ =>
      fail(
        "expected harness MOONFLOW, a named qualification harness, or soak MOONFLOW [options]",
      )
  }
}
