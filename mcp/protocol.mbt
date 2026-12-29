///|
pub const JSONRPC_VERSION : String = "2.0"

///|
pub const MCP_PROTOCOL_VERSION : String = "2025-06-18"

///|
pub fn supported_protocol_versions() -> Array[String] {
  ["2025-06-18", "2025-03-26", "2024-11-05"]
}

///|
pub const RPC_PARSE_ERROR : Int32 = -32700

///|
pub const RPC_INVALID_REQUEST : Int32 = -32600

///|
pub const RPC_METHOD_NOT_FOUND : Int32 = -32601

///|
pub const RPC_INVALID_PARAMS : Int32 = -32602

///|
pub const RPC_INTERNAL_ERROR : Int32 = -32603

///|
pub const RPC_RESOURCE_NOT_FOUND : Int32 = -32002

///|
/// Parsed JSON-RPC request. `id` is `None` for notifications.
pub(all) struct RpcRequest {
  id : Json?
  rpc_method : String
  params : Json?
}

///|
/// Protocol-level error response information.
pub(all) struct RpcErrorInfo {
  id : Json
  code : Int32
  message : String
}

///|
/// Result of parsing a single input line.
pub(all) enum RpcParseResult {
  RpcMessage(RpcRequest)
  RpcProtocolError(RpcErrorInfo)
}

///|
fn valid_rpc_id(value : Json) -> Bool {
  match value {
    String(_) | Number(_, ..) | Null => true
    _ => false
  }
}

///|
/// Parse one JSON-RPC 2.0 request line. Notifications have no `id` field.
pub fn parse_rpc_line(line : String) -> RpcParseResult {
  match
    @shared.validate_json_limits(
      line,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return RpcProtocolError({
        id: Json::null(),
        code: RPC_PARSE_ERROR,
        message: "Parse error",
      })
    Ok(_) => ()
  }
  let parsed : Json? = Some(@json.parse(line)) catch { _ => None }
  let json = match parsed {
    Some(value) => value
    None =>
      return RpcProtocolError({
        id: Json::null(),
        code: RPC_PARSE_ERROR,
        message: "Parse error",
      })
  }
  match json {
    Object(obj) => {
      let id_value = obj.get("id")
      let error_id = match id_value {
        Some(value) if valid_rpc_id(value) => value
        _ => Json::null()
      }
      let version = match obj.get("jsonrpc") {
        Some(String(text)) => Some(text)
        _ => None
      }
      let method_name = match obj.get("method") {
        Some(String(text)) => Some(text)
        _ => None
      }
      match (version, method_name) {
        (Some(v), Some(m)) if v == JSONRPC_VERSION =>
          match id_value {
            Some(value) if !valid_rpc_id(value) =>
              RpcProtocolError({
                id: Json::null(),
                code: RPC_INVALID_REQUEST,
                message: "Invalid Request",
              })
            _ =>
              RpcMessage({
                id: id_value,
                rpc_method: m,
                params: obj.get("params"),
              })
          }
        _ =>
          RpcProtocolError({
            id: error_id,
            code: RPC_INVALID_REQUEST,
            message: "Invalid Request",
          })
      }
    }
    _ =>
      RpcProtocolError({
        id: Json::null(),
        code: RPC_INVALID_REQUEST,
        message: "Invalid Request",
      })
  }
}

///|
/// Build a JSON-RPC result envelope.
pub fn rpc_result_envelope(id : Json, result : Json) -> Json {
  { "jsonrpc": JSONRPC_VERSION, "id": id, "result": result }
}

///|
/// Build a JSON-RPC error envelope.
pub fn rpc_error_envelope(id : Json, code : Int32, message : String) -> Json {
  {
    "jsonrpc": JSONRPC_VERSION,
    "id": id,
    "error": { "code": code, "message": message },
  }
}

///|
/// Negotiate the MCP protocol version: echo a supported client version, or
/// advertise the latest version supported by this server.
pub fn negotiate_protocol_version(params : Json?) -> String {
  let requested = match params {
    Some(Object(obj)) =>
      match obj.get("protocolVersion") {
        Some(String(value)) => Some(value)
        _ => None
      }
    _ => None
  }
  match requested {
    Some(version) if supported_protocol_versions().contains(version) => version
    _ => MCP_PROTOCOL_VERSION
  }
}

///|
/// Build the MCP `initialize` result payload.
pub fn initialize_result(params : Json?) -> Json {
  {
    "protocolVersion": negotiate_protocol_version(params),
    "capabilities": {
      "tools": { "listChanged": false },
      "resources": { "subscribe": false, "listChanged": false },
      "prompts": { "listChanged": false },
    },
    "serverInfo": { "name": "opforge", "version": @shared.OPFORGE_VERSION },
    "instructions": "opforge MCP server: list operators, validate and run pipelines, inspect runs and logs, cancel runs, ingest, search, answer, paginate, inspect stats, export, import, purge (dry-run preview then explicit confirm) or delete local knowledge documents, run hybrid lexical/embedding retrieval, list and read knowledge resources, and retrieve the OpForge Agent Skill and Rules prompts.",
  }
}

///|
fn string_property(description : String) -> Json {
  { "type": "string", "description": description }
}

///|
fn integer_property(description : String, minimum : Int32) -> Json {
  { "type": "integer", "minimum": minimum, "description": description }
}

///|
fn number_property(
  description : String,
  minimum : Double,
  maximum : Double,
) -> Json {
  {
    "type": "number",
    "minimum": minimum,
    "maximum": maximum,
    "description": description,
  }
}

///|
fn schema_object(
  properties : Map[String, Json],
  required : Array[String],
) -> Json {
  let schema : Map[String, Json] = Map([
    ("type", Json::string("object")),
    ("properties", Json::object(properties)),
    ("additionalProperties", Json::boolean(false)),
  ])
  if !required.is_empty() {
    schema.set(
      "required",
      Json::array(required.map(name => Json::string(name))),
    )
  }
  Json::object(schema)
}

///|
fn tool_definition(
  name : String,
  description : String,
  input_schema : Json,
) -> Json {
  { "name": name, "description": description, "inputSchema": input_schema }
}

///|
fn list_operators_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("category", string_property("Filter by operator category")),
    ("modality", string_property("Filter by modality")),
    (
      "status",
      {
        "type": "string",
        "enum": ["draft", "active", "deprecated"],
        "description": "Filter by operator status",
      },
    ),
    ("tag", string_property("Filter by tag")),
    ("keyword", string_property("Case-insensitive keyword search")),
    ("page", integer_property("Page number (default 1)", 1)),
    (
      "page_size",
      {
        "type": "integer",
        "minimum": 1,
        "maximum": 100,
        "description": "Page size (default 20)",
      },
    ),
  ])
  tool_definition(
    "list_operators",
    "List registered operators with optional filters and pagination.",
    schema_object(properties, []),
  )
}

///|
fn get_operator_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("id", string_property("Operator id")),
    (
      "version",
      string_property("Specific version; active version when omitted"),
    ),
  ])
  tool_definition(
    "get_operator",
    "Get an operator descriptor and its ParamSpec-derived parameter JSON Schema.",
    schema_object(properties, ["id"]),
  )
}

///|
fn pipeline_selection_properties() -> Map[String, Json] {
  Map([
    (
      "pipeline",
      {
        "type": "object",
        "description": "Inline pipeline definition JSON object",
      },
    ),
    (
      "pipeline_id",
      string_property("Saved pipeline id to load from the data directory"),
    ),
  ])
}

///|
fn validate_pipeline_tool() -> Json {
  tool_definition(
    "validate_pipeline",
    "Validate a pipeline definition (inline object or saved pipeline id) and return errors/warnings.",
    schema_object(pipeline_selection_properties(), []),
  )
}

///|
fn run_pipeline_tool() -> Json {
  let properties = pipeline_selection_properties()
  properties.set(
    "run_id",
    string_property("Optional run id; generated when omitted"),
  )
  properties.set(
    "timeout_ms",
    integer_property("Per-step timeout in milliseconds", 1),
  )
  properties.set(
    "run_timeout_ms",
    integer_property("Overall run timeout in milliseconds", 1),
  )
  properties.set(
    "max_retries",
    integer_property("Maximum retries per failed step", 0),
  )
  properties.set(
    "max_parallel_steps",
    integer_property(
      "Maximum independent steps executed concurrently (default 1 = sequential)",
      1,
    ),
  )
  properties.set(
    "worker_id",
    string_property(
      "Optional registered worker id to route the run to; must be active",
    ),
  )
  tool_definition(
    "run_pipeline",
    "Submit a pipeline run asynchronously and return its run_id immediately; poll get_run for status.",
    schema_object(properties, []),
  )
}

///|
fn get_run_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("run_id", string_property("Run id returned by run_pipeline")),
  ])
  tool_definition(
    "get_run",
    "Get run status, steps and error summary.",
    schema_object(properties, ["run_id"]),
  )
}

///|
fn get_run_logs_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("run_id", string_property("Run id")),
    ("step_id", string_property("Optional step id to read step logs")),
    ("offset", integer_property("Character offset (default 0)", 0)),
  ])
  tool_definition(
    "get_run_logs",
    "Read run logs or a specific step's logs from an offset.",
    schema_object(properties, ["run_id"]),
  )
}

///|
fn cancel_run_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("run_id", string_property("Run id to cancel")),
  ])
  tool_definition(
    "cancel_run",
    "Request cancellation of a pending or running run.",
    schema_object(properties, ["run_id"]),
  )
}

///|
fn worker_list_tool() -> Json {
  tool_definition(
    "worker_list",
    "List registered execution workers with read-time derived liveness status.",
    schema_object(Map([]), []),
  )
}

///|
fn worker_heartbeat_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("worker_id", string_property("Worker id to refresh")),
  ])
  tool_definition(
    "worker_heartbeat",
    "Send a heartbeat for a registered worker, reviving it to active.",
    schema_object(properties, ["worker_id"]),
  )
}

///|
fn knowledge_ingest_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "id",
      string_property(
        "Optional flat knowledge id; generated when omitted or updated when existing",
      ),
    ),
    ("title", string_property("Knowledge document title (1..200 chars)")),
    ("source", string_property("Optional citation source label or path")),
    (
      "tags",
      {
        "type": "array",
        "items": { "type": "string" },
        "maxItems": 20,
        "description": "Optional retrieval boost tags",
      },
    ),
    (
      "content",
      string_property("Knowledge document content to chunk and index"),
    ),
  ])
  tool_definition(
    "knowledge_ingest",
    "Ingest or update a knowledge document in the local knowledge base for RAG search.",
    schema_object(properties, ["title", "content"]),
  )
}

///|
fn knowledge_search_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("query", string_property("Knowledge search query")),
    (
      "limit",
      {
        "type": "integer",
        "minimum": 1,
        "maximum": @shared.MAX_KNOWLEDGE_SEARCH_LIMIT,
        "default": @shared.DEFAULT_KNOWLEDGE_SEARCH_LIMIT,
        "description": "Maximum number of ranked chunks to return (default 5, max 20)",
      },
    ),
  ])
  tool_definition(
    "knowledge_search",
    "Search the local knowledge base and return ranked snippets with document citations.",
    schema_object(properties, ["query"]),
  )
}

///|
fn knowledge_answer_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "question",
      string_property(
        "Knowledge question to answer from local evidence (1..1000 chars)",
      ),
    ),
    (
      "limit",
      {
        "type": "integer",
        "minimum": 1,
        "maximum": @shared.MAX_KNOWLEDGE_ANSWER_LIMIT,
        "default": @shared.DEFAULT_KNOWLEDGE_ANSWER_LIMIT,
        "description": "Maximum number of evidence chunks to cite (default 5, max 20)",
      },
    ),
  ])
  tool_definition(
    "knowledge_answer",
    "Answer a question grounded in local knowledge chunks. Uses a configured OpenAI-compatible LLM adapter when available, otherwise a deterministic local extractive answer.",
    schema_object(properties, ["question"]),
  )
}

///|
fn knowledge_hybrid_search_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("query", string_property("Knowledge search query")),
    (
      "limit",
      {
        "type": "integer",
        "minimum": 1,
        "maximum": @shared.MAX_KNOWLEDGE_SEARCH_LIMIT,
        "default": @shared.DEFAULT_KNOWLEDGE_SEARCH_LIMIT,
        "description": "Maximum number of ranked chunks to return (default 5, max 20)",
      },
    ),
    (
      "alpha",
      number_property(
        "Dense embedding weight between 0 and 1 (default 0.5; 0 is lexical only)",
        0.0, 1.0,
      ),
    ),
  ])
  tool_definition(
    "knowledge_hybrid_search",
    "Search the local knowledge base combining lexical BM25-like scores with a deterministic local embedding similarity score.",
    schema_object(properties, ["query"]),
  )
}

///|
fn knowledge_list_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "page",
      integer_property("Page number starting at 1 (default 1, max 100000)", 1),
    ),
    (
      "page_size",
      integer_property("Documents per page (default 20, max 100)", 1),
    ),
    (
      "tag",
      string_property(
        "Exact tag filter applied before pagination (1..64 chars)",
      ),
    ),
  ])
  tool_definition(
    "knowledge_list",
    "List stored knowledge documents sorted by id. Without page/page_size/tag the legacy array is returned; with any option a paginated KnowledgeListPage envelope is returned.",
    schema_object(properties, []),
  )
}

///|
fn knowledge_get_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("id", string_property("Knowledge document id")),
  ])
  tool_definition(
    "knowledge_get",
    "Get one stored knowledge document including its full content and metadata.",
    schema_object(properties, ["id"]),
  )
}

///|
fn knowledge_delete_tool() -> Json {
  let properties : Map[String, Json] = Map([
    ("id", string_property("Knowledge document id to delete")),
  ])
  tool_definition(
    "knowledge_delete",
    "Delete one stored knowledge document and return the removed document. Missing ids return NOT_FOUND.",
    schema_object(properties, ["id"]),
  )
}

///|
fn knowledge_batch_delete_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "ids",
      {
        "type": "array",
        "items": { "type": "string" },
        "minItems": 1,
        "maxItems": @shared.MAX_KNOWLEDGE_BATCH_DELETE,
        "description": "Unique knowledge document ids to delete (1..100)",
      },
    ),
  ])
  tool_definition(
    "knowledge_batch_delete",
    "Delete up to 100 stored knowledge documents in one task. Existing documents are returned in request order; missing ids are reported in missing_ids without failing the batch. Invalid, empty or duplicate ids return VALIDATION_ERROR.",
    schema_object(properties, ["ids"]),
  )
}

///|
fn knowledge_stats_tool() -> Json {
  let properties : Map[String, Json] = Map([])
  tool_definition(
    "knowledge_stats",
    "Return readable knowledge base statistics: document count, total chunks, distinct tag count and per-tag document counts sorted by tag.",
    schema_object(properties, []),
  )
}

///|
fn knowledge_export_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "tag",
      string_property(
        "Optional exact tag filter applied before export (1..64 chars)",
      ),
    ),
  ])
  tool_definition(
    "knowledge_export",
    "Export readable stored knowledge documents as a portable KnowledgeExportBundle sorted by id, optionally filtered by an exact tag. The bundle can be passed directly to knowledge_import for backup or migration.",
    schema_object(properties, []),
  )
}

///|
fn knowledge_import_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "bundle",
      {
        "type": "object",
        "description": "Portable knowledge bundle returned by knowledge_export",
      },
    ),
    (
      "overwrite",
      {
        "type": "boolean",
        "description": "Replace existing documents with the same id (default false skips them)",
      },
    ),
  ])
  tool_definition(
    "knowledge_import",
    "Validate and import one portable knowledge bundle in bundle order. Existing ids are skipped by default or replaced atomically when overwrite=true; invalid bundles write nothing.",
    schema_object(properties, ["bundle"]),
  )
}

///|
fn knowledge_purge_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "tag",
      string_property(
        "Optional exact tag filter (1..64 chars); omitted purges all readable documents",
      ),
    ),
    (
      "dry_run",
      {
        "type": "boolean",
        "description": "Preview matching ids without deleting anything (default false)",
      },
    ),
    (
      "confirm",
      {
        "type": "boolean",
        "description": "Must be true for actual deletion when dry_run is false",
      },
    ),
  ])
  tool_definition(
    "knowledge_purge",
    "Preview or delete all readable knowledge documents, optionally filtered by an exact tag. Use dry_run=true to preview matched ids without writes; actual deletion requires confirm=true and leaves corrupt files untouched (counted in skipped_corrupt_count).",
    schema_object(properties, []),
  )
}

///|
fn suggest_pipeline_tool() -> Json {
  let properties : Map[String, Json] = Map([
    (
      "target",
      string_property(
        "Natural-language goal to draft a pipeline for (1..500 chars)",
      ),
    ),
    (
      "pipeline_id",
      string_property(
        "Optional draft pipeline id; defaults to suggested-pipeline",
      ),
    ),
    ("name", string_property("Optional draft pipeline display name")),
    (
      "max_operators",
      integer_property("Maximum operators in the draft (default 3, max 4)", 1),
    ),
    (
      "max_evidence",
      integer_property(
        "Maximum evidence entries per section (default 5, max 20)", 1,
      ),
    ),
  ])
  tool_definition(
    "suggest_pipeline",
    "Suggest a draft pipeline from a target using active operator matches, saved-pipeline composition mining and local RAG evidence.",
    schema_object(properties, ["target"]),
  )
}

///|
/// All MCP tools advertised by `tools/list`.
pub fn tool_definitions() -> Array[Json] {
  [
    list_operators_tool(),
    get_operator_tool(),
    validate_pipeline_tool(),
    run_pipeline_tool(),
    get_run_tool(),
    get_run_logs_tool(),
    cancel_run_tool(),
    worker_list_tool(),
    worker_heartbeat_tool(),
    knowledge_ingest_tool(),
    knowledge_search_tool(),
    knowledge_answer_tool(),
    knowledge_hybrid_search_tool(),
    knowledge_list_tool(),
    knowledge_get_tool(),
    knowledge_delete_tool(),
    knowledge_batch_delete_tool(),
    knowledge_stats_tool(),
    knowledge_export_tool(),
    knowledge_import_tool(),
    knowledge_purge_tool(),
    suggest_pipeline_tool(),
  ]
}

///|
/// Whether a tool name is part of the advertised tool set.
pub fn is_known_tool(name : String) -> Bool {
  match name {
    "list_operators"
    | "get_operator"
    | "validate_pipeline"
    | "run_pipeline"
    | "get_run"
    | "get_run_logs"
    | "cancel_run"
    | "worker_list"
    | "worker_heartbeat"
    | "knowledge_ingest"
    | "knowledge_search"
    | "knowledge_answer"
    | "knowledge_hybrid_search"
    | "knowledge_list"
    | "knowledge_get"
    | "knowledge_delete"
    | "knowledge_batch_delete"
    | "knowledge_stats"
    | "knowledge_export"
    | "knowledge_import"
    | "knowledge_purge"
    | "suggest_pipeline" => true
    _ => false
  }
}
