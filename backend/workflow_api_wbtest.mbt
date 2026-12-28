///|
fn backend_workflow_operator() -> @shared.OperatorDescriptor {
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
async test "workflow and knowledge REST gateway end to end" {
  let dir = @fs.tmpdir(prefix="opforge-workflow-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  match @core.register_operator(store, backend_workflow_operator()) {
    Ok(_) => ()
    Err(error) => abort("register failed: \{error.message}")
  }
  with_api_server(store, async fn(base) {
    let (ingest_header, ingest_body) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-api\",\"title\":\"API Docs\",\"content\":\"character length counts characters\",\"tags\":[\"text\"]}",
    )
    assert_eq(ingest_header.code, 200)
    assert_true(ingest_body.text().contains("\"id\":\"kb-api\""))
    let (list_header, list_body) = @http.get("\{base}/api/v1/knowledge")
    assert_eq(list_header.code, 200)
    assert_true(list_body.text().contains("kb-api"))
    let (get_header, get_body) = @http.get("\{base}/api/v1/knowledge/kb-api")
    assert_eq(get_header.code, 200)
    assert_true(get_body.text().contains("API Docs"))
    let (missing_header, missing_body) = @http.get(
      "\{base}/api/v1/knowledge/missing",
    )
    assert_eq(missing_header.code, 404)
    assert_true(missing_body.text().contains("NOT_FOUND"))
    let (search_header, search_body) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"character length\",\"limit\":2}",
    )
    assert_eq(search_header.code, 200)
    assert_true(search_body.text().contains("\"document_id\":\"kb-api\""))
    let (default_search_header, default_search_body) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"character length\"}",
    )
    assert_eq(default_search_header.code, 200)
    assert_true(default_search_body.text().contains("kb-api"))
    let (bad_json_header, _) = @http.post_text("\{base}/api/v1/knowledge", "{")
    assert_eq(bad_json_header.code, 400)
    let (bad_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{}",
    )
    assert_eq(bad_model_header.code, 400)
    let (bad_search_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"\"}",
    )
    assert_eq(bad_search_header.code, 400)
    let (bad_search_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{}",
    )
    assert_eq(bad_search_model_header.code, 400)
    let (answer_header, answer_body) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{\"question\":\"character length\",\"limit\":2}",
    )
    assert_eq(answer_header.code, 200)
    assert_true(answer_body.text().contains("\"provider\":"))
    assert_true(answer_body.text().contains("\"citations\":["))
    let (bad_answer_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{\"question\":\"   \"}",
    )
    assert_eq(bad_answer_header.code, 400)
    let (bad_answer_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{}",
    )
    assert_eq(bad_answer_model_header.code, 400)
    let (hybrid_header, hybrid_body) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{\"query\":\"character length\",\"limit\":2,\"alpha\":0.3}",
    )
    assert_eq(hybrid_header.code, 200)
    assert_true(hybrid_body.text().contains("\"hits\":["))
    let (bad_hybrid_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{\"query\":\"character length\",\"alpha\":2.0}",
    )
    assert_eq(bad_hybrid_header.code, 400)
    let (bad_hybrid_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{}",
    )
    assert_eq(bad_hybrid_model_header.code, 400)
    let (suggest_header, suggest_body) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"character length\",\"pipeline_id\":\"draft-api\",\"max_operators\":2,\"max_evidence\":3}",
    )
    assert_eq(suggest_header.code, 200)
    let parsed_suggest : @shared.ApiResponse[@shared.PipelineSuggestion] = @json.from_json(
      @json.parse(suggest_body.text()),
    )
    assert_eq(parsed_suggest.ok, true)
    match parsed_suggest.data {
      Some(suggestion) => {
        assert_eq(suggestion.pipeline.id, "draft-api")
        assert_eq(suggestion.selected_operators, ["text.length"])
        assert_true(suggestion.knowledge_evidence.length() >= 1)
      }
      None => abort("suggestion data missing")
    }
    let (bad_suggest_json_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{",
    )
    assert_eq(bad_suggest_json_header.code, 400)
    let (bad_suggest_model_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{}",
    )
    assert_eq(bad_suggest_model_header.code, 400)
    let (blank_target_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"   \"}",
    )
    assert_eq(blank_target_header.code, 400)
    let (unmatched_header, unmatched_body) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"xyzzyquux\"}",
    )
    assert_eq(unmatched_header.code, 400)
    assert_true(unmatched_body.text().contains("no active operator"))
    let (suggest_get_header, _) = @http.get("\{base}/api/v1/pipelines/suggest")
    assert_eq(suggest_get_header.code, 405)
    let (search_get_header, _) = @http.get("\{base}/api/v1/knowledge/search")
    assert_eq(search_get_header.code, 405)
    let (answer_get_header, _) = @http.get("\{base}/api/v1/knowledge/answer")
    assert_eq(answer_get_header.code, 405)
    let (hybrid_get_header, _) = @http.get(
      "\{base}/api/v1/knowledge/hybrid-search",
    )
    assert_eq(hybrid_get_header.code, 405)
  })
}
