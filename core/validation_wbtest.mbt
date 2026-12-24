///|
fn v_register(
  store : MemoryOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  match register_operator(store, descriptor) {
    Ok(_) => ()
    Err(error) => abort("register failed: \{error.message}")
  }
}

///|
fn text_trim_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("text.trim", "Text Trim", "1.0.0"),
    category: "text",
    modalities: ["text"],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn text_length_descriptor(
  version : String,
  status : @shared.OperatorStatus,
) -> @shared.OperatorDescriptor {
  let max_chars = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "Maximum chars",
    ),
    default_value: Some(@shared.ParamValue::IntValue(100)),
    min_value: Some(1.0),
    max_value: Some(1000.0),
  }
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", version),
    category: "text",
    modalities: ["text"],
    params: [max_chars],
    status,
  }
}

///|
fn rich_descriptor() -> @shared.OperatorDescriptor {
  let params = [
    @shared.ParamSpec::new(
      "text",
      @shared.ParamType::String,
      true,
      "Input text",
    ),
    {
      ..@shared.ParamSpec::new("count", @shared.ParamType::Int, false, "Count"),
      default_value: Some(@shared.ParamValue::IntValue(5)),
      min_value: Some(1.0),
      max_value: Some(10.0),
    },
    @shared.ParamSpec::new(
      "mode",
      @shared.ParamType::Enum(["fast", "slow"]),
      false,
      "Mode",
    ),
    {
      ..@shared.ParamSpec::new(
        "ratio",
        @shared.ParamType::Float,
        false,
        "Ratio",
      ),
      min_value: Some(0.0),
      max_value: Some(1.0),
    },
    @shared.ParamSpec::new("path", @shared.ParamType::Path, false, "Path"),
    @shared.ParamSpec::new("flag", @shared.ParamType::Bool, false, "Flag"),
  ]
  {
    ..@shared.OperatorDescriptor::new("rich.op", "Rich Op", "1.0.0"),
    params,
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn draft_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("draft.op", "Draft Op", "1.0.0"),
    status: @shared.OperatorStatus::Draft,
  }
}

///|
fn gpu_only_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("gpu.op", "GPU Op", "1.0.0"),
    capabilities: @shared.Capabilities::new(false, true),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn validation_store() -> MemoryOperatorStore {
  let store = MemoryOperatorStore::new()
  v_register(store, text_trim_descriptor())
  v_register(
    store,
    text_length_descriptor("0.9.0", @shared.OperatorStatus::Deprecated),
  )
  v_register(
    store,
    text_length_descriptor("1.0.0", @shared.OperatorStatus::Active),
  )
  v_register(store, rich_descriptor())
  v_register(store, draft_descriptor())
  v_register(store, gpu_only_descriptor())
  store
}

///|
fn step(
  id : String,
  operator_id : String,
  version : String?,
) -> @shared.StepSpec {
  let operator_ref = match version {
    Some(value) => @shared.OperatorRef::with_version(operator_id, value)
    None => @shared.OperatorRef::new(operator_id)
  }
  @shared.StepSpec::new(id, operator_ref)
}

///|
fn has_code(issues : Array[@shared.ValidationIssue], code : String) -> Bool {
  for issue in issues {
    if issue.code == code {
      return true
    }
  }
  false
}

///|
fn find_issue(
  issues : Array[@shared.ValidationIssue],
  code : String,
) -> @shared.ValidationIssue? {
  for issue in issues {
    if issue.code == code {
      return Some(issue)
    }
  }
  None
}

///|
fn find_issue_by_field(
  issues : Array[@shared.ValidationIssue],
  field : String,
) -> @shared.ValidationIssue? {
  for issue in issues {
    match issue.field {
      Some(value) => if value == field { return Some(issue) }
      None => ()
    }
  }
  None
}

///|
fn expect_valid(report : @shared.ValidationReport) -> Unit {
  if !report.valid {
    let first = if report.errors.length() > 0 {
      report.errors[0].code
    } else {
      "unknown"
    }
    abort("expected valid report, got error: \{first}")
  }
}

///|
fn v_expect_ok(
  result : Result[@shared.ExecutionPlan, @shared.ValidationReport],
) -> @shared.ExecutionPlan {
  match result {
    Ok(plan) => plan
    Err(report) => {
      let first = if report.errors.length() > 0 {
        report.errors[0].code
      } else {
        "unknown"
      }
      abort("expected plan, got report error: \{first}")
    }
  }
}

///|
fn v_expect_err(
  result : Result[@shared.ExecutionPlan, @shared.ValidationReport],
) -> @shared.ValidationReport {
  match result {
    Ok(_) => abort("expected validation failure")
    Err(report) => report
  }
}

///|
test "valid linear pipeline produces plan with defaults and stable result" {
  let store = validation_store()
  let trim = {
    ..step("trim", "text.trim", None),
    inputs: [@shared.DataRef::new("raw_text")],
    outputs: [@shared.DataRef::new("clean_text")],
  }
  let length = {
    ..step("length", "text.length", None),
    inputs: [@shared.DataRef::new("clean_text")],
    outputs: [@shared.DataRef::new("stats")],
  }
  let pipeline = @shared.PipelineDefinition::linear(
    "pipeline-1",
    "Trim and count",
    [trim, length],
  )
  let report = validate_pipeline(store, pipeline)
  expect_valid(report)
  assert_eq(report.errors.length(), 0)
  assert_eq(report.warnings.length(), 0)
  let plan = v_expect_ok(build_execution_plan(store, pipeline))
  assert_eq(plan.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(plan.pipeline_id, "pipeline-1")
  assert_eq(plan.ordered_steps.length(), 2)
  assert_eq(plan.ordered_steps[0].step_id, "trim")
  assert_eq(plan.ordered_steps[1].step_id, "length")
  assert_eq(plan.ordered_steps[1].operator_id, "text.length")
  assert_eq(plan.ordered_steps[1].operator_version, "1.0.0")
  assert_eq(plan.ordered_steps[1].runtime_kind, @shared.RuntimeKind::Builtin)
  match plan.step_params.get("length") {
    Some(params) =>
      assert_eq(
        params.get("max_chars"),
        Some(@shared.ParamValue::IntValue(100)),
      )
    None => abort("missing length step params")
  }
  match plan.step_params.get("trim") {
    Some(params) => assert_eq(params.length(), 0)
    None => abort("missing trim step params")
  }
  assert_eq(plan.data_bindings.length(), 2)
  assert_eq(plan.data_bindings[0].step_id, "trim")
  assert_eq(plan.data_bindings[0].input_name, "raw_text")
  assert_eq(plan.data_bindings[0].source_step, None)
  assert_eq(plan.data_bindings[1].step_id, "length")
  assert_eq(plan.data_bindings[1].input_name, "clean_text")
  assert_eq(plan.data_bindings[1].source_step, Some("trim"))
  // Deterministic and side-effect free.
  let plan_again = v_expect_ok(build_execution_plan(store, pipeline))
  assert_eq(plan_again, plan)
  assert_eq(validate_pipeline(store, pipeline), report)
  assert_eq(store.operators.length(), 6)
}

///|
test "diamond DAG topological order is stable by declaration index" {
  let store = validation_store()
  let d = step("d", "text.trim", None)
  let b = step("b", "text.trim", None)
  let c = step("c", "text.trim", None)
  let a = step("a", "text.trim", None)
  let pipeline = {
    ..@shared.PipelineDefinition::new("diamond", "Diamond"),
    steps: [d, b, c, a],
    edges: [
      @shared.StepEdge::new("a", "b"),
      @shared.StepEdge::new("a", "c"),
      @shared.StepEdge::new("b", "d"),
      @shared.StepEdge::new("c", "d"),
    ],
  }
  let plan = v_expect_ok(build_execution_plan(store, pipeline))
  assert_eq(plan.ordered_steps.length(), 4)
  assert_eq(plan.ordered_steps[0].step_id, "a")
  assert_eq(plan.ordered_steps[1].step_id, "b")
  assert_eq(plan.ordered_steps[2].step_id, "c")
  assert_eq(plan.ordered_steps[3].step_id, "d")
}

///|
test "graph errors are reported together with warnings" {
  let store = validation_store()
  let s1 = step("s1", "text.trim", None)
  let s2 = step("s2", "text.trim", None)
  let s1_dup = step("s1", "text.trim", None)
  let s3 = step("s3", "text.trim", None)
  let pipeline = {
    ..@shared.PipelineDefinition::new("broken-graph", "Broken"),
    steps: [s1, s2, s1_dup, s3],
    edges: [
      @shared.StepEdge::new("s1", "s2"),
      @shared.StepEdge::new("s2", "s1"),
      @shared.StepEdge::new("s1", "s2"),
      @shared.StepEdge::new("s1", "ghost"),
      @shared.StepEdge::new("ghost2", "s1"),
      @shared.StepEdge::new("s1", "s1"),
    ],
  }
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "STEP_ID_DUPLICATE"))
  assert_true(has_code(report.errors, "EDGE_ENDPOINT_NOT_FOUND"))
  assert_true(has_code(report.errors, "EDGE_SELF_LOOP"))
  assert_true(has_code(report.errors, "DAG_CYCLE"))
  assert_true(has_code(report.errors, "STEP_ISOLATED"))
  assert_true(has_code(report.warnings, "EDGE_DUPLICATE"))
  let duplicate = find_issue(report.errors, "STEP_ID_DUPLICATE").unwrap()
  assert_eq(duplicate.field, Some("steps.2.id"))
  assert_eq(duplicate.message, "duplicate step id 's1'")
  let missing_to = find_issue_by_field(report.errors, "edges.3.to_step").unwrap()
  assert_eq(missing_to.code, "EDGE_ENDPOINT_NOT_FOUND")
  assert_eq(missing_to.message, "edge to_step 'ghost' does not exist")
  let missing_from = find_issue_by_field(report.errors, "edges.4.from_step").unwrap()
  assert_eq(missing_from.code, "EDGE_ENDPOINT_NOT_FOUND")
  assert_eq(missing_from.message, "edge from_step 'ghost2' does not exist")
  let self_loop = find_issue(report.errors, "EDGE_SELF_LOOP").unwrap()
  assert_eq(self_loop.field, Some("edges.5"))
  assert_eq(self_loop.message, "step 's1' cannot depend on itself")
  // Plan generation returns the same report as errors.
  let failed = v_expect_err(build_execution_plan(store, pipeline))
  assert_eq(failed, report)
}

///|
test "empty pipeline is invalid" {
  let store = validation_store()
  let pipeline = @shared.PipelineDefinition::new("empty", "Empty")
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "PIPELINE_EMPTY"))
  assert_eq(report.errors[0].field, Some("steps"))
}

///|
test "step id empty is reported" {
  let store = validation_store()
  let pipeline = @shared.PipelineDefinition::new("bad-id", "Bad id")
  let pipeline = { ..pipeline, steps: [step("  ", "text.trim", None)], }
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "STEP_ID_EMPTY"))
  let empty_issue = find_issue(report.errors, "STEP_ID_EMPTY").unwrap()
  assert_eq(empty_issue.field, Some("steps.0.id"))
  assert_eq(empty_issue.message, "step id must not be empty")
}

///|
test "operator resolution errors and deprecated warning" {
  let store = validation_store()
  let steps = [
    step("missing", "nope", None),
    step("version", "text.length", Some("9.9.9")),
    step("no_active", "draft.op", None),
    step("is_draft", "draft.op", Some("1.0.0")),
    step("old", "text.length", Some("0.9.0")),
    step("latest", "text.length", None),
  ]
  let edges = [
    @shared.StepEdge::new("missing", "version"),
    @shared.StepEdge::new("version", "no_active"),
    @shared.StepEdge::new("no_active", "is_draft"),
    @shared.StepEdge::new("is_draft", "old"),
    @shared.StepEdge::new("old", "latest"),
  ]
  let pipeline = {
    ..@shared.PipelineDefinition::new("ops", "Operators"),
    steps,
    edges,
  }
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "OPERATOR_NOT_FOUND"))
  assert_true(has_code(report.errors, "OPERATOR_VERSION_NOT_FOUND"))
  assert_true(has_code(report.errors, "OPERATOR_NO_ACTIVE_VERSION"))
  assert_true(has_code(report.errors, "OPERATOR_NOT_ACTIVE"))
  assert_true(has_code(report.warnings, "OPERATOR_DEPRECATED"))
  let not_active = find_issue(report.errors, "OPERATOR_NOT_ACTIVE").unwrap()
  assert_eq(not_active.step_id, Some("is_draft"))
  assert_eq(not_active.field, Some("operator_ref.version"))
  // A pipeline using only a deprecated version is valid with a warning.
  let deprecated = {
    ..@shared.PipelineDefinition::new("deprecated", "Deprecated"),
    steps: [step("old", "text.length", Some("0.9.0"))],
  }
  let old_report = validate_pipeline(store, deprecated)
  expect_valid(old_report)
  assert_true(has_code(old_report.warnings, "OPERATOR_DEPRECATED"))
  let plan = v_expect_ok(build_execution_plan(store, deprecated))
  assert_eq(plan.ordered_steps[0].operator_version, "0.9.0")
}

///|
test "parameter validation maps all error kinds and fills defaults" {
  let store = validation_store()
  let params = Map([
    ("count", @shared.ParamValue::IntValue(0)),
    ("mode", @shared.ParamValue::EnumValue("turbo")),
    ("ratio", @shared.ParamValue::FloatValue(2.0)),
    ("path", @shared.ParamValue::PathValue("  ")),
    ("flag", @shared.ParamValue::StringValue("not-bool")),
    ("extra", @shared.ParamValue::StringValue("x")),
  ])
  let invalid_step = { ..step("s", "rich.op", None), params, }
  let invalid_pipeline = {
    ..@shared.PipelineDefinition::new("params", "Params"),
    steps: [invalid_step],
  }
  let report = validate_pipeline(store, invalid_pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "PARAM_MISSING_REQUIRED"))
  assert_true(has_code(report.errors, "PARAM_UNKNOWN"))
  assert_true(has_code(report.errors, "PARAM_TYPE_MISMATCH"))
  assert_true(has_code(report.errors, "PARAM_ENUM_OUT_OF_RANGE"))
  assert_true(has_code(report.errors, "PARAM_RANGE_VIOLATION"))
  assert_true(has_code(report.errors, "PARAM_PATH_INVALID"))
  for issue in report.errors {
    assert_eq(issue.step_id, Some("s"))
    match issue.field {
      Some(field) => assert_true(field.has_prefix("params."))
      None => abort("param issue missing field")
    }
  }
  // Defaults are filled into the plan even when optional params are omitted.
  let valid_step = {
    ..step("s", "rich.op", None),
    params: Map([("text", @shared.ParamValue::StringValue("hello"))]),
  }
  let valid_pipeline = {
    ..@shared.PipelineDefinition::new("params-ok", "Params ok"),
    steps: [valid_step],
  }
  let plan = v_expect_ok(build_execution_plan(store, valid_pipeline))
  match plan.step_params.get("s") {
    Some(filled) => {
      assert_eq(
        filled.get("text"),
        Some(@shared.ParamValue::StringValue("hello")),
      )
      assert_eq(filled.get("count"), Some(@shared.ParamValue::IntValue(5)))
      assert_eq(filled.get("mode"), None)
    }
    None => abort("missing filled params")
  }
}

///|
test "data bindings resolve external and upstream inputs" {
  let store = validation_store()
  let a = {
    ..step("a", "text.trim", None),
    inputs: [@shared.DataRef::new("raw")],
    outputs: [@shared.DataRef::new("clean")],
  }
  let b = {
    ..step("b", "text.trim", None),
    inputs: [@shared.DataRef::new("clean")],
    outputs: [@shared.DataRef::new("derived")],
  }
  let c = {
    ..step("c", "text.trim", None),
    inputs: [@shared.DataRef::new("derived")],
  }
  let pipeline = {
    ..@shared.PipelineDefinition::new("data", "Data"),
    steps: [a, b, c],
    edges: [@shared.StepEdge::new("a", "b"), @shared.StepEdge::new("b", "c")],
  }
  let plan = v_expect_ok(build_execution_plan(store, pipeline))
  assert_eq(plan.data_bindings.length(), 3)
  assert_eq(plan.data_bindings[0].step_id, "a")
  assert_eq(plan.data_bindings[0].source_step, None)
  assert_eq(plan.data_bindings[1].step_id, "b")
  assert_eq(plan.data_bindings[1].source_step, Some("a"))
  assert_eq(plan.data_bindings[2].step_id, "c")
  assert_eq(plan.data_bindings[2].source_step, Some("b"))
}

///|
test "data contract errors and media type warning" {
  let store = validation_store()
  let typed_output = {
    ..@shared.DataRef::new("typed"),
    media_type: Some("text/plain"),
  }
  let typed_input = {
    ..@shared.DataRef::new("typed"),
    media_type: Some("application/json"),
  }
  let upstream = {
    ..step("upstream", "text.trim", None),
    outputs: [@shared.DataRef::new("x"), typed_output],
  }
  let consumer = {
    ..step("consumer", "text.trim", None),
    inputs: [@shared.DataRef::new("x"), typed_input],
    outputs: [@shared.DataRef::new("x")],
  }
  let weird = {
    ..step("weird", "text.trim", None),
    inputs: [@shared.DataRef::new("x")],
    outputs: [@shared.DataRef::new("  ")],
  }
  let pipeline = {
    ..@shared.PipelineDefinition::new("data-bad", "Data bad"),
    steps: [weird, upstream, consumer],
    edges: [
      @shared.StepEdge::new("weird", "upstream"),
      @shared.StepEdge::new("upstream", "consumer"),
    ],
  }
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "DATA_INPUT_NOT_UPSTREAM"))
  assert_true(has_code(report.errors, "DATA_OUTPUT_DUPLICATE"))
  assert_true(has_code(report.errors, "DATA_REF_EMPTY"))
  assert_true(has_code(report.warnings, "DATA_MEDIA_TYPE_MISMATCH"))
  let upstream_issue = find_issue(report.errors, "DATA_INPUT_NOT_UPSTREAM").unwrap()
  assert_eq(upstream_issue.step_id, Some("weird"))
  assert_eq(upstream_issue.field, Some("inputs.x"))
  let duplicate_issue = find_issue(report.errors, "DATA_OUTPUT_DUPLICATE").unwrap()
  assert_eq(duplicate_issue.step_id, Some("consumer"))
}

///|
test "capability requirements are checked against descriptor capabilities" {
  let store = validation_store()
  let need_gpu = {
    ..step("gpu", "text.trim", None),
    required_capabilities: Some(@shared.Capabilities::new(true, true)),
  }
  let need_cpu = {
    ..step("cpu", "gpu.op", None),
    required_capabilities: Some(@shared.Capabilities::new(true, false)),
  }
  let pipeline = {
    ..@shared.PipelineDefinition::new("caps", "Capabilities"),
    steps: [need_gpu, need_cpu],
    edges: [@shared.StepEdge::new("gpu", "cpu")],
  }
  let report = validate_pipeline(store, pipeline)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "CAPABILITY_GPU_UNSUPPORTED"))
  assert_true(has_code(report.errors, "CAPABILITY_CPU_UNSUPPORTED"))
  let gpu_issue = find_issue(report.errors, "CAPABILITY_GPU_UNSUPPORTED").unwrap()
  assert_eq(gpu_issue.step_id, Some("gpu"))
  assert_eq(gpu_issue.field, Some("required_capabilities.gpu"))
}

///|
test "isolated steps are configurable and single step is valid" {
  let store = validation_store()
  let a = step("a", "text.trim", None)
  let b = step("b", "text.trim", None)
  let two_steps = {
    ..@shared.PipelineDefinition::new("isolated", "Isolated"),
    steps: [a, b],
  }
  let report = validate_pipeline(store, two_steps)
  assert_true(!report.valid)
  assert_true(has_code(report.errors, "STEP_ISOLATED"))
  let relaxed = validate_pipeline_with_options(store, two_steps, {
    allow_isolated_steps: true,
  })
  expect_valid(relaxed)
  let relaxed_plan = v_expect_ok(
    build_execution_plan_with_options(store, two_steps, {
      allow_isolated_steps: true,
    }),
  )
  assert_eq(relaxed_plan.ordered_steps.length(), 2)
  assert_eq(relaxed_plan.ordered_steps[0].step_id, "a")
  assert_eq(relaxed_plan.ordered_steps[1].step_id, "b")
  let single = {
    ..@shared.PipelineDefinition::new("single", "Single"),
    steps: [step("only", "text.trim", None)],
  }
  let single_report = validate_pipeline(store, single)
  expect_valid(single_report)
  let single_plan = v_expect_ok(build_execution_plan(store, single))
  assert_eq(single_plan.ordered_steps[0].step_id, "only")
}

///|
test "validation flags empty operator id and empty input name" {
  let store = validation_store()
  let empty_op = step("s", "", Some("1.0.0"))
  let op_pipeline = {
    ..@shared.PipelineDefinition::new("p1", "Empty operator"),
    steps: [empty_op],
  }
  let op_report = validate_pipeline(store, op_pipeline)
  assert_true(!op_report.valid)
  assert_true(has_code(op_report.errors, "OPERATOR_NOT_FOUND"))
  let bad_input = {
    ..step("s", "text.length", Some("1.0.0")),
    inputs: [@shared.DataRef::new("")],
  }
  let in_pipeline = {
    ..@shared.PipelineDefinition::new("p2", "Empty input"),
    steps: [bad_input],
  }
  let in_report = validate_pipeline(store, in_pipeline)
  assert_true(!in_report.valid)
  assert_true(has_code(in_report.errors, "DATA_REF_EMPTY"))
}

///|
test "validation graph helpers handle missing ancestor and param entries" {
  assert_eq(collect_ancestors("s", Map([])), [])
  assert_eq(collect_ancestors("s", Map([("s", ["a"])])), ["a"])

  let ctx = ValidationContext::new()
  let step_spec = {
    ..@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
    inputs: [@shared.DataRef::new("upstream")],
  }
  let producers : Map[String, Array[(String, @shared.DataRef)]] = Map([
    ("upstream", [("a", @shared.DataRef::new("upstream"))]),
  ])
  validate_step_inputs(step_spec, producers, Map([]), ctx)
  assert_eq(ctx.errors.length(), 1)
  assert_eq(ctx.errors[0].code, "DATA_INPUT_NOT_UPSTREAM")

  let resolved = ValidationContext::new()
  resolved.resolved.set(
    "s",
    text_length_descriptor("1.0.0", @shared.OperatorStatus::Active),
  )
  let pipeline = @shared.PipelineDefinition::linear("p", "P", [step_spec])
  let planned = build_plan_from_context(pipeline, ["s"], ["s"], resolved)
  match planned {
    Some(plan) => {
      assert_eq(plan.ordered_steps.length(), 1)
      assert_eq(plan.step_params.get("s"), Some(Map([])))
    }
    None => abort("expected a plan for resolved step")
  }
}

///|
test "execution plan parallel groups follow topological levels" {
  let store = validation_store()
  // Diamond a -> {b, c} -> d with shuffled declaration order.
  let diamond = {
    ..@shared.PipelineDefinition::new("diamond", "Diamond"),
    steps: [
      step("d", "text.trim", None),
      step("b", "text.trim", None),
      step("c", "text.trim", None),
      step("a", "text.trim", None),
    ],
    edges: [
      @shared.StepEdge::new("a", "b"),
      @shared.StepEdge::new("a", "c"),
      @shared.StepEdge::new("b", "d"),
      @shared.StepEdge::new("c", "d"),
    ],
  }
  let diamond_plan = v_expect_ok(build_execution_plan(store, diamond))
  assert_eq(diamond_plan.parallel_groups, [["a"], ["b", "c"], ["d"]])
  // Deterministic across rebuilds.
  let diamond_again = v_expect_ok(build_execution_plan(store, diamond))
  assert_eq(diamond_again, diamond_plan)
  // Linear chain: one step per level.
  let linear = {
    ..@shared.PipelineDefinition::new("linear", "Linear"),
    steps: [step("trim", "text.trim", None), step("length", "text.trim", None)],
    edges: [@shared.StepEdge::new("trim", "length")],
  }
  let linear_plan = v_expect_ok(build_execution_plan(store, linear))
  assert_eq(linear_plan.parallel_groups, [["trim"], ["length"]])
  // Wide fan-out a -> {b, c, d}: second level holds all independent steps.
  let wide = {
    ..@shared.PipelineDefinition::new("wide", "Wide"),
    steps: [
      step("a", "text.trim", None),
      step("b", "text.trim", None),
      step("c", "text.trim", None),
      step("d", "text.trim", None),
    ],
    edges: [
      @shared.StepEdge::new("a", "b"),
      @shared.StepEdge::new("a", "c"),
      @shared.StepEdge::new("a", "d"),
    ],
  }
  let wide_plan = v_expect_ok(build_execution_plan(store, wide))
  assert_eq(wide_plan.parallel_groups, [["a"], ["b", "c", "d"]])
  // Two disconnected chains a->b and x->y: levels merge components.
  let components = {
    ..@shared.PipelineDefinition::new("components", "Components"),
    steps: [
      step("a", "text.trim", None),
      step("b", "text.trim", None),
      step("x", "text.trim", None),
      step("y", "text.trim", None),
    ],
    edges: [@shared.StepEdge::new("a", "b"), @shared.StepEdge::new("x", "y")],
  }
  let components_plan = v_expect_ok(build_execution_plan(store, components))
  assert_eq(components_plan.parallel_groups, [["a", "x"], ["b", "y"]])
  // Isolated steps (allowed via options) all land in level 0.
  let isolated = {
    ..@shared.PipelineDefinition::new("isolated", "Isolated"),
    steps: [step("a", "text.trim", None), step("b", "text.trim", None)],
  }
  let isolated_plan = v_expect_ok(
    build_execution_plan_with_options(store, isolated, {
      allow_isolated_steps: true,
    }),
  )
  assert_eq(isolated_plan.parallel_groups, [["a", "b"]])
  // Single step.
  let single = {
    ..@shared.PipelineDefinition::new("single", "Single"),
    steps: [step("only", "text.trim", None)],
  }
  let single_plan = v_expect_ok(build_execution_plan(store, single))
  assert_eq(single_plan.parallel_groups, [["only"]])
}

///|
test "compute_parallel_groups handles empty and missing parents" {
  assert_eq(compute_parallel_groups([], Map([])), [])
  // Unknown parents (not in topo) are ignored defensively.
  let groups = compute_parallel_groups(["s"], Map([("s", ["ghost"])]))
  assert_eq(groups, [["s"]])
}
