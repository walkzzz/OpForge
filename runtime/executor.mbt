///|
/// Execution options for a pipeline run. `max_parallel_steps` bounds the
/// number of independent steps executed concurrently within one parallel
/// group; values <= 1 keep the classic sequential execution path.
#derive(Eq, Debug)
pub(all) struct RunOptions {
  timeout_ms : Int32?
  run_timeout_ms : Int32?
  max_retries : Int32
  max_parallel_steps : Int32
  worker_id : String?
}

///|
pub fn RunOptions::new() -> RunOptions {
  {
    timeout_ms: None,
    run_timeout_ms: None,
    max_retries: 0,
    max_parallel_steps: 1,
    worker_id: None,
  }
}

///|
priv struct StepFailure {
  code : String
  message : String
}

///|
fn StepFailure::new(code : String, message : String) -> StepFailure {
  { code, message, }
}

///|
priv struct AttemptOutcome {
  cancelled : Bool
  error : StepFailure?
  log_text : String
}

///|
fn attempt_ok(log_text : String) -> AttemptOutcome {
  { cancelled: false, error: None, log_text, }
}

///|
fn attempt_error(
  code : String,
  message : String,
  log_text : String,
) -> AttemptOutcome {
  { cancelled: false, error: Some(StepFailure::new(code, message)), log_text, }
}

///|
fn attempt_cancelled(log_text : String) -> AttemptOutcome {
  { cancelled: true, error: None, log_text, }
}

///|
priv enum ProcessWaitResult {
  WaitExited(Int32)
  WaitTimedOut
  WaitCancelled
  WaitFailed(String)
}

///|
priv enum StepLoopResult {
  StepDone(@shared.RunRecord)
  StepRetry(@shared.RunRecord)
  RunStopped(@shared.RunRecord)
}

///|
fn append_log_block(
  builder : StringBuilder,
  label : String,
  text : String,
) -> Unit {
  builder.write_string(label)
  builder.write_string("\n")
  builder.write_string(text)
  if !text.is_empty() && !text.has_suffix("\n") {
    builder.write_string("\n")
  }
}

///|
fn stderr_snippet(text : String) -> String {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    ""
  } else {
    ": \{trimmed[:200]}"
  }
}

///|
fn timed_out(started : Int64, timeout_ms : Int64?) -> Bool {
  match timeout_ms {
    None => false
    Some(ms) => @async.now() - started >= ms
  }
}

///|
async fn spawn_worker_process(
  group : @async.TaskGroup,
  program : String,
  args : Array[String],
  cwd : String,
  env : Map[String, String],
  stdout_path : String,
  stderr_path : String,
) -> @process.Process? {
  Some(
    @process.spawn(
      group,
      program,
      args,
      extra_env=env,
      inherit_env=true,
      stdin=Empty,
      stdout=ToFile(stdout_path),
      stderr=ToFile(stderr_path),
      cwd~,
    ),
  ) catch {
    _ => None
  }
}

///|
async fn poll_process(
  proc : @process.Process,
  timeout_ms : Int64?,
  data_dir : String,
  run_id : String,
) -> ProcessWaitResult {
  let started = @async.now()
  let mut exit_code : Int32? = None
  let mut was_cancelled = false
  let mut was_timed_out = false
  while exit_code is None && !was_cancelled && !was_timed_out {
    let status : Int32? = proc.try_wait() catch { _ => None }
    match status {
      Some(code) => exit_code = Some(code)
      None =>
        if is_run_cancel_requested(data_dir, run_id) {
          was_cancelled = true
          proc.cancel()
        } else if timed_out(started, timeout_ms) {
          was_timed_out = true
          proc.cancel()
        } else {
          @async.sleep(10)
        }
    }
  }
  if was_cancelled || was_timed_out {
    let _ = proc.wait()
  }
  if was_cancelled {
    WaitCancelled
  } else if was_timed_out {
    WaitTimedOut
  } else {
    match exit_code {
      Some(code) => WaitExited(code)
      None => WaitFailed("process did not report an exit code")
    }
  }
}

///|
async fn wait_process(
  program : String,
  args : Array[String],
  cwd : String,
  env : Map[String, String],
  timeout_ms : Int64?,
  data_dir : String,
  run_id : String,
  stdout_path : String,
  stderr_path : String,
) -> ProcessWaitResult {
  let mut result : ProcessWaitResult = WaitFailed("process failed to start")
  @async.with_task_group(group => {
    match
      spawn_worker_process(
        group, program, args, cwd, env, stdout_path, stderr_path,
      ) {
      None => result = WaitFailed("failed to start process '\{program}'")
      Some(proc) => result = poll_process(proc, timeout_ms, data_dir, run_id)
    }
  })
  result
}

///|
async fn run_process_attempt(
  data_dir : String,
  run_id : String,
  step_id : String,
  descriptor : @shared.OperatorDescriptor,
  params : Map[String, @shared.ParamValue],
  input_dir : String,
  output_dir : String,
  timeout_ms : Int64?,
  attempt : Int32,
) -> AttemptOutcome {
  let command = match descriptor.process_command {
    Some(command) => command
    None =>
      return attempt_error(
        "PROCESS_COMMAND_MISSING",
        "process operator '\{descriptor.id}' has no process_command",
        "",
      )
  }
  let resolved = match
    resolve_process_command(
      command, params, data_dir, input_dir, output_dir, run_id, step_id,
    ) {
    Err(issue) => return attempt_error(issue.code, issue.message, "")
    Ok(command) => command
  }
  let cwd = step_dir_path(data_dir, run_id, step_id)
  match validate_process_invocation(resolved, cwd, data_dir) {
    Err(issue) => return attempt_error(issue.code, issue.message, "")
    Ok(_) => ()
  }
  let allowlist = resolve_program_allowlist_from(
    @env.get_env_var("OPFORGE_ALLOWED_PROGRAMS"),
  )
  match validate_program_allowlist(resolved.program, allowlist) {
    Err(issue) => return attempt_error(issue.code, issue.message, "")
    Ok(_) => ()
  }
  let logs_dir = run_logs_dir_path(data_dir, run_id)
  match ensure_data_dir(logs_dir) {
    Some(message) => return attempt_error("EXECUTION_FAILED", message, "")
    None => ()
  }
  let base_log = step_log_path(data_dir, run_id, step_id)
  let stdout_path = "\{base_log}.stdout.tmp"
  let stderr_path = "\{base_log}.stderr.tmp"
  let env : Map[String, String] = Map([
    ("OPFORGE_RUN_ID", run_id),
    ("OPFORGE_STEP_ID", step_id),
    ("OPFORGE_INPUT_DIR", input_dir),
    ("OPFORGE_OUTPUT_DIR", output_dir),
    ("OPFORGE_DATA_DIR", data_dir),
    ("OPFORGE_ATTEMPT", "\{attempt}"),
  ])
  let wait = wait_process(
    resolved.program,
    resolved.args,
    cwd,
    env,
    timeout_ms,
    data_dir,
    run_id,
    stdout_path,
    stderr_path,
  )
  let stdout_text : String = @fs.read_text(stdout_path) catch { _ => "" }
  let stderr_text : String = @fs.read_text(stderr_path) catch { _ => "" }
  @fs.remove(stdout_path, allow_missing=true) catch {
    _ => ()
  }
  @fs.remove(stderr_path, allow_missing=true) catch {
    _ => ()
  }
  let log = StringBuilder()
  append_log_block(log, "stdout:", stdout_text)
  append_log_block(log, "stderr:", stderr_text)
  let log_text = log.to_string()
  match wait {
    WaitCancelled => attempt_cancelled(log_text)
    WaitTimedOut => {
      let message = match timeout_ms {
        Some(ms) => "step '\{step_id}' timed out after \{ms} ms"
        None => "step '\{step_id}' timed out"
      }
      attempt_error("TIMEOUT", message, log_text)
    }
    WaitFailed(message) => attempt_error("EXECUTION_FAILED", message, log_text)
    WaitExited(code) =>
      if code == 0 {
        attempt_ok(log_text)
      } else {
        attempt_error(
          "EXECUTION_FAILED",
          "process exited with code \{code}\{stderr_snippet(stderr_text)}",
          log_text,
        )
      }
  }
}

///|
async fn read_step_input_text(
  step : @shared.StepSpec,
  params : Map[String, @shared.ParamValue],
  input_dir : String,
) -> Result[String, StepFailure] {
  if !step.inputs.is_empty() {
    let input_name = step.inputs[0].name
    let path = join_path(input_dir, input_name)
    let text : String? = Some(@fs.read_text(path)) catch { _ => None }
    match text {
      Some(content) => Ok(content)
      None =>
        Err(
          StepFailure::new(
            "INPUT_MISSING",
            "input file '\{input_name}' is missing for step '\{step.id}'",
          ),
        )
    }
  } else {
    match params.get("text") {
      Some(@shared.ParamValue::StringValue(text)) => Ok(text)
      _ =>
        Err(
          StepFailure::new(
            "INPUT_MISSING",
            "step '\{step.id}' has no input data or text parameter",
          ),
        )
    }
  }
}

///|
fn first_output_name(step : @shared.StepSpec) -> Result[String, StepFailure] {
  if step.outputs.is_empty() {
    Err(
      StepFailure::new("OUTPUT_EMPTY", "step '\{step.id}' declared no outputs"),
    )
  } else {
    Ok(step.outputs[0].name)
  }
}

///|
/// Whether a builtin operator id is registered in the in-process executor.
pub fn builtin_operator_exists(operator_id : String) -> Bool {
  operator_id == "text.length"
}

///|
async fn run_builtin_attempt(
  operator_id : String,
  step : @shared.StepSpec,
  params : Map[String, @shared.ParamValue],
  input_dir : String,
  output_dir : String,
) -> AttemptOutcome {
  if operator_id != "text.length" {
    return attempt_error(
      "BUILTIN_NOT_FOUND",
      "builtin operator '\{operator_id}' is not available",
      "",
    )
  }
  let text = match read_step_input_text(step, params, input_dir) {
    Err(failure) => return attempt_error(failure.code, failure.message, "")
    Ok(content) => content
  }
  let length = text.char_length()
  let output_name = match first_output_name(step) {
    Err(failure) => return attempt_error(failure.code, failure.message, "")
    Ok(name) => name
  }
  let output_path = join_path(output_dir, output_name)
  let mut write_failed = false
  @fs.write_text(output_path, "\{length}") catch {
    _ => write_failed = true
  }
  if write_failed {
    attempt_error(
      "EXECUTION_FAILED",
      "failed to write output file '\{output_name}'",
      "",
    )
  } else {
    attempt_ok(
      "builtin text.length: counted \{length} character(s) in '\{output_name}'\n",
    )
  }
}

///|
fn binding_source(
  plan : @shared.ExecutionPlan,
  step_id : String,
  input_name : String,
) -> String? {
  for binding in plan.data_bindings {
    if binding.step_id == step_id && binding.input_name == input_name {
      return binding.source_step
    }
  }
  None
}

///|
async fn prepare_step_attempt_dirs(
  data_dir : String,
  run_id : String,
  step : @shared.StepSpec,
  plan : @shared.ExecutionPlan,
  input_dir : String,
  output_dir : String,
) -> Result[Unit, StepFailure] {
  @fs.remove(input_dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  @fs.remove(output_dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  match ensure_data_dir(input_dir) {
    Some(message) => return Err(StepFailure::new("EXECUTION_FAILED", message))
    None => ()
  }
  match ensure_data_dir(output_dir) {
    Some(message) => return Err(StepFailure::new("EXECUTION_FAILED", message))
    None => ()
  }
  for input in step.inputs {
    let source_step = binding_source(plan, step.id, input.name)
    let source_path = match source_step {
      Some(producer) =>
        join_path(step_output_dir_path(data_dir, run_id, producer), input.name)
      None => external_input_path(data_dir, input.name)
    }
    let exists = @fs.exists(source_path) catch { _ => false }
    if !exists {
      return Err(
        StepFailure::new(
          "INPUT_MISSING",
          "input '\{input.name}' not found for step '\{step.id}'",
        ),
      )
    }
    let bytes : Bytes? = Some(@fs.read_binary(source_path)) catch { _ => None }
    match bytes {
      None =>
        return Err(
          StepFailure::new(
            "INPUT_MISSING",
            "failed to read input '\{input.name}' for step '\{step.id}'",
          ),
        )
      Some(content) => {
        let dest = join_path(input_dir, input.name)
        let mut failed = false
        @fs.write_binary(dest, content) catch {
          _ => failed = true
        }
        if failed {
          return Err(
            StepFailure::new(
              "EXECUTION_FAILED",
              "failed to copy input '\{input.name}' for step '\{step.id}'",
            ),
          )
        }
      }
    }
  }
  Ok(())
}

///|
async fn validate_step_outputs(
  step : @shared.StepSpec,
  output_dir : String,
) -> Result[Array[@shared.DataRef], StepFailure] {
  if step.outputs.is_empty() {
    return Err(
      StepFailure::new("OUTPUT_EMPTY", "step '\{step.id}' declared no outputs"),
    )
  }
  for output in step.outputs {
    let path = join_path(output_dir, output.name)
    let exists = @fs.exists(path) catch { _ => false }
    if !exists {
      return Err(
        StepFailure::new(
          "OUTPUT_MISSING",
          "output file '\{output.name}' was not produced by step '\{step.id}'",
        ),
      )
    }
    let size = @fs.file_size(path) catch { _ => 0L }
    if size <= 0L {
      return Err(
        StepFailure::new(
          "OUTPUT_EMPTY",
          "output file '\{output.name}' is empty for step '\{step.id}'",
        ),
      )
    }
  }
  Ok(step.outputs.copy())
}

///|
fn find_pipeline_step(
  pipeline : @shared.PipelineDefinition,
  step_id : String,
) -> @shared.StepSpec? {
  for step in pipeline.steps {
    if step.id == step_id {
      return Some(step)
    }
  }
  None
}

///|
fn step_attempts(record : @shared.RunRecord, step_id : String) -> Int32 {
  for step in record.steps {
    if step.step_id == step_id {
      return step.attempts
    }
  }
  0
}

///|
fn validate_execution_names(
  pipeline : @shared.PipelineDefinition,
) -> Result[Unit, @shared.OpforgeError] {
  for step in pipeline.steps {
    if !is_safe_component(step.id) {
      return Err(
        @shared.OpforgeError::validation(
          "step id '\{step.id}' is not a safe path component",
        ),
      )
    }
    for input in step.inputs {
      if !is_safe_component(input.name) {
        return Err(
          @shared.OpforgeError::validation(
            "input data name '\{input.name}' is not safe",
          ),
        )
      }
    }
    for output in step.outputs {
      if !is_safe_component(output.name) {
        return Err(
          @shared.OpforgeError::validation(
            "output data name '\{output.name}' is not safe",
          ),
        )
      }
    }
  }
  Ok(())
}

///|
async fn persist_record(
  data_dir : String,
  record : @shared.RunRecord,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  match save_run_record(data_dir, record) {
    Ok(_) => Ok(record)
    Err(error) => Err(error)
  }
}

///|
async fn save_cancelled_run(
  data_dir : String,
  record : @shared.RunRecord,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let error = @shared.ErrorSummary::new("CANCELLED", "run cancelled")
  let record = match @core.finish_run_cancelled(record, @async.now(), error) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let saved = match persist_record(data_dir, record) {
    Ok(saved) => saved
    Err(error) => return Err(error)
  }
  log_runtime(
    @shared.LogLevel::Warn,
    "run cancelled",
    Some(saved.id),
    Some("CANCELLED"),
  )
  Ok(saved)
}

///|
async fn save_failed_run(
  data_dir : String,
  record : @shared.RunRecord,
  failure : StepFailure,
  step_id : String?,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let error = {
    ..@shared.ErrorSummary::new(failure.code, failure.message),
    step_id,
  }
  let record = match @core.finish_run_failed(record, @async.now(), error) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let saved = match persist_record(data_dir, record) {
    Ok(saved) => saved
    Err(error) => return Err(error)
  }
  log_runtime(
    @shared.LogLevel::Warn,
    "run failed",
    Some(saved.id),
    Some(failure.code),
  )
  Ok(saved)
}

///|
fn remaining_run_timeout(
  options : RunOptions,
  run_started : Int64,
  now : Int64,
) -> Int64? {
  match options.run_timeout_ms {
    None => None
    Some(limit) => {
      let remaining = limit.to_int64() - (now - run_started)
      Some(if remaining < 0L { 0L } else { remaining })
    }
  }
}

///|
fn effective_step_timeout(
  options : RunOptions,
  run_started : Int64,
  now : Int64,
) -> Int64? {
  let step_timeout = match options.timeout_ms {
    Some(ms) => Some(ms.to_int64())
    None => None
  }
  match (step_timeout, remaining_run_timeout(options, run_started, now)) {
    (None, None) => None
    (Some(value), None) => Some(value)
    (None, Some(value)) => Some(value)
    (Some(a), Some(b)) => Some(if a < b { a } else { b })
  }
}

///|
async fn[T : @core.OperatorStore] run_step_attempt(
  store : T,
  data_dir : String,
  run_id : String,
  planned : @shared.PlannedStep,
  step : @shared.StepSpec,
  plan : @shared.ExecutionPlan,
  params : Map[String, @shared.ParamValue],
  timeout_ms : Int64?,
  attempt : Int32,
) -> AttemptOutcome {
  let input_dir = step_input_dir_path(data_dir, run_id, planned.step_id)
  let output_dir = step_output_dir_path(data_dir, run_id, planned.step_id)
  match
    prepare_step_attempt_dirs(
      data_dir, run_id, step, plan, input_dir, output_dir,
    ) {
    Err(failure) => return attempt_error(failure.code, failure.message, "")
    Ok(_) => ()
  }
  match planned.runtime_kind {
    @shared.RuntimeKind::Builtin =>
      run_builtin_attempt(
        planned.operator_id,
        step,
        params,
        input_dir,
        output_dir,
      )
    @shared.RuntimeKind::Process => {
      let descriptor = match
        @core.get_operator(
          store,
          planned.operator_id,
          Some(planned.operator_version),
        ) {
        Ok(descriptor) => descriptor
        Err(error) =>
          return attempt_error("OPERATOR_NOT_FOUND", error.message, "")
      }
      run_process_attempt(
        data_dir,
        run_id,
        planned.step_id,
        descriptor,
        params,
        input_dir,
        output_dir,
        timeout_ms,
        attempt,
      )
    }
  }
}

///|
priv enum StepAttemptResult {
  AttemptSucceeded(@shared.RunRecord)
  AttemptFailed(@shared.RunRecord, StepFailure)
  AttemptCancelled(@shared.RunRecord)
}

///|
priv enum FailureDecision {
  RetryStep(@shared.RunRecord)
  StopRun(@shared.RunRecord)
}

///|
async fn begin_step_attempt(
  data_dir : String,
  record : @shared.RunRecord,
  step_id : String,
  started_at : Int64,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let updated = match @core.start_step(record, step_id, started_at) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  persist_record(data_dir, updated)
}

///|
async fn mark_step_succeeded(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  step_id : String,
  attempt : Int32,
  output_refs : Array[@shared.DataRef],
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let updated = match
    @core.complete_step_succeeded(record, step_id, @async.now(), output_refs) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let updated = match persist_record(data_dir, updated) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  append_step_log(
    data_dir,
    run_id,
    step_id,
    "[attempt \{attempt}] step '\{step_id}' succeeded\n",
  )
  Ok(updated)
}

///|
async fn mark_step_failed(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  step_id : String,
  attempt : Int32,
  failure : StepFailure,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let step_error = {
    ..@shared.ErrorSummary::new(failure.code, failure.message),
    step_id: Some(step_id),
  }
  let updated = match
    @core.complete_step_failed(record, step_id, @async.now(), step_error) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let updated = match persist_record(data_dir, updated) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  append_step_log(
    data_dir,
    run_id,
    step_id,
    "[attempt \{attempt}] step '\{step_id}' failed: \{failure.code} - \{failure.message}\n",
  )
  Ok(updated)
}

///|
async fn mark_step_cancelled(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  step_id : String,
  attempt : Int32,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let cancelled_error = {
    ..@shared.ErrorSummary::new("CANCELLED", "run cancelled"),
    step_id: Some(step_id),
  }
  let updated = match
    @core.complete_step_cancelled(
      record,
      step_id,
      @async.now(),
      cancelled_error,
    ) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let updated = match persist_record(data_dir, updated) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  append_step_log(
    data_dir,
    run_id,
    step_id,
    "[attempt \{attempt}] step '\{step_id}' cancelled\n",
  )
  Ok(updated)
}

///|
async fn apply_attempt_outcome(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  planned : @shared.PlannedStep,
  step : @shared.StepSpec,
  attempt : Int32,
  outcome : AttemptOutcome,
) -> Result[StepAttemptResult, @shared.OpforgeError] {
  if !outcome.log_text.is_empty() {
    append_step_log(data_dir, run_id, planned.step_id, outcome.log_text)
  }
  if outcome.cancelled {
    let updated = match
      mark_step_cancelled(data_dir, run_id, record, planned.step_id, attempt) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    return Ok(AttemptCancelled(updated))
  }
  match outcome.error {
    Some(failure) => {
      let updated = match
        mark_step_failed(
          data_dir,
          run_id,
          record,
          planned.step_id,
          attempt,
          failure,
        ) {
        Ok(updated) => updated
        Err(error) => return Err(error)
      }
      Ok(AttemptFailed(updated, failure))
    }
    None =>
      match
        validate_step_outputs(
          step,
          step_output_dir_path(data_dir, run_id, planned.step_id),
        ) {
        Ok(output_refs) => {
          let updated = match
            mark_step_succeeded(
              data_dir,
              run_id,
              record,
              planned.step_id,
              attempt,
              output_refs,
            ) {
            Ok(updated) => updated
            Err(error) => return Err(error)
          }
          Ok(AttemptSucceeded(updated))
        }
        Err(failure) => {
          let updated = match
            mark_step_failed(
              data_dir,
              run_id,
              record,
              planned.step_id,
              attempt,
              failure,
            ) {
            Ok(updated) => updated
            Err(error) => return Err(error)
          }
          Ok(AttemptFailed(updated, failure))
        }
      }
  }
}

///|
async fn handle_failed_attempt(
  data_dir : String,
  run_id : String,
  record : @shared.RunRecord,
  step_id : String,
  failure : StepFailure,
  attempt : Int32,
  max_retries : Int32,
) -> Result[FailureDecision, @shared.OpforgeError] {
  if step_attempts(record, step_id) <= max_retries {
    let updated = match @core.prepare_step_retry(record, step_id) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    let updated = match persist_record(data_dir, updated) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    append_step_log(
      data_dir,
      run_id,
      step_id,
      "[attempt \{attempt}] retrying step '\{step_id}'\n",
    )
    Ok(RetryStep(updated))
  } else {
    let stopped = match
      save_failed_run(data_dir, record, failure, Some(step_id)) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    Ok(StopRun(stopped))
  }
}

///|
async fn[T : @core.OperatorStore] step_loop_iteration(
  store : T,
  data_dir : String,
  run_id : String,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  planned : @shared.PlannedStep,
  step : @shared.StepSpec,
  params : Map[String, @shared.ParamValue],
  options : RunOptions,
  run_started : Int64,
) -> Result[StepLoopResult, @shared.OpforgeError] {
  if is_run_cancel_requested(data_dir, run_id) {
    let stopped = match save_cancelled_run(data_dir, record) {
      Ok(updated) => updated
      Err(error) => return Err(error)
    }
    return Ok(RunStopped(stopped))
  }
  let attempt_start = @async.now()
  match remaining_run_timeout(options, run_started, attempt_start) {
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
      return Ok(RunStopped(stopped))
    }
    _ => ()
  }
  let record = match
    begin_step_attempt(data_dir, record, planned.step_id, attempt_start) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  let attempt = step_attempts(record, planned.step_id)
  append_step_log(
    data_dir,
    run_id,
    planned.step_id,
    "[attempt \{attempt}] step '\{planned.step_id}' started\n",
  )
  let timeout_ms = effective_step_timeout(options, run_started, attempt_start)
  let outcome = run_step_attempt(
    store, data_dir, run_id, planned, step, plan, params, timeout_ms, attempt,
  )
  match
    apply_attempt_outcome(
      data_dir, run_id, record, planned, step, attempt, outcome,
    ) {
    Err(error) => return Err(error)
    Ok(AttemptSucceeded(updated)) => return Ok(StepDone(updated))
    Ok(AttemptCancelled(updated)) => {
      let stopped = match save_cancelled_run(data_dir, updated) {
        Ok(updated) => updated
        Err(error) => return Err(error)
      }
      return Ok(RunStopped(stopped))
    }
    Ok(AttemptFailed(updated, failure)) =>
      match
        handle_failed_attempt(
          data_dir,
          run_id,
          updated,
          planned.step_id,
          failure,
          attempt,
          options.max_retries,
        ) {
        Err(error) => return Err(error)
        Ok(RetryStep(updated)) => return Ok(StepRetry(updated))
        Ok(StopRun(updated)) => return Ok(RunStopped(updated))
      }
  }
}

///|
async fn[T : @core.OperatorStore] execute_step_with_retries(
  store : T,
  data_dir : String,
  run_id : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  planned : @shared.PlannedStep,
  options : RunOptions,
  run_started : Int64,
) -> Result[StepLoopResult, @shared.OpforgeError] {
  let step = match find_pipeline_step(pipeline, planned.step_id) {
    Some(step) => step
    None =>
      return Err(
        @shared.OpforgeError::internal(
          "plan step '\{planned.step_id}' not found in pipeline",
        ),
      )
  }
  let params = match plan.step_params.get(planned.step_id) {
    Some(params) => params
    None => Map([])
  }
  let mut record = record
  for ;; {
    match
      step_loop_iteration(
        store, data_dir, run_id, plan, record, planned, step, params, options, run_started,
      ) {
      Err(error) => return Err(error)
      Ok(StepDone(updated)) => return Ok(StepDone(updated))
      Ok(StepRetry(updated)) => {
        record = updated
        continue
      }
      Ok(RunStopped(updated)) => return Ok(RunStopped(updated))
    }
  }
  Err(@shared.OpforgeError::internal("unreachable step loop exit"))
}

///|
/// Validate and persist a pending run record for a pipeline plan. This allows
/// asynchronous frontends (such as MCP) to return the run id before execution
/// finishes; call `execute_submitted_pipeline_run` to drive the submitted run.
pub async fn submit_pipeline_run(
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  run_id : String,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  if !is_safe_component(run_id) {
    return Err(@shared.OpforgeError::validation("invalid run id '\{run_id}'"))
  }
  match validate_execution_names(pipeline) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let exists = @fs.exists(run_record_path(data_dir, run_id)) catch {
    _ => false
  }
  if exists {
    return Err(@shared.OpforgeError::conflict("run '\{run_id}' already exists"))
  }
  let now = @async.now()
  let step_ids = plan.ordered_steps.map(step => step.step_id)
  let record = @core.create_run_record(run_id, pipeline.id, now, step_ids)
  persist_record(data_dir, record)
}

///|
/// Execute a previously submitted pending run record sequentially and persist
/// status transitions and per-step logs under `{data_dir}/runs/<run_id>/`.
pub async fn[T : @core.OperatorStore] execute_submitted_pipeline_run(
  store : T,
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  record : @shared.RunRecord,
  options : RunOptions,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let run_id = record.id
  let run_started = record.created_at
  let mut record = match @core.start_run(record, run_started) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  record = { ..record, worker_id: options.worker_id, }
  record = match persist_record(data_dir, record) {
    Ok(updated) => updated
    Err(error) => return Err(error)
  }
  log_runtime(@shared.LogLevel::Info, "run started", Some(run_id), None)
  if options.max_parallel_steps > 1 {
    return execute_parallel_run(
      store, data_dir, pipeline, plan, record, options, run_started,
    )
  }
  for planned in plan.ordered_steps {
    match
      execute_step_with_retries(
        store, data_dir, run_id, pipeline, plan, record, planned, options, run_started,
      ) {
      Err(error) => return Err(error)
      Ok(StepDone(updated)) => record = updated
      Ok(StepRetry(_)) =>
        return Err(
          @shared.OpforgeError::internal("unexpected step retry state"),
        )
      Ok(RunStopped(updated)) => return Ok(updated)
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

///|
/// Execute a validated pipeline plan sequentially and persist the run record
/// and per-step logs under `{data_dir}/runs/<run_id>/`.
pub async fn[T : @core.OperatorStore] execute_pipeline_run(
  store : T,
  data_dir : String,
  pipeline : @shared.PipelineDefinition,
  plan : @shared.ExecutionPlan,
  run_id : String,
  options : RunOptions,
) -> Result[@shared.RunRecord, @shared.OpforgeError] {
  let record = match submit_pipeline_run(data_dir, pipeline, plan, run_id) {
    Ok(record) => record
    Err(error) => return Err(error)
  }
  execute_submitted_pipeline_run(
    store, data_dir, pipeline, plan, record, options,
  )
}
