///|
/// Request body accepted by the run submission API. Every field is optional;
/// either `pipeline` or `pipeline_id` must be present.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RunRequest {
  run_id : String?
  pipeline_id : String?
  pipeline : PipelineDefinition?
  timeout_ms : Int32?
  run_timeout_ms : Int32?
  max_retries : Int32?
  max_parallel_steps : Int32?
  worker_id : String?
}

///|
pub extend RunRequest with Eq::{not_equal, equal}

///|
pub extend RunRequest with Debug::{to_repr}

///|
pub extend RunRequest with ToJson::{to_json}

///|
pub extend RunRequest with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RunRequest::new() -> RunRequest {
  {
    run_id: None,
    pipeline_id: None,
    pipeline: None,
    timeout_ms: None,
    run_timeout_ms: None,
    max_retries: None,
    max_parallel_steps: None,
    worker_id: None,
  }
}

///|
/// Incremental log chunk returned by the run logs API.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LogChunk {
  run_id : String
  offset : Int32
  next_offset : Int32
  content : String
  eof : Bool
}

///|
pub extend LogChunk with Eq::{not_equal, equal}

///|
pub extend LogChunk with Debug::{to_repr}

///|
pub extend LogChunk with ToJson::{to_json}

///|
pub extend LogChunk with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn LogChunk::new(
  run_id : String,
  offset : Int32,
  next_offset : Int32,
  content : String,
  eof : Bool,
) -> LogChunk {
  { run_id, offset, next_offset, content, eof, }
}

///|
/// Paginated result of listing runs.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RunListResult {
  items : Array[RunRecord]
  total : Int32
  page : Int32
  page_size : Int32
}

///|
pub extend RunListResult with Eq::{not_equal, equal}

///|
pub extend RunListResult with Debug::{to_repr}

///|
pub extend RunListResult with ToJson::{to_json}

///|
pub extend RunListResult with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn RunListResult::new(
  items : Array[RunRecord],
  total : Int32,
  page : Int32,
  page_size : Int32,
) -> RunListResult {
  { items, total, page, page_size, }
}
