///|
const REGISTRY_OPERATORS : Int32 = 1000

///|
const PIPELINE_STEPS : Int32 = 100

///|
fn bench_text_length_descriptor() -> @shared.OperatorDescriptor {
  let text_param = @shared.ParamSpec::new(
    "text",
    @shared.ParamType::String,
    true,
    "Input text",
  )
  let max_chars = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "Maximum chars",
    ),
    default_value: Some(@shared.ParamValue::IntValue(1000)),
    min_value: Some(1.0),
    max_value: Some(100000.0),
  }
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    category: "text",
    modalities: ["text"],
    tags: ["text", "basic"],
    params: [text_param, max_chars],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn bench_registry_store() -> @core.MemoryOperatorStore {
  let operators : Array[@shared.OperatorDescriptor] = []
  for index = 0; index < REGISTRY_OPERATORS; index = index + 1 {
    let descriptor = {
      ..@shared.OperatorDescriptor::new(
        "bench.op-\{index}",
        "Bench Operator \{index}",
        "1.0.0",
      ),
      category: "bench",
      modalities: ["text"],
      tags: ["bench"],
      status: @shared.OperatorStatus::Active,
    }
    operators.push(descriptor)
  }
  @core.MemoryOperatorStore::from_operators(operators)
}

///|
fn bench_pipeline_100() -> @shared.PipelineDefinition {
  let steps : Array[@shared.StepSpec] = []
  for index = 0; index < PIPELINE_STEPS; index = index + 1 {
    let input_name = if index == 0 { "raw_text" } else { "value-\{index - 1}" }
    let step = {
      ..@shared.StepSpec::new(
        "step-\{index}",
        @shared.OperatorRef::with_version("text.length", "1.0.0"),
      ),
      params: Map([("text", @shared.ParamValue::StringValue("bench"))]),
      inputs: [@shared.DataRef::new(input_name)],
      outputs: [@shared.DataRef::new("value-\{index}")],
    }
    steps.push(step)
  }
  @shared.PipelineDefinition::linear("bench-pipeline-100", "Bench 100", steps)
}

///|
fn bench_count_pipeline() -> @shared.PipelineDefinition {
  let step = {
    ..@shared.StepSpec::new(
      "count",
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    ),
    params: Map([("text", @shared.ParamValue::StringValue("hello world"))]),
    outputs: [@shared.DataRef::new("stats")],
  }
  @shared.PipelineDefinition::linear("bench-count", "Bench Count", [step])
}

///|
fn json_number(value : Int64) -> Json {
  Json::number(value.to_double(), repr="\{value}")
}

///|
fn measure_registry_list(
  registry_store : @core.MemoryOperatorStore,
) -> Result[Int64, String] {
  let filter = {
    ..@core.OperatorFilter::new(),
    category: Some("bench"),
    page_size: 100,
  }
  let iterations = 50
  let start = @async.now()
  for _ in 0..<iterations {
    match @core.list_operators(registry_store, filter) {
      Ok(_) => ()
      Err(_) => return Err("registry list benchmark failed")
    }
  }
  Ok(@async.now() - start)
}

///|
fn measure_registry_query(
  registry_store : @core.MemoryOperatorStore,
) -> Result[Int64, String] {
  let filter = { ..@core.OperatorFilter::new(), keyword: Some("op-500"), }
  let iterations = 100
  let start = @async.now()
  for _ in 0..<iterations {
    match @core.list_operators(registry_store, filter) {
      Ok(_) => ()
      Err(_) => return Err("registry query benchmark failed")
    }
  }
  Ok(@async.now() - start)
}

///|
fn measure_pipeline_plan(
  pipeline_store : @core.MemoryOperatorStore,
  pipeline : @shared.PipelineDefinition,
) -> Result[Int64, String] {
  let iterations = 20
  let start = @async.now()
  for _ in 0..<iterations {
    match @core.build_execution_plan(pipeline_store, pipeline) {
      Ok(_) => ()
      Err(_) => return Err("pipeline 100 plan benchmark failed")
    }
  }
  Ok(@async.now() - start)
}

///|
async fn main {
  let registry_store = bench_registry_store()
  let list_iterations = 50
  let list_elapsed = match measure_registry_list(registry_store) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  let query_iterations = 100
  let query_elapsed = match measure_registry_query(registry_store) {
    Ok(value) => value
    Err(message) => fail(message)
  }

  let pipeline_store = @core.MemoryOperatorStore::from_operators([
    bench_text_length_descriptor(),
  ])
  let pipeline = bench_pipeline_100()
  let plan_iterations = 20
  let plan_elapsed = match measure_pipeline_plan(pipeline_store, pipeline) {
    Ok(value) => value
    Err(message) => fail(message)
  }

  let dir = @fs.tmpdir(prefix="opforge-perf-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = @runtime.FileOperatorStore::empty(dir)
  match @core.register_operator(store, bench_text_length_descriptor()) {
    Ok(_) => ()
    Err(error) => fail("register failed: \{error.message}")
  }
  let count_pipeline = bench_count_pipeline()
  let count_plan = match @core.build_execution_plan(store, count_pipeline) {
    Ok(plan) => plan
    Err(_) => fail("count pipeline plan failed")
  }
  let mut succeeded = 0
  let runs_start = @async.now()
  @async.with_task_group(group => {
    let tasks : Array[@async.Task[Bool]] = []
    for index = 0; index < 4; index = index + 1 {
      let run_id = "bench-run-\{index}"
      let task = group.spawn(async fn() {
        match
          @runtime.execute_pipeline_run(
            store,
            dir,
            count_pipeline,
            count_plan,
            run_id,
            @runtime.RunOptions::new(),
          ) {
          Ok(_) => true
          Err(_) => false
        }
      })
      tasks.push(task)
    }
    for task in tasks {
      if task.wait() {
        succeeded += 1
      }
    }
  })
  let runs_elapsed = @async.now() - runs_start

  let log_iterations = 300
  let line = "x".repeat(256) + "\n"
  let log_start = @async.now()
  for _ in 0..<log_iterations {
    @runtime.append_step_log(dir, "bench-log", "step", line)
  }
  let log_elapsed = @async.now() - log_start
  let log_bytes = log_iterations.to_int64() * line.length().to_int64()
  let log_bytes_per_sec = if log_elapsed <= 0L {
    log_bytes
  } else {
    log_bytes * 1000L / log_elapsed
  }
  let output : Json = {
    "registry_list_1000_iterations": list_iterations,
    "registry_list_1000_total_ms": json_number(list_elapsed),
    "registry_list_1000_avg_ms": Json::number(
      list_elapsed.to_double() / list_iterations.to_double(),
    ),
    "registry_query_keyword_iterations": query_iterations,
    "registry_query_keyword_total_ms": json_number(query_elapsed),
    "registry_query_keyword_avg_ms": Json::number(
      query_elapsed.to_double() / query_iterations.to_double(),
    ),
    "pipeline_100_plan_iterations": plan_iterations,
    "pipeline_100_plan_total_ms": json_number(plan_elapsed),
    "pipeline_100_plan_avg_ms": Json::number(
      plan_elapsed.to_double() / plan_iterations.to_double(),
    ),
    "concurrent_runs_4_ms": json_number(runs_elapsed),
    "concurrent_runs_succeeded": succeeded,
    "log_append_iterations": log_iterations,
    "log_append_ms": json_number(log_elapsed),
    "log_append_bytes": json_number(log_bytes),
    "log_append_bytes_per_sec": json_number(log_bytes_per_sec),
  }
  println(output.stringify(indent=2))
}
