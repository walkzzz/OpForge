///|
fn mcp_text_length_descriptor() -> @shared.OperatorDescriptor {
  let text_param = @shared.ParamSpec::new(
    "text",
    @shared.ParamType::String,
    true,
    "Input text",
  )
  let max_chars = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "Maximum chars",
    ),
    default_value: Some(@shared.ParamValue::IntValue(1000)),
    min_value: Some(1.0),
    max_value: Some(100000.0),
  }
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    category: "text",
    modalities: ["text"],
    tags: ["text", "basic"],
    params: [text_param, max_chars],
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn mcp_slow_command() -> @shared.ProcessCommand {
  match @env.get_env_var("OS") {
    Some(value) if value.contains("Windows") =>
      @shared.ProcessCommand::new("ping.exe", ["-n", "10", "127.0.0.1"])
    _ => @shared.ProcessCommand::new("/bin/sleep", ["10"])
  }
}

///|
fn mcp_slow_descriptor() -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("slow.op", "Slow Op", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(mcp_slow_command()),
    status: @shared.OperatorStatus::Active,
  }
}

///|
fn mcp_register(
  store : @runtime.FileOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  match @core.register_operator(store, descriptor) {
    Ok(_) => ()
    Err(error) => abort("register failed: \{error.message}")
  }
}

///|
async fn with_mcp_store(
  run : async (@runtime.FileOperatorStore, String) -> Unit,
) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-mcp-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = @runtime.FileOperatorStore::empty(dir)
  mcp_register(store, mcp_text_length_descriptor())
  mcp_register(store, mcp_slow_descriptor())
  run(store, dir)
}

///|
fn mcp_count_pipeline() -> @shared.PipelineDefinition {
  let step = {
    ..@shared.StepSpec::new(
      "count",
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    ),
    params: Map([("text", @shared.ParamValue::StringValue("hello"))]),
    outputs: [@shared.DataRef::new("stats")],
  }
  @shared.PipelineDefinition::linear("mcp-count", "MCP Count", [step])
}

///|
fn mcp_slow_pipeline() -> @shared.PipelineDefinition {
  let step = {
    ..@shared.StepSpec::new(
      "slow",
      @shared.OperatorRef::with_version("slow.op", "1.0.0"),
    ),
    outputs: [@shared.DataRef::new("out.txt")],
  }
  @shared.PipelineDefinition::linear("mcp-slow", "MCP Slow", [step])
}

///|
fn mcp_rpc_line(id : Int32, rpc_method : String, params : Json?) -> String {
  let obj : Map[String, Json] = Map([
    ("jsonrpc", Json::string("2.0")),
    ("id", Json::number(id.to_double(), repr="\{id}")),
    ("method", Json::string(rpc_method)),
  ])
  match params {
    Some(value) => obj.set("params", value)
    None => ()
  }
  Json::object(obj).stringify()
}

///|
fn mcp_notification_line(rpc_method : String, params : Json?) -> String {
  let obj : Map[String, Json] = Map([
    ("jsonrpc", Json::string("2.0")),
    ("method", Json::string(rpc_method)),
  ])
  match params {
    Some(value) => obj.set("params", value)
    None => ()
  }
  Json::object(obj).stringify()
}

///|
fn mcp_tool_line(id : Int32, name : String, arguments : Json) -> String {
  let params : Json = { "name": name, "arguments": arguments }
  mcp_rpc_line(id, "tools/call", Some(params))
}

///|
fn mcp_parse_response(text : String?) -> Json {
  match text {
    None => abort("expected a response")
    Some(line) =>
      @json.parse(line) catch {
        _ => abort("response is not valid JSON: \{line}")
      }
  }
}

///|
fn mcp_response_result(response : Json) -> Json {
  match response {
    { "result": result, .. } => result
    _ => abort("missing result: \{response.stringify()}")
  }
}

///|
fn mcp_response_error_code(response : Json) -> Int32 {
  match response {
    { "error": { "code": Number(code, ..), .. }, .. } => code.to_int()
    _ => abort("missing error: \{response.stringify()}")
  }
}

///|
fn mcp_tool_result(response : Json) -> (Bool, Json) {
  let result = mcp_response_result(response)
  let is_error = match result {
    { "isError": True, .. } => true
    _ => false
  }
  match result {
    { "content": Array(items), .. } =>
      match items {
        [] => abort("missing tool text content")
        [first, ..] =>
          match first {
            { "type": "text", "text": String(text), .. } =>
              (
                is_error,
                @json.parse(text) catch {
                  _ => abort("tool payload is not JSON: \{text}")
                },
              )
            _ => abort("missing tool text content")
          }
      }
    _ => abort("unexpected tool result: \{result.stringify()}")
  }
}

///|
fn mcp_tool_success(response : Json) -> Json {
  let (is_error, payload) = mcp_tool_result(response)
  if is_error {
    abort("expected tool success, got: \{payload.stringify()}")
  }
  payload
}

///|
fn mcp_tool_failure(response : Json) -> (String, String) {
  let (is_error, payload) = mcp_tool_result(response)
  if !is_error {
    abort("expected tool error, got: \{payload.stringify()}")
  }
  match payload {
    { "error": { "code": String(code), "message": String(message), .. }, .. } =>
      (code, message)
    _ => abort("missing tool error envelope: \{payload.stringify()}")
  }
}

///|
async fn mcp_get_run(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  run_id : String,
) -> @shared.RunRecord {
  let line = mcp_tool_line(100, "get_run", { "run_id": run_id })
  let response = mcp_parse_response(handle_rpc_line(group, store, line))
  let payload = mcp_tool_success(response)
  @json.from_json(payload) catch {
    _ => abort("invalid run record payload")
  }
}

///|
async fn mcp_wait_terminal(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  run_id : String,
) -> @shared.RunRecord {
  let mut record = mcp_get_run(group, store, run_id)
  // Generous budget: the async suite runs many process tests concurrently and
  // event-loop starvation can stretch each 10ms sleep well beyond nominal.
  for _ in 0..<3000 {
    if record.status == @shared.RunStatus::Succeeded ||
      record.status == @shared.RunStatus::Failed ||
      record.status == @shared.RunStatus::Cancelled {
      break
    }
    @async.sleep(10)
    record = mcp_get_run(group, store, run_id)
  }
  record
}

///|
test "mcp protocol parsing and version negotiation" {
  let parsed = parse_rpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-03-26\"}}",
  )
  match parsed {
    RpcMessage(request) => {
      assert_eq(request.rpc_method, "initialize")
      assert_true(request.id is Some(_))
      assert_true(request.params is Some(_))
    }
    RpcProtocolError(_) => abort("expected valid request")
  }
  match parse_rpc_line("{\"jsonrpc\":\"2.0\",\"method\":\"ping\"}") {
    RpcMessage(request) => {
      assert_eq(request.rpc_method, "ping")
      assert_eq(request.id, None)
    }
    RpcProtocolError(_) => abort("expected notification")
  }
  let bad_json = parse_rpc_line("{not json")
  match bad_json {
    RpcProtocolError(error) => assert_eq(error.code, RPC_PARSE_ERROR)
    RpcMessage(_) => abort("expected parse error")
  }
  match parse_rpc_line("[]") {
    RpcProtocolError(error) => assert_eq(error.code, RPC_INVALID_REQUEST)
    RpcMessage(_) => abort("expected invalid request")
  }
  match parse_rpc_line("{\"jsonrpc\":\"1.0\",\"id\":1,\"method\":\"ping\"}") {
    RpcProtocolError(error) => assert_eq(error.code, RPC_INVALID_REQUEST)
    RpcMessage(_) => abort("expected invalid request")
  }
  match
    parse_rpc_line("{\"jsonrpc\":\"2.0\",\"id\":true,\"method\":\"ping\"}") {
    RpcProtocolError(error) => assert_eq(error.code, RPC_INVALID_REQUEST)
    RpcMessage(_) => abort("expected invalid request id")
  }
  let supported = negotiate_protocol_version(
    Some({ "protocolVersion": "2024-11-05" }),
  )
  assert_eq(supported, "2024-11-05")
  assert_eq(
    negotiate_protocol_version(Some({ "protocolVersion": "1999-01-01" })),
    MCP_PROTOCOL_VERSION,
  )
  assert_eq(negotiate_protocol_version(None), MCP_PROTOCOL_VERSION)
  assert_eq(MCP_PROTOCOL_VERSION, "2025-06-18")
  assert_true(supported_protocol_versions().contains("2025-06-18"))
}

///|
test "mcp tool definitions and param schema derivation" {
  let defs = tool_definitions()
  assert_eq(defs.length(), 22)
  let names : Array[String] = []
  for def in defs {
    match def {
      {
        "name": String(name),
        "description": String(desc),
        "inputSchema": { "type": "object", "additionalProperties": False, .. },
        ..
      } => {
        assert_true(!name.is_empty())
        assert_true(!desc.is_empty())
        names.push(name)
      }
      _ => abort("invalid tool definition: \{def.stringify()}")
    }
  }
  assert_eq(names, [
    "list_operators", "get_operator", "validate_pipeline", "run_pipeline", "get_run",
    "get_run_logs", "cancel_run", "worker_list", "worker_heartbeat", "knowledge_ingest",
    "knowledge_search", "knowledge_answer", "knowledge_hybrid_search", "knowledge_list",
    "knowledge_get", "knowledge_delete", "knowledge_batch_delete", "knowledge_stats",
    "knowledge_export", "knowledge_import", "knowledge_purge", "suggest_pipeline",
  ])
  for name in names {
    assert_true(is_known_tool(name))
  }
  assert_true(!is_known_tool("missing_tool"))

  let enum_spec = {
    ..@shared.ParamSpec::new(
      "mode",
      @shared.ParamType::Enum(["fast", "safe"]),
      false,
      "Execution mode",
    ),
    default_value: Some(@shared.ParamValue::EnumValue("safe")),
  }
  match param_spec_to_json_schema(enum_spec) {
    {
      "type": "string",
      "enum": Array(values),
      "default": "safe",
      "description": "Execution mode",
      ..
    } => {
      assert_eq(values.length(), 2)
      assert_eq(values[0], Json::string("fast"))
    }
    _ => abort("unexpected enum schema")
  }
  let int_spec = {
    ..@shared.ParamSpec::new("limit", @shared.ParamType::Int, true, "Limit"),
    default_value: Some(@shared.ParamValue::IntValue(5)),
    min_value: Some(1.0),
    max_value: Some(10.0),
  }
  let int_schema = param_spec_to_json_schema(int_spec)
  assert_true(
    int_schema
    is {
      "type": "integer",
      "minimum": Number(minimum, ..),
      "maximum": Number(maximum, ..),
      ..
    } &&
    minimum == 1.0 &&
    maximum == 10.0,
  )
  let flow = {
    ..@shared.ParamSpec::new("ratio", @shared.ParamType::Float, false, "Ratio"),
  }
  assert_true(param_spec_to_json_schema(flow) is { "type": "number", .. })
  let bool_spec = @shared.ParamSpec::new(
    "flag",
    @shared.ParamType::Bool,
    false,
    "Flag",
  )
  assert_true(param_spec_to_json_schema(bool_spec) is { "type": "boolean", .. })
  let path_spec = @shared.ParamSpec::new(
    "file",
    @shared.ParamType::Path,
    false,
    "File",
  )
  assert_true(
    param_spec_to_json_schema(path_spec)
    is { "type": "string", "format": "path", .. },
  )
  let json_spec = @shared.ParamSpec::new(
    "extra",
    @shared.ParamType::Json,
    false,
    "Extra",
  )
  assert_true(
    param_spec_to_json_schema(json_spec) is { "description": "Extra", .. } &&
    !(param_spec_to_json_schema(json_spec) is { "type": String(_), .. }),
  )
  let params_schema = operator_params_schema([int_spec, enum_spec])
  match params_schema {
    {
      "type": "object",
      "properties": Object(properties),
      "required": Array(required),
      "additionalProperties": False,
      ..
    } => {
      assert_true(properties.contains("limit"))
      assert_true(properties.contains("mode"))
      assert_eq(required.length(), 1)
      assert_eq(required[0], Json::string("limit"))
    }
    _ => abort("unexpected object schema")
  }
}

///|
test "mcp cli argument parsing" {
  match parse_mcp_args([]) {
    McpServe(data_dir) => assert_eq(data_dir, None)
    _ => abort("expected serve action")
  }
  match parse_mcp_args(["--data-dir", "  data-a  "]) {
    McpServe(data_dir) => assert_eq(data_dir, Some("data-a"))
    _ => abort("expected serve with data dir")
  }
  match parse_mcp_args(["--data-dir=data-b"]) {
    McpServe(data_dir) => assert_eq(data_dir, Some("data-b"))
    _ => abort("expected serve with inline data dir")
  }
  match parse_mcp_args(["--help"]) {
    McpHelp => ()
    _ => abort("expected help")
  }
  match parse_mcp_args(["--version"]) {
    McpVersion => ()
    _ => abort("expected version")
  }
  match parse_mcp_args(["--data-dir"]) {
    McpFail(message) => assert_true(message.contains("requires a value"))
    _ => abort("expected missing value failure")
  }
  match parse_mcp_args(["--unknown"]) {
    McpFail(message) => assert_true(message.contains("unknown argument"))
    _ => abort("expected unknown argument failure")
  }
  assert_true(mcp_help_text().contains("--data-dir"))
  assert_true(mcp_version_text().contains(@shared.OPFORGE_VERSION))
}

///|
async test "mcp server handshake listing and error mapping" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let init_line = mcp_rpc_line(
        1,
        "initialize",
        Some({
          "protocolVersion": "2025-03-26",
          "capabilities": {},
          "clientInfo": { "name": "test-client", "version": "1.0" },
        }),
      )
      let init_response = mcp_parse_response(
        handle_rpc_line(group, store, init_line),
      )
      match mcp_response_result(init_response) {
        {
          "protocolVersion": String(version),
          "capabilities": { "tools": Object(_), .. },
          "serverInfo": { "name": String(name), "version": String(sver), .. },
          ..
        } => {
          assert_eq(version, "2025-03-26")
          assert_eq(name, "opforge")
          assert_eq(sver, @shared.OPFORGE_VERSION)
        }
        _ => abort("unexpected initialize result")
      }
      let notification = handle_rpc_line(
        group,
        store,
        mcp_notification_line("notifications/initialized", None),
      )
      assert_eq(notification, None)
      let ping_response = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(2, "ping", None)),
      )
      match mcp_response_result(ping_response) {
        Object(map) => assert_eq(map.length(), 0)
        _ => abort("ping result must be empty object")
      }
      let list_response = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(3, "tools/list", None)),
      )
      match mcp_response_result(list_response) {
        { "tools": Array(tools), .. } => assert_eq(tools.length(), 22)
        _ => abort("missing tools list")
      }
      let unknown_method = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(4, "missing/method", None)),
      )
      assert_eq(mcp_response_error_code(unknown_method), RPC_METHOD_NOT_FOUND)
      let invalid_json = mcp_parse_response(
        handle_rpc_line(group, store, "{not json"),
      )
      assert_eq(mcp_response_error_code(invalid_json), RPC_PARSE_ERROR)
      match invalid_json {
        { "id": Null, "error": { "message": String(message), .. }, .. } =>
          assert_eq(message, "Parse error")
        _ => abort("parse error must use null id")
      }
      let unknown_tool = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(5, "missing_tool", Json::empty_object()),
        ),
      )
      assert_eq(mcp_response_error_code(unknown_tool), RPC_INVALID_PARAMS)
      let missing_name = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(6, "tools/call", Some({ "arguments": {} })),
        ),
      )
      assert_eq(mcp_response_error_code(missing_name), RPC_INVALID_PARAMS)
    })
  })
}

///|
async test "mcp tools call params and default arguments branches" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let missing_params = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(7, "tools/call", None)),
      )
      assert_eq(mcp_response_error_code(missing_params), RPC_INVALID_PARAMS)
      match missing_params {
        { "error": { "message": String(message), .. }, .. } =>
          assert_eq(message, "tools/call requires params")
        _ => abort("missing params error message")
      }
      let bad_params = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(8, "tools/call", Some(Json::string("not an object"))),
        ),
      )
      assert_eq(mcp_response_error_code(bad_params), RPC_INVALID_PARAMS)
      match bad_params {
        { "error": { "message": String(message), .. }, .. } =>
          assert_eq(message, "tools/call params must be an object")
        _ => abort("bad params error message")
      }
      let omitted_args = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(9, "tools/call", Some({ "name": "list_operators" })),
        ),
      )
      match mcp_tool_success(omitted_args) {
        { "items": Array(_), .. } => ()
        _ => abort("expected list_operators payload for omitted arguments")
      }
      let null_args = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(
            10,
            "tools/call",
            Some({ "name": "list_operators", "arguments": Json::null() }),
          ),
        ),
      )
      match mcp_tool_success(null_args) {
        { "items": Array(_), .. } => ()
        _ => abort("expected list_operators payload for null arguments")
      }
    })
  })
}

///|
async test "mcp tools list get operator and argument validation" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let list_line = mcp_tool_line(10, "list_operators", {
        "category": "text",
        "status": "ACTIVE",
        "page": 1,
        "page_size": 10,
      })
      let list_response = mcp_parse_response(
        handle_rpc_line(group, store, list_line),
      )
      let list_payload = mcp_tool_success(list_response)
      match list_payload {
        {
          "items": Array(items),
          "total": Number(total, ..),
          "page": Number(page, ..),
          "page_size": Number(size, ..),
          ..
        } => {
          assert_eq(total.to_int(), 1)
          assert_eq(page.to_int(), 1)
          assert_eq(size.to_int(), 10)
          assert_eq(items.length(), 1)
        }
        _ => abort("unexpected list result")
      }
      let get_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(11, "get_operator", { "id": "text.length" }),
        ),
      )
      let get_payload = mcp_tool_success(get_response)
      match get_payload {
        {
          "operator": { "id": "text.length", "version": "1.0.0", .. },
          "params_schema": {
            "type": "object",
            "properties": Object(props),
            "required": Array(required),
            ..
          },
          ..
        } => {
          assert_true(props.contains("text"))
          assert_true(props.contains("max_chars"))
          assert_eq(required.length(), 1)
        }
        _ => abort("unexpected get_operator payload")
      }
      let missing_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(12, "get_operator", { "id": "missing.op" }),
        ),
      )
      let (missing_code, _) = mcp_tool_failure(missing_response)
      assert_eq(missing_code, "NOT_FOUND")
      let bad_arg_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(13, "get_operator", { "id": 42 }),
        ),
      )
      let (bad_code, bad_message) = mcp_tool_failure(bad_arg_response)
      assert_eq(bad_code, "VALIDATION_ERROR")
      assert_true(bad_message.contains("must be a string"))
      let unknown_arg_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(14, "get_operator", {
            "id": "text.length",
            "bogus": true,
          }),
        ),
      )
      let (unknown_code, unknown_message) = mcp_tool_failure(
        unknown_arg_response,
      )
      assert_eq(unknown_code, "VALIDATION_ERROR")
      assert_true(unknown_message.contains("unknown argument"))
      let bad_arguments_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(
            15,
            "tools/call",
            Some({ "name": "list_operators", "arguments": "oops" }),
          ),
        ),
      )
      let (arguments_code, arguments_message) = mcp_tool_failure(
        bad_arguments_response,
      )
      assert_eq(arguments_code, "VALIDATION_ERROR")
      assert_true(arguments_message.contains("JSON object"))
      let bad_page_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(16, "list_operators", { "page": 0 }),
        ),
      )
      let (page_code, page_message) = mcp_tool_failure(bad_page_response)
      assert_eq(page_code, "VALIDATION_ERROR")
      assert_true(page_message.contains("page"))
    })
  })
}

///|
async test "mcp validate run poll logs and cancel flow" {
  with_mcp_store(async fn(store, dir) {
    @async.with_task_group(group => {
      let pipeline_json = mcp_count_pipeline().to_json()
      let validate_line = mcp_tool_line(20, "validate_pipeline", {
        "pipeline": pipeline_json,
      })
      let validate_payload = mcp_tool_success(
        mcp_parse_response(handle_rpc_line(group, store, validate_line)),
      )
      match validate_payload {
        {
          "valid": True,
          "errors": Array(errors),
          "warnings": Array(warnings),
          ..
        } => {
          assert_eq(errors.length(), 0)
          assert_eq(warnings.length(), 0)
        }
        _ => abort("expected valid pipeline report")
      }
      let invalid_pipeline = @shared.PipelineDefinition::linear(
        "bad-mcp",
        "Bad",
        [
          {
            ..@shared.StepSpec::new(
              "bad",
              @shared.OperatorRef::with_version("missing.op", "1.0.0"),
            ),
            outputs: [@shared.DataRef::new("out.txt")],
          },
        ],
      )
      let invalid_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(21, "validate_pipeline", {
              "pipeline": invalid_pipeline.to_json(),
            }),
          ),
        ),
      )
      match invalid_payload {
        { "valid": False, "errors": Array(errors), .. } =>
          assert_true(errors.length() > 0)
        _ => abort("expected invalid pipeline report")
      }
      let missing_pipeline_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(22, "validate_pipeline", {
            "pipeline_id": "missing-pipeline",
          }),
        ),
      )
      let (missing_code, _) = mcp_tool_failure(missing_pipeline_response)
      assert_eq(missing_code, "NOT_FOUND")

      let run_line = mcp_tool_line(30, "run_pipeline", {
        "pipeline": pipeline_json,
        "run_id": "run-mcp-1",
        "max_parallel_steps": 2,
      })
      let run_payload = mcp_tool_success(
        mcp_parse_response(handle_rpc_line(group, store, run_line)),
      )
      match run_payload {
        {
          "run_id": "run-mcp-1",
          "pipeline_id": "mcp-count",
          "status": "pending",
          ..
        } => ()
        _ =>
          abort("unexpected run_pipeline payload: \{run_payload.stringify()}")
      }
      let duplicate_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(31, "run_pipeline", {
            "pipeline": pipeline_json,
            "run_id": "run-mcp-1",
          }),
        ),
      )
      let (duplicate_code, _) = mcp_tool_failure(duplicate_response)
      assert_eq(duplicate_code, "CONFLICT")
      let invalid_run_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(32, "run_pipeline", {
            "pipeline": invalid_pipeline.to_json(),
          }),
        ),
      )
      let (invalid_run_code, _) = mcp_tool_failure(invalid_run_response)
      assert_eq(invalid_run_code, "VALIDATION_ERROR")
      let bad_timeout_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(33, "run_pipeline", {
            "pipeline": pipeline_json,
            "timeout_ms": 0,
          }),
        ),
      )
      let (bad_timeout_code, _) = mcp_tool_failure(bad_timeout_response)
      assert_eq(bad_timeout_code, "VALIDATION_ERROR")
      let record = mcp_wait_terminal(group, store, "run-mcp-1")
      assert_eq(record.status, @shared.RunStatus::Succeeded)
      assert_eq(record.steps[0].status, @shared.RunStatus::Succeeded)
      assert_eq(record.steps[0].output_refs.length(), 1)
      let logs_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(34, "get_run_logs", {
              "run_id": "run-mcp-1",
              "offset": 0,
            }),
          ),
        ),
      )
      match logs_payload {
        {
          "run_id": "run-mcp-1",
          "offset": Number(offset, ..),
          "next_offset": Number(next, ..),
          "content": String(content),
          "eof": True,
          ..
        } => {
          assert_eq(offset.to_int(), 0)
          assert_true(next.to_int() > 0)
          assert_true(content.contains("counted 5 character(s)"))
        }
        _ => abort("unexpected logs payload")
      }
      let step_logs_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(35, "get_run_logs", {
              "run_id": "run-mcp-1",
              "step_id": "count",
              "offset": 0,
            }),
          ),
        ),
      )
      match step_logs_payload {
        { "content": String(content), .. } =>
          assert_true(content.contains("counted 5 character(s)"))
        _ => abort("unexpected step logs payload")
      }
      let bad_offset_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(36, "get_run_logs", {
            "run_id": "run-mcp-1",
            "offset": -1,
          }),
        ),
      )
      let (offset_code, _) = mcp_tool_failure(bad_offset_response)
      assert_eq(offset_code, "VALIDATION_ERROR")
      let missing_run_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(37, "get_run", { "run_id": "missing" }),
        ),
      )
      let (missing_run_code, _) = mcp_tool_failure(missing_run_response)
      assert_eq(missing_run_code, "NOT_FOUND")

      // Run a saved pipeline id.
      match @runtime.save_pipeline(dir, mcp_count_pipeline()) {
        Ok(_) => ()
        Err(error) => abort("save pipeline failed: \{error.message}")
      }
      let saved_run_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(40, "run_pipeline", {
              "pipeline_id": "mcp-count",
              "run_id": "run-mcp-saved",
            }),
          ),
        ),
      )
      assert_true(saved_run_payload is { "run_id": "run-mcp-saved", .. })
      let saved_record = mcp_wait_terminal(group, store, "run-mcp-saved")
      assert_eq(saved_record.status, @shared.RunStatus::Succeeded)

      // Slow run cancellation flow.
      let slow_run_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(41, "run_pipeline", {
              "pipeline": mcp_slow_pipeline().to_json(),
              "run_id": "run-mcp-cancel",
            }),
          ),
        ),
      )
      match slow_run_payload {
        { "run_id": "run-mcp-cancel", .. } => ()
        _ => abort("missing slow run payload")
      }
      let mut running = false
      for _ in 0..<4000 {
        let record = mcp_get_run(group, store, "run-mcp-cancel")
        if record.status == @shared.RunStatus::Running &&
          record.steps.length() == 1 &&
          record.steps[0].status == @shared.RunStatus::Running {
          running = true
          break
        }
        @async.sleep(5)
      }
      assert_true(running)
      let cancel_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(42, "cancel_run", { "run_id": "run-mcp-cancel" }),
          ),
        ),
      )
      assert_true(cancel_payload is { "id": "run-mcp-cancel", .. })
      let cancelled = mcp_wait_terminal(group, store, "run-mcp-cancel")
      assert_eq(cancelled.status, @shared.RunStatus::Cancelled)
      assert_eq(cancelled.steps[0].status, @shared.RunStatus::Cancelled)
      let cancel_logs = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(43, "get_run_logs", {
              "run_id": "run-mcp-cancel",
              "step_id": "slow",
              "offset": 0,
            }),
          ),
        ),
      )
      assert_true(cancel_logs is { "content": String(_), .. })
      let cancel_missing_response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_tool_line(44, "cancel_run", { "run_id": "missing" }),
        ),
      )
      let (cancel_missing_code, _) = mcp_tool_failure(cancel_missing_response)
      assert_eq(cancel_missing_code, "NOT_FOUND")
    })
  })
}

///|
async test "mcp worker list heartbeat and run routing admission" {
  with_mcp_store(async fn(store, dir) {
    @async.with_task_group(group => {
      // Empty registry lists no workers.
      let empty_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(group, store, mcp_tool_line(50, "worker_list", {})),
        ),
      )
      match empty_payload {
        Array(items) => assert_eq(items.length(), 0)
        _ => abort("expected empty worker array")
      }
      // worker_list rejects unexpected arguments.
      let (list_bad_code, _) = mcp_tool_failure(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(51, "worker_list", { "unknown": 1 }),
          ),
        ),
      )
      assert_eq(list_bad_code, "VALIDATION_ERROR")

      // Register a worker directly through the runtime store.
      let descriptor = @shared.WorkerDescriptor::new("w-mcp", "MCP Worker")
      match @runtime.register_worker(dir, descriptor, @async.now()) {
        Ok(_) => ()
        Err(error) => abort("register worker failed: \{error.message}")
      }
      let list_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(group, store, mcp_tool_line(52, "worker_list", {})),
        ),
      )
      match list_payload {
        Array(items) => {
          assert_eq(items.length(), 1)
          assert_true(items[0] is { "id": "w-mcp", "status": "Active", .. })
        }
        _ => abort("expected one worker")
      }

      // Heartbeat refreshes a known worker.
      let heartbeat_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(53, "worker_heartbeat", { "worker_id": "w-mcp" }),
          ),
        ),
      )
      assert_true(
        heartbeat_payload is { "id": "w-mcp", "status": "Active", .. },
      )
      // Unknown worker heartbeat reports not found.
      let (hb_missing_code, _) = mcp_tool_failure(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(54, "worker_heartbeat", { "worker_id": "missing" }),
          ),
        ),
      )
      assert_eq(hb_missing_code, "NOT_FOUND")
      // Missing worker_id argument is a validation error.
      let (hb_bad_code, _) = mcp_tool_failure(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(55, "worker_heartbeat", {}),
          ),
        ),
      )
      assert_eq(hb_bad_code, "VALIDATION_ERROR")

      // A run routed to the active worker stamps worker_id on the record.
      let routed_payload = mcp_tool_success(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(56, "run_pipeline", {
              "pipeline": mcp_count_pipeline().to_json(),
              "run_id": "run-mcp-worker",
              "worker_id": "w-mcp",
            }),
          ),
        ),
      )
      assert_true(routed_payload is { "run_id": "run-mcp-worker", .. })
      let routed_record = mcp_wait_terminal(group, store, "run-mcp-worker")
      assert_eq(routed_record.status, @shared.RunStatus::Succeeded)
      assert_eq(routed_record.worker_id, Some("w-mcp"))

      // Routing to an unknown worker is rejected before submission.
      let (unknown_code, _) = mcp_tool_failure(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(57, "run_pipeline", {
              "pipeline": mcp_count_pipeline().to_json(),
              "run_id": "run-mcp-unknown-worker",
              "worker_id": "missing",
            }),
          ),
        ),
      )
      assert_eq(unknown_code, "NOT_FOUND")

      // An offline worker (stale heartbeat) is rejected with a conflict.
      let stale : @shared.WorkerDescriptor = {
        ..@shared.WorkerDescriptor::new("w-stale", "Stale Worker"),
        last_heartbeat_at: 0L,
        registered_at: 0L,
      }
      match @runtime.save_workers(dir, [stale]) {
        Ok(_) => ()
        Err(error) => abort("save stale worker failed: \{error.message}")
      }
      let (offline_code, _) = mcp_tool_failure(
        mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_tool_line(58, "run_pipeline", {
              "pipeline": mcp_count_pipeline().to_json(),
              "run_id": "run-mcp-offline-worker",
              "worker_id": "w-stale",
            }),
          ),
        ),
      )
      assert_eq(offline_code, "CONFLICT")
    })
  })
}

///|
test "mcp cli rejects empty data-dir values" {
  match parse_mcp_args(["--data-dir", "   "]) {
    McpFail(message) => assert_true(message.contains("non-empty"))
    _ => abort("expected empty data-dir failure")
  }
  match parse_mcp_args(["--data-dir="]) {
    McpFail(message) => assert_true(message.contains("non-empty"))
    _ => abort("expected inline empty data-dir failure")
  }
}

///|
test "param value to schema json covers string float and path" {
  assert_eq(
    param_value_to_schema_json(@shared.ParamValue::StringValue("hi")).stringify(),
    "\"hi\"",
  )
  assert_true(
    param_value_to_schema_json(@shared.ParamValue::FloatValue(1.5))
    .stringify()
    .length() >
    0,
  )
  assert_eq(
    param_value_to_schema_json(@shared.ParamValue::PathValue("a/b")).stringify(),
    "\"a/b\"",
  )
}

///|
test "tool outcome error code ignores non-error-shaped payloads" {
  let err_like : ToolOutcome = { is_error: true, payload: Json::null(), }
  match tool_outcome_error_code(err_like) {
    None => ()
    Some(_) => abort("expected none for non-error payload")
  }
  let ok : ToolOutcome = { is_error: false, payload: Json::null(), }
  match tool_outcome_error_code(ok) {
    None => ()
    Some(_) => abort("expected none for non-error outcome")
  }
}

///|
test "param value to schema json covers bool and json variants" {
  assert_eq(
    param_value_to_schema_json(@shared.ParamValue::BoolValue(true)).stringify(),
    "true",
  )
  let jv : Json = { "a": 1 }
  assert_true(
    param_value_to_schema_json(@shared.ParamValue::JsonValue(jv))
    .stringify()
    .length() >
    0,
  )
}

///|
test "parse_rpc_line rejects lines exceeding json depth limits" {
  match parse_rpc_line("[".repeat(100)) {
    RpcProtocolError(error) => assert_eq(error.code, RPC_PARSE_ERROR)
    RpcMessage(_) => abort("expected parse error for oversized depth")
  }
}

///|
test "tool argument coercion helpers cover edge branches" {
  match tool_arguments(Json::null()) {
    Ok(_) => ()
    Err(e) => abort("expected empty map: \{e}")
  }
  match tool_arguments(Json::string("x")) {
    Err(_) => ()
    Ok(_) => abort("expected error for non-object args")
  }
  match opt_trimmed_string_field(Map([("k", Json::string("   "))]), "k") {
    Ok(None) => ()
    Ok(Some(_)) => abort("expected None for whitespace string")
    Err(e) => abort("unexpected error: \{e}")
  }
  let empty : Map[String, Json] = Map([])
  match required_trimmed_string_field(empty, "k") {
    Err(_) => ()
    Ok(_) => abort("expected missing required error")
  }
  match opt_int_field(Map([("n", Json::number(1.5))]), "n") {
    Err(_) => ()
    Ok(_) => abort("expected non-integer error")
  }
  match opt_int_field(Map([("n", Json::string("x"))]), "n") {
    Err(_) => ()
    Ok(_) => abort("expected non-number error")
  }
  match opt_int_field(empty, "n") {
    Ok(None) => ()
    _ => abort("expected None for missing int")
  }
  match opt_object_field(Map([("o", Json::string("x"))]), "o") {
    Err(_) => ()
    Ok(_) => abort("expected non-object error")
  }
  match parse_operator_status_arg("draft") {
    Ok(status) => assert_eq(status, @shared.OperatorStatus::Draft)
    Err(_) => abort("expected draft status")
  }
  match parse_operator_status_arg("deprecated") {
    Ok(status) => assert_eq(status, @shared.OperatorStatus::Deprecated)
    Err(_) => abort("expected deprecated status")
  }
  match parse_operator_status_arg("bogus") {
    Err(_) => ()
    Ok(_) => abort("expected unknown status error")
  }
}

///|
test "run options and pipeline decode helpers cover branches" {
  // valid positive options -> Some branches
  match
    parse_run_options_arguments(
      Map([
        ("timeout_ms", Json::number(100.0)),
        ("run_timeout_ms", Json::number(200.0)),
        ("max_retries", Json::number(2.0)),
        ("max_parallel_steps", Json::number(3.0)),
      ]),
    ) {
    Ok(options) => assert_eq(options.max_parallel_steps, 3)
    Err(e) => abort("expected ok options: \{e}")
  }
  // default parallelism is sequential
  match parse_run_options_arguments(Map([])) {
    Ok(options) => assert_eq(options.max_parallel_steps, 1)
    Err(e) => abort("expected default options: \{e}")
  }
  // non-positive max_parallel_steps -> Err
  match
    parse_run_options_arguments(
      Map([("max_parallel_steps", Json::number(0.0))]),
    ) {
    Err(_) => ()
    Ok(_) => abort("expected zero parallelism error")
  }
  // bad max_parallel_steps type -> Err
  match
    parse_run_options_arguments(
      Map([("max_parallel_steps", Json::string("x"))]),
    ) {
    Err(_) => ()
    Ok(_) => abort("expected bad parallelism type error")
  }
  // bad timeout type -> Err
  match parse_run_options_arguments(Map([("timeout_ms", Json::string("x"))])) {
    Err(_) => ()
    Ok(_) => abort("expected bad timeout error")
  }
  // negative max_retries -> Err
  match
    parse_run_options_arguments(Map([("max_retries", Json::number(-1.0))])) {
    Err(_) => ()
    Ok(_) => abort("expected negative retries error")
  }
  // invalid pipeline json -> Err
  match decode_pipeline_argument(Json::null()) {
    Err(_) => ()
    Ok(_) => abort("expected invalid pipeline error")
  }
}

///|
test "run_pipeline schema exposes max_parallel_steps" {
  match run_pipeline_tool() {
    {
      "inputSchema": {
        "properties": {
          "max_parallel_steps": { "type": "integer", "minimum": 1, .. },
          ..
        },
        ..
      },
      ..
    } => ()
    def => abort("missing max_parallel_steps schema: \{def.stringify()}")
  }
}

///|
test "negotiate protocol version ignores non-string request" {
  assert_eq(
    negotiate_protocol_version(Some({ "protocolVersion": 123 })),
    MCP_PROTOCOL_VERSION,
  )
}

///|
test "parse_rpc_line rejects missing jsonrpc version or method" {
  match parse_rpc_line("{\"method\":\"ping\"}") {
    RpcProtocolError(error) => assert_eq(error.code, RPC_INVALID_REQUEST)
    RpcMessage(_) => abort("expected invalid request for missing jsonrpc")
  }
  match parse_rpc_line("{\"jsonrpc\":\"2.0\"}") {
    RpcProtocolError(error) => assert_eq(error.code, RPC_INVALID_REQUEST)
    RpcMessage(_) => abort("expected invalid request for missing method")
  }
}

///|
fn mcp_expect_validation(outcome : ToolOutcome) -> Unit raise {
  assert_true(outcome.is_error)
  match outcome.payload {
    { "error": { "code": String(code), .. }, .. } =>
      assert_eq(code, "VALIDATION_ERROR")
    _ =>
      abort("expected validation error payload: \{outcome.payload.stringify()}")
  }
}

///|
async test "mcp tool argument validation covers all seven tools" {
  assert_eq(
    validation_report_message(@shared.ValidationReport::new([], [])),
    "pipeline validation failed",
  )
  match
    parse_run_options_arguments(Map([("run_timeout_ms", Json::string("x"))])) {
    Err(_) => ()
    Ok(_) => abort("expected bad run_timeout_ms type error")
  }
  match
    parse_run_options_arguments(Map([("run_timeout_ms", Json::number(0.0))])) {
    Err(_) => ()
    Ok(_) => abort("expected non-positive run_timeout_ms error")
  }
  match parse_run_options_arguments(Map([("max_retries", Json::string("x"))])) {
    Err(_) => ()
    Ok(_) => abort("expected bad max_retries type error")
  }
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let bad_cases : Array[(String, Json)] = [
        ("list_operators", { "unknown": 1 }),
        ("list_operators", { "category": 1 }),
        ("list_operators", { "modality": 1 }),
        ("list_operators", { "tag": 1 }),
        ("list_operators", { "keyword": 1 }),
        ("list_operators", { "status": 1 }),
        ("list_operators", { "status": "bogus" }),
        ("list_operators", { "page": "x" }),
        ("list_operators", { "page_size": "x" }),
        ("get_operator", { "id": "text.length", "version": 1 }),
        ("validate_pipeline", { "unknown": 1 }),
        ("validate_pipeline", { "pipeline": 1 }),
        ("validate_pipeline", { "pipeline_id": 1 }),
        ("validate_pipeline", { "pipeline": {}, "pipeline_id": "p1" }),
        ("run_pipeline", { "unknown": 1 }),
        ("run_pipeline", { "pipeline": 1 }),
        ("run_pipeline", { "run_id": 1 }),
        ("get_run", { "unknown": 1 }),
        ("get_run", { "run_id": 1 }),
        ("get_run_logs", { "unknown": 1 }),
        ("get_run_logs", { "run_id": 1 }),
        ("get_run_logs", { "run_id": "missing", "step_id": 1 }),
        ("get_run_logs", { "run_id": "missing", "offset": "x" }),
        ("cancel_run", { "unknown": 1 }),
        ("cancel_run", { "run_id": 1 }),
        ("unknown_tool", {}),
      ]
      for (name, args) in bad_cases {
        mcp_expect_validation(call_tool(group, store, name, args))
      }
      // Valid pipeline without run_id exercises generated run_id path.
      let auto_run = call_tool(group, store, "run_pipeline", {
        "pipeline": @json.ToJson::to_json(mcp_count_pipeline()),
      })
      assert_true(!auto_run.is_error)
      // Missing run record exercises read_run_logs error mapping.
      let missing_logs = call_tool(group, store, "get_run_logs", {
        "run_id": "missing",
      })
      assert_true(missing_logs.is_error)
      match missing_logs.payload {
        { "error": { "code": String(code), .. }, .. } =>
          assert_eq(code, "NOT_FOUND")
        _ => abort("expected NOT_FOUND for missing run logs")
      }
    })
  })
}

///|
async test "mcp knowledge ingest search list and get roundtrip" {
  with_mcp_store(async fn(store, dir) {
    @async.with_task_group(group => {
      let ingested = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-mcp",
        "title": "OpForge MCP Knowledge",
        "source": "knowledge/mcp.md",
        "tags": ["mcp", "rag"],
        "content": "MCP exposes knowledge_search.\n\nUse knowledge_get for full text.",
      })
      assert_true(!ingested.is_error)
      match ingested.payload {
        {
          "schema_version": "1.0",
          "id": "kb-mcp",
          "title": "OpForge MCP Knowledge",
          "chunk_count": Number(chunks, ..),
          ..
        } => assert_eq(chunks.to_int(), 2)
        _ => abort("unexpected ingest payload: \{ingested.payload.stringify()}")
      }
      let searched = call_tool(group, store, "knowledge_search", {
        "query": "knowledge search",
        "limit": 3,
      })
      assert_true(!searched.is_error)
      match searched.payload {
        { "hits": Array(hits), "total_documents": Number(docs, ..), .. } => {
          assert_eq(docs.to_int(), 1)
          assert_true(hits.length() >= 1)
          match hits[0] {
            {
              "document_id": "kb-mcp",
              "title": "OpForge MCP Knowledge",
              "source": "knowledge/mcp.md",
              "snippet": String(snippet),
              ..
            } => assert_true(snippet.contains("knowledge"))
            _ => abort("unexpected search hit: \{hits[0].stringify()}")
          }
        }
        _ => abort("unexpected search payload: \{searched.payload.stringify()}")
      }
      let listed = call_tool(group, store, "knowledge_list", {})
      assert_true(!listed.is_error)
      match listed.payload {
        Array(items) => {
          assert_eq(items.length(), 1)
          assert_true(items[0] is { "id": "kb-mcp", .. })
        }
        _ => abort("expected knowledge array")
      }
      let paged = call_tool(group, store, "knowledge_list", {
        "page": 1,
        "page_size": 1,
        "tag": "mcp",
      })
      assert_true(!paged.is_error)
      match paged.payload {
        {
          "documents": Array(items),
          "total": Number(total, ..),
          "page": Number(page, ..),
          "page_size": Number(page_size, ..),
          "has_more": False,
          ..
        } => {
          assert_eq(total.to_int(), 1)
          assert_eq(page.to_int(), 1)
          assert_eq(page_size.to_int(), 1)
          assert_eq(items.length(), 1)
          assert_true(items[0] is { "id": "kb-mcp", .. })
        }
        _ => abort("unexpected knowledge page: \{paged.payload.stringify()}")
      }
      let got = call_tool(group, store, "knowledge_get", { "id": "kb-mcp" })
      assert_true(!got.is_error)
      assert_true(
        got.payload is { "id": "kb-mcp", "content": String(content), .. } &&
        content.contains("knowledge_get"),
      )
      let bad_ingest = call_tool(group, store, "knowledge_ingest", {
        "id": "bad/id",
        "title": "Bad Id",
        "content": "Body.",
      })
      assert_true(bad_ingest.is_error)
      match bad_ingest.payload {
        { "error": { "code": String(code), .. }, .. } =>
          assert_eq(code, "VALIDATION_ERROR")
        _ => abort("expected validation error for bad knowledge id")
      }
      let bad_args = call_tool(group, store, "knowledge_list", { "x": 1 })
      assert_true(bad_args.is_error)
      let bad_page = call_tool(group, store, "knowledge_list", { "page": 0 })
      assert_true(bad_page.is_error)
      assert_true(
        bad_page.payload is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let bad_page_type = call_tool(group, store, "knowledge_list", {
        "page_size": "many",
      })
      assert_true(bad_page_type.is_error)
      let bad_tag = call_tool(group, store, "knowledge_list", { "tag": "   " })
      assert_true(bad_tag.is_error)
      let bad_tags = call_tool(group, store, "knowledge_ingest", {
        "title": "Bad Tags",
        "tags": ["ok", 1],
        "content": "Body.",
      })
      assert_true(bad_tags.is_error)
      let missing = call_tool(group, store, "knowledge_get", { "id": "missing" })
      assert_true(missing.is_error)
      match missing.payload {
        { "error": { "code": String(code), .. }, .. } =>
          assert_eq(code, "NOT_FOUND")
        _ => abort("expected NOT_FOUND for missing knowledge")
      }
      let invalid_search = call_tool(group, store, "knowledge_search", {
        "query": "x",
        "limit": 99,
      })
      assert_true(invalid_search.is_error)
      assert_true(
        @fs.exists(@runtime.knowledge_file_path(dir, "kb-mcp")) catch {
          _ => false
        },
      )
      let default_search = call_tool(group, store, "knowledge_search", {
        "query": "knowledge",
      })
      assert_true(!default_search.is_error)
      let bad_ingest_args = call_tool(group, store, "knowledge_ingest", {
        "title": "Missing Content",
      })
      assert_true(bad_ingest_args.is_error)
      let bad_ingest_extra = call_tool(group, store, "knowledge_ingest", {
        "title": "Extra",
        "content": "Body.",
        "extra": 1,
      })
      assert_true(bad_ingest_extra.is_error)
      let bad_ingest_types = call_tool(group, store, "knowledge_ingest", {
        "title": "Bad Types",
        "content": "Body.",
        "id": 7,
        "source": 8,
        "tags": "not-array",
      })
      assert_true(bad_ingest_types.is_error)
      let bad_search_args = call_tool(group, store, "knowledge_search", {
        "limit": 3,
      })
      assert_true(bad_search_args.is_error)
      let bad_search_extra = call_tool(group, store, "knowledge_search", {
        "query": "knowledge",
        "extra": 1,
      })
      assert_true(bad_search_extra.is_error)
      let bad_search_limit = call_tool(group, store, "knowledge_search", {
        "query": "knowledge",
        "limit": "five",
      })
      assert_true(bad_search_limit.is_error)
      let bad_get_extra = call_tool(group, store, "knowledge_get", {
        "id": "kb-mcp",
        "extra": 1,
      })
      assert_true(bad_get_extra.is_error)
      let bad_get_missing = call_tool(group, store, "knowledge_get", {})
      assert_true(bad_get_missing.is_error)
      let bad_get_type = call_tool(group, store, "knowledge_get", { "id": 9 })
      assert_true(bad_get_type.is_error)
      let bad_delete_extra = call_tool(group, store, "knowledge_delete", {
        "id": "kb-mcp",
        "extra": 1,
      })
      assert_true(bad_delete_extra.is_error)
      let bad_delete_missing = call_tool(group, store, "knowledge_delete", {})
      assert_true(bad_delete_missing.is_error)
      let bad_delete_type = call_tool(group, store, "knowledge_delete", {
        "id": 3,
      })
      assert_true(bad_delete_type.is_error)
      let deleted = call_tool(group, store, "knowledge_delete", {
        "id": "kb-mcp",
      })
      assert_true(!deleted.is_error)
      assert_true(
        deleted.payload
        is { "id": "kb-mcp", "title": "OpForge MCP Knowledge", .. },
      )
      let deleted_exists = @fs.exists(
        @runtime.knowledge_file_path(dir, "kb-mcp"),
      ) catch {
        _ => true
      }
      assert_true(!deleted_exists)
      let after_delete_list = call_tool(group, store, "knowledge_list", {})
      assert_true(!after_delete_list.is_error)
      match after_delete_list.payload {
        Array(items) => assert_eq(items.length(), 0)
        _ => abort("expected empty knowledge array after delete")
      }
      let after_delete_search = call_tool(group, store, "knowledge_search", {
        "query": "knowledge",
      })
      assert_true(!after_delete_search.is_error)
      match after_delete_search.payload {
        { "hits": Array(hits), "total_documents": Number(docs, ..), .. } => {
          assert_eq(docs.to_int(), 0)
          assert_eq(hits.length(), 0)
        }
        _ => abort("unexpected post-delete search payload")
      }
      let repeated_delete = call_tool(group, store, "knowledge_delete", {
        "id": "kb-mcp",
      })
      assert_true(repeated_delete.is_error)
      assert_true(
        repeated_delete.payload is { "error": { "code": "NOT_FOUND", .. }, .. },
      )
      let resource_after_delete = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(
            15,
            "resources/read",
            Some({ "uri": "opforge://knowledge/kb-mcp" }),
          ),
        ),
      )
      assert_eq(
        mcp_response_error_code(resource_after_delete),
        RPC_RESOURCE_NOT_FOUND,
      )
    })
  })
}

///|
async test "mcp knowledge batch delete and stats roundtrip" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let first = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-a",
        "title": "Alpha",
        "tags": ["ops", "rag"],
        "content": "Alpha body.",
      })
      assert_true(!first.is_error)
      let second = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-b",
        "title": "Beta",
        "tags": ["ops"],
        "content": "Beta body.",
      })
      assert_true(!second.is_error)
      let third = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-c",
        "title": "Gamma",
        "tags": ["rag"],
        "content": "Gamma body.",
      })
      assert_true(!third.is_error)
      let initial_stats = call_tool(group, store, "knowledge_stats", {})
      assert_true(!initial_stats.is_error)
      match initial_stats.payload {
        {
          "document_count": Number(documents, ..),
          "chunk_count": Number(chunks, ..),
          "tag_count": Number(tag_count, ..),
          "tags": Array(tags),
          ..
        } => {
          assert_eq(documents.to_int(), 3)
          assert_eq(chunks.to_int(), 3)
          assert_eq(tag_count.to_int(), 2)
          assert_eq(tags.length(), 2)
          assert_true(
            tags[0] is { "tag": "ops", "document_count": Number(2, ..), .. },
          )
          assert_true(
            tags[1] is { "tag": "rag", "document_count": Number(2, ..), .. },
          )
        }
        _ =>
          abort(
            "unexpected stats payload: \{initial_stats.payload.stringify()}",
          )
      }
      let extra_stats = call_tool(group, store, "knowledge_stats", { "x": 1 })
      assert_true(extra_stats.is_error)
      assert_true(
        extra_stats.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let missing_ids = call_tool(group, store, "knowledge_batch_delete", {})
      assert_true(missing_ids.is_error)
      assert_true(
        missing_ids.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let wrong_type = call_tool(group, store, "knowledge_batch_delete", {
        "ids": "kb-a",
      })
      assert_true(wrong_type.is_error)
      let wrong_item = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["kb-a", 1],
      })
      assert_true(wrong_item.is_error)
      let empty_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": [],
      })
      assert_true(empty_batch.is_error)
      assert_true(
        empty_batch.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let duplicate_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["kb-a", "kb-a"],
      })
      assert_true(duplicate_batch.is_error)
      let invalid_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["bad/id"],
      })
      assert_true(invalid_batch.is_error)
      let too_many : Array[Json] = []
      for index in 0..<101 {
        too_many.push(Json::string("kb-\{index}"))
      }
      let overflow_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": Json::array(too_many),
      })
      assert_true(overflow_batch.is_error)
      let extra_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["kb-a"],
        "force": true,
      })
      assert_true(extra_batch.is_error)
      let batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["kb-b", "kb-missing", "kb-a"],
      })
      assert_true(!batch.is_error)
      match batch.payload {
        {
          "deleted_documents": Array(deleted),
          "missing_ids": Array(missing),
          "deleted_count": Number(deleted_count, ..),
          "missing_count": Number(missing_count, ..),
          ..
        } => {
          assert_eq(deleted_count.to_int(), 2)
          assert_eq(missing_count.to_int(), 1)
          assert_eq(deleted.length(), 2)
          assert_true(deleted[0] is { "id": "kb-b", .. })
          assert_true(deleted[1] is { "id": "kb-a", .. })
          assert_eq(missing.length(), 1)
          assert_eq(missing[0], Json::string("kb-missing"))
        }
        _ =>
          abort("unexpected batch delete payload: \{batch.payload.stringify()}")
      }
      let after_stats = call_tool(group, store, "knowledge_stats", {})
      assert_true(!after_stats.is_error)
      match after_stats.payload {
        {
          "document_count": Number(documents, ..),
          "chunk_count": Number(chunks, ..),
          "tag_count": Number(tag_count, ..),
          "tags": Array(tags),
          ..
        } => {
          assert_eq(documents.to_int(), 1)
          assert_eq(chunks.to_int(), 1)
          assert_eq(tag_count.to_int(), 1)
          assert_eq(tags.length(), 1)
          assert_true(
            tags[0] is { "tag": "rag", "document_count": Number(1, ..), .. },
          )
        }
        _ =>
          abort(
            "unexpected stats payload after delete: \{after_stats.payload.stringify()}",
          )
      }
      let repeated_batch = call_tool(group, store, "knowledge_batch_delete", {
        "ids": ["kb-b", "kb-a"],
      })
      assert_true(!repeated_batch.is_error)
      match repeated_batch.payload {
        {
          "deleted_documents": Array(deleted),
          "missing_ids": Array(missing),
          "deleted_count": Number(deleted_count, ..),
          "missing_count": Number(missing_count, ..),
          ..
        } => {
          assert_eq(deleted.length(), 0)
          assert_eq(deleted_count.to_int(), 0)
          assert_eq(missing.length(), 2)
          assert_eq(missing_count.to_int(), 2)
        }
        _ =>
          abort(
            "unexpected repeated batch delete payload: \{repeated_batch.payload.stringify()}",
          )
      }
    })
  })
}

///|
async fn with_mcp_agent_root(run : async (String) -> Unit) -> Unit {
  let root = @fs.tmpdir(prefix="opforge-agent-")
  defer (@fs.remove(root, recursive=true, allow_missing=true) catch { _ => () })
  @fs.mkdir("\{root}/knowledge", recursive=true, allow_existing=true)
  @fs.mkdir("\{root}/skills/opforge", recursive=true, allow_existing=true)
  @fs.mkdir("\{root}/knowledge/subdir", recursive=true, allow_existing=true)
  @fs.write_text(
    "\{root}/knowledge/a.md",
    "# Alpha Guide\n\nAlpha resource content.\n",
  )
  @fs.write_text("\{root}/knowledge/b.md", "No heading content\n")
  @fs.write_text("\{root}/knowledge/notes.txt", "not markdown\n")
  @fs.write_text("\{root}/knowledge/bad..md", "# Bad\n")
  @fs.write_text(
    "\{root}/skills/opforge/SKILL.md",
    "---\nname: opforge\n---\n# Skill Fixture\nUse tools.\n",
  )
  @fs.write_text(
    "\{root}/skills/opforge/rules.md",
    "# Rules Fixture\n\n## R1 Tool Truth\nDo not invent tools.\n",
  )
  let previous = @env.get_env_var("OPFORGE_AGENT_ROOT")
  @env.set_env_var("OPFORGE_AGENT_ROOT", root)
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_AGENT_ROOT", value)
    None => @env.unset_env_var("OPFORGE_AGENT_ROOT")
  })
  run(root)
}

///|
async test "mcp initialize advertises resources and prompts capabilities" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let response = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(
            1,
            "initialize",
            Some({ "protocolVersion": "2025-06-18" }),
          ),
        ),
      )
      match mcp_response_result(response) {
        {
          "protocolVersion": String(version),
          "capabilities": {
            "tools": Object(_),
            "resources": { "subscribe": False, "listChanged": False, .. },
            "prompts": { "listChanged": False, .. },
            ..
          },
          "instructions": String(instructions),
          ..
        } => {
          assert_eq(version, "2025-06-18")
          assert_true(instructions.contains("resources"))
          assert_true(instructions.contains("prompts"))
        }
        _ =>
          abort(
            "missing resources/prompts capabilities: \{response.stringify()}",
          )
      }
    })
  })
}

///|
async fn mcp_case_resources_list() -> Unit {
  with_mcp_store(async fn(store, _dir) {
    with_mcp_agent_root(async fn(_root) {
      @async.with_task_group(group => {
        let ingest = call_tool(group, store, "knowledge_ingest", {
          "id": "kb-res",
          "title": "Stored Resource",
          "source": "knowledge/stored.md",
          "tags": ["resource"],
          "content": "Stored resource body with citation text.",
        })
        assert_true(!ingest.is_error)
        let ok = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(2, "resources/list", Some(Json::empty_object())),
          ),
        )
        match mcp_response_result(ok) {
          { "resources": Array(items), .. } => {
            assert_eq(items.length(), 3)
            match items[0] {
              {
                "uri": "opforge://knowledge/kb-res",
                "name": "knowledge:kb-res",
                "title": "Stored Resource",
                "description": "knowledge/stored.md",
                "mimeType": "text/plain",
                ..
              } => ()
              _ => abort("unexpected stored resource: \{items[0].stringify()}")
            }
            match items[1] {
              {
                "uri": "opforge://knowledge/file/a.md",
                "name": "knowledge-file:a.md",
                "title": "Alpha Guide",
                "description": "Shipped OpForge knowledge document",
                "mimeType": "text/markdown",
                ..
              } => ()
              _ =>
                abort("unexpected shipped resource a: \{items[1].stringify()}")
            }
            match items[2] {
              {
                "uri": "opforge://knowledge/file/b.md",
                "name": "knowledge-file:b.md",
                "title": "b.md",
                ..
              } => ()
              _ =>
                abort("unexpected shipped resource b: \{items[2].stringify()}")
            }
          }
          _ => abort("missing resources list: \{ok.stringify()}")
        }
        let without_params = mcp_parse_response(
          handle_rpc_line(group, store, mcp_rpc_line(3, "resources/list", None)),
        )
        assert_true(
          without_params is { "result": { "resources": Array(_), .. }, .. },
        )
        let bad_params = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(4, "resources/list", Some(Json::string("bad"))),
          ),
        )
        assert_eq(mcp_response_error_code(bad_params), RPC_INVALID_PARAMS)
      })
    })
  })
}

///|
async fn mcp_case_resources_read() -> Unit {
  with_mcp_store(async fn(store, _dir) {
    with_mcp_agent_root(async fn(_root) {
      @async.with_task_group(group => {
        let ingest = call_tool(group, store, "knowledge_ingest", {
          "id": "kb-read",
          "title": "Stored Read",
          "content": "Stored read body.",
        })
        assert_true(!ingest.is_error)
        let stored = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(
              5,
              "resources/read",
              Some({ "uri": "opforge://knowledge/kb-read" }),
            ),
          ),
        )
        match mcp_response_result(stored) {
          { "contents": Array(contents), .. } => {
            assert_eq(contents.length(), 1)
            match contents[0] {
              {
                "uri": "opforge://knowledge/kb-read",
                "mimeType": "text/plain",
                "text": "Stored read body.",
                ..
              } => ()
              _ => abort("unexpected stored read: \{contents[0].stringify()}")
            }
          }
          _ => abort("missing contents: \{stored.stringify()}")
        }
        let shipped = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(
              6,
              "resources/read",
              Some({ "uri": "opforge://knowledge/file/a.md" }),
            ),
          ),
        )
        match mcp_response_result(shipped) {
          { "contents": Array(contents), .. } =>
            match contents[0] {
              {
                "uri": "opforge://knowledge/file/a.md",
                "mimeType": String(mime),
                "text": String(text),
                ..
              } => {
                assert_eq(mime, "text/markdown")
                assert_eq(text, "# Alpha Guide\n\nAlpha resource content.\n")
              }
              _ => abort("unexpected shipped read: \{contents[0].stringify()}")
            }
          _ => abort("missing shipped contents: \{shipped.stringify()}")
        }
        let bad_params = [
          None,
          Some(Json::string("x")),
          Some({}),
          Some({ "uri": 7 }),
          Some({ "uri": "" }),
          Some({ "uri": "   " }),
        ]
        for params in bad_params {
          let response = mcp_parse_response(
            handle_rpc_line(
              group,
              store,
              mcp_rpc_line(7, "resources/read", params),
            ),
          )
          assert_eq(mcp_response_error_code(response), RPC_INVALID_PARAMS)
        }
        let not_found_uris = [
          "opforge://other/x", "opforge://knowledge/file/../SKILL.md", "opforge://knowledge/file/bad..md",
          "opforge://knowledge/file/subdir/x.md", "opforge://knowledge/..%2F..",
          "opforge://knowledge/bad/id", "opforge://knowledge/missing", "opforge://knowledge/file/missing.md",
        ]
        for uri in not_found_uris {
          let response = mcp_parse_response(
            handle_rpc_line(
              group,
              store,
              mcp_rpc_line(8, "resources/read", Some({ "uri": uri })),
            ),
          )
          // Freeze the wire protocol code (-32002), not only the symbolic constant.
          assert_eq(mcp_response_error_code(response), -32002)
          assert_eq(mcp_response_error_code(response), RPC_RESOURCE_NOT_FOUND)
        }
      })
    })
  })
}

///|
async fn mcp_case_prompts() -> Unit {
  with_mcp_store(async fn(store, _dir) {
    with_mcp_agent_root(async fn(_root) {
      @async.with_task_group(group => {
        let list_response = mcp_parse_response(
          handle_rpc_line(group, store, mcp_rpc_line(9, "prompts/list", None)),
        )
        match mcp_response_result(list_response) {
          { "prompts": Array(prompts), .. } => {
            assert_eq(prompts.length(), 2)
            match (prompts[0], prompts[1]) {
              (
                {
                  "name": "opforge-skill",
                  "title": String(_),
                  "description": String(_),
                  ..
                },
                {
                  "name": "opforge-rules",
                  "title": String(_),
                  "description": String(_),
                  ..
                },
              ) => ()
              _ => abort("unexpected prompts: \{prompts[0].stringify()}")
            }
          }
          _ => abort("missing prompts list: \{list_response.stringify()}")
        }
        let bad_list = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(10, "prompts/list", Some(Json::number(1.0))),
          ),
        )
        assert_eq(mcp_response_error_code(bad_list), RPC_INVALID_PARAMS)
        let skill = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(11, "prompts/get", Some({ "name": "opforge-skill" })),
          ),
        )
        assert_true(skill is { "result": { "messages": Array(_), .. }, .. })
        match mcp_response_result(skill) {
          { "description": String(_), "messages": Array(messages), .. } => {
            assert_eq(messages.length(), 1)
            match messages[0] {
              {
                "role": "user",
                "content": { "type": "text", "text": String(text), .. },
                ..
              } =>
                assert_eq(
                  text, "---\nname: opforge\n---\n# Skill Fixture\nUse tools.\n",
                )
              _ => abort("unexpected skill message: \{messages[0].stringify()}")
            }
          }
          _ => abort("missing skill prompt: \{skill.stringify()}")
        }
        let rules = mcp_parse_response(
          handle_rpc_line(
            group,
            store,
            mcp_rpc_line(
              12,
              "prompts/get",
              Some({ "name": "opforge-rules", "arguments": {} }),
            ),
          ),
        )
        assert_true(rules is { "result": { "messages": Array(_), .. }, .. })
        match mcp_response_result(rules) {
          { "messages": Array(messages), .. } =>
            match messages[0] {
              { "content": { "text": String(text), .. }, .. } =>
                assert_eq(
                  text, "# Rules Fixture\n\n## R1 Tool Truth\nDo not invent tools.\n",
                )
              _ => abort("unexpected rules message")
            }
          _ => abort("missing rules prompt: \{rules.stringify()}")
        }
        let invalid_get_params = [
          None,
          Some(Json::string("x")),
          Some({}),
          Some({ "name": 7 }),
          Some({ "name": "" }),
          Some({ "name": "missing-prompt" }),
          Some({ "name": "opforge-skill", "arguments": [] }),
          Some({ "name": "opforge-skill", "arguments": { "k": "v" } }),
        ]
        for params in invalid_get_params {
          let response = mcp_parse_response(
            handle_rpc_line(
              group,
              store,
              mcp_rpc_line(13, "prompts/get", params),
            ),
          )
          assert_eq(mcp_response_error_code(response), RPC_INVALID_PARAMS)
        }
      })
    })
  })
}

///|
async fn mcp_case_empty_agent_root() -> Unit {
  with_mcp_store(async fn(store, _dir) {
    let root = @fs.tmpdir(prefix="opforge-empty-agent-")
    defer (@fs.remove(root, recursive=true, allow_missing=true) catch {
      _ => ()
    })
    let previous = @env.get_env_var("OPFORGE_AGENT_ROOT")
    @env.set_env_var("OPFORGE_AGENT_ROOT", root)
    defer (match previous {
      Some(value) => @env.set_env_var("OPFORGE_AGENT_ROOT", value)
      None => @env.unset_env_var("OPFORGE_AGENT_ROOT")
    })
    @async.with_task_group(group => {
      let list_response = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(14, "resources/list", None)),
      )
      match mcp_response_result(list_response) {
        { "resources": Array(items), .. } => assert_eq(items.length(), 0)
        _ => abort("expected empty resources")
      }
      let missing = mcp_parse_response(
        handle_rpc_line(
          group,
          store,
          mcp_rpc_line(15, "prompts/get", Some({ "name": "opforge-skill" })),
        ),
      )
      assert_eq(mcp_response_error_code(missing), RPC_INTERNAL_ERROR)
      let prompts = mcp_parse_response(
        handle_rpc_line(group, store, mcp_rpc_line(16, "prompts/list", None)),
      )
      assert_true(prompts is { "result": { "prompts": Array(_), .. }, .. })
    })
  })
}

///|
fn mcp_case_resolve_agent_root() -> Unit raise {
  let previous = @env.get_env_var("OPFORGE_AGENT_ROOT")
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_AGENT_ROOT", value)
    None => @env.unset_env_var("OPFORGE_AGENT_ROOT")
  })
  @env.set_env_var("OPFORGE_AGENT_ROOT", "  /tmp/custom-agent-root  ")
  assert_eq(resolve_agent_root(), "/tmp/custom-agent-root")
  @env.set_env_var("OPFORGE_AGENT_ROOT", "   ")
  let fallback = match @env.current_dir() {
    Some(value) => value
    None => abort("current dir unavailable")
  }
  assert_eq(resolve_agent_root(), fallback)
  @env.unset_env_var("OPFORGE_AGENT_ROOT")
  assert_eq(resolve_agent_root(), fallback)
}

///|
async test "mcp agent root resources and prompts run serially" {
  // These cases set the process-wide OPFORGE_AGENT_ROOT; run them in one test
  // so MoonBit's concurrent test runner cannot interleave their environments.
  mcp_case_resources_list()
  mcp_case_resources_read()
  mcp_case_prompts()
  mcp_case_empty_agent_root()
  mcp_case_resolve_agent_root()
}

///|
async test "mcp suggest_pipeline reuses shared workflow suggestion" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let suggested = call_tool(group, store, "suggest_pipeline", {
        "target": "character length",
        "pipeline_id": "draft-mcp",
        "max_operators": 2,
        "max_evidence": 3,
      })
      assert_true(!suggested.is_error)
      match suggested.payload {
        {
          "target": String(target),
          "pipeline": { "id": String(id), .. },
          "selected_operators": Array(ops),
          ..
        } => {
          assert_eq(target, "character length")
          assert_eq(id, "draft-mcp")
          assert_eq(ops.length(), 1)
        }
        _ =>
          abort(
            "unexpected suggestion payload: \{suggested.payload.stringify()}",
          )
      }
      let empty_target = call_tool(group, store, "suggest_pipeline", {
        "target": "   ",
      })
      assert_true(empty_target.is_error)
      match empty_target.payload {
        { "error": { "code": String(code), .. }, .. } =>
          assert_eq(code, "VALIDATION_ERROR")
        _ => abort("expected VALIDATION_ERROR for empty target")
      }
      let bad_args = call_tool(group, store, "suggest_pipeline", {
        "target": "character length",
        "unknown": true,
      })
      assert_true(bad_args.is_error)
      let bad_bound = call_tool(group, store, "suggest_pipeline", {
        "target": "character length",
        "max_operators": 9,
      })
      assert_true(bad_bound.is_error)
    })
  })
}

///|
async test "mcp knowledge answer and hybrid search roundtrip" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let ingested = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-model",
        "title": "Hybrid Retrieval",
        "source": "knowledge/hybrid.md",
        "content": "Hybrid retrieval combines lexical scoring with dense vectors.\n\nGrounded answers cite matching chunks.",
      })
      assert_true(!ingested.is_error)
      let answered = call_tool(group, store, "knowledge_answer", {
        "question": "hybrid retrieval lexical dense",
        "limit": 2,
      })
      assert_true(!answered.is_error)
      match answered.payload {
        {
          "question": "hybrid retrieval lexical dense",
          "answer": String(answer),
          "provider": String(provider),
          "citations": Array(citations),
          "warnings": Array(_),
          ..
        } => {
          assert_true(!answer.is_empty())
          assert_true(!provider.is_empty())
          assert_true(citations.length() >= 1)
        }
        _ => abort("unexpected answer payload: \{answered.payload.stringify()}")
      }
      let bad_answer = call_tool(group, store, "knowledge_answer", {
        "question": "   ",
      })
      assert_true(bad_answer.is_error)
      let hybrid = call_tool(group, store, "knowledge_hybrid_search", {
        "query": "lexical dense",
        "limit": 2,
        "alpha": 0.25,
      })
      assert_true(!hybrid.is_error)
      match hybrid.payload {
        { "hits": Array(hits), "total_documents": Number(docs, ..), .. } => {
          assert_eq(docs.to_int(), 1)
          assert_true(hits.length() >= 1)
        }
        _ => abort("unexpected hybrid payload: \{hybrid.payload.stringify()}")
      }
      let bad_alpha = call_tool(group, store, "knowledge_hybrid_search", {
        "query": "lexical",
        "alpha": 1.5,
      })
      assert_true(bad_alpha.is_error)
      let bad_alpha_type = call_tool(group, store, "knowledge_hybrid_search", {
        "query": "lexical",
        "alpha": "wide",
      })
      assert_true(bad_alpha_type.is_error)
      let bad_hybrid_args = call_tool(group, store, "knowledge_hybrid_search", {
        "query": "lexical",
        "unknown": 1,
      })
      assert_true(bad_hybrid_args.is_error)
    })
  })
}

///|
async test "mcp knowledge export and import roundtrip" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let first = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-e1",
        "title": "Export Alpha",
        "tags": ["agent", "text"],
        "content": "portable MCP alpha",
      })
      assert_true(!first.is_error)
      let second = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-e2",
        "title": "Export Beta",
        "tags": ["text"],
        "content": "portable MCP beta",
      })
      assert_true(!second.is_error)
      let exported = call_tool(group, store, "knowledge_export", {})
      assert_true(!exported.is_error)
      match exported.payload {
        {
          "bundle_version": String(version),
          "document_count": Number(count, ..),
          "documents": Array(documents),
          ..
        } => {
          assert_eq(version, @shared.KNOWLEDGE_BUNDLE_VERSION)
          assert_eq(count.to_int(), 2)
          assert_eq(documents.length(), 2)
          assert_true(documents[0] is { "id": "kb-e1", .. })
          assert_true(documents[1] is { "id": "kb-e2", .. })
        }
        _ => abort("unexpected export payload: \{exported.payload.stringify()}")
      }
      let filtered = call_tool(group, store, "knowledge_export", {
        "tag": " agent ",
      })
      assert_true(!filtered.is_error)
      match filtered.payload {
        {
          "document_count": Number(count, ..),
          "documents": Array(documents),
          ..
        } => {
          assert_eq(count.to_int(), 1)
          assert_eq(documents.length(), 1)
          assert_true(documents[0] is { "id": "kb-e1", .. })
        }
        _ =>
          abort(
            "unexpected filtered export payload: \{filtered.payload.stringify()}",
          )
      }
      let extra_export = call_tool(group, store, "knowledge_export", { "x": 1 })
      assert_true(extra_export.is_error)
      assert_true(
        extra_export.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let wrong_tag_type = call_tool(group, store, "knowledge_export", {
        "tag": 1,
      })
      assert_true(wrong_tag_type.is_error)
      let blank_tag = call_tool(group, store, "knowledge_export", { "tag": " " })
      assert_true(blank_tag.is_error)
      assert_true(
        blank_tag.payload is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let missing_bundle = call_tool(group, store, "knowledge_import", {})
      assert_true(missing_bundle.is_error)
      assert_true(
        missing_bundle.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let wrong_bundle_type = call_tool(group, store, "knowledge_import", {
        "bundle": "x",
      })
      assert_true(wrong_bundle_type.is_error)
      let wrong_overwrite_type = call_tool(group, store, "knowledge_import", {
        "bundle": exported.payload,
        "overwrite": "yes",
      })
      assert_true(wrong_overwrite_type.is_error)
      let extra_import = call_tool(group, store, "knowledge_import", {
        "bundle": exported.payload,
        "force": true,
      })
      assert_true(extra_import.is_error)
      let bad_version = call_tool(group, store, "knowledge_import", {
        "bundle": {
          "bundle_version": "2.0",
          "document_count": 0,
          "documents": [],
        },
      })
      assert_true(bad_version.is_error)
      assert_true(
        bad_version.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let repeated = call_tool(group, store, "knowledge_import", {
        "bundle": exported.payload,
      })
      assert_true(!repeated.is_error)
      match repeated.payload {
        {
          "imported_documents": Array(imported),
          "skipped_existing_ids": Array(skipped),
          "imported_count": Number(imported_count, ..),
          "skipped_count": Number(skipped_count, ..),
          ..
        } => {
          assert_eq(imported_count.to_int(), 0)
          assert_eq(skipped_count.to_int(), 2)
          assert_eq(imported.length(), 0)
          assert_eq(skipped.length(), 2)
          assert_eq(skipped[0], Json::string("kb-e1"))
          assert_eq(skipped[1], Json::string("kb-e2"))
        }
        _ =>
          abort(
            "unexpected repeated import payload: \{repeated.payload.stringify()}",
          )
      }
      let deleted = call_tool(group, store, "knowledge_delete", {
        "id": "kb-e1",
      })
      assert_true(!deleted.is_error)
      let changed = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-e2",
        "title": "Changed Beta",
        "tags": ["changed"],
        "content": "changed MCP beta",
      })
      assert_true(!changed.is_error)
      let skipped = call_tool(group, store, "knowledge_import", {
        "bundle": exported.payload,
        "overwrite": false,
      })
      assert_true(!skipped.is_error)
      match skipped.payload {
        {
          "imported_documents": Array(imported),
          "skipped_existing_ids": Array(ids),
          "imported_count": Number(imported_count, ..),
          "skipped_count": Number(skipped_count, ..),
          ..
        } => {
          assert_eq(imported_count.to_int(), 1)
          assert_eq(skipped_count.to_int(), 1)
          assert_eq(imported.length(), 1)
          assert_true(
            imported[0] is { "id": "kb-e1", "title": "Export Alpha", .. },
          )
          assert_eq(ids.length(), 1)
          assert_eq(ids[0], Json::string("kb-e2"))
        }
        _ =>
          abort(
            "unexpected skip import payload: \{skipped.payload.stringify()}",
          )
      }
      let still_changed = call_tool(group, store, "knowledge_get", {
        "id": "kb-e2",
      })
      assert_true(!still_changed.is_error)
      assert_true(
        still_changed.payload is { "id": "kb-e2", "title": "Changed Beta", .. },
      )
      let overwritten = call_tool(group, store, "knowledge_import", {
        "bundle": exported.payload,
        "overwrite": true,
      })
      assert_true(!overwritten.is_error)
      match overwritten.payload {
        {
          "imported_documents": Array(imported),
          "skipped_existing_ids": Array(ids),
          "imported_count": Number(imported_count, ..),
          "skipped_count": Number(skipped_count, ..),
          ..
        } => {
          assert_eq(imported_count.to_int(), 2)
          assert_eq(skipped_count.to_int(), 0)
          assert_eq(imported.length(), 2)
          assert_true(imported[0] is { "id": "kb-e1", .. })
          assert_true(imported[1] is { "id": "kb-e2", .. })
          assert_eq(ids.length(), 0)
        }
        _ =>
          abort(
            "unexpected overwrite import payload: \{overwritten.payload.stringify()}",
          )
      }
      let restored = call_tool(group, store, "knowledge_get", { "id": "kb-e2" })
      assert_true(!restored.is_error)
      assert_true(
        restored.payload is { "id": "kb-e2", "title": "Export Beta", .. },
      )
    })
  })
}

///|
async test "mcp knowledge purge preview confirms and filters tags" {
  with_mcp_store(async fn(store, _dir) {
    @async.with_task_group(group => {
      let first = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-p1",
        "title": "Purge One",
        "tags": ["purge", "keep"],
        "content": "purge content for the MCP test",
      })
      assert_true(!first.is_error)
      let second = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-p2",
        "title": "Purge Two",
        "tags": ["keep"],
        "content": "purge content for the MCP test",
      })
      assert_true(!second.is_error)
      let third = call_tool(group, store, "knowledge_ingest", {
        "id": "kb-p3",
        "title": "Purge Three",
        "tags": ["purge"],
        "content": "purge content for the MCP test",
      })
      assert_true(!third.is_error)
      let preview = call_tool(group, store, "knowledge_purge", {
        "tag": " purge ",
        "dry_run": true,
      })
      assert_true(!preview.is_error)
      match preview.payload {
        {
          "dry_run": True,
          "tag": String(tag),
          "matched_ids": Array(matched),
          "deleted_ids": Array(deleted),
          "deleted_count": Number(deleted_count, ..),
          "skipped_corrupt_count": Number(corrupt, ..),
          ..
        } => {
          assert_eq(tag, "purge")
          assert_eq(matched.length(), 2)
          assert_eq(matched[0], Json::string("kb-p1"))
          assert_eq(matched[1], Json::string("kb-p3"))
          assert_eq(deleted.length(), 0)
          assert_eq(deleted_count.to_int(), 0)
          assert_eq(corrupt.to_int(), 0)
        }
        _ =>
          abort(
            "unexpected purge preview payload: \{preview.payload.stringify()}",
          )
      }
      let still_there = call_tool(group, store, "knowledge_get", {
        "id": "kb-p1",
      })
      assert_true(!still_there.is_error)

      let unconfirmed = call_tool(group, store, "knowledge_purge", {
        "tag": "purge",
      })
      assert_true(unconfirmed.is_error)
      assert_true(
        unconfirmed.payload
        is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )
      let unconfirmed_false = call_tool(group, store, "knowledge_purge", {
        "tag": "purge",
        "confirm": false,
      })
      assert_true(unconfirmed_false.is_error)
      let wrong_dry_run = call_tool(group, store, "knowledge_purge", {
        "dry_run": "yes",
      })
      assert_true(wrong_dry_run.is_error)
      let wrong_confirm = call_tool(group, store, "knowledge_purge", {
        "confirm": 1,
      })
      assert_true(wrong_confirm.is_error)
      let extra_arg = call_tool(group, store, "knowledge_purge", {
        "dry_run": true,
        "force": true,
      })
      assert_true(extra_arg.is_error)
      let blank_tag = call_tool(group, store, "knowledge_purge", {
        "tag": " ",
        "dry_run": true,
      })
      assert_true(blank_tag.is_error)
      assert_true(
        blank_tag.payload is { "error": { "code": "VALIDATION_ERROR", .. }, .. },
      )

      let purged = call_tool(group, store, "knowledge_purge", {
        "tag": "purge",
        "confirm": true,
      })
      assert_true(!purged.is_error)
      match purged.payload {
        {
          "dry_run": False,
          "tag": String(tag),
          "matched_ids": Array(matched),
          "deleted_ids": Array(deleted),
          "deleted_count": Number(deleted_count, ..),
          ..
        } => {
          assert_eq(tag, "purge")
          assert_eq(matched.length(), 2)
          assert_eq(deleted.length(), 2)
          assert_eq(deleted[0], Json::string("kb-p1"))
          assert_eq(deleted[1], Json::string("kb-p3"))
          assert_eq(deleted_count.to_int(), 2)
        }
        _ => abort("unexpected purged payload: \{purged.payload.stringify()}")
      }
      let removed = call_tool(group, store, "knowledge_get", { "id": "kb-p1" })
      assert_true(removed.is_error)
      assert_true(
        removed.payload is { "error": { "code": "NOT_FOUND", .. }, .. },
      )
      let remaining = call_tool(group, store, "knowledge_list", {})
      assert_true(!remaining.is_error)
      assert_true(remaining.payload is Array(items) && items.length() == 1)
      let preview_all = call_tool(group, store, "knowledge_purge", {
        "dry_run": true,
      })
      assert_true(!preview_all.is_error)
      assert_true(
        preview_all.payload
        is { "dry_run": True, "matched_ids": Array(matched), .. } &&
        matched.length() == 1 &&
        matched[0] == Json::string("kb-p2"),
      )
      let purged_all = call_tool(group, store, "knowledge_purge", {
        "confirm": true,
      })
      assert_true(!purged_all.is_error)
      let empty_list = call_tool(group, store, "knowledge_list", {})
      assert_true(!empty_list.is_error)
      assert_true(empty_list.payload is Array(items) && items.length() == 0)
      let stats = call_tool(group, store, "knowledge_stats", {})
      assert_true(!stats.is_error)
      assert_true(
        stats.payload is { "document_count": Number(count, ..), .. } &&
        count.to_int() == 0,
      )
    })
  })
}
