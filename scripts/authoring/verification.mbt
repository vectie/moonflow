///|
async fn native_inputs(
  root : String,
  prefix : String,
  files : Map[String, String],
  expected : Map[String, String],
) -> Unit {
  for
    entry in @fs.readdir(
      root + "/" + prefix,
      include_hidden=true,
      include_special=true,
    ) {
    if entry == "." || entry == ".." || entry == ".git" {
      continue
    }
    let name = prefix + entry
    let file = root + "/" + name
    match @fs.kind(file, follow_symlink=false) {
      Directory => native_inputs(root, name + "/", files, expected)
      _ =>
        if entry == "moon.mod" ||
          entry == "moon.pkg" ||
          [".mbt", ".mbti", ".c", ".h"].any(ext => entry.has_suffix(ext)) {
          guard expected.get(name) is Some(wanted) else {
            fail(
              "native input set changed at " + name + " (fresh build required)",
            )
          }
          let observed = hash(read(file, max=67108864))[7:].to_owned()
          guard observed == wanted else {
            fail("native input changed at " + name + " (fresh build required)")
          }
          files[name] = observed
        }
    }
  }
}

///|
async fn retained(root : String, cli : String) -> Json {
  let raw = read(root + "/scripts/shared_table_native_inputs.json")
  guard hash(raw) ==
    "sha256:86204e39463368565e26c2c1490d365cda45ba0da333ead0a8f018bc1ec66690" else {
    fail("retained native manifest changed")
  }
  let manifest = load(raw)
  let expected : Map[String, String] = @json.from_json(
    get(manifest, "native_inputs"),
  )
  let inputs = Map([])
  native_inputs(root, "", inputs, expected)
  guard inputs == expected else {
    fail("retained source inputs missing (fresh build required)")
  }
  let actual = hash(read(cli, max=268435456))[7:].to_owned()
  guard actual == text(manifest, "cli_sha256") else {
    fail("retained executable hash changed")
  }
  {
    "cli_sha256": actual,
    "native_rebuilt": false,
    "native_source_and_config_files_identical": inputs.length(),
    "provenance_limit": get(manifest, "provenance_limit"),
  }
}

///|
priv struct Study {
  root : String
  cli : String
  mut calls : Int32
}

///|
async fn Study::invoke(
  self : Study,
  argv : Array[String],
  refuse~ : Bool = false,
) -> Json {
  let cmd = match @env.get_env_var("MOON_NATIVE_LOCK") {
    Some(lock) =>
      @shell.Cmd("flock", [lock, self.cli] + argv, stdin=Binary(b""))
    None => Cmd(self.cli, argv, stdin=Binary(b""))
  }
  let output = cmd.output(timeout_ms=60000, max_output_bytes=16777216)
  self.calls += 1
  let prefix = self.root + "/verification-log/" + self.calls.to_string()
  create(prefix + ".stdout", output.stdout_bytes())
  create(prefix + ".stderr", @utf8.encode(output.stderr()))
  create(
    prefix + ".json",
    encode({
      "argv": Json(argv),
      "exit": output.exit_code(),
      "expected_failure": refuse,
    }),
  )
  guard (output.exit_code() != 0) == refuse && output.exit_code() >= 0 else {
    fail("unexpected response for " + prefix)
  }
  if refuse {
    Json::null()
  } else {
    load(output.stdout_bytes())
  }
}

///|
const STAMP : String = "2026-07-31T00:00:00Z"

///|
async fn Study::draft(
  self : Study,
  file : String,
  name : String,
  refuse~ : Bool = false,
) -> Json {
  self.invoke(["plan", "from-form", self.root, file, name, STAMP], refuse~)
}

///|
async fn Study::prepare(
  self : Study,
  name : String,
  stamp~ : String = STAMP,
  refuse~ : Bool = false,
) -> Json {
  self.invoke(
    ["plan", "prepare", self.root, name, "catalog.json", stamp],
    refuse~,
  )
}

///|
async fn files_under(
  root : String,
  prefix : String,
  files : Map[String, String],
) -> Unit {
  for
    name in @fs.readdir(
      root + "/" + prefix,
      include_hidden=true,
      include_special=true,
    ) {
    if name == "." || name == ".." {
      continue
    }
    guard name != "events.json" else { fail("unexpected run history") }
    let path = prefix + name
    match @fs.kind(root + "/" + path, follow_symlink=false) {
      Directory => files_under(root, path + "/", files)
      Regular => files[path] = hash(read(root + "/" + path, max=16777216))
      _ => fail("unexpected non-regular file " + path)
    }
  }
}

///|
fn index_by_id(
  doc : Json,
  field~ : String = "items",
) -> Map[String, Json] raise {
  let result = Map([])
  guard get(doc, field) is Array(items) else { fail("missing items") }
  for item in items {
    let id = text(item, "work_item_id")
    guard !result.contains(id) else { fail("duplicate work item") }
    result[id] = item
  }
  result
}

///|
fn check_declarations(
  source : Json,
  form : Json,
  draft : Json,
) -> Map[String, String] raise {
  let items = index_by_id(draft)
  let originals = index_by_id(source)
  let edits = index_by_id(form, field="edits")
  let mappings : Map[String, String] = @json.from_json(
    get(form, "added_templates"),
  )
  let ids = Set([])
  let result = Map([])
  assert_eq(items.length(), 9)
  assert_eq(mappings.length(), 6)
  for id, item in items {
    let base = originals[mappings.get(id).unwrap_or(id)]
    guard base is Object(data) else { fail("unexpected source declaration") }
    for name, value in data {
      if ![
          "work_item_id", "declaration_id", "input_artifacts", "acceptance_criteria",
          "depends_on",
        ].contains(name) {
        assert_true(get(item, name) == value)
      }
    }
    for name in editable() {
      assert_true(get(item, name) == get(edits[id], name))
    }
    let declaration = text(item, "declaration_id")
    if mappings.contains(id) {
      assert_true(declaration.has_prefix("added-"))
      for _, original in originals {
        assert_true(text(original, "declaration_id") != declaration)
      }
    } else {
      assert_eq(text(base, "declaration_id"), declaration)
    }
    assert_false(ids.contains(declaration))
    ids.insert(declaration)
    result[id] = declaration
  }
  result
}

///|
// The historical retained-binary qualification and a fresh local regression
// carry different provenance. A local binary never receives the retained claim.
async fn study(cli : String, root : String, other : Array[String]) -> Unit {
  guard cli.has_prefix("/") && root.has_prefix("/") else {
    fail("expected absolute paths")
  }
  let digest = hash(read(cli, max=268435456))
  let fresh = other == ["--fresh-build"]
  if !fresh {
    guard other.is_empty() &&
      digest ==
      "sha256:e85e60dc3109a8fb5d498dcf995d866d4a55610adae2544ab64e2af8991e28c2" else {
      fail("native executable differs from the retained receipt")
    }
    guard @env.get_env_var("MOON_NATIVE_LOCK") is Some(_) else {
      fail("retained qualification requires MOON_NATIVE_LOCK")
    }
  }
  let study = Study::{ root, cli, calls: 0, }
  @fs.mkdir(root, allow_exist=false, permission=0o700)
  @fs.mkdir(root + "/requests", allow_exist=false)
  @fs.mkdir(root + "/verification-log", allow_exist=false)
  let dir = "examples/shared-table-plan/"
  let originals = Map([])
  files_under(dir, "", originals)
  for path, _ in originals {
    guard !path.contains("/") || path.has_prefix("requests/") else {
      fail("unexpected example path")
    }
    create(root + "/" + path, read(dir + path))
  }
  let bundle = "capability-source-bundle.json"
  create(root + "/" + bundle, read("examples/table-plan/" + bundle))
  originals[bundle] = hash(read(root + "/" + bundle))
  let source = load(read(root + "/source-graph.json"))
  let spec = load(read(root + "/template.json"))
  let form = expand(source, spec, read(root + "/variants.csv"))
  assert_eq(
    hash(encode(form)),
    "sha256:0882dfe1073ada361e35676a5add3cced5617c0117db61723e6f166f769cf99c",
  )
  assert_false(@fs.exists(root + "/.moonsuite"))
  create(root + "/form.json", encode(form))
  let draft = study.draft("form.json", "shared-study")
  assert_true(draft is { "preparation_dispatches": false, .. })
  assert_true(study.invoke(["plan", "inspect", root, "shared-study"]) == draft)
  let store = root + "/.moonsuite/products/moonflow"
  let path = store + "/plan-drafts/shared-study.json"
  let saved = read(path)
  assert_true(study.draft("form.json", "shared-study") == draft)
  assert_eq(read(path), saved)
  let exported = study.invoke(["plan", "export", root, "shared-study"])
  assert_true(@json.parse(text(exported, "source_graph_json")) == source)
  assert_eq(text(exported, "contract_id"), "moonflow.declared-plan-draft.v2")
  assert_true(get(exported, "added_templates") == get(form, "added_templates"))
  let ids = check_declarations(source, form, draft)
  let catalog = study.invoke(["compile-capability-catalog", root + "/" + bundle])
  create(root + "/catalog.json", encode(catalog))
  let prepared = study.prepare("shared-study")
  let graph_path = root + "/" + text(prepared, "graph_ref")
  let graph = load(read(graph_path))
  let proposal = load(read(root + "/" + text(prepared, "proposal_ref")))
  assert_true(get(graph, "items") == get(draft, "items"))
  assert_true(
    prepared is { "dispatched": false, .. } &&
    proposal is { "dispatch_requested": false, .. },
  )
  assert_true(get(proposal, "parent_graph_id") == get(source, "graph_id"))
  assert_true(
    get(proposal, "parent_revision") == get(source, "declaration_revision"),
  )
  assert_true(
    get(proposal, "parent_graph_digest") == get(draft, "source_graph_digest"),
  )
  assert_true(get(graph, "graph_id") != get(source, "graph_id"))
  assert_true(study.prepare("shared-study") == prepared)
  let reverse = expand(
    source, spec, b"key,label\nwide,Wide study\ncompact,Compact study\n",
  )
  create(root + "/reverse.json", encode(reverse))
  assert_true(
    check_declarations(
      source,
      reverse,
      study.draft("reverse.json", "reordered"),
    ) ==
    ids,
  )
  let changed = load(encode(form))
  guard index_by_id(changed, field="edits")["compact--left"] is Object(edit) else {
    fail("missing left")
  }
  edit["input_artifacts"] = Json(["requests/wide-left.json"])
  create(root + "/changed.json", encode(changed))
  ignore(study.draft("changed.json", "shared-study", refuse=true))
  assert_eq(read(path), saved)
  ignore(study.draft("changed.json", "changed-input"))
  let revised = study.prepare("changed-input")
  assert_true(
    get(get(revised, "prepared"), "preparation_id") !=
    get(get(prepared, "prepared"), "preparation_id"),
  )
  assert_true(load(read(graph_path)) == graph)
  let before = Map([])
  files_under(store + "/prepared-plans", "", before)
  for name in ["cycle", "unknown-operation", "missing-input"] {
    let bad = load(encode(form))
    if name == "missing-input" {
      guard bad is { "edits": [Object(first), ..], .. } else {
        fail("missing edit")
      }
      first["input_artifacts"] = Json(["requests/missing.json"])
    } else {
      guard index_by_id(get(bad, "source_graph"))["setup"] is Object(setup) else {
        fail("missing setup")
      }
      if name == "cycle" {
        setup["depends_on"] = Json(["final"])
      } else {
        setup["operation"] = Json(
          text(Json(setup), "product_id") + "/missing.operation@0.2.0",
        )
      }
    }
    create(root + "/" + name + ".json", encode(bad))
    ignore(study.draft(name + ".json", name, refuse=name == "cycle"))
    if name == "cycle" {
      assert_false(@fs.exists(store + "/plan-drafts/cycle.json"))
    } else {
      ignore(study.prepare(name, refuse=true))
    }
  }
  ignore(
    study.prepare("shared-study", stamp="2026-08-02T00:00:00Z", refuse=true),
  )
  let after = Map([])
  files_under(store + "/prepared-plans", "", after)
  assert_true(before == after)
  guard spec is Object(settings) && spec is { "item_bindings": [first, ..], .. } else {
    fail("invalid template")
  }
  settings["repeated_work_item_ids"] = Json(["left"])
  settings["item_bindings"] = Json([first])
  let csv = "key,label\n" +
    Array::makei(251, i => "row" + i.to_string() + ",Item\n").join("")
  create(
    root + "/boundary.json",
    encode(expand(source, spec, @utf8.encode(csv))),
  )
  assert_eq(
    index_by_id(study.draft("boundary.json", "boundary-256")).length(),
    256,
  )
  assert_false(@fs.exists(store + "/runs"))
  files_under(root, "", Map([]))
  for input, expected in originals {
    assert_eq(hash(read(root + "/" + input)), expected)
  }
  assert_eq(read(path), saved)
  assert_eq(hash(read(cli, max=268435456)), digest)
  let report : Json = {
    "passed": true,
    "native_commands": study.calls,
    "workspace": root,
    "cli_sha256": digest[7:].to_owned(),
    "graph_items": 9,
    "native_256_boundary": true,
    "prepared_child_matches": true,
    "idempotent_native_import": true,
    "exact_dependencies_and_declarations": true,
    "stable_lineage_after_row_reorder": true,
    "source_inputs_preserved": true,
    "native_refusal_cases": 4,
    "dispatched": false,
    "retained_receipt": !fresh,
    "scope_limit": "Synthetic planning and catalog validation only.",
  }
  create(root + "/verification-log/result.json", encode(report))
  println(display(report))
}
