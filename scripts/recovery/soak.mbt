///|
struct Soak {
  flow : String
  book : String
  claw : String
  gate : String
  hours : Double
  interval : Double
  cycles : Int32?
  output : String
}

///|
async fn parse_soak(flow : String, args : ArrayView[String]) -> Soak {
  let opts = Map([])
  check(args.length() % 2 == 0, "soak option requires a value")
  for i = 0; i < args.length(); i = i + 2 {
    let key = args[i]
    check(
      [
        "--moonbook-binary", "--moonclaw-binary", "--moongate-binary", "--duration-hours",
        "--interval-seconds", "--cycles", "--output",
      ].contains(key) &&
      !opts.contains(key) &&
      args[i + 1] != "",
      "unknown, empty or duplicate option " + key,
    )
    opts[key] = args[i + 1]
  }
  let hours = @string.parse_double(opts.get("--duration-hours").unwrap_or("72"))
  let interval = @string.parse_double(
    opts.get("--interval-seconds").unwrap_or("900"),
  )
  let cycles = if opts.get("--cycles") is Some(raw) {
    Some(@string.parse_int(raw))
  } else {
    None
  }
  check(
    hours > 0.0 &&
    (hours * 3600.0).is_finite() &&
    interval >= 0.0 &&
    interval.is_finite(),
    "duration-hours must be positive and interval-seconds non-negative",
  )
  check(cycles.unwrap_or(1) > 0, "cycles must be positive")
  async fn resolve(key : String) -> String {
    if opts.get(key) is Some(value) {
      @fs.realpath(value)
    } else {
      ""
    }
  }
  let output = if opts.get("--output") is Some(dir) {
    dir
  } else {
    qualification_root() + "/unattended-soak"
  }
  {
    flow: @fs.realpath(flow),
    book: resolve("--moonbook-binary"),
    gate: resolve("--moongate-binary"),
    claw: resolve("--moonclaw-binary"),
    hours,
    interval,
    cycles,
    output,
  }
}

///|
fn Soak::commands(self : Soak) -> Array[(String, Array[String])] {
  let probes = [("crash-recovery", ["harness", self.flow])]
  if self.book != "" {
    probes.push(
      ("automatic-revision", ["revision-harness", self.flow, self.book]),
    )
  }
  if self.claw != "" {
    probes.push(("native-helper", ["helper-harness", self.claw]))
    probes.push(("model-loss", ["model-loss-harness", self.claw]))
  }
  if self.book != "" {
    probes.push(
      ("combined-lineage", ["combined-lineage-harness", self.flow, self.book]),
    )
  }
  probes.push(("evidence-mutation", ["binding-mutation-harness", self.flow]))
  probes.push(("operator-control", ["control-harness", self.flow]))
  if self.gate != "" {
    probes.push(("budget-exhaustion", ["budget-harness", self.gate]))
  }
  if self.book != "" {
    probes.push(
      ("product-restart", ["product-restart-harness", self.flow, self.book]),
    )
  }
  probes
}

///|
fn epoch() -> Double {
  @env.now().to_double() / 1000.0
}

///|
fn tail(raw : String) -> String {
  let offset = raw
    .offset_of_nth_char((raw.char_length() - 2000).max(0))
    .unwrap_or(0)
  raw[offset:].to_owned()
}

///|
async fn Soak::cycle(
  self : Soak,
  exe : String,
  n : Int32,
  state : Json,
) -> Unit {
  let started = epoch()
  let checks : Array[Json] = []
  let mut code = 0
  for item in self.commands() {
    let outcome = @async.with_timeout_opt(180000, () => {
      @shell.Cmd(exe, item.1[:]).output(max_output_bytes=16777216)
    })
    match outcome {
      Some(result) => {
        code = result.exit_code()
        checks.push({
          "name": item.0,
          "status": code,
          "stdout_tail": tail(result.stdout()),
          "stderr_tail": tail(result.stderr()),
        })
      }
      None => {
        code = 124
        checks.push({
          "name": item.0,
          "status": code,
          "stdout_tail": "",
          "stderr_tail": "qualification timed out after 180 seconds",
        })
      }
    }
    if code != 0 {
      break
    }
  }
  let record : Json = {
    "contract_id": "moonflow.unattended-soak-cycle.v1",
    "cycle": n,
    "started_at_epoch": started,
    "duration_seconds": epoch() - started,
    "status": code,
    "recovery_sequence_verified": code == 0,
    "checks": checks,
  }
  @fs.write_file(
    text(state, "cycle_log"),
    record.stringify() + "\n",
    create_mode=OpenOrCreate,
    permission=0o600,
    append=true,
  )
  let current = fields(state)
  current["status"] = Json(if code == 0 { "running" } else { "failed" })
  current["last_cycle_at_epoch"] = Json(epoch())
  current["completed_cycles"] = Json(n)
  current["failed_cycles"] = Json(if code == 0 { 0 } else { 1 })
  publish(self.output + "/state.json", state)
  check(code == 0, "soak cycle " + n.to_string() + " failed")
}

///|
async fn soak(exe : String, conf : Soak) -> Unit {
  @signal.set_global_cancellation_signals([SIGINT, SIGTERM])
  @fs.mkdir(conf.output, recursive=true, allow_exist=true, permission=0o700)
  let started = epoch()
  let deadline = started + conf.hours * 3600.0
  let state : Json = {
    "contract_id": "moonflow.unattended-soak.v1",
    "status": "running",
    "moonflow_binary": conf.flow,
    "moonbook_binary": conf.book,
    "moonclaw_binary": conf.claw,
    "moongate_binary": conf.gate,
    "started_at_epoch": started,
    "target_duration_hours": conf.hours,
    "completed_cycles": 0,
    "failed_cycles": 0,
    "cycle_log": conf.output + "/cycles.jsonl",
  }
  let result = @async.handle_cancellation(() => {
    let mut n = 0
    while (match conf.cycles {
            Some(limit) => n < limit
            None => epoch() < deadline
          }) {
      n += 1
      @async.protect_from_cancel(() => conf.cycle(exe, n, state))
      if conf.cycles == Some(n) {
        break
      }
      let next = (epoch() + conf.interval).min(deadline)
      while epoch() < next {
        @async.sleep(((next - epoch()).max(0.0) * 1000.0).min(60000.0).to_int())
      }
    }
  })
  let interrupted = result is None
  @async.protect_from_cancel(() => {
    let now = epoch()
    fields(state)["status"] = Json(
      if interrupted {
        "interrupted"
      } else {
        "passed"
      },
    )
    fields(state)["completed_at_epoch"] = Json(now)
    fields(state)["elapsed_hours"] = Json((now - started) / 3600.0)
    publish(conf.output + "/state.json", state)
    println(state.stringify(indent=2))
  })
  if interrupted {
    @env.exit(130)
  }
}
