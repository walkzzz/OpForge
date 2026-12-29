///|
/// Result of a `tools/call` execution: either success data or a structured
/// error payload, both serialized into MCP text content.
pub(all) struct ToolOutcome {
  is_error : Bool
  payload : Json
}

///|
pub fn tool_ok(payload : Json) -> ToolOutcome {
  { is_error: false, payload, }
}

///|
pub fn tool_of_error(error : @shared.OpforgeError) -> ToolOutcome {
  let envelope = @shared.ApiErrorEnvelope::from_parts(
    error.code.as_code(),
    error.message,
  )
  { is_error: true, payload: @json.ToJson::to_json(envelope), }
}

///|
fn tool_validation(message : String) -> ToolOutcome {
  tool_of_error(@shared.OpforgeError::validation(message))
}

///|
fn tool_error(code : String, message : String) -> ToolOutcome {
  let envelope = @shared.ApiErrorEnvelope::from_parts(code, message)
  { is_error: true, payload: @json.ToJson::to_json(envelope), }
}

///|
fn string_in_array(value : String, values : Array[String]) -> Bool {
  for candidate in values {
    if candidate == value {
      return true
    }
  }
  false
}

///|
fn tool_arguments(arguments : Json) -> Result[Map[String, Json], String] {
  match arguments {
    Null => Ok(Map([]))
    Object(obj) => Ok(obj)
    _ => Err("tool arguments must be a JSON object")
  }
}

///|
fn ensure_allowed_arguments(
  obj : Map[String, Json],
  allowed : Array[String],
) -> Result[Unit, String] {
  for key, _ in obj {
    if !string_in_array(key, allowed) {
      return Err("unknown argument '\{key}'")
    }
  }
  Ok(())
}

///|
fn opt_string_field(
  obj : Map[String, Json],
  key : String,
) -> Result[String?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(value)) => Ok(Some(value))
    Some(_) => Err("argument '\{key}' must be a string")
  }
}

///|
fn opt_string_array_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String]?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(Array(items)) => {
      let values : Array[String] = []
      for item in items {
        match item {
          String(value) => values.push(value)
          _ => return Err("argument '\{key}' must be an array of strings")
        }
      }
      Ok(Some(values))
    }
    Some(_) => Err("argument '\{key}' must be an array of strings")
  }
}

///|
fn opt_bool_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Bool?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(True) => Ok(Some(true))
    Some(False) => Ok(Some(false))
    Some(_) => Err("argument '\{key}' must be a boolean")
  }
}

///|
fn required_knowledge_bundle_field(
  obj : Map[String, Json],
  key : String,
) -> Result[@shared.KnowledgeExportBundle, String] {
  match obj.get(key) {
    None | Some(Null) => Err("argument '\{key}' is required")
    Some(json) => {
      let parsed : @shared.KnowledgeExportBundle? = Some(@json.from_json(json)) catch {
        _ => None
      }
      match parsed {
        Some(bundle) => Ok(bundle)
        None => Err("argument '\{key}' must be a valid knowledge export bundle")
      }
    }
  }
}

///|
fn opt_trimmed_string_field(
  obj : Map[String, Json],
  key : String,
) -> Result[String?, String] {
  match opt_string_field(obj, key) {
    Err(message) => Err(message)
    Ok(None) => Ok(None)
    Ok(Some(raw)) => {
      let trimmed = raw.trim()
      if trimmed.is_empty() {
        Ok(None)
      } else {
        Ok(Some(trimmed.to_owned()))
      }
    }
  }
}

///|
fn required_trimmed_string_field(
  obj : Map[String, Json],
  key : String,
) -> Result[String, String] {
  match opt_trimmed_string_field(obj, key) {
    Err(message) => Err(message)
    Ok(Some(value)) => Ok(value)
    Ok(None) => Err("missing required argument '\{key}'")
  }
}

///|
fn opt_int_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Int32?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(Number(value, ..)) => {
      let converted = value.to_int()
      if value == converted.to_double() &&
        value >= -2147483648.0 &&
        value <= 2147483647.0 {
        Ok(Some(converted))
      } else {
        Err("argument '\{key}' must be an integer")
      }
    }
    Some(_) => Err("argument '\{key}' must be an integer")
  }
}

///|
fn opt_double_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Double?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(Number(value, ..)) => Ok(Some(value))
    Some(_) => Err("argument '\{key}' must be a number")
  }
}

///|
fn opt_object_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Json?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(value) =>
      if value is Object(_) {
        Ok(Some(value))
      } else {
        Err("argument '\{key}' must be a JSON object")
      }
  }
}

///|
fn parse_operator_status_arg(
  raw : String,
) -> Result[@shared.OperatorStatus, String] {
  let value = raw.trim().to_owned()
  if value.equal_ignore_ascii_case("draft") {
    Ok(@shared.OperatorStatus::Draft)
  } else if value.equal_ignore_ascii_case("active") {
    Ok(@shared.OperatorStatus::Active)
  } else if value.equal_ignore_ascii_case("deprecated") {
    Ok(@shared.OperatorStatus::Deprecated)
  } else {
    Err("unknown status filter: \{raw}")
  }
}

///|
fn validation_report_message(report : @shared.ValidationReport) -> String {
  let count = report.errors.length()
  if count == 0 {
    "pipeline validation failed"
  } else {
    let first = report.errors[0]
    "pipeline validation failed (\{count} error(s)): \{first.code}: \{first.message}"
  }
}

///|
fn decode_pipeline_argument(
  json : Json,
) -> Result[@shared.PipelineDefinition, ToolOutcome] {
  let parsed : @shared.PipelineDefinition? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(pipeline) => Ok(pipeline)
    None =>
      Err(
        tool_validation(
          "argument 'pipeline' is not a valid pipeline definition",
        ),
      )
  }
}

///|
async fn resolve_pipeline_argument(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> Result[@shared.PipelineDefinition, ToolOutcome] {
  let pipeline_value = match opt_object_field(obj, "pipeline") {
    Err(message) => return Err(tool_validation(message))
    Ok(value) => value
  }
  let pipeline_id = match opt_trimmed_string_field(obj, "pipeline_id") {
    Err(message) => return Err(tool_validation(message))
    Ok(value) => value
  }
  match (pipeline_value, pipeline_id) {
    (Some(json), None) => decode_pipeline_argument(json)
    (None, Some(id)) =>
      match @runtime.load_pipeline_by_id(store.data_dir(), id) {
        Ok(pipeline) => Ok(pipeline)
        Err(error) => Err(tool_of_error(error))
      }
    (Some(_), Some(_)) =>
      Err(tool_validation("provide either pipeline or pipeline_id, not both"))
    (None, None) => Err(tool_validation("provide pipeline or pipeline_id"))
  }
}

///|
fn tool_list_operators(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match
    ensure_allowed_arguments(obj, [
      "category", "modality", "status", "tag", "keyword", "page", "page_size",
    ]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let category = match opt_trimmed_string_field(obj, "category") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let modality = match opt_trimmed_string_field(obj, "modality") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let tag = match opt_string_field(obj, "tag") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let keyword = match opt_trimmed_string_field(obj, "keyword") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let status = match opt_string_field(obj, "status") {
    Err(message) => return tool_validation(message)
    Ok(None) => None
    Ok(Some(raw)) =>
      match parse_operator_status_arg(raw) {
        Err(message) => return tool_validation(message)
        Ok(value) => Some(value)
      }
  }
  let page = match opt_int_field(obj, "page") {
    Err(message) => return tool_validation(message)
    Ok(None) => 1
    Ok(Some(value)) => value
  }
  let page_size = match opt_int_field(obj, "page_size") {
    Err(message) => return tool_validation(message)
    Ok(None) => 20
    Ok(Some(value)) => value
  }
  let filter : @core.OperatorFilter = {
    category,
    modality,
    tag,
    status,
    keyword,
    page,
    page_size,
  }
  match @core.list_operators(store, filter) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
fn tool_get_operator(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["id", "version"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let id = match required_trimmed_string_field(obj, "id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let version = match opt_trimmed_string_field(obj, "version") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @core.get_operator(store, id, version) {
    Ok(descriptor) =>
      tool_ok({
        "operator": @json.ToJson::to_json(descriptor),
        "params_schema": operator_params_schema(descriptor.params),
      })
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_validate_pipeline(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["pipeline", "pipeline_id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let pipeline = match resolve_pipeline_argument(store, obj) {
    Err(outcome) => return outcome
    Ok(pipeline) => pipeline
  }
  let report = @core.validate_pipeline(store, pipeline)
  tool_ok(@json.ToJson::to_json(report))
}

///|
fn parse_run_options_arguments(
  obj : Map[String, Json],
) -> Result[@runtime.RunOptions, String] {
  let timeout_ms = match opt_int_field(obj, "timeout_ms") {
    Err(message) => return Err(message)
    Ok(None) => None
    Ok(Some(value)) =>
      if value <= 0 {
        return Err("timeout_ms must be a positive integer")
      } else {
        Some(value)
      }
  }
  let run_timeout_ms = match opt_int_field(obj, "run_timeout_ms") {
    Err(message) => return Err(message)
    Ok(None) => None
    Ok(Some(value)) =>
      if value <= 0 {
        return Err("run_timeout_ms must be a positive integer")
      } else {
        Some(value)
      }
  }
  let max_retries = match opt_int_field(obj, "max_retries") {
    Err(message) => return Err(message)
    Ok(None) => 0
    Ok(Some(value)) =>
      if value < 0 {
        return Err("max_retries must be non-negative")
      } else {
        value
      }
  }
  let max_parallel_steps = match opt_int_field(obj, "max_parallel_steps") {
    Err(message) => return Err(message)
    Ok(None) => 1
    Ok(Some(value)) =>
      if value <= 0 {
        return Err("max_parallel_steps must be a positive integer")
      } else {
        value
      }
  }
  let worker_id = match opt_trimmed_string_field(obj, "worker_id") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok({ timeout_ms, run_timeout_ms, max_retries, max_parallel_steps, worker_id, })
}

///|
async fn tool_run_pipeline(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match
    ensure_allowed_arguments(obj, [
      "pipeline", "pipeline_id", "run_id", "timeout_ms", "run_timeout_ms", "max_retries",
      "max_parallel_steps", "worker_id",
    ]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let pipeline = match resolve_pipeline_argument(store, obj) {
    Err(outcome) => return outcome
    Ok(pipeline) => pipeline
  }
  let options = match parse_run_options_arguments(obj) {
    Err(message) => return tool_validation(message)
    Ok(options) => options
  }
  let requested_run_id = match opt_trimmed_string_field(obj, "run_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let plan = match @core.build_execution_plan(store, pipeline) {
    Ok(plan) => plan
    Err(report) =>
      return tool_error("VALIDATION_ERROR", validation_report_message(report))
  }
  let data_dir = store.data_dir()
  match options.worker_id {
    Some(worker_id) =>
      match @runtime.admit_worker(data_dir, worker_id, @async.now()) {
        Err(error) => return tool_of_error(error)
        Ok(_) => ()
      }
    None => ()
  }
  let run_id = match requested_run_id {
    Some(value) => value
    None => @runtime.generate_run_id(data_dir)
  }
  let record = match
    @runtime.submit_pipeline_run(data_dir, pipeline, plan, run_id) {
    Ok(record) => record
    Err(error) => return tool_of_error(error)
  }
  group.spawn_bg(no_wait=true, async fn() {
    match
      @runtime.execute_submitted_pipeline_run(
        store, data_dir, pipeline, plan, record, options,
      ) {
      Ok(_) => ()
      Err(error) =>
        eprintln(
          "opforge mcp: run '\{record.id}' failed to execute: \{error.message}",
        )
    }
  })
  tool_ok({
    "run_id": record.id,
    "pipeline_id": pipeline.id,
    "status": "pending",
  })
}

///|
async fn tool_get_run(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["run_id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let run_id = match required_trimmed_string_field(obj, "run_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @runtime.load_run_record(store.data_dir(), run_id) {
    Ok(record) => tool_ok(@json.ToJson::to_json(record))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_get_run_logs(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["run_id", "step_id", "offset"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let run_id = match required_trimmed_string_field(obj, "run_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let step_id = match opt_trimmed_string_field(obj, "step_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let offset = match opt_int_field(obj, "offset") {
    Err(message) => return tool_validation(message)
    Ok(None) => 0
    Ok(Some(value)) =>
      if value < 0 {
        return tool_validation("offset must be a non-negative integer")
      } else {
        value
      }
  }
  let data_dir = store.data_dir()
  let result = match step_id {
    Some(id) => @runtime.read_step_logs(data_dir, run_id, id, offset)
    None => @runtime.read_run_logs(data_dir, run_id, offset)
  }
  match result {
    Ok(chunk) => tool_ok(@json.ToJson::to_json(chunk))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_cancel_run(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["run_id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let run_id = match required_trimmed_string_field(obj, "run_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let data_dir = store.data_dir()
  let record = match @runtime.load_run_record(data_dir, run_id) {
    Ok(record) => record
    Err(error) => return tool_of_error(error)
  }
  match @runtime.request_run_cancel(data_dir, run_id) {
    Ok(_) => tool_ok(@json.ToJson::to_json(record))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_worker_list(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, []) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  match @runtime.list_workers(store.data_dir(), @async.now()) {
    Ok(workers) => tool_ok(@json.ToJson::to_json(workers))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_worker_heartbeat(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["worker_id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let worker_id = match required_trimmed_string_field(obj, "worker_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @runtime.heartbeat_worker(store.data_dir(), worker_id, @async.now()) {
    Ok(worker) => tool_ok(@json.ToJson::to_json(worker))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_ingest(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match
    ensure_allowed_arguments(obj, ["id", "title", "source", "tags", "content"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let title = match required_trimmed_string_field(obj, "title") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let content = match required_trimmed_string_field(obj, "content") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let id = match opt_trimmed_string_field(obj, "id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let source = match opt_trimmed_string_field(obj, "source") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let tags = match opt_string_array_field(obj, "tags") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.KnowledgeIngestRequest = {
    id,
    title,
    source,
    tags,
    content,
  }
  match
    @runtime.ingest_knowledge_document(store.data_dir(), request, @async.now()) {
    Ok(document) => tool_ok(@json.ToJson::to_json(document))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_search(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["query", "limit"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let query = match required_trimmed_string_field(obj, "query") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let limit = match opt_int_field(obj, "limit") {
    Err(message) => return tool_validation(message)
    Ok(Some(value)) => value
    Ok(None) => @shared.DEFAULT_KNOWLEDGE_SEARCH_LIMIT
  }
  match @runtime.search_knowledge(store.data_dir(), query, limit) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_answer(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["question", "limit"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let question = match required_trimmed_string_field(obj, "question") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let limit = match opt_int_field(obj, "limit") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.KnowledgeAnswerRequest = { question, limit, }
  match @runtime.answer_knowledge_question(store.data_dir(), request) {
    Ok(answer) => tool_ok(@json.ToJson::to_json(answer))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_hybrid_search(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["query", "limit", "alpha"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let query = match required_trimmed_string_field(obj, "query") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let limit = match opt_int_field(obj, "limit") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let alpha = match opt_double_field(obj, "alpha") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.KnowledgeHybridSearchRequest = { query, limit, alpha, }
  match @runtime.search_knowledge_hybrid(store.data_dir(), request) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_list(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["page", "page_size", "tag"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let page = match opt_int_field(obj, "page") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let page_size = match opt_int_field(obj, "page_size") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let tag = match opt_string_field(obj, "tag") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  if page is Some(_) || page_size is Some(_) || tag is Some(_) {
    let options = match
      @shared.validate_knowledge_list_options(page, page_size, tag) {
      Err(error) => return tool_of_error(error)
      Ok(options) => options
    }
    match @runtime.list_knowledge_page(store.data_dir(), options) {
      Ok(result) => tool_ok(@json.ToJson::to_json(result))
      Err(error) => tool_of_error(error)
    }
  } else {
    match @runtime.list_knowledge_documents(store.data_dir()) {
      Ok(documents) => tool_ok(@json.ToJson::to_json(documents))
      Err(error) => tool_of_error(error)
    }
  }
}

///|
async fn tool_knowledge_delete(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let id = match required_trimmed_string_field(obj, "id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @runtime.delete_knowledge_document(store.data_dir(), id) {
    Ok(document) => tool_ok(@json.ToJson::to_json(document))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_batch_delete(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["ids"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let ids = match opt_string_array_field(obj, "ids") {
    Err(message) => return tool_validation(message)
    Ok(None) => return tool_validation("argument 'ids' is required")
    Ok(Some(values)) => values
  }
  match @runtime.batch_delete_knowledge_documents(store.data_dir(), ids) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_stats(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, []) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  match @runtime.get_knowledge_stats(store.data_dir()) {
    Ok(stats) => tool_ok(@json.ToJson::to_json(stats))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_export(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["tag"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let tag = match opt_string_field(obj, "tag") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @runtime.export_knowledge_bundle(store.data_dir(), tag) {
    Ok(bundle) => tool_ok(@json.ToJson::to_json(bundle))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_import(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["bundle", "overwrite"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let bundle = match required_knowledge_bundle_field(obj, "bundle") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let overwrite = match opt_bool_field(obj, "overwrite") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.KnowledgeImportRequest = { bundle, overwrite, }
  match @runtime.import_knowledge_bundle(store.data_dir(), request) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_purge(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["tag", "dry_run", "confirm"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let tag = match opt_string_field(obj, "tag") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let dry_run = match opt_bool_field(obj, "dry_run") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let confirm = match opt_bool_field(obj, "confirm") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.KnowledgePurgeRequest = { tag, dry_run, confirm, }
  match @runtime.purge_knowledge_documents(store.data_dir(), request) {
    Ok(result) => tool_ok(@json.ToJson::to_json(result))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_knowledge_get(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match ensure_allowed_arguments(obj, ["id"]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let id = match required_trimmed_string_field(obj, "id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  match @runtime.load_knowledge_document(store.data_dir(), id) {
    Ok(document) => tool_ok(@json.ToJson::to_json(document))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn tool_suggest_pipeline(
  store : @runtime.FileOperatorStore,
  obj : Map[String, Json],
) -> ToolOutcome {
  match
    ensure_allowed_arguments(obj, [
      "target", "pipeline_id", "name", "max_operators", "max_evidence",
    ]) {
    Err(message) => return tool_validation(message)
    Ok(_) => ()
  }
  let target = match required_trimmed_string_field(obj, "target") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let pipeline_id = match opt_trimmed_string_field(obj, "pipeline_id") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let name = match opt_trimmed_string_field(obj, "name") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let max_operators = match opt_int_field(obj, "max_operators") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let max_evidence = match opt_int_field(obj, "max_evidence") {
    Err(message) => return tool_validation(message)
    Ok(value) => value
  }
  let request : @shared.PipelineSuggestionRequest = {
    target,
    pipeline_id,
    name,
    max_operators,
    max_evidence,
  }
  match @runtime.suggest_pipeline_from_store(store, request) {
    Ok(suggestion) => tool_ok(@json.ToJson::to_json(suggestion))
    Err(error) => tool_of_error(error)
  }
}

///|
async fn call_extended_tool(
  store : @runtime.FileOperatorStore,
  name : String,
  obj : Map[String, Json],
) -> ToolOutcome? {
  match name {
    "knowledge_ingest" => Some(tool_knowledge_ingest(store, obj))
    "knowledge_search" => Some(tool_knowledge_search(store, obj))
    "knowledge_answer" => Some(tool_knowledge_answer(store, obj))
    "knowledge_hybrid_search" => Some(tool_knowledge_hybrid_search(store, obj))
    "knowledge_list" => Some(tool_knowledge_list(store, obj))
    "knowledge_get" => Some(tool_knowledge_get(store, obj))
    "knowledge_delete" => Some(tool_knowledge_delete(store, obj))
    "knowledge_batch_delete" => Some(tool_knowledge_batch_delete(store, obj))
    "knowledge_stats" => Some(tool_knowledge_stats(store, obj))
    "knowledge_export" => Some(tool_knowledge_export(store, obj))
    "knowledge_import" => Some(tool_knowledge_import(store, obj))
    "knowledge_purge" => Some(tool_knowledge_purge(store, obj))
    "suggest_pipeline" => Some(tool_suggest_pipeline(store, obj))
    _ => None
  }
}

///|
/// Execute one MCP tool with parsed JSON arguments. Argument and domain
/// failures are returned as structured `isError` outcomes rather than
/// crashing the server.
pub async fn call_tool(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  name : String,
  arguments : Json,
) -> ToolOutcome {
  let obj = match tool_arguments(arguments) {
    Ok(obj) => obj
    Err(message) => return tool_validation(message)
  }
  match call_extended_tool(store, name, obj) {
    Some(outcome) => return outcome
    None => ()
  }
  match name {
    "list_operators" => tool_list_operators(store, obj)
    "get_operator" => tool_get_operator(store, obj)
    "validate_pipeline" => tool_validate_pipeline(store, obj)
    "run_pipeline" => tool_run_pipeline(group, store, obj)
    "get_run" => tool_get_run(store, obj)
    "get_run_logs" => tool_get_run_logs(store, obj)
    "cancel_run" => tool_cancel_run(store, obj)
    "worker_list" => tool_worker_list(store, obj)
    "worker_heartbeat" => tool_worker_heartbeat(store, obj)
    _ => tool_validation("unknown tool: \{name}")
  }
}

///|
/// Encode a tool outcome as an MCP `tools/call` result payload.
pub fn tool_result_json(outcome : ToolOutcome) -> Json {
  let text = outcome.payload.stringify()
  { "content": [{ "type": "text", "text": text }], "isError": outcome.is_error }
}
