///|
extern "js" fn construct(
  ctor : @js.Value,
  args : FixedArray[@js.Value],
) -> @js.Value = "Reflect.construct"

///|
fn input(id : String, value : String, event~ : String = "change") -> Unit {
  @dom.set(id, value)
  let signal = construct(@js.globalThis.get_with_string("Event"), [
    @dom.value(event),
  ])
  @dom.invoke(@dom.get(id), "dispatchEvent", [signal])
}

///|
fn click(id : String) -> Unit {
  @dom.invoke(@dom.get(id), "click", [])
}

///|
fn disabled(id : String) -> Bool {
  @dom.get(id).get_with_string("disabled")
}

///|
fn text(id : String) -> String {
  @dom.get(id).get_with_string("textContent")
}

///|
fn contains(id : String, part : String) -> Unit raise {
  guard text(id).contains(part) else {
    fail("expected " + part + " in " + id + ", got " + text(id))
  }
}

///|
fn visible(selector : String) -> Int32 {
  @dom.elements(selector)
  .filter(node => !(node.get_with_string("hidden") : Bool))
  .length()
}

///|
fn history() -> Unit raise {
  let selector = "article[data-index]"
  assert_eq(visible(selector), 4)
  input("item", "1", event="input")
  assert_eq(visible(selector), 3)
  input("kind", "3", event="input")
  assert_eq(visible(selector), 1)
  input("search", "OUTPUTS/result.txt", event="input")
  assert_eq(visible(selector), 1)
  input("search", "impossible query", event="input")
  assert_eq(visible(selector), 0)
  assert_false(@dom.get("empty").get_with_string("hidden"))
  click("reset")
  assert_eq(visible(selector), 4)
}

///|
fn graph() -> Unit raise {
  assert_true(disabled("scope"))
  assert_eq(visible("[data-index]"), 6)
  input("search", "NO_MATCH", event="input")
  assert_eq(visible("[data-layer]"), 0)
  click("reset")
  input("focus", "3")
  contains("selection", "Direct prerequisites (3)")
  contains("selection", "All prerequisites (4)")
  input("scope", "prerequisites")
  assert_eq(visible("[data-index]"), 5)
  input("focus", "0")
  input("scope", "consumers")
  assert_eq(visible("[data-index]"), 4)
  click("reset")
  assert_true(disabled("scope"))
  assert_eq(visible("[data-index]"), 6)
}

///|
fn edge(target : String, added : Bool) -> Unit {
  input("edit-target", target)
  click(if added { "edit-add" } else { "edit-remove" })
}

///|
fn stage_inputs(value : String) -> Unit {
  input("edit-inputs", value)
  click("edit-inputs-preview")
}

///|
fn timeout(index : String, value : String) -> Unit {
  input("focus", index)
  input("edit-timeout", value)
  click("edit-timeout-preview")
  click("edit-apply")
}

///|
fn change(mode : String) -> Unit raise {
  let initial = ["seed", "steps", "inputs", "timeout", "dependency"].contains(
    mode,
  )
  if initial {
    assert_true(disabled("edit-download"))
    assert_true(disabled("edit-add"))
    input("focus", "1")
    edge("1", true)
    contains("edit-message", "itself")
    edge("0", true)
    contains("edit-message", "already present")
    edge("3", false)
    contains("edit-message", "not present")
    edge("3", true)
    click("edit-apply")
    contains("edit-message", "cycle")
    assert_true(disabled("edit-download"))
    click("edit-cancel")
    assert_true(disabled("edit-apply"))
  } else {
    contains("edit-message", "Saved plan restored")
    assert_true(disabled("edit-undo"))
    assert_false(disabled("edit-download"))
  }
  match mode {
    "dependency" => {
      edge("0", false)
      edge("2", true)
      click("edit-apply")
      input("focus", "3")
      edge("2", false)
      click("edit-apply")
      input("focus", "2")
      edge("0", false)
      click("edit-apply")
      contains(
        "edit-changes", "join transitive prerequisites: [root, left, right] → [left, right]",
      )
      input("focus", "3")
      input("scope", "prerequisites")
      assert_eq(visible("[data-index]"), 3)
      click("edit-reset")
      assert_true(disabled("edit-download"))
      click("edit-undo")
      contains("edit-changes", "left: added [right]; removed [root]")
    }
    "timeout" => {
      for s in ["0", "1.5", "-2", "86400001", "1e4"] {
        input("edit-timeout", s)
        click("edit-timeout-preview")
        contains("edit-message", "integer from 1 to 86400000")
        assert_true(disabled("edit-apply"))
      }
      timeout("0", "1")
      timeout("1", "45000")
      timeout("2", "86400000")
    }
    "inputs" => {
      for s in ["", "../outside", "a\nb\na", "bad//path", "/outside"] {
        stage_inputs(s)
        assert_true(disabled("edit-apply"))
      }
      for
        value in [
          "bad",
          "[]",
          "[null]",
          "[\" \"]",
          "[\"same\",\"same\"]",
          "{}",
          "[\"\\ud800\"]",
          "[\"" + "x".repeat(16385) + "\"]",
        ] {
        input("edit-criteria-json", value)
        click("edit-criteria-preview")
        contains("edit-message", "Provide")
        assert_true(disabled("edit-apply"))
      }
      stage_inputs("requests/alternate.json\nnotes/brief.txt")
      click("edit-apply")
      contains("edit-changes", "alternate.json")
    }
    "seed" => {
      edge("0", false)
      edge("2", true)
      stage_inputs("requests/right.json")
      input("edit-timeout", "45000")
      click("edit-timeout-preview")
      assert_true(disabled("edit-download"))
      click("edit-apply")
    }
    "continue" | "readback" => {
      input("focus", "1")
      contains("selection", "All prerequisites (2)")
      assert_eq(@dom.input("edit-timeout"), "45000")
      assert_eq(@dom.input("edit-inputs"), "requests/right.json")
      click("edit-reset")
      assert_true(disabled("edit-download"))
      click("edit-undo")
      if mode == "continue" {
        timeout("2", "90000")
        click("edit-undo")
        assert_eq(@dom.input("edit-timeout"), "60000")
        timeout("2", "90000")
      }
    }
    "steps" => {
      click("edit-remove-step")
      contains("edit-message", "Repair prerequisites")
      input("edit-new-id", "second-left")
      click("edit-duplicate")
      contains("edit-step-preview", "Pending addition")
      click("edit-cancel")
      input("edit-new-id", "second-left")
      click("edit-duplicate")
      click("edit-apply")
      contains("summary", "5 work items")
      stage_inputs("requests/right.json")
      input("edit-criteria-json", "[\"Review copied result\\n確認\"]")
      click("edit-criteria-preview")
      input("edit-timeout", "45000")
      click("edit-timeout-preview")
      click("edit-apply")
      input("focus", "3")
      edge("2", false)
      edge("4", true)
      click("edit-apply")
      input("focus", "2")
      click("edit-remove-step")
      click("edit-apply")
      contains("summary", "4 work items")
    }
    "steps-resume" => {
      contains("edit-changes", "right: removed declared step")
      contains("edit-changes", "second-left: added declared step")
      input("focus", "3")
      assert_eq(@dom.input("edit-timeout"), "45000")
      contains("edit-criteria", "確認")
    }
    _ => fail("unknown browser test")
  }
  assert_false(disabled("edit-download"))
}

///|
// Only the private verification page loads this program. Observe the actual
// Blob created by the export handler, suppressing the operating-system dialog.
fn capture() -> Unit raise {
  let url_api : @js.Value = @js.globalThis.get_with_string("URL")
  let anchor : @js.Value = @js.globalThis.get_with_string("HTMLAnchorElement")
  let prototype : @js.Value = anchor.get_with_string("prototype")
  let mut clicked = false
  let mut blob : @js.Value = @dom.value(0)
  url_api.set_with_string("createObjectURL", fn(value : @js.Value) {
    blob = value
    "blob:fixture"
  })
  prototype.set_with_string("click", fn() { clicked = true })
  click("edit-download")
  assert_true(clicked)
  assert_eq((blob.get_with_string("type") : String), "application/json")
  let promise : @js.Value = @dom.invoke(blob, "text", [])
  let receive = fn(value : String) {
    @dom.content("test-result", "pass-" + @base64.encode(@utf8.encode(value)))
  }
  @dom.invoke(promise, "then", [@dom.value(receive)])
}

///|
fn run(mode : String) -> Unit raise {
  match mode {
    "timeline" => history()
    "graph" => graph()
    _ => {
      change(mode)
      capture()
      return
    }
  }
  @dom.content("test-result", "pass-")
}

///|
fn main {
  run(text("test-mode")) catch {
    e => @dom.content("test-result", "failed " + e.to_string())
  }
}
