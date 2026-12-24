///|
/// Whether a worker id is safe to use as a single path/record component.
fn worker_id_is_safe(value : String) -> Bool {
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
/// Validate a worker descriptor before registration.
pub fn validate_worker_descriptor(
  worker : @shared.WorkerDescriptor,
) -> Result[Unit, @shared.OpforgeError] {
  match validate_non_empty("schema_version", worker.schema_version) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  if !worker_id_is_safe(worker.id) {
    return Err(validation_error("worker id '\{worker.id}' is not safe"))
  }
  match validate_non_empty("name", worker.name) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  if worker.heartbeat_timeout_ms <= 0 {
    return Err(
      validation_error("heartbeat_timeout_ms must be a positive integer"),
    )
  }
  if worker.max_parallel_steps <= 0 {
    return Err(
      validation_error("max_parallel_steps must be a positive integer"),
    )
  }
  Ok(())
}

///|
/// Derive worker liveness at `now_ms`: beyond the heartbeat timeout the
/// worker is Offline; exactly at the threshold it is still Active.
pub fn worker_effective_status(
  worker : @shared.WorkerDescriptor,
  now_ms : Int64,
) -> @shared.WorkerStatus {
  if now_ms - worker.last_heartbeat_at > worker.heartbeat_timeout_ms.to_int64() {
    @shared.WorkerStatus::Offline
  } else {
    @shared.WorkerStatus::Active
  }
}
