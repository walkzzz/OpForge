///|
/// Execution host kind for a worker. Only local processes are supported in
/// 0.2.x; remote kinds are reserved for the external adapter protocol.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum WorkerKind {
  LocalProcess
}

///|
pub extend WorkerKind with Eq::{not_equal, equal}

///|
pub extend WorkerKind with Debug::{to_repr}

///|
pub extend WorkerKind with ToJson::{to_json}

///|
pub extend WorkerKind with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Liveness state of a worker. `Offline` is derived at read time when the
/// heartbeat timeout has elapsed; the stored value reflects the last write.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum WorkerStatus {
  Active
  Offline
}

///|
pub extend WorkerStatus with Eq::{not_equal, equal}

///|
pub extend WorkerStatus with Debug::{to_repr}

///|
pub extend WorkerStatus with ToJson::{to_json}

///|
pub extend WorkerStatus with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Descriptor of a registered execution worker shared by API, CLI and MCP.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkerDescriptor {
  schema_version : String
  id : String
  name : String
  kind : WorkerKind
  capabilities : Capabilities
  max_parallel_steps : Int32
  heartbeat_timeout_ms : Int32
  status : WorkerStatus
  registered_at : Int64
  last_heartbeat_at : Int64
}

///|
pub extend WorkerDescriptor with Eq::{not_equal, equal}

///|
pub extend WorkerDescriptor with Debug::{to_repr}

///|
pub extend WorkerDescriptor with ToJson::{to_json}

///|
pub extend WorkerDescriptor with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn WorkerDescriptor::new(id : String, name : String) -> WorkerDescriptor {
  {
    schema_version: SCHEMA_VERSION,
    id,
    name,
    kind: LocalProcess,
    capabilities: Capabilities::new(true, false),
    max_parallel_steps: 1,
    heartbeat_timeout_ms: 30000,
    status: Active,
    registered_at: 0L,
    last_heartbeat_at: 0L,
  }
}

///|
/// Persisted snapshot of the worker registry (`{data_dir}/workers.json`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WorkerSnapshot {
  schema_version : String
  workers : Array[WorkerDescriptor]
}

///|
pub extend WorkerSnapshot with Eq::{not_equal, equal}

///|
pub extend WorkerSnapshot with Debug::{to_repr}

///|
pub extend WorkerSnapshot with ToJson::{to_json}

///|
pub extend WorkerSnapshot with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn WorkerSnapshot::new(workers : Array[WorkerDescriptor]) -> WorkerSnapshot {
  { schema_version: SCHEMA_VERSION, workers, }
}
