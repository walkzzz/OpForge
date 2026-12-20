///|
test "OPFORGE_VERSION has three non-empty parts" {
  let parts = @shared.OPFORGE_VERSION.split(".").collect()
  assert_eq(parts.length(), 3)
  for part in parts {
    assert_true(part.length() > 0)
  }
}
