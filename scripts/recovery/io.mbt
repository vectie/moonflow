///|
fn check(ok : Bool, reason : String) -> Unit raise {
  if !ok {
    fail(reason)
  }
}

///|
fn fields(data : Json) -> Map[String, Json] raise {
  guard data is Object(m) else { fail("expected an object") }
  m
}

///|
fn get(data : Json, key : String) -> Json raise {
  guard fields(data).get(key) is Some(value) else { fail("missing " + key) }
  value
}

///|
fn text(data : Json, key : String) -> String raise {
  guard get(data, key) is String(value) else { fail("expected text " + key) }
  value
}

///|
fn list(data : Json, key : String) -> Array[Json] raise {
  guard get(data, key) is Array(items) else { fail("expected array " + key) }
  items
}

///|
fn first(data : Json, key : String) -> Json raise {
  guard list(data, key).get(0) is Some(value) else { fail("empty " + key) }
  value
}

///|
fn option(args : Array[String], key : String) -> String raise {
  for i, value in args {
    if value == key && i + 1 < args.length() {
      return args[i + 1]
    }
  }
  fail("missing " + key)
}

///|
fn digest(data : Bytes) -> String {
  "sha256:" + @crypto.bytes_to_hex_string(@crypto.sha256(data))
}

///|
async fn read(path : String) -> Json {
  @json.parse(@fs.read_file(path).text(), reject_duplicate_keys=true)
}

///|
async fn create(path : String, content : String) -> Unit {
  guard path.rev_split_once("/") is Some((dir, _)) else {
    fail("no parent directory")
  }
  @fs.mkdir(dir, recursive=true, allow_exist=true, permission=0o700)
  @fs.write_file(path, content, permission=0o600, create_mode=CreateNew)
}

///|
async fn write(path : String, data : Json) -> Unit {
  create(path, data.stringify(indent=2) + "\n")
}

///|
fn qualification_root() -> String raise {
  if @env.get_env_var("MOONFLOW_HARNESS_ROOT") is Some(dir) {
    return dir
  }
  guard @env.get_env_var("HOME") is Some(home) else { fail("HOME is missing") }
  home + "/moonsuite/qualification"
}

///|
async fn fresh(name : String) -> String {
  let dir = qualification_root() + "/harness-work"
  @fs.mkdir(dir, recursive=true, allow_exist=true, permission=0o700)
  let root = @fs.realpath(dir) +
    "/" +
    name +
    "-" +
    @env.now().to_string() +
    "-" +
    @crypto.bytes_to_hex_string(@env.rand(8).unwrap())
  @fs.mkdir(root, permission=0o700)
  root
}

///|
fn relative(root : String, reference : String) -> String raise {
  check(
    !reference.contains("\\") &&
    !reference.split("/").any(part => part == "" || part == "." || part == ".."),
    "invalid fixture reference",
  )
  root + "/" + reference
}

///|
/// Bounded revisions reuse the draft and product output slots. The runtime
/// snapshots each attempt separately before a subsequent attempt begins.
async fn publish(path : String, data : Json) -> Unit {
  let temporary = path + ".pending"
  write(temporary, data)
  @fs.rename(temporary, path, replace=true)
}
