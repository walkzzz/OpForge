# 数据模型：Sprint 8 MCP 服务端

## 1. MCP 协议模型（`mcp/protocol.mbt`）

### 1.1 常量与错误码

- `JSONRPC_VERSION = "2.0"`
- `MCP_PROTOCOL_VERSION = "2025-06-18"`
- `supported_protocol_versions() = ["2025-06-18","2025-03-26","2024-11-05"]`
- 错误码：`RPC_PARSE_ERROR=-32700`、`RPC_INVALID_REQUEST=-32600`、`RPC_METHOD_NOT_FOUND=-32601`、`RPC_INVALID_PARAMS=-32602`、`RPC_INTERNAL_ERROR=-32603`

### 1.2 解析结果

```text
RpcRequest {
  id : Json?          // None = notification
  rpc_method : String
  params : Json?
}
RpcParseResult =
  RpcMessage(RpcRequest)
  RpcProtocolError(RpcErrorInfo { id : Json, code : Int32, message : String })
```

- 解析失败 `-32700` id=null；顶层非对象/缺 `jsonrpc:"2.0"`/缺字符串 `method`/非法 id 类型（非 String/Number/Null）→ `-32600`。
- `rpc_result_envelope(id,result)` 与 `rpc_error_envelope(id,code,message)` 严格输出 `{jsonrpc,id,result|error}`。

### 1.3 初始化结果

```json
{
  "protocolVersion": "协商结果",
  "capabilities": {"tools": {"listChanged": false}},
  "serverInfo": {"name": "opforge", "version": "0.1.8"},
  "instructions": "opforge MCP server: ..."
}
```

版本协商：客户端 `params.protocolVersion` 属于支持列表则回显，否则返回 `MCP_PROTOCOL_VERSION`。

## 2. 工具定义与 Schema（`mcp/protocol.mbt`、`mcp/schema.mbt`）

| 工具 | 输入字段 | 输出 |
| --- | --- | --- |
| `list_operators` | 可选 `category,modality,status,tag,keyword,page,page_size` | `OperatorListResult` |
| `get_operator` | 必填 `id`；可选 `version` | `{operator: OperatorDescriptor, params_schema: JSON Schema}` |
| `validate_pipeline` | `pipeline` 或 `pipeline_id` 二选一 | `ValidationReport` |
| `run_pipeline` | `pipeline`/`pipeline_id`、可选 `run_id,timeout_ms,run_timeout_ms,max_retries` | `{run_id,pipeline_id,status:"pending"}` |
| `get_run` | 必填 `run_id` | `RunRecord` |
| `get_run_logs` | 必填 `run_id`；可选 `step_id,offset` | `LogChunk` |
| `cancel_run` | 必填 `run_id` | `RunRecord`（请求取消时记录） |

ParamSpec → JSON Schema 映射：

- `String`→`{"type":"string"}`；`Int`→`integer`；`Float`→`number`；`Bool`→`boolean`；`Enum(vs)`→`string` + `enum:vs`；`Path`→`string` + `format:"path"`；`Json`→无 type 约束。
- 附加 `description`、`default`（ParamValue 自然 JSON）、`minimum`/`maximum`（min/max）。
- `operator_params_schema(params)` 输出 `type:"object", properties, required, additionalProperties:false`。

## 3. 工具结果模型（`mcp/tools.mbt`）

```text
ToolOutcome { is_error : Bool, payload : Json }
```

- 成功：`payload` 为域对象 JSON，MCP `result` 为 `{content:[{type:"text", text: payload.stringify()}], isError:false}`。
- 失败：`payload` 为 `ApiErrorEnvelope` 形状 `{error:{code,message}}`，`isError:true`；`code` 使用规范错误码（`VALIDATION_ERROR`/`NOT_FOUND`/`CONFLICT` 等）或自定义校验消息（均走 `VALIDATION_ERROR`）。

## 4. runtime 两段式运行 API（`runtime/executor.mbt`）

- `submit_pipeline_run(data_dir, pipeline, plan, run_id) -> Result[RunRecord, OpforgeError]`
  - 校验 run_id 安全组件、pipeline 数据名安全、run 文件不存在；以 `@async.now()` 创建 Pending `RunRecord`（steps 全 Pending）并持久化后返回。
- `execute_submitted_pipeline_run(store, data_dir, pipeline, plan, record, options) -> Result[RunRecord, OpforgeError]`
  - 以 `record.created_at` 作为 `started_at` 转 Running，顺序执行计划步骤、重试/超时/取消处理、最终写终态记录。
- `execute_pipeline_run(...)` = `submit_pipeline_run` + `execute_submitted_pipeline_run`（保持既有同步行为）。

## 5. CLI 模型（`mcp/cli.mbt`）

```text
McpCliAction =
  McpServe(String?)   // --data-dir 值或 None
  McpHelp
  McpVersion
  McpFail(String)
```

支持 `--data-dir <dir>`、`--data-dir=<dir>`、`--help/-h`、`--version`；未知参数或缺失值失败（stderr + 退出码 1）。
