///|
priv struct Row {
  item : Int32
  kind : Int32
  text : String
}

///|
fn main {
  let raw : String = @dom.get("timeline-data").get_with_string("textContent")
  let values : @js.Value = @dom.invoke(
    @js.globalThis.get_with_string("JSON"),
    "parse",
    [@dom.value(raw)],
  )
  let rows = Array::makei(values.get_with_string("length"), i => {
    let node : @js.Value = values.get_with_index(i)
    Row::{
      item: node.get_with_string("item"),
      kind: node.get_with_string("kind"),
      text: node.get_with_string("text"),
    }
  })
  let cards = @dom.elements("article[data-index]")
  guard cards.length() == rows.length() else { return }
  let search = rows.map(row => @dom.lower(row.text))
  fn update() {
    let query = @dom.lower(@dom.input("search"))
    let item = @dom.input("item")
    let kind = @dom.input("kind")
    let mut count = 0
    for i, row in rows {
      let show = (item == "" || item == row.item.to_string()) &&
        (kind == "" || kind == row.kind.to_string()) &&
        search[i].contains(query)
      cards[i].set_with_string("hidden", !show)
      if show {
        count += 1
      }
    }
    @dom.content("count", "\{count} of \{rows.length()} events")
    @dom.get("empty").set_with_string("hidden", count != 0)
  }
  for key in ["item", "kind", "search"] {
    @dom.on(key, "input", update)
  }
  @dom.on("reset", "click", fn() {
    for key in ["item", "kind", "search"] {
      @dom.set(key, "")
    }
    update()
  })
  let nav : @js.Value = @dom.invoke(@dom.document(), "querySelector", [
    @dom.value("nav"),
  ])
  nav.set_with_string("hidden", false)
  update()
}
