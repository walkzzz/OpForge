///|
fn wf_text_operator() -> @shared.OperatorDescriptor {
  let base = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
  )
  let text_param = {
    ..@shared.ParamSpec::new(
      "text",
      @shared.ParamType::String,
      true,
      "Input text",
    ),
  }
  {
    ..base,
    category: "text",
    description: "Count characters in text",
    tags: ["text", "basic"],
    params: [text_param],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn wf_count_operator() -> @shared.OperatorDescriptor {
  let base = @shared.OperatorDescriptor::new(
    "text.count", "Word Count", "1.0.0",
  )
  let text_param = @shared.ParamSpec::new(
    "text",
    @shared.ParamType::String,
    true,
    "Input text",
  )
  {
    ..base,
    category: "text",
    description: "Count words in text",
    tags: ["text", "words"],
    params: [text_param],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn wf_linear_pipeline(
  id : String,
  operators : Array[String],
) -> @shared.PipelineDefinition {
  let steps : Array[@shared.StepSpec] = []
  for index, op in operators {
    steps.push(@shared.StepSpec::new("s\{index}", @shared.OperatorRef::new(op)))
  }
  @shared.PipelineDefinition::linear(id, id, steps)
}

///|
test "workflow suggestion validates request bounds" {
  let empty : @shared.PipelineSuggestionRequest = {
    target: "   ",
    pipeline_id: None,
    name: None,
    max_operators: None,
    max_evidence: None,
  }
  assert_true(@shared.validate_pipeline_suggestion_request(empty) is Err(_))
  let bad_ops : @shared.PipelineSuggestionRequest = {
    ..empty,
    target: "count characters",
    max_operators: Some(5),
  }
  assert_true(@shared.validate_pipeline_suggestion_request(bad_ops) is Err(_))
  let bad_evidence : @shared.PipelineSuggestionRequest = {
    ..empty,
    target: "count characters",
    max_evidence: Some(0),
  }
  assert_true(
    @shared.validate_pipeline_suggestion_request(bad_evidence) is Err(_),
  )
  let bad_id : @shared.PipelineSuggestionRequest = {
    ..empty,
    target: "count characters",
    pipeline_id: Some("../bad"),
  }
  assert_true(@shared.validate_pipeline_suggestion_request(bad_id) is Err(_))
  let good : @shared.PipelineSuggestionRequest = {
    ..empty,
    target: "count characters",
    pipeline_id: Some("draft-1"),
  }
  assert_true(@shared.validate_pipeline_suggestion_request(good) is Ok(_))
}

///|
test "workflow suggestion selects matching operator and drafts params" {
  let operators = [wf_text_operator(), wf_count_operator()]
  let pipelines = [wf_linear_pipeline("p1", ["text.length"])]
  let hits : Array[@shared.KnowledgeSearchHit] = [
    {
      document_id: "kb-1",
      title: "Text docs",
      source: "docs/text.md",
      chunk_index: 0,
      score: 3.0,
      snippet: "Text length counts characters.",
    },
  ]
  let request : @shared.PipelineSuggestionRequest = {
    target: "character length",
    pipeline_id: Some("draft-text"),
    name: None,
    max_operators: Some(2),
    max_evidence: Some(3),
  }
  let suggestion = match
    @shared.suggest_pipeline(operators, pipelines, hits, request) {
    Ok(value) => value
    Err(error) => abort("suggest failed: \{error.message}")
  }
  assert_eq(suggestion.pipeline.id, "draft-text")
  assert_eq(suggestion.selected_operators, ["text.length"])
  assert_eq(suggestion.pipeline.steps.length(), 1)
  let step = suggestion.pipeline.steps[0]
  assert_eq(step.id, "step_1")
  assert_eq(step.outputs.length(), 1)
  assert_eq(step.outputs[0].name, "step_1_output")
  assert_eq(
    step.operator_ref,
    @shared.OperatorRef::with_version("text.length", "1.0.0"),
  )
  assert_true(
    step.params.get("text")
    is Some(@shared.ParamValue::StringValue("character length")),
  )
  assert_eq(suggestion.operator_evidence[0].operator_id, "text.length")
  assert_eq(suggestion.knowledge_evidence.length(), 1)
  assert_eq(suggestion.warnings.length(), 1)
  assert_true(suggestion.warnings[0].contains("no composition"))
}

///|
test "workflow suggestion uses selected composition evidence" {
  let operators = [wf_text_operator(), wf_count_operator()]
  let pipelines = [
    wf_linear_pipeline("p1", ["text.count", "text.length"]),
    wf_linear_pipeline("p2", ["text.count", "text.length"]),
  ]
  let request : @shared.PipelineSuggestionRequest = {
    target: "count text characters and words",
    pipeline_id: None,
    name: Some("Draft chain"),
    max_operators: Some(3),
    max_evidence: Some(5),
  }
  let suggestion = match
    @shared.suggest_pipeline(operators, pipelines, [], request) {
    Ok(value) => value
    Err(error) => abort("suggest failed: \{error.message}")
  }
  assert_eq(suggestion.pipeline.name, "Draft chain")
  assert_eq(suggestion.selected_operators, ["text.count", "text.length"])
  assert_eq(suggestion.pipeline.steps.length(), 2)
  assert_eq(suggestion.pipeline.edges.length(), 1)
  assert_eq(suggestion.composition_evidence[0].selected, true)
  assert_eq(suggestion.composition_evidence[0].support, 2)
  assert_eq(suggestion.pipeline.steps[0].id, "step_1")
  assert_eq(suggestion.pipeline.steps[1].id, "step_2")
}

///|
test "workflow suggestion rejects inactive and unmatched operators" {
  let inactive : @shared.OperatorDescriptor = {
    ..wf_text_operator(),
    status: @shared.OperatorStatus::Draft,
  }
  let request : @shared.PipelineSuggestionRequest = {
    target: "count characters",
    pipeline_id: None,
    name: None,
    max_operators: None,
    max_evidence: None,
  }
  match @shared.suggest_pipeline([inactive], [], [], request) {
    Err(error) => assert_true(error.message.contains("no active operator"))
    Ok(_) => assert_true(false)
  }
  let empty_enum = {
    ..wf_text_operator(),
    id: "text.enum",
    params: [
      @shared.ParamSpec::new(
        "mode",
        @shared.ParamType::Enum([]),
        true,
        "empty enum",
      ),
    ],
  }
  match @shared.suggest_pipeline([empty_enum], [], [], request) {
    Err(error) => assert_true(error.message.contains("no active operator"))
    Ok(_) => assert_true(false)
  }
}

///|
test "workflow suggestion synthesizes all parameter types" {
  let params : Array[@shared.ParamSpec] = [
    {
      ..@shared.ParamSpec::new("n", @shared.ParamType::Int, true, "n"),
      min_value: Some(1.5),
      max_value: Some(4.0),
    },
    {
      ..@shared.ParamSpec::new("ratio", @shared.ParamType::Float, true, "ratio"),
      min_value: Some(0.5),
      max_value: Some(2.0),
    },
    @shared.ParamSpec::new("flag", @shared.ParamType::Bool, true, "flag"),
    @shared.ParamSpec::new("path", @shared.ParamType::Path, true, "path"),
    @shared.ParamSpec::new("config", @shared.ParamType::Json, true, "config"),
    @shared.ParamSpec::new(
      "mode",
      @shared.ParamType::Enum(["first", "second"]),
      true,
      "mode",
    ),
  ]
  let base = @shared.OperatorDescriptor::new(
    "alpha.bundle", "Alpha Bundle", "1.0.0",
  )
  let descriptor = {
    ..base,
    category: "alpha",
    description: "alpha bundle",
    tags: ["alpha"],
    params,
    status: @shared.OperatorStatus::Active,
  }
  let request : @shared.PipelineSuggestionRequest = {
    target: "alpha",
    pipeline_id: None,
    name: Some("   "),
    max_operators: None,
    max_evidence: None,
  }
  match @shared.suggest_pipeline([descriptor], [], [], request) {
    Err(_) => assert_true(false)
    Ok(suggestion) => {
      assert_eq(suggestion.pipeline.id, "suggested-pipeline")
      assert_eq(suggestion.pipeline.name, "Suggested: alpha")
      assert_eq(suggestion.warnings.length(), 2)
      let step = suggestion.pipeline.steps[0]
      assert_eq(step.params.get("n"), Some(@shared.ParamValue::IntValue(2)))
      assert_eq(
        step.params.get("ratio"),
        Some(@shared.ParamValue::FloatValue(0.5)),
      )
      assert_eq(
        step.params.get("flag"),
        Some(@shared.ParamValue::BoolValue(false)),
      )
      assert_eq(
        step.params.get("path"),
        Some(@shared.ParamValue::PathValue("alpha")),
      )
      assert_eq(
        step.params.get("mode"),
        Some(@shared.ParamValue::EnumValue("first")),
      )
      assert_true(
        step.params.get("config") is Some(@shared.ParamValue::JsonValue(_)),
      )
    }
  }
}

///|
test "workflow suggestion validates invalid ranges ids and truncates evidence" {
  let request : @shared.PipelineSuggestionRequest = {
    target: "alpha",
    pipeline_id: Some("validate"),
    name: None,
    max_operators: None,
    max_evidence: None,
  }
  assert_true(@shared.validate_pipeline_suggestion_request(request) is Err(_))
  assert_true(
    @shared.validate_pipeline_suggestion_request({
      ..request,
      pipeline_id: Some("a/b"),
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_pipeline_suggestion_request({
      ..request,
      pipeline_id: Some(".hidden"),
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_pipeline_suggestion_request({
      ..request,
      pipeline_id: None,
      max_operators: Some(0),
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_pipeline_suggestion_request({
      ..request,
      pipeline_id: None,
      max_evidence: Some(21),
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_pipeline_suggestion_request({
      ..request,
      pipeline_id: None,
      target: "x".repeat(501),
    })
    is Err(_),
  )
  let bad_range = @shared.OperatorDescriptor::new(
    "alpha.bad", "Alpha Bad", "1.0.0",
  )
  let bad_descriptor = {
    ..bad_range,
    description: "alpha",
    tags: ["alpha"],
    status: @shared.OperatorStatus::Active,
    params: [
      {
        ..@shared.ParamSpec::new("n", @shared.ParamType::Int, true, "n"),
        min_value: Some(5.0),
        max_value: Some(1.0),
      },
    ],
  }
  match
    @shared.suggest_pipeline([bad_descriptor], [], [], {
      ..request,
      pipeline_id: None,
    }) {
    Err(error) => assert_true(error.message.contains("no active operator"))
    Ok(_) => assert_true(false)
  }
  let duplicate_v1 = wf_text_operator()
  let duplicate_v2 = { ..wf_text_operator(), version: "2.0.0", }
  let hits : Array[@shared.KnowledgeSearchHit] = [
    {
      document_id: "kb-a",
      title: "A",
      source: "a.md",
      chunk_index: 0,
      score: 2.0,
      snippet: "alpha one",
    },
    {
      document_id: "kb-b",
      title: "B",
      source: "b.md",
      chunk_index: 0,
      score: 1.0,
      snippet: "alpha two",
    },
  ]
  let truncated = match
    @shared.suggest_pipeline([duplicate_v1, duplicate_v2], [], hits, {
      target: "character length alpha",
      pipeline_id: None,
      name: None,
      max_operators: Some(2),
      max_evidence: Some(1),
    }) {
    Ok(value) => value
    Err(error) => abort("suggest failed: \{error.message}")
  }
  assert_eq(truncated.operator_evidence.length(), 1)
  assert_eq(truncated.operator_evidence[0].version, "1.0.0")
  assert_eq(truncated.knowledge_evidence.length(), 1)
  assert_eq(truncated.knowledge_evidence[0].document_id, "kb-a")
}

///|
test "workflow suggestion edge branches skip composition and truncate long labels" {
  let operators = [wf_text_operator(), wf_count_operator()]
  let pipelines = [wf_linear_pipeline("mixed", ["text.count", "text.length"])]
  let long_target = "character length " + "x".repeat(90)
  let request : @shared.PipelineSuggestionRequest = {
    target: long_target,
    pipeline_id: None,
    name: None,
    max_operators: Some(1),
    max_evidence: Some(20),
  }
  let suggestion = match
    @shared.suggest_pipeline(operators, pipelines, [], request) {
    Ok(value) => value
    Err(error) => abort("suggest failed: \{error.message}")
  }
  assert_eq(suggestion.selected_operators, ["text.length"])
  assert_eq(suggestion.composition_evidence.length(), 0)
  assert_true(suggestion.pipeline.name.has_suffix("..."))
  assert_true(suggestion.pipeline.name.length() <= "Suggested: ".length() + 83)
  let with_compositions = match
    @shared.suggest_pipeline(operators, pipelines, [], {
      ..request,
      target: "character length",
      max_operators: Some(2),
    }) {
    Ok(value) => value
    Err(error) => abort("suggest failed: \{error.message}")
  }
  assert_eq(with_compositions.composition_evidence.length(), 0)
  assert_eq(with_compositions.selected_operators, ["text.length"])
  let float_bad = {
    ..@shared.OperatorDescriptor::new("alpha.float", "Alpha Float", "1.0.0"),
    description: "alpha",
    tags: ["alpha"],
    status: @shared.OperatorStatus::Active,
    params: [
      {
        ..@shared.ParamSpec::new(
          "ratio",
          @shared.ParamType::Float,
          true,
          "ratio",
        ),
        min_value: Some(2.0),
        max_value: Some(1.0),
      },
    ],
  }
  match
    @shared.suggest_pipeline([float_bad], [], [], {
      target: "alpha",
      pipeline_id: None,
      name: None,
      max_operators: None,
      max_evidence: None,
    }) {
    Err(error) => assert_true(error.message.contains("no active operator"))
    Ok(_) => assert_true(false)
  }
}
