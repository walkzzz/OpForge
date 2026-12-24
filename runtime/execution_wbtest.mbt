///|
async fn with_exec_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-exec-")
  // Git for Windows marks loose object files read-only, which can make
  // recursive cleanup of temporary repositories fail on Windows.
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  run(dir)
}

///|
fn exec_register(
  store : FileOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  match @core.register_operator(store, descriptor) {
    Ok(_) => ()
    Err(error) => abort("register operator failed: \{error.message}")
  }
}

///|
fn exec_text_length_descriptor() -> @shared.OperatorDescriptor {
  let max_chars = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "Maximum chars",
    ),
    default_value: Some(@shared.ParamValue::IntValue(5)),
    min_value: Some(1.0),
    max_value: Some(100.0),
  }
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    params: [max_chars],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_git_diff_descriptor() -> @shared.OperatorDescriptor {
  let command = @shared.ProcessCommand::new("git", [
    "diff", "--no-index", "--output={output_dir}/out.txt", "{input_dir}/a.txt", "{input_dir}/b.txt",
  ])
  {
    ..@shared.OperatorDescriptor::new("git.diff", "Git Diff", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_git_fail_descriptor() -> @shared.OperatorDescriptor {
  let command = @shared.ProcessCommand::new("git", [
    "rev-parse", "--verify", "definitely-not-a-ref",
  ])
  {
    ..@shared.OperatorDescriptor::new("git.fail", "Git Fail", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_long_command() -> @shared.ProcessCommand {
  match @env.get_env_var("OS") {
    Some(value) if value.contains("Windows") =>
      @shared.ProcessCommand::new("ping.exe", ["-n", "10", "127.0.0.1"])
    _ => @shared.ProcessCommand::new("/bin/sleep", ["10"])
  }
}

///|
fn exec_slow_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("slow.op", "Slow Op", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(exec_long_command()),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_shell_descriptor() -> @shared.OperatorDescriptor {
  let command = @shared.ProcessCommand::new("sh", ["-c", "echo hi"])
  {
    ..@shared.OperatorDescriptor::new("shell.op", "Shell Op", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_bad_template_descriptor() -> @shared.OperatorDescriptor {
  let command = @shared.ProcessCommand::new("git", ["{param.missing}"])
  {
    ..@shared.OperatorDescriptor::new("bad.template", "Bad Template", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn exec_store(dir : String) -> FileOperatorStore {
  let store = FileOperatorStore::empty(dir)
  exec_register(store, exec_text_length_descriptor())
  exec_register(store, exec_git_diff_descriptor())
  exec_register(store, exec_git_fail_descriptor())
  exec_register(store, exec_git_bundle_descriptor())
  exec_register(store, exec_slow_descriptor())
  exec_register(store, exec_shell_descriptor())
  exec_register(store, exec_bad_template_descriptor())
  store
}

///|
fn exec_plan(
  store : FileOperatorStore,
  pipeline : @shared.PipelineDefinition,
) -> @shared.ExecutionPlan {
  match @core.build_execution_plan(store, pipeline) {
    Ok(plan) => plan
    Err(report) => {
      let first = if report.errors.length() > 0 {
        report.errors[0].code
      } else {
        "unknown"
      }
      abort("plan failed: \{first}")
    }
  }
}

///|
async fn write_external_input(
  dir : String,
  name : String,
  content : String,
) -> Unit {
  @fs.mkdir(external_inputs_dir_path(dir), recursive=true, allow_existing=true)
  @fs.write_text(external_input_path(dir, name), content)
}

///|
fn count_step(
  id : String,
  input_name : String,
  output_name : String,
) -> @shared.StepSpec {
  {
    ..@shared.StepSpec::new(
      id,
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    ),
    inputs: [@shared.DataRef::new(input_name)],
    outputs: [@shared.DataRef::new(output_name)],
  }
}

///|
async test "builtin text.length runs and persists record and logs" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-builtin",
      "Builtin",
      [count_step("count", "raw_text", "stats")],
    )
    let plan = exec_plan(store, pipeline)
    let record = match
      execute_pipeline_run(
        store,
        dir,
        pipeline,
        plan,
        "run-builtin",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.pipeline_id, "pipeline-builtin")
    assert_eq(record.started_at, Some(record.created_at))
    assert_true(record.finished_at is Some(_))
    assert_eq(record.error, None)
    assert_eq(record.steps.length(), 1)
    let step = record.steps[0]
    assert_eq(step.step_id, "count")
    assert_eq(step.status, @shared.RunStatus::Succeeded)
    assert_eq(step.attempts, 1)
    assert_eq(step.output_refs.length(), 1)
    assert_eq(step.output_refs[0].name, "stats")
    assert_true(step.started_at is Some(_))
    assert_true(step.finished_at is Some(_))
    let output_path = "\{step_output_dir_path(dir, "run-builtin", "count")}/stats"
    assert_eq(@fs.read_text(output_path), "5")
    let chunk = match read_run_logs(dir, "run-builtin", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read logs failed: \{error.message}")
    }
    assert_true(chunk.content.contains("counted 5 character(s)"))
    assert_true(chunk.content.contains("succeeded"))
    assert_true(chunk.eof)
    assert_eq(chunk.offset, 0)
    assert_eq(chunk.next_offset, chunk.content.length())
    // Persisted record and log survive a reload.
    let loaded = match load_run_record(dir, "run-builtin") {
      Ok(record) => record
      Err(error) => abort("load run failed: \{error.message}")
    }
    assert_eq(loaded, record)
    let records = match list_run_records(dir) {
      Ok(records) => records
      Err(error) => abort("list runs failed: \{error.message}")
    }
    assert_eq(records.length(), 1)
    assert_eq(records[0].id, "run-builtin")
    // Same run id conflicts.
    let duplicate = execute_pipeline_run(
      store,
      dir,
      pipeline,
      exec_plan(store, pipeline),
      "run-builtin",
      RunOptions::new(),
    )
    match duplicate {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::Conflict)
      Ok(_) => abort("expected duplicate run conflict")
    }
  })
}

///|
async test "multi-step builtin pipeline passes data via files" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello world")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-chain",
      "Chain",
      [
        count_step("first", "raw_text", "first_count"),
        count_step("second", "first_count", "stats"),
      ],
    )
    let plan = exec_plan(store, pipeline)
    let record = match
      execute_pipeline_run(
        store,
        dir,
        pipeline,
        plan,
        "run-chain",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps.length(), 2)
    assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[1].status, @shared.RunStatus::Succeeded)
    let first_out = "\{step_output_dir_path(dir, "run-chain", "first")}/first_count"
    let second_out = "\{step_output_dir_path(dir, "run-chain", "second")}/stats"
    assert_eq(@fs.read_text(first_out), "11")
    assert_eq(@fs.read_text(second_out), "2")
    let chunk = match read_run_logs(dir, "run-chain", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read logs failed: \{error.message}")
    }
    assert_true(chunk.content.contains("counted 11 character(s)"))
    assert_true(chunk.content.contains("counted 2 character(s)"))
    // Logs are in step order: first occurrence before second.
    let first_pos = chunk.content.find("counted 11")
    let second_pos = chunk.content.find("counted 2")
    assert_true(first_pos is Some(_))
    assert_true(second_pos is Some(_))
    match (first_pos, second_pos) {
      (Some(a), Some(b)) => assert_true(a < b)
      _ => abort("missing log positions")
    }
  })
}

///|
async test "process worker success failure and output errors" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    setup_git_bundle_repo(dir)
    let bundle_step = {
      ..@shared.StepSpec::new(
        "bundle",
        @shared.OperatorRef::with_version("git.bundle", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.bundle")],
    }
    let bundle_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-bundle",
      "Bundle",
      [bundle_step],
    )
    let bundle_record = match
      execute_pipeline_run(
        store,
        dir,
        bundle_pipeline,
        exec_plan(store, bundle_pipeline),
        "run-bundle",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute bundle failed: \{error.message}")
    }
    assert_eq(bundle_record.status, @shared.RunStatus::Succeeded)
    let out_path = "\{step_output_dir_path(dir, "run-bundle", "bundle")}/out.bundle"
    assert_true(@fs.exists(out_path))
    let out_size = @fs.file_size(out_path) catch { _ => 0L }
    assert_true(out_size > 0L)
    let diff_logs = match read_run_logs(dir, "run-bundle", 0) {
      Ok(chunk) => chunk.content
      Err(error) => abort("read logs failed: \{error.message}")
    }
    assert_true(diff_logs.contains("stdout:"))
    assert_true(diff_logs.contains("stderr:"))
    // Non-zero exit code marks step/run failed with readable error.
    let fail_step = {
      ..@shared.StepSpec::new(
        "fail",
        @shared.OperatorRef::with_version("git.fail", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let fail_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-fail",
      "Fail",
      [fail_step],
    )
    let fail_record = match
      execute_pipeline_run(
        store,
        dir,
        fail_pipeline,
        exec_plan(store, fail_pipeline),
        "run-fail",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute fail failed: \{error.message}")
    }
    assert_eq(fail_record.status, @shared.RunStatus::Failed)
    assert_eq(fail_record.steps[0].status, @shared.RunStatus::Failed)
    match fail_record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "EXECUTION_FAILED")
        assert_true(error.message.contains("process exited with code"))
        assert_eq(error.step_id, Some("fail"))
      }
      None => abort("missing step error")
    }
    match fail_record.error {
      Some(error) => assert_eq(error.code, "EXECUTION_FAILED")
      None => abort("missing run error")
    }
    // Identical files produce an empty output file -> OUTPUT_EMPTY.
    write_external_input(dir, "a.txt", "hello\n")
    write_external_input(dir, "b.txt", "hello\n")
    let empty_step = {
      ..@shared.StepSpec::new(
        "empty",
        @shared.OperatorRef::with_version("git.diff", "1.0.0"),
      ),
      inputs: [@shared.DataRef::new("a.txt"), @shared.DataRef::new("b.txt")],
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let empty_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-empty-out",
      "Empty out",
      [empty_step],
    )
    let empty_record = match
      execute_pipeline_run(
        store,
        dir,
        empty_pipeline,
        exec_plan(store, empty_pipeline),
        "run-empty-out",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute empty failed: \{error.message}")
    }
    assert_eq(empty_record.status, @shared.RunStatus::Failed)
    match empty_record.steps[0].error {
      Some(error) => assert_eq(error.code, "OUTPUT_EMPTY")
      None => abort("missing empty output error")
    }
  })
}

///|
async test "process policy errors and missing input fail cleanly" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let shell_step = {
      ..@shared.StepSpec::new(
        "shell",
        @shared.OperatorRef::with_version("shell.op", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let shell_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-shell",
      "Shell",
      [shell_step],
    )
    let shell_record = match
      execute_pipeline_run(
        store,
        dir,
        shell_pipeline,
        exec_plan(store, shell_pipeline),
        "run-shell",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute shell failed: \{error.message}")
    }
    assert_eq(shell_record.status, @shared.RunStatus::Failed)
    match shell_record.steps[0].error {
      Some(error) => assert_eq(error.code, "PROCESS_SHELL_FORBIDDEN")
      None => abort("missing shell error")
    }
    let template_step = {
      ..@shared.StepSpec::new(
        "template",
        @shared.OperatorRef::with_version("bad.template", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let template_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-template",
      "Template",
      [template_step],
    )
    let template_record = match
      execute_pipeline_run(
        store,
        dir,
        template_pipeline,
        exec_plan(store, template_pipeline),
        "run-template",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute template failed: \{error.message}")
    }
    assert_eq(template_record.status, @shared.RunStatus::Failed)
    match template_record.steps[0].error {
      Some(error) => assert_eq(error.code, "PROCESS_TEMPLATE_ERROR")
      None => abort("missing template error")
    }
    // Missing external input fails with INPUT_MISSING.
    let missing_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-no-input",
      "No input",
      [count_step("count", "missing_input", "stats")],
    )
    let missing_record = match
      execute_pipeline_run(
        store,
        dir,
        missing_pipeline,
        exec_plan(store, missing_pipeline),
        "run-no-input",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute missing failed: \{error.message}")
    }
    assert_eq(missing_record.status, @shared.RunStatus::Failed)
    match missing_record.steps[0].error {
      Some(error) => assert_eq(error.code, "INPUT_MISSING")
      None => abort("missing input error")
    }
  })
}

///|
test "process allowlist blocks disallowed program" {
  let allowlist = resolve_program_allowlist_from(Some("python,node"))
  match validate_program_allowlist("git", allowlist) {
    Err(issue) => {
      assert_eq(issue.code, "PROCESS_PROGRAM_FORBIDDEN")
      assert_true(issue.message.contains("OPFORGE_ALLOWED_PROGRAMS"))
    }
    Ok(_) => abort("expected allowlist rejection")
  }
  let allowed = resolve_program_allowlist_from(Some("git,python"))
  match validate_program_allowlist("git", allowed) {
    Ok(_) => ()
    Err(issue) => abort("unexpected allowlist rejection: \{issue.message}")
  }
}

///|
async test "process success but missing declared output fails with OUTPUT_MISSING" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let command = @shared.ProcessCommand::new("git", ["--version"])
    let descriptor = {
      ..@shared.OperatorDescriptor::new("git.version", "Git Version", "1.0.0"),
      runtime_kind: @shared.RuntimeKind::Process,
      process_command: Some(command),
      status: @shared.OperatorStatus::Active,
    }
    exec_register(store, descriptor)
    let step = {
      ..@shared.StepSpec::new(
        "ver",
        @shared.OperatorRef::with_version("git.version", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-missing-output",
      "MissingOutput",
      [step],
    )
    let record = match
      execute_pipeline_run(
        store,
        dir,
        pipeline,
        exec_plan(store, pipeline),
        "run-missing-output",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute missing output failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Failed)
    match record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "OUTPUT_MISSING")
        assert_true(error.message.contains("was not produced"))
      }
      None => abort("missing OUTPUT_MISSING error")
    }
  })
}

///|
async test "builtin text.length reports missing declared input file" {
  with_exec_dir(async fn(dir) {
    let step = count_step("s1", "missing.txt", "stats")
    let outcome = run_builtin_attempt(
      "text.length",
      step,
      Map([]),
      join_path(dir, "in"),
      join_path(dir, "out"),
    )
    match outcome.error {
      Some(err) => {
        assert_eq(err.code, "INPUT_MISSING")
        assert_true(err.message.contains("input file 'missing.txt' is missing"))
      }
      None => abort("expected INPUT_MISSING for missing declared input")
    }
  })
}

///|
async test "builtin text.length reports missing input" {
  with_exec_dir(async fn(dir) {
    let step = @shared.StepSpec::new(
      "s1",
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    )
    let outcome = run_builtin_attempt(
      "text.length",
      step,
      Map([]),
      join_path(dir, "in"),
      join_path(dir, "out"),
    )
    match outcome.error {
      Some(err) => {
        assert_eq(err.code, "INPUT_MISSING")
        assert_true(err.message.contains("no input data or text parameter"))
      }
      None => abort("expected INPUT_MISSING")
    }
  })
}

///|
async test "builtin executor reports missing builtin operator" {
  with_exec_dir(async fn(dir) {
    let step = @shared.StepSpec::new(
      "s1",
      @shared.OperatorRef::with_version("missing.builtin", "1.0.0"),
    )
    let outcome = run_builtin_attempt(
      "missing.builtin",
      step,
      Map([]),
      join_path(dir, "in"),
      join_path(dir, "out"),
    )
    match outcome.error {
      Some(err) => {
        assert_eq(err.code, "BUILTIN_NOT_FOUND")
        assert_true(err.message.contains("missing.builtin"))
      }
      None => abort("expected BUILTIN_NOT_FOUND")
    }
  })
}

///|
async test "process operator missing command fails with PROCESS_COMMAND_MISSING" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let descriptor = {
      ..@shared.OperatorDescriptor::new("missing.cmd", "Missing Cmd", "1.0.0"),
      runtime_kind: @shared.RuntimeKind::Process,
      status: @shared.OperatorStatus::Active,
    }
    exec_register(store, descriptor)
    let step = {
      ..@shared.StepSpec::new(
        "run",
        @shared.OperatorRef::with_version("missing.cmd", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-missing-cmd",
      "MissingCmd",
      [step],
    )
    let record = match
      execute_pipeline_run(
        store,
        dir,
        pipeline,
        exec_plan(store, pipeline),
        "run-missing-cmd",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute missing cmd failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Failed)
    match record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "PROCESS_COMMAND_MISSING")
        assert_true(error.message.contains("no process_command"))
      }
      None => abort("missing process command error")
    }
  })
}

///|
async test "timeout terminates slow process and retries are recorded" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let slow_step = {
      ..@shared.StepSpec::new(
        "slow",
        @shared.OperatorRef::with_version("slow.op", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let slow_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-slow",
      "Slow",
      [slow_step],
    )
    let options : RunOptions = { ..RunOptions::new(), timeout_ms: Some(150), }
    let record = match
      execute_pipeline_run(
        store,
        dir,
        slow_pipeline,
        exec_plan(store, slow_pipeline),
        "run-timeout",
        options,
      ) {
      Ok(record) => record
      Err(error) => abort("execute timeout failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Failed)
    match record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "TIMEOUT")
        assert_true(error.message.contains("timed out"))
      }
      None => abort("missing timeout error")
    }
    // Retry a failing process and record every attempt.
    let fail_step = {
      ..@shared.StepSpec::new(
        "fail",
        @shared.OperatorRef::with_version("git.fail", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let retry_pipeline = @shared.PipelineDefinition::linear(
      "pipeline-retry",
      "Retry",
      [fail_step],
    )
    let retry_options : RunOptions = { ..RunOptions::new(), max_retries: 2, }
    let retry_record = match
      execute_pipeline_run(
        store,
        dir,
        retry_pipeline,
        exec_plan(store, retry_pipeline),
        "run-retry",
        retry_options,
      ) {
      Ok(record) => record
      Err(error) => abort("execute retry failed: \{error.message}")
    }
    assert_eq(retry_record.status, @shared.RunStatus::Failed)
    assert_eq(retry_record.steps[0].attempts, 3)
    let retry_logs = match read_run_logs(dir, "run-retry", 0) {
      Ok(chunk) => chunk.content
      Err(error) => abort("read retry logs failed: \{error.message}")
    }
    assert_true(retry_logs.contains("[attempt 1]"))
    assert_true(retry_logs.contains("[attempt 2]"))
    assert_true(retry_logs.contains("[attempt 3]"))
    assert_true(retry_logs.contains("retrying step 'fail'"))
  })
}

///|
async test "cancel marker stops running process and marks run cancelled" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let slow_step = {
      ..@shared.StepSpec::new(
        "slow",
        @shared.OperatorRef::with_version("slow.op", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-cancel",
      "Cancel",
      [slow_step],
    )
    let plan = exec_plan(store, pipeline)
    let mut outcome : Result[@shared.RunRecord, @shared.OpforgeError]? = None
    @async.with_task_group(group => {
      let task = group.spawn(async fn() {
        execute_pipeline_run(
          store,
          dir,
          pipeline,
          plan,
          "run-cancel",
          RunOptions::new(),
        )
      })
      // Wait until the step is running before requesting cancellation.
      let mut running = false
      for _ in 0..<600 {
        if running {
          break
        }
        match load_run_record(dir, "run-cancel") {
          Ok(record) =>
            if record.status == @shared.RunStatus::Running &&
              record.steps.length() == 1 &&
              record.steps[0].status == @shared.RunStatus::Running {
              running = true
            }
          Err(_) => ()
        }
        if !running {
          @async.sleep(10)
        }
      }
      match request_run_cancel(dir, "run-cancel") {
        Ok(_) => ()
        Err(error) => abort("cancel request failed: \{error.message}")
      }
      outcome = Some(task.wait())
    })
    let record = match outcome {
      Some(Ok(record)) => record
      Some(Err(error)) => abort("execute cancelled failed: \{error.message}")
      None => abort("missing cancel outcome")
    }
    assert_eq(record.status, @shared.RunStatus::Cancelled)
    assert_eq(record.steps[0].status, @shared.RunStatus::Cancelled)
    match record.steps[0].error {
      Some(error) => assert_eq(error.code, "CANCELLED")
      None => abort("missing cancel error")
    }
    let logs = match read_run_logs(dir, "run-cancel", 0) {
      Ok(chunk) => chunk.content
      Err(error) => abort("read cancel logs failed: \{error.message}")
    }
    assert_true(logs.contains("cancelled"))
  })
}

///|
fn exec_git_bundle_descriptor() -> @shared.OperatorDescriptor {
  let command = @shared.ProcessCommand::new("git", [
    "-C", "{data_dir}/repo", "bundle", "create", "{output_dir}/out.bundle", "--all",
  ])
  {
    ..@shared.OperatorDescriptor::new("git.bundle", "Git Bundle", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
    status: @shared.OperatorStatus::Active,
  }
}

///|
async fn setup_git_bundle_repo(dir : String) -> Unit {
  let repo = "\{dir}/repo"
  @fs.mkdir(repo, recursive=true, allow_existing=true)
  @fs.write_text("\{repo}/file.txt", "hello\n")
  let env = {
    "GIT_AUTHOR_NAME": "Test",
    "GIT_AUTHOR_EMAIL": "test@example.com",
    "GIT_COMMITTER_NAME": "Test",
    "GIT_COMMITTER_EMAIL": "test@example.com",
  }
  let init_result = @process.run(
    "git",
    ["init", "-q"],
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    cwd=repo,
  )
  if init_result.exit_code != 0 {
    abort("git init failed")
  }
  let add_result = @process.run(
    "git",
    ["add", "file.txt"],
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    cwd=repo,
  )
  if add_result.exit_code != 0 {
    abort("git add failed")
  }
  let commit_result = @process.run(
    "git",
    ["commit", "-q", "-m", "init"],
    extra_env=env,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    cwd=repo,
  )
  if commit_result.exit_code != 0 {
    abort("git commit failed")
  }
}

///|
async test "submitted pending run persists and executes" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "world")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-submit",
      "Submit",
      [count_step("count", "raw_text", "stats")],
    )
    let plan = exec_plan(store, pipeline)
    let record = match submit_pipeline_run(dir, pipeline, plan, "run-submit") {
      Ok(record) => record
      Err(error) => abort("submit failed: \{error.message}")
    }
    assert_eq(record.id, "run-submit")
    assert_eq(record.status, @shared.RunStatus::Pending)
    let loaded = match load_run_record(dir, "run-submit") {
      Ok(record) => record
      Err(error) => abort("load submitted failed: \{error.message}")
    }
    assert_eq(loaded.status, @shared.RunStatus::Pending)
    match submit_pipeline_run(dir, pipeline, plan, "run-submit") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::Conflict)
      Ok(_) => abort("expected duplicate submit conflict")
    }
    let executed = match
      execute_submitted_pipeline_run(
        store,
        dir,
        pipeline,
        plan,
        record,
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute submitted failed: \{error.message}")
    }
    assert_eq(executed.status, @shared.RunStatus::Succeeded)
    assert_eq(executed.steps[0].status, @shared.RunStatus::Succeeded)
    let output_path = "\{step_output_dir_path(dir, "run-submit", "count")}/stats"
    assert_eq(@fs.read_text(output_path), "5")
  })
}

///|
test "executor helper branches: builtin existence, stderr snippet, first output name" {
  assert_true(builtin_operator_exists("text.length"))
  assert_true(!builtin_operator_exists("process.echo"))
  assert_eq(stderr_snippet(""), "")
  assert_eq(stderr_snippet("boom"), ": boom")
  let step_no_out = @shared.StepSpec::new(
    "s",
    @shared.OperatorRef::new("text.length"),
  )
  match first_output_name(step_no_out) {
    Err(failure) => assert_eq(failure.code, "OUTPUT_EMPTY")
    Ok(_) => abort("expected OUTPUT_EMPTY")
  }
}

///|
test "executor log block and timeout helper branches" {
  let empty = StringBuilder()
  append_log_block(empty, "stdout:", "")
  assert_eq(empty.to_string(), "stdout:\n")
  let no_newline = StringBuilder()
  append_log_block(no_newline, "stderr:", "boom")
  assert_eq(no_newline.to_string(), "stderr:\nboom\n")
  let with_newline = StringBuilder()
  append_log_block(with_newline, "stdout:", "ok\n")
  assert_eq(with_newline.to_string(), "stdout:\nok\n")
  assert_true(!timed_out(0L, None))
  assert_true(timed_out(0L, Some(0L)))
  assert_true(!timed_out(@async.now(), Some(60000L)))
}

///|
async test "submit pipeline run rejects invalid run id" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let pipeline = @shared.PipelineDefinition::linear("p-submit", "Submit", [
      count_step("count", "raw_text", "stats"),
    ])
    let plan = exec_plan(store, pipeline)
    match submit_pipeline_run(dir, pipeline, plan, "../escape") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid run id error")
    }
  })
}

///|
async test "validate step outputs rejects empty outputs" {
  let step = @shared.StepSpec::new("s", @shared.OperatorRef::new("text.length"))
  match validate_step_outputs(step, "/tmp") {
    Err(failure) => assert_eq(failure.code, "OUTPUT_EMPTY")
    Ok(_) => abort("expected OUTPUT_EMPTY")
  }
}

///|
async test "validate step outputs rejects empty output file" {
  with_exec_dir(async fn(dir) {
    let step = {
      ..@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
      outputs: [@shared.DataRef::new("empty.txt")],
    }
    @fs.write_text(join_path(dir, "empty.txt"), "")
    match validate_step_outputs(step, dir) {
      Err(failure) => {
        assert_eq(failure.code, "OUTPUT_EMPTY")
        assert_true(failure.message.contains("is empty"))
      }
      Ok(_) => abort("expected OUTPUT_EMPTY for empty output file")
    }
  })
}

///|
test "executor lookup helpers find steps attempts and bindings" {
  let pipeline = @shared.PipelineDefinition::linear("p", "P", [
    @shared.StepSpec::new("s1", @shared.OperatorRef::new("text.length")),
    @shared.StepSpec::new("s2", @shared.OperatorRef::new("text.length")),
  ])
  match find_pipeline_step(pipeline, "s2") {
    Some(step) => assert_eq(step.id, "s2")
    None => abort("expected pipeline step s2")
  }
  assert_true(find_pipeline_step(pipeline, "missing") is None)
  let base = @core.create_run_record("r", "p", 0L, ["s1", "s2"])
  let steps = base.steps.map(fn(s) {
    if s.step_id == "s1" {
      { ..s, attempts: 3, }
    } else {
      s
    }
  })
  let record = { ..base, steps, }
  assert_eq(step_attempts(record, "s1"), 3)
  assert_eq(step_attempts(record, "s2"), 0)
  assert_eq(step_attempts(record, "missing"), 0)
  let ordered : Array[@shared.PlannedStep] = []
  let plan = @shared.ExecutionPlan::new("p", ordered, Map([]), [
    @shared.DataBinding::new("s2", "out", Some("s1")),
  ])
  assert_eq(binding_source(plan, "s2", "out"), Some("s1"))
  assert_eq(binding_source(plan, "s2", "missing"), None)
  assert_eq(binding_source(plan, "missing", "out"), None)
}

///|
test "validate execution names rejects unsafe step id" {
  let pipeline = @shared.PipelineDefinition::linear("p", "P", [
    @shared.StepSpec::new("bad/id", @shared.OperatorRef::new("text.length")),
  ])
  match validate_execution_names(pipeline) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected invalid step id error")
  }
}

///|
test "validate execution names rejects unsafe data names" {
  let bad_input = @shared.PipelineDefinition::linear("p", "P", [
    {
      ..@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
      inputs: [@shared.DataRef::new("../escape")],
    },
  ])
  match validate_execution_names(bad_input) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected unsafe input name error")
  }
  let bad_output = @shared.PipelineDefinition::linear("p", "P", [
    {
      ..@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
      outputs: [@shared.DataRef::new("bad/out")],
    },
  ])
  match validate_execution_names(bad_output) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected unsafe output name error")
  }
  let valid = @shared.PipelineDefinition::linear("p", "P", [
    {
      ..@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
      inputs: [@shared.DataRef::new("raw_text")],
      outputs: [@shared.DataRef::new("stats")],
    },
  ])
  match validate_execution_names(valid) {
    Ok(_) => ()
    Err(error) => abort("unexpected validation error: \{error.message}")
  }
}

///|
test "executor timeout helpers compute remaining and effective values" {
  let base = RunOptions::new()
  assert_eq(remaining_run_timeout(base, 0L, 100L), None)
  assert_eq(
    remaining_run_timeout({ ..base, run_timeout_ms: Some(1000), }, 0L, 400L),
    Some(600L),
  )
  assert_eq(
    remaining_run_timeout({ ..base, run_timeout_ms: Some(1000), }, 0L, 1500L),
    Some(0L),
  )
  assert_eq(
    effective_step_timeout({ ..base, timeout_ms: Some(500), }, 0L, 400L),
    Some(500L),
  )
  assert_eq(
    effective_step_timeout({ ..base, run_timeout_ms: Some(1000), }, 0L, 400L),
    Some(600L),
  )
  assert_eq(
    effective_step_timeout(
      { ..base, timeout_ms: Some(500), run_timeout_ms: Some(1000), },
      0L,
      400L,
    ),
    Some(500L),
  )
  assert_eq(effective_step_timeout(base, 0L, 0L), None)
}
