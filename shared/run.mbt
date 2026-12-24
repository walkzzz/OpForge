///|
/// Lifecycle status of a run or step run.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum RunStatus {
  Pending
  Running
  Succeeded
  Failed
  Cancelled
}

///|
pub extend RunStatus with Eq::{not_equal, equal}

///|
pub extend RunStatus with Debug::{to_repr}

///|
pub extend RunStatus with ToJson::{to_json}

///|
pub extend RunStatus with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Log severity for run/step log events.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum LogLevel {
  Debug
  Info
  Warn
  Error
}

///|
pub extend LogLevel with Eq::{not_equal, equal}

///|
pub extend LogLevel with Debug::{to_repr}

///|
pub extend LogLevel with ToJson::{to_json}

///|
pub extend LogLevel with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Compact error summary attached to a failed step or run.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ErrorSummary {
  code : String
  message : String
  step_id : String?
}

///|
pub extend ErrorSummary with Eq::{not_equal, equal}

///|
pub extend ErrorSummary with Debug::{to_repr}

///|
pub extend ErrorSummary with ToJson::{to_json}

///|
pub extend ErrorSummary with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ErrorSummary::new(code : String, message : String) -> ErrorSummary {
  { code, message, step_id: None, }
}

///|
/// Execution record for one step of a run.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct StepRun {
  step_id : String
  status : RunStatus
  started_at : Int64?
  finished_at : Int64?
  output_refs : Array[DataRef]
  error : ErrorSummary?
  attempts : Int32
}

///|
pub extend StepRun with Eq::{not_equal, equal}

///|
pub extend StepRun with Debug::{to_repr}

///|
pub extend StepRun with ToJson::{to_json}

///|
pub extend StepRun with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn StepRun::new(step_id : String) -> StepRun {
  {
    step_id,
    status: Pending,
    started_at: None,
    finished_at: None,
    output_refs: [],
    error: None,
    attempts: 0,
  }
}

///|
/// Persistent record of a pipeline execution.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RunRecord {
  schema_version : String
  id : String
  pipeline_id : String
  status : RunStatus
  created_at : Int64
  started_at : Int64?
  finished_at : Int64?
  steps : Array[StepRun]
  error : ErrorSummary?
  worker_id : String?
}

///|
pub extend RunRecord with Eq::{not_equal, equal}

///|
pub extend RunRecord with Debug::{to_repr}

///|
pub extend RunRecord with ToJson::{to_json}

///|
pub extend RunRecord with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RunRecord::new(
  id : String,
  pipeline_id : String,
  created_at : Int64,
) -> RunRecord {
  {
    schema_version: SCHEMA_VERSION,
    id,
    pipeline_id,
    status: Pending,
    created_at,
    started_at: None,
    finished_at: None,
    steps: [],
    error: None,
    worker_id: None,
  }
}

///|
/// Structured log event emitted by a run or step.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LogEvent {
  run_id : String
  step_id : String?
  timestamp : Int64
  level : LogLevel
  message : String
}

///|
pub extend LogEvent with Eq::{not_equal, equal}

///|
pub extend LogEvent with Debug::{to_repr}

///|
pub extend LogEvent with ToJson::{to_json}

///|
pub extend LogEvent with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn LogEvent::new(
  run_id : String,
  level : LogLevel,
  message : String,
  timestamp : Int64,
) -> LogEvent {
  { run_id, step_id: None, timestamp, level, message, }
}
