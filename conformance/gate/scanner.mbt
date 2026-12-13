///|
let sections : Array[String] = [
  "flow3_contract", "flow4a_storage", "flow5a_governance", "flow6a_effects", "flow6c_v2_authorization",
  "flow7a_orchestration",
]

///|
let phases : Array[String] = [
  "FLOW-3", "FLOW-4A", "FLOW-5A", "FLOW-6A", "FLOW-6C V2", "FLOW-7A",
]

///|
let scope_rules : Array[String] = [
  "SCOPE001", "SCOPE003", "SCOPE005", "SCOPE007", "SCOPE011", "SCOPE009",
]

///|
struct Boundary {
  doc : Json
  re : Map[String, @regexp.Regexp]
  surfaces : Map[String, Int32]
  approved : Set[String]
  trusted : Set[String]
  symbols : Array[Set[String]]
}

///|
async fn read_boundary() -> Boundary {
  let doc = load("conformance/boundary-rules.json")
  let re = patterns()
  let approved = Set(fields(child(doc, "runtime_files")).keys().collect())
  let symbols : Array[Set[String]] = []
  let surfaces = Map([])
  for i, section in sections {
    let config = child(doc, section)
    let found = Set([])
    for path in fields(child(config, "production_files")).keys() {
      surfaces[path] = i
      approved.insert(path)
    }
    for path in fields(child(config, "interface_files")).keys() {
      surfaces[path] = i
      let source = @fs.read_file(path).text()
      for
        key in [
          "FLOW3_PUBLIC_DECLARATION", "FLOW3_PUBLIC_VALUE", "FLOW4A_PUBLIC_METHOD",
        ] {
        if i == 0 && key == "FLOW4A_PUBLIC_METHOD" {
          continue
        }
        for token in extract(re[key], source[:]) {
          if i != 4 || !symbols.any(base => base.contains(token)) {
            found.insert(token)
          }
        }
      }
    }
    if found.is_empty() {
      fail("no symbols in " + section)
    }
    symbols.push(found)
  }
  {
    doc,
    re,
    surfaces,
    approved,
    symbols,
    trusted: Set(list(child(doc, sections[1]), "trusted_registry_identifiers")),
  }
}

///|
#derive(Eq, Hash)
struct Finding {
  path : String
  line : Int32
  rule : String
  reason : String
  symbol : String?
}

///|
fn Finding::render(self : Finding) -> String {
  self.path + ":" + self.line.to_string() + ": " + self.rule + " " + self.reason
}

///|
struct Source {
  path : String
  raw : String
  index : Int32
  lines : Array[StringView]
  findings : Array[Finding]
}

///|
fn Source::issue(
  self : Source,
  line : Int32,
  rule : String,
  reason : String,
  symbol? : String,
) -> Unit {
  self.findings.push({ path: self.path, line, rule, reason, symbol, })
}

///|
fn Source::line(self : Source, offset : Int32) -> Int32 {
  self.raw[:offset].split("\n").count()
}

///|
fn Source::each(
  self : Source,
  pattern : @regexp.Regexp,
  body : (Int32, Int32, @regexp.MatchResult) -> Unit,
) -> Unit {
  let mut rest = self.raw[:]
  let mut line = 1
  while pattern.match_(rest) is Some(m) {
    let before = m.before()
    line += before.split("\n").count() - 1
    body(line, self.raw.length() - rest.length() + before.length(), m)
    line += m.get(0).unwrap().split("\n").count() - 1
    if m.after().length() >= rest.length() {
      break
    }
    rest = m.after()
  }
}

///|
fn Source::flag(
  self : Source,
  pattern : @regexp.Regexp,
  rule : String,
  reason : String,
) -> Unit {
  self.each(pattern, (line, _, _) => self.issue(line, rule, reason))
}

///|
fn Boundary::scope(self : Boundary, src : Source) -> Unit {
  let surfaces = [
    "", "storage ", "governance ", "effects ", "authorization ", "orchestration ",
  ]
  if src.index == 5 {
    return
  }
  fn record(i : Int32, line : Int32, token : String) -> Unit {
    if src.index == 3 &&
      i == 5 &&
      [
        "RetryPlanProposalV2", "RetryPlanProposalV2::decode", "retry_child_attempt_request_ref_v2",
      ].contains(token) {
      return
    }
    src.issue(
      line,
      scope_rules[i],
      phases[i] +
      " public symbol '" +
      token +
      "' is outside the exact approved " +
      surfaces[i] +
      "package surface",
      symbol=token,
    )
  }
  src.each(self.re["METHOD"], (line, _, m) => {
    let token = m.get(0).unwrap().to_owned()
    for i in (src.index + 1)..<6 {
      let allowed = self.symbols[i]
      if allowed.contains(token) {
        record(i, line, token)
      } else if token.contains("::") {
        for item in token.split("::") {
          if allowed.contains(item.to_owned()) {
            record(i, line, item.to_owned())
          }
        }
      }
    }
  })
}

///|
fn ascii_alnum(raw : String, index : Int32) -> Bool {
  if index < 0 || index >= raw.length() {
    return false
  }
  let v = raw[index].to_int()
  (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57)
}

///|
fn Boundary::vocabulary(self : Boundary, src : Source) -> Unit {
  let raw = src.raw
  let re = self.re
  src.flag(
    re["FORBIDDEN_ID"],
    "DOM001",
    "external product/domain identifier in production source or interface",
  )
  if src.index < 2 {
    src.flag(
      re["PACK_VOCABULARY"],
      "DOM002",
      "pack-owned contract vocabulary in production source or interface",
    )
  }
  if raw.to_lower().contains("product_id") || raw.to_lower().contains("pack_id") {
    src.flag(
      re["PRODUCT_BRANCH"],
      "DOM003",
      "conditional branch on product/pack identity",
    )
  }
  let seen = Set([])
  for
    key in ["DOMAIN_VOCABULARY", "DOMAIN_CAMEL", "FLOW7A_FORBIDDEN_VOCABULARY"] {
    if key == "FLOW7A_FORBIDDEN_VOCABULARY" && src.index != 5 {
      continue
    }
    src.each(re[key], (line, pos, m) => {
      let token = m.get(0).unwrap()
      let end = pos + token.length()
      if key == "DOMAIN_CAMEL" {
        if end < raw.length() &&
          raw[end].to_int() >= 97 &&
          raw[end].to_int() <= 122 {
          return
        }
      } else if ascii_alnum(raw, pos - 1) || ascii_alnum(raw, end) {
        return
      }
      if key == "FLOW7A_FORBIDDEN_VOCABULARY" {
        src.issue(
          line, "FLOW7A005", "forbidden product, domain, secret, destination, UI/CLI/v2, or later-phase vocabulary in FLOW-7A",
        )
      } else if !seen.contains(pos) {
        seen.insert(pos)
        src.issue(
          line,
          "DOM004",
          "forbidden finance or AIGC/media-production vocabulary token '" +
          token.to_owned() +
          "' in production source or interface",
        )
      }
    })
  }
  src.each(re["SECRET_FIELD"], (line, _, _) => {
    let row = src.lines[line - 1]
    if (src.index == 3 || src.index == 5) && re["FENCE"].match_(row) is Some(_) {
      return
    }
    if re["SAFE_SECRET_REF"].match_(row) is None {
      src.issue(
        line, "SEC001", "credential/secret-like field in production source",
      )
    }
  })
  src.flag(
    re["CREDENTIAL_VALUE"],
    "SEC002",
    "credential-shaped material in production source",
  )
}

///|
fn Boundary::durability(self : Boundary, src : Source) -> Unit raise {
  let ignored = Set([])
  for section in ["legacy_unversioned_records", "non_durable_records"] {
    let records = child(self.doc, section)
    for path in fields(records).keys() {
      if path == src.path || src.path.has_suffix(".mbti") {
        for item in list(records, path) {
          ignored.insert(item)
        }
      }
    }
  }
  if src.index == 4 {
    let records = child(child(self.doc, sections[4]), "non_durable_records")
    if fields(records).contains(src.path) {
      for item in list(records, src.path) {
        ignored.insert(item)
      }
    }
  }
  src.each(self.re["STRUCT"], (line, _, m) => {
    let id = m.get(1).unwrap()
    if !ignored.contains(id.to_owned()) &&
      self.re["DURABLE_NAME"].match_(id) is Some(_) &&
      self.re["VERSION"].match_(m.get(2).unwrap()) is None {
      src.issue(
        line,
        "DUR001",
        "durable-looking declaration " +
        id.to_owned() +
        " lacks an explicit version field",
      )
    }
  })
}
