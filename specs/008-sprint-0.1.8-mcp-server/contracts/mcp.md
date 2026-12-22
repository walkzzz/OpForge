# 契约：MCP over stdio（v0.1.8）

## 1. 传输与编码

- 传输：stdin/stdout 每行一条 JSON-RPC 2.0 报文（UTF-8，`\n` 分隔）。
- stdout 仅输出协议响应；启动/错误/种子日志全部写 stderr。
- 通知（无 `id`）不产生响应；空行忽略；解析错误返回 `-32700` 并继续服务。

## 2. 生命周期方法

| 方法 | 请求参数 | 结果 |
| --- | --- | --- |
| `initialize` | `{protocolVersion, capabilities?, clientInfo?}` | `{protocolVersion, capabilities:{tools:{listChanged:false}}, serverInfo:{name:"opforge",version}, instructions}` |
| `notifications/initialized` | 无 | 无响应 |
| `ping` | 无 | `{}` |
| `tools/list` | 无/`cursor?` | `{tools:[...7 个工具定义...]}` |
| `tools/call` | `{name, arguments?}` | `{content:[{type:"text",text}], isError}` |

## 3. 错误映射

| 情形 | 响应 |
| --- | --- |
| 非法 JSON | JSON-RPC error `-32700`，`id:null`，message `Parse error` |
| 非对象/缺 `jsonrpc:"2.0"`/缺 `method`/非法 id | JSON-RPC error `-32600` `Invalid Request` |
| 未知方法 | JSON-RPC error `-32601` `Method not found` |
| `tools/call` 缺名称/未知工具/params 非对象 | JSON-RPC error `-32602` |
| 工具参数类型/未知字段/必填/业务错误 | `result.isError=true`，content text 为 `{"error":{"code","message"}}` |
| 内部异常 | JSON-RPC error `-32603` `Internal error` |

## 4. 工具契约

### 4.1 `list_operators`

- 参数对象（可选）：`category`, `modality`, `status`（`draft|active|deprecated`，大小写不敏感）, `tag`, `keyword`, `page`（≥1，默认1）, `page_size`（1..100，默认20）。
- 结果：`OperatorListResult` JSON（`items,total,page,page_size`）。
- 与 HTTP `GET /api/v1/operators` 同过滤/排序语义。

### 4.2 `get_operator`

- 参数：`id`（必填、非空）、`version`（可选；缺省取 active 版本）。
- 结果：`{"operator": OperatorDescriptor, "params_schema": {...}}`；`params_schema` 由 ParamSpec 派生，供 Agent 构造步骤参数。

### 4.3 `validate_pipeline`

- 参数：`pipeline`（内联对象）与 `pipeline_id`（已保存流水线）二选一且仅一个。
- 结果：`ValidationReport` JSON（`valid,errors,warnings`）；无效流水线仍为工具成功结果，`valid:false`。

### 4.4 `run_pipeline`

- 参数：`pipeline`/`pipeline_id` 二选一；可选 `run_id`（缺省生成）、`timeout_ms`（>0）、`run_timeout_ms`（>0）、`max_retries`（≥0，默认0）。
- 行为：校验参数、构建执行计划、提交并持久化 Pending `RunRecord`，后台异步执行；立即返回：
  ```json
  {"run_id": "run-...", "pipeline_id": "pipeline-...", "status": "pending"}
  ```
- 错误：流水线校验失败 → `isError` `VALIDATION_ERROR`；`run_id` 已存在 → `CONFLICT`；JSON 非对象/未知字段/非法类型 → `VALIDATION_ERROR`。

### 4.5 `get_run`

- 参数：`run_id` 必填。
- 结果：`RunRecord` JSON（`status` 取值 `Pending|Running|Succeeded|Failed|Cancelled`，含步骤、错误摘要、时间戳等）。不存在 → `isError` `NOT_FOUND`。

### 4.6 `get_run_logs`

- 参数：`run_id` 必填；`step_id` 可选（给定时读取步骤日志）；`offset` 可选（≥0，默认0）。
- 结果：`LogChunk` JSON（`run_id,offset,next_offset,content,eof`）。

### 4.7 `cancel_run`

- 参数：`run_id` 必填。
- 行为：校验运行存在后写入取消标记；结果返回当前 `RunRecord`。后台执行器在下一次轮询时终止进程并落盘 `Cancelled`/步骤 `Cancelled`/日志含 cancelled。
- 不存在 → `isError` `NOT_FOUND`。

## 5. 版本协商

- 支持版本：`2025-06-18`、`2025-03-26`、`2024-11-05`。
- 请求版本在支持内则回显；缺失/其他值返回 `2025-06-18`。

## 6. 启动参数

- `opforge-mcp [--data-dir <dir>]`
- 数据目录优先级：`--data-dir` > `OPFORGE_DATA_DIR` > `data`。
- `--help`/`-h` 输出帮助；`--version` 输出 `opforge-mcp <版本>`；未知参数或缺失值 stderr + 退出码 1。
