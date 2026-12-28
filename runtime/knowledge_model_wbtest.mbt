///|
async fn with_model_temp_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-model-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  run(dir)
}

///|
async test "local grounded answer uses citations without external config" {
  with_model_temp_dir(async fn(dir) {
    let request : @shared.KnowledgeIngestRequest = {
      id: Some("kb-model"),
      title: "Model Guide",
      source: Some("model.md"),
      tags: Some(["agent"]),
      content: "Grounded answers cite retrieved snippets.\n\nHybrid search blends lexical and dense score.",
    }
    match ingest_knowledge_document(dir, request, 10L) {
      Ok(_) => ()
      Err(error) => abort("ingest failed: \{error.message}")
    }
    let answer = match
      answer_with_config(
        dir,
        { question: "grounded answers", limit: Some(3), },
        None,
      ) {
      Ok(value) => value
      Err(error) => abort("answer failed: \{error.message}")
    }
    assert_eq(answer.provider, "local-extractive")
    assert_eq(answer.model, None)
    assert_eq(answer.citations.length(), 1)
    assert_eq(answer.citations[0].document_id, "kb-model")
    assert_true(answer.answer.contains("Grounded answers cite"))
    assert_eq(answer.warnings.length(), 1)
    assert_true(answer.warnings[0].contains("no external LLM"))

    let no_hits = match
      answer_with_config(
        dir,
        { question: "zzzz-not-in-store", limit: None, },
        None,
      ) {
      Ok(value) => value
      Err(error) => abort("no-hit answer failed: \{error.message}")
    }
    assert_eq(no_hits.citations.length(), 0)
    assert_true(no_hits.answer.contains("No relevant knowledge"))
    assert_true(no_hits.warnings[0].contains("no knowledge evidence"))

    match answer_with_config(dir, { question: "   ", limit: None, }, None) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected empty question validation")
    }

    let external = {
      provider: "openai-compatible",
      base_url: "http://127.0.0.1:1",
      model: "test-model",
      api_key: "",
    }
    let payload = build_chat_completion_payload(
      external,
      "grounded answers",
      answer.citations,
    )
    let payload_text = payload.stringify()
    assert_true(payload_text.contains("test-model"))
    assert_true(payload_text.contains("grounded assistant"))
    let parsed = match
      @shared.parse_json_limited(
        "{\"choices\":[{\"message\":{\"content\":\"  grounded [1]  \"}}]}", 1000,
        10,
      ) {
      Ok(value) => value
      Err(_) => abort("parse sample failed")
    }
    assert_eq(extract_chat_completion_text(parsed), Some("  grounded [1]  "))
    assert_eq(extract_chat_completion_text(@json.parse("{}")), None)
    assert_eq(
      trim_trailing_slashes(" http://localhost:8080/// "),
      "http://localhost:8080",
    )
    match post_chat_completion(external, payload) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected unreachable provider failure")
    }
  })
}

///|
async test "hybrid search runtime validates and blends dense similarity" {
  with_model_temp_dir(async fn(dir) {
    let request : @shared.KnowledgeIngestRequest = {
      id: Some("kb-hybrid"),
      title: "Deployment",
      source: None,
      tags: None,
      content: "configure services before starting the gateway",
    }
    match ingest_knowledge_document(dir, request, 10L) {
      Ok(_) => ()
      Err(error) => abort("ingest failed: \{error.message}")
    }
    let lexical = match search_knowledge(dir, "configuration", 5) {
      Ok(value) => value
      Err(error) => abort("lexical search failed: \{error.message}")
    }
    assert_eq(lexical.hits.length(), 0)
    let hybrid = match
      search_knowledge_hybrid(dir, {
        query: "configuration",
        limit: Some(2),
        alpha: Some(0.5),
      }) {
      Ok(value) => value
      Err(error) => abort("hybrid search failed: \{error.message}")
    }
    assert_eq(hybrid.hits.length(), 1)
    assert_eq(hybrid.hits[0].document_id, "kb-hybrid")
    assert_eq(hybrid.total_documents, 1)
    match
      search_knowledge_hybrid(dir, {
        query: "x",
        limit: Some(1),
        alpha: Some(2.0),
      }) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected alpha validation")
    }
  })
}

///|
test "llm config loader validates explicit provider settings" {
  assert_true(load_llm_config_from("", "", "", "") is Ok(None))
  assert_true(load_llm_config_from("none", "http://x", "m", "") is Ok(None))
  assert_true(load_llm_config_from("local", "http://x", "m", "") is Ok(None))
  assert_true(
    load_llm_config_from("LOCAL-EXTRACTIVE", "http://x", "m", "") is Ok(None),
  )
  match load_llm_config_from("unknown", "", "", "") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => assert_true(false)
  }
  match load_llm_config_from("openai-compatible", "", "m", "") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => assert_true(false)
  }
  match load_llm_config_from("openai-compatible", "ftp://host", "m", "") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => assert_true(false)
  }
  match load_llm_config_from("openai-compatible", "http://host", "   ", "") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
    Ok(_) => assert_true(false)
  }
  match
    load_llm_config_from(
      " OpenAI-Compatible ", " https://llm.example/v1/// ", " model-a ", " sk ",
    ) {
    Ok(Some(config)) => {
      assert_eq(config.provider, "openai-compatible")
      assert_eq(config.base_url, "https://llm.example/v1")
      assert_eq(config.model, "model-a")
      assert_eq(config.api_key, "sk")
    }
    _ => assert_true(false)
  }
  match load_llm_config_from("openai-compatible", "http://host", "m", "") {
    Ok(Some(config)) => assert_eq(config.api_key, "")
    _ => assert_true(false)
  }
}

///|
test "chat completion response parser validates shape and content" {
  match
    parse_chat_completion_body(
      "{\"choices\":[{\"message\":{\"content\":\"  answer [1]  \"}}]}",
    ) {
    Ok(text) => assert_eq(text, "answer [1]")
    Err(_) => assert_true(false)
  }
  match parse_chat_completion_body("{") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
    Ok(_) => assert_true(false)
  }
  match parse_chat_completion_body("{}") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
    Ok(_) => assert_true(false)
  }
  match parse_chat_completion_body("{\"choices\":[]}") {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
    Ok(_) => assert_true(false)
  }
  match
    parse_chat_completion_body(
      "{\"choices\":[{\"message\":{\"content\":\"   \"}}]}",
    ) {
    Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
    Ok(_) => assert_true(false)
  }
}
