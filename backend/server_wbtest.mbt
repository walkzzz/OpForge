///|
async test "server integration: health, index and unknown route" {
  let dir = @fs.tmpdir(prefix="opforge-server-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port
  @async.with_task_group <| group => {
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever((request, conn) => handle_request(request, conn, store))
    }
    let base = "http://127.0.0.1:\{port}"

    let (health_header, health_body) = @http.get("\{base}/api/v1/health")
    assert_eq(health_header.code, 200)
    let parsed_health : @shared.HealthResponse = @json.from_json(
      @json.parse(health_body.text()),
    )
    assert_eq(parsed_health, @shared.HealthResponse::ok())

    let (unknown_header, unknown_body) = @http.get("\{base}/api/v1/unknown")
    assert_eq(unknown_header.code, 404)
    let parsed_error : @shared.ApiErrorEnvelope = @json.from_json(
      @json.parse(unknown_body.text()),
    )
    assert_eq(parsed_error.error.code, "NOT_FOUND")

    let (index_header, index_body) = @http.get("\{base}/")
    assert_eq(index_header.code, 200)
    assert_true(index_body.text().contains("id=\"app\""))
    assert_true(index_body.text().contains("/frontend.js"))

    let (js_header, js_body) = @http.get("\{base}/frontend.js")
    if @fs.exists(FRONTEND_JS_PATH) {
      assert_eq(js_header.code, 200)
      assert_eq(
        js_header.headers.get("Content-Type"),
        Some("application/javascript; charset=utf-8"),
      )
    } else {
      assert_eq(js_header.code, 503)
      let js_error : @shared.ApiErrorEnvelope = @json.from_json(
        @json.parse(js_body.text()),
      )
      assert_eq(js_error.error.code, "FRONTEND_NOT_BUILT")
    }
  }
}
