///|
priv enum Step {
  Duplicate(String, String)
  Remove(String)
}

///|
priv struct Plan {
  edits : Array[@topology.Edit]
  templates : Map[String, String]
}

///|
priv struct Editor {
  source : String
  report : @topology.Report
  baseline : @topology.Graph
  base : Plan
  mut plan : Plan
  mut index : Int32
  mut pending : @topology.Edit?
  mut step : Step?
  undo_stack : Array[(Plan, Int32)]
}

///|
fn editor(
  source : String,
  report : @topology.Report,
  restored : Json,
) -> Editor raise {
  guard @json.parse(source) is { "items": items, .. } else {
    fail("Missing source declarations.")
  }
  let base = Plan::{ edits: @json.from_json(items), templates: Map([]), }
  let plan = match restored {
    Null => base
    Array(_) => { edits: @json.from_json(restored), templates: Map([]), }
    { "edits": edits, "added_templates": templates, .. } =>
      { edits: @json.from_json(edits), templates: @json.from_json(templates), }
    _ => fail("Invalid saved plan.")
  }
  let state : Editor = {
    source,
    report,
    base,
    plan,
    baseline: @topology.graph(report.nodes),
    index: -1,
    pending: None,
    step: None,
    undo_stack: [],
  }
  ignore(state.snapshot())
  state
}

///|
fn Editor::template(self : Editor, key : String) -> Int32 raise {
  let id = self.plan.templates.get(key).unwrap_or(key)
  guard self.baseline.ids.get(id) is Some(index) else {
    fail("Saved plan does not match source work items.")
  }
  index
}

///|
fn Editor::snapshot(self : Editor) -> @topology.Report raise {
  let nodes = self.plan.edits.map(edit => {
    let node = self.report.nodes[self.template(edit.work_item_id)]
    @topology.Node::{
      ..node,
      work_item_id: edit.work_item_id,
      depends_on: edit.depends_on,
    }
  })
  @topology.graph(nodes).report(self.report)
}

///|
fn Editor::dirty(self : Editor) -> Bool {
  self.step is Some(_) ||
  (self.pending is Some(edit) && self.plan.edits[self.index] != edit)
}

///|
fn Editor::select(self : Editor, index : Int32) -> Bool raise {
  guard index >= -1 && index < self.plan.edits.length() else {
    fail("Unknown work item.")
  }
  let discarded = self.dirty()
  self.index = index
  self.step = None
  self.pending = self.plan.edits.get(index)
  discarded
}

///|
fn Editor::selected(self : Editor) -> @topology.Edit raise {
  guard self.step is None else {
    fail("Apply or cancel the pending step change first.")
  }
  guard self.pending is Some(edit) else { fail("Choose a work item first.") }
  edit
}

///|
fn Editor::stage(self : Editor, key : String, adding : Bool) -> Unit raise {
  let edit = self.selected()
  let ids = self.plan.edits.map(item => item.work_item_id)
  guard ids.contains(key) else { fail("Choose a known prerequisite.") }
  guard key != edit.work_item_id else { fail("An item cannot require itself.") }
  let deps = edit.depends_on.copy()
  if adding {
    guard !deps.contains(key) else {
      fail("This prerequisite is already present.")
    }
    deps.push(key)
  } else {
    guard deps.search(key) is Some(i) else {
      fail("This prerequisite is not present.")
    }
    ignore(deps.remove(i))
  }
  let order = self.base.edits[self.template(edit.work_item_id)].depends_on + ids
  deps.sort_by((a, b) => {
    order.search(a).unwrap().compare(order.search(b).unwrap())
  })
  self.pending = Some({ ..edit, depends_on: deps, })
}

///|
fn Editor::stage_timeout(self : Editor, value : String) -> Unit raise {
  let edit = self.selected()
  let milliseconds = @string.parse_int(value, radix=10) catch { _ => 0 }
  guard value.iter().all(c => c is ('0'..<='9')) &&
    milliseconds >= 1 &&
    milliseconds <= 86400000 else {
    fail("Timeout must be an integer from 1 to 86400000 milliseconds.")
  }
  self.pending = Some({ ..edit, timeout_ms: milliseconds, })
}

///|
fn Editor::stage_inputs(self : Editor, value : String) -> Unit raise {
  let edit = self.selected()
  let paths = value
    .replace_all(old="\r\n", new="\n")
    .split("\n")
    .filter(s => !s.trim().is_empty())
    .map(s => s.to_owned())
    .collect()
  guard !paths.is_empty() && Set(paths).length() == paths.length() else {
    fail("Provide at least one unique input artifact, one per line.")
  }
  guard paths.all(@topology.valid_path) else {
    fail("Provide workspace-relative paths without empty or parent segments.")
  }
  self.pending = Some({ ..edit, input_artifacts: paths, })
}

///|
fn Editor::stage_criteria(self : Editor, value : String) -> Unit raise {
  let edit = self.selected()
  let items : Array[String] = @json.from_json(@json.parse(value)) catch {
    _ => fail("Provide acceptance criteria as a JSON array of strings.")
  }
  guard !items.is_empty() &&
    Set(items).length() == items.length() &&
    items.all(s => !s.trim().is_empty() && s.iter().count() <= 16384) else {
    fail(
      "Provide distinct nonblank criteria of at most 16384 Unicode scalar characters each.",
    )
  }
  self.pending = Some({ ..edit, acceptance_criteria: items, })
}

///|
fn Editor::duplicate(self : Editor, id : String) -> Unit raise {
  let edit = self.selected()
  guard !self.dirty() else { fail("Apply or cancel pending changes first.") }
  guard @topology.safe_id(id) else {
    fail(
      "Use a safe new ID with 1 to 128 ASCII letters, digits, dots, hyphens or underscores.",
    )
  }
  guard !self.baseline.ids.contains(id) && !self.plan.templates.contains(id) else {
    fail("The new ID must not reuse any source or current item ID.")
  }
  guard self.plan.edits.length() < 256 else {
    fail("A plan supports at most 256 items.")
  }
  self.step = Some(
    Duplicate(
      id,
      self.base.edits[self.template(edit.work_item_id)].work_item_id,
    ),
  )
}

///|
fn Editor::remove(self : Editor) -> Unit raise {
  let edit = self.selected()
  guard !self.dirty() else { fail("Apply or cancel pending changes first.") }
  guard self.plan.edits.length() > 1 else {
    fail("Keep at least one declared item.")
  }
  let users = self.plan.edits
    .filter(t => t.depends_on.contains(edit.work_item_id))
    .map(t => t.work_item_id)
  guard users.is_empty() else {
    fail(
      "Repair prerequisites explicitly before removing this step. Still referenced by " +
      users.join(", "),
    )
  }
  self.step = Some(Remove(edit.work_item_id))
}

///|
fn Editor::remember(self : Editor) -> Unit {
  self.undo_stack.push((self.plan, self.index))
  if self.undo_stack.length() > 20 {
    ignore(self.undo_stack.remove(0))
  }
}

///|
fn Editor::apply(self : Editor) -> Unit raise {
  guard self.dirty() && self.pending is Some(edit) else {
    fail("No pending declaration changes.")
  }
  let edits = self.plan.edits.copy()
  let templates = self.plan.templates.copy()
  let index = match self.step {
    Some(Duplicate(id, template)) => {
      templates[id] = template
      edits.push({ ..edit, work_item_id: id, })
      edits.length() - 1
    }
    Some(Remove(id)) => {
      templates.remove(id)
      ignore(edits.remove(self.index))
      -1
    }
    None => {
      edits[self.index] = edit
      self.index
    }
  }
  let plan = Plan::{ edits, templates, }
  ignore(Editor::{ ..self, plan, }.snapshot())
  self.remember()
  self.plan = plan
  self.index = index
  self.pending = edits.get(index)
  self.step = None
}

///|
fn Editor::undo(self : Editor) -> Unit raise {
  guard self.undo_stack.pop() is Some((plan, index)) else {
    fail("Nothing to undo.")
  }
  self.plan = plan
  self.pending = None
  ignore(self.select(index))
}

///|
fn Editor::reset(self : Editor) -> Unit raise {
  let index = match self.pending {
    Some(edit) => self.baseline.ids.get(edit.work_item_id).unwrap_or(-1)
    None => -1
  }
  if self.plan.edits != self.base.edits {
    self.remember()
    self.plan = self.base
  }
  self.pending = None
  ignore(self.select(index))
}

///|
fn Editor::changes(self : Editor) -> Array[Json] raise {
  let changes : Array[Json] = []
  for edit in self.base.edits {
    if !self.plan.edits.any(item => item.work_item_id == edit.work_item_id) {
      changes.push({ "kind": "remove", "work_item_id": edit.work_item_id })
    }
  }
  for edit in self.plan.edits {
    let id = edit.work_item_id
    let old = self.base.edits[self.template(id)]
    if old == edit {
      continue
    }
    let added = self.plan.templates.contains(id)
    let change : Json = {
      "kind": if added {
        "add"
      } else {
        "edit"
      },
      "work_item_id": id,
      "before": Json(old.depends_on),
      "after": Json(edit.depends_on),
      "timeoutBefore": old.timeout_ms,
      "timeoutAfter": edit.timeout_ms,
      "inputsBefore": Json(old.input_artifacts),
      "inputsAfter": Json(edit.input_artifacts),
      "criteriaBefore": Json(old.acceptance_criteria),
      "criteriaAfter": Json(edit.acceptance_criteria),
    }
    if added && change is Object(row) {
      row["template"] = Json(old.work_item_id)
    }
    changes.push(change)
  }
  changes
}

///|
// Never reserialize the original JSON. This keeps unknown fields and exact
// integer tokens across a browser round trip, even beyond 53-bit precision.
fn Editor::download(self : Editor) -> String raise {
  guard !self.dirty() else {
    fail("Apply or cancel pending changes before downloading.")
  }
  guard !self.changes().is_empty() else {
    fail("No applied declaration changes to download.")
  }
  ignore(self.snapshot())
  let expanded = !self.plan.templates.is_empty() ||
    self.plan.edits.length() != self.base.edits.length()
  let version = if expanded { "v2" } else { "v1" }
  let mappings = if expanded {
    ",\"added_templates\":" +
    Json(self.plan.templates).stringify(escape_slash=false)
  } else {
    ""
  }
  let text = "{\"contract_id\":\"moonflow.declared-plan-form-input." +
    version +
    "\",\"source_kind\":\"existing-graph\",\"source_graph\":" +
    self.source +
    ",\"edits\":" +
    Json(self.plan.edits).stringify(escape_slash=false) +
    mappings +
    "}\n"
  let mut size = 0
  for c in text {
    let n = c.to_int()
    size += if n < 128 {
      1
    } else if n < 2048 {
      2
    } else if n < 65536 {
      3
    } else {
      4
    }
  }
  guard size <= 4194304 else {
    fail("Plan form exceeds the 4 MiB download limit.")
  }
  text
}
