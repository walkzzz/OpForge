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
) -> Unit {
  let route = resolve_route(request.meth.to_string(), request.path)
  let spec = response_for_route(route, INDEX_HTML_PATH, FRONTEND_JS_PATH)
  send_spec(conn, spec)
  println(
    request_log_message(request.meth.to_string(), request.path, spec.status),
  )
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
