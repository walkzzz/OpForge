# 安全审计清单（0.1.9）

本文档记录 0.1.x 稳定版的安全边界、实现位置、测试映射与已知限制。对应规格包 [009](../specs/009-sprint-0.1.9-hardening/spec.md)。

## 1. 审计结论

- 审计范围：子进程调用、数据目录/路径、HTTP 请求、JSON 解析、日志、持久化数据版本兼容。
- 结论：无未关闭高危项；所有边界均有对应测试或明确文档化限制（见 [known-issues.md](known-issues.md)）。
- 默认监听地址为 `127.0.0.1:8080`，**无鉴权/TLS**，仅建议本机或受信网络演示使用（已登记已知问题）。

## 2. 子进程与路径

| 审计项 | 策略 | 实现 | 测试 |
| --- | --- | --- | --- |
| 禁止 shell 解释器 | 直接 argv；`sh`/`bash`/`zsh`/`dash`/`cmd`/`powershell`/`pwsh`（含 `.exe`）返回 `PROCESS_SHELL_FORBIDDEN` | `runtime/process_worker.mbt` `is_forbidden_shell_program`/`program_policy_issue` | `runtime/process_worker_wbtest.mbt`、`runtime/execution_wbtest.mbt`（既有 shell 拒绝用例） |
| 程序路径安全 | 程序空、含 NUL、含 `..` 路径组件返回 `PROCESS_COMMAND_INVALID` | `program_policy_issue`、`contains_nul`、`has_parent_component` | `runtime/process_worker_wbtest.mbt` `"process cwd normalization and program allowlist"` |
| 参数注入/截断 | 占位符替换后每个参数检查 NUL；构造/校验阶段双重检查 | `resolve_process_command`、`validate_process_invocation` | 同上 + 既有模板/参数测试 |
| 工作目录越界 | `normalize_fs_path` 词法归一化后必须等于数据目录或为其子路径；拒绝 `/data/../etc`、`/data2` 前缀绕过、驱动器切换 | `normalize_fs_path`、`validate_process_cwd` | 同上 |
| 程序白名单 | `OPFORGE_ALLOWED_PROGRAMS` 逗号分隔 basename；大小写不敏感并容忍可选 `.exe`；不匹配 `PROCESS_PROGRAM_FORBIDDEN`；空/未设置不限制 | `resolve_program_allowlist_from`、`validate_program_allowlist`、`runtime/executor.mbt` | 同上 |
| 数据/运行/流水线 ID 路径穿越 | `is_safe_component` 仅允许字母数字 `._-`，拒绝 `/`、`\`、`..`、`.`；保留 id 拒绝 | `runtime/run_store.mbt` | 既有 `run_store_wbtest.mbt` 非法 id 用例 |

## 3. HTTP 边界

| 审计项 | 策略 | 实现 | 测试 |
| --- | --- | --- | --- |
| 请求体大小 | 默认 1 MiB，`OPFORGE_MAX_BODY_BYTES` 可覆盖，超限 413 `PAYLOAD_TOO_LARGE` | `backend/app.mbt` | 既有 `backend/app_wbtest.mbt` 请求体上限用例 |
| 请求超时 | `OPFORGE_REQUEST_TIMEOUT_MS`（正整数，默认 30000ms）；超时返回 `TIMEOUT` 错误响应，不挂起连接 | `backend/log.mbt` `resolve_request_timeout_ms_from`、`backend/app.mbt` `handle_request` | `backend/app_wbtest.mbt` `"request timeout concurrency and json limits"` |
| 并发上限 | `OPFORGE_MAX_CONCURRENCY`（正整数，默认 64）全局异步信号量，请求排队处理 | `backend/log.mbt` `request_semaphore`、`backend/app.mbt` | 同上（默认值与非法回退解析） |
| 内部信息脱敏 | `ErrorCode::InternalError` 响应 message 固定 `internal server error`；细节仅服务端日志/既有 stderr | `backend/router.mbt` `error_response` | `backend/router_wbtest.mbt` `"internal error response hides internal details"` |
| Content-Type | POST/PUT 非 JSON 且非空返回 415 | `backend/app.mbt` | 既有后端测试 |
| 请求 JSON 限制 | 受限解析（1 MiB / 64 层），错误映射 `INVALID_JSON` | `backend/app.mbt` `parse_request_json` | `backend/app_wbtest.mbt` `"request timeout concurrency and json limits"` |

## 4. JSON 解析资源限制

| 审计项 | 策略 | 实现 | 测试 |
| --- | --- | --- | --- |
| 文档大小 | 默认最大 `1048576` 字符（与请求体 1 MiB 一致），解析前拒绝，错误含 `size limit` | `shared/json_limits.mbt` `check_json_size`/`validate_json_limits` | `shared/log_test.mbt` `"json limits enforce depth size and string boundaries"` |
| 嵌套深度 | 默认最大 64 层；字符串字面量与转义中的括号不计数；超限错误含 `depth` | `shared/json_limits.mbt` `scan_json_structure`/`update_json_depth` | 同上 |
| 结构/字符串异常 | 多余闭合 `}`/`]` → `invalid JSON structure`；未闭合字符串 → `invalid JSON string`；解析失败 → `invalid JSON` | `advance_json_string_state`、`parse_json_limited` | 同上 |
| MCP 协议行 | 逐行输入同样受限，超限/非法返回 `-32700` Parse error（id null），服务继续处理下一行 | `mcp/protocol.mbt` `parse_rpc_line` | 既有 `mcp/mcp_wbtest.mbt` 协议测试 + 共享限制测试 |

## 5. 日志与错误信息

| 审计项 | 策略 | 实现 | 测试 |
| --- | --- | --- | --- |
| 日志不污染协议流 | 所有结构化日志写 stderr；MCP stdout 仅 JSON-RPC 行 | `shared/log.mbt` 调用方均使用 `eprintln`；e2e 校验 MCP stdout 全 `{` 开头 | `shared/log_test.mbt`、`mcp/mcp_wbtest.mbt`、`scripts/e2e.sh` |
| 日志字段可控 | 单行 JSON，固定字段 + 可选 `request_id`/`run_id`/`error_code`，空值省略；字符串由 JSON 序列化转义 | `shared/log.mbt` `format_log_line` | `shared/log_test.mbt` `"structured log line contains fields and escapes text"` |
| 日志级别 | `OPFORGE_LOG_LEVEL` 大小写不敏感，非法回退 `Info`；低于阈值不输出 | `shared/log.mbt` `parse_log_level`/`log_level_enabled`；各层适配 | `shared/log_test.mbt` `"log level parsing and threshold"` |
| 内部错误不泄露 | 响应体脱敏（见 HTTP 表）；日志仅记录方法/路径/状态/错误码/request_id，不打印请求体或堆栈 | `backend/router.mbt`、`backend/log.mbt` | `backend/router_wbtest.mbt` |

## 6. 持久化数据兼容

| 审计项 | 策略 | 实现 | 测试 |
| --- | --- | --- | --- |
| 算子快照 schema | 必须为 `1.0`；空 → Validation；不匹配/解码失败/超限 → 备份 `.corrupt` 后空库继续，错误消息含 `schema_version` 或损坏说明 | `runtime/operator_store.mbt` `validate_snapshot`/`decode_snapshot`/加载流程 | `runtime/operator_store_wbtest.mbt` 新增不兼容 schema 与深嵌套 JSON 用例 |
| 运行记录 schema | 先提取原始 `schema_version` 再解码；不匹配 `InternalError` 含 `schema_version`；深/非法 JSON → `corrupt` | `runtime/run_store.mbt` `load_run_record` | `runtime/run_store_wbtest.mbt` `"schema version mismatch and oversized json are rejected"` |
| 已保存流水线 schema | 同上 | `runtime/run_store.mbt` `load_pipeline_by_id` | 同上 |
| 深嵌套数据文件 | 受限 JSON 解析，超限按损坏拒绝 | `parse_json_limited` 调用点 | 同上 + operator_store 新增用例 |
| 无静默迁移 | 0.1.9 仅严格拒绝，不做自动迁移；策略见 ADR-0003 | `shared/version.mbt` `SCHEMA_VERSION` | 上述测试 |

## 7. 剩余风险与缓解

- **无鉴权/TLS**：默认仅监听本机 loopback；对外部署需前置反向代理与访问控制（0.2.x 范围）。
- **路径检查为词法判断**：不解析符号链接；数据目录内不应放置指向外部的符号链接（见 known-issues）。
- **进程算子仍可执行白名单外程序**：未设置 `OPFORGE_ALLOWED_PROGRAMS` 时只阻止 shell 与非法路径；受信环境建议显式配置白名单。
- **请求超时/并发参数为进程级**：多实例部署需分别配置；无跨进程限流。
- **日志包含方法/路径**：不包含请求体与运行数据内容；`run_id`/`request_id` 可关联排查。
