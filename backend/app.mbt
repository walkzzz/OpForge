///|
/// Read a UTF-8 text file, returning `None` when it cannot be read.
async fn read_text_optional(path : String) -> String? {
  Some(@fs.read_text(path)) catch {
    _ => None
  }
}

///|
/// Build the HTTP response for a resolved route with injectable static paths.
/// Keeping path lookup injectable makes failure branches unit-testable.
async fn response_for_route(
  route : Route,
  index_html_path : String,
  frontend_js_path : String,
) -> HttpResponseSpec {
  match route {
    Health => health_response()
    Index =>
      match read_text_optional(index_html_path) {
        Some(html) => html_response(html)
        None => {
          eprintln(missing_index_message(index_html_path))
          internal_error_response()
        }
      }
    FrontendJs =>
      match read_text_optional(frontend_js_path) {
        Some(js) => javascript_response(js)
        None => frontend_not_built_response()
      }
    NotFound(path) => not_found_response(path)
    _ => internal_error_response()
  }
}

///|
async fn send_spec(
  conn : @http.ServerConnection,
  spec : HttpResponseSpec,
) -> Unit {
  conn.send_response(spec.status, spec.reason, extra_headers={
    "Content-Type": spec.content_type,
  })
  conn.text.write(spec.body)
  conn.end_response()
}

///|
async fn handle_request(
  request : @http.RequestHeader,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> Unit {
  let request_id = "req-\{@async.now()}"
  request_semaphore.acquire()
  defer request_semaphore.release()
  let http_method = request.meth.to_string()
  let route = resolve_route(http_method, request.path)
  let spec = if request_content_type_unsupported(request, http_method) {
    error_response(
      @shared.OpforgeError::unsupported_media_type(
        "Content-Type must be application/json",
      ),
    )
  } else {
    let timeout_ms = resolve_request_timeout_ms_from(
      @env.get_env_var("OPFORGE_REQUEST_TIMEOUT_MS"),
    )
    match
      @async.with_timeout_opt(timeout_ms, () => {
        response_for_request(route, request.path, conn, store)
      }) {
      Some(value) => value
      None =>
        error_response(
          @shared.OpforgeError::timeout(
            "request timed out after \{timeout_ms} ms",
          ),
        )
    }
  }
  send_spec(conn, spec)
  log_response(
    @shared.LogLevel::Info,
    request_log_message(http_method, request.path, spec.status),
    Some(request_id),
    None,
    spec,
  )
}

///|
fn request_content_type_unsupported(
  request : @http.RequestHeader,
  http_method : String,
) -> Bool {
  if http_method != "POST" && http_method != "PUT" {
    return false
  }
  match request.headers.get("Content-Type") {
    Some(value) => {
      let normalized = value.trim().to_lower()
      !normalized.is_empty() &&
      !normalized.contains("application/json") &&
      !normalized.contains("text/plain")
    }
    None => false
  }
}

///|
async fn response_for_request(
  route : Route,
  raw_path : String,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    Health => health_response()
    Index => response_for_route(Index, INDEX_HTML_PATH, FRONTEND_JS_PATH)
    FrontendJs =>
      response_for_route(FrontendJs, INDEX_HTML_PATH, FRONTEND_JS_PATH)
    NotFound(path) => not_found_response(path)
    MethodNotAllowed(path) =>
      error_response(
        @shared.OpforgeError::method_not_allowed(
          "method not allowed for \{path}",
        ),
      )
    _ => handle_api_route(route, raw_path, conn, store)
  }
}

///|
async fn handle_pipeline_route(
  route : Route,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    ValidatePipeline =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_validate_pipeline(store, body)
      }
    PlanPipeline =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_plan_pipeline(store, body)
      }
    SuggestPipeline =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_suggest_pipeline(store, body)
      }
    CreatePipeline =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_create_pipeline(store, body)
      }
    UpdatePipeline(id) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_update_pipeline(store, id, body)
      }
    ListPipelines => handle_list_pipelines(store)
    GetPipeline(id) => handle_get_pipeline(store, id)
    DeletePipeline(id) => handle_delete_pipeline(store, id)
    _ => internal_error_response()
  }
}

///|
async fn dispatch_operator_body(
  route : Route,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  let body = match read_request_body(conn) {
    Err(error) => return error_response(error)
    Ok(body) => body
  }
  match route {
    RegisterOperator => handle_register_operator(store, body)
    GenerateOperator => handle_generate_operator(store, body)
    BatchRegisterOperator => handle_register_operators_batch(store, body)
    UpdateOperatorVersion(id, version) =>
      handle_update_operator(store, id, version, body)
    _ => internal_error_response()
  }
}

///|
async fn handle_operator_route(
  route : Route,
  raw_path : String,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    ListOperators => handle_list_operators(store, raw_path)
    GetOperator(id) => handle_get_operator(store, id)
    GetOperatorVersion(id, version) =>
      handle_get_operator_version(store, id, version)
    RegisterOperator => dispatch_operator_body(route, conn, store)
    GenerateOperator => dispatch_operator_body(route, conn, store)
    BatchRegisterOperator => dispatch_operator_body(route, conn, store)
    UpdateOperatorVersion(_, _) => dispatch_operator_body(route, conn, store)
    ActivateOperatorVersion(id, version) =>
      handle_activate_operator(store, id, version)
    DeprecateOperatorVersion(id, version) =>
      handle_deprecate_operator(store, id, version)
    DeleteOperatorVersion(id, version) =>
      handle_delete_operator(store, id, version)
    _ => internal_error_response()
  }
}

///|
async fn handle_api_route(
  route : Route,
  raw_path : String,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    ListOperators
    | GetOperator(_)
    | GetOperatorVersion(_, _)
    | RegisterOperator
    | GenerateOperator
    | BatchRegisterOperator
    | UpdateOperatorVersion(_, _)
    | ActivateOperatorVersion(_, _)
    | DeprecateOperatorVersion(_, _)
    | DeleteOperatorVersion(_, _) =>
      handle_operator_route(route, raw_path, conn, store)
    ValidatePipeline
    | PlanPipeline
    | SuggestPipeline
    | CreatePipeline
    | ListPipelines
    | GetPipeline(_)
    | UpdatePipeline(_)
    | DeletePipeline(_) => handle_pipeline_route(route, conn, store)
    CreateRun
    | ListRuns
    | GetRun(_)
    | GetRunLogs(_)
    | GetRunStepLogs(_, _)
    | CancelRun(_) => handle_run_route(route, raw_path, conn, store)
    RegisterWorker
    | ListWorkers
    | GetWorker(_)
    | HeartbeatWorker(_)
    | DeleteWorker(_) => handle_worker_route(route, conn, store)
    CreateRemoteTask
    | ListRemoteTasks
    | GetRemoteTask(_)
    | ClaimWorkerTask(_)
    | CompleteRemoteTask(_)
    | FailRemoteTask(_)
    | ReclaimRemoteTasks
    | RenewRemoteTask(_)
    | CancelRemoteTask(_) => handle_remote_task_route(route, conn, store)
    IngestKnowledge
    | ListKnowledge
    | ListKnowledgePage
    | SearchKnowledge
    | AnswerKnowledge
    | HybridSearchKnowledge
    | GetKnowledge(_)
    | DeleteKnowledge(_)
    | GetKnowledgeStats
    | BatchDeleteKnowledge
    | ExportKnowledge
    | ImportKnowledge
    | PurgeKnowledge => handle_knowledge_route(route, raw_path, conn, store)
    MineCompositions => handle_composition_mining(store, raw_path)
    _ => internal_error_response()
  }
}

///|
async fn handle_composition_mining(
  store : @runtime.FileOperatorStore,
  raw_path : String,
) -> HttpResponseSpec {
  let query = match parse_composition_query(raw_path) {
    Err(error) => return error_response(error)
    Ok(query) => query
  }
  let pipelines = match @runtime.list_pipelines(store.data_dir()) {
    Err(error) => return error_response(error)
    Ok(pipelines) => pipelines
  }
  match @shared.mine_compositions(pipelines, query) {
    Err(error) => error_response(error)
    Ok(report) => success_response(200, "OK", report)
  }
}

///|
fn missing_index_message(index_html_path : String) -> String {
  "opforge backend: missing \{index_html_path}; run from the repository root"
}

///|
fn request_log_message(
  http_method : String,
  path : String,
  status : Int32,
) -> String {
  "opforge backend: \{http_method} \{path} -> \{status}"
}

///|
fn invalid_addr_message(addr_text : String) -> String {
  "opforge backend: invalid OPFORGE_ADDR '\{addr_text}' (expected ip:port)"
}

///|
fn listening_message(addr_text : String) -> String {
  "opforge backend listening on http://\{addr_text}"
}

///|
const EXIT_FAILURE : Int32 = 1

///|
/// Default listen address when no `OPFORGE_ADDR` is configured.
const DEFAULT_ADDR : String = "127.0.0.1:8080"

///|
fn resolve_addr_text_from(value : String?) -> String {
  match value {
    Some(raw) if !raw.trim().is_empty() => raw.trim().to_owned()
    _ => DEFAULT_ADDR
  }
}

///|
fn resolve_addr_text() -> String {
  resolve_addr_text_from(@env.get_env_var("OPFORGE_ADDR"))
}

///|
fn parse_listen_addr(addr_text : String) -> @socket.Addr? {
  Some(@socket.Addr::parse(addr_text)) catch {
    _ => None
  }
}

///|
fn query_string(raw_path : String) -> String {
  match raw_path.find("?") {
    Some(index) => {
      let rest = raw_path[index + 1:].to_owned()
      match rest.find("#") {
        Some(end) => rest[:end].to_owned()
        None => rest
      }
    }
    None => ""
  }
}

///|
fn parse_query_map(raw_path : String) -> Map[String, String] {
  let params : Map[String, String] = Map([])
  let query = query_string(raw_path)
  if query.is_empty() {
    return params
  }
  for pair in query.split("&") {
    match pair.split_once("=") {
      Some((key, value)) =>
        if !key.is_empty() {
          params.set(key.to_owned(), value.to_owned())
        }
      None => if !pair.is_empty() { params.set(pair.to_owned(), "") }
    }
  }
  params
}

///|
fn optional_query_value(params : Map[String, String], key : String) -> String? {
  match params.get(key) {
    Some(value) if !value.trim().is_empty() => Some(value.trim().to_owned())
    _ => None
  }
}

///|
fn parse_pagination_value(
  params : Map[String, String],
  key : String,
  default_value : Int32,
) -> Result[Int32, @shared.OpforgeError] {
  match optional_query_value(params, key) {
    None => Ok(default_value)
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw)) catch { _ => None }
      match parsed {
        Some(value) => Ok(value)
        None =>
          Err(@shared.OpforgeError::validation("\{key} must be an integer"))
      }
    }
  }
}

///|
fn parse_composition_query_int(
  params : Map[String, String],
  key : String,
  default_value : Int32,
) -> Result[Int32, @shared.OpforgeError] {
  match optional_query_value(params, key) {
    None => Ok(default_value)
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw)) catch { _ => None }
      match parsed {
        Some(value) => Ok(value)
        None =>
          Err(@shared.OpforgeError::validation("\{key} must be an integer"))
      }
    }
  }
}

///|
fn parse_composition_query(
  raw_path : String,
) -> Result[@shared.CompositionQuery, @shared.OpforgeError] {
  let params = parse_query_map(raw_path)
  let defaults = @shared.CompositionQuery::default()
  let min_support = match
    parse_composition_query_int(params, "min_support", defaults.min_support) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let max_pattern_length = match
    parse_composition_query_int(
      params,
      "max_pattern_length",
      defaults.max_pattern_length,
    ) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let max_results = match
    parse_composition_query_int(params, "max_results", defaults.max_results) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let query = @shared.CompositionQuery::new(
    min_support, max_pattern_length, max_results,
  )
  match @shared.validate_composition_query(query) {
    Err(error) => Err(error)
    Ok(_) => Ok(query)
  }
}

///|
fn parse_status_filter(
  value : String,
) -> Result[@shared.OperatorStatus, @shared.OpforgeError] {
  if value.equal_ignore_ascii_case("draft") {
    Ok(@shared.OperatorStatus::Draft)
  } else if value.equal_ignore_ascii_case("active") {
    Ok(@shared.OperatorStatus::Active)
  } else if value.equal_ignore_ascii_case("deprecated") {
    Ok(@shared.OperatorStatus::Deprecated)
  } else {
    Err(@shared.OpforgeError::validation("unknown status filter: \{value}"))
  }
}

///|
fn parse_operator_filter(
  raw_path : String,
) -> Result[@core.OperatorFilter, @shared.OpforgeError] {
  let params = parse_query_map(raw_path)
  let page = match parse_pagination_value(params, "page", 1) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let page_size = match parse_pagination_value(params, "page_size", 20) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let status = match optional_query_value(params, "status") {
    None => None
    Some(raw) =>
      match parse_status_filter(raw) {
        Err(error) => return Err(error)
        Ok(value) => Some(value)
      }
  }
  Ok({
    category: optional_query_value(params, "category"),
    modality: optional_query_value(params, "modality"),
    tag: optional_query_value(params, "tag"),
    status,
    keyword: optional_query_value(params, "keyword"),
    page,
    page_size,
  })
}

///|
const DEFAULT_MAX_BODY_BYTES : Int32 = 1048576

///|
fn resolve_max_body_bytes_from(value : String?) -> Int32 {
  match value {
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw.trim())) catch {
        _ => None
      }
      match parsed {
        Some(limit) if limit > 0 => limit
        _ => DEFAULT_MAX_BODY_BYTES
      }
    }
    None => DEFAULT_MAX_BODY_BYTES
  }
}

///|
fn max_body_bytes() -> Int32 {
  resolve_max_body_bytes_from(@env.get_env_var("OPFORGE_MAX_BODY_BYTES"))
}

///|
async fn read_request_body(
  conn : @http.ServerConnection,
) -> Result[String, @shared.OpforgeError] {
  let mut failure : String? = None
  let body = conn.text.read_all() catch {
    _ => {
      failure = Some("failed to read request body")
      ""
    }
  }
  match failure {
    Some(message) => Err(@shared.OpforgeError::validation(message))
    None => {
      let limit = max_body_bytes()
      let byte_count = @utf8.encode(body).length()
      if byte_count > limit {
        Err(
          @shared.OpforgeError::payload_too_large(
            "request body exceeds limit of \{limit} bytes",
          ),
        )
      } else {
        Ok(body)
      }
    }
  }
}

///|
fn parse_request_json(text : String) -> Result[Json, @shared.OpforgeError] {
  match
    @shared.validate_json_limits(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(message) => Err(@shared.OpforgeError::invalid_json(message))
    Ok(_) => {
      let parsed : Json? = Some(@json.parse(text)) catch { _ => None }
      match parsed {
        Some(value) => Ok(value)
        None =>
          Err(
            @shared.OpforgeError::invalid_json(
              "request body must be valid JSON",
            ),
          )
      }
    }
  }
}

///|
fn decode_operator_descriptor_from_text(
  text : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.OperatorDescriptor? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(descriptor) => Ok(descriptor)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid operator descriptor",
        ),
      )
  }
}

///|
/// Respond to an operator mutation that was already persisted atomically by
/// `@runtime.mutate_operator_store` (cross-process RMW). Logs and formats the
/// response; performs no persistence itself.
fn respond_operator_result(
  status : Int32,
  reason : String,
  result : Result[@shared.OperatorDescriptor, @shared.OpforgeError],
) -> HttpResponseSpec {
  match result {
    Err(error) => {
      backend_log(
        @shared.LogLevel::Warn,
        "operator operation failed",
        None,
        None,
        Some(error.code.as_code()),
      )
      error_response(error)
    }
    Ok(descriptor) => {
      backend_log(
        @shared.LogLevel::Info,
        "operator persisted '\{descriptor.id}@\{descriptor.version}'",
        None,
        None,
        None,
      )
      success_response(status, reason, descriptor)
    }
  }
}

///|
async fn handle_register_operator(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let descriptor = match decode_operator_descriptor_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  let result = @runtime.mutate_operator_store(store, s => {
    @core.register_operator(s, descriptor)
  })
  respond_operator_result(201, "Created", result)
}

///|
fn decode_opgen_request_from_text(
  text : String,
) -> Result[@shared.OpGenRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed = @shared.opgen_request_from_json(json)
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid operator generation request",
        ),
      )
  }
}

///|
fn decode_operator_batch_from_text(
  text : String,
) -> Result[@shared.OperatorBatchRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.OperatorBatchRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid operator batch request",
        ),
      )
  }
}

///|
/// Generate an operator from a template spec. The script is always persisted
/// idempotently under `<data_dir>/generated/`; with `auto_register=true` the
/// generated descriptor is also registered through the RMW entry.
async fn handle_generate_operator(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_opgen_request_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  let timestamp = match request.timestamp_ms {
    Some(value) => value
    None => @async.now()
  }
  let script_dir = @runtime.generated_scripts_dir(store.data_dir())
  let generated = match
    @shared.generate_operator(
      { ..request, timestamp_ms: Some(timestamp), },
      script_dir,
    ) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match @core.validate_descriptor(generated.descriptor) {
    Err(error) => return error_response(error)
    Ok(_) => ()
  }
  match
    @runtime.save_generated_script(
      store.data_dir(),
      generated.script_name,
      generated.script,
    ) {
    Err(error) => return error_response(error)
    Ok(_) => ()
  }
  let auto_register = match request.auto_register {
    Some(flag) => flag
    None => false
  }
  if !auto_register {
    return success_response(200, "OK", generated)
  }
  let descriptor = generated.descriptor
  match
    @runtime.mutate_operator_store(store, s => {
      @core.register_operator(s, descriptor)
    }) {
    Err(error) => {
      backend_log(
        @shared.LogLevel::Warn,
        "generated operator registration failed",
        None,
        None,
        Some(error.code.as_code()),
      )
      error_response(error)
    }
    Ok(_) => {
      backend_log(
        @shared.LogLevel::Info,
        "generated operator '\{descriptor.id}@\{descriptor.version}' script='\{generated.script_name}'",
        None,
        None,
        None,
      )
      success_response(201, "Created", generated)
    }
  }
}

///|
/// Register a batch of operator descriptors atomically through the RMW entry.
async fn handle_register_operators_batch(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_operator_batch_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  let result = @runtime.mutate_operator_store(store, s => {
    @core.register_operators(s, request.operators)
  })
  match result {
    Err(error) => {
      backend_log(
        @shared.LogLevel::Warn,
        "operator batch registration failed",
        None,
        None,
        Some(error.code.as_code()),
      )
      error_response(error)
    }
    Ok(registered) => {
      backend_log(
        @shared.LogLevel::Info,
        "registered \{registered.length()} operators in batch",
        None,
        None,
        None,
      )
      success_response(201, "Created", registered)
    }
  }
}

///|
async fn handle_update_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
  body : String,
) -> HttpResponseSpec {
  let updated = match decode_operator_descriptor_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  let result = @runtime.mutate_operator_store(store, s => {
    @core.update_operator(s, id, version, updated)
  })
  respond_operator_result(200, "OK", result)
}

///|
async fn handle_activate_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  let result = @runtime.mutate_operator_store(store, s => {
    @core.activate_operator(s, id, version)
  })
  respond_operator_result(200, "OK", result)
}

///|
async fn handle_deprecate_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  let result = @runtime.mutate_operator_store(store, s => {
    @core.deprecate_operator(s, id, version)
  })
  respond_operator_result(200, "OK", result)
}

///|
async fn handle_delete_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  let result = @runtime.mutate_operator_store(store, s => {
    @core.delete_operator(s, id, version)
  })
  respond_operator_result(200, "OK", result)
}

///|
fn handle_list_operators(
  store : @runtime.FileOperatorStore,
  raw_path : String,
) -> HttpResponseSpec {
  let filter = match parse_operator_filter(raw_path) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match @core.list_operators(store, filter) {
    Err(error) => error_response(error)
    Ok(result) => success_response(200, "OK", result)
  }
}

///|
fn handle_get_operator(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @core.get_operator(store, id, None) {
    Err(error) => error_response(error)
    Ok(descriptor) => success_response(200, "OK", descriptor)
  }
}

///|
fn handle_get_operator_version(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  match @core.get_operator(store, id, Some(version)) {
    Err(error) => error_response(error)
    Ok(descriptor) => success_response(200, "OK", descriptor)
  }
}

///|
fn decode_pipeline_from_text(
  text : String,
) -> Result[@shared.PipelineDefinition, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.PipelineDefinition? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(pipeline) => Ok(pipeline)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid pipeline definition",
        ),
      )
  }
}

///|
fn validation_report_message(report : @shared.ValidationReport) -> String {
  let count = report.errors.length()
  if count == 0 {
    "pipeline validation failed"
  } else {
    let first = report.errors[0]
    "pipeline validation failed (\{count} error(s)): \{first.code}: \{first.message}"
  }
}

///|
fn handle_validate_pipeline(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let pipeline = match decode_pipeline_from_text(body) {
    Err(error) => return error_response(error)
    Ok(pipeline) => pipeline
  }
  let report = @core.validate_pipeline(store, pipeline)
  if !report.valid {
    backend_log(
      @shared.LogLevel::Warn,
      "pipeline validation failed: \{report.errors.length()} error(s)",
      None,
      None,
      Some("VALIDATION_ERROR"),
    )
  }
  success_response(200, "OK", report)
}

///|
fn handle_plan_pipeline(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let pipeline = match decode_pipeline_from_text(body) {
    Err(error) => return error_response(error)
    Ok(pipeline) => pipeline
  }
  match @core.build_execution_plan(store, pipeline) {
    Ok(plan) => success_response(200, "OK", plan)
    Err(report) =>
      error_response(
        @shared.OpforgeError::validation(validation_report_message(report)),
      )
  }
}

///|
async fn handle_run_route(
  route : Route,
  raw_path : String,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    CreateRun =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_create_run(store, body)
      }
    ListRuns => handle_list_runs(store, raw_path)
    GetRun(id) => handle_get_run(store, id)
    GetRunLogs(id) => handle_get_run_logs(store, id, raw_path)
    GetRunStepLogs(id, step_id) =>
      handle_get_run_step_logs(store, id, step_id, raw_path)
    CancelRun(id) => handle_cancel_run(store, id)
    _ => internal_error_response()
  }
}

///|
fn decode_run_request_from_text(
  text : String,
) -> Result[@shared.RunRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let pipeline_parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(json),
  ) catch {
    _ => None
  }
  match pipeline_parsed {
    Some(pipeline) =>
      Ok({ ..@shared.RunRequest::new(), pipeline: Some(pipeline), })
    None => {
      let request_parsed : @shared.RunRequest? = Some(@json.from_json(json)) catch {
        _ => None
      }
      match request_parsed {
        Some(request) => Ok(request)
        None =>
          Err(
            @shared.OpforgeError::validation(
              "request body is not a valid pipeline definition or run request",
            ),
          )
      }
    }
  }
}

///|
async fn resolve_submitted_pipeline(
  store : @runtime.FileOperatorStore,
  request : @shared.RunRequest,
) -> Result[@shared.PipelineDefinition, @shared.OpforgeError] {
  match request.pipeline {
    Some(pipeline) => Ok(pipeline)
    None =>
      match request.pipeline_id {
        Some(pipeline_id) =>
          @runtime.load_pipeline_by_id(store.data_dir(), pipeline_id)
        None =>
          Err(
            @shared.OpforgeError::validation(
              "run request must include pipeline or pipeline_id",
            ),
          )
      }
  }
}

///|
fn parse_run_options(
  request : @shared.RunRequest,
) -> Result[@runtime.RunOptions, @shared.OpforgeError] {
  match request.timeout_ms {
    Some(value) if value <= 0 =>
      return Err(
        @shared.OpforgeError::validation(
          "timeout_ms must be a positive integer",
        ),
      )
    _ => ()
  }
  match request.run_timeout_ms {
    Some(value) if value <= 0 =>
      return Err(
        @shared.OpforgeError::validation(
          "run_timeout_ms must be a positive integer",
        ),
      )
    _ => ()
  }
  let max_retries = match request.max_retries {
    Some(value) if value < 0 =>
      return Err(
        @shared.OpforgeError::validation("max_retries must be non-negative"),
      )
    Some(value) => value
    None => 0
  }
  let max_parallel_steps = match request.max_parallel_steps {
    Some(value) if value <= 0 =>
      return Err(
        @shared.OpforgeError::validation(
          "max_parallel_steps must be a positive integer",
        ),
      )
    Some(value) => value
    None => 1
  }
  Ok({
    timeout_ms: request.timeout_ms,
    run_timeout_ms: request.run_timeout_ms,
    max_retries,
    max_parallel_steps,
    worker_id: request.worker_id,
  })
}

///|
fn parse_log_offset(raw_path : String) -> Result[Int32, @shared.OpforgeError] {
  let params = parse_query_map(raw_path)
  match optional_query_value(params, "offset") {
    None => Ok(0)
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw)) catch { _ => None }
      match parsed {
        Some(value) if value >= 0 => Ok(value)
        _ =>
          Err(
            @shared.OpforgeError::validation(
              "offset must be a non-negative integer",
            ),
          )
      }
    }
  }
}

///|
async fn handle_create_run(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_run_request_from_text(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  let pipeline = match resolve_submitted_pipeline(store, request) {
    Err(error) => return error_response(error)
    Ok(pipeline) => pipeline
  }
  let plan = match @core.build_execution_plan(store, pipeline) {
    Ok(plan) => plan
    Err(report) =>
      return error_response(
        @shared.OpforgeError::validation(validation_report_message(report)),
      )
  }
  let options = match parse_run_options(request) {
    Err(error) => return error_response(error)
    Ok(options) => options
  }
  match options.worker_id {
    Some(worker_id) =>
      match @runtime.admit_worker(store.data_dir(), worker_id, @async.now()) {
        Err(error) => return error_response(error)
        Ok(_) => ()
      }
    None => ()
  }
  let run_id = match request.run_id {
    Some(raw) =>
      if raw.trim().is_empty() {
        return error_response(
          @shared.OpforgeError::validation("run_id must not be empty"),
        )
      } else {
        raw.trim().to_owned()
      }
    None => @runtime.generate_run_id(store.data_dir())
  }
  match
    @runtime.execute_pipeline_run(
      store,
      store.data_dir(),
      pipeline,
      plan,
      run_id,
      options,
    ) {
    Ok(record) => success_response(200, "OK", record)
    Err(error) => error_response(error)
  }
}

///|
priv struct RunListFilter {
  status : @shared.RunStatus?
  pipeline_id : String?
  page : Int32
  page_size : Int32
}

///|
fn parse_run_status_filter(
  value : String,
) -> Result[@shared.RunStatus, @shared.OpforgeError] {
  if value.equal_ignore_ascii_case("pending") {
    Ok(@shared.RunStatus::Pending)
  } else if value.equal_ignore_ascii_case("running") {
    Ok(@shared.RunStatus::Running)
  } else if value.equal_ignore_ascii_case("succeeded") {
    Ok(@shared.RunStatus::Succeeded)
  } else if value.equal_ignore_ascii_case("failed") {
    Ok(@shared.RunStatus::Failed)
  } else if value.equal_ignore_ascii_case("cancelled") {
    Ok(@shared.RunStatus::Cancelled)
  } else {
    Err(@shared.OpforgeError::validation("unknown run status filter: \{value}"))
  }
}

///|
fn parse_run_list_filter(
  raw_path : String,
) -> Result[RunListFilter, @shared.OpforgeError] {
  let params = parse_query_map(raw_path)
  let page = match parse_pagination_value(params, "page", 1) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let page_size = match parse_pagination_value(params, "page_size", 20) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  if page < 1 {
    return Err(@shared.OpforgeError::validation("page must be >= 1"))
  }
  if page_size < 1 || page_size > 100 {
    return Err(
      @shared.OpforgeError::validation("page_size must be between 1 and 100"),
    )
  }
  let status = match optional_query_value(params, "status") {
    None => None
    Some(raw) =>
      match parse_run_status_filter(raw) {
        Err(error) => return Err(error)
        Ok(value) => Some(value)
      }
  }
  Ok({
    status,
    pipeline_id: optional_query_value(params, "pipeline_id"),
    page,
    page_size,
  })
}

///|
fn matches_run_filter(
  record : @shared.RunRecord,
  filter : RunListFilter,
) -> Bool {
  match filter.status {
    Some(status) => if record.status != status { return false }
    None => ()
  }
  match filter.pipeline_id {
    Some(pipeline_id) => if record.pipeline_id != pipeline_id { return false }
    None => ()
  }
  true
}

///|
async fn handle_list_runs(
  store : @runtime.FileOperatorStore,
  raw_path : String,
) -> HttpResponseSpec {
  let filter = match parse_run_list_filter(raw_path) {
    Err(error) => return error_response(error)
    Ok(filter) => filter
  }
  match @runtime.list_run_records(store.data_dir()) {
    Ok(records) => {
      let matched : Array[@shared.RunRecord] = []
      for record in records {
        if matches_run_filter(record, filter) {
          matched.push(record)
        }
      }
      let total = matched.length()
      let start = (filter.page - 1) * filter.page_size
      let items : Array[@shared.RunRecord] = if start >= total {
        []
      } else {
        let end = if start + filter.page_size > total {
          total
        } else {
          start + filter.page_size
        }
        matched[start:end].to_owned()
      }
      success_response(
        200,
        "OK",
        @shared.RunListResult::new(items, total, filter.page, filter.page_size),
      )
    }
    Err(error) => error_response(error)
  }
}

///|
async fn handle_get_run(
  store : @runtime.FileOperatorStore,
  run_id : String,
) -> HttpResponseSpec {
  match @runtime.load_run_record(store.data_dir(), run_id) {
    Ok(record) => success_response(200, "OK", record)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_get_run_logs(
  store : @runtime.FileOperatorStore,
  run_id : String,
  raw_path : String,
) -> HttpResponseSpec {
  let offset = match parse_log_offset(raw_path) {
    Err(error) => return error_response(error)
    Ok(offset) => offset
  }
  match @runtime.read_run_logs(store.data_dir(), run_id, offset) {
    Ok(chunk) => success_response(200, "OK", chunk)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_cancel_run(
  store : @runtime.FileOperatorStore,
  run_id : String,
) -> HttpResponseSpec {
  let data_dir = store.data_dir()
  match @runtime.load_run_record(data_dir, run_id) {
    Err(error) => error_response(error)
    Ok(record) =>
      match @runtime.request_run_cancel(data_dir, run_id) {
        Err(error) => error_response(error)
        Ok(_) => {
          backend_log(
            @shared.LogLevel::Info,
            "run cancel requested",
            None,
            Some(run_id),
            None,
          )
          success_response(200, "OK", record)
        }
      }
  }
}

///|
async fn handle_get_run_step_logs(
  store : @runtime.FileOperatorStore,
  run_id : String,
  step_id : String,
  raw_path : String,
) -> HttpResponseSpec {
  let offset = match parse_log_offset(raw_path) {
    Err(error) => return error_response(error)
    Ok(offset) => offset
  }
  match @runtime.read_step_logs(store.data_dir(), run_id, step_id, offset) {
    Ok(chunk) => success_response(200, "OK", chunk)
    Err(error) => error_response(error)
  }
}

///|
fn validate_pipeline_for_save(
  store : @runtime.FileOperatorStore,
  pipeline : @shared.PipelineDefinition,
) -> Result[Unit, @shared.OpforgeError] {
  match @core.build_execution_plan(store, pipeline) {
    Ok(_) => Ok(())
    Err(report) =>
      Err(
        @shared.OpforgeError::unprocessable_entity(
          validation_report_message(report),
        ),
      )
  }
}

///|
async fn handle_create_pipeline(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let pipeline = match decode_pipeline_from_text(body) {
    Err(error) => return error_response(error)
    Ok(pipeline) => pipeline
  }
  let data_dir = store.data_dir()
  if !@runtime.is_safe_component(pipeline.id) ||
    @runtime.is_reserved_pipeline_id(pipeline.id) {
    return error_response(
      @shared.OpforgeError::validation("invalid pipeline id '\{pipeline.id}'"),
    )
  }
  if @runtime.pipeline_exists(data_dir, pipeline.id) {
    return error_response(
      @shared.OpforgeError::conflict("pipeline '\{pipeline.id}' already exists"),
    )
  }
  match validate_pipeline_for_save(store, pipeline) {
    Err(error) => return error_response(error)
    Ok(_) => ()
  }
  match @runtime.save_pipeline(data_dir, pipeline) {
    Ok(_) => success_response(201, "Created", pipeline)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_update_pipeline(
  store : @runtime.FileOperatorStore,
  pipeline_id : String,
  body : String,
) -> HttpResponseSpec {
  let pipeline = match decode_pipeline_from_text(body) {
    Err(error) => return error_response(error)
    Ok(pipeline) => pipeline
  }
  if pipeline.id != pipeline_id {
    return error_response(
      @shared.OpforgeError::validation(
        "pipeline id in body must match path id '\{pipeline_id}'",
      ),
    )
  }
  let data_dir = store.data_dir()
  match @runtime.load_pipeline_by_id(data_dir, pipeline_id) {
    Err(error) => return error_response(error)
    Ok(_) => ()
  }
  match validate_pipeline_for_save(store, pipeline) {
    Err(error) => return error_response(error)
    Ok(_) => ()
  }
  match @runtime.save_pipeline(data_dir, pipeline) {
    Ok(_) => success_response(200, "OK", pipeline)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_list_pipelines(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.list_pipelines(store.data_dir()) {
    Ok(pipelines) => success_response(200, "OK", pipelines)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_get_pipeline(
  store : @runtime.FileOperatorStore,
  pipeline_id : String,
) -> HttpResponseSpec {
  match @runtime.load_pipeline_by_id(store.data_dir(), pipeline_id) {
    Ok(pipeline) => success_response(200, "OK", pipeline)
    Err(error) => error_response(error)
  }
}

///|
async fn handle_delete_pipeline(
  store : @runtime.FileOperatorStore,
  pipeline_id : String,
) -> HttpResponseSpec {
  match @runtime.delete_pipeline(store.data_dir(), pipeline_id) {
    Ok(pipeline) => success_response(200, "OK", pipeline)
    Err(error) => error_response(error)
  }
}
