///|
/// Sprint 17 (v0.3.2): A2 forced IO failure fixtures.
///
/// Every test manufactures a real disk / process failure — a path occupied by
/// the wrong entry type, a decodable-but-invalid snapshot, a missing program
/// binary, a blocked logs directory — and asserts the defensive branch
/// reports a structured error instead of crashing or silently succeeding.
/// No filesystem mocking.
///
/// Not covered here (documented in specs/017 verification.md): the lock
/// open-failure branch (@fs.open succeeds on a directory path on Windows) and
/// the executor allowlist branch (OPFORGE_ALLOWED_PROGRAMS is process-global
/// and moon test runs same-package tests concurrently, so injecting it makes
/// unrelated tests fail).

///|
async fn io_fail_blocked_path(dir : String) -> String {
  let blocked = join_path(dir, "blocked")
  @fs.write_text(blocked, "occupied by a regular file")
  blocked
}

///|
async test "data lock reports mkdir failure when data dir path is a file" {
  with_temp_data_dir(async fn(dir) {
    let blocked = io_fail_blocked_path(dir)
    match acquire_data_lock(blocked, timeout_ms=50) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(
          error.message.contains("failed to create data directory for lock"),
        )
      }
      Ok(lock) => {
        lock.release()
        abort("expected lock acquisition to fail on a file data dir")
      }
    }
  })
}

///|
async test "with_data_lock propagates acquisition failure without running the action" {
  with_temp_data_dir(async fn(dir) {
    let blocked = io_fail_blocked_path(dir)
    let calls : Array[Int32] = [0]
    let guarded : async () -> Result[Unit, @shared.OpforgeError] = () => {
      calls[0] = calls[0] + 1
      Ok(())
    }
    match with_data_lock(blocked, guarded, timeout_ms=50) {
      Err(error) =>
        assert_true(
          error.message.contains("failed to create data directory for lock"),
        )
      Ok(_) => abort("expected with_data_lock to propagate the lock failure")
    }
    assert_eq(calls[0], 0)
  })
}

///|
async test "operator store reports read failure when the data file is a directory" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    @fs.mkdir(path, recursive=true, allow_existing=true)
    match load_operator_store(Some(dir)) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("failed to read operator data file"))
      }
      Ok(_) => abort("expected load read failure on a directory data file")
    }
    let store = FileOperatorStore::empty(dir)
    match mutate_operator_store(store, _ => Ok(0)) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("failed to read operator data file"))
      }
      Ok(_) => abort("expected mutate read failure on a directory data file")
    }
    // A read failure is not corruption: nothing is moved aside or replaced.
    assert_true(@fs.exists(path))
    assert_true(!@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "mutate rejects a decodable snapshot that fails validation" {
  with_temp_data_dir(async fn(dir) {
    let descriptor = sample_operator(
      "op.dup",
      "1.0.0",
      @shared.OperatorStatus::Active,
    )
    let path = operator_file_path(dir)
    let snapshot = @shared.OperatorSnapshot::new([descriptor, descriptor])
    @fs.write_text(path, snapshot.to_json().stringify())
    let before = @fs.read_text(path)
    let store = FileOperatorStore::empty(dir)
    match mutate_operator_store(store, _ => Ok(0)) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("duplicate operator entry"))
      }
      Ok(_) => abort("expected snapshot validation failure")
    }
    assert_eq(@fs.read_text(path), before)
    assert_true(!@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "save operator store reports temp write failure when temp path is a directory" {
  with_temp_data_dir(async fn(dir) {
    let store = FileOperatorStore::empty(dir)
    match
      @core.register_operator(
        store,
        sample_operator("op.tmp", "1.0.0", @shared.OperatorStatus::Active),
      ) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
    match save_operator_store(store) {
      Ok(_) => ()
      Err(error) => abort("initial save failed: \{error.message}")
    }
    let path = operator_file_path(dir)
    let before = @fs.read_text(path)
    @fs.mkdir("\{path}.tmp", recursive=true, allow_existing=true)
    match save_operator_store(store) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("failed to write temp file"))
      }
      Ok(_) => abort("expected temp write failure")
    }
    assert_eq(@fs.read_text(path), before)
  })
}

///|
async test "save operator store reports replace failure when data file is a directory" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    @fs.mkdir(path, recursive=true, allow_existing=true)
    let store = FileOperatorStore::empty(dir)
    match
      @core.register_operator(
        store,
        sample_operator("op.rep", "1.0.0", @shared.OperatorStatus::Active),
      ) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
    match save_operator_store(store) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("failed to replace"))
      }
      Ok(_) =>
        abort("expected replace failure when the data file is a directory")
    }
    // The failed replace cleans up the temporary file it wrote.
    assert_true(!@fs.exists("\{path}.tmp"))
  })
}

///|
fn io_fail_step(output : String) -> @shared.StepSpec {
  {
    ..@shared.StepSpec::new(
      "step",
      @shared.OperatorRef::with_version("git.fail", "1.0.0"),
    ),
    outputs: [@shared.DataRef::new(output)],
  }
}

///|
async fn io_fail_run(
  store : FileOperatorStore,
  dir : String,
  pipeline : @shared.PipelineDefinition,
  run_id : String,
) -> @shared.RunRecord {
  match
    execute_pipeline_run(
      store,
      dir,
      pipeline,
      exec_plan(store, pipeline),
      run_id,
      RunOptions::new(),
    ) {
    Ok(record) => record
    Err(error) => abort("execute \{run_id} failed: \{error.message}")
  }
}

///|
async test "executor reports spawn failure when the program does not exist" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let descriptor = {
      ..@shared.OperatorDescriptor::new(
        "missing.bin", "Missing Binary", "1.0.0",
      ),
      runtime_kind: @shared.RuntimeKind::Process,
      process_command: Some(
        @shared.ProcessCommand::new("opforge-missing-binary-xyz", ["--version"]),
      ),
      status: @shared.OperatorStatus::Active,
    }
    exec_register(store, descriptor)
    let step = {
      ..@shared.StepSpec::new(
        "step",
        @shared.OperatorRef::with_version("missing.bin", "1.0.0"),
      ),
      outputs: [@shared.DataRef::new("out.txt")],
    }
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-missing-bin",
      "Missing binary",
      [step],
    )
    let record = io_fail_run(store, dir, pipeline, "run-missing-bin")
    assert_eq(record.status, @shared.RunStatus::Failed)
    match record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "EXECUTION_FAILED")
        assert_true(error.message.contains("failed to start process"))
      }
      None => abort("missing step error for spawn failure")
    }
  })
}

///|
async test "executor reports logs directory creation failure" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    let run_id = "run-logs-blocked"
    let logs_dir = run_logs_dir_path(dir, run_id)
    @fs.mkdir(run_dir_path(dir, run_id), recursive=true, allow_existing=true)
    // A regular file occupies the logs directory path, so mkdir must fail.
    @fs.write_text(logs_dir, "occupied by a regular file")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-logs-blocked",
      "Logs blocked",
      [io_fail_step("out.txt")],
    )
    let record = io_fail_run(store, dir, pipeline, run_id)
    assert_eq(record.status, @shared.RunStatus::Failed)
    match record.steps[0].error {
      Some(error) => {
        assert_eq(error.code, "EXECUTION_FAILED")
        assert_true(error.message.contains("failed to create data directory"))
      }
      None => abort("missing step error for logs directory failure")
    }
  })
}
