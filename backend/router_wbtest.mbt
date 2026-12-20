///|
test "health route returns ok response" {
  assert_true(resolve_route("GET", "/api/v1/health") is Health)
  let response = health_response()
  assert_eq(response.status, 200)
  assert_eq(response.reason, "OK")
  assert_true(response.content_type.has_prefix("application/json"))
  let parsed : @shared.HealthResponse = @json.from_json(
    @json.parse(body_of(response)),
  )
  assert_eq(parsed, @shared.HealthResponse::ok())
}

///|
test "unknown routes return structured 404 payload" {
  assert_true(
    resolve_route("GET", "/api/v1/unknown") is NotFound("/api/v1/unknown"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/health") is NotFound("/api/v1/health"),
  )
  let response = not_found_response("/api/v1/unknown")
  assert_eq(response.status, 404)
  let parsed : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(body_of(response)),
  )
  assert_eq(parsed.error.code, "NOT_FOUND")
  assert_eq(parsed.error.message, "route not found: /api/v1/unknown")
}

///|
test "static routes map index and frontend bundle" {
  assert_eq(INDEX_HTML_PATH, "backend/index.html")
  assert_eq(FRONTEND_JS_PATH, "_build/js/debug/build/frontend/frontend.js")
  assert_true(resolve_route("GET", "/") is Index)
  assert_true(resolve_route("GET", "/frontend.js") is FrontendJs)
  assert_true(resolve_route("GET", "/frontend.js?v=1") is FrontendJs)
  assert_true(resolve_route("GET", "/api/v1/health?debug=1") is Health)
}

///|
test "static response content types are exact" {
  let js = javascript_response("console.log(1)")
  assert_eq(js.content_type, "application/javascript; charset=utf-8")
  let html = html_response("<div>ok</div>")
  assert_eq(html.content_type, "text/html; charset=utf-8")
}

///|
test "missing frontend bundle returns 503 with build hint" {
  let response = frontend_not_built_response()
  assert_eq(response.status, 503)
  let parsed : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(body_of(response)),
  )
  assert_eq(parsed.error.code, "FRONTEND_NOT_BUILT")
  assert_true(parsed.error.message.contains("moon build frontend --target js"))
}

///|
test "internal error does not leak details" {
  let response = internal_error_response()
  assert_eq(response.status, 500)
  let parsed : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(body_of(response)),
  )
  assert_eq(parsed.error.code, "INTERNAL_ERROR")
  assert_eq(parsed.error.message, "internal server error")
}

///|
test "path_only strips query and fragment" {
  assert_eq(path_only("/a/b?x=1"), "/a/b")
  assert_eq(path_only("/a/b#frag"), "/a/b")
  assert_eq(path_only("/a/b?x=1#frag"), "/a/b")
}
