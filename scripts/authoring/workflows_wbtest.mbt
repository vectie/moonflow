///|
async test "rebindings retain the exported worksheet identity, source order and exact bytes" {
  let root = "examples/input-rebindings/"
  let data = read(root + "worksheet.csv")
  let original = sheet(data)
  let mapping = read(root + "rebindings.json")
  assert_true(inventory(original) == load(read(root + "inventory.json")))
  let (report, rebound) = rebind(original, mapping)
  assert_true(report == load(read(root + "preview.json")))
  assert_eq(rebound, read(root + "rebound.csv"))
  assert_true(
    (Some(rebind(sheet(b"\xef\xbb\xbf" + data), mapping)) catch { _ => None })
    is None,
  )
  for
    next in [
      "requests/left.json",
      "references/finish-v1.json",
      "../ref",
      "/ref",
      "//ref",
      "dir//file",
      "x".repeat(524288),
    ] {
    let spec = @utf8.decode(mapping).replace_all(
      old="references/finish-v2.json",
      new=next,
    )
    assert_true(
      (Some(rebind(original, @utf8.encode(spec))) catch { _ => None }) is None,
    )
  }
  for next in ["requests/root.json", "requests/right.json"] {
    let spec : Json = {
      "contract_id": "moonflow.input-rebindings.v1",
      "worksheet_sha256": original.digest,
      "replacements": [
        { "from": "requests/root.json", "to": "requests/left.json" },
        { "from": "requests/left.json", "to": next },
      ],
    }
    let result = sheet(rebind(original, encode(spec)).1)
    assert_eq(result.inputs["left"][0], next)
    assert_eq(result.inputs["root"][0], "requests/left.json")
  }
}

///|
async fn branch(name : String) -> Sheet {
  sheet(read("examples/worksheet-merge/" + name + ".csv"))
}

///|
async test "conflict choices bind all three digests and produce a reproducible worksheet" {
  let base = branch("base")
  let left = branch("left")
  let right = branch("right")
  let spec = read("examples/worksheet-merge/resolution.json")
  let result = merge(base, left, right, None)
  assert_true(
    result.1 is None &&
    result.0 is { "ready_to_save": false, "conflicts": [_], .. },
  )
  assert_eq(
    merge(base, left, right, Some(spec)).1.unwrap(),
    read("examples/worksheet-merge/merged.csv"),
  )
  let bom = sheet(b"\xef\xbb\xbf" + read("examples/worksheet-merge/base.csv"))
  for inputs in [(bom, left, right), (base, base, right), (base, left, base)] {
    assert_true(
      (Some(merge(inputs.0, inputs.1, inputs.2, Some(spec))) catch {
        _ => None
      })
      is None,
    )
  }
  for selection in ["base", "left", "right", "custom"] {
    let config = load(spec)
    guard config is { "resolutions": [Object(choice)], .. } else {
      fail("invalid example")
    }
    choice["choice"] = Json(selection)
    if selection == "custom" {
      choice["value"] = Json("8400")
    }
    let expected = match selection {
      "base" => base.rows["left"]["timeout_ms"]
      "left" => left.rows["left"]["timeout_ms"]
      "right" => right.rows["left"]["timeout_ms"]
      _ => "8400"
    }
    let output = sheet(
      merge(base, left, right, Some(encode(config))).1.unwrap(),
    )
    assert_eq(output.rows["left"]["timeout_ms"], expected)
    choice["choice"] = Json("custom")
    choice["value"] = Json("0")
    assert_true(merge(base, left, right, Some(encode(config))).1 is None)
    choice["field"] = Json("operation")
    assert_true(
      (Some(merge(base, left, right, Some(encode(config)))) catch { _ => None })
      is None,
    )
  }
  let bad = load(spec)
  guard bad is { "resolutions": Array(choices), .. } else {
    fail("invalid example")
  }
  choices.push(choices[0])
  assert_true(
    (Some(merge(base, left, right, Some(encode(bad)))) catch { _ => None })
    is None,
  )
  choices.clear()
  assert_true(
    (Some(merge(base, left, right, Some(encode(bad)))) catch { _ => None })
    is None,
  )
}

///|
async test "independent valid branches may not introduce a cycle or edit identity" {
  let base = branch("base")
  let left = branch("base")
  let right = branch("base")
  left.rows["left"]["depends_on"] = "[\"right\"]"
  right.rows["right"]["depends_on"] = "[\"left\"]"
  assert_true(merge(base, left, right, None).1 is None)
  right.rows["right"]["depends_on"] = "[\"absent\"]"
  assert_true(
    (Some(merge(base, left, right, None)) catch { _ => None }) is None,
  )
  right.rows["right"]["depends_on"] = "[]"
  right.rows["left"]["product_id"] = "invented"
  assert_true(
    (Some(merge(base, left, right, None)) catch { _ => None }) is None,
  )
  right.rows.remove("right")
  assert_true(
    (Some(merge(base, left, right, None)) catch { _ => None }) is None,
  )
}

///|
async test "shared prelude, parallel per-row diamond and shared final fan-in" {
  let dir = "examples/shared-table-plan/"
  let graph = load(read(dir + "source-graph.json"))
  let spec = load(read(dir + "template.json"))
  let result = expand(graph, spec, read(dir + "variants.csv"))
  assert_eq(
    hash(encode(result)),
    "sha256:0882dfe1073ada361e35676a5add3cced5617c0117db61723e6f166f769cf99c",
  )
  let changed = expand(
    graph, spec, b"key,label\nwide,{{missing}}\ncompact,Compact study\n",
  )
  assert_true(get(result, "added_templates") == get(changed, "added_templates"))
  guard changed is { "edits": Array(edits), .. } else { fail("invalid form") }
  assert_true(
    edits.any(e => {
      e
      is {
        "work_item_id": "wide--left",
        "acceptance_criteria": ["Review {{missing}} left result"],
        ..
      }
    }),
  )
  assert_true(
    edits.any(e => {
      e
      is {
        "work_item_id": "final",
        "depends_on": ["wide--rowjoin", "compact--rowjoin", "setup"],
        ..
      }
    }),
  )
  assert_true(
    edits.any(e => {
      e
      is {
        "work_item_id": "compact--rowjoin",
        "depends_on": ["compact--left", "compact--right"],
        ..
      }
    }),
  )
  for key in ["x".repeat(128), "a--b", "..", "../bad", "a b", "a/b", "."] {
    assert_true(
      (Some(expand(graph, spec, @utf8.encode("key,label\n" + key + ",text\n"))) catch {
        _ => None
      })
      is None,
    )
  }
  for
    raw in [
      b"key,label\na,x\na,y\n", b"key,label\na\n", b"key,key\na,b\n", b"key,label\na,b\"x\n",
      b"key,label\na,\"b\"x\n", b"key,label\na,\"unterminated", b"key,label\ra,b",
      b"key,label\n", b"other,label\na,b", b"key,label\n\na,b", b"\xff",
    ] {
    assert_true((Some(variants(raw)) catch { _ => None }) is None)
  }
  assert_eq(
    variants(
      @utf8.encode(
        "\u{feff}key,label\r\na,\"  alpha, \"\"quoted\"\"\r\nnext  \"\r\n",
      ),
    )[0]["label"],
    "alpha, \"quoted\"\nnext",
  )
  for token in ["{{missing}}", "{{name", "name}}", "{{bad:name}}", "{{empty}}"] {
    assert_true(
      (Some(substitute(token, { "empty": "" })) catch { _ => None }) is None,
    )
  }
  assert_true(
    (Some(load(b"{\"key\":1,\"key\":2}")) catch { _ => None }) is None,
  )
}

///|
async test "shared table rejects excessive forms, unsafe edges, and incomplete bindings" {
  let dir = "examples/shared-table-plan/"
  let graph = load(read(dir + "source-graph.json"))
  let spec = load(read(dir + "template.json"))
  guard spec is Object(settings) &&
    spec is { "item_bindings": Array(bindings), .. } else {
    fail("invalid example")
  }
  let rows = read(dir + "variants.csv")
  for
    selection in [
      Json(["absent"]),
      Json(["left", "left"]),
      Json::array([]),
      Json(["left"]),
    ] {
    settings["repeated_work_item_ids"] = selection
    assert_true((Some(expand(graph, spec, rows)) catch { _ => None }) is None)
  }
  settings["item_bindings"] = Json([bindings[0]])
  let csv = "key,label\n" +
    Array::makei(251, i => "row" + i.to_string() + ",Item\n").join("")
  guard expand(graph, spec, @utf8.encode(csv)) is { "edits": Array(edits), .. } else {
    fail("invalid output")
  }
  assert_eq(edits.length(), 256)
  assert_true(
    (Some(expand(graph, spec, @utf8.encode(csv + "last,Item\n"))) catch {
      _ => None
    })
    is None,
  )
  guard graph is { "items": Array(items), .. } else { fail("invalid example") }
  for source in items {
    guard source is Object(item) else { fail("invalid item") }
    let deps = item["depends_on"]
    item["depends_on"] = Json([item["work_item_id"]])
    assert_true((Some(expand(graph, spec, rows)) catch { _ => None }) is None)
    item["depends_on"] = deps
  }
}
