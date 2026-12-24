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

///|
test "query parsing and operator filter validation" {
  let params = parse_query_map(
    "/api/v1/operators?category=text&page=2&flag&empty=",
  )
  assert_eq(params.get("category"), Some("text"))
  assert_eq(params.get("page"), Some("2"))
  assert_eq(params.get("flag"), Some(""))
  assert_eq(params.get("empty"), Some(""))
  assert_eq(parse_query_map("/api/v1/operators").length(), 0)
  assert_eq(query_string("/api/v1/operators?a=1#frag"), "a=1")
  assert_eq(query_string("/api/v1/operators"), "")
  let filter = match
    parse_operator_filter(
      "/api/v1/operators?category=text&modality=text&tag=basic&status=ACTIVE&keyword=length&page=2&page_size=5",
    ) {
    Ok(value) => value
    Err(error) => abort("filter parse failed: \{error.message}")
  }
  assert_eq(filter.category, Some("text"))
  assert_eq(filter.modality, Some("text"))
  assert_eq(filter.tag, Some("basic"))
  assert_eq(filter.status, Some(@shared.OperatorStatus::Active))
  assert_eq(filter.keyword, Some("length"))
  assert_eq(filter.page, 2)
  assert_eq(filter.page_size, 5)
  // Case-insensitive status values and defaults.
  let defaults = match parse_operator_filter("/api/v1/operators?status=draft") {
    Ok(value) => value
    Err(error) => abort("default filter failed: \{error.message}")
  }
  assert_eq(defaults.status, Some(@shared.OperatorStatus::Draft))
  assert_eq(defaults.page, 1)
  assert_eq(defaults.page_size, 20)
  let deprecated = match
    parse_operator_filter("/api/v1/operators?status=Deprecated") {
    Ok(value) => value
    Err(error) => abort("deprecated filter failed: \{error.message}")
  }
  assert_eq(deprecated.status, Some(@shared.OperatorStatus::Deprecated))
  // Invalid numbers and statuses produce validation errors.
  match parse_operator_filter("/api/v1/operators?page=abc") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected page error")
  }
  match parse_operator_filter("/api/v1/operators?page_size=abc") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected page_size error")
  }
  match parse_operator_filter("/api/v1/operators?status=bogus") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected status error")
  }
}

///|
test "descriptor body decoding rejects invalid input" {
  let invalid = decode_operator_descriptor_from_text("not json")
  match invalid {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InvalidJson)
    Ok(_) => abort("expected invalid JSON error")
  }
  let missing = decode_operator_descriptor_from_text("{\"id\":\"x\"}")
  match missing {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected missing field error")
  }
  let descriptor = @shared.OperatorDescriptor::new("x", "X", "1.0.0")
  let valid = decode_operator_descriptor_from_text(
    descriptor.to_json().stringify(),
  )
  match valid {
    Ok(value) => assert_eq(value.id, "x")
    Err(error) => abort("expected valid descriptor: \{error.message}")
  }
}

///|
test "pipeline body decoding rejects invalid input" {
  let invalid = decode_pipeline_from_text("not json")
  match invalid {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InvalidJson)
    Ok(_) => abort("expected invalid JSON error")
  }
  let missing = decode_pipeline_from_text("{\"id\":\"p\"}")
  match missing {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected missing field error")
  }
  let pipeline = @shared.PipelineDefinition::new("p", "Pipeline")
  let valid = decode_pipeline_from_text(pipeline.to_json().stringify())
  match valid {
    Ok(value) => assert_eq(value.id, "p")
    Err(error) => abort("expected valid pipeline: \{error.message}")
  }
}

///|
test "run request decoding handles direct pipeline and wrapper" {
  let pipeline = @shared.PipelineDefinition::new("p", "Pipeline")
  let direct = decode_run_request_from_text(pipeline.to_json().stringify())
  match direct {
    Ok(request) =>
      match request.pipeline {
        Some(value) => assert_eq(value.id, "p")
        None => abort("missing direct pipeline")
      }
    Err(error) => abort("direct decode failed: \{error.message}")
  }
  let wrapper = decode_run_request_from_text(
    "{\"run_id\":\"run-1\",\"pipeline_id\":\"p\",\"max_retries\":2,\"timeout_ms\":500}",
  )
  match wrapper {
    Ok(request) => {
      assert_eq(request.run_id, Some("run-1"))
      assert_eq(request.pipeline_id, Some("p"))
      assert_eq(request.max_retries, Some(2))
      assert_eq(request.timeout_ms, Some(500))
    }
    Err(error) => abort("wrapper decode failed: \{error.message}")
  }
  match decode_run_request_from_text("not json") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InvalidJson)
    Ok(_) => abort("expected invalid run request")
  }
  match decode_run_request_from_text("{\"unexpected\":true}") {
    Ok(request) => {
      assert_eq(request.pipeline, None)
      assert_eq(request.pipeline_id, None)
    }
    Err(_) => abort("expected permissive wrapper decode")
  }
}

///|
test "run options parse max_parallel_steps with validation" {
  let base = @shared.RunRequest::new()
  match parse_run_options(base) {
    Ok(options) => assert_eq(options.max_parallel_steps, 1)
    Err(error) => abort("default options failed: \{error.message}")
  }
  match parse_run_options({ ..base, max_parallel_steps: Some(4), }) {
    Ok(options) => assert_eq(options.max_parallel_steps, 4)
    Err(error) => abort("positive parallelism failed: \{error.message}")
  }
  match parse_run_options({ ..base, max_parallel_steps: Some(0), }) {
    Err(error) => {
      assert_eq(error.code, @shared.ErrorCode::ValidationError)
      assert_true(error.message.contains("max_parallel_steps"))
    }
    Ok(_) => abort("expected zero parallelism rejection")
  }
  match parse_run_options({ ..base, max_parallel_steps: Some(-2), }) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected negative parallelism rejection")
  }
}

///|
test "max body bytes configuration falls back to default" {
  assert_eq(resolve_max_body_bytes_from(None), DEFAULT_MAX_BODY_BYTES)
  assert_eq(resolve_max_body_bytes_from(Some("2048")), 2048)
  assert_eq(resolve_max_body_bytes_from(Some(" 64 ")), 64)
  assert_eq(resolve_max_body_bytes_from(Some("0")), DEFAULT_MAX_BODY_BYTES)
  assert_eq(resolve_max_body_bytes_from(Some("-5")), DEFAULT_MAX_BODY_BYTES)
  assert_eq(resolve_max_body_bytes_from(Some("abc")), DEFAULT_MAX_BODY_BYTES)
  assert_eq(resolve_max_body_bytes_from(Some("")), DEFAULT_MAX_BODY_BYTES)
}

///|
test "request timeout concurrency and json limits" {
  assert_eq(resolve_request_timeout_ms_from(None), DEFAULT_REQUEST_TIMEOUT_MS)
  assert_eq(resolve_request_timeout_ms_from(Some(" 500 ")), 500)
  assert_eq(
    resolve_request_timeout_ms_from(Some("0")),
    DEFAULT_REQUEST_TIMEOUT_MS,
  )
  assert_eq(
    resolve_request_timeout_ms_from(Some("abc")),
    DEFAULT_REQUEST_TIMEOUT_MS,
  )
  assert_eq(resolve_max_concurrency_from(Some("8")), 8)
  assert_eq(resolve_max_concurrency_from(Some("-1")), DEFAULT_MAX_CONCURRENCY)
  assert_eq(resolve_max_concurrency_from(None), DEFAULT_MAX_CONCURRENCY)
  let deep = "{\"schema_version\":\"1.0\",\"id\":\"p\",\"x\":" +
    "[".repeat(80) +
    "1" +
    "]".repeat(80) +
    "}"
  match decode_pipeline_from_text(deep) {
    Err(error) => {
      assert_eq(error.code, @shared.ErrorCode::InvalidJson)
      assert_true(error.message.contains("depth"))
    }
    Ok(_) => abort("expected json depth rejection")
  }
  let huge = " ".repeat(@shared.DEFAULT_JSON_MAX_CHARS + 1)
  match decode_pipeline_from_text(huge) {
    Err(error) => {
      assert_eq(error.code, @shared.ErrorCode::InvalidJson)
      assert_true(error.message.contains("size limit"))
    }
    Ok(_) => abort("expected json size rejection")
  }
  match decode_run_request_from_text("[".repeat(80) + "]".repeat(80)) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InvalidJson)
    Ok(_) => abort("expected run request json limit rejection")
  }
}

///|
async test "response_for_route covers health, frontend present and fallback" {
  let health = response_for_route(Health, INDEX_HTML_PATH, FRONTEND_JS_PATH)
  assert_eq(health.status, 200)
  let dir = @fs.tmpdir(prefix="opforge-app-")
  let js_path = "\{dir}/frontend.js"
  @fs.write_text(js_path, "console.log(1)")
  let js = response_for_route(FrontendJs, INDEX_HTML_PATH, js_path)
  assert_eq(js.status, 200)
  assert_true(js.body.contains("console.log"))
  let fallback = response_for_route(
    ListOperators,
    INDEX_HTML_PATH,
    FRONTEND_JS_PATH,
  )
  assert_eq(fallback.status, 500)
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
