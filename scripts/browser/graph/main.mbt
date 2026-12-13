///|
fn js(value : Json) -> @js.Value {
  @js.Value::from_json_string(value.stringify(escape_slash=false)) catch {
    e => abort(e.to_string())
  }
}

///|
fn bare(e : Error) -> String {
  e.to_string().split(" FAILED: ").to_array().last().unwrap().to_owned()
}

///|
fn[T] require(f : () -> T raise) -> T {
  f() catch {
    e => abort(bare(e))
  }
}

///|
fn visible(
  graph : @topology.Graph,
  query : String,
  product : String,
  index : Int32,
  scope : String,
) -> Array[Int32] {
  let text = @dom.lower(query)
  let scoped = index >= 0 && scope != "all"
  let filter = if scoped {
    Set(graph.closure(index, downstream=scope != "prerequisites"))
  } else {
    Set([])
  }
  let result = []
  for i, node in graph.nodes {
    if scoped && i != index && !filter.contains(i) {
      continue
    }
    if product != "" && product != node.product_id {
      continue
    }
    if [node.work_item_id, node.product_id, node.operation].any(s => {
        @dom.lower(s).contains(text)
      }) {
      result.push(i)
    }
  }
  result
}

///|
fn to_index(v : @js.Value) -> Int32 {
  if v.is_null() || v.is_undefined() {
    -1
  } else {
    v.cast()
  }
}

///|
fn model_api(value : @js.Value) -> @js.Value {
  let report : @topology.Report = require(() => @json.from_json(value.to_json()))
  let graph = require(() => @topology.graph(report.nodes))
  let api = @js.Object::new()
  api["relations"] = fn(i : Int32) {
    js({
      "prerequisites": Json(graph.prerequisites[i]),
      "consumers": Json(graph.consumers[i]),
      "allPrerequisites": Json(graph.closure(i)),
      "allConsumers": Json(graph.closure(i, downstream=true)),
    })
  }
  api["visible"] = fn(opts : @js.Value) {
    let field = fn(key : String, default_value : String) {
      let v : @js.Value = opts.get_with_string(key)
      if v.is_string() {
        v.cast()
      } else {
        default_value
      }
    }
    js(
      Json(
        visible(
          graph,
          field("query", ""),
          field("product", ""),
          to_index(opts.get_with_string("focus")),
          field("scope", "all"),
        ),
      ),
    )
  }
  api.to_value()
}

///|
fn Editor::inputs(self : Editor) -> Array[String] {
  match self.pending {
    Some(edit) => edit.input_artifacts
    None => []
  }
}

///|
fn Editor::criteria(self : Editor) -> Array[String] {
  match self.pending {
    Some(edit) => edit.acceptance_criteria
    None => []
  }
}

///|
fn Editor::edges(self : Editor) -> Array[String] {
  match self.pending {
    Some(edit) => edit.depends_on
    None => []
  }
}

///|
fn editor_api(
  source : String,
  report : @js.Value,
  restored : @js.Value,
) -> @js.Value {
  let ed = require(() => {
    editor(
      source,
      @json.from_json(report.to_json()),
      if restored.is_undefined() {
        Json::null()
      } else {
        restored.to_json()
      },
    )
  })
  let api = @js.Object::new()
  api["select"] = fn(v : @js.Value) { require(() => ed.select(to_index(v))) }
  api["stage"] = fn(key : String, adding : Bool) {
    require(() => ed.stage(key, adding))
  }
  api["stageTimeout"] = fn(value : @js.Value) {
    require(() => {
      ed.stage_timeout(@dom.invoke(@js.globalThis, "String", [value]))
    })
  }
  api["stageInputs"] = fn(value : String) {
    require(() => ed.stage_inputs(value))
  }
  api["stageCriteria"] = fn(value : String) {
    require(() => ed.stage_criteria(value))
  }
  api["stageDuplicate"] = fn(value : String) {
    require(() => ed.duplicate(value))
  }
  api["stageRemoval"] = fn() { require(() => ed.remove()) }
  api["apply"] = fn() { require(() => ed.apply()) }
  api["undo"] = fn() { require(() => ed.undo()) }
  api["reset"] = fn() { require(() => ed.reset()) }
  api["dirty"] = fn() { ed.dirty() }
  api["cancel"] = fn() { require(() => ed.select(ed.index)) }
  api["canUndo"] = fn() { !ed.undo_stack.is_empty() }
  api["original"] = fn() { js(Json(ed.report)) }
  api["snapshot"] = fn() { js(Json(require(() => ed.snapshot()))) }
  api["changes"] = fn() { js(Json(require(() => ed.changes()))) }
  api["downloadText"] = fn() { require(() => ed.download()) }
  api["timeout"] = fn() {
    js(
      match ed.pending {
        Some(edit) => Json(edit.timeout_ms)
        None => Json::null()
      },
    )
  }
  api["selectedIndex"] = fn() {
    js(if ed.index < 0 { Json::null() } else { Json(ed.index) })
  }
  api["pendingStep"] = fn() {
    js(
      match ed.step {
        Some(Duplicate(id, base)) =>
          { "kind": "add", "id": id, "template": base }
        Some(Remove(id)) => { "kind": "remove", "id": id }
        None => Json::null()
      },
    )
  }
  api["inputs"] = fn() { js(Json(ed.inputs())) }
  api["pending"] = fn() { js(Json(ed.edges())) }
  api["criteria"] = fn() { js(Json(ed.criteria())) }
  api.to_value()
}

///|
fn main {
  let api = @js.Object::new()
  api["model"] = model_api
  api["editor"] = editor_api
  api["mount"] = fn(_ : @js.Value) { require(() => mount()) }
  let frozen : @js.Value = @dom.invoke(
    @js.globalThis.get_with_string("Object"),
    "freeze",
    [api.to_value()],
  )
  @js.globalThis.set_with_string("MoonFlowGraphExplorer", frozen)
  if !@dom.document().is_undefined() {
    require(() => mount())
  }
}
