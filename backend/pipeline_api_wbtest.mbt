///|
fn pipeline_trim_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("text.trim", "Text Trim", "1.0.0"),
    category: "text",
    modalities: ["text"],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn pipeline_length_descriptor() -> @shared.OperatorDescriptor {
  let max_chars = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "Maximum chars",
    ),
    default_value: Some(@shared.ParamValue::IntValue(5)),
    min_value: Some(1.0),
    max_value: Some(10.0),
  }
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    category: "text",
    modalities: ["text"],
    params: [max_chars],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn pipeline_api_store(dir : String) -> @runtime.FileOperatorStore {
  let store = @runtime.FileOperatorStore::empty(dir)
  for descriptor in [pipeline_trim_descriptor(), pipeline_length_descriptor()] {
    match @core.register_operator(store, descriptor) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
  }
  store
}

///|
async fn with_pipeline_server(
  store : @runtime.FileOperatorStore,
  run : async (String) -> Unit,
) -> Unit {
  let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port
  @async.with_task_group <| group => {
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever((request, conn) => handle_request(request, conn, store))
    }
    run("http://127.0.0.1:\{port}")
  }
}

///|
fn pipeline_steps() -> Array[@shared.StepSpec] {
  let clean = {
    ..@shared.StepSpec::new(
      "clean",
      @shared.OperatorRef::with_version("text.trim", "1.0.0"),
    ),
    inputs: [@shared.DataRef::new("raw_text")],
    outputs: [@shared.DataRef::new("clean_text")],
  }
  let count = {
    ..@shared.StepSpec::new("count", @shared.OperatorRef::new("text.length")),
    inputs: [@shared.DataRef::new("clean_text")],
    outputs: [@shared.DataRef::new("stats")],
  }
  [clean, count]
}

///|
fn pipeline_body(pipeline : @shared.PipelineDefinition) -> String {
  pipeline.to_json().stringify()
}

///|
fn parse_pipeline_report(
  text : String,
) -> @shared.ApiResponse[@shared.ValidationReport] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_pipeline_plan(
  text : String,
) -> @shared.ApiResponse[@shared.ExecutionPlan] raise {
  @json.from_json(@json.parse(text))
}

///|
fn pipeline_error_payload(text : String) -> @shared.ApiResponse[String] raise {
  @json.from_json(@json.parse(text))
}

///|
async test "pipeline validate and plan API returns stable plan" {
  let dir = @fs.tmpdir(prefix="opforge-pipeline-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = pipeline_api_store(dir)
  let pipeline = @shared.PipelineDefinition::linear(
    "pipeline-1",
    "Trim and count",
    pipeline_steps(),
  )
  with_pipeline_server(store, async fn(base) {
    let (validate_header, validate_body) = @http.post_text(
      "\{base}/api/v1/pipelines/validate",
      pipeline_body(pipeline),
    )
    assert_eq(validate_header.code, 200)
    let report_response = parse_pipeline_report(validate_body.text())
    assert_true(report_response.ok)
    match report_response.data {
      Some(report) => {
        assert_true(report.valid)
        assert_eq(report.errors.length(), 0)
        assert_eq(report.warnings.length(), 0)
      }
      None => abort("missing validation report")
    }
    let (plan_header, plan_body) = @http.post_text(
      "\{base}/api/v1/pipelines/plan",
      pipeline_body(pipeline),
    )
    assert_eq(plan_header.code, 200)
    let plan_response = parse_pipeline_plan(plan_body.text())
    assert_true(plan_response.ok)
    let plan = match plan_response.data {
      Some(plan) => plan
      None => abort("missing execution plan")
    }
    assert_eq(plan.ordered_steps.length(), 2)
    assert_eq(plan.ordered_steps[0].step_id, "clean")
    assert_eq(plan.ordered_steps[1].step_id, "count")
    // Golden snapshot of the deterministic plan JSON.
    assert_eq(
      plan.to_json().stringify(),
      "{\"schema_version\":\"1.0\",\"pipeline_id\":\"pipeline-1\",\"ordered_steps\":[{\"step_id\":\"clean\",\"operator_id\":\"text.trim\",\"operator_version\":\"1.0.0\",\"runtime_kind\":\"Builtin\"},{\"step_id\":\"count\",\"operator_id\":\"text.length\",\"operator_version\":\"1.0.0\",\"runtime_kind\":\"Builtin\"}],\"step_params\":{\"clean\":{},\"count\":{\"max_chars\":[\"IntValue\",5]}},\"data_bindings\":[{\"step_id\":\"clean\",\"input_name\":\"raw_text\"},{\"step_id\":\"count\",\"input_name\":\"clean_text\",\"source_step\":\"clean\"}]}",
    )
  })
}

///|
async test "pipeline invalid requests return reports and validation errors" {
  let dir = @fs.tmpdir(prefix="opforge-pipeline-bad-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = pipeline_api_store(dir)
  let pipeline = @shared.PipelineDefinition::linear(
    "broken-pipeline",
    "Broken",
    [
      {
        ..@shared.StepSpec::new(
          "clean",
          @shared.OperatorRef::with_version("text.trim", "1.0.0"),
        ),
        inputs: [@shared.DataRef::new("raw_text")],
      },
      {
        ..@shared.StepSpec::new(
          "count",
          @shared.OperatorRef::with_version("missing.op", "1.0.0"),
        ),
        params: Map([("nope", @shared.ParamValue::IntValue(1))]),
      },
    ],
  )
  let pipeline = {
    ..pipeline,
    edges: [
      @shared.StepEdge::new("clean", "count"),
      @shared.StepEdge::new("count", "clean"),
    ],
  }
  with_pipeline_server(store, async fn(base) {
    let (validate_header, validate_body) = @http.post_text(
      "\{base}/api/v1/pipelines/validate",
      pipeline_body(pipeline),
    )
    assert_eq(validate_header.code, 200)
    let report_response = parse_pipeline_report(validate_body.text())
    assert_true(report_response.ok)
    match report_response.data {
      Some(report) => {
        assert_true(!report.valid)
        assert_true(report.errors.length() >= 2)
      }
      None => abort("missing invalid validation report")
    }
    let (plan_header, plan_body) = @http.post_text(
      "\{base}/api/v1/pipelines/plan",
      pipeline_body(pipeline),
    )
    assert_eq(plan_header.code, 400)
    let failure = pipeline_error_payload(plan_body.text())
    assert_true(!failure.ok)
    match failure.error {
      Some(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("pipeline validation failed"))
      }
      None => abort("missing plan failure error")
    }
    let (bad_json_header, bad_json_body) = @http.post_text(
      "\{base}/api/v1/pipelines/validate",
      "not json",
    )
    assert_eq(bad_json_header.code, 400)
    let bad_json = pipeline_error_payload(bad_json_body.text())
    assert_true(!bad_json.ok)
    match bad_json.error {
      Some(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      None => abort("missing bad json error")
    }
  })
}

///|
async test "example pipeline validates against seeded operators" {
  let dir = @fs.tmpdir(prefix="opforge-pipeline-example-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let previous = @env.get_env_var("OPFORGE_NO_SEED")
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_NO_SEED", value)
    None => @env.unset_env_var("OPFORGE_NO_SEED")
  })
  @env.unset_env_var("OPFORGE_NO_SEED")
  let store = @runtime.FileOperatorStore::empty(dir)
  match @runtime.seed_example_operators(store) {
    Ok(count) => assert_eq(count, 2)
    Err(error) => abort("seed failed: \{error.message}")
  }
  let example = @fs.read_text("examples/pipelines/echo_and_count.json") catch {
    _ => abort("missing example pipeline file")
  }
  with_pipeline_server(store, async fn(base) {
    let (validate_header, validate_body) = @http.post_text(
      "\{base}/api/v1/pipelines/validate",
      example,
    )
    assert_eq(validate_header.code, 200)
    let report_response = parse_pipeline_report(validate_body.text())
    match report_response.data {
      Some(report) => assert_true(report.valid)
      None => abort("missing example report")
    }
    let (plan_header, plan_body) = @http.post_text(
      "\{base}/api/v1/pipelines/plan",
      example,
    )
    assert_eq(plan_header.code, 200)
    let plan_response = parse_pipeline_plan(plan_body.text())
    match plan_response.data {
      Some(plan) => {
        assert_eq(plan.pipeline_id, "pipeline-echo-count")
        assert_eq(plan.ordered_steps.length(), 2)
        assert_eq(plan.ordered_steps[0].operator_id, "echo")
        assert_eq(plan.ordered_steps[1].operator_id, "text.length")
      }
      None => abort("missing example plan")
    }
  })
}
