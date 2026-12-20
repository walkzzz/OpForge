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
  NotFound(String)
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
/// Pure route resolution: only `GET` requests are supported in Sprint 1.
pub fn resolve_route(http_method : String, raw_path : String) -> Route {
  let path = path_only(raw_path)
  if http_method != "GET" {
    return NotFound(path)
  }
  match path {
    "/api/v1/health" => Health
    "/" => Index
    "/frontend.js" => FrontendJs
    _ => NotFound(path)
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
