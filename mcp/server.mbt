///|
/// Method-level failure mapped to a JSON-RPC error object.
pub(all) struct RpcFailure {
  code : Int32
  message : String
}

///|
async fn handle_tools_call(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  request_id : String?,
  params : Json?,
) -> Result[Json, RpcFailure] {
  let params_json = match params {
    Some(value) => value
    None =>
      return Err({
        code: RPC_INVALID_PARAMS,
        message: "tools/call requires params",
      })
  }
  let obj = match params_json {
    Object(map) => map
    _ =>
      return Err({
        code: RPC_INVALID_PARAMS,
        message: "tools/call params must be an object",
      })
  }
  let name = match obj.get("name") {
    Some(String(value)) if !value.trim().is_empty() => value.trim().to_owned()
    _ =>
      return Err({
        code: RPC_INVALID_PARAMS,
        message: "tools/call requires a non-empty tool name",
      })
  }
  if !is_known_tool(name) {
    return Err({ code: RPC_INVALID_PARAMS, message: "Unknown tool: \{name}", })
  }
  let arguments = match obj.get("arguments") {
    None | Some(Null) => Json::empty_object()
    Some(value) => value
  }
  let run_id = match arguments {
    Object(map) =>
      match map.get("run_id") {
        Some(String(value)) if !value.trim().is_empty() =>
          Some(value.trim().to_owned())
        _ => None
      }
    _ => None
  }
  let outcome = call_tool(group, store, name, arguments)
  mcp_log(
    if outcome.is_error {
      @shared.LogLevel::Warn
    } else {
      @shared.LogLevel::Info
    },
    "tool call \{name}",
    request_id,
    run_id,
    tool_outcome_error_code(outcome),
  )
  Ok(tool_result_json(outcome))
}

///|
async fn dispatch_method(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  request_id : String?,
  rpc_method : String,
  params : Json?,
) -> Result[Json, RpcFailure] {
  match rpc_method {
    "initialize" => Ok(initialize_result(params))
    "ping" => Ok(Json::empty_object())
    "notifications/initialized" => Ok(Json::empty_object())
    "tools/list" => Ok({ "tools": Json::array(tool_definitions()) })
    "tools/call" => handle_tools_call(group, store, request_id, params)
    "resources/list" => handle_resources_list(store, params)
    "resources/read" => handle_resources_read(store, params)
    "prompts/list" => handle_prompts_list(params)
    "prompts/get" => handle_prompts_get(params)
    _ => Err({ code: RPC_METHOD_NOT_FOUND, message: "Method not found", })
  }
}

///|
/// Handle one JSON-RPC line. Returns the response JSON line, or `None` for a
/// notification that must not receive a reply.
pub async fn handle_rpc_line(
  group : @async.TaskGroup,
  store : @runtime.FileOperatorStore,
  line : String,
) -> String? {
  match parse_rpc_line(line) {
    RpcProtocolError(error) =>
      Some(rpc_error_envelope(error.id, error.code, error.message).stringify())
    RpcMessage(request) => {
      let id_value = match request.id {
        None => return None
        Some(value) => value
      }
      let outcome : Result[Json, RpcFailure] = dispatch_method(
        group,
        store,
        Some(id_value.stringify()),
        request.rpc_method,
        request.params,
      ) catch {
        _ => Err({ code: RPC_INTERNAL_ERROR, message: "Internal error", })
      }
      Some(
        match outcome {
          Ok(result) => rpc_result_envelope(id_value, result).stringify()
          Err(failure) =>
            rpc_error_envelope(id_value, failure.code, failure.message).stringify()
        },
      )
    }
  }
}

///|
async fn write_protocol_line(line : String) -> Unit {
  @stdio.stdout.write(@utf8.encode("\{line}\n")) catch {
    _ => ()
  }
}

///|
/// Serve MCP JSON-RPC over stdin/stdout until stdin reaches EOF. Stdout only
/// carries protocol responses; diagnostics must use stderr.
pub async fn serve_stdio(store : @runtime.FileOperatorStore) -> Unit {
  @async.with_task_group(group => {
    let mut reading = true
    while reading {
      let line = @stdio.stdin.text.read_line() catch { _ => None }
      match line {
        None => reading = false
        Some(raw) => {
          let trimmed = raw.trim()
          if trimmed.is_empty() {
            continue
          }
          match handle_rpc_line(group, store, trimmed.to_owned()) {
            Some(response) => write_protocol_line(response)
            None => ()
          }
        }
      }
    }
  })
}
