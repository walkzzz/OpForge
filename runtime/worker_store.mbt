///|
const WORKER_DATA_FILE_NAME : String = "workers.json"

///|
/// Compose the worker snapshot file path for a data directory.
pub fn worker_file_path(data_dir : String) -> String {
  join_path(data_dir, WORKER_DATA_FILE_NAME)
}

///|
fn decode_worker_snapshot(
  text : String,
) -> Result[@shared.WorkerSnapshot, @shared.OpforgeError] {
  let json = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return Err(
        @shared.OpforgeError::internal(
          "worker data file is not a valid snapshot",
        ),
      )
    Ok(json) => json
  }
  let parsed : @shared.WorkerSnapshot? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(snapshot) => Ok(snapshot)
    None =>
      Err(
        @shared.OpforgeError::internal(
          "worker data file is not a valid snapshot",
        ),
      )
  }
}

///|
fn validate_worker_snapshot(
  snapshot : @shared.WorkerSnapshot,
) -> Result[Unit, @shared.OpforgeError] {
  if snapshot.schema_version.trim().is_empty() {
    return Err(
      @shared.OpforgeError::validation("schema_version must not be empty"),
    )
  }
  if snapshot.schema_version != @shared.SCHEMA_VERSION {
    return Err(
      @shared.OpforgeError::internal(
        "worker data file has unsupported schema_version '\{snapshot.schema_version}' (expected '\{@shared.SCHEMA_VERSION}')",
      ),
    )
  }
  let seen : Array[String] = []
  for worker in snapshot.workers {
    match @core.validate_worker_descriptor(worker) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    if seen.contains(worker.id) {
      return Err(
        @shared.OpforgeError::validation("duplicate worker entry \{worker.id}"),
      )
    }
    seen.push(worker.id)
  }
  Ok(())
}

///|
/// Load worker descriptors from `{data_dir}/workers.json`. A missing file
/// yields an empty list; a corrupt file is backed up to `.corrupt` and a
/// structured error is returned without crashing.
pub async fn load_workers(
  data_dir : String,
) -> Result[Array[@shared.WorkerDescriptor], @shared.OpforgeError] {
  let path = worker_file_path(data_dir)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Ok([])
  }
  let text = @fs.read_text(path) catch {
    error => {
      eprintln("opforge runtime: failed to read worker data \{path}: \{error}")
      return Err(
        @shared.OpforgeError::internal("failed to read worker data file"),
      )
    }
  }
  let result = match decode_worker_snapshot(text) {
    Err(error) => Err(error)
    Ok(snapshot) =>
      match validate_worker_snapshot(snapshot) {
        Err(error) => Err(error)
        Ok(_) => Ok(snapshot.workers.copy())
      }
  }
  match result {
    Ok(workers) => Ok(workers)
    Err(error) => {
      let backup = backup_corrupt_file(path)
      if !backup.is_empty() {
        eprintln(
          "opforge runtime: corrupt worker data \{path} backed up to \{backup}: \{error.message}",
        )
      }
      Err(error)
    }
  }
}

///|
/// Persist worker descriptors atomically: write `workers.json.tmp`, then
/// rename it over `workers.json`.
pub async fn save_workers(
  data_dir : String,
  workers : Array[@shared.WorkerDescriptor],
) -> Result[Unit, @shared.OpforgeError] {
  let path = worker_file_path(data_dir)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(data_dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let snapshot = @shared.WorkerSnapshot::new(workers.copy())
  match write_temp_file(tmp_path, snapshot.to_json().stringify()) {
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
/// Register a worker: validate, reject duplicate ids with a conflict, stamp
/// server timestamps and persist.
pub async fn register_worker(
  data_dir : String,
  descriptor : @shared.WorkerDescriptor,
  now_ms : Int64,
) -> Result[@shared.WorkerDescriptor, @shared.OpforgeError] {
  match @core.validate_worker_descriptor(descriptor) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let workers = match load_workers(data_dir) {
    Ok(workers) => workers
    Err(error) => return Err(error)
  }
  for worker in workers {
    if worker.id == descriptor.id {
      return Err(
        @shared.OpforgeError::conflict(
          "worker '\{descriptor.id}' already exists",
        ),
      )
    }
  }
  let registered : @shared.WorkerDescriptor = {
    ..descriptor,
    status: @shared.WorkerStatus::Active,
    registered_at: now_ms,
    last_heartbeat_at: now_ms,
  }
  workers.push(registered)
  match save_workers(data_dir, workers) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  Ok(registered)
}

///|
/// List workers with liveness derived at `now_ms`.
pub async fn list_workers(
  data_dir : String,
  now_ms : Int64,
) -> Result[Array[@shared.WorkerDescriptor], @shared.OpforgeError] {
  let workers = match load_workers(data_dir) {
    Ok(workers) => workers
    Err(error) => return Err(error)
  }
  Ok(
    workers.map(worker => {
      ..worker,
      status: @core.worker_effective_status(worker, now_ms),
    }),
  )
}

///|
/// Fetch one worker with liveness derived at `now_ms`; unknown ids report
/// not found.
pub async fn get_worker(
  data_dir : String,
  id : String,
  now_ms : Int64,
) -> Result[@shared.WorkerDescriptor, @shared.OpforgeError] {
  let workers = match load_workers(data_dir) {
    Ok(workers) => workers
    Err(error) => return Err(error)
  }
  for worker in workers {
    if worker.id == id {
      return Ok({
        ..worker,
        status: @core.worker_effective_status(worker, now_ms),
      })
    }
  }
  Err(@shared.OpforgeError::not_found("worker '\{id}' not found"))
}

///|
/// Refresh a worker heartbeat at `now_ms`, reviving it to Active.
pub async fn heartbeat_worker(
  data_dir : String,
  id : String,
  now_ms : Int64,
) -> Result[@shared.WorkerDescriptor, @shared.OpforgeError] {
  let workers = match load_workers(data_dir) {
    Ok(workers) => workers
    Err(error) => return Err(error)
  }
  let mut updated : @shared.WorkerDescriptor? = None
  for index = 0; index < workers.length(); index = index + 1 {
    if workers[index].id == id {
      let refreshed : @shared.WorkerDescriptor = {
        ..workers[index],
        status: @shared.WorkerStatus::Active,
        last_heartbeat_at: now_ms,
      }
      workers[index] = refreshed
      updated = Some(refreshed)
      break
    }
  }
  match updated {
    None => Err(@shared.OpforgeError::not_found("worker '\{id}' not found"))
    Some(worker) =>
      match save_workers(data_dir, workers) {
        Err(error) => Err(error)
        Ok(_) => Ok(worker)
      }
  }
}

///|
/// Remove a worker record; unknown ids report not found.
pub async fn remove_worker(
  data_dir : String,
  id : String,
) -> Result[Unit, @shared.OpforgeError] {
  let workers = match load_workers(data_dir) {
    Ok(workers) => workers
    Err(error) => return Err(error)
  }
  for index = 0; index < workers.length(); index = index + 1 {
    if workers[index].id == id {
      ignore(workers.remove(index))
      return save_workers(data_dir, workers)
    }
  }
  Err(@shared.OpforgeError::not_found("worker '\{id}' not found"))
}

///|
/// Admit a run to a worker: unknown ids report not found, workers whose
/// heartbeat has timed out report conflict.
pub async fn admit_worker(
  data_dir : String,
  worker_id : String,
  now_ms : Int64,
) -> Result[Unit, @shared.OpforgeError] {
  let worker = match get_worker(data_dir, worker_id, now_ms) {
    Ok(worker) => worker
    Err(error) => return Err(error)
  }
  if worker.status == @shared.WorkerStatus::Offline {
    return Err(
      @shared.OpforgeError::conflict(
        "worker '\{worker_id}' is offline (heartbeat timed out)",
      ),
    )
  }
  Ok(())
}
