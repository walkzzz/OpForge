///|
async fn with_exec_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-exec-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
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
#skip("ci-debug-windows")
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
#skip("ci-debug-windows")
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
      Err(error) => {
        println(
          "::error::DIAG_BUNDLE_ERR \{diag_code(error.code)}:\{error.message}",
        )
        abort("execute bundle failed: \{error.message}")
      }
    }
    let bundle_run_err = match bundle_record.error {
      Some(error) => "\{error.code}:\{error.message}"
      None => "none"
    }
    println(
      "::error::DIAG_BUNDLE1 status=\{diag_status(bundle_record.status)} runerr=\{bundle_run_err}",
    )
    println("::error::DIAG_BUNDLE1b runerr=\{bundle_run_err}")
    assert_eq(bundle_record.status, @shared.RunStatus::Succeeded)
    let out_path = "\{step_output_dir_path(dir, "run-bundle", "bundle")}/out.bundle"
    let bundle_exists = @fs.exists(out_path)
    let out_size = @fs.file_size(out_path) catch { _ => 0L }
    println(
      "::error::DIAG_BUNDLE2 exists=\{bundle_exists} size=\{out_size} path=\{out_path}",
    )
    assert_true(bundle_exists)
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
      Err(error) => {
        println(
          "::error::DIAG_FAIL_ERR \{diag_code(error.code)}:\{error.message}",
        )
        abort("execute fail failed: \{error.message}")
      }
    }
    let fail_step_err = match fail_record.steps[0].error {
      Some(error) => "\{error.code}:\{error.message}"
      None => "none"
    }
    let fail_run_err = match fail_record.error {
      Some(error) => "\{error.code}:\{error.message}"
      None => "none"
    }
    println(
      "::error::DIAG_FAIL status=\{diag_status(fail_record.status)} steperr=\{fail_step_err} runerr=\{fail_run_err}",
    )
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
      Err(error) => {
        println(
          "::error::DIAG_EMPTY_ERR \{diag_code(error.code)}:\{error.message}",
        )
        abort("execute empty failed: \{error.message}")
      }
    }
    let empty_step_err = match empty_record.steps[0].error {
      Some(error) => "\{error.code}:\{error.message}"
      None => "none"
    }
    let empty_run_err = match empty_record.error {
      Some(error) => "\{error.code}:\{error.message}"
      None => "none"
    }
    println(
      "::error::DIAG_EMPTY status=\{diag_status(empty_record.status)} steperr=\{empty_step_err} runerr=\{empty_run_err}",
    )
    assert_eq(empty_record.status, @shared.RunStatus::Failed)
    match empty_record.steps[0].error {
      Some(error) => assert_eq(error.code, "OUTPUT_EMPTY")
      None => abort("missing empty output error")
    }
  })
}

///|
#skip("ci-debug-windows")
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
#skip("ci-debug-windows")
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
#skip("ci-debug-windows")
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
      for _ in 0..<100 {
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
    println(
      "::error::GIT_INIT exit=\{init_result.exit_code} stderr=\{init_result.stderr_text()[:300]}",
    )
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
    println(
      "::error::GIT_ADD exit=\{add_result.exit_code} stderr=\{add_result.stderr_text()[:300]}",
    )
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
    println(
      "::error::GIT_COMMIT exit=\{commit_result.exit_code} stderr=\{commit_result.stderr_text()[:300]}",
    )
    abort("git commit failed")
  }
}

///|
fn diag_status(status : @shared.RunStatus) -> String {
  match status {
    @shared.RunStatus::Pending => "Pending"
    @shared.RunStatus::Running => "Running"
    @shared.RunStatus::Succeeded => "Succeeded"
    @shared.RunStatus::Failed => "Failed"
    @shared.RunStatus::Cancelled => "Cancelled"
  }
}

///|
fn diag_code(code : @shared.ErrorCode) -> String {
  match code {
    @shared.ErrorCode::ValidationError => "ValidationError"
    @shared.ErrorCode::InvalidJson => "InvalidJson"
    @shared.ErrorCode::NotFound => "NotFound"
    @shared.ErrorCode::MethodNotAllowed => "MethodNotAllowed"
    @shared.ErrorCode::Conflict => "Conflict"
    @shared.ErrorCode::PayloadTooLarge => "PayloadTooLarge"
    @shared.ErrorCode::UnsupportedMediaType => "UnsupportedMediaType"
    @shared.ErrorCode::UnprocessableEntity => "UnprocessableEntity"
    @shared.ErrorCode::ExecutionFailed => "ExecutionFailed"
    @shared.ErrorCode::Timeout => "Timeout"
    @shared.ErrorCode::Cancelled => "Cancelled"
    @shared.ErrorCode::InternalError => "InternalError"
  }
}
