# MCP 服务端接入文档（v0.1.8 起，v0.2.2 增补 Worker 工具，v0.6.0 增补知识库/RAG 工具）

opforge 提供标准 MCP（Model Context Protocol）服务端，通过 **JSON-RPC 2.0 over stdio** 暴露算子查询、流水线校验、异步运行、状态/日志查询、取消、Worker 状态与本地知识库/RAG 工具，供大模型/Agent 与标准 MCP 客户端调用。

协议契约见 [specs/008-sprint-0.1.8-mcp-server/contracts/mcp.md](../specs/008-sprint-0.1.8-mcp-server/contracts/mcp.md)。

## 1. 构建与启动

```bash
moon build mcp --target native
# 产物：_build/native/debug/build/mcp/mcp.exe（Windows）/ mcp（Linux/macOS）
./_build/native/debug/build/mcp/mcp.exe --help
./_build/native/debug/build/mcp/mcp.exe --version
```

数据目录：

```bash
./_build/native/debug/build/mcp/mcp.exe --data-dir data
# 或：OPFORGE_DATA_DIR=data ./_build/native/debug/build/mcp/mcp.exe
# 缺省 data；与 HTTP 后端/CLI 共用同一数据目录
```

启动时加载 `operators.json`，空库默认写入示例算子（设置 `OPFORGE_NO_SEED=1` 关闭）。stdout 仅输出 JSON-RPC 协议行；启动/种子/诊断与结构化工具调用日志全部写 stderr（`OPFORGE_LOG_LEVEL` 可配置 `debug/info/warn|warning/error`，默认 `info`）。协议行同样受 JSON 大小/深度限制（默认 1 MiB / 64 层），超限返回 `-32700` Parse error（id null）并继续处理后续行。非法/不兼容 `schema_version` 的算子快照会备份为 `operators.json.corrupt` 后以空库继续。

## 2. 标准 MCP 客户端配置

```json
{
  "mcpServers": {
    "opforge": {
      "command": "/absolute/path/to/opforge/_build/native/debug/build/mcp/mcp.exe",
      "args": ["--data-dir", "/absolute/path/to/opforge/data"]
    }
  }
}
```

Windows 路径请使用 `mcp.exe` 绝对路径；无 `--data-dir` 参数时使用 `OPFORGE_DATA_DIR` 环境变量或默认 `data`。建议同一时间只有一个写入进程操作同一数据目录（跨进程写入后重启服务以刷新算子快照）。

## 3. 协议方法

| 方法 | 说明 |
| --- | --- |
| `initialize` | 返回协商后的 `protocolVersion`（支持 `2025-06-18`/`2025-03-26`/`2024-11-05`，未知回落 `2025-06-18`）、`capabilities.tools`、`serverInfo {name:"opforge", version}`、`instructions` |
| `notifications/initialized` | 通知，无响应 |
| `ping` | 返回 `{}` |
| `tools/list` | 返回 13 个工具定义与输入 JSON Schema（`additionalProperties:false`） |
| `tools/call` | 调用工具，返回 `{content:[{type:"text", text}], isError}` |

错误映射：

- 非法 JSON → JSON-RPC error `-32700`（id null）；非对象/缺 `jsonrpc:"2.0"`/缺 `method`/非法 id → `-32600`；
- 未知方法 → `-32601`；`tools/call` 缺名称/未知工具/params 非对象 → `-32602`；内部异常 → `-32603`。
- 工具参数/业务错误 → `result.isError=true`，`content[0].text` 为 `{"error":{"code","message"}}` JSON 字符串（code 为规范错误码如 `VALIDATION_ERROR`/`NOT_FOUND`/`CONFLICT`）。

## 4. 工具说明

### 4.1 `list_operators`

按条件列出算子（与 `GET /api/v1/operators` 同语义）。

参数（均可选）：`category`、`modality`、`status`（`draft|active|deprecated`）、`tag`、`keyword`、`page`（默认1，≥1）、`page_size`（默认20，1..100）。

返回 `OperatorListResult` JSON：

```json
{"items":[{"id":"text.length","version":"1.0.0","name":"Text Length","status":"Active","category":"text","modalities":["text"],"...":"..."}],"total":1,"page":1,"page_size":20}
```

### 4.2 `get_operator`

参数：`id`（必填）、`version`（可选，缺省取 active 版本）。

返回 `{operator, params_schema}`：`operator` 为完整 `OperatorDescriptor`；`params_schema` 由 `ParamSpec` 派生的 JSON Schema：

```json
{
  "operator": {"id": "text.length", "version": "1.0.0", "...": "..."},
  "params_schema": {
    "type": "object",
    "properties": {
      "text": {"type": "string", "description": "Input text"},
      "max_chars": {"type": "integer", "description": "Maximum chars", "default": 1000, "minimum": 1, "maximum": 100000}
    },
    "required": ["text"],
    "additionalProperties": false
  }
}
```

ParamSpec 类型映射：String→`string`、Int→`integer`、Float→`number`、Bool→`boolean`、Enum→`string`+`enum`、Path→`string`+`format:"path"`、Json→无 type 限制；附加 description/default/minimum/maximum。

### 4.3 `validate_pipeline`

参数：`pipeline`（内联流水线定义对象）与 `pipeline_id`（已保存流水线）二选一且仅一个。

返回 `ValidationReport`：`{valid, errors:[{code,step_id?,field?,message,severity}], warnings:[...]}`。无效流水线仍为成功工具结果，`valid:false`；`pipeline_id` 不存在为 `isError` `NOT_FOUND`。

### 4.4 `run_pipeline`

参数：`pipeline`/`pipeline_id` 二选一；可选 `run_id`（缺省自动生成）、`timeout_ms`（步骤超时，>0）、`run_timeout_ms`（整运行超时，>0）、`max_retries`（≥0，默认0）、`max_parallel_steps`（≥1，默认1=串行；同一并行分组内最多并发执行的独立步骤数，0.2.1 增补）、`worker_id`（字符串，可选；将运行归属到已注册 Worker，0.2.2 增补）。

行为：校验参数与流水线、构建执行计划、提交并持久化 Pending 运行记录，随后后台异步执行；立即返回：

```json
{"run_id":"run-...","pipeline_id":"pipeline-...","status":"pending"}
```

随后使用 `get_run` 轮询；重复 `run_id` 返回 `isError` `CONFLICT`；流水线校验失败返回 `VALIDATION_ERROR`。带 `worker_id` 时在提交前做准入：未知 worker 返回 `NOT_FOUND`，Offline（心跳超时）worker 返回 `CONFLICT`；准入通过后运行记录 stamp `worker_id`，执行仍由本地引擎完成。

### 4.5 `get_run`

参数：`run_id`（必填）。返回 `RunRecord`（状态 `Pending|Running|Succeeded|Failed|Cancelled`、步骤、错误摘要、时间戳等）。不存在返回 `NOT_FOUND`。

### 4.6 `get_run_logs`

参数：`run_id`（必填）、`step_id`（可选，返回步骤日志）、`offset`（可选，≥0，默认0）。返回 `LogChunk`：

```json
{"run_id":"run-1","offset":0,"next_offset":123,"content":"[attempt 1] step 'count' started\n...","eof":true}
```

### 4.7 `cancel_run`

参数：`run_id`（必填）。校验存在后写入取消标记并返回当前 `RunRecord`；后台执行器停止进程并落盘 `Cancelled`，步骤状态与日志体现取消。不存在返回 `NOT_FOUND`。

### 4.8 `worker_list`（0.2.2）

参数：无（`{}`，拒绝未知字段）。返回 `Array[WorkerDescriptor]`，`status` 为读时派生（`Active`/`Offline`）。与 `GET /api/v1/workers` 同语义。Worker 注册/摘除经 API/CLI，不经 MCP。

### 4.9 `worker_heartbeat`（0.2.2）

参数：`worker_id`（必填）。刷新心跳（`last_heartbeat_at=now`、`status=Active`）并返回描述符；未知 worker 返回 `NOT_FOUND`，缺 `worker_id` 返回 `VALIDATION_ERROR`。与 `POST /api/v1/workers/{id}/heartbeat` 同语义。

### 4.10 `knowledge_ingest`（0.6.0）

参数：`title`（必填，1..200 字符）、`content`（必填，1..200000 字符）；可选 `id`（1..128 字符 `[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`）、`source`（≤500 字符）、`tags`（`string[]`，最多 20 个、每个 1..64 字符）。

行为：校验后写入 `<data_dir>/knowledge/<id>.json`（`schema_version="1.0"`）并返回 `KnowledgeDocument`；缺省 `id` 自动生成 `kb-<now_ms>`（碰撞追加 `-2` 等后缀）；同 id 重入库保留 `created_at_ms`、更新 `updated_at_ms` 与内容。重复入库/未知参数/非法字段返回 `VALIDATION_ERROR`。

### 4.11 `knowledge_search`（0.6.0）

参数：`query`（必填，非空且 ≤1000 字符）、`limit`（可选，1..20，默认 5）。

行为：读取全部知识文档，按本地词法打分（正文命中 1.0、标题命中 2.0、标签命中 1.5，重复命中小幅加权）分块排序，返回 `KnowledgeSearchResult`：

```json
{"query":"knowledge search","hits":[{"document_id":"kb-1","title":"OpForge MCP","source":"knowledge/mcp.md","chunk_index":0,"score":3.5,"snippet":"..."}],"total_documents":1,"total_chunks":2}
```

### 4.12 `knowledge_list`（0.6.0）

参数：无（`{}`，拒绝未知字段）。返回按 id 升序的 `Array[KnowledgeDocument]`。损坏文档会跳过并向 stderr 输出诊断，不阻塞其余文档。

### 4.13 `knowledge_get`（0.6.0）

参数：`id`（必填）。返回单个 `KnowledgeDocument` 全文与元数据；不存在返回 `NOT_FOUND`，非法 id 返回 `VALIDATION_ERROR`，损坏文档返回 `INTERNAL_ERROR`。

## 5. 完整对话示例

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"demo","version":"1.0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_operators","arguments":{}}}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_operator","arguments":{"id":"text.length"}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"validate_pipeline","arguments":{"pipeline_id":"pipeline-count-text"}}}' \
  '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"run_pipeline","arguments":{"pipeline_id":"pipeline-count-text","run_id":"run-demo"}}}' \
  '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"get_run","arguments":{"run_id":"run-demo"}}}' \
  '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"get_run_logs","arguments":{"run_id":"run-demo","offset":0}}}' \
  '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-demo","title":"Demo Knowledge","content":"OpForge knowledge search returns citations."}}}' \
  '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"knowledge_search","arguments":{"query":"knowledge citations","limit":5}}}' \
| ./_build/native/debug/build/mcp/mcp.exe --data-dir data
```

`run_pipeline` 返回后按需重复调用 `get_run` 直到终态；取消时调用 `cancel_run` 并继续轮询 `get_run`。

## 6. 与 HTTP 后端共享数据目录

- 共享 `operators.json`、`workers.json`、`pipelines/<id>.json`、`runs/<run_id>/...`、`inputs/` 与 `knowledge/<id>.json`。
- HTTP/CLI 注册的算子、Worker、保存的流水线与运行记录，MCP 重启加载后可见且结果一致（`list_operators`/`worker_list`/`validate_pipeline`/`get_run`/`get_run_logs`）。Worker 注册表每次调用读盘，心跳/摘除跨进程即时可见。
- 知识库每次 `knowledge_list/knowledge_search/knowledge_get` 读盘，跨进程写入后可直接读取；写入经数据目录锁与临时文件+原子替换。
- 注意：算子列表为启动时内存快照，跨进程写入后需重启 MCP 才能看到新算子；请避免多进程同时写同一数据目录（沿用既有风险约定）。

## 7. 限制与故障排查

- 仅 stdio 传输；未实现 MCP Resources/Prompts/Sampling/Elicitation。
- RAG 为本地词法检索（英文小写词 + 中文单字/二元组 + 标题/标签加权），不使用外部 Embedding/向量库/LLM；无删除知识文档工具与后台索引缓存。
- 不暴露算子生成/批量注册端点（`POST /api/v1/operators/generate`、`/batch`，v0.3.3）：MCP 保持只读算子查询契约，仅新增知识库写入工具 `knowledge_ingest`；生成/批量写入请走 REST 或 CLI（见 [operator-generation.md](operator-generation.md)）。
- 客户端关闭 stdin（EOF）时服务退出，未完成的后台运行会被取消；请保持会话开启直到轮询到终态。
- 工具输入拒绝未知字段与错误类型；请参考 `tools/list` 返回的 `inputSchema`。
- 沙箱无标准 MCP 客户端；仓库提供 [scripts/e2e.sh](../scripts/e2e.sh) 的 MCP FIFO 流程与 `mcp/mcp_wbtest.mbt` 协议/工具集成测试。
