///|
async fn with_run_temp_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-runs-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run(dir)
}

///|
test "safe component validation" {
  assert_true(is_safe_component("run-1"))
  assert_true(is_safe_component("step.name_2"))
  assert_true(!is_safe_component(""))
  assert_true(!is_safe_component("."))
  assert_true(!is_safe_component(".."))
  assert_true(!is_safe_component("../escape"))
  assert_true(!is_safe_component("a/b"))
  assert_true(!is_safe_component("a\\b"))
  assert_true(!is_safe_component("step id"))
}

///|
async test "run record save load list and corrupt handling" {
  with_run_temp_dir(async fn(dir) {
    // Empty data dir lists no runs.
    match list_run_records(dir) {
      Ok(records) => assert_eq(records.length(), 0)
      Err(error) => abort("list failed: \{error.message}")
    }
    let first = @shared.RunRecord::new("run-a", "pipeline-a", 100L)
    let second = {
      ..@shared.RunRecord::new("run-b", "pipeline-b", 200L),
      status: @shared.RunStatus::Running,
      started_at: Some(210L),
    }
    match save_run_record(dir, first) {
      Ok(_) => ()
      Err(error) => abort("save first failed: \{error.message}")
    }
    match save_run_record(dir, second) {
      Ok(_) => ()
      Err(error) => abort("save second failed: \{error.message}")
    }
    let loaded = match load_run_record(dir, "run-a") {
      Ok(record) => record
      Err(error) => abort("load failed: \{error.message}")
    }
    assert_eq(loaded, first)
    let records = match list_run_records(dir) {
      Ok(records) => records
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(records.length(), 2)
    // Newest created_at first.
    assert_eq(records[0].id, "run-b")
    assert_eq(records[1].id, "run-a")
    // Missing run is NotFound.
    match load_run_record(dir, "missing") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing run error")
    }
    // Invalid run id is rejected.
    match load_run_record(dir, "../bad") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid run id")
    }
    // Corrupt run record returns InternalError.
    @fs.mkdir(run_dir_path(dir, "run-bad"), recursive=true, allow_existing=true)
    @fs.write_text(run_record_path(dir, "run-bad"), "{not json")
    match load_run_record(dir, "run-bad") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected corrupt run error")
    }
    // Run ids are unique and safe.
    let id1 = generate_run_id(dir)
    assert_true(is_safe_component(id1))
    assert_true(id1 != "run-a")
  })
}

///|
async test "run logs append read offset and cancel flag" {
  with_run_temp_dir(async fn(dir) {
    let record = @core.create_run_record("run-log", "pipeline-log", 100L, [
      "step1", "step2",
    ])
    match save_run_record(dir, record) {
      Ok(_) => ()
      Err(error) => abort("save failed: \{error.message}")
    }
    append_step_log(dir, "run-log", "step1", "alpha\n")
    append_step_log(dir, "run-log", "step1", "beta\n")
    append_step_log(dir, "run-log", "step2", "gamma\n")
    let chunk = match read_run_logs(dir, "run-log", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read logs failed: \{error.message}")
    }
    assert_eq(chunk.content, "alpha\nbeta\ngamma\n")
    assert_eq(chunk.offset, 0)
    assert_eq(chunk.next_offset, 17)
    // Record is still Pending, so eof is false.
    assert_true(!chunk.eof)
    let partial = match read_run_logs(dir, "run-log", 6) {
      Ok(chunk) => chunk
      Err(error) => abort("read partial failed: \{error.message}")
    }
    assert_eq(partial.content, "beta\ngamma\n")
    assert_eq(partial.offset, 6)
    assert_eq(partial.next_offset, 17)
    let at_end = match read_run_logs(dir, "run-log", 999) {
      Ok(chunk) => chunk
      Err(error) => abort("read end failed: \{error.message}")
    }
    assert_eq(at_end.content, "")
    assert_eq(at_end.next_offset, 17)
    // Terminal run sets eof.
    let finished = {
      ..record,
      status: @shared.RunStatus::Succeeded,
      finished_at: Some(200L),
    }
    match save_run_record(dir, finished) {
      Ok(_) => ()
      Err(error) => abort("save finished failed: \{error.message}")
    }
    let terminal_chunk = match read_run_logs(dir, "run-log", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read terminal failed: \{error.message}")
    }
    assert_true(terminal_chunk.eof)
    // Cancellation flag.
    assert_true(!is_run_cancel_requested(dir, "run-log"))
    match request_run_cancel(dir, "run-log") {
      Ok(_) => ()
      Err(error) => abort("cancel flag failed: \{error.message}")
    }
    assert_true(is_run_cancel_requested(dir, "run-log"))
    // Cancelling with invalid id fails validation.
    match request_run_cancel(dir, "../bad") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid id error")
    }
    // Reading logs for missing run is NotFound.
    match read_run_logs(dir, "missing", 0) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing run error")
    }
  })
}

///|
async test "saved pipeline lookup validates id and content" {
  with_run_temp_dir(async fn(dir) {
    let pipeline = @shared.PipelineDefinition::linear(
      "saved-pipeline",
      "Saved",
      [@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length"))],
    )
    let pipelines_dir = "\{dir}/pipelines"
    @fs.mkdir(pipelines_dir, recursive=true, allow_existing=true)
    @fs.write_text(
      "\{pipelines_dir}/saved-pipeline.json",
      pipeline.to_json().stringify(),
    )
    let loaded = match load_pipeline_by_id(dir, "saved-pipeline") {
      Ok(value) => value
      Err(error) => abort("load pipeline failed: \{error.message}")
    }
    assert_eq(loaded, pipeline)
    match load_pipeline_by_id(dir, "missing") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing pipeline")
    }
    match load_pipeline_by_id(dir, "../bad") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid pipeline id")
    }
    @fs.write_text("\{pipelines_dir}/corrupt.json", "not json")
    match load_pipeline_by_id(dir, "corrupt") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected corrupt pipeline error")
    }
  })
}

///|
async test "pipeline save list delete and reserved ids" {
  with_run_temp_dir(async fn(dir) {
    match list_pipelines(dir) {
      Ok(pipelines) => assert_eq(pipelines.length(), 0)
      Err(error) => abort("empty list failed: \{error.message}")
    }
    let beta = @shared.PipelineDefinition::linear("beta-pipeline", "Beta", [
      @shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
    ])
    let alpha = @shared.PipelineDefinition::linear("alpha-pipeline", "Alpha", [
      @shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
    ])
    match save_pipeline(dir, beta) {
      Ok(_) => ()
      Err(error) => abort("save beta failed: \{error.message}")
    }
    match save_pipeline(dir, alpha) {
      Ok(_) => ()
      Err(error) => abort("save alpha failed: \{error.message}")
    }
    assert_true(pipeline_exists(dir, "alpha-pipeline"))
    assert_true(!pipeline_exists(dir, "missing"))
    assert_true(!pipeline_exists(dir, "validate"))
    let listed = match list_pipelines(dir) {
      Ok(pipelines) => pipelines
      Err(error) => abort("list pipelines failed: \{error.message}")
    }
    assert_eq(listed.length(), 2)
    assert_eq(listed[0].id, "alpha-pipeline")
    assert_eq(listed[1].id, "beta-pipeline")
    let deleted = match delete_pipeline(dir, "alpha-pipeline") {
      Ok(pipeline) => pipeline
      Err(error) => abort("delete pipeline failed: \{error.message}")
    }
    assert_eq(deleted.id, "alpha-pipeline")
    assert_true(!pipeline_exists(dir, "alpha-pipeline"))
    match delete_pipeline(dir, "alpha-pipeline") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing delete error")
    }
    // Reserved and unsafe pipeline ids are rejected.
    let reserved = @shared.PipelineDefinition::new("validate", "Reserved")
    match save_pipeline(dir, reserved) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected reserved id error")
    }
    let unsafe_pipeline = @shared.PipelineDefinition::new("../bad", "Unsafe")
    match save_pipeline(dir, unsafe_pipeline) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected unsafe id error")
    }
    match load_pipeline_by_id(dir, "plan") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected reserved load error")
    }
  })
}

///|
async test "per-step logs read offsets and errors" {
  with_run_temp_dir(async fn(dir) {
    let record = @core.create_run_record(
      "run-step-logs",
      "pipeline-logs",
      100L,
      ["step1", "step2"],
    )
    match save_run_record(dir, record) {
      Ok(_) => ()
      Err(error) => abort("save run failed: \{error.message}")
    }
    append_step_log(dir, "run-step-logs", "step1", "one\n")
    append_step_log(dir, "run-step-logs", "step2", "two\n")
    let chunk = match read_step_logs(dir, "run-step-logs", "step1", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read step logs failed: \{error.message}")
    }
    assert_eq(chunk.content, "one\n")
    assert_eq(chunk.offset, 0)
    assert_eq(chunk.next_offset, 4)
    assert_true(!chunk.eof)
    let partial = match read_step_logs(dir, "run-step-logs", "step2", 1) {
      Ok(chunk) => chunk
      Err(error) => abort("read partial step logs failed: \{error.message}")
    }
    assert_eq(partial.content, "wo\n")
    assert_eq(partial.next_offset, 4)
    let missing_step = match read_step_logs(dir, "run-step-logs", "nope", 0) {
      Ok(_) => abort("expected missing step error")
      Err(error) => error
    }
    assert_eq(missing_step.code, @shared.ErrorCode::NotFound)
    match read_step_logs(dir, "missing-run", "step1", 0) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing run error")
    }
    let finished = {
      ..record,
      status: @shared.RunStatus::Succeeded,
      finished_at: Some(200L),
    }
    match save_run_record(dir, finished) {
      Ok(_) => ()
      Err(error) => abort("save finished failed: \{error.message}")
    }
    let terminal = match read_step_logs(dir, "run-step-logs", "step1", 0) {
      Ok(chunk) => chunk
      Err(error) => abort("read terminal step logs failed: \{error.message}")
    }
    assert_true(terminal.eof)
  })
}

///|
async test "schema version mismatch and oversized json are rejected" {
  with_run_temp_dir(async fn(dir) {
    @fs.mkdir(
      run_dir_path(dir, "run-future"),
      recursive=true,
      allow_existing=true,
    )
    @fs.write_text(
      run_record_path(dir, "run-future"),
      "{\"schema_version\":\"9.9\",\"id\":\"run-future\",\"pipeline_id\":\"p\",\"status\":\"Pending\",\"steps\":[]}",
    )
    match load_run_record(dir, "run-future") {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("schema_version"))
      }
      Ok(_) => abort("expected schema version rejection")
    }
    let deep = "{\"schema_version\":\"1.0\",\"id\":\"run-deep\",\"x\":" +
      "[".repeat(80) +
      "1" +
      "]".repeat(80) +
      "}"
    @fs.mkdir(
      run_dir_path(dir, "run-deep"),
      recursive=true,
      allow_existing=true,
    )
    @fs.write_text(run_record_path(dir, "run-deep"), deep)
    match load_run_record(dir, "run-deep") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected deep json rejection")
    }
    let future_pipeline = @shared.PipelineDefinition::linear(
      "future-pipeline",
      "Future",
      [@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length"))],
    )
    let pipelines_dir = "\{dir}/pipelines"
    @fs.mkdir(pipelines_dir, recursive=true, allow_existing=true)
    @fs.write_text(
      pipeline_file_path(dir, "future-pipeline"),
      "{\"schema_version\":\"9.9\",\"id\":\"future-pipeline\"}",
    )
    match load_pipeline_by_id(dir, "future-pipeline") {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("schema_version"))
      }
      Ok(_) => abort("expected pipeline schema rejection")
    }
    ignore(future_pipeline)
  })
}

///|
test "join_path handles empty and slash-suffixed bases" {
  assert_eq(join_path("", "child"), "child")
  assert_eq(join_path("base/", "child"), "base/child")
  assert_eq(join_path("base", "child"), "base/child")
}

///|
async test "save_run_record rejects invalid run id" {
  with_run_temp_dir(async fn(dir) {
    let bad = @shared.RunRecord::new("../escape", "p", 100L)
    match save_run_record(dir, bad) {
      Err(e) => assert_eq(e.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid run id error")
    }
  })
}

///|
test "compare_pipeline_ids orders lexicographically with length tiebreak" {
  assert_eq(compare_pipeline_ids("a", "b"), -1)
  assert_eq(compare_pipeline_ids("b", "a"), 1)
  assert_eq(compare_pipeline_ids("a", "a"), 0)
  assert_eq(compare_pipeline_ids("ab", "a"), 1)
  assert_eq(compare_pipeline_ids("a", "ab"), -1)
  assert_eq(compare_pipeline_ids("", "a"), -1)
  assert_eq(compare_pipeline_ids("a", ""), 1)
}

///|
async test "list_run_records skips corrupt records" {
  with_run_temp_dir(async fn(dir) {
    let good = @shared.RunRecord::new("run-good", "p", 100L)
    match save_run_record(dir, good) {
      Ok(_) => ()
      Err(error) => abort("save failed: \{error.message}")
    }
    @fs.mkdir(run_dir_path(dir, "run-bad"), recursive=true, allow_existing=true)
    @fs.write_text(run_record_path(dir, "run-bad"), "{not json")
    let records = match list_run_records(dir) {
      Ok(records) => records
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(records.length(), 1)
    assert_eq(records[0].id, "run-good")
  })
}

///|
async test "list_run_records breaks created_at ties by id" {
  with_run_temp_dir(async fn(dir) {
    let z = @shared.RunRecord::new("run-z", "p", 100L)
    let a = @shared.RunRecord::new("run-a", "p", 100L)
    ignore(save_run_record(dir, z))
    ignore(save_run_record(dir, a))
    let records = match list_run_records(dir) {
      Ok(records) => records
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(records.length(), 2)
    assert_eq(records[0].id, "run-a")
    assert_eq(records[1].id, "run-z")
  })
}

///|
async test "load_run_record treats schema-less json object as corrupt" {
  with_run_temp_dir(async fn(dir) {
    @fs.mkdir(run_dir_path(dir, "run-x"), recursive=true, allow_existing=true)
    @fs.write_text(run_record_path(dir, "run-x"), "{\"id\":\"run-x\"}")
    match load_run_record(dir, "run-x") {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("corrupt"))
      }
      Ok(_) => abort("expected corrupt run record error")
    }
  })
}
