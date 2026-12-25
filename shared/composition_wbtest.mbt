///|
test "composition lex_compare_strings handles prefixes and differing bytes" {
  assert_eq(lex_compare_strings("abc", "abc"), 0)
  assert_eq(lex_compare_strings("abc", "abd"), -1)
  assert_eq(lex_compare_strings("abd", "abc"), 1)
  assert_eq(lex_compare_strings("ab", "abc"), -1)
  assert_eq(lex_compare_strings("abc", "ab"), 1)
  assert_eq(lex_compare_strings("Z", "a"), -1)
  assert_eq(lex_compare_strings("", "a"), -1)
  assert_eq(lex_compare_strings("", ""), 0)
}

///|
test "composition compare_operator_sequences compares elementwise then length" {
  assert_eq(compare_operator_sequences(["a", "b"], ["a", "b"]), 0)
  assert_eq(compare_operator_sequences(["a", "b"], ["a", "c"]), -1)
  assert_eq(compare_operator_sequences(["b"], ["a", "z"]), 1)
  assert_eq(compare_operator_sequences(["a"], ["a", "b"]), -1)
  assert_eq(compare_operator_sequences(["a", "b"], ["a"]), 1)
  assert_eq(compare_operator_sequences([], []), 0)
}

///|
test "composition pattern key separates operator boundaries" {
  assert_eq(composition_pattern_key(["a", "b"]), "a\u{1F}b")
  assert_true(
    composition_pattern_key(["a", "bc"]) != composition_pattern_key(["ab", "c"]),
  )
  assert_eq(
    composition_pattern_key(["a", "b"]),
    composition_pattern_key(["a", "b"]),
  )
}

///|
test "composition unique_sorted_strings dedupes and sorts" {
  assert_eq(unique_sorted_strings(["b", "a", "b", "c", "a"]), ["a", "b", "c"])
  assert_eq(unique_sorted_strings([]), [])
  assert_eq(unique_sorted_strings(["z"]), ["z"])
}

///|
test "composition compare_recommendations covers every tie-break level" {
  let base : CompositionRecommendation = {
    operators: ["a", "b"],
    support: 2,
    occurrences: 3,
    pipeline_ids: ["p1"],
  }
  let higher_support = { ..base, support: 3, }
  let higher_occurrences = { ..base, occurrences: 4, }
  let longer = { ..base, operators: ["a", "b", "c"], }
  let lex_earlier = { ..base, operators: ["a", "a"], }
  let lex_later = { ..base, operators: ["a", "c"], }
  assert_true(compare_recommendations(higher_support, base) < 0)
  assert_true(compare_recommendations(base, higher_occurrences) > 0)
  assert_true(compare_recommendations(longer, base) < 0)
  assert_true(compare_recommendations(lex_earlier, lex_later) < 0)
  assert_true(compare_recommendations(lex_later, lex_earlier) > 0)
  assert_eq(compare_recommendations(base, base), 0)
}

///|
test "composition adjacency ignores unknown endpoints and dedupes edges" {
  let steps : Array[StepSpec] = [
    StepSpec::new("s1", OperatorRef::new("a")),
    StepSpec::new("s2", OperatorRef::new("b")),
  ]
  let edges : Array[StepEdge] = [
    StepEdge::new("s1", "s2"),
    StepEdge::new("s1", "s2"),
    StepEdge::new("s1", "ghost"),
    StepEdge::new("ghost", "s2"),
  ]
  let base = PipelineDefinition::new("p", "P")
  let pipeline : PipelineDefinition = { ..base, steps, edges, }
  let step_ops = build_step_ops(pipeline)
  let adjacency = build_adjacency(pipeline, step_ops)
  assert_eq(adjacency.get("s1"), Some(["s2"]))
  assert_eq(adjacency.get("ghost"), None)
}

///|
test "composition collect_path_patterns stops at max_len and avoids cycles" {
  let steps : Array[StepSpec] = [
    StepSpec::new("s1", OperatorRef::new("a")),
    StepSpec::new("s2", OperatorRef::new("b")),
    StepSpec::new("s3", OperatorRef::new("c")),
  ]
  let edges : Array[StepEdge] = [
    StepEdge::new("s1", "s2"),
    StepEdge::new("s2", "s3"),
    StepEdge::new("s3", "s2"),
  ]
  let base = PipelineDefinition::new("p", "P")
  let pipeline : PipelineDefinition = { ..base, steps, edges, }
  let step_ops = build_step_ops(pipeline)
  let adjacency = build_adjacency(pipeline, step_ops)
  let visited : Map[String, Bool] = Map([("s1", true)])
  let path : Array[String] = ["a"]
  let patterns : Array[Array[String]] = []
  collect_path_patterns(adjacency, step_ops, "s1", 3, visited, path, patterns)
  assert_eq(patterns, [["a", "b"], ["a", "b", "c"]])
  assert_eq(path, ["a"])
  assert_eq(visited.get("s2"), Some(false))
}
