///|
/// Level-synchronous parallel execution: groups (topological levels) run in
/// order; within a group steps run concurrently in batches bounded by
/// `max_parallel_steps`. Batch tasks only perform IO (directory preparation,
/// process/builtin execution, log appends); every RunRecord transition is
/// applied by the single owner between batches (single-writer invariant).
priv enum BatchOutcome {
  BatchDone(@shared.RunRecord)
  BatchStopped(@shared.RunRecord)
}

///|
priv struct BatchItem {
  planned : @shared.PlannedStep
  step : @shared.StepSpec
  params : Map[String, @shared.ParamValue]
  attempt : Int32
}

///|
/// Split plan groups into batches of at most `limit` steps. Falls back to
/// one-step batches when the plan carries no groups (defensive).
fn parallel_batches(
  plan : @shared.ExecutionPlan,
  limit : Int32,
) -> Array[Array[String]] {
  let groups : Array[Array[String]] = if plan.parallel_groups.is_empty() {
    plan.ordered_steps.map(step => [step.step_id])
  } else {
    plan.parallel_groups
  }
  let batches : Array[Array[String]] = []
  for group in groups {
    let mut current : Array[String] = []
    for id in group {
      current.push(id)
      if current.length() >= limit {
        batches.push(current)
        current = []
      }
    }
    if !current.is_empty() {
      batches.push(current)
    }
  }
  batches
}

///|
fn find_planned_step(
  plan : @shared.ExecutionPlan,
  step_id : String,
) -> @shared.PlannedStep? {
  for planned in plan.ordered_steps {
    if planned.step_id == step_id {
      return Some(planned)
    }
  }
  None
}

///|
/// Mark every batch step as Running (persisted) before any task starts.
async fn begin_batch_items(
  data_dir : String,
  run_id : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  batch : Array[String],
) -> Result[(@shared.RunRecord, Array[BatchItem]), @shared.OpforgeError] {
  let mut record = record
  let items : Array[BatchItem] = []
  for step_id in batch {
    let planned = match find_planned_step(plan, step_id) {
      Some(planned) => planned
      None =>
        return Err(
          @shared.OpforgeError::internal(
            "plan step '\{step_id}' not found in plan",
          ),
        )
    }
    let step = match find_pipeline_step(pipeline, step_id) {
      Some(step) => step
      None =>
        return Err(
          @shared.OpforgeError::internal(
            "plan step '\{step_id}' not found in pipeline",
          ),
        )
    }
    let params = match plan.step_params.get(step_id) {
      Some(params) => params
      None => Map([])
    }
    record = match begin_step_attempt(data_dir, record, step_id, @async.now()) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    let attempt = step_attempts(record, step_id)
    append_step_log(
      data_dir,
      run_id,
      step_id,
      "[attempt \{attempt}] step '\{step_id}' started\n",
    )
    items.push({ planned, step, params, attempt, })
  }
  Ok((record, items))
}

///|
/// Run batch attempts concurrently. Tasks touch only per-step files; the
/// shared record is never mutated here.
async fn[T : @core.OperatorStore] run_batch_attempts(
  store : T,
  data_dir : String,
  run_id : String,
  plan : @shared.ExecutionPlan,
  items : Array[BatchItem],
  timeout_ms : Int64?,
) -> Array[AttemptOutcome] {
  let outcomes : Array[AttemptOutcome] = []
  @async.with_task_group(group => {
    let tasks = []
    for item in items {
      let captured = item
      tasks.push(
        group.spawn(async fn() {
          run_step_attempt(
            store,
            data_dir,
            run_id,
            captured.planned,
            captured.step,
            plan,
            captured.params,
            timeout_ms,
            captured.attempt,
          )
        }),
      )
    }
    for task in tasks {
      outcomes.push(task.wait())
    }
  })
  outcomes
}

///|
/// Apply batch outcomes sequentially (owner side) and collect failures.
async fn apply_batch_outcomes(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  items : Array[BatchItem],
  outcomes : Array[AttemptOutcome],
) -> Result[
  (@shared.RunRecord, Array[(BatchItem, StepFailure)], Bool),
  @shared.OpforgeError,
] {
  let mut record = record
  let failures : Array[(BatchItem, StepFailure)] = []
  let mut cancelled = false
  for index, item in items {
    let outcome = outcomes[index]
    match
      apply_attempt_outcome(
        data_dir,
        run_id,
        record,
        item.planned,
        item.step,
        item.attempt,
        outcome,
      ) {
      Err(error) => return Err(error)
      Ok(AttemptSucceeded(updated)) => record = updated
      Ok(AttemptCancelled(updated)) => {
        record = updated
        cancelled = true
      }
      Ok(AttemptFailed(updated, failure)) => {
        record = updated
        failures.push((item, failure))
      }
    }
  }
  Ok((record, failures, cancelled))
}

///|
/// Resolve batch failures in group order: retry while budget remains,
/// otherwise stop the run with the first terminal failure.
async fn[T : @core.OperatorStore] resolve_batch_failures(
  store : T,
  data_dir : String,
  run_id : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  failures : Array[(BatchItem, StepFailure)],
  options : RunOptions,
  run_started : Int64,
) -> Result[BatchOutcome, @shared.OpforgeError] {
  let mut record = record
  for pair in failures {
    let (item, failure) = pair
    let decision = match
      handle_failed_attempt(
        data_dir,
        run_id,
        record,
        item.planned.step_id,
        failure,
        item.attempt,
        options.max_retries,
      ) {
      Ok(decision) => decision
      Err(error) => return Err(error)
    }
    match decision {
      StopRun(stopped) => return Ok(BatchStopped(stopped))
      RetryStep(updated) =>
        match
          execute_step_with_retries(
            store,
            data_dir,
            run_id,
            pipeline,
            plan,
            updated,
            item.planned,
            options,
            run_started,
          ) {
          Err(error) => return Err(error)
          Ok(StepDone(done)) => record = done
          Ok(RunStopped(stopped)) => return Ok(BatchStopped(stopped))
          Ok(StepRetry(_)) =>
            return Err(
              @shared.OpforgeError::internal("unexpected step retry state"),
            )
        }
    }
  }
  Ok(BatchDone(record))
}

///|
async fn[T : @core.OperatorStore] run_parallel_batch(
  store : T,
  data_dir : String,
  run_id : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  batch : Array[String],
  options : RunOptions,
  run_started : Int64,
) -> Result[BatchOutcome, @shared.OpforgeError] {
  if is_run_cancel_requested(data_dir, run_id) {
    let stopped = match save_cancelled_run(data_dir, record) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    return Ok(BatchStopped(stopped))
  }
  match remaining_run_timeout(options, run_started, @async.now()) {
    Some(value) if value <= 0L => {
      let stopped = match
        save_failed_run(
          data_dir,
          record,
          StepFailure::new("TIMEOUT", "run timed out"),
          None,
        ) {
        Ok(updated) => updated
        Err(error) => return Err(error)
      }
      return Ok(BatchStopped(stopped))
    }
    _ => ()
  }
  let (record, items) = match
    begin_batch_items(data_dir, run_id, pipeline, plan, record, batch) {
    Ok(pair) => pair
    Err(error) => return Err(error)
  }
  let timeout_ms = effective_step_timeout(options, run_started, @async.now())
  let outcomes = run_batch_attempts(
    store, data_dir, run_id, plan, items, timeout_ms,
  )
  let (record, failures, cancelled) = match
    apply_batch_outcomes(data_dir, run_id, record, items, outcomes) {
    Ok(triple) => triple
    Err(error) => return Err(error)
  }
  if cancelled {
    let stopped = match save_cancelled_run(data_dir, record) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    return Ok(BatchStopped(stopped))
  }
  resolve_batch_failures(
    store, data_dir, run_id, pipeline, plan, record, failures, options, run_started,
  )
}

///|
/// Execute a started run level by level with bounded concurrency.
async fn[T : @core.OperatorStore] execute_parallel_run(
  store : T,
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  options : RunOptions,
  run_started : Int64,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let mut record = record
  for batch in parallel_batches(plan, options.max_parallel_steps) {
    match
      run_parallel_batch(
        store,
        data_dir,
        record.id,
        pipeline,
        plan,
        record,
        batch,
        options,
        run_started,
      ) {
      Err(error) => return Err(error)
      Ok(BatchStopped(stopped)) => return Ok(stopped)
      Ok(BatchDone(updated)) => record = updated
    }
  }
  record = match @core.finish_run_succeeded(record, @async.now()) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let saved = match persist_record(data_dir, record) {
    Ok(saved) => saved
    Err(error) => return Err(error)
  }
  log_runtime(@shared.LogLevel::Info, "run finished", Some(saved.id), None)
  Ok(saved)
}
