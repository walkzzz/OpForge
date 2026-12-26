///|
/// Lifecycle state of a remote worker task.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum RemoteTaskStatus {
  Pending
  Running
  Succeeded
  Failed
}

///|
pub extend RemoteTaskStatus with Eq::{not_equal, equal}

///|
pub extend RemoteTaskStatus with Debug::{to_repr}

///|
pub extend RemoteTaskStatus with ToJson::{to_json}

///|
pub extend RemoteTaskStatus with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Whether the task has reached a terminal state.
pub fn RemoteTaskStatus::is_terminal(self : RemoteTaskStatus) -> Bool {
  match self {
    Succeeded | Failed => true
    Pending | Running => false
  }
}

///|
/// A unit of work dispatched to a registered remote worker. This is the
/// 0.3.5 protocol skeleton: metadata and payload travel over HTTP, while
/// authentication and cross-host scheduling remain out of scope.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RemoteTask {
  schema_version : String
  id : String
  worker_id : String
  kind : String
  payload : String
  status : RemoteTaskStatus
  attempts : Int32
  created_at : Int64
  updated_at : Int64
  result : String?
  error : String?
}

///|
pub extend RemoteTask with Eq::{not_equal, equal}

///|
pub extend RemoteTask with Debug::{to_repr}

///|
pub extend RemoteTask with ToJson::{to_json}

///|
pub extend RemoteTask with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Build a pending remote task stamped with the provided server time.
pub fn RemoteTask::new(
  id : String,
  worker_id : String,
  kind : String,
  payload : String,
  now_ms : Int64,
) -> RemoteTask {
  {
    schema_version: SCHEMA_VERSION,
    id,
    worker_id,
    kind,
    payload,
    status: Pending,
    attempts: 0,
    created_at: now_ms,
    updated_at: now_ms,
    result: None,
    error: None,
  }
}

///|
/// Persisted snapshot of remote tasks (`{data_dir}/remote-tasks.json`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RemoteTaskSnapshot {
  schema_version : String
  tasks : Array[RemoteTask]
}

///|
pub extend RemoteTaskSnapshot with Eq::{not_equal, equal}

///|
pub extend RemoteTaskSnapshot with Debug::{to_repr}

///|
pub extend RemoteTaskSnapshot with ToJson::{to_json}

///|
pub extend RemoteTaskSnapshot with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RemoteTaskSnapshot::new(tasks : Array[RemoteTask]) -> RemoteTaskSnapshot {
  { schema_version: SCHEMA_VERSION, tasks, }
}

///|
/// Request body for dispatching a remote task. When `id` is omitted the
/// server generates a unique id; `payload` defaults to the empty string.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RemoteTaskRequest {
  id : String?
  worker_id : String
  kind : String
  payload : String?
}

///|
pub extend RemoteTaskRequest with Eq::{not_equal, equal}

///|
pub extend RemoteTaskRequest with Debug::{to_repr}

///|
pub extend RemoteTaskRequest with ToJson::{to_json}

///|
pub extend RemoteTaskRequest with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RemoteTaskRequest::new(
  worker_id : String,
  kind : String,
) -> RemoteTaskRequest {
  { id: None, worker_id, kind, payload: None, }
}

///|
/// Completion report sent by the worker that claimed the task.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RemoteTaskCompletion {
  worker_id : String
  result : String
}

///|
pub extend RemoteTaskCompletion with Eq::{not_equal, equal}

///|
pub extend RemoteTaskCompletion with Debug::{to_repr}

///|
pub extend RemoteTaskCompletion with ToJson::{to_json}

///|
pub extend RemoteTaskCompletion with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
pub fn RemoteTaskCompletion::new(
  worker_id : String,
  result : String,
) -> RemoteTaskCompletion {
  { worker_id, result, }
}

///|
/// Failure report sent by the worker that claimed the task.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RemoteTaskFailure {
  worker_id : String
  error : String
}

///|
pub extend RemoteTaskFailure with Eq::{not_equal, equal}

///|
pub extend RemoteTaskFailure with Debug::{to_repr}

///|
pub extend RemoteTaskFailure with ToJson::{to_json}

///|
pub extend RemoteTaskFailure with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RemoteTaskFailure::new(
  worker_id : String,
  error : String,
) -> RemoteTaskFailure {
  { worker_id, error, }
}
