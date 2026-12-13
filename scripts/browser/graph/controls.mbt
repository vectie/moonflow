///|
fn disable(ids : Array[String], disabled : Bool) -> Unit {
  for id in ids {
    @dom.get("edit-" + id).set_with_string("disabled", disabled)
  }
}

///|
fn difference(before : Array[String], after : Array[String]) -> String {
  before.filter(s => !after.contains(s)).join(", ")
}

///|
fn ids(graph : @topology.Graph, index : Int32) -> Array[String] {
  if index < 0 {
    return []
  }
  graph.closure(index).map(i => graph.nodes[i].work_item_id)
}

///|
fn describe(names : Array[String]) -> String {
  if names.is_empty() {
    "none"
  } else {
    names.join(", ")
  }
}

///|
fn View::changes(self : View, ed : Editor, list : @js.Value) -> Unit {
  fn line(value : String) {
    ignore(add(list, "li", text=value))
  }
  for item in ed.base.edits {
    if !self.graph.ids.contains(item.work_item_id) {
      line(item.work_item_id + ": removed declared step.")
    }
  }
  for item in ed.plan.edits {
    let key = item.work_item_id
    let old = ed.base.edits[require(() => ed.template(key))]
    if old == item {
      continue
    }
    if key != old.work_item_id {
      line(
        key +
        ": added declared step from source template " +
        old.work_item_id +
        ". No acceptance is copied.",
      )
    }
    if old.acceptance_criteria != item.acceptance_criteria {
      line(
        key +
        ": acceptance criteria " +
        Json(old.acceptance_criteria).stringify(escape_slash=false) +
        " → " +
        Json(item.acceptance_criteria).stringify(escape_slash=false) +
        ".",
      )
    }
    if old.input_artifacts != item.input_artifacts {
      line(
        key +
        ": inputs [" +
        old.input_artifacts.join(", ") +
        "] → [" +
        item.input_artifacts.join(", ") +
        "].",
      )
    }
    if old.timeout_ms != item.timeout_ms {
      line(key + ": timeout \{old.timeout_ms} → \{item.timeout_ms} ms.")
    }
    line(
      key +
      ": added [" +
      difference(item.depends_on, old.depends_on) +
      "]; removed [" +
      difference(old.depends_on, item.depends_on) +
      "].",
    )
  }
  for i, node in self.graph.nodes {
    let before = ids(
      ed.baseline,
      ed.baseline.ids.get(node.work_item_id).unwrap_or(-1),
    )
    let after = ids(self.graph, i)
    if before != after {
      line(
        node.work_item_id +
        " transitive prerequisites: [" +
        describe(before) +
        "] → [" +
        describe(after) +
        "].",
      )
    }
  }
}

///|
fn View::author_details(self : View, ed : Editor) -> Unit {
  let none = self.focus < 0
  @dom.get("authoring").set_with_string("hidden", false)
  @dom.content(
    "edit-node",
    if none {
      "Choose a work item above."
    } else {
      "Editing declarations of " +
      self.graph.nodes[self.focus].work_item_id +
      "."
    },
  )
  @dom.content(
    "edit-step-preview",
    match ed.step {
      Some(Duplicate(key, base)) =>
        "Pending addition: " +
        key +
        ", copied from source operation " +
        base +
        ". Apply to add this step."
      Some(Remove(key)) =>
        "Pending removal: " + key + ". Apply to remove only this step."
      None => ""
    },
  )
  disable(["new-id", "duplicate", "remove-step"], none || ed.dirty())
  let criteria = clear("edit-criteria")
  for value in ed.criteria() {
    ignore(add(criteria, "li", text=value))
  }
  @dom.set(
    "edit-criteria-json",
    Json(ed.criteria()).stringify(indent=2, escape_slash=false),
  )
  @dom.set("edit-inputs", ed.inputs().join("\n"))
  @dom.content(
    "edit-inputs-pending",
    if none {
      ""
    } else {
      "Pending inputs: " + ed.inputs().join(", ")
    },
  )
  let milliseconds = match ed.pending {
    Some(value) => value.timeout_ms.to_string()
    None => ""
  }
  @dom.set("edit-timeout", milliseconds)
  @dom.content(
    "edit-timeout-pending",
    if none {
      ""
    } else {
      "Pending timeout: " +
      milliseconds +
      " ms. Apply to retain this declaration."
    },
  )
  let pending = clear("edit-pending")
  for key in ed.edges() {
    ignore(add(pending, "li", text=key))
  }
  if ed.edges().is_empty() {
    ignore(add(pending, "li", text="None"))
  }
  disable(
    [
      "criteria-json", "criteria-preview", "inputs", "inputs-preview", "timeout",
      "timeout-preview", "target", "add", "remove",
    ],
    none,
  )
  disable(["apply", "cancel"], !ed.dirty())
  disable(["undo"], ed.undo_stack.is_empty())
  let changed = ed.base.edits != ed.plan.edits
  disable(["reset"], !changed && !ed.dirty())
  disable(["download"], !changed || ed.dirty())
  let list = clear("edit-changes")
  if changed {
    self.changes(ed, list)
  } else {
    ignore(add(list, "li", text="No applied changes."))
  }
}

///|
extern "js" fn construct(
  ctor : @js.Value,
  args : FixedArray[@js.Value],
) -> @js.Value = "Reflect.construct"

///|
fn download(text : String) -> Unit {
  let options = @js.Object::new()
  options["type"] = "application/json"
  let values : FixedArray[String] = [text]
  let blob = construct(@js.globalThis.get_with_string("Blob"), [
    @dom.value(values),
    options.to_value(),
  ])
  let url_api : @js.Value = @js.globalThis.get_with_string("URL")
  let url : String = @dom.invoke(url_api, "createObjectURL", [blob])
  let anchor : @js.Value = @dom.invoke(@dom.document(), "createElement", [
    @dom.value("a"),
  ])
  anchor.set_with_string("href", url)
  anchor.set_with_string("download", "moonflow-dependency-plan.json")
  @dom.invoke(@dom.document().get_with_string("body"), "appendChild", [anchor])
  defer {
    @dom.invoke(anchor, "remove", [])
    let release = fn() -> Unit {
      @dom.invoke(url_api, "revokeObjectURL", [@dom.value(url)])
    }
    @dom.invoke(@js.globalThis, "setTimeout", [
      @dom.value(release),
      @dom.value(1000),
    ])
  }
  @dom.invoke(anchor, "click", [])
}

///|
fn View::bind(self : View, ed : Editor) -> Unit {
  fn control(
    id : String,
    message : String,
    action : () -> Unit raise,
    refresh : Bool,
  ) {
    @dom.on("edit-" + id, "click", fn() {
      try {
        action()
        if refresh {
          self.rebuild(ed)
        }
        @dom.content("edit-message", message)
      } catch {
        e => @dom.content("edit-message", bare(e))
      }
      self.update()
    })
  }
  fn link(adding : Bool) -> Unit raise {
    guard self.graph.nodes.get(selection("edit-target")) is Some(node) else {
      fail("Choose a known prerequisite.")
    }
    ed.stage(node.work_item_id, adding)
  }
  control(
    "inputs-preview",
    "Input artifact preview staged. Apply or cancel before download.",
    () => ed.stage_inputs(@dom.input("edit-inputs")),
    false,
  )
  control(
    "duplicate",
    "Declared step addition preview staged. Apply or cancel.",
    () => ed.duplicate(@dom.input("edit-new-id")),
    false,
  )
  control(
    "remove-step",
    "Declared step removal preview staged. Apply or cancel.",
    () => ed.remove(),
    false,
  )
  control(
    "criteria-preview",
    "Acceptance criteria preview staged. Apply or cancel before download.",
    () => ed.stage_criteria(@dom.input("edit-criteria-json")),
    false,
  )
  control(
    "timeout-preview",
    "Timeout preview staged. Apply or cancel before download.",
    () => ed.stage_timeout(@dom.input("edit-timeout")),
    false,
  )
  control(
    "add",
    "Prerequisite added to pending changes.",
    () => link(true),
    false,
  )
  control(
    "remove",
    "Prerequisite removed from pending changes.",
    () => link(false),
    false,
  )
  control(
    "apply",
    "Declarations applied locally. Review changes before download.",
    () => ed.apply(),
    true,
  )
  control(
    "cancel",
    "Pending changes canceled.",
    () => ignore(ed.select(ed.index)),
    false,
  )
  control(
    "undo",
    "Last applied edit undone. Pending changes discarded.",
    () => ed.undo(),
    true,
  )
  control(
    "reset",
    "All edits reset to the original source. Applied resets can be undone.",
    () => ed.reset(),
    true,
  )
  control(
    "download",
    "Dependency plan download requested. Native validation and preparation are still required.",
    () => download(ed.download()),
    false,
  )
}
