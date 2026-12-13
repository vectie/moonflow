///|
priv struct View {
  products : Array[String]
  author : Editor?
  mut report : @topology.Report
  mut graph : @topology.Graph
  mut focus : Int32
  mut cards : Array[@js.Value]
  mut layers : Array[@js.Value]
  mut buttons : Array[@js.Value]
}

///|
fn add(
  parent : @js.Value,
  tag : String,
  text~ : String = "",
  class_name~ : String = "",
) -> @js.Value {
  let node : @js.Value = @dom.invoke(@dom.document(), "createElement", [
    @dom.value(tag),
  ])
  if text != "" {
    node.set_with_string("textContent", text)
  }
  if class_name != "" {
    node.set_with_string("className", class_name)
  }
  @dom.invoke(parent, "appendChild", [node])
  node
}

///|
fn clear(id : String) -> @js.Value {
  let node = @dom.get(id)
  @dom.invoke(node, "replaceChildren", [])
  node
}

///|
fn dataset(node : @js.Value, key : String) -> Int32 {
  let data : @js.Value = node.get_with_string("dataset")
  @string.parse_int((data.get_with_string(key) : String), radix=10) catch {
    _ => -1
  }
}

///|
fn mark(node : @js.Value, key : String, index : Int32) -> Unit {
  let data : @js.Value = node.get_with_string("dataset")
  data.set_with_string(key, index.to_string())
}

///|
fn selection(id : String) -> Int32 {
  @string.parse_int(@dom.input(id), radix=10) catch {
    _ => -1
  }
}

///|
fn View::focus_on(self : View, i : Int32, reveal~ : Bool = false) -> Unit {
  if self.author is Some(ed) && i != self.focus {
    let dropped = require(() => ed.select(i))
    @dom.content(
      "edit-message",
      if dropped {
        "Pending changes canceled when switching work items."
      } else {
        ""
      },
    )
    @dom.set("edit-target", "")
  }
  self.focus = i
  @dom.set("focus", if i < 0 { "" } else { i.to_string() })
  if i < 0 {
    @dom.set("scope", "all")
  }
  if reveal {
    @dom.set("search", "")
    @dom.set("product", "")
  }
  self.update()
}

///|
fn View::details(self : View) -> Unit {
  let container = clear("selection")
  container.set_with_string("hidden", self.focus < 0)
  if self.focus < 0 {
    return
  }
  let i = self.focus
  let node = self.graph.nodes[i]
  ignore(add(container, "h2", text=node.work_item_id))
  ignore(add(container, "p", text=node.product_id + " · " + node.operation))
  ignore(
    add(
      container,
      "p",
      text="These relationships include the complete graph, even when filters hide cards. Selecting a relationship clears those filters.",
    ),
  )
  for
    group in [
      ("Direct prerequisites", self.graph.prerequisites[i]),
      ("All prerequisites", self.graph.closure(i)),
      ("Direct consumers", self.graph.consumers[i]),
      ("All downstream consumers", self.graph.closure(i, downstream=true)),
    ] {
    ignore(
      add(
        container,
        "h3",
        text=group.0 + " (" + group.1.length().to_string() + ")",
      ),
    )
    if group.1.is_empty() {
      ignore(add(container, "p", text="None"))
      continue
    }
    let list = add(container, "ul", class_name="relations")
    for index in group.1 {
      let button = add(
        add(list, "li"),
        "button",
        text=self.graph.nodes[index].work_item_id,
      )
      button.set_with_string("type", "button")
      @dom.listen(button, "click", fn() { self.focus_on(index, reveal=true) })
    }
  }
}

///|
fn View::update(self : View) -> Unit {
  @dom.get("scope").set_with_string("disabled", self.focus < 0)
  let product = self.products.get(selection("product")).unwrap_or("")
  let shown = Set(
    visible(
      self.graph,
      @dom.input("search"),
      product,
      self.focus,
      @dom.input("scope"),
    ),
  )
  let layers = Set([])
  for card in self.cards {
    let i = dataset(card, "index")
    let show = shown.contains(i)
    if show {
      layers.insert(self.graph.nodes[i].layer)
    }
    card.set_with_string("hidden", !show)
    @dom.invoke(card.get_with_string("classList"), "toggle", [
      @dom.value("selected"),
      @dom.value(i == self.focus),
    ])
  }
  for layer in self.layers {
    layer.set_with_string("hidden", !layers.contains(dataset(layer, "layer")))
  }
  for button in self.buttons {
    @dom.invoke(button, "setAttribute", [
      @dom.value("aria-pressed"),
      @dom.value((dataset(button, "select") == self.focus).to_string()),
    ])
  }
  let suffix = if self.focus < 0 {
    "Choose an item to explore its dependencies."
  } else {
    "Selected: " + self.graph.nodes[self.focus].work_item_id + "."
  }
  @dom.content(
    "summary",
    "Showing \{shown.length()} of \{self.graph.nodes.length()} work items. " +
    suffix,
  )
  @dom.get("empty").set_with_string("hidden", !shown.is_empty())
  self.details()
  if self.author is Some(ed) {
    self.author_details(ed)
  }
}

///|
fn View::rebuild(self : View, ed : Editor) -> Unit raise {
  self.report = ed.snapshot()
  self.graph = @topology.graph(self.report.nodes)
  let root = clear("graph")
  for
    pair in [
      ("focus", "Choose an item"),
      ("edit-target", "Choose a prerequisite"),
    ] {
    let select = clear(pair.0)
    add(select, "option", text=pair.1).set_with_string("value", "")
    for i, node in self.graph.nodes {
      add(select, "option", text=node.work_item_id).set_with_string(
        "value",
        i.to_string(),
      )
    }
  }
  self.focus = ed.index
  @dom.set("focus", if ed.index < 0 { "" } else { ed.index.to_string() })
  @dom.set("edit-target", "")
  if self.focus < 0 {
    @dom.set("scope", "all")
  }
  self.cards = []
  self.layers = []
  self.buttons = []
  for depth, ids in self.report.layers {
    let layer = add(root, "section", class_name="layer")
    mark(layer, "layer", depth)
    self.layers.push(layer)
    ignore(
      add(layer, "h2", text="Dependency depth \{depth} (edited declaration)"),
    )
    let group = add(layer, "div", class_name="cards")
    for id in ids {
      let i = self.graph.ids[id]
      let node = self.graph.nodes[i]
      let card = add(group, "article", class_name="node")
      card.set_with_string("id", "node-\{i}")
      mark(card, "index", i)
      self.cards.push(card)
      ignore(add(card, "h3", text=id))
      ignore(add(card, "p", text=node.product_id, class_name="product"))
      ignore(add(card, "p", text=node.operation, class_name="operation"))
      for
        pair in [
          ("Prerequisites", self.graph.prerequisites[i]),
          ("Direct consumers", self.graph.consumers[i]),
        ] {
        let line = add(card, "p")
        ignore(add(line, "strong", text=pair.0 + ": "))
        if pair.1.is_empty() {
          ignore(add(line, "span", text="None"))
        }
        for j, index in pair.1 {
          if j > 0 {
            ignore(add(line, "span", text=", "))
          }
          let link = add(line, "a", text=self.graph.nodes[index].work_item_id)
          link.set_with_string("href", "#node-\{index}")
          @dom.listen(link, "click", fn() { self.focus_on(index, reveal=true) })
        }
      }
      let button = add(card, "button", text="Explore this item")
      button.set_with_string("type", "button")
      mark(button, "select", i)
      self.buttons.push(button)
      @dom.listen(button, "click", fn() { self.focus_on(i) })
    }
  }
}

///|
fn mount() -> Unit raise {
  let raw : String = @dom.get("graph-data").get_with_string("textContent")
  guard @json.parse(raw)
    is { "report": data, "products": products, "authoring": author, .. } else {
    fail("missing graph data")
  }
  let report : @topology.Report = @json.from_json(data)
  let restored = match author {
    { "resume": value, .. } => value
    _ => Json::null()
  }
  let state = match author {
    { "source_text": String(source), .. } =>
      Some(editor(source, report, restored))
    _ => None
  }
  let view = View::{
    products: @json.from_json(products),
    author: state,
    report,
    graph: @topology.graph(report.nodes),
    focus: -1,
    cards: @dom.elements("[data-index]"),
    layers: @dom.elements("[data-layer]"),
    buttons: @dom.elements("[data-select]"),
  }
  @dom.on("search", "input", fn() { view.update() })
  @dom.on("product", "change", fn() { view.update() })
  @dom.on("focus", "change", fn() { view.focus_on(selection("focus")) })
  @dom.on("scope", "change", fn() { view.update() })
  @dom.on("reset", "click", fn() { view.focus_on(-1, reveal=true) })
  for button in view.buttons {
    button.set_with_string("hidden", false)
    @dom.listen(button, "click", fn() {
      view.focus_on(dataset(button, "select"))
    })
  }
  for link in @dom.elements("[data-link]") {
    @dom.listen(link, "click", fn() {
      view.focus_on(dataset(link, "link"), reveal=true)
    })
  }
  if state is Some(ed) {
    view.bind(ed)
    if restored != Json::null() {
      view.rebuild(ed)
      @dom.content(
        "edit-message", "Saved plan restored. Review its changes or continue editing before download.",
      )
    }
  }
  @dom.get("controls").set_with_string("hidden", false)
  view.update()
}
