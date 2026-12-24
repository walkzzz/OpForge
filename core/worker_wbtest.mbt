///|
fn wk_expect_validation(result : Result[Unit, @shared.OpforgeError]) -> Unit {
  match result {
    Err(error) =>
      if error.code != @shared.ErrorCode::ValidationError {
        abort("expected validation error: \{error.message}")
      }
    Ok(_) => abort("expected validation error")
  }
}

///|
test "validate_worker_descriptor accepts defaults" {
  let worker = @shared.WorkerDescriptor::new("local-1", "Local worker")
  assert_true(validate_worker_descriptor(worker) is Ok(_))
}

///|
test "validate_worker_descriptor rejects empty and unsafe fields" {
  let base = @shared.WorkerDescriptor::new("local-1", "Local worker")
  wk_expect_validation(
    validate_worker_descriptor({ ..base, schema_version: "", }),
  )
  wk_expect_validation(validate_worker_descriptor({ ..base, id: "", }))
  wk_expect_validation(validate_worker_descriptor({ ..base, id: "..", }))
  wk_expect_validation(validate_worker_descriptor({ ..base, id: "bad id", }))
  wk_expect_validation(validate_worker_descriptor({ ..base, id: "../escape", }))
  wk_expect_validation(validate_worker_descriptor({ ..base, name: "", }))
  wk_expect_validation(validate_worker_descriptor({ ..base, name: "   ", }))
}

///|
test "validate_worker_descriptor rejects non-positive numeric fields" {
  let base = @shared.WorkerDescriptor::new("local-1", "Local worker")
  wk_expect_validation(
    validate_worker_descriptor({ ..base, heartbeat_timeout_ms: 0, }),
  )
  wk_expect_validation(
    validate_worker_descriptor({ ..base, heartbeat_timeout_ms: -5, }),
  )
  wk_expect_validation(
    validate_worker_descriptor({ ..base, max_parallel_steps: 0, }),
  )
  wk_expect_validation(
    validate_worker_descriptor({ ..base, max_parallel_steps: -1, }),
  )
}

///|
test "worker_effective_status derives health at the timeout boundary" {
  let worker : @shared.WorkerDescriptor = {
    ..@shared.WorkerDescriptor::new("local-1", "Local worker"),
    heartbeat_timeout_ms: 1000,
    last_heartbeat_at: 5000L,
  }
  // Below and exactly at the threshold stay Active.
  assert_eq(
    worker_effective_status(worker, 5999L),
    @shared.WorkerStatus::Active,
  )
  assert_eq(
    worker_effective_status(worker, 6000L),
    @shared.WorkerStatus::Active,
  )
  // Beyond the threshold is Offline regardless of the stored status.
  assert_eq(
    worker_effective_status(worker, 6001L),
    @shared.WorkerStatus::Offline,
  )
  let stored_active = { ..worker, status: @shared.WorkerStatus::Active, }
  assert_eq(
    worker_effective_status(stored_active, 9000L),
    @shared.WorkerStatus::Offline,
  )
}
