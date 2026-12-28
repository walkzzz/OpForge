///|
fn decode_pipeline_suggestion_request(
  text : String,
) -> Result[@shared.PipelineSuggestionRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.PipelineSuggestionRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid pipeline suggestion request",
        ),
      )
  }
}

///|
async fn handle_suggest_pipeline(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_pipeline_suggestion_request(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  match @runtime.suggest_pipeline_from_store(store, request) {
    Err(error) => error_response(error)
    Ok(suggestion) => success_response(200, "OK", suggestion)
  }
}

///|
fn decode_knowledge_ingest_request(
  text : String,
) -> Result[@shared.KnowledgeIngestRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.KnowledgeIngestRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid knowledge ingest request",
        ),
      )
  }
}

///|
fn decode_knowledge_search_request(
  text : String,
) -> Result[@shared.KnowledgeSearchRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.KnowledgeSearchRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid knowledge search request",
        ),
      )
  }
}

///|
async fn handle_knowledge_ingest(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_knowledge_ingest_request(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  match
    @runtime.ingest_knowledge_document(store.data_dir(), request, @async.now()) {
    Err(error) => error_response(error)
    Ok(document) => success_response(200, "OK", document)
  }
}

///|
async fn handle_knowledge_list(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.list_knowledge_documents(store.data_dir()) {
    Err(error) => error_response(error)
    Ok(documents) => success_response(200, "OK", documents)
  }
}

///|
async fn handle_knowledge_get(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.load_knowledge_document(store.data_dir(), id) {
    Err(error) => error_response(error)
    Ok(document) => success_response(200, "OK", document)
  }
}

///|
async fn handle_knowledge_search(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_knowledge_search_request(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  let limit = match request.limit {
    Some(value) => value
    None => @shared.DEFAULT_KNOWLEDGE_SEARCH_LIMIT
  }
  match @runtime.search_knowledge(store.data_dir(), request.query, limit) {
    Err(error) => error_response(error)
    Ok(result) => success_response(200, "OK", result)
  }
}

///|
fn decode_knowledge_answer_request(
  text : String,
) -> Result[@shared.KnowledgeAnswerRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.KnowledgeAnswerRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid knowledge answer request",
        ),
      )
  }
}

///|
fn decode_knowledge_hybrid_request(
  text : String,
) -> Result[@shared.KnowledgeHybridSearchRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.KnowledgeHybridSearchRequest? = Some(
    @json.from_json(json),
  ) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid knowledge hybrid search request",
        ),
      )
  }
}

///|
async fn handle_knowledge_answer(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_knowledge_answer_request(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  match @runtime.answer_knowledge_question(store.data_dir(), request) {
    Err(error) => error_response(error)
    Ok(answer) => success_response(200, "OK", answer)
  }
}

///|
async fn handle_knowledge_hybrid_search(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_knowledge_hybrid_request(body) {
    Err(error) => return error_response(error)
    Ok(request) => request
  }
  match @runtime.search_knowledge_hybrid(store.data_dir(), request) {
    Err(error) => error_response(error)
    Ok(result) => success_response(200, "OK", result)
  }
}

///|
fn parse_knowledge_list_options(
  raw_path : String,
) -> Result[@shared.KnowledgeListOptions, @shared.OpforgeError] {
  let params = parse_query_map(raw_path)
  let page = match parse_pagination_value(params, "page", 1) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let page_size = match
    parse_pagination_value(
      params,
      "page_size",
      @shared.DEFAULT_KNOWLEDGE_PAGE_SIZE,
    ) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  @shared.validate_knowledge_list_options(
    Some(page),
    Some(page_size),
    optional_query_value(params, "tag"),
  )
}

///|
async fn handle_knowledge_page(
  store : @runtime.FileOperatorStore,
  raw_path : String,
) -> HttpResponseSpec {
  let options = match parse_knowledge_list_options(raw_path) {
    Err(error) => return error_response(error)
    Ok(options) => options
  }
  match @runtime.list_knowledge_page(store.data_dir(), options) {
    Err(error) => error_response(error)
    Ok(page) => success_response(200, "OK", page)
  }
}

///|
async fn handle_knowledge_delete(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.delete_knowledge_document(store.data_dir(), id) {
    Err(error) => error_response(error)
    Ok(document) => success_response(200, "OK", document)
  }
}

///|
async fn handle_knowledge_route(
  route : Route,
  raw_path : String,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    IngestKnowledge =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_knowledge_ingest(store, body)
      }
    ListKnowledge => handle_knowledge_list(store)
    ListKnowledgePage => handle_knowledge_page(store, raw_path)
    SearchKnowledge =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_knowledge_search(store, body)
      }
    AnswerKnowledge =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_knowledge_answer(store, body)
      }
    HybridSearchKnowledge =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_knowledge_hybrid_search(store, body)
      }
    GetKnowledge(id) => handle_knowledge_get(store, id)
    DeleteKnowledge(id) => handle_knowledge_delete(store, id)
    _ => internal_error_response()
  }
}
