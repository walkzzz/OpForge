///|
/// Canonical uppercase log level text.
pub fn LogLevel::as_code(self : LogLevel) -> String {
  match self {
    Debug => "DEBUG"
    Info => "INFO"
    Warn => "WARN"
    Error => "ERROR"
  }
}

///|
/// Parse a log level name (case-insensitive). Unknown values yield `None`.
pub fn parse_log_level(text : String) -> LogLevel? {
  let value = text.trim().to_owned()
  if value.equal_ignore_ascii_case("debug") {
    Some(Debug)
  } else if value.equal_ignore_ascii_case("info") {
    Some(Info)
  } else if value.equal_ignore_ascii_case("warn") ||
    value.equal_ignore_ascii_case("warning") {
    Some(Warn)
  } else if value.equal_ignore_ascii_case("error") {
    Some(Error)
  } else {
    None
  }
}

///|
/// Resolve the configured minimum log level from `OPFORGE_LOG_LEVEL`.
/// Defaults to `Info` for missing or invalid values.
pub fn resolve_log_level_from(value : String?) -> LogLevel {
  match value {
    None => Info
    Some(raw) =>
      match parse_log_level(raw) {
        Some(level) => level
        None => Info
      }
  }
}

///|
/// Whether `level` should be emitted when the minimum configured level is
/// `min_level`.
pub fn log_level_enabled(min_level : LogLevel, level : LogLevel) -> Bool {
  match (min_level, level) {
    (Debug, _) => true
    (Info, Debug) => false
    (Info, _) => true
    (Warn, Debug) | (Warn, Info) => false
    (Warn, _) => true
    (Error, Error) => true
    (Error, _) => false
  }
}

///|
/// Structured log entry with optional request/run identifiers and error code.
pub(all) struct LogEntry {
  timestamp_ms : Int64
  level : LogLevel
  component : String
  message : String
  request_id : String?
  run_id : String?
  error_code : String?
}

///|
pub fn LogEntry::new(
  timestamp_ms : Int64,
  level : LogLevel,
  component : String,
  message : String,
) -> LogEntry {
  {
    timestamp_ms,
    level,
    component,
    message,
    request_id: None,
    run_id: None,
    error_code: None,
  }
}

///|
pub fn LogEntry::with_request(
  self : LogEntry,
  request_id : String?,
) -> LogEntry {
  { ..self, request_id, }
}

///|
pub fn LogEntry::with_run(self : LogEntry, run_id : String?) -> LogEntry {
  { ..self, run_id, }
}

///|
pub fn LogEntry::with_error_code(
  self : LogEntry,
  error_code : String?,
) -> LogEntry {
  { ..self, error_code, }
}

///|
/// Format a structured log entry as one JSON line with stable fields:
/// `ts`, `level`, `component`, `message` and optional `request_id`, `run_id`,
/// `error_code` (omitted when absent/empty).
pub fn format_log_line(entry : LogEntry) -> String {
  let fields : Map[String, Json] = Map([
    (
      "ts",
      Json::number(entry.timestamp_ms.to_double(), repr="\{entry.timestamp_ms}"),
    ),
    ("level", Json::string(entry.level.as_code())),
    ("component", Json::string(entry.component)),
    ("message", Json::string(entry.message)),
  ])
  match entry.request_id {
    Some(value) if !value.is_empty() =>
      fields.set("request_id", Json::string(value))
    _ => ()
  }
  match entry.run_id {
    Some(value) if !value.is_empty() =>
      fields.set("run_id", Json::string(value))
    _ => ()
  }
  match entry.error_code {
    Some(value) if !value.is_empty() =>
      fields.set("error_code", Json::string(value))
    _ => ()
  }
  Json::object(fields).stringify()
}
