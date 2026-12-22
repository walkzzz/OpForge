///|
fn mcp_log(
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
    let entry = @shared.LogEntry::new(@async.now(), level, "mcp", message)
      .with_request(request_id)
      .with_run(run_id)
      .with_error_code(error_code)
    eprintln(@shared.format_log_line(entry))
  }
}

///|
fn tool_outcome_error_code(outcome : ToolOutcome) -> String? {
  if !outcome.is_error {
    return None
  }
  match outcome.payload {
    { "error": { "code": String(code), .. }, .. } => Some(code)
    _ => None
  }
}
