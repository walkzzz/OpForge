///|
async fn with_workflow_temp_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-workflow-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  run(dir)
}

///|
fn workflow_test_operator() -> @shared.OperatorDescriptor {
  let base = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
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
    description: "Count characters in text",
    tags: ["text", "basic"],
    params: [text_param],
    status: @shared.OperatorStatus::Active,
  }
}

///|
async test "workflow runtime suggestion uses registry, pipelines and RAG" {
  with_workflow_temp_dir(async fn(dir) {
    let store = FileOperatorStore::empty(dir)
    match @core.register_operator(store, workflow_test_operator()) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
    let pipeline = @shared.PipelineDefinition::linear(
      "saved-text",
      "Saved Text",
      [
        @shared.StepSpec::new(
          "count",
          @shared.OperatorRef::with_version("text.length", "1.0.0"),
        ),
      ],
    )
    match save_pipeline(dir, pipeline) {
      Ok(_) => ()
      Err(error) => abort("save pipeline failed: \{error.message}")
    }
    let ingest : @shared.KnowledgeIngestRequest = {
      id: Some("kb-workflow"),
      title: "Character length docs",
      source: Some("docs/text.md"),
      tags: Some(["text"]),
      content: "Use character length to count characters in text.",
    }
    match ingest_knowledge_document(dir, ingest, 100L) {
      Ok(_) => ()
      Err(error) => abort("ingest failed: \{error.message}")
    }
    let request : @shared.PipelineSuggestionRequest = {
      target: "character length",
      pipeline_id: Some("draft-runtime"),
      name: None,
      max_operators: Some(2),
      max_evidence: Some(3),
    }
    let suggestion = match suggest_pipeline_from_store(store, request) {
      Ok(value) => value
      Err(error) => abort("suggest failed: \{error.message}")
    }
    assert_eq(suggestion.pipeline.id, "draft-runtime")
    assert_eq(suggestion.selected_operators, ["text.length"])
    assert_true(suggestion.knowledge_evidence.length() >= 1)
    assert_eq(suggestion.knowledge_evidence[0].document_id, "kb-workflow")
  })
}
