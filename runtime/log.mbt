///|
fn runtime_log_level() -> @shared.LogLevel {
  @shared.resolve_log_level_from(@env.get_env_var("OPFORGE_LOG_LEVEL"))
}

///|
fn log_runtime(
  level : @shared.LogLevel,
  message : String,
  run_id : String?,
  error_code : String?,
) -> Unit {
  if @shared.log_level_enabled(runtime_log_level(), level) {
    let entry = @shared.LogEntry::new(@async.now(), level, "runtime", message)
      .with_run(run_id)
      .with_error_code(error_code)
    eprintln(@shared.format_log_line(entry))
  }
}
