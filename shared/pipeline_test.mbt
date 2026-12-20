///|
fn sample_steps() -> Array[@shared.StepSpec] {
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
  [clean, count]
}

///|
test "Pipeline model constructors provide safe defaults" {
  let operator_ref = @shared.OperatorRef::new("text.length")
  assert_eq(operator_ref.id, "text.length")
  assert_eq(operator_ref.version, None)
  let data_ref = @shared.DataRef::new("raw")
  assert_eq(data_ref.name, "raw")
  assert_eq(data_ref.media_type, None)
  let step = @shared.StepSpec::new("clean", operator_ref)
  assert_eq(step.params.length(), 0)
  assert_eq(step.inputs.length(), 0)
  assert_eq(step.outputs.length(), 0)
  assert_eq(step.required_capabilities, None)
  let edge = @shared.StepEdge::new("a", "b")
  assert_eq(edge.from_step, "a")
  assert_eq(edge.to_step, "b")
  let pipeline = @shared.PipelineDefinition::new("p", "Pipeline")
  assert_eq(pipeline.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(pipeline.description, "")
  assert_eq(pipeline.steps.length(), 0)
  assert_eq(pipeline.edges.length(), 0)
}

///|
test "PipelineDefinition linear builds consecutive edges" {
  let pipeline = @shared.PipelineDefinition::linear(
    "pipeline-1",
    "Trim and count",
    sample_steps(),
  )
  assert_eq(pipeline.edges.length(), 1)
  assert_eq(pipeline.edges[0].from_step, "clean")
  assert_eq(pipeline.edges[0].to_step, "count")
  let parsed : @shared.PipelineDefinition = @json.from_json(
    @json.parse(pipeline.to_json().stringify()),
  )
  assert_eq(parsed, pipeline)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
}

///|
test "PipelineDefinition supports explicit DAG edges" {
  let steps = sample_steps()
  let pipeline = {
    ..@shared.PipelineDefinition::new("pipeline-dag", "DAG pipeline"),
    steps,
    edges: [
      @shared.StepEdge::new("clean", "count"),
      @shared.StepEdge::new("clean", "stats"),
    ],
  }
  let parsed : @shared.PipelineDefinition = @json.from_json(
    @json.parse(pipeline.to_json().stringify()),
  )
  assert_eq(parsed, pipeline)
  assert_eq(parsed.edges.length(), 2)
}

///|
test "PipelineDefinition JSON errors are structured" {
  let missing : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse("{\"id\":\"p\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
  let malformed = try {
    let _ : @shared.PipelineDefinition = @json.from_json(@json.parse("["))
    false
  } catch {
    _ => true
  }
  assert_true(malformed)
}

///|
test "StepSpec optional required_capabilities is backward compatible" {
  // JSON without required_capabilities decodes to None.
  let legacy = "{\"id\":\"s\",\"operator_ref\":{\"id\":\"op\"},\"params\":{},\"inputs\":[],\"outputs\":[]}"
  let parsed : @shared.StepSpec = @json.from_json(@json.parse(legacy))
  assert_eq(parsed.required_capabilities, None)
  // Explicit capability requirement survives roundtrip.
  let step : @shared.StepSpec = {
    ..@shared.StepSpec::new("s", @shared.OperatorRef::new("op")),
    required_capabilities: Some(@shared.Capabilities::new(true, true)),
  }
  let roundtrip : @shared.StepSpec = @json.from_json(
    @json.parse(step.to_json().stringify()),
  )
  assert_eq(roundtrip, step)
  assert_eq(
    roundtrip.required_capabilities,
    Some(@shared.Capabilities::new(true, true)),
  )
}
