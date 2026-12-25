///|
fn cm_linear_pipeline(
  id : String,
  ops : Array[String],
) -> @shared.PipelineDefinition {
  let steps : Array[@shared.StepSpec] = []
  for index, op in ops {
    let step = @shared.StepSpec::new("s\{index}", @shared.OperatorRef::new(op))
    steps.push(step)
  }
  @shared.PipelineDefinition::linear(id, id, steps)
}

///|
fn cm_mine(
  pipelines : Array[@shared.PipelineDefinition],
  query : @shared.CompositionQuery,
) -> @shared.CompositionReport {
  match @shared.mine_compositions(pipelines, query) {
    Ok(report) => report
    Err(error) => abort("mine_compositions failed: \{error.message}")
  }
}

///|
fn cm_query(
  min_support : Int32,
  max_pattern_length : Int32,
  max_results : Int32,
) -> @shared.CompositionQuery {
  @shared.CompositionQuery::new(min_support, max_pattern_length, max_results)
}

///|
test "composition query defaults and validation" {
  let defaults = @shared.CompositionQuery::default()
  assert_eq(defaults.min_support, 1)
  assert_eq(defaults.max_pattern_length, 3)
  assert_eq(defaults.max_results, 20)
  assert_eq(@shared.COMPOSITION_MIN_SUPPORT_DEFAULT, defaults.min_support)
  assert_eq(
    @shared.COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT,
    defaults.max_pattern_length,
  )
  assert_eq(@shared.COMPOSITION_MAX_RESULTS_DEFAULT, defaults.max_results)
  assert_true(@shared.validate_composition_query(defaults) is Ok(_))
  let invalid : Array[(@shared.CompositionQuery, String)] = [
    (cm_query(0, 3, 20), "min_support must be between 1 and 1000"),
    (cm_query(1001, 3, 20), "min_support must be between 1 and 1000"),
    (cm_query(1, 1, 20), "max_pattern_length must be between 2 and 4"),
    (cm_query(1, 5, 20), "max_pattern_length must be between 2 and 4"),
    (cm_query(1, 3, 0), "max_results must be between 1 and 200"),
    (cm_query(1, 3, 201), "max_results must be between 1 and 200"),
  ]
  for entry in invalid {
    match @shared.validate_composition_query(entry.0) {
      Ok(_) => abort("expected validation error for \{entry.1}")
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains(entry.1))
      }
    }
  }
  match @shared.mine_compositions([], cm_query(0, 3, 20)) {
    Ok(_) => abort("expected mine_compositions to reject invalid query")
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
  }
}

///|
test "composition mining on empty data returns empty report" {
  let query = @shared.CompositionQuery::default()
  let report = cm_mine([], query)
  assert_eq(report.pipelines_analyzed, 0)
  assert_eq(report.total_patterns, 0)
  assert_eq(report.truncated, false)
  assert_eq(report.min_support, 1)
  assert_eq(report.max_pattern_length, 3)
  assert_eq(report.max_results, 20)
  assert_eq(report.recommendations.length(), 0)
}

///|
test "composition mining linear chains accumulates support and occurrences" {
  let pipelines = [
    cm_linear_pipeline("p1", ["a", "b", "c"]),
    cm_linear_pipeline("p2", ["a", "b"]),
    cm_linear_pipeline("p3", ["b", "c"]),
  ]
  let report = cm_mine(pipelines, @shared.CompositionQuery::default())
  assert_eq(report.pipelines_analyzed, 3)
  assert_eq(report.total_patterns, 3)
  assert_eq(report.truncated, false)
  assert_eq(report.recommendations.length(), 3)
  let first = report.recommendations[0]
  assert_eq(first.operators, ["a", "b"])
  assert_eq(first.support, 2)
  assert_eq(first.occurrences, 2)
  assert_eq(first.pipeline_ids, ["p1", "p2"])
  let second = report.recommendations[1]
  assert_eq(second.operators, ["b", "c"])
  assert_eq(second.support, 2)
  assert_eq(second.occurrences, 2)
  assert_eq(second.pipeline_ids, ["p1", "p3"])
  let third = report.recommendations[2]
  assert_eq(third.operators, ["a", "b", "c"])
  assert_eq(third.support, 1)
  assert_eq(third.occurrences, 1)
  assert_eq(third.pipeline_ids, ["p1"])
}

///|
test "composition mining counts repeats within one pipeline once for support" {
  let pipelines = [cm_linear_pipeline("p1", ["a", "b", "a", "b"])]
  let report = cm_mine(pipelines, cm_query(1, 2, 20))
  assert_eq(report.pipelines_analyzed, 1)
  assert_eq(report.total_patterns, 2)
  let first = report.recommendations[0]
  assert_eq(first.operators, ["a", "b"])
  assert_eq(first.support, 1)
  assert_eq(first.occurrences, 2)
  assert_eq(first.pipeline_ids, ["p1"])
  let second = report.recommendations[1]
  assert_eq(second.operators, ["b", "a"])
  assert_eq(second.support, 1)
  assert_eq(second.occurrences, 1)
  assert_eq(second.pipeline_ids, ["p1"])
}

///|
test "composition mining diamond DAG counts each directed path" {
  let steps : Array[@shared.StepSpec] = [
    @shared.StepSpec::new("s1", @shared.OperatorRef::new("a")),
    @shared.StepSpec::new("s2", @shared.OperatorRef::new("b")),
    @shared.StepSpec::new("s3", @shared.OperatorRef::new("b")),
    @shared.StepSpec::new("s4", @shared.OperatorRef::new("c")),
  ]
  let edges : Array[@shared.StepEdge] = [
    @shared.StepEdge::new("s1", "s2"),
    @shared.StepEdge::new("s1", "s3"),
    @shared.StepEdge::new("s2", "s4"),
    @shared.StepEdge::new("s3", "s4"),
  ]
  let base = @shared.PipelineDefinition::new("diamond", "Diamond")
  let diamond : @shared.PipelineDefinition = { ..base, steps, edges, }
  let report = cm_mine([diamond], @shared.CompositionQuery::default())
  assert_eq(report.pipelines_analyzed, 1)
  assert_eq(report.total_patterns, 3)
  assert_eq(report.recommendations.length(), 3)
  // All three patterns have support=1, occurrences=2; longer length wins first.
  let first = report.recommendations[0]
  assert_eq(first.operators, ["a", "b", "c"])
  assert_eq(first.support, 1)
  assert_eq(first.occurrences, 2)
  let second = report.recommendations[1]
  assert_eq(second.operators, ["a", "b"])
  assert_eq(second.occurrences, 2)
  let third = report.recommendations[2]
  assert_eq(third.operators, ["b", "c"])
  assert_eq(third.occurrences, 2)
}

///|
test "composition mining min_support filters and max_results truncates" {
  let pipelines = [
    cm_linear_pipeline("p1", ["a", "b", "c", "d"]),
    cm_linear_pipeline("p2", ["a", "b"]),
  ]
  let query = cm_query(1, 2, 2)
  let report = cm_mine(pipelines, query)
  assert_eq(report.total_patterns, 3)
  assert_eq(report.truncated, true)
  assert_eq(report.recommendations.length(), 2)
  assert_eq(report.recommendations[0].operators, ["a", "b"])
  assert_eq(report.recommendations[0].support, 2)
  assert_eq(report.recommendations[0].occurrences, 2)
  assert_eq(report.recommendations[0].pipeline_ids, ["p1", "p2"])
  assert_eq(report.recommendations[1].operators, ["b", "c"])
  assert_eq(report.recommendations[1].support, 1)
  let filtered = cm_mine(pipelines, cm_query(2, 2, 2))
  assert_eq(filtered.total_patterns, 1)
  assert_eq(filtered.truncated, false)
  assert_eq(filtered.recommendations.length(), 1)
  assert_eq(filtered.recommendations[0].operators, ["a", "b"])
  let none = cm_mine(pipelines, cm_query(3, 2, 2))
  assert_eq(none.total_patterns, 0)
  assert_eq(none.truncated, false)
  assert_eq(none.recommendations.length(), 0)
}

///|
test "composition mining ranking uses full deterministic tie-break order" {
  let pipelines = [
    cm_linear_pipeline("p1", ["p", "q", "r"]),
    cm_linear_pipeline("p2", ["a", "c"]),
  ]
  let report = cm_mine(pipelines, cm_query(1, 3, 20))
  assert_eq(report.total_patterns, 4)
  let ordered : Array[String] = []
  for rec in report.recommendations {
    ordered.push(rec.operators.join(">"))
  }
  assert_eq(ordered, ["p>q>r", "a>c", "p>q", "q>r"])
}

///|
test "composition mining is independent of pipeline input order" {
  let pipelines = [
    cm_linear_pipeline("p-b", ["a", "b"]),
    cm_linear_pipeline("p-a", ["a", "b", "c"]),
    cm_linear_pipeline("p-c", ["b", "c"]),
  ]
  let reversed = [
    cm_linear_pipeline("p-c", ["b", "c"]),
    cm_linear_pipeline("p-a", ["a", "b", "c"]),
    cm_linear_pipeline("p-b", ["a", "b"]),
  ]
  let query = @shared.CompositionQuery::default()
  let forward_report = cm_mine(pipelines, query)
  let reversed_report = cm_mine(reversed, query)
  assert_eq(
    forward_report.to_json().stringify(),
    reversed_report.to_json().stringify(),
  )
  assert_eq(forward_report.recommendations[0].pipeline_ids, ["p-a", "p-b"])
}

///|
test "composition mining tolerates cycles duplicate edges and missing steps" {
  let steps : Array[@shared.StepSpec] = [
    @shared.StepSpec::new("s1", @shared.OperatorRef::new("a")),
    @shared.StepSpec::new("s2", @shared.OperatorRef::new("b")),
    @shared.StepSpec::new("s3", @shared.OperatorRef::new("c")),
  ]
  let edges : Array[@shared.StepEdge] = [
    @shared.StepEdge::new("s1", "s2"),
    @shared.StepEdge::new("s2", "s1"),
    @shared.StepEdge::new("s1", "s1"),
    @shared.StepEdge::new("s1", "s2"),
    @shared.StepEdge::new("s2", "s3"),
    @shared.StepEdge::new("s1", "ghost"),
  ]
  let base = @shared.PipelineDefinition::new("weird", "Weird")
  let weird : @shared.PipelineDefinition = { ..base, steps, edges, }
  let report = cm_mine([weird], cm_query(1, 3, 20))
  let ordered : Array[String] = []
  for rec in report.recommendations {
    ordered.push(rec.operators.join(">"))
    assert_eq(rec.support, 1)
    assert_eq(rec.occurrences, 1)
  }
  assert_eq(ordered, ["a>b>c", "a>b", "b>a", "b>c"])
  assert_eq(report.pipelines_analyzed, 1)
}

///|
test "composition mining ignores operator versions and params" {
  let steps : Array[@shared.StepSpec] = []
  let first = @shared.StepSpec::new(
    "first",
    @shared.OperatorRef::with_version("op.a", "1.0.0"),
  )
  let second = @shared.StepSpec::new(
    "second",
    @shared.OperatorRef::with_version("op.b", "2.0.0"),
  )
  steps.push(first)
  steps.push(second)
  let pipeline = @shared.PipelineDefinition::linear(
    "versioned", "Versioned", steps,
  )
  let report = cm_mine([pipeline], cm_query(1, 2, 20))
  assert_eq(report.recommendations.length(), 1)
  assert_eq(report.recommendations[0].operators, ["op.a", "op.b"])
}

///|
test "composition mining single step pipelines produce no patterns" {
  let pipelines = [
    cm_linear_pipeline("solo", ["only"]),
    cm_linear_pipeline("nope", []),
  ]
  let report = cm_mine(pipelines, @shared.CompositionQuery::default())
  assert_eq(report.pipelines_analyzed, 2)
  assert_eq(report.total_patterns, 0)
  assert_eq(report.recommendations.length(), 0)
}

///|
test "composition mining keeps distinct operator sequences separate" {
  let report = cm_mine(
    [cm_linear_pipeline("collide", ["a", "bc", "ab", "c"])],
    cm_query(1, 2, 20),
  )
  assert_eq(report.total_patterns, 3)
  let ordered : Array[String] = []
  for rec in report.recommendations {
    ordered.push(rec.operators.join(">"))
  }
  assert_eq(ordered, ["a>bc", "ab>c", "bc>ab"])
}

///|
test "composition report JSON round trip" {
  let pipelines = [
    cm_linear_pipeline("p1", ["a", "b"]),
    cm_linear_pipeline("p2", ["a", "b"]),
  ]
  let report = cm_mine(pipelines, @shared.CompositionQuery::default())
  let parsed : @shared.CompositionReport = @json.from_json(
    @json.parse(report.to_json().stringify()),
  )
  assert_eq(parsed, report)
  let query = cm_query(2, 4, 5)
  let query_parsed : @shared.CompositionQuery = @json.from_json(
    @json.parse(query.to_json().stringify()),
  )
  assert_eq(query_parsed, query)
}
