# 数据模型与契约（Sprint 9）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.9`

## 1. 日志模型（`shared/log.mbt`）

```text
enum LogLevel { Debug, Info, Warn, Error }
struct LogEntry {
  timestamp_ms : Int64
  level : LogLevel
  component : String
  message : String
  request_id : String?
  run_id : String?
  error_code : String?
}
```

- `LogLevel::as_code()` → `DEBUG` / `INFO` / `WARN` / `ERROR`。
- `parse_log_level(text)`：大小写不敏感，接受 `debug`、`info`、`warn`、`warning`、`error`；其他返回 `None`。
- `resolve_log_level_from(value: String?)`：缺失/空白/非法回退 `Info`。
- `log_level_enabled(min_level, level)`：等级顺序 Debug < Info < Warn < Error，`level >= min_level` 时输出。
- `format_log_line(entry)` 输出单行 JSON：

```json
{"ts":1700000000000,"level":"INFO","component":"backend","message":"hello","request_id":"req-1","run_id":"run-1","error_code":"VALIDATION_ERROR"}
```

- `ts` 使用整数数字 repr（毫秒）；可选字段为 `None` 或空字符串时省略；必选字段固定为 `ts`/`level`/`component`/`message`。
- 组件取值：`runtime`、`backend`、`mcp`。

## 2. JSON 限制模型（`shared/json_limits.mbt`）

| 常量 | 值 | 说明 |
| --- | --- | --- |
| `DEFAULT_JSON_MAX_CHARS` | `1048576` | UTF-16 code unit / 字符数上限，与默认请求体 1 MiB 一致 |
| `DEFAULT_JSON_MAX_DEPTH` | `64` | `{`/`[` 嵌套深度上限（字符串内不计数） |

`validate_json_limits(text, max_chars, max_depth) -> Result[Unit, String]`：

- 先检查大小（`max_chars > 0` 时启用）：`JSON document exceeds size limit of \{max_chars} characters`。
- 词法扫描字符串状态（转义 `\"`、`\\` 等）与括号深度：
  - 超深：`JSON nesting depth exceeds limit of \{max_depth}`；
  - 多余闭合：`invalid JSON structure`；
  - 未闭合字符串：`invalid JSON string`。
- `parse_json_limited(text, max_chars, max_depth) -> Result[Json, String]`：先校验限制，再 `@json.parse`；解析失败返回 `invalid JSON`。

应用位置：

| 位置 | 文件 | 行为 |
| --- | --- | --- |
| HTTP 请求体 | `backend/app.mbt` | 限制失败/解析失败 → `INVALID_JSON`，消息保留 size/depth 细节 |
| 算子快照 | `runtime/operator_store.mbt` | 限制/解析/校验失败 → 损坏路径（备份 `.corrupt`） |
| 运行记录 | `runtime/run_store.mbt` | 限制/解析失败 → `InternalError`（消息 `corrupt`） |
| 已保存流水线 | `runtime/run_store.mbt` | 限制/解析失败 → `InternalError`（消息 `corrupt`） |
| MCP 协议行 | `mcp/protocol.mbt` | 限制失败 → JSON-RPC `-32700` Parse error（id null） |

## 3. 进程安全策略

| 项 | 规则 | 错误码 |
| --- | --- | --- |
| 程序 | 空 → 拒绝；shell（sh/bash/zsh/dash/cmd/powershell/pwsh 及 `.exe`）→ 拒绝；含 NUL 或 `..` 路径组件 → 拒绝 | `PROCESS_COMMAND_INVALID` / `PROCESS_SHELL_FORBIDDEN` |
| 参数 | 占位符替换与解析后任一段含 NUL → 拒绝 | `PROCESS_COMMAND_INVALID` |
| cwd | 与数据目录分别词法规范化；相等或以 `<normalized_data_dir>/` 为前缀；`/` 根目录允许所有绝对路径 | `PROCESS_CWD_FORBIDDEN` |
| 白名单 | `OPFORGE_ALLOWED_PROGRAMS` 逗号分隔；取程序 basename，大小写不敏感，容忍可选 `.exe`；空/未设置不限制 | `PROCESS_PROGRAM_FORBIDDEN` |

路径规范化规则（`normalize_fs_path`）：

- 分隔符 `/` 与 `\` 等价；重复分隔符合并；`.` 忽略；`..` 回退栈；根/驱动器前缀保留；
- Windows 驱动器（`C:`）识别为 `C:/`；绝对路径越界 `..` 被吸收到根；相对路径保留前导 `..`；
- 纯词法，不做文件系统 realpath/符号链接解析。

## 4. HTTP 限制与环境变量

| 环境变量 | 默认 | 解析规则 | 位置 |
| --- | --- | --- | --- |
| `OPFORGE_MAX_BODY_BYTES` | `1048576` | 既有：非法回退默认 | `backend/app.mbt` |
| `OPFORGE_REQUEST_TIMEOUT_MS` | `30000` | 正整数；非法/≤0 回退默认 | `backend/log.mbt`、`backend/app.mbt` |
| `OPFORGE_MAX_CONCURRENCY` | `64` | 正整数；非法/≤0 回退默认 | `backend/log.mbt`、`backend/app.mbt` |
| `OPFORGE_ALLOWED_PROGRAMS` | 空（不限制） | 逗号分隔 basename 列表，忽略空白项 | `runtime/process_worker.mbt` |
| `OPFORGE_LOG_LEVEL` | `info` | 大小写不敏感 `debug/info/warn|warning/error`，非法回退 info | `shared/log.mbt` 调用方 |

HTTP 行为：

- 并发：`handle_request` 取得全局信号量后处理，`defer release()`；
- 超时：`@async.with_timeout_opt(timeout_ms, ...)`，超时返回 `OpforgeError::timeout("request timed out after \{timeout_ms} ms")`；
- 请求 id：`req-\{@async.now()}`，写入响应日志；
- 内部错误：`error_response` 对 `ErrorCode::InternalError` 将 message 替换为 `internal server error`；
- 日志：每个响应记录 `level`、`method path -> status`、`request_id`，4xx/5xx 解析响应体 `error.code` 作为 `error_code`。

## 5. 持久化数据版本

| 文件 | schema 字段 | 兼容策略 | 错误消息包含 |
| --- | --- | --- | --- |
| `operators.json` | `schema_version`（`OperatorSnapshot`） | 空 → Validation；≠`1.0` → Internal；损坏/不兼容备份 `.corrupt` 后空库启动 | `schema_version` |
| `runs/<run_id>/run.json` | `schema_version`（`RunRecord`） | 加载先检查原始 JSON `schema_version`；≠`1.0` → Internal | `schema_version` |
| `pipelines/<pipeline_id>.json` | `schema_version`（`PipelineDefinition`） | 同上 | `schema_version` |

`SCHEMA_VERSION = "1.0"`（`shared/version.mbt`）。0.1.9 不做自动迁移。

## 6. 性能基线条目（`tools/perf`）

固定样例输出字段：

| 字段 | 含义 |
| --- | --- |
| `registry_list_1000_{iterations,total_ms,avg_ms}` | 内存注册表 1000 算子，过滤 category=`bench`、page_size=100 的 list 调用 |
| `registry_query_keyword_{iterations,total_ms,avg_ms}` | 同一注册表 keyword=`op-500` 过滤 |
| `pipeline_100_plan_{iterations,total_ms,avg_ms}` | 100 步线性流水线（`text.length`）计划生成 |
| `concurrent_runs_4_ms` / `concurrent_runs_succeeded` | 临时目录 `FileOperatorStore`，4 个并发 `execute_pipeline_run` 单步流水线 |
| `log_append_{iterations,ms,bytes,bytes_per_sec}` | 300 次 `append_step_log`，每行 257 字节（256 `x` + 换行） |

工具运行在 `@fs.tmpdir(prefix="opforge-perf-")` 临时目录，结束时尽力清理。
