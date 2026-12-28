///|
/// Optional provider configuration loaded explicitly from environment.
priv struct LlmConfig {
  provider : String
  base_url : String
  model : String
  api_key : String
}

///|
fn env_value_trimmed(name : String) -> String {
  match @env.get_env_var(name) {
    Some(value) => value.trim().to_owned()
    None => ""
  }
}

///|
fn trim_trailing_slashes(value : String) -> String {
  let mut text = value.trim().to_owned()
  while text.length() > 0 && text.has_suffix("/") {
    text = text[:text.length() - 1].to_owned()
  }
  text
}

///|
fn load_llm_config_from(
  provider_raw : String,
  base_url_raw : String,
  model_raw : String,
  api_key_raw : String,
) -> Result[LlmConfig?, @shared.OpforgeError] {
  let provider = provider_raw.trim().to_lower().to_owned()
  if provider.is_empty() ||
    provider == "none" ||
    provider == "local" ||
    provider == "local-extractive" {
    return Ok(None)
  }
  if provider != "openai-compatible" {
    return Err(
      @shared.OpforgeError::validation(
        "unsupported OPFORGE_LLM_PROVIDER '\{provider}'; expected none or openai-compatible",
      ),
    )
  }
  let base_url = trim_trailing_slashes(base_url_raw.trim().to_owned())
  if base_url.is_empty() ||
    !(base_url.has_prefix("http://") || base_url.has_prefix("https://")) {
    return Err(
      @shared.OpforgeError::validation(
        "opforge llm provider requires OPFORGE_LLM_BASE_URL with http:// or https://",
      ),
    )
  }
  let model = model_raw.trim().to_owned()
  if model.is_empty() {
    return Err(
      @shared.OpforgeError::validation(
        "opforge llm provider requires OPFORGE_LLM_MODEL",
      ),
    )
  }
  Ok(
    Some({ provider, base_url, model, api_key: api_key_raw.trim().to_owned(), }),
  )
}

///|
fn load_llm_config() -> Result[LlmConfig?, @shared.OpforgeError] {
  load_llm_config_from(
    env_value_trimmed("OPFORGE_LLM_PROVIDER"),
    env_value_trimmed("OPFORGE_LLM_BASE_URL"),
    env_value_trimmed("OPFORGE_LLM_MODEL"),
    env_value_trimmed("OPFORGE_LLM_API_KEY"),
  )
}

///|
fn extract_chat_completion_text(json : Json) -> String? {
  match json {
    { "choices": Array([first, ..]), .. } =>
      match first {
        { "message": { "content": String(text), .. }, .. } => Some(text)
        _ => None
      }
    _ => None
  }
}

///|
fn build_chat_completion_payload(
  config : LlmConfig,
  question : String,
  hits : Array[@shared.KnowledgeSearchHit],
) -> Json {
  let context = @shared.build_grounded_context(hits)
  let system = "You are OpForge's grounded assistant. Answer only from the provided knowledge-base context. Cite sources with [1], [2] markers matching the context. If the context is insufficient, say so."
  let user = "Question: \{question}\n\nContext:\n\{context}"
  let messages : Array[Json] = [
    Json::object(
      Map([("role", Json::string("system")), ("content", Json::string(system))]),
    ),
    Json::object(
      Map([("role", Json::string("user")), ("content", Json::string(user))]),
    ),
  ]
  Json::object(
    Map([
      ("model", Json::string(config.model)),
      ("messages", Json::array(messages)),
      ("temperature", Json::number(0.0, repr="0")),
      ("max_tokens", Json::number(512.0, repr="512")),
    ]),
  )
}

///|
async fn post_chat_completion(
  config : LlmConfig,
  payload : Json,
) -> Result[String, @shared.OpforgeError] {
  let url = "\{config.base_url}/chat/completions"
  let result = if config.api_key.is_empty() {
    @http.post_json(url, payload, headers={ "Content-Type": "application/json" }) catch {
      _ =>
        return Err(
          @shared.OpforgeError::internal(
            "LLM provider request failed before receiving a response",
          ),
        )
    }
  } else {
    @http.post_json(url, payload, headers={
      "Content-Type": "application/json",
      "Authorization": "Bearer \{config.api_key}",
    }) catch {
      _ =>
        return Err(
          @shared.OpforgeError::internal(
            "LLM provider request failed before receiving a response",
          ),
        )
    }
  }
  let (_, body) = result
  let text = body.text() catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to read LLM provider response"),
      )
  }
  parse_chat_completion_body(text)
}

///|
fn parse_chat_completion_body(
  text : String,
) -> Result[String, @shared.OpforgeError] {
  let json = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return Err(
        @shared.OpforgeError::internal(
          "LLM provider response is not valid JSON",
        ),
      )
    Ok(value) => value
  }
  match extract_chat_completion_text(json) {
    Some(content) =>
      if content.trim().is_empty() {
        Err(
          @shared.OpforgeError::internal(
            "LLM provider returned empty answer content",
          ),
        )
      } else {
        Ok(content.trim().to_owned())
      }
    None =>
      Err(
        @shared.OpforgeError::internal(
          "LLM provider returned an invalid chat completion response",
        ),
      )
  }
}

///|
fn local_answer_result(
  question : String,
  hits : Array[@shared.KnowledgeSearchHit],
  warnings : Array[String],
) -> @shared.KnowledgeAnswer {
  {
    question,
    answer: @shared.build_extractive_answer(hits),
    provider: "local-extractive",
    model: None,
    citations: hits,
    warnings,
  }
}

///|
async fn answer_with_config(
  data_dir : String,
  request : @shared.KnowledgeAnswerRequest,
  config : LlmConfig?,
) -> Result[@shared.KnowledgeAnswer, @shared.OpforgeError] {
  let (question, limit) = match
    @shared.validate_knowledge_answer_request(request) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let search = match search_knowledge(data_dir, question, limit) {
    Err(error) => return Err(error)
    Ok(result) => result
  }
  let hits = search.hits
  if hits.is_empty() {
    return Ok(
      local_answer_result(question, hits, [
        "no knowledge evidence matched question",
      ]),
    )
  }
  match config {
    None =>
      Ok(
        local_answer_result(question, hits, [
          "no external LLM configured; using local extractive answer",
        ]),
      )
    Some(cfg) => {
      let payload = build_chat_completion_payload(cfg, question, hits)
      let answer = match post_chat_completion(cfg, payload) {
        Err(error) => return Err(error)
        Ok(text) => text
      }
      Ok({
        question,
        answer,
        provider: cfg.provider,
        model: Some(cfg.model),
        citations: hits,
        warnings: [],
      })
    }
  }
}

///|
/// Answer a question grounded in locally retrieved knowledge snippets. When no
/// LLM provider is configured, returns a deterministic extractive answer with
/// citations; `openai-compatible` is used only when explicitly configured.
pub async fn answer_knowledge_question(
  data_dir : String,
  request : @shared.KnowledgeAnswerRequest,
) -> Result[@shared.KnowledgeAnswer, @shared.OpforgeError] {
  let config = match load_llm_config() {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  answer_with_config(data_dir, request, config)
}

///|
/// Optional hybrid retrieval combining lexical scores with the deterministic
/// local hashed embedding. Existing lexical `search_knowledge` is unchanged.
pub async fn search_knowledge_hybrid(
  data_dir : String,
  request : @shared.KnowledgeHybridSearchRequest,
) -> Result[@shared.KnowledgeSearchResult, @shared.OpforgeError] {
  let (query, limit, alpha) = match
    @shared.validate_knowledge_hybrid_request(request) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let documents = match list_knowledge_documents(data_dir) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  Ok(@shared.search_knowledge_documents_hybrid(documents, query, limit, alpha))
}
