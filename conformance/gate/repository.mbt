///|
async fn Boundary::hashes(self : Boundary, found : Array[Finding]) -> Unit {
  fn check(
    path : String,
    expected : String,
    actual : String,
    rule : String,
    label : String,
  ) {
    if actual != expected {
      found.push({
        path,
        line: 1,
        rule,
        reason: label + ": expected " + expected + ", got " + actual,
        symbol: None,
      })
    }
  }
  for
    entry in [
      ("runtime_files", "SRC001", "runtime source"),
      ("manifest_files", "SRC001", "module/package manifest"),
      ("interface_files", "API001", "public-interface"),
      ("fixture_files", "GOLD001", "v2 fixture/golden"),
    ] {
    let records = child(self.doc, entry.0)
    let label = match entry.0 {
      "runtime_files" => "frozen production runtime source drift"
      "interface_files" => "generated public-interface drift"
      _ => "frozen " + entry.2 + " drift"
    }
    for path in fields(records).keys() {
      check(path, text(records, path), hash(path), entry.1, label)
    }
  }
  let rules = [
    ["SRC003", "TEST001", "SRC003", "API003"],
    ["SRC004", "TEST002", "SRC004", "API004"],
    ["SRC006", "TEST003", "SRC006", "API005"],
    ["SRC007", "TEST004", "SRC007", "API007"],
    ["SRC010", "TEST005", "SRC010", "API010"],
    ["SRC009", "TEST005", "SRC009", "API009"],
  ]
  let inventory = StringBuilder()
  for i, section in sections {
    let config = child(self.doc, section)
    for
      j, key in [
        "production_files", "test_files", "manifest_files", "interface_files",
      ] {
      let records = child(config, key)
      let kind = match j {
        0 => "production source"
        1 =>
          if i == 2 || i == 3 || i == 5 {
            "test/conformance"
          } else {
            "test source"
          }
        2 => "package manifest"
        _ => "public-interface"
      }
      for path in sorted(fields(records).keys().collect()) {
        let expected = text(records, path)
        check(
          path,
          expected,
          hash(path),
          rules[i][j],
          "approved " + phases[i] + " " + kind + " drift",
        )
        if i == 5 {
          inventory.write_string(path + "\u{0}" + expected + "\n")
        }
      }
    }
  }
  check(
    "conformance/boundary-rules.json",
    text(child(self.doc, sections[5]), "inventory_digest"),
    digest(@utf8.encode(inventory.to_string())),
    "API009",
    "FLOW-7A inventory digest mismatch",
  )
}

///|
async fn Boundary::repository(
  self : Boundary,
  errors : Array[String],
) -> String {
  let found = []
  self.hashes(found)
  let files = []
  inventory(
    "",
    [
      ".git", ".mooncakes", ".moonagent", ".moonsuite", "_build", "target", "__pycache__",
    ],
    files,
  )
  let fixtures = Set([])
  for item in cases(self.doc, "self_tests") {
    if fields(item).get("exclude_from_repository") != Some(Json(false)) {
      fixtures.insert(text(item, "fixture"))
    }
  }
  let allow = Set(list(self.doc, "term_path_allowlist"))
  let storage = fields(child(child(self.doc, sections[1]), "production_files"))
  let mut sources = 0
  let mut serialized_count = 0
  for path in files {
    let production = path.has_suffix(".mbt") &&
      !tests(path) &&
      !fixtures.contains(path)
    if production {
      sources += 1
      if !self.approved.contains(path) {
        found.push({
          path,
          line: 1,
          rule: "SRC002",
          reason: "new production MoonBit source is outside the FLOW-2 frozen baseline",
          symbol: None,
        })
      }
    }
    if (path.has_suffix(".c") || path.has_suffix(".h")) &&
      !storage.contains(path) {
      found.push({
        path,
        line: 1,
        rule: "SRC005",
        reason: "new production C source is outside the exact FLOW-4A storage surface",
        symbol: None,
      })
    }
    if serialized(path) {
      serialized_count += 1
    }
    if path == "cmd/main/main.mbt" {
      let raw = @fs.read_file(path).text()
      if artifact_guards.any(anchor => !raw.contains(anchor)) {
        found.push({
          path,
          line: 68,
          rule: "PATH002",
          reason: "native CLI existence/realpath containment guards are incomplete",
          symbol: None,
        })
      }
    }
    if fixtures.contains(path) || allow.contains(path) {
      continue
    }
    if production ||
      path.has_suffix(".mbti") ||
      serialized(path) ||
      ["moon.mod", "moon.pkg"].contains(name(path)) {
      for finding in self.scan(path, @fs.read_file(path).text()) {
        found.push(finding)
      }
    }
  }
  let unique = Set(found).iter().collect()
  unique.sort_by((a, b) => {
    if a.path != b.path {
      a.path.lexical_compare(b.path)
    } else if a.line != b.line {
      a.line.compare(b.line)
    } else if a.rule != b.rule {
      a.rule.lexical_compare(b.rule)
    } else {
      a.reason.lexical_compare(b.reason)
    }
  })
  for item in unique {
    errors.push(item.render())
  }
  let summary = [
    fields(child(self.doc, "runtime_files")).length().to_string() +
    " frozen production sources",
  ]
  for i, section in sections {
    if i == 4 {
      continue
    }
    summary.push(
      fields(child(child(self.doc, section), "production_files"))
      .length()
      .to_string() +
      " approved " +
      phases[i] +
      " sources",
    )
  }
  summary.push(sources.to_string() + " total production sources")
  summary.push(serialized_count.to_string() + " serialized files")
  "FLOW-7A boundary scan: PASS (" + summary.join("; ") + ")"
}

///|
async fn audit(mode : String) -> Unit {
  let scanner = read_boundary()
  let errors = []
  if mode == "scan" {
    let summary = scanner.repository(errors)
    if !errors.is_empty() {
      errors.push(
        "FLOW-7A boundary scan: FAIL (" +
        errors.length().to_string() +
        " findings)",
      )
    }
    report(errors, "")
    println(summary)
  } else {
    let full = mode == "self-test"
    let summary = scanner.verify(full, errors)
    if full {
      let real = []
      ignore(scanner.repository(real))
      if !real.is_empty() {
        errors.push("real repository scan produced findings during self-test")
        for error in real {
          errors.push(error)
        }
      }
    }
    report(errors, "SELFTEST: ")
    println(summary)
  }
}
