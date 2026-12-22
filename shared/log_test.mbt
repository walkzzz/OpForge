///|
test "log level parsing and threshold" {
  assert_eq(@shared.parse_log_level("debug"), Some(@shared.Debug))
  assert_eq(@shared.parse_log_level(" INFO "), Some(@shared.Info))
  assert_eq(@shared.parse_log_level("warn"), Some(@shared.Warn))
  assert_eq(@shared.parse_log_level("warning"), Some(@shared.Warn))
  assert_eq(@shared.parse_log_level("Warning"), Some(@shared.Warn))
  assert_eq(@shared.parse_log_level("ERROR"), Some(@shared.Error))
  assert_eq(@shared.parse_log_level("bogus"), None)
  assert_eq(@shared.resolve_log_level_from(None), @shared.Info)
  assert_eq(@shared.resolve_log_level_from(Some("")), @shared.Info)
  assert_eq(@shared.resolve_log_level_from(Some("debug")), @shared.Debug)
  assert_eq(@shared.resolve_log_level_from(Some("nope")), @shared.Info)
  assert_eq(@shared.Debug.as_code(), "DEBUG")
  assert_eq(@shared.Info.as_code(), "INFO")
  assert_eq(@shared.Warn.as_code(), "WARN")
  assert_eq(@shared.LogLevel::Error.as_code(), "ERROR")
  assert_true(@shared.log_level_enabled(@shared.Info, @shared.Warn))
  assert_true(@shared.log_level_enabled(@shared.Error, @shared.Error))
  assert_true(@shared.log_level_enabled(@shared.Warn, @shared.Warn))
  assert_true(!@shared.log_level_enabled(@shared.Warn, @shared.Info))
  assert_true(@shared.log_level_enabled(@shared.Warn, @shared.Error))
  assert_true(@shared.log_level_enabled(@shared.Debug, @shared.Debug))
  assert_true(!@shared.log_level_enabled(@shared.Warn, @shared.Debug))
  assert_true(!@shared.log_level_enabled(@shared.Error, @shared.Warn))
  assert_true(!@shared.log_level_enabled(@shared.Info, @shared.Debug))
}

///|
test "structured log line contains fields and escapes text" {
  let entry = @shared.LogEntry::new(
      1700000000000L,
      @shared.Info,
      "backend",
      "hello \"world\"",
    )
    .with_request(Some("req-1"))
    .with_run(Some("run-1"))
    .with_error_code(Some("VALIDATION_ERROR"))
  let line = @shared.format_log_line(entry)
  assert_true(line.has_prefix("{\"ts\":1700000000000,"))
  let parsed = @json.parse(line) catch { _ => abort("invalid log json") }
  match parsed {
    {
      "ts": Number(ts, ..),
      "level": "INFO",
      "component": "backend",
      "message": "hello \"world\"",
      "request_id": "req-1",
      "run_id": "run-1",
      "error_code": "VALIDATION_ERROR",
      ..
    } => assert_true(ts == 1700000000000.0)
    _ => abort("unexpected log line: \{line}")
  }
  let minimal = @shared.format_log_line(
    @shared.LogEntry::new(42L, @shared.Debug, "mcp", "ping")
    .with_request(None)
    .with_run(Some(""))
    .with_error_code(None),
  )
  let minimal_parsed = @json.parse(minimal) catch {
    _ => abort("invalid minimal log json")
  }
  match minimal_parsed {
    Object(fields) => {
      assert_eq(fields.length(), 4)
      assert_true(!fields.contains("request_id"))
      assert_true(!fields.contains("run_id"))
      assert_true(!fields.contains("error_code"))
    }
    _ => abort("expected json object")
  }
}

///|
test "json limits enforce depth size and string boundaries" {
  assert_true(
    @shared.validate_json_limits("{\"a\":[1,2,{\"b\":\"}]\"}]}", 1000, 10)
    is Ok(_),
  )
  assert_true(
    @shared.validate_json_limits("[[[]]]", 1000, 2)
    is Err("JSON nesting depth exceeds limit of 2"),
  )
  assert_true(
    @shared.validate_json_limits("{\"a\":1}", 3, 10)
    is Err("JSON document exceeds size limit of 3 characters"),
  )
  assert_true(
    @shared.validate_json_limits("\"not closed", 1000, 10)
    is Err("invalid JSON string"),
  )
  assert_true(
    @shared.validate_json_limits("}", 1000, 10) is Err("invalid JSON structure"),
  )
  let ok = match @shared.parse_json_limited("{\"a\":[1,2]}", 100, 4) {
    Ok(value) => value
    Err(message) => abort(message)
  }
  assert_true(ok is { "a": Array(_), .. })
  assert_true(
    @shared.parse_json_limited("not json", 100, 4) is Err("invalid JSON"),
  )
  assert_true(
    @shared.parse_json_limited("[[[[1]]]]", 100, 3)
    is Err("JSON nesting depth exceeds limit of 3"),
  )
}
