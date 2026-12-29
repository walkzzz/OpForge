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
test "worker routes resolve lifecycle operations" {
  assert_true(resolve_route("POST", "/api/v1/workers") is RegisterWorker)
  assert_true(resolve_route("GET", "/api/v1/workers") is ListWorkers)
  assert_true(
    resolve_route("GET", "/api/v1/workers/local-1") is GetWorker("local-1"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/workers/local-1/heartbeat")
    is HeartbeatWorker("local-1"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/workers/local-1")
    is DeleteWorker("local-1"),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/workers")
    is MethodNotAllowed("/api/v1/workers"),
  )
  assert_true(
    resolve_route("GET", "/api/v1/workers/local-1/heartbeat")
    is MethodNotAllowed("/api/v1/workers/local-1/heartbeat"),
  )
}

///|
test "unknown routes return structured 404 payload" {
  assert_true(
    resolve_route("GET", "/api/v1/unknown") is NotFound("/api/v1/unknown"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/health")
    is MethodNotAllowed("/api/v1/health"),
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

///|
test "operator routes resolve methods and segments" {
  assert_true(resolve_route("POST", "/api/v1/operators") is RegisterOperator)
  assert_true(resolve_route("GET", "/api/v1/operators?x=1") is ListOperators)
  assert_true(
    resolve_route("GET", "/api/v1/operators/text.length")
    is GetOperator("text.length"),
  )
  assert_true(
    resolve_route("GET", "/api/v1/operators/text.length/versions/1.0.0")
    is GetOperatorVersion("text.length", "1.0.0"),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/operators/text.length/versions/1.0.0")
    is UpdateOperatorVersion("text.length", "1.0.0"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/operators/text.length/versions/1.0.0")
    is DeleteOperatorVersion("text.length", "1.0.0"),
  )
  assert_true(
    resolve_route(
      "POST", "/api/v1/operators/text.length/versions/1.0.0/activate",
    )
    is ActivateOperatorVersion("text.length", "1.0.0"),
  )
  assert_true(
    resolve_route(
      "POST", "/api/v1/operators/text.length/versions/1.0.0/deprecate",
    )
    is DeprecateOperatorVersion("text.length", "1.0.0"),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/operators/text.length")
    is MethodNotAllowed("/api/v1/operators/text.length"),
  )
  assert_true(
    resolve_route(
      "GET", "/api/v1/operators/text.length/versions/1.0.0/activate",
    )
    is MethodNotAllowed("/api/v1/operators/text.length/versions/1.0.0/activate"),
  )
}

///|
test "error_response maps codes to statuses and unified envelope" {
  let cases = [
    (@shared.OpforgeError::validation("v"), 400, "VALIDATION_ERROR"),
    (@shared.OpforgeError::not_found("n"), 404, "NOT_FOUND"),
    (@shared.OpforgeError::conflict("c"), 409, "CONFLICT"),
    (@shared.OpforgeError::execution_failed("e"), 500, "EXECUTION_FAILED"),
    (@shared.OpforgeError::timeout("t"), 408, "TIMEOUT"),
    (@shared.OpforgeError::cancelled("x"), 409, "CANCELLED"),
    (@shared.OpforgeError::internal("i"), 500, "INTERNAL_ERROR"),
  ]
  for case in cases {
    let (error, expected_status, expected_code) = case
    let response = error_response(error)
    assert_eq(response.status, expected_status)
    let parsed : @shared.ApiResponse[String] = @json.from_json(
      @json.parse(response.body),
    )
    assert_true(!parsed.ok)
    assert_eq(parsed.data, None)
    match parsed.error {
      Some(actual) => assert_eq(actual.code.as_code(), expected_code)
      None => abort("missing error payload")
    }
  }
}

///|
test "success_response wraps data with ok envelope" {
  let response = success_response(201, "Created", "hello")
  assert_eq(response.status, 201)
  assert_eq(response.reason, "Created")
  let parsed : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(response.body),
  )
  assert_true(parsed.ok)
  assert_eq(parsed.data, Some("hello"))
  assert_eq(parsed.error, None)
}

///|
test "pipeline routes resolve only POST" {
  assert_true(
    resolve_route("POST", "/api/v1/pipelines/validate") is ValidatePipeline,
  )
  assert_true(
    resolve_route("POST", "/api/v1/pipelines/plan?dry=1") is PlanPipeline,
  )
  assert_true(
    resolve_route("GET", "/api/v1/pipelines/validate")
    is MethodNotAllowed("/api/v1/pipelines/validate"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/pipelines/unknown")
    is MethodNotAllowed("/api/v1/pipelines/unknown"),
  )
}

///|
test "run routes resolve methods and paths" {
  assert_true(resolve_route("POST", "/api/v1/runs") is CreateRun)
  assert_true(resolve_route("GET", "/api/v1/runs") is ListRuns)
  assert_true(resolve_route("GET", "/api/v1/runs/run-1") is GetRun("run-1"))
  assert_true(
    resolve_route("GET", "/api/v1/runs/run-1/logs?offset=1")
    is GetRunLogs("run-1"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/runs/run-1/cancel") is CancelRun("run-1"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/runs") is MethodNotAllowed("/api/v1/runs"),
  )
  assert_true(
    resolve_route("GET", "/api/v1/runs/run-1/cancel")
    is MethodNotAllowed("/api/v1/runs/run-1/cancel"),
  )
}

///|
test "pipeline CRUD and step log routes resolve" {
  assert_true(resolve_route("GET", "/api/v1/pipelines") is ListPipelines)
  assert_true(resolve_route("POST", "/api/v1/pipelines") is CreatePipeline)
  assert_true(resolve_route("GET", "/api/v1/pipelines/p1") is GetPipeline("p1"))
  assert_true(
    resolve_route("PUT", "/api/v1/pipelines/p1") is UpdatePipeline("p1"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/pipelines/p1") is DeletePipeline("p1"),
  )
  assert_true(
    resolve_route("GET", "/api/v1/runs/r1/steps/s1/logs")
    is GetRunStepLogs("r1", "s1"),
  )
  // Reserved pipeline segments only allow their POST routes.
  assert_true(
    resolve_route("GET", "/api/v1/pipelines/plan")
    is MethodNotAllowed("/api/v1/pipelines/plan"),
  )
  assert_true(
    resolve_route("POST", "/api/v1/runs/r1/steps/s1/logs")
    is MethodNotAllowed("/api/v1/runs/r1/steps/s1/logs"),
  )
  // Unknown paths still return NotFound.
  assert_true(
    resolve_route("GET", "/api/v1/unknown") is NotFound("/api/v1/unknown"),
  )
}

///|
test "new error codes map to http statuses" {
  let cases = [
    (@shared.OpforgeError::invalid_json("j"), 400, "INVALID_JSON"),
    (@shared.OpforgeError::method_not_allowed("m"), 405, "METHOD_NOT_ALLOWED"),
    (@shared.OpforgeError::payload_too_large("p"), 413, "PAYLOAD_TOO_LARGE"),
    (
      @shared.OpforgeError::unsupported_media_type("u"),
      415,
      "UNSUPPORTED_MEDIA_TYPE",
    ),
    (
      @shared.OpforgeError::unprocessable_entity("e"),
      422,
      "UNPROCESSABLE_ENTITY",
    ),
  ]
  for case in cases {
    let (error, expected_status, expected_code) = case
    let response = error_response(error)
    assert_eq(response.status, expected_status)
    let parsed : @shared.ApiResponse[String] = @json.from_json(
      @json.parse(response.body),
    )
    match parsed.error {
      Some(actual) => assert_eq(actual.code.as_code(), expected_code)
      None => abort("missing new error payload")
    }
  }
}

///|
test "internal error response hides internal details" {
  let response = error_response(
    @shared.OpforgeError::internal("secret /tmp/path failed"),
  )
  assert_eq(response.status, 500)
  let parsed : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(response.body),
  )
  match parsed.error {
    Some(error) => {
      assert_eq(error.code, @shared.ErrorCode::InternalError)
      assert_eq(error.message, "internal server error")
    }
    None => abort("missing sanitized error")
  }
}

///|
test "operator routes reject unsupported methods" {
  assert_true(
    resolve_route("DELETE", "/api/v1/operators") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("PATCH", "/api/v1/operators/text.length/versions/1.0.0")
    is MethodNotAllowed(_),
  )
}

///|
test "pipeline and run routes reject unsupported methods" {
  assert_true(resolve_route("PUT", "/api/v1/pipelines") is MethodNotAllowed(_))
  assert_true(resolve_route("PUT", "/api/v1/runs") is MethodNotAllowed(_))
  assert_true(
    resolve_route("PATCH", "/api/v1/pipelines/someid") is MethodNotAllowed(_),
  )
}

///|
test "error code extraction handles non-error bodies" {
  let spec : HttpResponseSpec = {
    status: 500,
    reason: "err",
    content_type: "text/plain",
    body: "not a json error",
  }
  match error_code_from_response(spec) {
    None => ()
    Some(_) => abort("expected none for non-error body")
  }
}

///|
test "operator deprecate and run subroutes reject unsupported methods" {
  assert_true(
    resolve_route("GET", "/api/v1/operators/o/versions/1.0.0/deprecate")
    is MethodNotAllowed(_),
  )
  assert_true(resolve_route("POST", "/api/v1/runs/abc") is MethodNotAllowed(_))
  assert_true(
    resolve_route("POST", "/api/v1/runs/abc/logs") is MethodNotAllowed(_),
  )
}

///|
test "unmatched pipeline path segments return not found" {
  assert_true(resolve_route("GET", "/api/v1/pipelines/a/b/c") is NotFound(_))
}

///|
test "operator generate and batch routes resolve and reject other methods" {
  assert_true(
    resolve_route("POST", "/api/v1/operators/generate") is GenerateOperator,
  )
  assert_true(
    resolve_route("POST", "/api/v1/operators/batch") is BatchRegisterOperator,
  )
  assert_true(
    resolve_route("GET", "/api/v1/operators/generate") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/operators/batch") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/operators/generate") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/operators/batch") is MethodNotAllowed(_),
  )
  // Neighbouring operator routes stay unchanged.
  assert_true(resolve_route("POST", "/api/v1/operators") is RegisterOperator)
  assert_true(
    resolve_route("GET", "/api/v1/operators/gen.affix")
    is GetOperator("gen.affix"),
  )
}

///|
test "analytics compositions route resolves GET only" {
  assert_true(
    resolve_route("GET", "/api/v1/analytics/compositions") is MineCompositions,
  )
  assert_true(
    resolve_route(
      "GET", "/api/v1/analytics/compositions?min_support=2&max_results=5",
    )
    is MineCompositions,
  )
  assert_true(
    resolve_route("POST", "/api/v1/analytics/compositions")
    is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/analytics/compositions")
    is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/analytics/compositions")
    is MethodNotAllowed(_),
  )
  assert_true(resolve_route("GET", "/api/v1/analytics/unknown") is NotFound(_))
  assert_true(
    resolve_route("GET", "/api/v1/analytics/compositions/extra") is NotFound(_),
  )
}

///|
test "pipeline suggestion route resolves POST only" {
  assert_true(
    resolve_route("POST", "/api/v1/pipelines/suggest") is SuggestPipeline,
  )
  assert_true(
    resolve_route("GET", "/api/v1/pipelines/suggest") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/pipelines/suggest-id")
    is GetPipeline("suggest-id"),
  )
}

///|
test "knowledge routes resolve collection search and item methods" {
  assert_true(resolve_route("GET", "/api/v1/knowledge") is ListKnowledge)
  assert_true(resolve_route("POST", "/api/v1/knowledge") is IngestKnowledge)
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/search") is SearchKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/search") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/answer") is AnswerKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/answer") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/hybrid-search")
    is HybridSearchKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/hybrid-search")
    is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/page") is ListKnowledgePage,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/page?page=2") is ListKnowledgePage,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/page") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/kb-1") is GetKnowledge("kb-1"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/kb-1") is DeleteKnowledge("kb-1"),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/page") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/kb-1/extra") is NotFound(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/kb-1") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/kb-1/extra") is NotFound(_),
  )
}

///|
test "knowledge stats and batch delete routes resolve reserved methods" {
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/stats") is GetKnowledgeStats,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/stats?unused=1")
    is GetKnowledgeStats,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/stats") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/stats") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/knowledge/stats") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/batch-delete")
    is BatchDeleteKnowledge,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/batch-delete?force=1")
    is BatchDeleteKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/batch-delete")
    is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/batch-delete")
    is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/batch-delete/extra") is NotFound(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/stats/extra") is NotFound(_),
  )
}

///|
test "knowledge export and import routes resolve reserved methods" {
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/export") is ExportKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/export?tag=agent")
    is ExportKnowledge,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/export") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/export") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/import") is ImportKnowledge,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/import?overwrite=1")
    is ImportKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/import") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("PUT", "/api/v1/knowledge/import") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/import/extra") is NotFound(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/export/extra") is NotFound(_),
  )
}

///|
test "knowledge purge route resolves reserved post method" {
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/purge") is PurgeKnowledge,
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/purge?dry_run=1") is PurgeKnowledge,
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/purge") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("DELETE", "/api/v1/knowledge/purge") is MethodNotAllowed(_),
  )
  assert_true(
    resolve_route("POST", "/api/v1/knowledge/purge/extra") is NotFound(_),
  )
  assert_true(
    resolve_route("GET", "/api/v1/knowledge/purge/extra") is NotFound(_),
  )
}
