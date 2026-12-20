///|
/// Whether a string is safe to use as a single path component.
pub fn is_safe_component(value : String) -> Bool {
  if value.is_empty() || value == "." || value == ".." {
    return false
  }
  for index = 0; index < value.length(); index = index + 1 {
    let code = value[index]
    let allowed = (code >= 'a' && code <= 'z') ||
      (code >= 'A' && code <= 'Z') ||
      (code >= '0' && code <= '9') ||
      code == '.' ||
      code == '_' ||
      code == '-'
    if !allowed {
      return false
    }
  }
  true
}

///|
fn join_path(base : String, child : String) -> String {
  if base.is_empty() {
    child
  } else if base.has_suffix("/") || base.has_suffix("\\") {
    "\{base}\{child}"
  } else {
    "\{base}/\{child}"
  }
}

///|
pub fn runs_root_path(data_dir : String) -> String {
  join_path(data_dir, "runs")
}

///|
pub fn run_dir_path(data_dir : String, run_id : String) -> String {
  join_path(runs_root_path(data_dir), run_id)
}

///|
pub fn run_record_path(data_dir : String, run_id : String) -> String {
  join_path(run_dir_path(data_dir, run_id), "run.json")
}

///|
pub fn run_logs_dir_path(data_dir : String, run_id : String) -> String {
  join_path(run_dir_path(data_dir, run_id), "logs")
}

///|
pub fn step_log_path(
  data_dir : String,
  run_id : String,
  step_id : String,
) -> String {
  join_path(run_logs_dir_path(data_dir, run_id), "\{step_id}.log")
}

///|
pub fn step_dir_path(
  data_dir : String,
  run_id : String,
  step_id : String,
) -> String {
  join_path(join_path(run_dir_path(data_dir, run_id), "steps"), step_id)
}

///|
pub fn step_input_dir_path(
  data_dir : String,
  run_id : String,
  step_id : String,
) -> String {
  join_path(step_dir_path(data_dir, run_id, step_id), "input")
}

///|
pub fn step_output_dir_path(
  data_dir : String,
  run_id : String,
  step_id : String,
) -> String {
  join_path(step_dir_path(data_dir, run_id, step_id), "output")
}

///|
pub fn external_inputs_dir_path(data_dir : String) -> String {
  join_path(data_dir, "inputs")
}

///|
pub fn external_input_path(data_dir : String, name : String) -> String {
  join_path(external_inputs_dir_path(data_dir), name)
}

///|
pub fn run_cancel_flag_path(data_dir : String, run_id : String) -> String {
  join_path(run_dir_path(data_dir, run_id), "cancel")
}

///|
fn run_is_terminal(status : @shared.RunStatus) -> Bool {
  match status {
    @shared.RunStatus::Succeeded
    | @shared.RunStatus::Failed
    | @shared.RunStatus::Cancelled => true
    @shared.RunStatus::Pending | @shared.RunStatus::Running => false
  }
}

///|
/// Persist a run record atomically to `runs/<run_id>/run.json`.
pub async fn save_run_record(
  data_dir : String,
  record : @shared.RunRecord,
) -> Result[Unit, @shared.OpforgeError] {
  if !is_safe_component(record.id) {
    return Err(
      @shared.OpforgeError::validation("invalid run id '\{record.id}'"),
    )
  }
  let dir = run_dir_path(data_dir, record.id)
  let path = run_record_path(data_dir, record.id)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let text = record.to_json().stringify()
  match write_temp_file(tmp_path, text) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  match replace_file(tmp_path, path) {
    Some(message) => {
      @fs.remove(tmp_path, allow_missing=true) catch {
        _ => ()
      }
      Err(@shared.OpforgeError::internal(message))
    }
    None => Ok(())
  }
}

///|
/// Load one run record from disk.
pub async fn load_run_record(
  data_dir : String,
  run_id : String,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if !is_safe_component(run_id) {
    return Err(@shared.OpforgeError::validation("invalid run id '\{run_id}'"))
  }
  let path = run_record_path(data_dir, run_id)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Err(@shared.OpforgeError::not_found("run '\{run_id}' not found"))
  }
  let text = @fs.read_text(path) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to read run record '\{run_id}'"),
      )
  }
  let parsed : @shared.RunRecord? = Some(@json.from_json(@json.parse(text))) catch {
    _ => None
  }
  match parsed {
    Some(record) => Ok(record)
    None =>
      Err(@shared.OpforgeError::internal("run record '\{run_id}' is corrupt"))
  }
}

///|
/// Load all persisted run records, newest first (created_at desc, id asc).
pub async fn list_run_records(
  data_dir : String,
) -> Result[Array[@shared.RunRecord], @shared.OpforgeError] {
  let root = runs_root_path(data_dir)
  let exists = @fs.exists(root) catch { _ => false }
  if !exists {
    return Ok([])
  }
  let names = @fs.readdir(root, sort=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to list runs directory"),
      )
  }
  let records : Array[@shared.RunRecord] = []
  for name in names {
    match load_run_record(data_dir, name) {
      Ok(record) => records.push(record)
      Err(_) => ()
    }
  }
  records.sort_by((a, b) => {
    if a.created_at == b.created_at {
      a.id.compare(b.id)
    } else if a.created_at > b.created_at {
      -1
    } else {
      1
    }
  })
  Ok(records)
}

///|
/// Append text to a step's log file (creating directories as needed).
pub async fn append_step_log(
  data_dir : String,
  run_id : String,
  step_id : String,
  text : String,
) -> Unit {
  let dir = run_logs_dir_path(data_dir, run_id)
  let path = step_log_path(data_dir, run_id, step_id)
  @fs.mkdir(dir, recursive=true, allow_existing=true) catch {
    _ => ()
  }
  @fs.write_text(path, text, append=true) catch {
    error => eprintln("opforge runtime: failed to append log \{path}: \{error}")
  }
}

///|
/// Read run logs from `offset` across all steps in step order.
pub async fn read_run_logs(
  data_dir : String,
  run_id : String,
  offset : Int32,
) -> Result[@shared.LogChunk, @shared.OpforgeError] {
  let record = match load_run_record(data_dir, run_id) {
    Ok(record) => record
    Err(error) => return Err(error)
  }
  let builder = StringBuilder()
  for step in record.steps {
    let path = step_log_path(data_dir, run_id, step.step_id)
    let exists = @fs.exists(path) catch { _ => false }
    if exists {
      let text = @fs.read_text(path) catch { _ => "" }
      builder.write_string(text)
    }
  }
  let full = builder.to_string()
  let total = full.length()
  let start = if offset < 0 {
    0
  } else if offset > total {
    total
  } else {
    offset
  }
  let content = full[start:total].to_owned()
  let eof = run_is_terminal(record.status)
  Ok(@shared.LogChunk::new(run_id, start, total, content, eof))
}

///|
/// Write a cancellation flag for a run; the executor polls this marker.
pub async fn request_run_cancel(
  data_dir : String,
  run_id : String,
) -> Result[Unit, @shared.OpforgeError] {
  if !is_safe_component(run_id) {
    return Err(@shared.OpforgeError::validation("invalid run id '\{run_id}'"))
  }
  let dir = run_dir_path(data_dir, run_id)
  match ensure_data_dir(dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let path = run_cancel_flag_path(data_dir, run_id)
  @fs.write_text(path, "1") catch {
    error =>
      return Err(
        @shared.OpforgeError::internal("failed to write cancel flag: \{error}"),
      )
  }
  Ok(())
}

///|
/// Whether cancellation has been requested for a run.
pub async fn is_run_cancel_requested(
  data_dir : String,
  run_id : String,
) -> Bool {
  @fs.exists(run_cancel_flag_path(data_dir, run_id)) catch {
    _ => false
  }
}

///|
/// Generate a unique run id under the data directory.
pub async fn generate_run_id(data_dir : String) -> String {
  let base = "run-\{@async.now()}"
  let mut candidate = base
  let mut suffix = 0
  for ;; {
    let exists = @fs.exists(run_record_path(data_dir, candidate)) catch {
      _ => false
    }
    if !exists {
      break
    }
    suffix += 1
    candidate = "\{base}-\{suffix}"
  }
  candidate
}

///|
/// Load a saved pipeline definition from `pipelines/<id>.json`.
pub async fn load_pipeline_by_id(
  data_dir : String,
  pipeline_id : String,
) -> Result[@shared.PipelineDefinition, @shared.OpforgeError] {
  if !is_safe_component(pipeline_id) {
    return Err(
      @shared.OpforgeError::validation("invalid pipeline id '\{pipeline_id}'"),
    )
  }
  let path = join_path(join_path(data_dir, "pipelines"), "\{pipeline_id}.json")
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Err(
      @shared.OpforgeError::not_found("pipeline '\{pipeline_id}' not found"),
    )
  }
  let text = @fs.read_text(path) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to read pipeline '\{pipeline_id}'",
        ),
      )
  }
  let parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
    _ => None
  }
  match parsed {
    Some(pipeline) => Ok(pipeline)
    None =>
      Err(
        @shared.OpforgeError::internal("pipeline '\{pipeline_id}' is corrupt"),
      )
  }
}
