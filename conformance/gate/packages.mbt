///|
const PREFIX : String = "vectie/moonflow/"

///|
const INTERNAL : String = "vectie/moonflow/closed_loop/orchestration/internal/"

///|
async fn imports(path : String) -> Set[String] {
  let blocks = extract(
    @regexp.compile("\\bimport\\s*\\{(.*?)\\}", flags="s"),
    @fs.read_file(path).text(),
  )
  let result = Set([])
  let quoted = @regexp.compile("\"([^\"]+)\"")
  for block in blocks {
    for item in extract(quoted, block) {
      result.insert(item)
    }
  }
  result
}

///|
fn find_cycle(
  edges : Map[String, Array[String]],
  errors : Array[String],
) -> Unit {
  let active = []
  let done = Set([])
  fn visit(id : String) -> Bool {
    if active.search(id) is Some(i) {
      errors.push(
        "package cycle: " + active[i:].to_owned().join(" -> ") + " -> " + id,
      )
      return true
    }
    if done.contains(id) {
      return false
    }
    active.push(id)
    for target in edges.get(id).unwrap_or([]) {
      if visit(target) {
        return true
      }
    }
    ignore(active.pop())
    done.insert(id)
    false
  }
  for id in sorted(edges.keys().collect()) {
    if visit(id) {
      break
    }
  }
}

///|
async fn anchors(
  entries : Json,
  reason : String,
  errors : Array[String],
) -> String {
  let out = StringBuilder()
  for path, expected in fields(entries) {
    let actual = hash(path)
    if Json(actual) != expected {
      errors.push(
        reason +
        " " +
        path +
        ": expected " +
        text(entries, path) +
        ", got " +
        actual,
      )
    }
    if actual != "missing" && reason.has_prefix("Phase1B3") {
      out.write_string(@fs.read_file(path).text())
    }
  }
  out.to_string()
}

///|
async fn corpus(errors : Array[String]) -> Unit {
  let doc = load("conformance/phase1b3-semantic-compatibility.json")
  if text(doc, "status") != "source_anchor_only_provisional" {
    errors.push("Phase1B3 semantic evidence must remain explicitly provisional")
  }
  if text(child(doc, "audit_disposition"), "p2_1") !=
    "pending_materialized_runtime_outputs" {
    errors.push("Phase1B3 semantic evidence must keep P2-1 pending")
  }
  let contents = anchors(
    child(doc, "semantic_anchors"),
    "Phase1B3 semantic anchor drift",
    errors,
  )
  for key in list(doc, "required_runtime_assertions") {
    if !contents.contains("test \"" + key + "\"") {
      errors.push("Phase1B3 runtime assertion missing: " + key)
    }
  }
  for token in list(doc, "required_semantic_tokens") {
    if !contents.contains(token) {
      errors.push("Phase1B3 semantic token missing: " + token)
    }
  }
  if Set(list(doc, "terminal_outcomes")) !=
    Set([
      "CancelledBeforeEffectIntentV2", "SucceededV2", "CancelledAfterReconciledNotAppliedV2",
      "FailedNonRetryableV2", "FailedRetryExhaustedV2", "FailedCancellationStoppedRetryV2",
    ]) {
    errors.push("Phase1B3 six-outcome corpus is incomplete")
  }
}

///|
async fn facade(doc : Json, errors : Array[String]) -> Unit {
  let source = @fs.read_file(text(doc, "path")).text()
  let types = Set(list(doc, "allowed_types"))
  let functions = Set(list(doc, "allowed_functions"))
  let methods = Set(list(doc, "allowed_methods"))
  let found_types = Set([])
  let found_functions = Set([])
  let found_methods = Set([])
  let base = []
  let additions = []
  let type_re = @regexp.compile(
    "^pub(?:\\(all\\))? (?:struct|enum) (\\w+)",
    flags="m",
  )
  let function_re = @regexp.compile("^pub fn(?:\\[[^\\]]+\\])? (\\w+)\\(")
  let method_re = @regexp.compile("^pub fn (\\w+::\\w+)\\(")
  for block in source.split("\n\n") {
    let added = if type_re.match_(block) is Some(hit) &&
      hit.get(1) is Some(v) &&
      types.contains(v.to_owned()) {
      found_types.insert(v.to_owned())
      true
    } else {
      false
    }
    for raw in block.split("\n") {
      let line = raw.trim_end().to_owned()
      if line.is_empty() {
        continue
      }
      if added {
        additions.push(line)
      } else if function_re.match_(line) is Some(hit) &&
        hit.get(1) is Some(v) &&
        functions.contains(v.to_owned()) {
        found_functions.insert(v.to_owned())
        additions.push(line)
      } else if method_re.match_(line) is Some(hit) &&
        hit.get(1) is Some(v) &&
        methods.contains(v.to_owned()) {
        found_methods.insert(v.to_owned())
        additions.push(line)
      } else {
        base.push(line)
      }
    }
  }
  for
    pair in [
      (
        base, "phase1b3_semantic_lines_sha256", "facade Phase1B3 interface mutation/removal",
      ),
      (
        additions, "allowed_additions_sha256", "facade Phase1C-B additions differ from allowlist",
      ),
    ] {
    let actual = digest(@utf8.encode(pair.0.join("\n") + "\n"))
    let expected = text(doc, pair.1)
    if actual != expected {
      errors.push(pair.2 + ": expected " + expected + ", got " + actual)
    }
  }
  if types != found_types ||
    functions != found_functions ||
    methods != found_methods {
    errors.push("facade Phase1C-B additive symbol set differs from allowlist")
  }
}

///|
fn private_imports(
  importer : String,
  found : Set[String],
  allowed : Set[String],
  errors : Array[String],
) -> Unit {
  for dep in sorted(found.iter().collect()) {
    if dep.has_prefix(INTERNAL) && !allowed.contains(importer) {
      errors.push("first-party package " + importer + " imports private " + dep)
    }
  }
}

///|
async fn loc(path : String) -> Int32 {
  let raw = @fs.read_file(path).text()
  let lines = raw.split("\n").count()
  if raw.has_suffix("\n") || raw == "" {
    lines - 1
  } else {
    lines
  }
}

///|
fn repr(found : Set[String]) -> String {
  "[" + sorted(found.iter().collect()).map(s => "'" + s + "'").join(", ") + "]"
}

///|
async fn package_graph(args : Array[String]) -> Unit {
  let doc = load("conformance/phase1c-a-package-graph.json")
  let allowed = Set(list(doc, "allowed_internal_importers"))
  let errors = []
  if args is ["--probe-private-import-manifest", file] {
    private_imports(
      PREFIX + "conformance/compile_fail_probe",
      imports(file),
      allowed,
      errors,
    )
    report(errors, "PHASE1C_GRAPH: FAIL: ")
    println("PHASE1C_GRAPH: PASS: private import probe contained")
    return
  }
  if !args.is_empty() {
    @env.exit(2)
  }
  let rules = child(
    load("conformance/boundary-rules.json"),
    "flow7a_orchestration",
  )
  let configured = fields(child(doc, "packages"))
  let root = text(doc, "facade")
  let folder = text(configured[root], "path") + "/"
  let forbidden = list(doc, "forbidden_import_fragments").map(s => s.to_lower())
  let paths = []
  inventory(
    "",
    ["_build", "vendor", "node_modules", ".mooncakes", ".git"],
    paths,
  )
  paths.sort()
  let discovered = Map([])
  let mut count = 0
  let package_edges = Map([])
  for path in paths {
    if name(path) != "moon.pkg" {
      continue
    }
    let prefix = path[:path.length() - 8].to_owned()
    let id = PREFIX +
      (if prefix == "" { "." } else { prefix[:prefix.length() - 1].to_owned() })
    let found = imports(path)
    private_imports(id, found, allowed, errors)
    if !path.has_prefix("closed_loop/orchestration/") {
      continue
    }
    discovered[id] = prefix
    let expected = if configured.get(id) is Some(spec) {
      Set(list(spec, "imports"))
    } else {
      Set([])
    }
    if found != expected {
      errors.push(
        id +
        " imports differ: expected " +
        repr(expected) +
        ", got " +
        repr(found),
      )
    }
    for dep in found {
      if forbidden.any(s => dep.to_lower().contains(s)) {
        errors.push(id + " has forbidden import " + dep)
      }
    }
    if id != root && found.contains(root) {
      errors.push("implementation package " + id + " imports the facade")
    }
    let edges = sorted(
      found.iter().filter(dep => configured.contains(dep)).collect(),
    )
    count += edges.length()
    package_edges[id] = edges
  }
  let missing = sorted(
    configured.keys().filter(id => !discovered.contains(id)).collect(),
  )
  let extra = sorted(
    discovered.keys().filter(id => !configured.contains(id)).collect(),
  )
  if !missing.is_empty() {
    errors.push("configured packages missing manifests: " + missing.join(", "))
  }
  if !extra.is_empty() {
    errors.push("unregistered discovered packages: " + extra.join(", "))
  }
  find_cycle(package_edges, errors)
  let result = child(doc, "result")
  let measured : Map[String, Int32] = { "internal_package_edges": count }
  for kind in ["facade_production", "internal_production", "internal_test"] {
    measured[kind + "_files"] = 0
    measured[kind + "_loc"] = 0
  }
  for path in paths {
    if !path.has_prefix(folder) || !path.has_suffix(".mbt") {
      continue
    }
    let kind = if path.has_prefix(folder + "internal/") {
      if tests(path) {
        "internal_test"
      } else {
        "internal_production"
      }
    } else if tests(path) || path[folder.length():].contains("/") {
      continue
    } else {
      "facade_production"
    }
    measured[kind + "_files"] += 1
    measured[kind + "_loc"] += loc(path)
  }
  for key, value in measured {
    let expected = child(result, key)
    if expected != Json(value) {
      errors.push(
        "Phase1C material-extraction metric " +
        key +
        " differs: expected " +
        expected.stringify() +
        ", got " +
        value.to_string(),
      )
    }
  }
  let mut lines = 0
  for path in list(result, "lifecycle_race_internal_production_files") {
    lines += loc(path)
  }
  let expected = child(result, "lifecycle_race_internal_production_loc")
  if Json(lines) != expected {
    errors.push(
      "Phase1C lifecycle-race extraction LOC differs: expected " +
      expected.stringify() +
      ", got " +
      lines.to_string(),
    )
  }
  if !text(result, "compile_time_reduction_claim").contains("not established") {
    errors.push("Phase1C graph must not overclaim compile-time reduction")
  }
  for id, prefix in discovered {
    for path in paths {
      if !path.has_prefix(prefix) ||
        !path.has_suffix(".mbt") ||
        path[prefix.length():].contains("/") {
        continue
      }
      let section = if tests(path) { "test" } else { "production" }
      if !fields(child(rules, section + "_files")).contains(path) {
        errors.push(
          "unregistered " + section + " source in " + id + ": " + path,
        )
      }
    }
    let manifest = prefix + "moon.pkg"
    if !fields(child(rules, "manifest_files")).contains(manifest) {
      errors.push("unregistered manifest in " + id + ": " + manifest)
    }
    let surface = prefix + "pkg.generated.mbti"
    if !fields(child(rules, "interface_files")).contains(surface) ||
      !@fs.exists(surface) {
      errors.push("unregistered or missing interface in " + id + ": " + surface)
    }
  }
  let artifacts = child(doc, "compatibility_artifacts")
  ignore(anchors(artifacts, "compatibility drift", errors))
  facade(child(doc, "facade_interface_additive_gate"), errors)
  corpus(errors)
  report(errors, "PHASE1C_GRAPH: FAIL: ")
  println(
    "PHASE1C_GRAPH: PASS (\{discovered.length()} registered packages; \{count} internal edges; \{fields(artifacts).length()} compatibility artifacts)",
  )
}
