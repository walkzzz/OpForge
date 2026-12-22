///|
const DEFAULT_REQUEST_TIMEOUT_MS : Int32 = 30000

///|
const DEFAULT_MAX_CONCURRENCY : Int32 = 64

///|
fn resolve_positive_int_env(value : String?, default_value : Int32) -> Int32 {
  match value {
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw.trim())) catch {
        _ => None
      }
      match parsed {
        Some(limit) if limit > 0 => limit
        _ => default_value
      }
    }
    None => default_value
  }
}

///|
fn resolve_request_timeout_ms_from(value : String?) -> Int32 {
  resolve_positive_int_env(value, DEFAULT_REQUEST_TIMEOUT_MS)
}

///|
fn resolve_max_concurrency_from(value : String?) -> Int32 {
  resolve_positive_int_env(value, DEFAULT_MAX_CONCURRENCY)
}

///|
let request_semaphore : @async.Semaphore = @async.Semaphore(
  resolve_max_concurrency_from(@env.get_env_var("OPFORGE_MAX_CONCURRENCY")),
)

///|
fn backend_log(
  level : @shared.LogLevel,
  message : String,
  request_id : String?,
  run_id : String?,
  error_code : String?,
) -> Unit {
  let min_level = @shared.resolve_log_level_from(
    @env.get_env_var("OPFORGE_LOG_LEVEL"),
  )
  if @shared.log_level_enabled(min_level, level) {
    let entry = @shared.LogEntry::new(@async.now(), level, "backend", message)
      .with_request(request_id)
      .with_run(run_id)
      .with_error_code(error_code)
    eprintln(@shared.format_log_line(entry))
  }
}

///|
/// Response class that never includes internal error details in the body.
fn error_code_from_response(response : HttpResponseSpec) -> String? {
  if response.status < 400 {
    return None
  }
  let parsed : Json? = Some(@json.parse(response.body)) catch { _ => None }
  match parsed {
    Some({ "error": { "code": String(code), .. }, .. }) => Some(code)
    _ => None
  }
}

///|
fn log_response(
  level : @shared.LogLevel,
  message : String,
  request_id : String?,
  run_id : String?,
  response : HttpResponseSpec,
) -> Unit {
  backend_log(
    level,
    message,
    request_id,
    run_id,
    error_code_from_response(response),
  )
}
