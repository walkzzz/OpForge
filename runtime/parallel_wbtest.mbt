///|
fn path_parent_dir(path : String) -> String? {
  let mut cut = -1
  for index, ch in path {
    if ch == '/' || ch == '\\' {
      cut = index
    }
  }
  if cut <= 0 {
    None
  } else {
    Some(path[:cut].to_owned())
  }
}

///|
async fn stepfix_program() -> String {
  let mut dir = match @env.current_dir() {
    Some(value) => value
    None => abort("current dir unavailable")
  }
  for _ in 0..<12 {
    if @fs.exists(join_path(dir, "moon.mod")) {
      let base = join_path(
        dir, "_build/native/debug/build/tools/stepfix/stepfix",
      )
      let program = match @env.get_env_var("OS") {
        Some(os) if os.contains("Windows") => "\{base}.exe"
        _ => base
      }
      if !@fs.exists(program) {
        abort("stepfix fixture missing: run moon build --target native first")
      }
      return program
    }
    match path_parent_dir(dir) {
      Some(parent) => dir = parent
      None => break
    }
  }
  abort("module root not found from current dir")
}

///|
fn fix_descriptor(
  id : String,
  program : String,
  args : Array[String],
  params : Array[@shared.ParamSpec],
) -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new(id, "Fixture \{id}", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(@shared.ProcessCommand::new(program, args)),
    params,
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn fix_string_param(name : String) -> @shared.ParamSpec {
  @shared.ParamSpec::new(name, @shared.ParamType::String, true, "marker path")
}

///|
fn register_fixtures(store : FileOperatorStore, program : String) -> Unit {
  let out_name = fix_string_param("out_name")
  exec_register(
    store,
    fix_descriptor(
      "fix.pair",
      program,
      [
        "{param.start}", "{output_dir}/{param.out_name}", "--peer", "{param.peer}",
        "--wait-ms", "30000",
      ],
      [fix_string_param("start"), fix_string_param("peer"), out_name],
    ),
  )
  exec_register(
    store,
    fix_descriptor(
      "fix.sleep",
      program,
      [
        "{param.start}", "{output_dir}/{param.out_name}", "--sleep-ms", "{param.sleep_ms}",
        "--end", "{param.end}",
      ],
      [
        fix_string_param("start"),
        @shared.ParamSpec::new(
          "sleep_ms",
          @shared.ParamType::Int,
          true,
          "sleep duration",
        ),
        fix_string_param("end"),
        out_name,
      ],
    ),
  )
  exec_register(
    store,
    fix_descriptor(
      "fix.fail",
      program,
      ["{param.start}", "{output_dir}/{param.out_name}", "--exit", "1"],
      [fix_string_param("start"), out_name],
    ),
  )
  exec_register(
    store,
    fix_descriptor(
      "fix.failonce",
      program,
      [
        "{param.start}", "{output_dir}/{param.out_name}", "--fail-once", "{param.fail_once}",
      ],
      [fix_string_param("start"), fix_string_param("fail_once"), out_name],
    ),
  )
}

///|
fn fix_step(
  id : String,
  operator_id : String,
  params : Array[(String, @shared.ParamValue)],
) -> @shared.StepSpec {
  let out_name = "out_\{id}.txt"
  let all_params = params.copy()
  all_params.push(("out_name", @shared.ParamValue::StringValue(out_name)))
  {
    ..@shared.StepSpec::new(
      id,
      @shared.OperatorRef::with_version(operator_id, "1.0.0"),
    ),
    params: Map(all_params),
    outputs: [@shared.DataRef::new(out_name)],
  }
}

///|
fn exec_plan_relaxed(
  store : FileOperatorStore,
  pipeline : @shared.PipelineDefinition,
) -> @shared.ExecutionPlan {
  match
    @core.build_execution_plan_with_options(store, pipeline, {
      allow_isolated_steps: true,
    }) {
    Ok(plan) => plan
    Err(report) => {
      let first = if report.errors.length() > 0 {
        report.errors[0].code
      } else {
        "unknown"
      }
      abort("relaxed plan failed: \{first}")
    }
  }
}

///|
async fn read_marker_ms(path : String) -> Int64 {
  let text : String = @fs.read_text(path) catch {
    _ => abort("missing marker: \{path}")
  }
  @string.parse_int64(text.trim()) catch {
    _ => abort("bad marker content: \{path}")
  }
}

///|
fn max_overlap(intervals : Array[(Int64, Int64)]) -> Int32 {
  let events : Array[(Int64, Int32)] = []
  for pair in intervals {
    let (start, end) = pair
    events.push((start, 1))
    events.push((end, -1))
  }
  events.sort_by(fn(a, b) {
    if a.0 != b.0 {
      if a.0 < b.0 {
        -1
      } else {
        1
      }
    } else {
      a.1.compare(b.1)
    }
  })
  let mut current = 0
  let mut peak = 0
  for event in events {
    current += event.1
    if current > peak {
      peak = current
    }
  }
  peak
}

///|
test "RunOptions defaults to sequential execution" {
  assert_eq(RunOptions::new().max_parallel_steps, 1)
}

///|
async test "parallel steps truly overlap via mutual-wait fixture" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let a = fix_step("a", "fix.pair", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/a.start")),
      ),
      (
        "peer",
        @shared.ParamValue::StringValue(join_path(dir, "markers/b.start")),
      ),
    ])
    let b = fix_step("b", "fix.pair", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/b.start")),
      ),
      (
        "peer",
        @shared.ParamValue::StringValue(join_path(dir, "markers/a.start")),
      ),
    ])
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-overlap", "Overlap"),
      steps: [a, b],
    }
    let plan = exec_plan_relaxed(store, pipeline)
    assert_eq(plan.parallel_groups, [["a", "b"]])
    // Each step waits for the other's start marker: sequential execution
    // would time out (exit 3) and fail the run; only real overlap succeeds.
    let options : RunOptions = { ..RunOptions::new(), max_parallel_steps: 2, }
    let record = match
      execute_pipeline_run(
        store, dir, pipeline, plan, "run-par-overlap", options,
      ) {
      Ok(record) => record
      Err(error) => abort("parallel overlap run failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[1].status, @shared.RunStatus::Succeeded)
  })
}

///|
async test "parallel concurrency is bounded by max_parallel_steps" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let ids = ["s1", "s2", "s3", "s4"]
    let steps : Array[@shared.StepSpec] = []
    for id in ids {
      steps.push(
        fix_step(id, "fix.sleep", [
          (
            "start",
            @shared.ParamValue::StringValue(
              join_path(dir, "markers/\{id}.start"),
            ),
          ),
          ("sleep_ms", @shared.ParamValue::IntValue(1200)),
          (
            "end",
            @shared.ParamValue::StringValue(join_path(dir, "markers/\{id}.end")),
          ),
        ]),
      )
    }
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-bound", "Bound"),
      steps,
    }
    let plan = exec_plan_relaxed(store, pipeline)
    assert_eq(plan.parallel_groups, [["s1", "s2", "s3", "s4"]])
    let options : RunOptions = { ..RunOptions::new(), max_parallel_steps: 2, }
    let record = match
      execute_pipeline_run(store, dir, pipeline, plan, "run-par-bound", options) {
      Ok(record) => record
      Err(error) => abort("bounded parallel run failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    let intervals : Array[(Int64, Int64)] = []
    for id in ids {
      let start = read_marker_ms(join_path(dir, "markers/\{id}.start"))
      let end = read_marker_ms(join_path(dir, "markers/\{id}.end"))
      assert_true(end > start)
      intervals.push((start, end))
    }
    // The bound is the invariant under test: never more than 2 concurrent
    // steps. Real overlap itself is proven deterministically by the
    // mutual-wait test, so no lower-bound timing assertion here.
    assert_true(max_overlap(intervals) <= 2)
  })
}

///|
async test "parallel batch failure stops run and skips later levels" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let ok = fix_step("ok", "fix.pair", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/ok.start")),
      ),
      (
        "peer",
        @shared.ParamValue::StringValue(join_path(dir, "markers/bad.start")),
      ),
    ])
    let bad = fix_step("bad", "fix.fail", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/bad.start")),
      ),
    ])
    let after = fix_step("after", "fix.fail", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/after.start")),
      ),
    ])
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-fail", "Fail"),
      steps: [ok, bad, after],
      edges: [@shared.StepEdge::new("ok", "after")],
    }
    let plan = exec_plan_relaxed(store, pipeline)
    assert_eq(plan.parallel_groups, [["ok", "bad"], ["after"]])
    let options : RunOptions = { ..RunOptions::new(), max_parallel_steps: 2, }
    let record = match
      execute_pipeline_run(store, dir, pipeline, plan, "run-par-fail", options) {
      Ok(record) => record
      Err(error) => abort("parallel fail run errored: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Failed)
    // The sibling step is allowed to finish; the later level never starts.
    assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[1].status, @shared.RunStatus::Failed)
    assert_eq(record.steps[2].status, @shared.RunStatus::Pending)
    match record.error {
      Some(error) => {
        assert_eq(error.code, "EXECUTION_FAILED")
        assert_eq(error.step_id, Some("bad"))
      }
      None => abort("missing run error")
    }
    assert_true(!@fs.exists(join_path(dir, "markers/after.start")))
  })
}

///|
async test "parallel run retries a failing step and succeeds" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let flaky = fix_step("flaky", "fix.failonce", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/flaky.start")),
      ),
      (
        "fail_once",
        @shared.ParamValue::StringValue(join_path(dir, "markers/flaky.once")),
      ),
    ])
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-retry", "Retry"),
      steps: [flaky],
    }
    let plan = exec_plan_relaxed(store, pipeline)
    let options : RunOptions = {
      ..RunOptions::new(),
      max_parallel_steps: 2,
      max_retries: 1,
    }
    let record = match
      execute_pipeline_run(store, dir, pipeline, plan, "run-par-retry", options) {
      Ok(record) => record
      Err(error) => abort("parallel retry run errored: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.steps[0].attempts, 2)
    let logs = match read_run_logs(dir, "run-par-retry", 0) {
      Ok(chunk) => chunk.content
      Err(error) => abort("read retry logs failed: \{error.message}")
    }
    assert_true(logs.contains("retrying step 'flaky'"))
  })
}

///|
async test "parallel run honours run timeout" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let slow = fix_step("slow", "fix.sleep", [
      (
        "start",
        @shared.ParamValue::StringValue(join_path(dir, "markers/slow.start")),
      ),
      ("sleep_ms", @shared.ParamValue::IntValue(8000)),
      (
        "end",
        @shared.ParamValue::StringValue(join_path(dir, "markers/slow.end")),
      ),
    ])
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-timeout", "Timeout"),
      steps: [slow],
    }
    let plan = exec_plan_relaxed(store, pipeline)
    let options : RunOptions = {
      ..RunOptions::new(),
      max_parallel_steps: 2,
      timeout_ms: Some(500),
      run_timeout_ms: Some(8000),
    }
    let record = match
      execute_pipeline_run(
        store, dir, pipeline, plan, "run-par-timeout", options,
      ) {
      Ok(record) => record
      Err(error) => abort("parallel timeout run errored: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Failed)
    // Under load the timeout may fire either at the batch pre-check (run-level
    // TIMEOUT, step never started) or inside the step attempt (step-level
    // TIMEOUT). Both are correct timeout semantics for the parallel path.
    match record.error {
      Some(error) => assert_eq(error.code, "TIMEOUT")
      None => abort("missing run timeout error")
    }
    match record.steps[0].status {
      @shared.RunStatus::Failed =>
        match record.steps[0].error {
          Some(error) => assert_eq(error.code, "TIMEOUT")
          None => abort("missing step timeout error")
        }
      @shared.RunStatus::Pending => ()
      _ => abort("unexpected step status under timeout")
    }
  })
}

///|
async test "parallel run can be cancelled mid-batch" {
  with_exec_dir(async fn(dir) {
    let program = stepfix_program()
    let store = exec_store(dir)
    register_fixtures(store, program)
    @fs.mkdir(join_path(dir, "markers"), recursive=true, allow_existing=true)
    let steps : Array[@shared.StepSpec] = []
    for id in ["c1", "c2"] {
      steps.push(
        fix_step(id, "fix.sleep", [
          (
            "start",
            @shared.ParamValue::StringValue(
              join_path(dir, "markers/\{id}.start"),
            ),
          ),
          ("sleep_ms", @shared.ParamValue::IntValue(60000)),
          (
            "end",
            @shared.ParamValue::StringValue(join_path(dir, "markers/\{id}.end")),
          ),
        ]),
      )
    }
    let pipeline = {
      ..@shared.PipelineDefinition::new("par-cancel", "Cancel"),
      steps,
    }
    let plan = exec_plan_relaxed(store, pipeline)
    let options : RunOptions = { ..RunOptions::new(), max_parallel_steps: 2, }
    let mut outcome : Result[@shared.RunRecord, @shared.OpforgeError]? = None
    @async.with_task_group(group => {
      let task = group.spawn(async fn() {
        execute_pipeline_run(
          store, dir, pipeline, plan, "run-par-cancel", options,
        )
      })
      let mut running = false
      for _ in 0..<3000 {
        if running {
          break
        }
        match load_run_record(dir, "run-par-cancel") {
          Ok(record) =>
            if record.status == @shared.RunStatus::Running &&
              record.steps.length() == 2 &&
              record.steps[0].status == @shared.RunStatus::Running &&
              record.steps[1].status == @shared.RunStatus::Running {
              running = true
            }
          Err(_) => ()
        }
        if !running {
          @async.sleep(10)
        }
      }
      assert_true(running)
      match request_run_cancel(dir, "run-par-cancel") {
        Ok(_) => ()
        Err(error) => abort("cancel request failed: \{error.message}")
      }
      outcome = Some(task.wait())
    })
    let record = match outcome {
      Some(Ok(record)) => record
      Some(Err(error)) => abort("parallel cancel errored: \{error.message}")
      None => abort("missing cancel outcome")
    }
    assert_eq(record.status, @shared.RunStatus::Cancelled)
    assert_eq(record.steps[0].status, @shared.RunStatus::Cancelled)
    assert_eq(record.steps[1].status, @shared.RunStatus::Cancelled)
  })
}

///|
async test "parallel option keeps linear builtin pipeline correct" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello")
    let pipeline = @shared.PipelineDefinition::linear("par-linear", "Linear", [
      count_step("count", "raw_text", "stats"),
      count_step("count2", "stats", "stats2"),
    ])
    let plan = exec_plan(store, pipeline)
    assert_eq(plan.parallel_groups, [["count"], ["count2"]])
    let options : RunOptions = { ..RunOptions::new(), max_parallel_steps: 4, }
    let record = match
      execute_pipeline_run(
        store, dir, pipeline, plan, "run-par-linear", options,
      ) {
      Ok(record) => record
      Err(error) => abort("parallel linear run errored: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    let output = @fs.read_text(
      join_path(step_output_dir_path(dir, "run-par-linear", "count2"), "stats2"),
    )
    // count writes "5" (length of "hello"); count2 counts the chars of "5".
    assert_eq(output, "1")
  })
}
