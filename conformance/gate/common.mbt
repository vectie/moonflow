///|
fn fields(doc : Json) -> Map[String, Json] raise {
  guard doc is Object(values) else { fail("expected object") }
  values
}

///|
fn child(doc : Json, key : String) -> Json raise {
  guard fields(doc).get(key) is Some(value) else { fail("missing " + key) }
  value
}

///|
fn text(doc : Json, key : String) -> String raise {
  guard child(doc, key) is String(s) else { fail("expected text " + key) }
  s
}

///|
fn list(doc : Json, key : String) -> Array[String] raise {
  @json.from_json(child(doc, key))
}

///|
async fn load(path : String) -> Json {
  @json.parse(@fs.read_file(path).text(), reject_duplicate_keys=true)
}

///|
fn digest(data : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(data))
}

///|
async fn hash(file : String) -> String {
  if @fs.exists(file) && @fs.kind(file) is Regular {
    digest(@fs.read_file(file).binary())
  } else {
    "missing"
  }
}

///|
async fn inventory(
  prefix : String,
  skip : Array[String],
  paths : Array[String],
) -> Unit {
  for
    entry in @fs.readdir(
      if prefix == "" {
        "."
      } else {
        prefix
      },
      include_hidden=true,
    ) {
    if entry == "." || entry == ".." || skip.contains(entry) {
      continue
    }
    let path = prefix + entry
    match @fs.kind(path, follow_symlink=false) {
      Directory => inventory(path + "/", skip, paths)
      Regular => paths.push(path)
      SymLink =>
        if @fs.exists(path) && @fs.kind(path) is Regular {
          paths.push(path)
        }
      _ => ()
    }
  }
}

///|
fn tests(path : String) -> Bool {
  path.has_suffix("_test.mbt") || path.has_suffix("_wbtest.mbt")
}

///|
fn sorted(values : Array[String]) -> Array[String] {
  values.sort_by((a, b) => a[:].lexical_compare(b[:]))
  values
}

///|
fn name(path : String) -> String {
  path.split("/").to_array().last().unwrap().to_owned()
}

///|
fn extract(
  pattern : @regexp.Regexp,
  input : StringView,
  index~ : Int32 = 1,
) -> Array[String] {
  let found = []
  let mut rest = input
  while pattern.match_(rest) is Some(result) {
    if result.get(index) is Some(value) {
      found.push(value.to_owned())
    }
    if result.after().length() >= rest.length() {
      break
    }
    rest = result.after()
  }
  found
}

///|
async fn report(errors : Array[String], prefix : String) -> Unit {
  if !errors.is_empty() {
    for error in errors {
      @stdio.stderr.write(prefix + error + "\n")
    }
    @env.exit(1)
  }
}

///|
async fn main {
  let args = @env.args()[1:].to_owned()
  match args {
    ["package-graph", .. other] => package_graph(other.to_owned())
    [] | ["scan"] => audit("scan")
    ["fixture-test"] | ["self-test"] => audit(args[0])
    _ => fail("expected package-graph, scan, fixture-test, or self-test")
  }
}
