///|
const REMOTE_TASK_DATA_FILE_NAME : String = "remote-tasks.json"

///|
/// Compose the remote task snapshot file path for a data directory.
pub fn remote_task_file_path(data_dir : String) -> String {
  join_path(data_dir, REMOTE_TASK_DATA_FILE_NAME)
}

///|
fn decode_remote_task_snapshot(
  text : String,
) -> Result[@shared.RemoteTaskSnapshot, @shared.OpforgeError] {
  let json = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return Err(
        @shared.OpforgeError::internal(
          "remote task data file is not a valid snapshot",
        ),
      )
    Ok(json) => json
  }
  let parsed : @shared.RemoteTaskSnapshot? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(snapshot) => Ok(snapshot)
    None =>
      Err(
        @shared.OpforgeError::internal(
          "remote task data file is not a valid snapshot",
        ),
      )
  }
}

///|
fn validate_remote_task_fields(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  if task.schema_version != @shared.SCHEMA_VERSION {
    return Err(
      @shared.OpforgeError::validation(
        "remote task \{task.id} has unsupported schema_version '\{task.schema_version}'",
      ),
    )
  }
  if !is_safe_component(task.id) {
    return Err(
      @shared.OpforgeError::validation(
        "remote task id must be a safe identifier",
      ),
    )
  }
  if !is_safe_component(task.worker_id) {
    return Err(
      @shared.OpforgeError::validation(
        "remote task worker_id must be a safe identifier",
      ),
    )
  }
  if task.kind.trim().is_empty() {
    return Err(
      @shared.OpforgeError::validation("remote task kind must not be empty"),
    )
  }
  if task.attempts < 0 {
    return Err(
      @shared.OpforgeError::validation(
        "remote task attempts must not be negative",
      ),
    )
  }
  if task.created_at < 0L || task.updated_at < 0L {
    return Err(
      @shared.OpforgeError::validation(
        "remote task timestamps must not be negative",
      ),
    )
  }
  Ok(())
}

///|
fn validate_remote_task_lease_config(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  match task.lease_ms {
    Some(value) =>
      if value < @shared.REMOTE_TASK_LEASE_MS_MIN ||
        value > @shared.REMOTE_TASK_LEASE_MS_MAX {
        return Err(
          @shared.OpforgeError::validation(
            "remote task lease_ms must be between \{@shared.REMOTE_TASK_LEASE_MS_MIN} and \{@shared.REMOTE_TASK_LEASE_MS_MAX}",
          ),
        )
      }
    None => ()
  }
  match task.max_attempts {
    Some(value) =>
      if value < @shared.REMOTE_TASK_MAX_ATTEMPTS_MIN ||
        value > @shared.REMOTE_TASK_MAX_ATTEMPTS_MAX {
        return Err(
          @shared.OpforgeError::validation(
            "remote task max_attempts must be between \{@shared.REMOTE_TASK_MAX_ATTEMPTS_MIN} and \{@shared.REMOTE_TASK_MAX_ATTEMPTS_MAX}",
          ),
        )
      }
    None => ()
  }
  match task.lease_expires_at {
    Some(value) =>
      if value <= 0L {
        return Err(
          @shared.OpforgeError::validation(
            "remote task lease_expires_at must be positive",
          ),
        )
      }
    None => ()
  }
  Ok(())
}

///|
fn validate_remote_task_open_common(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  if task.result is Some(_) ||
    task.error is Some(_) ||
    task.cancel_reason is Some(_) {
    return Err(
      @shared.OpforgeError::validation(
        "open remote task must not carry result, error or cancel_reason",
      ),
    )
  }
  Ok(())
}

///|
fn validate_remote_task_pending_outcome(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  match validate_remote_task_open_common(task) {
    Err(error) => Err(error)
    Ok(_) =>
      if task.lease_expires_at is Some(_) {
        Err(
          @shared.OpforgeError::validation(
            "pending remote task must not carry lease_expires_at",
          ),
        )
      } else {
        Ok(())
      }
  }
}

///|
fn validate_remote_task_succeeded_outcome(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  if task.result is None ||
    task.error is Some(_) ||
    task.lease_expires_at is Some(_) ||
    task.cancel_reason is Some(_) {
    return Err(
      @shared.OpforgeError::validation(
        "succeeded remote task must carry result only",
      ),
    )
  }
  Ok(())
}

///|
fn validate_remote_task_failed_outcome(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  match task.error {
    Some(message) =>
      if message.trim().is_empty() {
        return Err(
          @shared.OpforgeError::validation(
            "failed remote task error must not be empty",
          ),
        )
      }
    None =>
      return Err(
        @shared.OpforgeError::validation(
          "failed remote task must carry an error",
        ),
      )
  }
  if task.result is Some(_) ||
    task.lease_expires_at is Some(_) ||
    task.cancel_reason is Some(_) {
    return Err(
      @shared.OpforgeError::validation(
        "failed remote task must not carry result, lease_expires_at or cancel_reason",
      ),
    )
  }
  Ok(())
}

///|
fn validate_remote_task_cancelled_outcome(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  if task.result is Some(_) ||
    task.error is Some(_) ||
    task.lease_expires_at is Some(_) {
    return Err(
      @shared.OpforgeError::validation(
        "cancelled remote task must not carry result, error or lease_expires_at",
      ),
    )
  }
  match task.cancel_reason {
    Some(reason) =>
      if reason.trim().is_empty() {
        return Err(
          @shared.OpforgeError::validation(
            "cancelled remote task cancel_reason must not be empty",
          ),
        )
      }
    None => ()
  }
  Ok(())
}

///|
fn validate_remote_task_outcome(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  match task.status {
    @shared.RemoteTaskStatus::Pending =>
      validate_remote_task_pending_outcome(task)
    @shared.RemoteTaskStatus::Running => validate_remote_task_open_common(task)
    @shared.RemoteTaskStatus::Succeeded =>
      validate_remote_task_succeeded_outcome(task)
    @shared.RemoteTaskStatus::Failed =>
      validate_remote_task_failed_outcome(task)
    @shared.RemoteTaskStatus::Cancelled =>
      validate_remote_task_cancelled_outcome(task)
  }
}

///|
fn validate_remote_task_entry(
  task : @shared.RemoteTask,
) -> Result[Unit, @shared.OpforgeError] {
  match validate_remote_task_fields(task) {
    Err(error) => Err(error)
    Ok(_) =>
      match validate_remote_task_lease_config(task) {
        Err(error) => Err(error)
        Ok(_) => validate_remote_task_outcome(task)
      }
  }
}

///|
fn validate_remote_task_snapshot(
  snapshot : @shared.RemoteTaskSnapshot,
) -> Result[Unit, @shared.OpforgeError] {
  if snapshot.schema_version.trim().is_empty() {
    return Err(
      @shared.OpforgeError::validation("schema_version must not be empty"),
    )
  }
  if snapshot.schema_version != @shared.SCHEMA_VERSION {
    return Err(
      @shared.OpforgeError::internal(
        "remote task data file has unsupported schema_version '\{snapshot.schema_version}' (expected '\{@shared.SCHEMA_VERSION}')",
      ),
    )
  }
  let seen : Array[String] = []
  for task in snapshot.tasks {
    match validate_remote_task_entry(task) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    if seen.contains(task.id) {
      return Err(
        @shared.OpforgeError::validation(
          "duplicate remote task entry \{task.id}",
        ),
      )
    }
    seen.push(task.id)
  }
  Ok(())
}

///|
/// Load remote tasks from `{data_dir}/remote-tasks.json`. A missing file
/// yields an empty list; a corrupt file is backed up to `.corrupt` and a
/// structured error is returned without crashing.
pub async fn load_remote_tasks(
  data_dir : String,
) -> Result[Array[@shared.RemoteTask], @shared.OpforgeError] {
  let path = remote_task_file_path(data_dir)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Ok([])
  }
  let text = @fs.read_text(path) catch {
    error => {
      eprintln(
        "opforge runtime: failed to read remote task data \{path}: \{error}",
      )
      return Err(
        @shared.OpforgeError::internal("failed to read remote task data file"),
      )
    }
  }
  let result = match decode_remote_task_snapshot(text) {
    Err(error) => Err(error)
    Ok(snapshot) =>
      match validate_remote_task_snapshot(snapshot) {
        Err(error) => Err(error)
        Ok(_) => Ok(snapshot.tasks.copy())
      }
  }
  match result {
    Ok(tasks) => Ok(tasks)
    Err(error) => {
      let backup = backup_corrupt_file(path)
      if !backup.is_empty() {
        eprintln(
          "opforge runtime: corrupt remote task data \{path} backed up to \{backup}: \{error.message}",
        )
      }
      Err(error)
    }
  }
}

///|
/// Persist remote tasks atomically: write `remote-tasks.json.tmp`, then
/// rename it over `remote-tasks.json`. Serialized across processes by the
/// data-directory lock.
pub async fn save_remote_tasks(
  data_dir : String,
  tasks : Array[@shared.RemoteTask],
) -> Result[Unit, @shared.OpforgeError] {
  with_data_lock(data_dir, () => save_remote_tasks_unlocked(data_dir, tasks))
}

///|
/// Unlocked persistence body; callers must already hold the data-directory
/// lock (the RMW operations below do).
async fn save_remote_tasks_unlocked(
  data_dir : String,
  tasks : Array[@shared.RemoteTask],
) -> Result[Unit, @shared.OpforgeError] {
  let path = remote_task_file_path(data_dir)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(data_dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let snapshot = @shared.RemoteTaskSnapshot::new(tasks.copy())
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
fn remote_task_status_label(status : @shared.RemoteTaskStatus) -> String {
  match status {
    @shared.RemoteTaskStatus::Pending => "Pending"
    @shared.RemoteTaskStatus::Running => "Running"
    @shared.RemoteTaskStatus::Succeeded => "Succeeded"
    @shared.RemoteTaskStatus::Failed => "Failed"
    @shared.RemoteTaskStatus::Cancelled => "Cancelled"
  }
}

///|
fn compare_remote_task_id(a : String, b : String) -> Int32 {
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

///|
fn compare_remote_tasks(
  a : @shared.RemoteTask,
  b : @shared.RemoteTask,
) -> Int32 {
  if a.created_at < b.created_at {
    -1
  } else if a.created_at > b.created_at {
    1
  } else {
    compare_remote_task_id(a.id, b.id)
  }
}

///|
fn generate_remote_task_id(
  tasks : Array[@shared.RemoteTask],
  now_ms : Int64,
) -> String {
  let base = "task-\{now_ms}"
  let mut candidate = base
  let mut suffix = 0
  for ;; {
    let mut exists = false
    for task in tasks {
      if task.id == candidate {
        exists = true
        break
      }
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
fn find_remote_task_index(
  tasks : Array[@shared.RemoteTask],
  id : String,
) -> Int32? {
  for i, task in tasks {
    if task.id == id {
      return Some(i)
    }
  }
  None
}

///|
fn resolve_remote_task_lease_ms(
  value : Int32?,
) -> Result[Int32, @shared.OpforgeError] {
  match value {
    Some(ms) =>
      if ms < @shared.REMOTE_TASK_LEASE_MS_MIN ||
        ms > @shared.REMOTE_TASK_LEASE_MS_MAX {
        Err(
          @shared.OpforgeError::validation(
            "lease_ms must be between \{@shared.REMOTE_TASK_LEASE_MS_MIN} and \{@shared.REMOTE_TASK_LEASE_MS_MAX}",
          ),
        )
      } else {
        Ok(ms)
      }
    None => Ok(@shared.DEFAULT_REMOTE_TASK_LEASE_MS)
  }
}

///|
fn resolve_remote_task_max_attempts(
  value : Int32?,
) -> Result[Int32, @shared.OpforgeError] {
  match value {
    Some(attempts) =>
      if attempts < @shared.REMOTE_TASK_MAX_ATTEMPTS_MIN ||
        attempts > @shared.REMOTE_TASK_MAX_ATTEMPTS_MAX {
        Err(
          @shared.OpforgeError::validation(
            "max_attempts must be between \{@shared.REMOTE_TASK_MAX_ATTEMPTS_MIN} and \{@shared.REMOTE_TASK_MAX_ATTEMPTS_MAX}",
          ),
        )
      } else {
        Ok(attempts)
      }
    None => Ok(@shared.DEFAULT_REMOTE_TASK_MAX_ATTEMPTS)
  }
}

///|
fn effective_remote_task_lease_ms(task : @shared.RemoteTask) -> Int32 {
  match task.lease_ms {
    Some(ms) => ms
    None => @shared.DEFAULT_REMOTE_TASK_LEASE_MS
  }
}

///|
fn effective_remote_task_max_attempts(task : @shared.RemoteTask) -> Int32 {
  match task.max_attempts {
    Some(attempts) => attempts
    None => 1
  }
}

///|
fn remote_task_lease_expired(task : @shared.RemoteTask, now_ms : Int64) -> Bool {
  match task.lease_expires_at {
    Some(expires_at) => now_ms > expires_at
    None => false
  }
}

///|
fn ensure_remote_task_lease_current(
  task : @shared.RemoteTask,
  now_ms : Int64,
) -> Result[Unit, @shared.OpforgeError] {
  if remote_task_lease_expired(task, now_ms) {
    return Err(
      @shared.OpforgeError::conflict("remote task \{task.id} lease expired"),
    )
  }
  Ok(())
}

///|
fn expired_remote_task_update(
  task : @shared.RemoteTask,
  now_ms : Int64,
) -> @shared.RemoteTask? {
  match task.status {
    @shared.RemoteTaskStatus::Running =>
      if remote_task_lease_expired(task, now_ms) {
        if task.attempts < effective_remote_task_max_attempts(task) {
          Some({
            ..task,
            status: @shared.RemoteTaskStatus::Pending,
            updated_at: now_ms,
            lease_expires_at: None,
            result: None,
            error: None,
            cancel_reason: None,
          })
        } else {
          Some({
            ..task,
            status: @shared.RemoteTaskStatus::Failed,
            updated_at: now_ms,
            lease_expires_at: None,
            result: None,
            error: Some(
              "remote task lease expired after \{task.attempts} attempt(s)",
            ),
            cancel_reason: None,
          })
        }
      } else {
        None
      }
    _ => None
  }
}

///|
fn sweep_expired_remote_tasks(
  tasks : Array[@shared.RemoteTask],
  now_ms : Int64,
) -> @shared.RemoteTaskReclaimResult {
  let reclaimed : Array[@shared.RemoteTask] = []
  for i = 0; i < tasks.length(); i = i + 1 {
    match expired_remote_task_update(tasks[i], now_ms) {
      Some(updated) => {
        tasks[i] = updated
        reclaimed.push(updated)
      }
      None => ()
    }
  }
  @shared.RemoteTaskReclaimResult::new(reclaimed)
}

///|
/// Create a remote task. Runs under the data-directory lock: validates the
/// request, admits the target worker through the existing worker admission
/// path, rejects duplicate ids, and persists a `Pending` task.
pub async fn create_remote_task(
  data_dir : String,
  request : @shared.RemoteTaskRequest,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    create_remote_task_unlocked(data_dir, request, now_ms)
  })
}

///|
async fn create_remote_task_unlocked(
  data_dir : String,
  request : @shared.RemoteTaskRequest,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  if !is_safe_component(request.worker_id) {
    return Err(
      @shared.OpforgeError::validation("worker_id must be a safe identifier"),
    )
  }
  let kind = request.kind.trim().to_owned()
  if kind.is_empty() {
    return Err(@shared.OpforgeError::validation("kind must not be empty"))
  }
  match request.id {
    Some(id) =>
      if !is_safe_component(id) {
        return Err(
          @shared.OpforgeError::validation("id must be a safe identifier"),
        )
      }
    None => ()
  }
  let lease_ms = match resolve_remote_task_lease_ms(request.lease_ms) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let max_attempts = match
    resolve_remote_task_max_attempts(request.max_attempts) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  match admit_worker(data_dir, request.worker_id, now_ms) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  let id = match request.id {
    Some(id) => id
    None => generate_remote_task_id(tasks, now_ms)
  }
  if find_remote_task_index(tasks, id) is Some(_) {
    return Err(
      @shared.OpforgeError::conflict("remote task \{id} already exists"),
    )
  }
  let payload = match request.payload {
    Some(payload) => payload
    None => ""
  }
  let base_task = @shared.RemoteTask::new(
    id,
    request.worker_id,
    kind,
    payload,
    now_ms,
  )
  let task : @shared.RemoteTask = {
    ..base_task,
    lease_ms: Some(lease_ms),
    max_attempts: Some(max_attempts),
  }
  tasks.push(task)
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(task)
  }
}

///|
/// List remote tasks in deterministic queue order (`created_at` ascending,
/// then `id` ascending).
pub async fn list_remote_tasks(
  data_dir : String,
) -> Result[Array[@shared.RemoteTask], @shared.OpforgeError] {
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  tasks.sort_by((a, b) => compare_remote_tasks(a, b))
  Ok(tasks)
}

///|
/// Fetch a single remote task by id.
pub async fn get_remote_task(
  data_dir : String,
  id : String,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  match find_remote_task_index(tasks, id) {
    Some(index) => Ok(tasks[index])
    None => Err(@shared.OpforgeError::not_found("remote task \{id} not found"))
  }
}

///|
/// Claim the oldest pending task assigned to the worker. Runs under the
/// data-directory lock; unknown/offline workers are rejected by admission.
pub async fn claim_remote_task(
  data_dir : String,
  worker_id : String,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    claim_remote_task_unlocked(data_dir, worker_id, now_ms)
  })
}

///|
async fn claim_remote_task_unlocked(
  data_dir : String,
  worker_id : String,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  match admit_worker(data_dir, worker_id, now_ms) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  tasks.sort_by((a, b) => compare_remote_tasks(a, b))
  let sweep = sweep_expired_remote_tasks(tasks, now_ms)
  let mut claimed_index : Int32? = None
  for i, task in tasks {
    if task.status == @shared.RemoteTaskStatus::Pending &&
      task.worker_id == worker_id {
      claimed_index = Some(i)
      break
    }
  }
  let index = match claimed_index {
    Some(index) => index
    None => {
      if sweep.reclaimed.length() > 0 {
        match save_remote_tasks_unlocked(data_dir, tasks) {
          Err(error) => return Err(error)
          Ok(_) => ()
        }
      }
      return Err(
        @shared.OpforgeError::not_found(
          "no pending remote task for worker \{worker_id}",
        ),
      )
    }
  }
  let current = tasks[index]
  let lease_ms = effective_remote_task_lease_ms(current)
  let claimed : @shared.RemoteTask = {
    ..current,
    status: Running,
    attempts: current.attempts + 1,
    updated_at: now_ms,
    lease_expires_at: Some(now_ms + lease_ms.to_int64()),
    result: None,
    error: None,
    cancel_reason: None,
  }
  tasks[index] = claimed
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(claimed)
  }
}

///|
/// Sweep expired running tasks: requeue when attempts remain, otherwise mark
/// the task failed. Runs under the data-directory lock and persists only when
/// at least one task changed.
pub async fn reclaim_expired_remote_tasks(
  data_dir : String,
  now_ms : Int64,
) -> Result[@shared.RemoteTaskReclaimResult, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    reclaim_expired_remote_tasks_unlocked(data_dir, now_ms)
  })
}

///|
async fn reclaim_expired_remote_tasks_unlocked(
  data_dir : String,
  now_ms : Int64,
) -> Result[@shared.RemoteTaskReclaimResult, @shared.OpforgeError] {
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  tasks.sort_by((a, b) => compare_remote_tasks(a, b))
  let result = sweep_expired_remote_tasks(tasks, now_ms)
  if result.reclaimed.length() > 0 {
    match save_remote_tasks_unlocked(data_dir, tasks) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
  }
  Ok(result)
}

///|
/// Extend the lease of a running task owned by the reporting worker.
pub async fn renew_remote_task(
  data_dir : String,
  id : String,
  renewal : @shared.RemoteTaskRenewal,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    renew_remote_task_unlocked(data_dir, id, renewal, now_ms)
  })
}

///|
async fn renew_remote_task_unlocked(
  data_dir : String,
  id : String,
  renewal : @shared.RemoteTaskRenewal,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  if !is_safe_component(renewal.worker_id) {
    return Err(
      @shared.OpforgeError::validation(
        "renewal.worker_id must be a safe identifier",
      ),
    )
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  let index = match find_remote_task_index(tasks, id) {
    Some(index) => index
    None =>
      return Err(@shared.OpforgeError::not_found("remote task \{id} not found"))
  }
  let current = tasks[index]
  if current.status != @shared.RemoteTaskStatus::Running {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is not running (status: \{remote_task_status_label(current.status)})",
      ),
    )
  }
  if current.worker_id != renewal.worker_id {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is assigned to worker \{current.worker_id}",
      ),
    )
  }
  match ensure_remote_task_lease_current(current, now_ms) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let lease_ms = effective_remote_task_lease_ms(current)
  let renewed : @shared.RemoteTask = {
    ..current,
    updated_at: now_ms,
    lease_expires_at: Some(now_ms + lease_ms.to_int64()),
  }
  tasks[index] = renewed
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(renewed)
  }
}

///|
/// Cancel a pending or running task. Terminal tasks cannot be cancelled.
pub async fn cancel_remote_task(
  data_dir : String,
  id : String,
  request : @shared.RemoteTaskCancelRequest,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    cancel_remote_task_unlocked(data_dir, id, request, now_ms)
  })
}

///|
async fn cancel_remote_task_unlocked(
  data_dir : String,
  id : String,
  request : @shared.RemoteTaskCancelRequest,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  let mut normalized_reason : String? = None
  match request.reason {
    Some(raw) => {
      let trimmed = raw.trim()
      if trimmed.is_empty() {
        return Err(
          @shared.OpforgeError::validation("cancel reason must not be empty"),
        )
      }
      normalized_reason = Some(trimmed.to_owned())
    }
    None => ()
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  let index = match find_remote_task_index(tasks, id) {
    Some(index) => index
    None =>
      return Err(@shared.OpforgeError::not_found("remote task \{id} not found"))
  }
  let current = tasks[index]
  if current.status.is_terminal() {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is already terminal (status: \{remote_task_status_label(current.status)})",
      ),
    )
  }
  let cancelled : @shared.RemoteTask = {
    ..current,
    status: @shared.RemoteTaskStatus::Cancelled,
    updated_at: now_ms,
    lease_expires_at: None,
    result: None,
    error: None,
    cancel_reason: normalized_reason,
  }
  tasks[index] = cancelled
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(cancelled)
  }
}

///|
/// Mark a running task as succeeded. The reporting worker must match the
/// assigned worker; any other state or worker yields a conflict.
pub async fn complete_remote_task(
  data_dir : String,
  id : String,
  completion : @shared.RemoteTaskCompletion,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    complete_remote_task_unlocked(data_dir, id, completion, now_ms)
  })
}

///|
async fn complete_remote_task_unlocked(
  data_dir : String,
  id : String,
  completion : @shared.RemoteTaskCompletion,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  if !is_safe_component(completion.worker_id) {
    return Err(
      @shared.OpforgeError::validation(
        "completion.worker_id must be a safe identifier",
      ),
    )
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  let index = match find_remote_task_index(tasks, id) {
    Some(index) => index
    None =>
      return Err(@shared.OpforgeError::not_found("remote task \{id} not found"))
  }
  let current = tasks[index]
  if current.status != @shared.RemoteTaskStatus::Running {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is not running (status: \{remote_task_status_label(current.status)})",
      ),
    )
  }
  if current.worker_id != completion.worker_id {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is assigned to worker \{current.worker_id}",
      ),
    )
  }
  match ensure_remote_task_lease_current(current, now_ms) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let completed : @shared.RemoteTask = {
    ..current,
    status: @shared.RemoteTaskStatus::Succeeded,
    updated_at: now_ms,
    lease_expires_at: None,
    result: Some(completion.result),
    error: None,
    cancel_reason: None,
  }
  tasks[index] = completed
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(completed)
  }
}

///|
/// Mark a running task as failed with a non-empty error message. The
/// reporting worker must match the assigned worker.
pub async fn fail_remote_task(
  data_dir : String,
  id : String,
  failure : @shared.RemoteTaskFailure,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    fail_remote_task_unlocked(data_dir, id, failure, now_ms)
  })
}

///|
async fn fail_remote_task_unlocked(
  data_dir : String,
  id : String,
  failure : @shared.RemoteTaskFailure,
  now_ms : Int64,
) -> Result[@shared.RemoteTask, @shared.OpforgeError] {
  if !is_safe_component(failure.worker_id) {
    return Err(
      @shared.OpforgeError::validation(
        "failure.worker_id must be a safe identifier",
      ),
    )
  }
  if failure.error.trim().is_empty() {
    return Err(
      @shared.OpforgeError::validation("failure.error must not be empty"),
    )
  }
  let tasks = match load_remote_tasks(data_dir) {
    Ok(tasks) => tasks
    Err(error) => return Err(error)
  }
  let index = match find_remote_task_index(tasks, id) {
    Some(index) => index
    None =>
      return Err(@shared.OpforgeError::not_found("remote task \{id} not found"))
  }
  let current = tasks[index]
  if current.status != @shared.RemoteTaskStatus::Running {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is not running (status: \{remote_task_status_label(current.status)})",
      ),
    )
  }
  if current.worker_id != failure.worker_id {
    return Err(
      @shared.OpforgeError::conflict(
        "remote task \{id} is assigned to worker \{current.worker_id}",
      ),
    )
  }
  match ensure_remote_task_lease_current(current, now_ms) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let failed : @shared.RemoteTask = {
    ..current,
    status: @shared.RemoteTaskStatus::Failed,
    updated_at: now_ms,
    lease_expires_at: None,
    result: None,
    error: Some(failure.error),
    cancel_reason: None,
  }
  tasks[index] = failed
  match save_remote_tasks_unlocked(data_dir, tasks) {
    Err(error) => Err(error)
    Ok(_) => Ok(failed)
  }
}
