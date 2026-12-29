///|
/// HTTP response specification produced by the pure router layer.
#derive(Eq, Debug)
pub struct HttpResponseSpec {
  status : Int32
  reason : String
  content_type : String
  body : String
}

///|
/// Static resource paths used by the backend.
/// When running from the repository root, index is under backend/ and the
/// frontend bundle lives in the JS build output.
pub const INDEX_HTML_PATH : String = "backend/index.html"

///|
/// Resolved location of `frontend.js` after `moon build frontend --target js`.
pub const FRONTEND_JS_PATH : String = "_build/js/debug/build/frontend/frontend.js"

///|
const JSON_CONTENT_TYPE : String = "application/json; charset=utf-8"

///|
const HTML_CONTENT_TYPE : String = "text/html; charset=utf-8"

///|
const JAVASCRIPT_CONTENT_TYPE : String = "application/javascript; charset=utf-8"

///|
/// Route decision for an incoming request.
#derive(Eq, Debug)
pub enum Route {
  Health
  Index
  FrontendJs
  RegisterOperator
  GenerateOperator
  BatchRegisterOperator
  MineCompositions
  ListOperators
  GetOperator(String)
  GetOperatorVersion(String, String)
  UpdateOperatorVersion(String, String)
  ActivateOperatorVersion(String, String)
  DeprecateOperatorVersion(String, String)
  DeleteOperatorVersion(String, String)
  ValidatePipeline
  PlanPipeline
  SuggestPipeline
  IngestKnowledge
  ListKnowledge
  ListKnowledgePage
  SearchKnowledge
  AnswerKnowledge
  HybridSearchKnowledge
  GetKnowledge(String)
  DeleteKnowledge(String)
  GetKnowledgeStats
  BatchDeleteKnowledge
  ExportKnowledge
  ImportKnowledge
  PurgeKnowledge
  CreatePipeline
  ListPipelines
  GetPipeline(String)
  UpdatePipeline(String)
  DeletePipeline(String)
  CreateRun
  ListRuns
  GetRun(String)
  GetRunLogs(String)
  GetRunStepLogs(String, String)
  CancelRun(String)
  RegisterWorker
  ListWorkers
  GetWorker(String)
  HeartbeatWorker(String)
  DeleteWorker(String)
  CreateRemoteTask
  ListRemoteTasks
  GetRemoteTask(String)
  ClaimWorkerTask(String)
  CompleteRemoteTask(String)
  FailRemoteTask(String)
  ReclaimRemoteTasks
  RenewRemoteTask(String)
  CancelRemoteTask(String)
  NotFound(String)
  MethodNotAllowed(String)
}

///|
/// Strip query string and fragment from a request target.
fn path_only(raw_path : String) -> String {
  let without_query : String = match raw_path.find("?") {
    Some(index) => raw_path[:index].to_owned()
    None => raw_path
  }
  match without_query.find("#") {
    Some(index) => without_query[:index].to_owned()
    None => without_query
  }
}

///|
fn path_segments(path : String) -> Array[String] {
  let segments : Array[String] = []
  for part in path.split("/") {
    if !part.is_empty() {
      segments.push(part.to_owned())
    }
  }
  segments
}

///|
fn post_only_route(http_method : String, route : Route) -> Route? {
  if http_method == "POST" {
    Some(route)
  } else {
    None
  }
}

///|
fn operators_collection_route(http_method : String) -> Route? {
  match http_method {
    "GET" => Some(ListOperators)
    "POST" => Some(RegisterOperator)
    _ => None
  }
}

///|
fn operator_version_route(
  http_method : String,
  id : String,
  version : String,
) -> Route? {
  match http_method {
    "GET" => Some(GetOperatorVersion(id, version))
    "PUT" => Some(UpdateOperatorVersion(id, version))
    "DELETE" => Some(DeleteOperatorVersion(id, version))
    _ => None
  }
}

///|
fn operator_version_action_route(
  http_method : String,
  id : String,
  version : String,
  action : String,
) -> Route? {
  if http_method != "POST" {
    return None
  }
  match action {
    "activate" => Some(ActivateOperatorVersion(id, version))
    "deprecate" => Some(DeprecateOperatorVersion(id, version))
    _ => None
  }
}

///|
fn resolve_operator_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  if segments.length() < 3 {
    return None
  }
  if segments[0] != "api" || segments[1] != "v1" || segments[2] != "operators" {
    return None
  }
  match segments[3:] {
    [] => operators_collection_route(http_method)
    ["generate"] => post_only_route(http_method, GenerateOperator)
    ["batch"] => post_only_route(http_method, BatchRegisterOperator)
    [id] =>
      if id == "generate" || id == "batch" {
        None
      } else if http_method == "GET" {
        Some(GetOperator(id))
      } else {
        None
      }
    [id, "versions", version] =>
      operator_version_route(http_method, id, version)
    [id, "versions", version, action] =>
      operator_version_action_route(http_method, id, version, action)
    _ => None
  }
}

///|
fn pipeline_collection_route(http_method : String) -> Route? {
  match http_method {
    "GET" => Some(ListPipelines)
    "POST" => Some(CreatePipeline)
    _ => None
  }
}

///|
fn reserved_pipeline_action_route(
  http_method : String,
  action : String,
) -> Route? {
  match action {
    "validate" => post_only_route(http_method, ValidatePipeline)
    "plan" => post_only_route(http_method, PlanPipeline)
    "suggest" => post_only_route(http_method, SuggestPipeline)
    _ => None
  }
}

///|
fn is_reserved_pipeline_name(name : String) -> Bool {
  name == "validate" || name == "plan" || name == "suggest"
}

///|
fn pipeline_item_route(http_method : String, id : String) -> Route? {
  match http_method {
    "GET" => Some(GetPipeline(id))
    "PUT" => Some(UpdatePipeline(id))
    "DELETE" => Some(DeletePipeline(id))
    _ => None
  }
}

///|
fn resolve_pipeline_named_route(http_method : String, value : String) -> Route? {
  match reserved_pipeline_action_route(http_method, value) {
    Some(route) => Some(route)
    None =>
      if is_reserved_pipeline_name(value) {
        None
      } else {
        pipeline_item_route(http_method, value)
      }
  }
}

///|
fn resolve_pipeline_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  match segments {
    ["api", "v1", "pipelines"] => pipeline_collection_route(http_method)
    ["api", "v1", "pipelines", value] =>
      resolve_pipeline_named_route(http_method, value)
    _ => None
  }
}

///|
fn resolve_run_route(http_method : String, segments : Array[String]) -> Route? {
  match segments {
    ["api", "v1", "runs"] =>
      match http_method {
        "POST" => Some(CreateRun)
        "GET" => Some(ListRuns)
        _ => None
      }
    ["api", "v1", "runs", id] =>
      if http_method == "GET" {
        Some(GetRun(id))
      } else {
        None
      }
    ["api", "v1", "runs", id, "logs"] =>
      if http_method == "GET" {
        Some(GetRunLogs(id))
      } else {
        None
      }
    ["api", "v1", "runs", id, "steps", step_id, "logs"] =>
      if http_method == "GET" {
        Some(GetRunStepLogs(id, step_id))
      } else {
        None
      }
    ["api", "v1", "runs", id, "cancel"] =>
      if http_method == "POST" {
        Some(CancelRun(id))
      } else {
        None
      }
    _ => None
  }
}

///|
fn resolve_worker_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  match segments {
    ["api", "v1", "workers"] =>
      match http_method {
        "GET" => Some(ListWorkers)
        "POST" => Some(RegisterWorker)
        _ => None
      }
    ["api", "v1", "workers", id] =>
      match http_method {
        "GET" => Some(GetWorker(id))
        "DELETE" => Some(DeleteWorker(id))
        _ => None
      }
    ["api", "v1", "workers", id, "heartbeat"] =>
      if http_method == "POST" {
        Some(HeartbeatWorker(id))
      } else {
        None
      }
    ["api", "v1", "workers", id, "tasks", "claim"] =>
      if http_method == "POST" {
        Some(ClaimWorkerTask(id))
      } else {
        None
      }
    _ => None
  }
}

///|
fn resolve_remote_task_action_route(
  http_method : String,
  id : String,
  action : String,
) -> Route? {
  match (http_method, action) {
    ("POST", "complete") => Some(CompleteRemoteTask(id))
    ("POST", "fail") => Some(FailRemoteTask(id))
    ("POST", "renew") => Some(RenewRemoteTask(id))
    ("POST", "cancel") => Some(CancelRemoteTask(id))
    _ => None
  }
}

///|
fn resolve_remote_task_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  match segments {
    ["api", "v1", "remote-tasks"] =>
      match http_method {
        "GET" => Some(ListRemoteTasks)
        "POST" => Some(CreateRemoteTask)
        _ => None
      }
    ["api", "v1", "remote-tasks", id] =>
      if id == "reclaim" && http_method == "POST" {
        Some(ReclaimRemoteTasks)
      } else if http_method == "GET" {
        Some(GetRemoteTask(id))
      } else {
        None
      }
    ["api", "v1", "remote-tasks", id, action] =>
      resolve_remote_task_action_route(http_method, id, action)
    _ => None
  }
}

///|
fn resolve_analytics_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  match segments {
    ["api", "v1", "analytics", "compositions"] =>
      if http_method == "GET" {
        Some(MineCompositions)
      } else {
        None
      }
    _ => None
  }
}

///|
fn is_knowledge_reserved_id(id : String) -> Bool {
  id == "search" ||
  id == "answer" ||
  id == "hybrid-search" ||
  id == "page" ||
  id == "stats" ||
  id == "batch-delete" ||
  id == "export" ||
  id == "import" ||
  id == "purge"
}

///|
fn resolve_knowledge_item_route(http_method : String, id : String) -> Route? {
  match http_method {
    "GET" => Some(GetKnowledge(id))
    "DELETE" => Some(DeleteKnowledge(id))
    _ => None
  }
}

///|
fn get_only_route(http_method : String, route : Route) -> Route? {
  if http_method == "GET" {
    Some(route)
  } else {
    None
  }
}

///|
fn resolve_knowledge_reserved_route(
  http_method : String,
  id : String,
) -> Route? {
  match id {
    "page" => get_only_route(http_method, ListKnowledgePage)
    "stats" => get_only_route(http_method, GetKnowledgeStats)
    "batch-delete" => post_only_route(http_method, BatchDeleteKnowledge)
    "export" => get_only_route(http_method, ExportKnowledge)
    "import" => post_only_route(http_method, ImportKnowledge)
    "purge" => post_only_route(http_method, PurgeKnowledge)
    "search" => post_only_route(http_method, SearchKnowledge)
    "answer" => post_only_route(http_method, AnswerKnowledge)
    "hybrid-search" => post_only_route(http_method, HybridSearchKnowledge)
    _ => None
  }
}

///|
fn resolve_knowledge_route(
  http_method : String,
  segments : Array[String],
) -> Route? {
  match segments {
    ["api", "v1", "knowledge"] =>
      match http_method {
        "GET" => Some(ListKnowledge)
        "POST" => Some(IngestKnowledge)
        _ => None
      }
    ["api", "v1", "knowledge", id] =>
      if is_knowledge_reserved_id(id) {
        resolve_knowledge_reserved_route(http_method, id)
      } else {
        resolve_knowledge_item_route(http_method, id)
      }
    _ => None
  }
}

///|
fn is_known_path(path : String, segments : Array[String]) -> Bool {
  match path {
    "/api/v1/health" | "/" | "/frontend.js" => true
    _ =>
      match segments {
        ["api", "v1", "operators"]
        | ["api", "v1", "operators", _]
        | ["api", "v1", "operators", _, "versions", _]
        | ["api", "v1", "operators", _, "versions", _, "activate"]
        | ["api", "v1", "operators", _, "versions", _, "deprecate"]
        | ["api", "v1", "analytics", "compositions"]
        | ["api", "v1", "pipelines"]
        | ["api", "v1", "pipelines", _]
        | ["api", "v1", "runs"]
        | ["api", "v1", "runs", _]
        | ["api", "v1", "runs", _, "logs"]
        | ["api", "v1", "runs", _, "steps", _, "logs"]
        | ["api", "v1", "runs", _, "cancel"]
        | ["api", "v1", "workers"]
        | ["api", "v1", "workers", _]
        | ["api", "v1", "workers", _, "heartbeat"]
        | ["api", "v1", "workers", _, "tasks", "claim"]
        | ["api", "v1", "remote-tasks"]
        | ["api", "v1", "remote-tasks", _]
        | ["api", "v1", "remote-tasks", _, "complete"]
        | ["api", "v1", "remote-tasks", _, "fail"]
        | ["api", "v1", "remote-tasks", _, "renew"]
        | ["api", "v1", "remote-tasks", _, "cancel"]
        | ["api", "v1", "knowledge"]
        | ["api", "v1", "knowledge", _] => true
        _ => false
      }
  }
}

///|
/// Pure route resolution for static pages, health, operator, pipeline and run
/// APIs.
pub fn resolve_route(http_method : String, raw_path : String) -> Route {
  let path = path_only(raw_path)
  if http_method == "GET" {
    match path {
      "/api/v1/health" => return Health
      "/" => return Index
      "/frontend.js" => return FrontendJs
      _ => ()
    }
  }
  let segments = path_segments(path)
  match resolve_operator_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_pipeline_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_run_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_worker_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_remote_task_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_analytics_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  match resolve_knowledge_route(http_method, segments) {
    Some(route) => return route
    None => ()
  }
  if is_known_path(path, segments) {
    MethodNotAllowed(path)
  } else {
    NotFound(path)
  }
}

///|
pub fn json_response(
  status : Int32,
  reason : String,
  body : String,
) -> HttpResponseSpec {
  { status, reason, content_type: JSON_CONTENT_TYPE, body, }
}

///|
pub fn html_response(body : String) -> HttpResponseSpec {
  { status: 200, reason: "OK", content_type: HTML_CONTENT_TYPE, body, }
}

///|
pub fn javascript_response(body : String) -> HttpResponseSpec {
  { status: 200, reason: "OK", content_type: JAVASCRIPT_CONTENT_TYPE, body, }
}

///|
pub fn health_response() -> HttpResponseSpec {
  let health = @shared.HealthResponse::ok()
  json_response(200, "OK", health.to_json().stringify())
}

///|
pub fn not_found_response(path : String) -> HttpResponseSpec {
  let envelope = @shared.ApiErrorEnvelope::from_parts(
    "NOT_FOUND",
    "route not found: \{path}",
  )
  json_response(404, "Not Found", envelope.to_json().stringify())
}

///|
pub fn frontend_not_built_response() -> HttpResponseSpec {
  let envelope = @shared.ApiErrorEnvelope::from_parts(
    "FRONTEND_NOT_BUILT", "frontend bundle missing; run `moon build frontend --target js`",
  )
  json_response(503, "Service Unavailable", envelope.to_json().stringify())
}

///|
pub fn internal_error_response() -> HttpResponseSpec {
  let envelope = @shared.ApiErrorEnvelope::from_parts(
    "INTERNAL_ERROR", "internal server error",
  )
  json_response(500, "Internal Server Error", envelope.to_json().stringify())
}

///|
/// Render the JSON body of a response spec (used by router tests).
pub fn body_of(spec : HttpResponseSpec) -> String {
  spec.body
}

///|
fn status_reason_for_error(code : @shared.ErrorCode) -> (Int32, String) {
  match code {
    @shared.ErrorCode::ValidationError => (400, "Bad Request")
    @shared.ErrorCode::InvalidJson => (400, "Bad Request")
    @shared.ErrorCode::NotFound => (404, "Not Found")
    @shared.ErrorCode::MethodNotAllowed => (405, "Method Not Allowed")
    @shared.ErrorCode::Conflict => (409, "Conflict")
    @shared.ErrorCode::PayloadTooLarge => (413, "Payload Too Large")
    @shared.ErrorCode::UnsupportedMediaType => (415, "Unsupported Media Type")
    @shared.ErrorCode::UnprocessableEntity => (422, "Unprocessable Entity")
    @shared.ErrorCode::ExecutionFailed => (500, "Internal Server Error")
    @shared.ErrorCode::Timeout => (408, "Request Timeout")
    @shared.ErrorCode::Cancelled => (409, "Conflict")
    @shared.ErrorCode::InternalError => (500, "Internal Server Error")
  }
}

///|
/// Render a unified failure response with the mapped HTTP status.
pub fn error_response(error : @shared.OpforgeError) -> HttpResponseSpec {
  let (status, reason) = status_reason_for_error(error.code)
  let safe_error = match error.code {
    @shared.ErrorCode::InternalError =>
      @shared.OpforgeError::internal("internal server error")
    _ => error
  }
  let envelope : @shared.ApiResponse[String] = @shared.ApiResponse::failure(
    safe_error,
  )
  json_response(status, reason, @json.ToJson::to_json(envelope).stringify())
}

///|
/// Render a unified success response with the given HTTP status.
pub fn[T : @json.ToJson] success_response(
  status : Int32,
  reason : String,
  data : T,
) -> HttpResponseSpec {
  let envelope = @shared.ApiResponse::success(data)
  json_response(status, reason, @json.ToJson::to_json(envelope).stringify())
}
