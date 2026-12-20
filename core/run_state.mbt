///|
/// Create a pending run record with one pending step per planned step id.
pub fn create_run_record(
  run_id : String,
  pipeline_id : String,
  created_at : Int64,
  step_ids : Array[String],
) -> @shared.RunRecord {
  let steps : Array[@shared.StepRun] = []
  for step_id in step_ids {
    steps.push(@shared.StepRun::new(step_id))
  }
  { ..@shared.RunRecord::new(run_id, pipeline_id, created_at), steps, }
}

///|
fn transition_error(message : String) -> @shared.OpforgeError {
  @shared.OpforgeError::conflict(message)
}

///|
fn find_step_index(record : @shared.RunRecord, step_id : String) -> Int32? {
  for index = 0; index < record.steps.length(); index = index + 1 {
    if record.steps[index].step_id == step_id {
      return Some(index)
    }
  }
  None
}

///|
fn replace_step(
  record : @shared.RunRecord,
  index : Int32,
  step : @shared.StepRun,
) -> @shared.RunRecord {
  let steps = record.steps.copy()
  steps[index] = step
  { ..record, steps, }
}

///|
/// Transition a pending run to running.
pub fn start_run(
  record : @shared.RunRecord,
  started_at : Int64,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if record.status != @shared.RunStatus::Pending {
    return Err(
      transition_error(
        "run '\{record.id}' cannot transition to running from its current state",
      ),
    )
  }
  Ok({
    ..record,
    status: @shared.RunStatus::Running,
    started_at: Some(started_at),
  })
}

///|
/// Transition a pending step to running and increment its attempt count.
pub fn start_step(
  record : @shared.RunRecord,
  step_id : String,
  started_at : Int64,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if record.status != @shared.RunStatus::Running {
    return Err(transition_error("cannot start step when run is not running"))
  }
  match find_step_index(record, step_id) {
    None => Err(@shared.OpforgeError::not_found("step '\{step_id}' not found"))
    Some(index) => {
      let step = record.steps[index]
      if step.status != @shared.RunStatus::Pending {
        return Err(
          transition_error(
            "step '\{step_id}' cannot transition to running from its current state",
          ),
        )
      }
      let next : @shared.StepRun = {
        ..step,
        status: @shared.RunStatus::Running,
        started_at: Some(started_at),
        finished_at: None,
        output_refs: [],
        error: None,
        attempts: step.attempts - 1,
      }
      Ok(replace_step(record, index, next))
    }
  }
}

///|
/// Transition a running step to succeeded with its output references.
pub fn complete_step_succeeded(
  record : @shared.RunRecord,
  step_id : String,
  finished_at : Int64,
  output_refs : Array[@shared.DataRef],
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match find_step_index(record, step_id) {
    None => Err(@shared.OpforgeError::not_found("step '\{step_id}' not found"))
    Some(index) => {
      let step = record.steps[index]
      if step.status != @shared.RunStatus::Running {
        return Err(
          transition_error(
            "step '\{step_id}' cannot transition to succeeded from its current state",
          ),
        )
      }
      let next : @shared.StepRun = {
        ..step,
        status: @shared.RunStatus::Succeeded,
        finished_at: Some(finished_at),
        output_refs,
        error: None,
      }
      Ok(replace_step(record, index, next))
    }
  }
}

///|
/// Transition a running step to failed with an error summary.
pub fn complete_step_failed(
  record : @shared.RunRecord,
  step_id : String,
  finished_at : Int64,
  error : @shared.ErrorSummary,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match find_step_index(record, step_id) {
    None => Err(@shared.OpforgeError::not_found("step '\{step_id}' not found"))
    Some(index) => {
      let step = record.steps[index]
      if step.status != @shared.RunStatus::Running {
        return Err(
          transition_error(
            "step '\{step_id}' cannot transition to failed from its current state",
          ),
        )
      }
      let next : @shared.StepRun = {
        ..step,
        status: @shared.RunStatus::Failed,
        finished_at: Some(finished_at),
        output_refs: [],
        error: Some(error),
      }
      Ok(replace_step(record, index, next))
    }
  }
}

///|
/// Transition a pending or running step to cancelled.
pub fn complete_step_cancelled(
  record : @shared.RunRecord,
  step_id : String,
  finished_at : Int64,
  error : @shared.ErrorSummary,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match find_step_index(record, step_id) {
    None => Err(@shared.OpforgeError::not_found("step '\{step_id}' not found"))
    Some(index) => {
      let step = record.steps[index]
      match step.status {
        @shared.RunStatus::Pending | @shared.RunStatus::Running => {
          let next : @shared.StepRun = {
            ..step,
            status: @shared.RunStatus::Cancelled,
            finished_at: Some(finished_at),
            error: Some(error),
          }
          Ok(replace_step(record, index, next))
        }
        _ =>
          Err(
            transition_error(
              "step '\{step_id}' cannot transition to cancelled from its current state",
            ),
          )
      }
    }
  }
}

///|
/// Schedule a failed step for another attempt (retry transition). Attempts
/// performed so far are preserved.
pub fn prepare_step_retry(
  record : @shared.RunRecord,
  step_id : String,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match find_step_index(record, step_id) {
    None => Err(@shared.OpforgeError::not_found("step '\{step_id}' not found"))
    Some(index) => {
      let step = record.steps[index]
      if step.status != @shared.RunStatus::Failed {
        return Err(
          transition_error(
            "step '\{step_id}' cannot be retried unless it failed",
          ),
        )
      }
      let next : @shared.StepRun = {
        ..step,
        status: @shared.RunStatus::Pending,
        started_at: None,
        finished_at: None,
        output_refs: [],
        error: None,
      }
      Ok(replace_step(record, index, next))
    }
  }
}

///|
/// Transition a running run to succeeded. All steps must have succeeded.
pub fn finish_run_succeeded(
  record : @shared.RunRecord,
  finished_at : Int64,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if record.status != @shared.RunStatus::Running {
    return Err(
      transition_error(
        "run '\{record.id}' cannot transition to succeeded from its current state",
      ),
    )
  }
  for step in record.steps {
    if step.status != @shared.RunStatus::Succeeded {
      return Err(
        transition_error(
          "cannot finish run: step '\{step.step_id}' has not succeeded",
        ),
      )
    }
  }
  Ok({
    ..record,
    status: @shared.RunStatus::Succeeded,
    finished_at: Some(finished_at),
    error: None,
  })
}

///|
/// Transition a running run to failed with an error summary.
pub fn finish_run_failed(
  record : @shared.RunRecord,
  finished_at : Int64,
  error : @shared.ErrorSummary,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if record.status != @shared.RunStatus::Running {
    return Err(
      transition_error(
        "run '\{record.id}' cannot transition to failed from its current state",
      ),
    )
  }
  Ok({
    ..record,
    status: @shared.RunStatus::Failed,
    finished_at: Some(finished_at),
    error: Some(error),
  })
}

///|
/// Transition a pending or running run to cancelled with an error summary.
pub fn finish_run_cancelled(
  record : @shared.RunRecord,
  finished_at : Int64,
  error : @shared.ErrorSummary,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match record.status {
    @shared.RunStatus::Pending | @shared.RunStatus::Running =>
      Ok({
        ..record,
        status: @shared.RunStatus::Cancelled,
        finished_at: Some(finished_at),
        error: Some(error),
      })
    _ =>
      Err(
        transition_error(
          "run '\{record.id}' cannot transition to cancelled from its current state",
        ),
      )
  }
}
