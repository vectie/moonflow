///|
priv struct Operator {
  root : String
  cli : String
  timeout : Int32
}

///|
fn required(args : Array[String], name : String) -> String raise {
  guard option(args, name) is Some(value) && !value.is_empty() else {
    fail(name + " is required")
  }
  value
}

///|
async fn operator(path : String, args : Array[String]) -> Operator {
  let cli = @fs.realpath(required(args, "--cli"))
  let root = @fs.realpath(path)
  let seconds = @string.parse_double(option(args, "--timeout").unwrap_or("30"))
  guard seconds.is_finite() && seconds >= 0.1 && seconds <= 300.0 else {
    fail("timeout must be 0.1 through 300 seconds")
  }
  guard @fs.kind(root) is Directory &&
    @fs.kind(cli) is Regular &&
    @fs.can_execute(cli) else {
    fail("workspace must be a directory and cli an executable")
  }
  { root, cli, timeout: (seconds * 1000.0).to_int(), }
}

///|
fn timestamp(value : String) -> String raise {
  guard value.length() == 20 &&
    value.has_suffix("Z") &&
    !value.has_prefix("0000") &&
    (@string.FromStr::from_str(value[:19]) : @time.PlainDateTime).to_string() +
    "Z" ==
    value else {
    fail("expected UTC YYYY-MM-DDTHH:MM:SSZ")
  }
  value
}

///|
fn recorded_at(args : Array[String]) -> String raise {
  match option(args, "--recorded-at") {
    Some(value) => timestamp(value)
    None =>
      @time.PlainDateTime::from_unix_second(
        @async.now() / 1000L,
        0,
        @time.utc_offset,
      ).to_string() +
      "Z"
  }
}

///|
fn beneath(path : String, dir : String) -> Bool {
  path == dir || path.has_prefix(if dir == "/" { "/" } else { dir + "/" })
}

///|
async fn destination(
  path : String,
  root : String,
  inside~ : Bool = false,
) -> String {
  let parts = path.split("/").to_array()
  let name = parts.last().unwrap().to_owned()
  guard name != "" && name != "." && name != ".." else {
    fail("expected a new file")
  }
  let parent = if parts.length() == 1 {
    "."
  } else {
    path[:path.length() - name.length()].to_owned()
  }
  let target = @fs.realpath(parent) + "/" + name
  let store = root + "/.moonsuite"
  guard (!inside || beneath(target, root)) &&
    !beneath(target, store) &&
    (!@fs.exists(store) || !beneath(target, @fs.realpath(store))) else {
    fail("output must stay outside the canonical .moonsuite store")
  }
  guard !@fs.exists(target) &&
    (Some(@fs.kind(target, follow_symlink=false)) catch { _ => None }) is None else {
    fail("output already exists")
  }
  target
}

///|
async fn Operator::invoke(
  self : Operator,
  argv : Array[String],
) -> (Json, Bytes) {
  let output = @shell.Cmd(self.cli, argv, stdin=Binary(b"")).output(
    timeout_ms=self.timeout,
    max_output_bytes=MAX_RESPONSE,
  ) catch {
    @async.TimeoutError =>
      fail("native command timed out, inspect the run before another action")
    e => raise e
  }
  guard output.exit_code() == 0 else {
    let detail = if output.stderr() == "" {
      output.stdout()
    } else {
      output.stderr()
    }
    fail(
      "native command exited " +
      output.exit_code().to_string() +
      " " +
      detail[:detail.length().min(2000)].to_owned(),
    )
  }
  let data = output.stdout_bytes()
  let doc = load(data)
  guard doc is Object(_) else {
    fail("native command must return one JSON object")
  }
  (doc, data)
}

///|
fn projection_items(doc : Json, id : String) -> Array[Json] raise {
  guard doc
    is {
      "protocol": "moonflow.run-projection.v3",
      "run_id": String(run_id),
      "items": Array(items),
      ..
    } &&
    run_id == id &&
    !items.is_empty() &&
    json_string(get(doc, "last_sequence")).iter().all(c => c is ('0'..<='9')) else {
    fail("status is not the selected imported run projection")
  }
  items
}
