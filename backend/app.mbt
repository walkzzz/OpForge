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
  let http_method = request.meth.to_string()
  let route = resolve_route(http_method, request.path)
  let spec = response_for_request(route, request.path, conn, store)
  send_spec(conn, spec)
  println(request_log_message(http_method, request.path, spec.status))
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
    _ => handle_api_route(route, raw_path, conn, store)
  }
}

///|
async fn handle_pipeline_route(
  route : Route,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  let body = match read_request_body(conn) {
    Err(error) => return error_response(error)
    Ok(text) => text
  }
  match route {
    ValidatePipeline => handle_validate_pipeline(store, body)
    PlanPipeline => handle_plan_pipeline(store, body)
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
    ListOperators => handle_list_operators(store, raw_path)
    GetOperator(id) => handle_get_operator(store, id)
    GetOperatorVersion(id, version) =>
      handle_get_operator_version(store, id, version)
    RegisterOperator =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_register_operator(store, body)
      }
    UpdateOperatorVersion(id, version) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_update_operator(store, id, version, body)
      }
    ActivateOperatorVersion(id, version) =>
      handle_activate_operator(store, id, version)
    DeprecateOperatorVersion(id, version) =>
      handle_deprecate_operator(store, id, version)
    DeleteOperatorVersion(id, version) =>
      handle_delete_operator(store, id, version)
    ValidatePipeline | PlanPipeline => handle_pipeline_route(route, conn, store)
    CreateRun | ListRuns | GetRun(_) | GetRunLogs(_) | CancelRun(_) =>
      handle_run_route(route, raw_path, conn, store)
    _ => internal_error_response()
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
    None => Ok(body)
  }
}

///|
fn decode_operator_descriptor_from_text(
  text : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  let parsed : @shared.OperatorDescriptor? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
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
async fn respond_persisted(
  store : @runtime.FileOperatorStore,
  status : Int32,
  reason : String,
  result : Result[@shared.OperatorDescriptor, @shared.OpforgeError],
) -> HttpResponseSpec {
  match result {
    Err(error) => error_response(error)
    Ok(descriptor) =>
      match @runtime.save_operator_store(store) {
        Err(error) => error_response(error)
        Ok(_) => success_response(status, reason, descriptor)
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
  store.lock()
  defer store.unlock()
  let result = @core.register_operator(store, descriptor)
  respond_persisted(store, 201, "Created", result)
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
  store.lock()
  defer store.unlock()
  let result = @core.update_operator(store, id, version, updated)
  respond_persisted(store, 200, "OK", result)
}

///|
async fn handle_activate_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  store.lock()
  defer store.unlock()
  let result = @core.activate_operator(store, id, version)
  respond_persisted(store, 200, "OK", result)
}

///|
async fn handle_deprecate_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  store.lock()
  defer store.unlock()
  let result = @core.deprecate_operator(store, id, version)
  respond_persisted(store, 200, "OK", result)
}

///|
async fn handle_delete_operator(
  store : @runtime.FileOperatorStore,
  id : String,
  version : String,
) -> HttpResponseSpec {
  store.lock()
  defer store.unlock()
  let result = @core.delete_operator(store, id, version)
  respond_persisted(store, 200, "OK", result)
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
  let parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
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
    ListRuns => handle_list_runs(store)
    GetRun(id) => handle_get_run(store, id)
    GetRunLogs(id) => handle_get_run_logs(store, id, raw_path)
    CancelRun(id) => handle_cancel_run(store, id)
    _ => internal_error_response()
  }
}

///|
fn decode_run_request_from_text(
  text : String,
) -> Result[@shared.RunRequest, @shared.OpforgeError] {
  let pipeline_parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
    _ => None
  }
  match pipeline_parsed {
    Some(pipeline) =>
      Ok({ ..@shared.RunRequest::new(), pipeline: Some(pipeline), })
    None => {
      let request_parsed : @shared.RunRequest? = Some(
        @json.from_json(@json.parse(text)),
      ) catch {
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
  Ok({
    timeout_ms: request.timeout_ms,
    run_timeout_ms: request.run_timeout_ms,
    max_retries,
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
async fn handle_list_runs(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.list_run_records(store.data_dir()) {
    Ok(records) => success_response(200, "OK", records)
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
        Ok(_) => success_response(200, "OK", record)
      }
  }
}
