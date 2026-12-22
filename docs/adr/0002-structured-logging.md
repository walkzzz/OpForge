# ADR-0002：统一结构化日志（stderr JSON 行）

- 状态：已接受（0.1.9）
- 日期：0.1.9 开发周期
- 关联：[specs/009](../specs/009-sprint-0.1.9-hardening/spec.md)、[docs/security.md](../security.md)

## 背景

Sprint 8 结束时，backend 请求日志是 `println` 文本行，runtime 有零散 `eprintln`，缺少统一字段、日志级别、请求/运行 id 与错误码，难以排障与自动解析；同时 MCP 服务要求 stdout 只能输出协议 JSON。

## 决策

1. 在 `shared/log.mbt` 定义：
   - `LogLevel { Debug, Info, Warn, Error }` 与 `as_code`；
   - `parse_log_level`/`resolve_log_level_from`（`OPFORGE_LOG_LEVEL`，大小写不敏感，支持 `warn`/`warning`，非法回退 `Info`）；
   - `log_level_enabled(min, level)`；
   - `LogEntry`（`ts`/`level`/`component`/`message` + 可选 `request_id`/`run_id`/`error_code`）与 `format_log_line`（单行 JSON、空可选字段省略、正确转义）。
2. runtime/backend/mcp 各自提供轻量适配（`log_runtime`/`backend_log`/`mcp_log`），统一写 **stderr**；时间戳使用 `@async.now()` 毫秒。
3. 关键操作记录：
   - runtime：运行开始/结束/失败/取消（带 run_id/error_code）；
   - backend：每个 HTTP 响应的请求 id/状态/错误码、算子/流水线持久化、校验失败、取消请求；
   - mcp：每次 `tools/call`（工具名/request_id/可选 run_id/错误码）。
4. 不引入外部日志库与文件输出；不新增日志轮转。

## 备选方案

- **文本 key=value 日志**：可读但嵌套/转义/自动解析一致性差，放弃。
- **输出到 stdout**：会污染 MCP 协议流，放弃。
- **引入日志框架/文件 sink**：增加依赖与配置复杂度，0.1.x 不需要，放弃。

## 后果

- 机器可直接按行 `@json.parse` 日志；测试断言字段与转义。
- 日志级别为进程级环境变量，修改需重启进程；测试以纯函数 `resolve_log_level_from`/`parse_log_level` 覆盖。
- 排障信息（内部错误细节）只保留在服务端日志/既有 stderr，不出现在 HTTP 响应体。
