///|
/// Load every active operator descriptor across all registry pages.
fn list_all_active_operators(
  store : FileOperatorStore,
) -> Result[Array[@shared.OperatorDescriptor], @shared.OpforgeError] {
  let all : Array[@shared.OperatorDescriptor] = []
  let mut page = 1
  for ;; {
    let filter : @core.OperatorFilter = {
      ..@core.OperatorFilter::new(),
      status: Some(@shared.OperatorStatus::Active),
      page,
      page_size: 100,
    }
    let listed = match @core.list_operators(store, filter) {
      Err(error) => return Err(error)
      Ok(result) => result
    }
    for item in listed.items {
      all.push(item)
    }
    if all.length() >= listed.total || listed.items.is_empty() || page >= 10000 {
      break
    }
    page = page + 1
  }
  Ok(all)
}

///|
/// Suggest a draft pipeline for a target using active operators, saved
/// pipeline composition mining and local RAG evidence. Shared by HTTP and MCP
/// entry points so both gateways return identical results.
pub async fn suggest_pipeline_from_store(
  store : FileOperatorStore,
  request : @shared.PipelineSuggestionRequest,
) -> Result[@shared.PipelineSuggestion, @shared.OpforgeError] {
  match @shared.validate_pipeline_suggestion_request(request) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let target = request.target.trim().to_owned()
  let max_evidence = match request.max_evidence {
    Some(value) => value
    None => @shared.DEFAULT_SUGGEST_MAX_EVIDENCE
  }
  let operators = match list_all_active_operators(store) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let data_dir = store.data_dir()
  let pipelines = match list_pipelines(data_dir) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let search = match search_knowledge(data_dir, target, max_evidence) {
    Err(error) => return Err(error)
    Ok(result) => result
  }
  @shared.suggest_pipeline(operators, pipelines, search.hits, request)
}
