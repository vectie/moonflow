///|
fn keys_for_phase(value : String) -> Int32 raise {
  for i, key in ["flow3", "flow4a", "flow5a", "flow6a", "flow6c_v2", "flow7a"] {
    if value == key || value == "all_" + key + "_public" {
      return i
    }
  }
  fail("unknown phase " + value)
}

///|
fn cases(doc : Json, key : String) -> Array[Json] raise {
  guard child(doc, key) is Array(items) else { fail("invalid " + key) }
  items
}

///|
fn observed(findings : Array[Finding], i : Int32) -> Array[String] {
  findings.filter(f => f.rule == scope_rules[i]).filter_map(f => f.symbol)
}

///|
fn Boundary::sample(
  self : Boundary,
  fixture : Json,
  raw : String,
) -> String raise {
  if fields(fixture).get("mechanical_symbols") is Some(String(key)) {
    return sorted(self.symbols[keys_for_phase(key)].iter().collect()).join("\n")
  }
  raw
}

///|
fn Boundary::coverage(
  self : Boundary,
  fixture : String,
  i : Int32,
  found : Array[Finding],
  errors : Array[String],
) -> Unit {
  let actual = observed(found, i)
  let expected = self.symbols[i]
  if actual.length() != expected.length() || Set(actual) != expected {
    let missing = expected.iter().filter(id => !actual.contains(id)).collect()
    errors.push(
      fixture +
      ": expected " +
      expected.length().to_string() +
      " " +
      scope_rules[i] +
      " symbols, observed " +
      actual.length().to_string() +
      ", missing " +
      missing.join(", "),
    )
  }
}

///|
async fn Boundary::verify(
  self : Boundary,
  full : Bool,
  errors : Array[String],
) -> String {
  let negative = cases(self.doc, "self_tests")
  let clean = if full { cases(self.doc, "clean_self_tests") } else { [] }
  let approved = Array::make(6, 0)
  let proved : Array[Set[String]] = Array::makei(6, _ => Set([]))
  let covered = Set([])
  for item in negative {
    let fixture = text(item, "fixture")
    let path = text(item, "virtual_path")
    let rule = text(item, "rule")
    let raw = @fs.read_file(fixture).binary()
    let mut found = []
    let rules = Set([])
    if rule == "SRC002" {
      if !self.approved.contains(path) {
        rules.insert(rule)
      }
    } else if ["SRC001", "API001", "GOLD001"].contains(rule) {
      let section = match rule {
        "SRC001" => "runtime_files"
        "API001" => "interface_files"
        _ => "fixture_files"
      }
      if digest(raw) != text(child(self.doc, section), path) {
        rules.insert(rule)
      }
    } else {
      found = self.scan(path, self.sample(item, @utf8.decode(raw)))
      for f in found {
        rules.insert(f.rule)
      }
    }
    if !rules.contains(rule) {
      errors.push(fixture + ": expected " + rule + ", observed " + repr(rules))
    } else {
      covered.insert(rule)
    }
    if fields(item).get("scope_symbols") is Some(String(key)) {
      let i = keys_for_phase(key)
      self.coverage(fixture, i, found, errors)
      for symbol in self.symbols[i] {
        if observed(self.scan(path, symbol), i) != [symbol] {
          errors.push(
            fixture +
            ": individual " +
            scope_rules[i] +
            " proof failed for " +
            symbol,
          )
        } else {
          proved[i].insert(symbol)
        }
      }
    }
  }
  for item in clean {
    let fixture = text(item, "fixture")
    let raw = @fs.read_file(fixture).text()
    for issue in self.scan(text(item, "virtual_path"), raw) {
      errors.push(
        fixture + ": expected no findings, observed " + issue.render(),
      )
    }
    if fields(item).get("outside_virtual_path") is Some(String(path)) {
      let i = if fields(item).get("scope_contract") is Some(String(key)) {
        keys_for_phase(key)
      } else {
        0
      }
      approved[i] += 1
      self.coverage(fixture, i, self.scan(path, self.sample(item, raw)), errors)
    }
  }
  let summary = [
    negative.length().to_string() + " negative fixtures",
    "rules " + sorted(covered.iter().collect()).join(", "),
    clean.length().to_string() + " clean fixtures",
  ]
  for i, label in phases {
    summary.push(
      approved[i].to_string() +
      " approved " +
      label +
      " clean surface with " +
      self.symbols[i].length().to_string() +
      " symbols",
    )
  }
  for i, label in phases {
    if proved[i] != self.symbols[i] {
      errors.push("incomplete " + label + " symbol coverage")
    }
    summary.push(
      proved[i].length().to_string() +
      "/" +
      self.symbols[i].length().to_string() +
      " " +
      label +
      " public symbols individually covered",
    )
  }
  summary.push(
    if full {
      "real allowlisted data clean"
    } else {
      "frozen scanner fixtures verified"
    },
  )
  "FLOW-7A scanner self-test: PASS (" + summary.join("; ") + ")"
}
