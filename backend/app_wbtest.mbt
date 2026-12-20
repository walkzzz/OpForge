///|
async test "read_text_optional returns content or none" {
  let existing = read_text_optional(INDEX_HTML_PATH)
  assert_true(existing is Some(_))
  let missing = read_text_optional(
    "specs/001-sprint-0.1.1-fullstack-skeleton/does-not-exist.txt",
  )
  assert_eq(missing, None)
}

///|
async test "response_for_route handles index missing and frontend missing" {
  let missing_index = response_for_route(
    Index,
    "path/that/does/not/exist/index.html",
    FRONTEND_JS_PATH,
  )
  assert_eq(missing_index.status, 500)
  let parsed : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(missing_index.body),
  )
  assert_eq(parsed.error.code, "INTERNAL_ERROR")

  let html = response_for_route(Index, INDEX_HTML_PATH, FRONTEND_JS_PATH)
  assert_eq(html.status, 200)
  assert_true(html.content_type.has_prefix("text/html"))
  assert_true(html.body.contains("id=\"app\""))

  let missing_js = response_for_route(
    FrontendJs,
    INDEX_HTML_PATH,
    "path/that/does/not/exist/frontend.js",
  )
  assert_eq(missing_js.status, 503)
  let js_error : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(missing_js.body),
  )
  assert_eq(js_error.error.code, "FRONTEND_NOT_BUILT")

  let not_found = response_for_route(
    NotFound("/nope"),
    INDEX_HTML_PATH,
    FRONTEND_JS_PATH,
  )
  assert_eq(not_found.status, 404)
}

///|
test "resolve_addr_text_from trims, defaults and rejects blank" {
  assert_eq(resolve_addr_text_from(None), "127.0.0.1:8080")
  assert_eq(resolve_addr_text_from(Some("   ")), "127.0.0.1:8080")
  assert_eq(resolve_addr_text_from(Some(" 127.0.0.1:9090 ")), "127.0.0.1:9090")
}

///|
test "parse_listen_addr accepts valid and rejects invalid" {
  assert_true(parse_listen_addr("127.0.0.1:8080") is Some(_))
  assert_eq(parse_listen_addr("not-an-address"), None)
  assert_eq(parse_listen_addr("127.0.0.1"), None)
}

///|
test "backend messages and exit codes follow contract" {
  assert_eq(EXIT_FAILURE, 1)
  assert_eq(
    missing_index_message("backend/index.html"),
    "opforge backend: missing backend/index.html; run from the repository root",
  )
  assert_eq(
    request_log_message("GET", "/api/v1/health", 200),
    "opforge backend: GET /api/v1/health -> 200",
  )
  assert_eq(
    invalid_addr_message("bad"),
    "opforge backend: invalid OPFORGE_ADDR 'bad' (expected ip:port)",
  )
  assert_eq(
    listening_message("127.0.0.1:8080"),
    "opforge backend listening on http://127.0.0.1:8080",
  )
}

///|
test "resolve_addr_text reads OPFORGE_ADDR with default fallback" {
  let previous = @env.get_env_var("OPFORGE_ADDR")
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_ADDR", value)
    None => @env.unset_env_var("OPFORGE_ADDR")
  })
  @env.unset_env_var("OPFORGE_ADDR")
  assert_eq(resolve_addr_text(), "127.0.0.1:8080")
  @env.set_env_var("OPFORGE_ADDR", " 127.0.0.1:9090 ")
  assert_eq(resolve_addr_text(), "127.0.0.1:9090")
}
