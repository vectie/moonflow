///|
let artifact_guards : Array[String] = [
  "@fs.exists(artifact_path)", "@fs.realpath(@moonflow.normalize_workspace_path(workspace))",
  "@fs.realpath(artifact_path)", "@moonflow.path_is_within_workspace(root, canonical_artifact)",
]

///|
fn Boundary::guards(self : Boundary, src : Source) -> Unit {
  let raw = src.raw
  let re = self.re
  if raw.to_lower().contains("\"succeeded\"") {
    src.flag(
      re["BYPASS"],
      "REV001",
      "adapter success can reach acceptance instead of Review",
    )
  }
  src.each(re["STATUS"], (line, pos, _) => {
    let prefix = raw[(pos - 4000).max(0):pos]
    if prefix.rev_find("ItemAccepted =>").unwrap_or(-1) <=
      prefix
      .rev_find("\"succeeded\" =>")
      .unwrap_or(-1)
      .max(prefix.rev_find("Succeeded =>").unwrap_or(-1)) {
      src.issue(
        line, "REV002", "terminal acceptance assignment is not guarded by ItemAccepted review handling",
      )
    }
  })
  if name(src.path) == "acceptance_review.mbt" &&
    re["REVIEW"].match_(raw[:]) is Some(_) {
    let guards = [
      "require_review_identity(\"result_id\"", "require_review_identity(\n    \"attempt_id\"",
      "require_review_identity(\n    \"output_digest\"", "receipt.criteria[index].criterion != item.acceptance_criteria[index]",
      "item.artifacts.contains(evidence)", "item.status != Review",
    ]
    if guards.any(anchor => !raw.contains(anchor)) {
      src.issue(
        src.line(raw.find("acceptance_review_event").unwrap()),
        "REV003",
        "acceptance review lacks exact identity/criteria/evidence/status guards",
      )
    }
  }
  if src.index != 2 && re["AUTH"].match_(raw[:]) is Some(m) {
    src.issue(
      src.line(m.before().length()),
      "AUTH001",
      "FLOW-2 must not upgrade a bare authority string into an attestation",
    )
  }
  if raw.find("applied_events.push(event)") is Some(pos) {
    let prefix = raw[:pos]
    if !prefix.contains("previous.event_id == event.event_id") ||
      !prefix.contains("previous == event") {
      src.issue(
        src.line(pos),
        "IDEM001",
        "event application appends without exact-duplicate/content-conflict guard",
      )
    }
  }
  if name(src.path) == "boundary.mbt" &&
    [
      "workspace_root.has_prefix(\"/\")", "candidate.has_prefix(\"/\")", "path.has_prefix(root + \"/\")",
      "value.has_prefix(\"/\")", "segment == \"..\"", "segment == \"\"",
    ].any(anchor => !raw.contains(anchor)) {
    src.issue(
      1, "PATH001", "workspace/artifact lexical containment guards are incomplete",
    )
  }
  if src.path == "cmd/main/main.mbt" &&
    raw.find("validate_artifact_ref") is Some(pos) &&
    artifact_guards.any(anchor => !raw.contains(anchor)) {
    src.issue(
      src.line(pos),
      "PATH002",
      "native CLI existence/realpath containment guards are incomplete",
    )
  }
}

///|
fn Boundary::identifiers(self : Boundary, src : Source) -> Unit {
  let re = self.re
  let i = src.index
  if i < 3 {
    src.flag(
      re["LATER_RUNTIME"],
      "SCOPE001",
      "closed-loop contract symbol belongs to a later work order",
    )
  }
  src.each(re["DECLARED_IDENTIFIER"], (line, _, m) => {
    let id = match m.get(1) {
      Some(f) => f
      None => m.get(2).unwrap()
    }
    let quoted = "'" + id.to_owned() + "'"
    fn reject(key : String, rule : String, reason : String) -> Unit {
      if re[key].match_(id) is Some(_) {
        src.issue(line, rule, reason)
      }
    }
    if i < 2 && !(i == 1 && self.trusted.contains(id.to_owned())) {
      reject(
        "FLOW4B_PLUS_IDENTIFIER",
        "FLOW4B001",
        "later-work-order capability identifier " +
        quoted +
        " is forbidden in production",
      )
    } else if i == 2 {
      reject(
        "FLOW5A_LATER_IDENTIFIER",
        "FLOW5A001",
        "effect, coordination, or later-phase identifier " +
        quoted +
        " is forbidden in FLOW-5A",
      )
      reject(
        "FLOW5A_BYPASS_IDENTIFIER",
        "FLOW5A002",
        "review or authority bypass identifier " + quoted + " is forbidden",
      )
      reject(
        "FLOW5A_DUPLICATION_IDENTIFIER",
        "FLOW5A003",
        "contract or storage duplication identifier " + quoted + " is forbidden",
      )
    } else if i == 3 {
      reject(
        "FLOW6A_FORBIDDEN_IDENTIFIER",
        "FLOW6A001",
        "concrete effect or bypass identifier " + quoted + " is forbidden",
      )
      reject(
        "FLOW6A_DUPLICATION_IDENTIFIER",
        "FLOW6A003",
        "accepted contract/storage/governance duplication " +
        quoted +
        " is forbidden",
      )
      reject(
        "FLOW6A_LATER_IDENTIFIER",
        "FLOW6A004",
        "later-phase identifier " + quoted + " is forbidden in FLOW-6A",
      )
    } else if i == 5 {
      reject(
        "FLOW7A_FORBIDDEN_IDENTIFIER",
        "FLOW7A001",
        "active shortcut or concrete runtime identifier " +
        quoted +
        " is forbidden",
      )
      reject(
        "FLOW7A_DUPLICATION_IDENTIFIER",
        "FLOW7A002",
        "accepted contract/storage/governance/effect duplication " +
        quoted +
        " is forbidden",
      )
    }
  })
  if i < 2 {
    src.flag(
      re["FLOW4B_PLUS_CALL"],
      "FLOW4B001",
      "later-work-order provider/effect call is forbidden in production",
    )
  }
  if i == 2 {
    for n, row in src.lines {
      if !row.trim_start().has_prefix("package ") &&
        !row.contains("\"vectie/moonflow/") &&
        re["FLOW5A_FORBIDDEN_VOCABULARY"].match_(row) is Some(_) {
        src.issue(
          n + 1,
          "FLOW5A004",
          "forbidden product, domain, or pack vocabulary in FLOW-5A",
        )
      }
    }
  }
  if i == 3 {
    src.flag(
      re["FLOW6A_EFFECT_CALL"],
      "FLOW6A001",
      "production FLOW-6A must not invoke an effect port",
    )
  }
  if i == 5 {
    src.flag(
      re["FLOW7A_AMBIENT_CALL"],
      "FLOW7A003",
      "ambient time, randomness, environment, or sleep is forbidden in FLOW-7A",
    )
    src.flag(
      re["FLOW7A_EFFECT_CALL"],
      "FLOW7A004",
      "production FLOW-7A must not invoke dispatcher, outbox, provider, client, or adapter operations",
    )
  }
  if i == 0 && src.path.has_suffix(".mbti") {
    src.flag(
      re["FLOW4_PLUS_PUBLIC"],
      "SCOPE002",
      "FLOW-4+ public contract is forbidden in the FLOW-3 interface",
    )
    src.flag(
      re["PUBLIC_SIDE_EFFECT_METHOD"],
      "API002",
      "FLOW-3 public interface exposes a state-changing operation",
    )
  }
}

///|
fn serialized(path : String) -> Bool {
  [".json", ".yaml", ".yml", ".toml"].any(ext => path.has_suffix(ext))
}

///|
fn Boundary::records(self : Boundary, src : Source) -> Unit {
  let re = self.re["CREDENTIAL_VALUE"]
  fn visit(node : Json, prefix : String) -> Unit {
    match node {
      Object(props) =>
        for key, value in props {
          let location = prefix + "." + key
          if [
              "password", "passwd", "api_key", "access_key", "access_token", "secret",
              "token", "private_key",
            ].contains(key.to_lower()) {
            src.issue(
              1,
              "SEC001",
              "credential/secret-like serialized field at " + location,
            )
          }
          if value is String(s) && re.match_(s[:]) is Some(_) {
            src.issue(
              1,
              "SEC002",
              "credential-shaped serialized value at " + location,
            )
          }
          visit(value, location)
        }
      Array(items) =>
        for i, item in items {
          visit(item, prefix + "[" + i.to_string() + "]")
        }
      _ => ()
    }
  }
  let doc = if src.path.has_suffix(".json") {
    Some(@json.parse(src.raw)) catch {
      _ => None
    }
  } else {
    None
  }
  match doc {
    Some(Null) | None =>
      src.flag(re, "SEC002", "credential-shaped material in serialized fixture")
    Some(value) => visit(value, "$")
  }
}

///|
fn Boundary::scan(
  self : Boundary,
  path : String,
  raw : String,
) -> Array[Finding] raise {
  let src : Source = {
    path,
    raw,
    index: self.surfaces.get(path).unwrap_or(-1),
    lines: raw.split("\n").collect(),
    findings: [],
  }
  if ["moon.mod", "moon.pkg"].contains(name(path)) {
    src.each(self.re["MANIFEST"], (line, _, m) => {
      let dep = m.get(1).unwrap()
      if self.re["FORBIDDEN_ID"].match_(dep) is Some(_) ||
        self.re["PACK_DEP"].match_(dep) is Some(_) {
        src.issue(
          line,
          "DEP001",
          "forbidden production dependency/import '" + dep.to_owned() + "'",
        )
      }
    })
  } else if serialized(path) {
    self.records(src)
  } else if path.has_suffix(".mbt") || path.has_suffix(".mbti") {
    self.vocabulary(src)
    self.durability(src)
    self.guards(src)
    self.scope(src)
    self.identifiers(src)
  }
  Set(src.findings).iter().collect()
}
