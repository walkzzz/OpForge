///|
test "Validation models JSON roundtrip" {
  let issue = @shared.ValidationIssue::new(
    "PARAM_RANGE_VIOLATION",
    Some("count"),
    Some("params.max_chars"),
    "value 0 is below minimum 1",
    @shared.ValidationSeverity::Error,
  )
  let warning = @shared.ValidationIssue::new(
    "OPERATOR_DEPRECATED",
    Some("clean"),
    Some("operator_ref.version"),
    "operator is deprecated",
    @shared.ValidationSeverity::Warning,
  )
  let report = @shared.ValidationReport::new([issue], [warning])
  assert_true(!report.valid)
  let parsed_report : @shared.ValidationReport = @json.from_json(
    @json.parse(report.to_json().stringify()),
  )
  assert_eq(parsed_report, report)
  assert_eq(parsed_report.errors.length(), 1)
  assert_eq(parsed_report.warnings.length(), 1)
  assert_eq(parsed_report.errors[0].severity, @shared.ValidationSeverity::Error)
  // Optional fields are omitted when None and decode back to None.
  let simple = @shared.ValidationIssue::new(
    "DAG_CYCLE",
    None,
    None,
    "cycle detected",
    @shared.ValidationSeverity::Error,
  )
  let text = simple.to_json().stringify()
  assert_true(!text.contains("step_id"))
  assert_true(!text.contains("field"))
  let parsed_simple : @shared.ValidationIssue = @json.from_json(
    @json.parse(text),
  )
  assert_eq(parsed_simple, simple)
  // Invalid severity / missing required field fail decoding.
  let bad : @shared.ValidationIssue? = Some(
    @json.from_json(
      @json.parse("{\"code\":\"X\",\"message\":\"m\",\"severity\":\"Fatal\"}"),
    ),
  ) catch {
    _ => None
  }
  assert_eq(bad, None)
  let missing : @shared.ValidationReport? = Some(
    @json.from_json(@json.parse("{\"valid\":true}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
}

///|
test "ExecutionPlan JSON roundtrip" {
  let plan = @shared.ExecutionPlan::new(
    "pipeline-1",
    [
      @shared.PlannedStep::new(
        "clean",
        "text.trim",
        "1.0.0",
        @shared.RuntimeKind::Builtin,
      ),
    ],
    Map([("clean", Map([("max_chars", @shared.ParamValue::IntValue(100))]))]),
    [@shared.DataBinding::new("clean", "raw_text", None)],
  )
  let parsed : @shared.ExecutionPlan = @json.from_json(
    @json.parse(plan.to_json().stringify()),
  )
  assert_eq(parsed, plan)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(parsed.ordered_steps[0].runtime_kind, @shared.RuntimeKind::Builtin)
  assert_eq(parsed.data_bindings[0].source_step, None)
  let missing : @shared.ExecutionPlan? = Some(
    @json.from_json(@json.parse("{\"pipeline_id\":\"p\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
}

///|
test "ExecutionPlan parallel groups default and roundtrip" {
  let steps = [
    @shared.PlannedStep::new(
      "a",
      "text.trim",
      "1.0.0",
      @shared.RuntimeKind::Builtin,
    ),
    @shared.PlannedStep::new(
      "b",
      "text.trim",
      "1.0.0",
      @shared.RuntimeKind::Builtin,
    ),
    @shared.PlannedStep::new(
      "c",
      "text.length",
      "1.0.0",
      @shared.RuntimeKind::Builtin,
    ),
  ]
  let plan = @shared.ExecutionPlan::new("p", steps, Map([]), [])
  // Default is a conservative sequential grouping: one step per group,
  // in ordered_steps order.
  assert_eq(plan.parallel_groups, [["a"], ["b"], ["c"]])
  let grouped : @shared.ExecutionPlan = {
    ..plan,
    parallel_groups: [["a", "b"], ["c"]],
  }
  let parsed : @shared.ExecutionPlan = @json.from_json(
    @json.parse(grouped.to_json().stringify()),
  )
  assert_eq(parsed, grouped)
  assert_eq(parsed.parallel_groups, [["a", "b"], ["c"]])
  // An empty plan has no groups.
  let empty = @shared.ExecutionPlan::new("e", [], Map([]), [])
  assert_eq(empty.parallel_groups, [])
}
