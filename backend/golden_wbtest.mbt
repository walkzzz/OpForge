///|
fn golden_operator() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    category: "text",
    modalities: ["text"],
    description: "Count characters in text",
    tags: ["text", "basic"],
    runtime_kind: @shared.RuntimeKind::Builtin,
    params: [
      @shared.ParamSpec::new(
        "text",
        @shared.ParamType::String,
        true,
        "Input text",
      ),
      {
        ..@shared.ParamSpec::new(
          "max_chars",
          @shared.ParamType::Int,
          false,
          "Maximum chars",
        ),
        default_value: Some(@shared.ParamValue::IntValue(1000)),
        min_value: Some(1.0),
        max_value: Some(100000.0),
      },
    ],
    capabilities: @shared.Capabilities::new(true, false),
    status: @shared.OperatorStatus::Active,
    created_at: 1700000000000L,
    updated_at: 1700000001000L,
  }
}

///|
fn golden_pipeline() -> @shared.PipelineDefinition {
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
    params: Map([("max_chars", @shared.ParamValue::IntValue(100))]),
    inputs: [@shared.DataRef::new("clean_text")],
    outputs: [@shared.DataRef::new("stats")],
  }
  @shared.PipelineDefinition::linear("pipeline-1", "Trim and count", [
    clean, count,
  ])
}

///|
fn golden_run() -> @shared.RunRecord {
  let finished : @shared.StepRun = {
    ..@shared.StepRun::new("clean"),
    status: @shared.RunStatus::Succeeded,
    started_at: Some(1700000101000L),
    finished_at: Some(1700000102000L),
    output_refs: [@shared.DataRef::new("clean_text")],
    attempts: 1,
  }
  let failed : @shared.StepRun = {
    ..@shared.StepRun::new("count"),
    status: @shared.RunStatus::Failed,
    started_at: Some(1700000102000L),
    finished_at: Some(1700000103000L),
    attempts: 2,
    error: Some({
      ..@shared.ErrorSummary::new("EXECUTION_FAILED", "step count failed"),
      step_id: Some("count"),
    }),
  }
  {
    ..@shared.RunRecord::new("run-1", "pipeline-1", 1700000100000L),
    status: @shared.RunStatus::Failed,
    started_at: Some(1700000101000L),
    finished_at: Some(1700000103000L),
    steps: [finished, failed],
    error: Some(@shared.ErrorSummary::new("EXECUTION_FAILED", "run failed")),
  }
}

///|
async test "shared golden json files match model contracts" {
  let operator_text = @fs.read_text("shared/testdata/operator_descriptor.json") catch {
    _ => fail("missing shared/testdata/operator_descriptor.json")
  }
  let parsed_operator : @shared.OperatorDescriptor = @json.from_json(
    @json.parse(operator_text),
  )
  assert_eq(parsed_operator, golden_operator())

  let pipeline_text = @fs.read_text("shared/testdata/pipeline_definition.json") catch {
    _ => fail("missing shared/testdata/pipeline_definition.json")
  }
  let parsed_pipeline : @shared.PipelineDefinition = @json.from_json(
    @json.parse(pipeline_text),
  )
  assert_eq(parsed_pipeline, golden_pipeline())

  let run_text = @fs.read_text("shared/testdata/run_record.json") catch {
    _ => fail("missing shared/testdata/run_record.json")
  }
  let parsed_run : @shared.RunRecord = @json.from_json(@json.parse(run_text))
  assert_eq(parsed_run, golden_run())

  let success_text = @fs.read_text("shared/testdata/api_response_success.json") catch {
    _ => fail("missing shared/testdata/api_response_success.json")
  }
  let parsed_success : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(success_text),
  )
  assert_eq(parsed_success, @shared.ApiResponse::success("hello"))

  let failure_text = @fs.read_text("shared/testdata/api_response_failure.json") catch {
    _ => fail("missing shared/testdata/api_response_failure.json")
  }
  let parsed_failure : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(failure_text),
  )
  assert_eq(
    parsed_failure,
    @shared.ApiResponse::failure(
      @shared.OpforgeError::not_found("operator not found"),
    ),
  )
}
