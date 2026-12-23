///|
fn rs_ok(
  result : Result[@shared.RunRecord, @shared.OpforgeError],
) -> @shared.RunRecord {
  match result {
    Ok(record) => record
    Err(error) => abort("unexpected state error: \{error.message}")
  }
}

///|
fn rs_expect_conflict(
  result : Result[@shared.RunRecord, @shared.OpforgeError],
) -> @shared.OpforgeError {
  match result {
    Ok(_) => abort("expected conflict error")
    Err(error) => error
  }
}

///|
test "run state machine happy path" {
  let record = create_run_record("run-1", "pipeline-1", 100L, ["clean", "count"])
  assert_eq(record.status, @shared.RunStatus::Pending)
  assert_eq(record.steps.length(), 2)
  assert_eq(record.steps[0].step_id, "clean")
  assert_eq(record.steps[0].status, @shared.RunStatus::Pending)
  assert_eq(record.steps[0].attempts, 0)
  let record = rs_ok(start_run(record, 110L))
  assert_eq(record.status, @shared.RunStatus::Running)
  assert_eq(record.started_at, Some(110L))
  let record = rs_ok(start_step(record, "clean", 111L))
  let step = record.steps[0]
  assert_eq(step.status, @shared.RunStatus::Running)
  assert_eq(step.started_at, Some(111L))
  assert_eq(step.attempts, 1)
  let record = rs_ok(
    complete_step_succeeded(record, "clean", 120L, [
      @shared.DataRef::new("clean_text"),
    ]),
  )
  assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
  assert_eq(record.steps[0].finished_at, Some(120L))
  assert_eq(record.steps[0].output_refs.length(), 1)
  // Finishing run while a step is pending fails.
  assert_eq(
    rs_expect_conflict(finish_run_succeeded(record, 121L)).code,
    @shared.ErrorCode::Conflict,
  )
  let record = rs_ok(start_step(record, "count", 121L))
  let record = rs_ok(complete_step_succeeded(record, "count", 130L, []))
  let record = rs_ok(finish_run_succeeded(record, 131L))
  assert_eq(record.status, @shared.RunStatus::Succeeded)
  assert_eq(record.finished_at, Some(131L))
  assert_eq(record.error, None)
  // Terminal run cannot transition again.
  assert_eq(
    rs_expect_conflict(
      finish_run_failed(
        record,
        132L,
        @shared.ErrorSummary::new("EXECUTION_FAILED", "late"),
      ),
    ).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    rs_expect_conflict(
      finish_run_cancelled(
        record,
        132L,
        @shared.ErrorSummary::new("CANCELLED", "late"),
      ),
    ).code,
    @shared.ErrorCode::Conflict,
  )
}

///|
test "step transitions guard invalid states" {
  let record = create_run_record("run-2", "pipeline-2", 100L, ["step"])
  // Cannot start step before run starts.
  assert_eq(
    rs_expect_conflict(start_step(record, "step", 101L)).code,
    @shared.ErrorCode::Conflict,
  )
  let record = rs_ok(start_run(record, 101L))
  // Cannot complete a pending step.
  assert_eq(
    rs_expect_conflict(complete_step_succeeded(record, "step", 102L, [])).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    rs_expect_conflict(
      complete_step_failed(
        record,
        "step",
        102L,
        @shared.ErrorSummary::new("EXECUTION_FAILED", "x"),
      ),
    ).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    rs_expect_conflict(prepare_step_retry(record, "step")).code,
    @shared.ErrorCode::Conflict,
  )
  let record = rs_ok(start_step(record, "step", 102L))
  // Cannot start an already running step.
  assert_eq(
    rs_expect_conflict(start_step(record, "step", 103L)).code,
    @shared.ErrorCode::Conflict,
  )
  let record = rs_ok(
    complete_step_failed(
      record,
      "step",
      104L,
      @shared.ErrorSummary::new("EXECUTION_FAILED", "boom"),
    ),
  )
  assert_eq(record.steps[0].status, @shared.RunStatus::Failed)
  assert_eq(record.steps[0].attempts, 1)
  assert_eq(
    record.steps[0].error,
    Some(@shared.ErrorSummary::new("EXECUTION_FAILED", "boom")),
  )
  // Retry transition resets status but preserves attempts.
  let record = rs_ok(prepare_step_retry(record, "step"))
  assert_eq(record.steps[0].status, @shared.RunStatus::Pending)
  assert_eq(record.steps[0].attempts, 1)
  assert_eq(record.steps[0].started_at, None)
  assert_eq(record.steps[0].error, None)
  let record = rs_ok(start_step(record, "step", 105L))
  assert_eq(record.steps[0].attempts, 2)
  // Running step can be cancelled.
  let cancelled_error = @shared.ErrorSummary::new("CANCELLED", "run cancelled")
  let record = rs_ok(
    complete_step_cancelled(record, "step", 106L, cancelled_error),
  )
  assert_eq(record.steps[0].status, @shared.RunStatus::Cancelled)
  let record = rs_ok(finish_run_cancelled(record, 107L, cancelled_error))
  assert_eq(record.status, @shared.RunStatus::Cancelled)
  assert_eq(record.finished_at, Some(107L))
  assert_eq(record.error, Some(cancelled_error))
  // Unknown step returns NotFound.
  match start_step(record, "missing", 108L) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::Conflict) // run terminal first
    Ok(_) => abort("expected error")
  }
  let fresh = create_run_record("run-3", "pipeline-3", 100L, ["s"])
  let fresh = rs_ok(start_run(fresh, 101L))
  match start_step(fresh, "missing", 102L) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
    Ok(_) => abort("expected not found")
  }
}

///|
test "run failed and pending cancellation" {
  let record = create_run_record("run-4", "pipeline-4", 100L, ["s"])
  // Pending run can be cancelled directly.
  let record = rs_ok(
    finish_run_cancelled(
      record,
      105L,
      @shared.ErrorSummary::new("CANCELLED", "cancelled before start"),
    ),
  )
  assert_eq(record.status, @shared.RunStatus::Cancelled)
  let record = create_run_record("run-5", "pipeline-5", 100L, ["s"])
  let record = rs_ok(start_run(record, 101L))
  let record = rs_ok(start_step(record, "s", 102L))
  let failure = {
    ..@shared.ErrorSummary::new("TIMEOUT", "step timed out"),
    step_id: Some("s"),
  }
  let record = rs_ok(complete_step_failed(record, "s", 103L, failure))
  let record = rs_ok(finish_run_failed(record, 104L, failure))
  assert_eq(record.status, @shared.RunStatus::Failed)
  assert_eq(record.error, Some(failure))
  assert_eq(record.finished_at, Some(104L))
}

///|
test "state machine rejects invalid run start and unknown steps" {
  // start_run on an already-running record conflicts.
  let running = rs_ok(
    start_run(create_run_record("run-x", "p", 100L, ["s"]), 101L),
  )
  assert_eq(
    rs_expect_conflict(start_run(running, 102L)).code,
    @shared.ErrorCode::Conflict,
  )
  // finish_run_succeeded requires the run to be running.
  let pending = create_run_record("run-z", "p", 100L, ["s"])
  assert_eq(
    rs_expect_conflict(finish_run_succeeded(pending, 102L)).code,
    @shared.ErrorCode::Conflict,
  )
  // Unknown step ids return NotFound across step transitions.
  let fresh = rs_ok(
    start_run(create_run_record("run-y", "p", 100L, ["s"]), 101L),
  )
  let err = @shared.ErrorSummary::new("EXECUTION_FAILED", "x")
  match complete_step_succeeded(fresh, "missing", 102L, []) {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::NotFound)
    Ok(_) => abort("expected not found")
  }
  match complete_step_failed(fresh, "missing", 102L, err) {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::NotFound)
    Ok(_) => abort("expected not found")
  }
  match complete_step_cancelled(fresh, "missing", 102L, err) {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::NotFound)
    Ok(_) => abort("expected not found")
  }
  match prepare_step_retry(fresh, "missing") {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::NotFound)
    Ok(_) => abort("expected not found")
  }
}

///|
test "cancelling an already-terminal step conflicts" {
  let record = create_run_record("run-c", "p", 100L, ["s"])
  let record = rs_ok(start_run(record, 101L))
  let record = rs_ok(start_step(record, "s", 102L))
  let record = rs_ok(complete_step_succeeded(record, "s", 103L, []))
  let err = @shared.ErrorSummary::new("CANCELLED", "x")
  assert_eq(
    rs_expect_conflict(complete_step_cancelled(record, "s", 104L, err)).code,
    @shared.ErrorCode::Conflict,
  )
}
