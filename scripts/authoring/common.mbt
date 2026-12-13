///|
const MAX_BYTES : Int32 = 4194304

///|
async fn read(path : String, max~ : Int32 = MAX_BYTES) -> Bytes {
  guard @fs.kind(path, follow_symlink=false) is Regular else {
    fail("expected regular file")
  }
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  let size = file.size()
  guard file.kind() is Regular && size >= 0L && size <= max.to_int64() else {
    fail("file exceeds byte bound")
  }
  let data = file.read_exactly_at(size.to_int(), position=0L)
  guard file.size() == size else { fail("input changed") }
  data
}

///|
async fn create(path : String, data : Bytes) -> Unit {
  @fs.write_file(path, data, permission=0o600, create_mode=CreateNew, sync=Full)
}

///|
fn hash(raw : Bytes) -> String {
  "sha256:" + @crypto.bytes_to_hex_string(@crypto.sha256(raw))
}

///|
fn valid_hash(value : String) -> Bool {
  value.length() == 71 &&
  value.has_prefix("sha256:") &&
  value[7:].iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
}

///|
fn load(raw : Bytes) -> Json raise {
  let input = @utf8.decode(raw)
  let mut depth = 0
  let mut quoted = false
  let mut escape = false
  for c in input {
    if escape {
      escape = false
      continue
    }
    if quoted && c.to_int() == 92 {
      escape = true
      continue
    }
    if c.to_int() == 34 {
      quoted = !quoted
      continue
    }
    if quoted {
      continue
    }
    if c.to_int() == 91 || c.to_int() == 123 {
      depth += 1
    }
    if c.to_int() == 93 || c.to_int() == 125 {
      depth -= 1
    }
    guard depth <= 256 else { fail("JSON nesting exceeds 256 levels") }
  }
  @json.parse(input, reject_duplicate_keys=true, preserve_number_repr=true)
}

///|
fn get(doc : Json, name : String) -> Json raise {
  guard doc is Object(map) && map.get(name) is Some(v) else {
    fail("missing field " + name)
  }
  v
}

///|
fn text(doc : Json, name : String) -> String raise {
  guard get(doc, name) is String(v) else { fail("expected string " + name) }
  v
}

///|
fn fields(doc : Json, n : Int32) -> Unit raise {
  guard doc is Object(map) && map.length() == n else {
    fail("missing or unexpected fields")
  }
}

///|
fn strings(doc : Json, name : String) -> Array[String] raise {
  let values : Array[String] = @json.from_json(doc)
  guard (!values.is_empty() || name == "depends_on") &&
    values.all(s => !s.trim().is_empty()) &&
    Set(values).length() == values.length() else {
    fail(name + " contains an empty, blank or duplicate entry")
  }
  values
}

///|
fn json_string(data : Json) -> String {
  data.stringify(escape_slash=false)
}

///|
// Escape non-ASCII UTF-16 units and terminal controls for portable reports.
fn ascii(value : String) -> String {
  let out = StringBuilder()
  for i in 0..<value.length() {
    let c = value[i].to_int()
    if c >= 127 {
      let hex = c.to_string(radix=16)
      out.write_string("\\u" + "0".repeat(4 - hex.length()) + hex)
    } else {
      out.write_char(c.unsafe_to_char())
    }
  }
  out.to_string()
}

///|
fn encode(data : Json) -> Bytes {
  @utf8.encode(ascii(json_string(data)) + "\n")
}

///|
fn display(data : Json) -> String {
  ascii(data.stringify(escape_slash=false, indent=2))
}

///|
fn valid_ref(path : String) -> Bool {
  @moonflow.artifact_ref_is_workspace_relative(
    path.replace_all(old="\\", new="/"),
  )
}

///|
fn validate_dag(graph : Map[String, Array[String]]) -> Unit raise {
  for id, deps in graph {
    guard deps.all(parent => graph.contains(parent)) else {
      fail("unknown dependency for " + json_string(Json(id)))
    }
  }
  let done = Set([])
  while done.length() < graph.length() {
    let count = done.length()
    for id, deps in graph {
      if deps.all(p => done.contains(p)) {
        done.insert(id)
      }
    }
    guard done.length() > count else {
      fail("dependency cycle; revise branch worksheets before merging")
    }
  }
}

///|
fn option(argv : Array[String], name : String) -> String? raise {
  guard argv.search(name) is Some(index) else { return None }
  guard index + 1 < argv.length() else { fail("missing argument for " + name) }
  ignore(argv.remove(index))
  let value = argv.remove(index)
  guard !argv.contains(name) else { fail("repeated " + name) }
  Some(value)
}
