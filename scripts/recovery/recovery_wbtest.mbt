///|
test "the product restart probe uses the observer, independent of budget checks" {
  let base : Soak = {
    flow: "test",
    book: "",
    claw: "",
    gate: "gate",
    cycles: Some(1),
    hours: 1.0,
    interval: 0.0,
    output: "unused",
  }
  assert_true(!base.commands().any(c => c.0 == "product-restart"))
  let revision = { ..base, book: "observer", gate: "", }
  assert_true(
    revision
    .commands()
    .contains(
      ("product-restart", ["product-restart-harness", "test", "observer"]),
    ),
  )
  assert_true(!revision.commands().any(c => c.0 == "budget-exhaustion"))
}

///|
test "actor references are relative to the private fixture" {
  for part in ["../private", "/outside", "tmp/../../other", "a//b", "a\\b"] {
    assert_true((Some(relative("root", part)) catch { _ => None }) is None)
  }
  assert_eq(relative("root", "books/draft.json"), "root/books/draft.json")
}

///|
test "diagnostic tails preserve unicode and cycle metadata" {
  assert_eq(tail("x" + "🧪".repeat(2000)), "🧪".repeat(2000))
  let data = fixtures()
  assert_true(
    get(get(data, refs[3]), "physical_effects_allowed") == Json(false),
  )
  assert_true(
    get(get(data, refs[3]), "external_effects_allowed") == Json(false),
  )
}
