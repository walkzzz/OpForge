# 安全与可观测性契约（v0.1.9）

- 规格：[spec.md](../spec.md)
- 方案：[plan.md](../plan.md)
- 数据模型：[data-model.md](../data-model.md)
- 状态：`Released`

## 1. 子进程执行契约

1. 进程算子必须以「程序 + argv 数组」直接启动，禁止 shell 拼接；`sh`/`bash`/`zsh`/`dash`/`cmd`/`powershell`/`pwsh`（含 `.exe`）返回 `PROCESS_SHELL_FORBIDDEN`。
2. 程序为空、含 NUL、含 `..` 路径组件返回 `PROCESS_COMMAND_INVALID`；参数在占位符替换后含 NUL 返回 `PROCESS_COMMAND_INVALID`。
3. 工作目录必须位于数据目录内：双方词法规范化后比较，`..` 不能逃逸，前缀相似目录（如 `/data2` vs `/data`）不视为子目录；违反返回 `PROCESS_CWD_FORBIDDEN`。
4. 若设置 `OPFORGE_ALLOWED_PROGRAMS`，程序 basename（大小写不敏感、可选 `.exe`）必须在列表中，否则返回 `PROCESS_PROGRAM_FORBIDDEN`；未设置或空列表不额外限制。
5. 进程环境仅注入 `OPFORGE_RUN_ID`、`OPFORGE_STEP_ID`、`OPFORGE_INPUT_DIR`、`OPFORGE_OUTPUT_DIR`、`OPFORGE_DATA_DIR`、`OPFORGE_ATTEMPT` 等明确变量。

## 2. HTTP 入口契约

| 边界 | 规则 | 结果 |
| --- | --- | --- |
| 请求体大小 | `OPFORGE_MAX_BODY_BYTES`，默认 1 MiB | 超限 `413 PAYLOAD_TOO_LARGE` |
| Content-Type | POST/PUT 非 JSON 且非空 | `415 UNSUPPORTED_MEDIA_TYPE` |
| 请求超时 | `OPFORGE_REQUEST_TIMEOUT_MS`，默认 30000ms，正整数 | 超时错误 `TIMEOUT` |
| 并发上限 | `OPFORGE_MAX_CONCURRENCY`，默认 64，正整数 | 请求在信号量上排队 |
| JSON 限制 | 默认最大 1048576 字符、深度 64；字符串内括号忽略 | 非法/超限 → `INVALID_JSON`（含 `size limit` / `depth` 说明） |
| 内部错误 | `ErrorCode::InternalError` 响应 | body message 固定 `internal server error`，不泄露内部路径/细节 |

所有响应记录结构化日志（stderr）：`method path -> status`、`request_id`，错误响应附带 `error_code`。

## 3. JSON 解析契约

- 后端请求解析、算子快照/运行记录/流水线加载、MCP 协议行统一调用 `shared/json_limits.mbt` 的受限解析/校验。
- JSON 深度/大小限制错误文案：
  - `JSON document exceeds size limit of N characters`
  - `JSON nesting depth exceeds limit of N`
  - `invalid JSON string` / `invalid JSON structure` / `invalid JSON`
- MCP 协议行超限或非法 JSON 返回 `-32700` Parse error，`id` 为 `null`。

## 4. 日志契约

- 输出：stderr 单行 JSON；stdout 不得写入日志（MCP 协议流除外）。
- 必选字段：`ts`（毫秒整数）、`level`（`DEBUG|INFO|WARN|ERROR`）、`component`（`runtime|backend|mcp`）、`message`。
- 可选字段：`request_id`、`run_id`、`error_code`（`None`/空字符串省略）。
- 级别阈值由 `OPFORGE_LOG_LEVEL` 控制：`debug`、`info`（默认）、`warn`/`warning`、`error`，大小写不敏感，非法值回退 `info`。
- 关键操作记录：
  - runtime：运行开始（`run started`）、结束（`run finished`）、失败（`run failed` + error_code）、取消（`run cancelled` + `CANCELLED`）；
  - backend：每个响应（含 request_id、错误码）、算子/流水线持久化成功或失败、校验失败（`VALIDATION_ERROR`）、取消请求；
  - mcp：每次 `tools/call`（工具名、request_id、可选 run_id，错误时 error_code），级别按成功/失败区分 Info/Warn。

## 5. 数据兼容契约

- 所有持久化数据必须携带 `schema_version`，当前仅支持 `1.0`。
- 算子快照：空版本 → Validation error；不匹配/解码失败/JSON 超限 → 备份 `<file>.corrupt` 后空库继续，错误含 `schema_version` 或损坏说明。
- 运行记录/已保存流水线：不匹配 `schema_version` 返回 `InternalError`，消息含 `schema_version`；深 JSON/非法 JSON 返回 `InternalError`（`corrupt`）。
- 无自动迁移；升级策略与未来迁移要求记录在 `docs/adr/0003-schema-version-policy.md` 与 `docs/known-issues.md`。

## 6. API/MCP 契约一致性

- 公共类型以 `moon check` 生成的 `.mbti` 为接口基线；本版本无破坏性 API/MCP 字段变更。
- MCP 工具输入 Schema 由 `ParamSpec` 派生，与 REST API 算子参数语义一致；`tools/list` 7 工具保持兼容。
- 新增环境变量均为可选且默认保持原行为；`INTERNAL_ERROR` 消息脱敏属于安全加固变更，在 `CHANGELOG.md` 说明。
