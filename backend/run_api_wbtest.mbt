///|
fn run_api_register(
  store : @runtime.FileOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  match @core.register_operator(store, descriptor) {
    Ok(_) => ()
    Err(error) => abort("register failed: \{error.message}")
  }
}

///|
fn run_api_text_length_descriptor() -> @shared.OperatorDescriptor {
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
fn run_api_long_command() -> @shared.ProcessCommand {
  match @env.get_env_var("OS") {
    Some(value) if value.contains("Windows") =>
      @shared.ProcessCommand::new("ping.exe", ["-n", "10", "127.0.0.1"])
    _ => @shared.ProcessCommand::new("/bin/sleep", ["10"])
  }
}

///|
fn run_api_slow_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("slow.op", "Slow Op", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(run_api_long_command()),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn run_api_git_fail_descriptor() -> @shared.OperatorDescriptor {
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
fn run_api_store(dir : String) -> @runtime.FileOperatorStore {
  let store = @runtime.FileOperatorStore::empty(dir)
  run_api_register(store, run_api_text_length_descriptor())
  run_api_register(store, run_api_slow_descriptor())
  run_api_register(store, run_api_git_fail_descriptor())
  store
}

///|
async fn with_run_api_server(
  store : @runtime.FileOperatorStore,
  run : async (String) -> Unit,
) -> Unit {
  let previous = @env.get_env_var("OPFORGE_REQUEST_TIMEOUT_MS")
  @env.set_env_var("OPFORGE_REQUEST_TIMEOUT_MS", "120000")
  let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port
  @async.with_task_group <| group => {
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever((request, conn) => handle_request(request, conn, store))
    }
    run("http://127.0.0.1:\{port}")
  }
  match previous {
    Some(value) => @env.set_env_var("OPFORGE_REQUEST_TIMEOUT_MS", value)
    None => @env.unset_env_var("OPFORGE_REQUEST_TIMEOUT_MS")
  }
}

///|
fn run_api_count_pipeline(pipeline_id : String) -> @shared.PipelineDefinition {
  let step = {
    ..@shared.StepSpec::new(
      "count",
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    ),
    inputs: [@shared.DataRef::new("raw_text")],
    outputs: [@shared.DataRef::new("stats")],
  }
  @shared.PipelineDefinition::linear(pipeline_id, "Count", [step])
}

///|
fn run_api_slow_pipeline(pipeline_id : String) -> @shared.PipelineDefinition {
  let step = {
    ..@shared.StepSpec::new(
      "slow",
      @shared.OperatorRef::with_version("slow.op", "1.0.0"),
    ),
    outputs: [@shared.DataRef::new("out.txt")],
  }
  @shared.PipelineDefinition::linear(pipeline_id, "Slow", [step])
}

///|
async fn run_api_write_input(
  dir : String,
  name : String,
  content : String,
) -> Unit {
  @fs.mkdir(
    @runtime.external_inputs_dir_path(dir),
    recursive=true,
    allow_existing=true,
  )
  @fs.write_text(@runtime.external_input_path(dir, name), content)
}

///|
fn parse_run_payload(
  text : String,
) -> @shared.ApiResponse[@shared.RunRecord] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_run_list_payload(
  text : String,
) -> @shared.ApiResponse[@shared.RunListResult] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_log_chunk_payload(
  text : String,
) -> @shared.ApiResponse[@shared.LogChunk] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_run_error_payload(text : String) -> @shared.ApiResponse[String] raise {
  @json.from_json(@json.parse(text))
}

///|
fn run_payload_data(
  response : @shared.ApiResponse[@shared.RunRecord],
) -> @shared.RunRecord {
  match response.data {
    Some(record) => record
    None => abort("missing run data")
  }
}

///|
async test "run API executes builtin pipeline and survives restart" {
  let dir = @fs.tmpdir(prefix="opforge-run-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run_api_write_input(dir, "raw_text", "hello")
  let store = run_api_store(dir)
  let pipeline = run_api_count_pipeline("pipeline-run-api")
  let mut run_id = ""
  with_run_api_server(store, async fn(base) {
    let (create_header, create_body) = @http.post_text(
      "\{base}/api/v1/runs",
      pipeline.to_json().stringify(),
    )
    assert_eq(create_header.code, 200)
    let response = parse_run_payload(create_body.text())
    assert_true(response.ok)
    let record = run_payload_data(response)
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.pipeline_id, "pipeline-run-api")
    assert_eq(record.steps.length(), 1)
    assert_eq(record.steps[0].step_id, "count")
    assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[0].output_refs.length(), 1)
    run_id = record.id
    // Get by id.
    let (get_header, get_body) = @http.get("\{base}/api/v1/runs/\{run_id}")
    assert_eq(get_header.code, 200)
    let fetched = run_payload_data(parse_run_payload(get_body.text()))
    assert_eq(fetched, record)
    // List runs.
    let (list_header, list_body) = @http.get("\{base}/api/v1/runs")
    assert_eq(list_header.code, 200)
    let listed = parse_run_list_payload(list_body.text())
    assert_true(listed.ok)
    match listed.data {
      Some(result) => {
        assert_eq(result.items.length(), 1)
        assert_eq(result.items[0].id, run_id)
        assert_eq(result.total, 1)
        assert_eq(result.page, 1)
        assert_eq(result.page_size, 20)
      }
      None => abort("missing run list data")
    }
    // Incremental logs.
    let (log_header, log_body) = @http.get(
      "\{base}/api/v1/runs/\{run_id}/logs?offset=0",
    )
    assert_eq(log_header.code, 200)
    let chunk = match parse_log_chunk_payload(log_body.text()).data {
      Some(chunk) => chunk
      None => abort("missing log chunk")
    }
    assert_true(chunk.content.contains("counted 5 character(s)"))
    assert_true(chunk.eof)
    let (next_header, next_body) = @http.get(
      "\{base}/api/v1/runs/\{run_id}/logs?offset=\{chunk.next_offset}",
    )
    assert_eq(next_header.code, 200)
    let next_chunk = match parse_log_chunk_payload(next_body.text()).data {
      Some(chunk) => chunk
      None => abort("missing next log chunk")
    }
    assert_eq(next_chunk.content, "")
    assert_true(next_chunk.eof)
    // Duplicate run id conflicts.
    let duplicate_request = {
      ..@shared.RunRequest::new(),
      run_id: Some(run_id),
      pipeline: Some(pipeline),
    }
    let (dup_header, dup_body) = @http.post_text(
      "\{base}/api/v1/runs",
      duplicate_request.to_json().stringify(),
    )
    assert_eq(dup_header.code, 409)
    let dup_error = parse_run_error_payload(dup_body.text())
    match dup_error.error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::Conflict)
      None => abort("missing duplicate run error")
    }
  })
  // Restart: a new server/store over the same data dir still sees the run/logs.
  assert_true(!run_id.is_empty())
  let reloaded_store = run_api_store(dir)
  with_run_api_server(reloaded_store, async fn(base) {
    let (get_header, get_body) = @http.get("\{base}/api/v1/runs/\{run_id}")
    assert_eq(get_header.code, 200)
    let record = run_payload_data(parse_run_payload(get_body.text()))
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    let (log_header, log_body) = @http.get(
      "\{base}/api/v1/runs/\{run_id}/logs?offset=0",
    )
    assert_eq(log_header.code, 200)
    let chunk = match parse_log_chunk_payload(log_body.text()).data {
      Some(chunk) => chunk
      None => abort("missing restarted log chunk")
    }
    assert_true(chunk.content.contains("counted 5 character(s)"))
  })
}

///|
async test "run API supports saved pipeline ids and error payloads" {
  let dir = @fs.tmpdir(prefix="opforge-run-api-errors-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run_api_write_input(dir, "raw_text", "saved")
  let store = run_api_store(dir)
  let saved = run_api_count_pipeline("saved-pipeline")
  let pipelines_dir = "\{dir}/pipelines"
  @fs.mkdir(pipelines_dir, recursive=true, allow_existing=true)
  @fs.write_text(
    "\{pipelines_dir}/saved-pipeline.json",
    saved.to_json().stringify(),
  )
  with_run_api_server(store, async fn(base) {
    let request = {
      ..@shared.RunRequest::new(),
      run_id: Some("run-saved"),
      pipeline_id: Some("saved-pipeline"),
    }
    let (saved_header, saved_body) = @http.post_text(
      "\{base}/api/v1/runs",
      request.to_json().stringify(),
    )
    assert_eq(saved_header.code, 200)
    let saved_record = run_payload_data(parse_run_payload(saved_body.text()))
    assert_eq(saved_record.id, "run-saved")
    assert_eq(saved_record.status, @shared.RunStatus::Succeeded)
    // Invalid JSON.
    let (bad_json_header, bad_json_body) = @http.post_text(
      "\{base}/api/v1/runs",
      "not json",
    )
    assert_eq(bad_json_header.code, 400)
    match parse_run_error_payload(bad_json_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::InvalidJson)
      None => abort("missing bad json run error")
    }
    // Missing pipeline and pipeline_id.
    let (empty_header, empty_body) = @http.post_text(
      "\{base}/api/v1/runs",
      "{\"run_id\":\"nope\"}",
    )
    assert_eq(empty_header.code, 400)
    match parse_run_error_payload(empty_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      None => abort("missing empty run request error")
    }
    // Pipeline validation failure.
    let invalid_pipeline = @shared.PipelineDefinition::linear(
      "invalid-run-pipeline",
      "Invalid",
      [
        {
          ..@shared.StepSpec::new(
            "bad",
            @shared.OperatorRef::with_version("missing.op", "1.0.0"),
          ),
          outputs: [@shared.DataRef::new("out.txt")],
        },
      ],
    )
    let (invalid_header, invalid_body) = @http.post_text(
      "\{base}/api/v1/runs",
      invalid_pipeline.to_json().stringify(),
    )
    assert_eq(invalid_header.code, 400)
    match parse_run_error_payload(invalid_body.text()).error {
      Some(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("pipeline validation failed"))
      }
      None => abort("missing pipeline validation error")
    }
    // Invalid run options.
    let bad_options = {
      ..@shared.RunRequest::new(),
      pipeline: Some(saved),
      timeout_ms: Some(0),
    }
    let (opt_header, opt_body) = @http.post_text(
      "\{base}/api/v1/runs",
      bad_options.to_json().stringify(),
    )
    assert_eq(opt_header.code, 400)
    match parse_run_error_payload(opt_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      None => abort("missing option error")
    }
    // Missing run 404.
    let (missing_header, missing_body) = @http.get(
      "\{base}/api/v1/runs/missing",
    )
    assert_eq(missing_header.code, 404)
    match parse_run_error_payload(missing_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      None => abort("missing not found error")
    }
    // Invalid log offset.
    let (offset_header, offset_body) = @http.get(
      "\{base}/api/v1/runs/run-saved/logs?offset=abc",
    )
    assert_eq(offset_header.code, 400)
    match parse_run_error_payload(offset_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      None => abort("missing offset error")
    }
    // Cancel missing run 404.
    let (cancel_header, cancel_body) = @http.post_text(
      "\{base}/api/v1/runs/missing/cancel",
      "",
    )
    assert_eq(cancel_header.code, 404)
    match parse_run_error_payload(cancel_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      None => abort("missing cancel not found error")
    }
  })
}

///|
async test "run API reports retries and timeouts" {
  let dir = @fs.tmpdir(prefix="opforge-run-api-control-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = run_api_store(dir)
  let fail_step = {
    ..@shared.StepSpec::new(
      "fail",
      @shared.OperatorRef::with_version("git.fail", "1.0.0"),
    ),
    outputs: [@shared.DataRef::new("out.txt")],
  }
  let fail_pipeline = @shared.PipelineDefinition::linear(
    "pipeline-retry-api",
    "Retry",
    [fail_step],
  )
  let retry_request = {
    ..@shared.RunRequest::new(),
    run_id: Some("run-retry-api"),
    pipeline: Some(fail_pipeline),
    max_retries: Some(1),
  }
  let slow_pipeline = run_api_slow_pipeline("pipeline-timeout-api")
  let timeout_request = {
    ..@shared.RunRequest::new(),
    run_id: Some("run-timeout-api"),
    pipeline: Some(slow_pipeline),
    timeout_ms: Some(150),
  }
  with_run_api_server(store, async fn(base) {
    let (retry_header, retry_body) = @http.post_text(
      "\{base}/api/v1/runs",
      retry_request.to_json().stringify(),
    )
    assert_eq(retry_header.code, 200)
    let retry_record = run_payload_data(parse_run_payload(retry_body.text()))
    assert_eq(retry_record.status, @shared.RunStatus::Failed)
    assert_eq(retry_record.steps[0].attempts, 2)
    match retry_record.steps[0].error {
      Some(error) => assert_eq(error.code, "EXECUTION_FAILED")
      None => abort("missing retry failure error")
    }
    let (timeout_header, timeout_body) = @http.post_text(
      "\{base}/api/v1/runs",
      timeout_request.to_json().stringify(),
    )
    assert_eq(timeout_header.code, 200)
    let timeout_record = run_payload_data(
      parse_run_payload(timeout_body.text()),
    )
    assert_eq(timeout_record.status, @shared.RunStatus::Failed)
    match timeout_record.steps[0].error {
      Some(error) => assert_eq(error.code, "TIMEOUT")
      None => abort("missing timeout error")
    }
  })
}

///|
async test "run API cancel aborts a running process" {
  let dir = @fs.tmpdir(prefix="opforge-run-api-cancel-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = run_api_store(dir)
  let pipeline = run_api_slow_pipeline("pipeline-cancel-api")
  let request = {
    ..@shared.RunRequest::new(),
    run_id: Some("run-cancel-api"),
    pipeline: Some(pipeline),
  }
  let body = request.to_json().stringify()
  with_run_api_server(store, async fn(base) {
    let mut created : @shared.RunRecord? = None
    @async.with_task_group(group => {
      let task = group.spawn(async fn() {
        @http.post_text("\{base}/api/v1/runs", body)
      })
      // Wait until the API reports the step running.
      let mut running = false
      for _ in 0..<600 {
        if running {
          break
        }
        let (_, poll_body) = @http.get("\{base}/api/v1/runs/run-cancel-api")
        match parse_run_payload(poll_body.text()).data {
          Some(record) =>
            if record.status == @shared.RunStatus::Running &&
              record.steps.length() == 1 &&
              record.steps[0].status == @shared.RunStatus::Running {
              running = true
            }
          None => ()
        }
        if !running {
          @async.sleep(10)
        }
      }
      let (cancel_header, _) = @http.post_text(
        "\{base}/api/v1/runs/run-cancel-api/cancel",
        "",
      )
      assert_eq(cancel_header.code, 200)
      let (header, response_body) = task.wait()
      assert_eq(header.code, 200)
      created = Some(run_payload_data(parse_run_payload(response_body.text())))
    })
    let record = match created {
      Some(record) => record
      None => abort("missing cancelled run record")
    }
    assert_eq(record.status, @shared.RunStatus::Cancelled)
    assert_eq(record.steps[0].status, @shared.RunStatus::Cancelled)
    let (log_header, log_body) = @http.get(
      "\{base}/api/v1/runs/run-cancel-api/logs?offset=0",
    )
    assert_eq(log_header.code, 200)
    let chunk = match parse_log_chunk_payload(log_body.text()).data {
      Some(chunk) => chunk
      None => abort("missing cancel log chunk")
    }
    assert_true(chunk.content.contains("cancelled"))
  })
}

///|
async test "run list filters pagination and step logs" {
  let dir = @fs.tmpdir(prefix="opforge-run-list-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = run_api_store(dir)
  let record_a = {
    ..@core.create_run_record("run-a", "pipeline-a", 100L, ["step1", "step2"]),
    status: @shared.RunStatus::Succeeded,
    finished_at: Some(110L),
  }
  let record_b = {
    ..@core.create_run_record("run-b", "pipeline-b", 200L, ["only"]),
    status: @shared.RunStatus::Failed,
    finished_at: Some(210L),
  }
  let record_c = {
    ..@core.create_run_record("run-c", "pipeline-a", 300L, ["only"]),
    status: @shared.RunStatus::Running,
    started_at: Some(310L),
  }
  for record in [record_a, record_b, record_c] {
    match @runtime.save_run_record(dir, record) {
      Ok(_) => ()
      Err(error) => abort("save record failed: \{error.message}")
    }
  }
  @fs.mkdir(
    @runtime.run_logs_dir_path(dir, "run-a"),
    recursive=true,
    allow_existing=true,
  )
  @fs.write_text(@runtime.step_log_path(dir, "run-a", "step1"), "alpha\nbeta\n")
  with_run_api_server(store, async fn(base) {
    // Default list is paginated.
    let (list_header, list_body) = @http.get("\{base}/api/v1/runs")
    assert_eq(list_header.code, 200)
    match parse_run_list_payload(list_body.text()).data {
      Some(result) => {
        assert_eq(result.total, 3)
        assert_eq(result.page, 1)
        assert_eq(result.page_size, 20)
        assert_eq(result.items.length(), 3)
        assert_eq(result.items[0].id, "run-c")
        assert_eq(result.items[1].id, "run-b")
        assert_eq(result.items[2].id, "run-a")
      }
      None => abort("missing run list data")
    }
    // Status filter.
    let (status_header, status_body) = @http.get(
      "\{base}/api/v1/runs?status=failed",
    )
    assert_eq(status_header.code, 200)
    match parse_run_list_payload(status_body.text()).data {
      Some(result) => {
        assert_eq(result.total, 1)
        assert_eq(result.items.length(), 1)
        assert_eq(result.items[0].id, "run-b")
      }
      None => abort("missing filtered run list")
    }
    // Pipeline filter with pagination.
    let (page_header, page_body) = @http.get(
      "\{base}/api/v1/runs?pipeline_id=pipeline-a&page=2&page_size=1",
    )
    assert_eq(page_header.code, 200)
    match parse_run_list_payload(page_body.text()).data {
      Some(result) => {
        assert_eq(result.total, 2)
        assert_eq(result.page, 2)
        assert_eq(result.page_size, 1)
        assert_eq(result.items.length(), 1)
        assert_eq(result.items[0].id, "run-a")
      }
      None => abort("missing paged run list")
    }
    // Invalid list query parameters.
    for
      query in [
        "status=bogus", "page=0", "page=abc", "page_size=0", "page_size=101",
      ] {
      let (header, body) = @http.get("\{base}/api/v1/runs?\{query}")
      assert_eq(header.code, 400)
      match parse_run_error_payload(body.text()).error {
        Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
        None => abort("missing run list query error")
      }
    }
    // Step logs with offsets.
    let (step_header, step_body) = @http.get(
      "\{base}/api/v1/runs/run-a/steps/step1/logs?offset=0",
    )
    assert_eq(step_header.code, 200)
    match parse_log_chunk_payload(step_body.text()).data {
      Some(chunk) => {
        assert_eq(chunk.content, "alpha\nbeta\n")
        assert_eq(chunk.offset, 0)
        assert_eq(chunk.next_offset, 11)
        assert_true(chunk.eof)
      }
      None => abort("missing step log chunk")
    }
    let (partial_header, partial_body) = @http.get(
      "\{base}/api/v1/runs/run-a/steps/step1/logs?offset=6",
    )
    assert_eq(partial_header.code, 200)
    match parse_log_chunk_payload(partial_body.text()).data {
      Some(chunk) => {
        assert_eq(chunk.content, "beta\n")
        assert_eq(chunk.offset, 6)
        assert_eq(chunk.next_offset, 11)
      }
      None => abort("missing partial step log chunk")
    }
    let (missing_step_header, missing_step_body) = @http.get(
      "\{base}/api/v1/runs/run-a/steps/unknown/logs",
    )
    assert_eq(missing_step_header.code, 404)
    match parse_run_error_payload(missing_step_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      None => abort("missing step not found error")
    }
    let (missing_run_header, missing_run_body) = @http.get(
      "\{base}/api/v1/runs/missing/steps/step1/logs",
    )
    assert_eq(missing_run_header.code, 404)
    match parse_run_error_payload(missing_run_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      None => abort("missing run not found error")
    }
    let (bad_offset_header, bad_offset_body) = @http.get(
      "\{base}/api/v1/runs/run-a/steps/step1/logs?offset=abc",
    )
    assert_eq(bad_offset_header.code, 400)
    match parse_run_error_payload(bad_offset_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      None => abort("missing step log offset error")
    }
    // Wrong method on a known run path is 405.
    let (method_header, method_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/runs",
      "",
    )
    assert_eq(method_header.code, 405)
    match parse_run_error_payload(method_body.text()).error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::MethodNotAllowed)
      None => abort("missing run method error")
    }
  })
}
