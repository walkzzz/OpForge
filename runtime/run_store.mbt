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
/// Persist a run record atomically to `runs/<run_id>/run.json`, serialized
/// across processes by the data-directory lock.
pub async fn save_run_record(
  data_dir : String,
  record : @shared.RunRecord,
) -> Result[Unit, @shared.OpforgeError] {
  with_data_lock(data_dir, () => save_run_record_unlocked(data_dir, record))
}

///|
/// Unlocked persistence body; callers must already hold the data-directory
/// lock (see `save_run_record`).
async fn save_run_record_unlocked(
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
  migrations~ : Array[SchemaMigration] = [],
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
  let parsed : @shared.RunRecord? = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) => None
    Ok(json) => {
      let json = match json {
        { "schema_version": String(version), .. } =>
          if version != @shared.SCHEMA_VERSION {
            if migrations.length() == 0 {
              return Err(
                @shared.OpforgeError::internal(
                  "run record '\{run_id}' has unsupported schema_version '\{version}'",
                ),
              )
            }
            match
              apply_migrations(
                json,
                version,
                @shared.SCHEMA_VERSION,
                migrations,
              ) {
              Err(_) =>
                return Err(
                  @shared.OpforgeError::internal(
                    "run record '\{run_id}' has unsupported schema_version '\{version}'",
                  ),
                )
              Ok(migrated) => migrated
            }
          } else {
            json
          }
        _ => json
      }
      Some(@json.from_json(json)) catch {
        _ => None
      }
    }
  }
  match parsed {
    Some(record) =>
      if record.schema_version != @shared.SCHEMA_VERSION {
        Err(
          @shared.OpforgeError::internal(
            "run record '\{run_id}' has unsupported schema_version '\{record.schema_version}'",
          ),
        )
      } else {
        Ok(record)
      }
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
  migrations~ : Array[SchemaMigration] = [],
) -> Result[@shared.PipelineDefinition, @shared.OpforgeError] {
  if !is_safe_component(pipeline_id) || is_reserved_pipeline_id(pipeline_id) {
    return Err(
      @shared.OpforgeError::validation("invalid pipeline id '\{pipeline_id}'"),
    )
  }
  let path = pipeline_file_path(data_dir, pipeline_id)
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
  let parsed : @shared.PipelineDefinition? = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) => None
    Ok(json) => {
      let json = match json {
        { "schema_version": String(version), .. } =>
          if version != @shared.SCHEMA_VERSION {
            if migrations.length() == 0 {
              return Err(
                @shared.OpforgeError::internal(
                  "pipeline '\{pipeline_id}' has unsupported schema_version '\{version}'",
                ),
              )
            }
            match
              apply_migrations(
                json,
                version,
                @shared.SCHEMA_VERSION,
                migrations,
              ) {
              Err(_) =>
                return Err(
                  @shared.OpforgeError::internal(
                    "pipeline '\{pipeline_id}' has unsupported schema_version '\{version}'",
                  ),
                )
              Ok(migrated) => migrated
            }
          } else {
            json
          }
        _ => json
      }
      Some(@json.from_json(json)) catch {
        _ => None
      }
    }
  }
  match parsed {
    Some(pipeline) =>
      if pipeline.schema_version != @shared.SCHEMA_VERSION {
        Err(
          @shared.OpforgeError::internal(
            "pipeline '\{pipeline_id}' has unsupported schema_version '\{pipeline.schema_version}'",
          ),
        )
      } else {
        Ok(pipeline)
      }
    None =>
      Err(
        @shared.OpforgeError::internal("pipeline '\{pipeline_id}' is corrupt"),
      )
  }
}

///|
/// Pipeline ids `validate` and `plan` are reserved by the validation/planning
/// routes.
pub fn is_reserved_pipeline_id(pipeline_id : String) -> Bool {
  pipeline_id == "validate" || pipeline_id == "plan"
}

///|
/// Path of a saved pipeline definition file.
pub fn pipeline_file_path(data_dir : String, pipeline_id : String) -> String {
  join_path(join_path(data_dir, "pipelines"), "\{pipeline_id}.json")
}

///|
/// Whether a saved pipeline file exists.
pub async fn pipeline_exists(data_dir : String, pipeline_id : String) -> Bool {
  if !is_safe_component(pipeline_id) || is_reserved_pipeline_id(pipeline_id) {
    return false
  }
  @fs.exists(pipeline_file_path(data_dir, pipeline_id)) catch {
    _ => false
  }
}

///|
/// Persist a pipeline definition atomically to `pipelines/<id>.json`,
/// serialized across processes by the data-directory lock.
pub async fn save_pipeline(
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
) -> Result[Unit, @shared.OpforgeError] {
  with_data_lock(data_dir, () => save_pipeline_unlocked(data_dir, pipeline))
}

///|
/// Unlocked persistence body; callers must already hold the data-directory
/// lock (see `save_pipeline`).
async fn save_pipeline_unlocked(
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
) -> Result[Unit, @shared.OpforgeError] {
  if !is_safe_component(pipeline.id) || is_reserved_pipeline_id(pipeline.id) {
    return Err(
      @shared.OpforgeError::validation("invalid pipeline id '\{pipeline.id}'"),
    )
  }
  let dir = join_path(data_dir, "pipelines")
  let path = pipeline_file_path(data_dir, pipeline.id)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let text = pipeline.to_json().stringify()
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
/// List all saved pipelines sorted by id.
pub async fn list_pipelines(
  data_dir : String,
) -> Result[Array[@shared.PipelineDefinition], @shared.OpforgeError] {
  let root = join_path(data_dir, "pipelines")
  let exists = @fs.exists(root) catch { _ => false }
  if !exists {
    return Ok([])
  }
  let names = @fs.readdir(root, sort=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to list pipelines directory"),
      )
  }
  let pipelines : Array[@shared.PipelineDefinition] = []
  for name in names {
    if name.has_suffix(".json") {
      let id = name[:name.length() - 5].to_owned()
      match load_pipeline_by_id(data_dir, id) {
        Ok(pipeline) => pipelines.push(pipeline)
        Err(error) =>
          eprintln(
            "opforge runtime: skipping pipeline '\{id}': \{error.message}",
          )
      }
    }
  }
  pipelines.sort_by((a, b) => compare_pipeline_ids(a.id, b.id))
  Ok(pipelines)
}

///|
/// Delete a saved pipeline and return the deleted definition.
pub async fn delete_pipeline(
  data_dir : String,
  pipeline_id : String,
) -> Result[@shared.PipelineDefinition, @shared.OpforgeError] {
  let pipeline = match load_pipeline_by_id(data_dir, pipeline_id) {
    Ok(pipeline) => pipeline
    Err(error) => return Err(error)
  }
  let path = pipeline_file_path(data_dir, pipeline_id)
  @fs.remove(path, allow_missing=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to delete pipeline '\{pipeline_id}'",
        ),
      )
  }
  Ok(pipeline)
}

///|
/// Read logs for one step of a run from `offset`.
pub async fn read_step_logs(
  data_dir : String,
  run_id : String,
  step_id : String,
  offset : Int32,
) -> Result[@shared.LogChunk, @shared.OpforgeError] {
  let record = match load_run_record(data_dir, run_id) {
    Ok(record) => record
    Err(error) => return Err(error)
  }
  let mut found = false
  for step in record.steps {
    if step.step_id == step_id {
      found = true
    }
  }
  if !found {
    return Err(
      @shared.OpforgeError::not_found(
        "step '\{step_id}' not found in run '\{run_id}'",
      ),
    )
  }
  if !is_safe_component(step_id) {
    return Err(@shared.OpforgeError::validation("invalid step id '\{step_id}'"))
  }
  let path = step_log_path(data_dir, run_id, step_id)
  let exists = @fs.exists(path) catch { _ => false }
  let full = if exists { @fs.read_text(path) catch { _ => "" } } else { "" }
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
/// Lexicographic comparison for pipeline ids (String::compare is SHORTLEX).
fn compare_pipeline_ids(a : String, b : String) -> Int32 {
  let limit = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < limit; i = i + 1 {
    if a[i] != b[i] {
      return if a[i] < b[i] { -1 } else { 1 }
    }
  }
  let a_len = a.length()
  let b_len = b.length()
  if a_len == b_len {
    0
  } else if a_len < b_len {
    -1
  } else {
    1
  }
}
