///|
test "json structural scan handles escaped string characters" {
  // Escaped quote inside a string must not close the string / affect depth.
  match validate_json_limits("\"a\\\"b\"", 100, 10) {
    Ok(_) => ()
    Err(message) => abort("expected ok, got: \{message}")
  }
  // Escaped backslash is also handled.
  match validate_json_limits("\"a\\\\b\"", 100, 10) {
    Ok(_) => ()
    Err(message) => abort("expected ok, got: \{message}")
  }
  // Unterminated string is rejected.
  match validate_json_limits("\"abc", 100, 10) {
    Ok(_) => abort("expected error for unterminated string")
    Err(message) => assert_true(message.length() > 0)
  }
  // parse_json_limited accepts JSON containing an escaped quote.
  match parse_json_limited("{\"k\":\"a\\\"b\"}", 100, 10) {
    Ok(_) => ()
    Err(message) => abort("expected ok, got: \{message}")
  }
}
