///|
test "inventory order is lexical even for different length names" {
  assert_true(sorted(["z", "aaa", "b", "a"]) == ["a", "aaa", "b", "z"])
}

///|
test "negative fixtures cannot satisfy a different scope proof" {
  let f : Finding = {
    path: "probe.mbt",
    line: 1,
    rule: "SCOPE009",
    reason: "probe",
    symbol: Some("x"),
  }
  assert_true(observed([f], 0).is_empty())
  assert_true(observed([f], 5) == ["x"])
}
