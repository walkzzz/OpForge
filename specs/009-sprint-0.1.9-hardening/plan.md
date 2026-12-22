# 技术方案：加固与 0.1.x 稳定版（v0.1.9）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.9`
- 状态：`Released`

## 1. 技术上下文

- 语言/构建：MoonBit 单模块 `walkzzz/opforge`；native target 承载 `backend`/`runtime`/`cmd/main`/`mcp`，js target 承载 `frontend`。
- 复用：`shared` 领域模型与错误码、`core` 纯逻辑、`runtime` 持久化/执行器、现有 `tools/quality` 质量工具与 `@async`/`@fs`/`@http`/`@stdio`。
- 无新增第三方依赖；性能基线工具 `tools/perf` 仅 native。

## 2. Constitution Check

| 原则 | 满足方式 |
| --- | --- |
| 规格先行 | 本规格包描述安全/可观测/兼容/性能/e2e/文档收口，任务 T001–T010 可追溯 |
| 单一事实来源 | JSON 限制与日志格式、环境变量解析集中在 `shared`/各层适配文件，避免重复契约 |
| 可验证 | 每项安全边界与日志格式均有单测/白盒集成测试映射到 `docs/security.md` |
| 可追溯 | `specs/009` 的 FR/AC 映射到 tasks、测试文件与 CHANGELOG `[0.1.9]` |
| 自动化门禁 | check/test/fmt/build/复杂度/覆盖率/变异/性能基线/e2e 脚本与 CI e2e job |
| 质量闭环 | 新发现问题修代码并补回归测试，记录到 `docs/quality/sprint-0.1.9.md` 缺陷表 |

## 3. 关键决策（摘要，详见 docs/adr/）

- **D-001 JSON 深度与大小限制前置**：在 `shared/json_limits.mbt` 实现词法预扫描，解析前拒绝超限文档；常量 `DEFAULT_JSON_MAX_CHARS=1048576`、`DEFAULT_JSON_MAX_DEPTH=64`。见 ADR-0001。
- **D-002 结构化 JSON 日志写 stderr**：`shared/log.mbt` 定义 `LogLevel`/`LogEntry`/`format_log_line`；runtime/backend/mcp 各自适配 `OPFORGE_LOG_LEVEL` 并写 stderr，保持 MCP stdout 纯协议。见 ADR-0002。
- **D-003 严格 schema_version 校验 + 拒绝策略**：加载 `operators.json`/`run.json`/pipeline 文件时校验 `schema_version == "1.0"`；不匹配返回含 `schema_version` 的错误，算子快照损坏/不兼容备份 `.corrupt`。见 ADR-0003。
- **D-004 进程安全策略复用现有解析层**：在 `runtime/process_worker.mbt` 增加路径词法规范化、cwd 包含检查、程序 NUL/`..`/空校验与可选白名单；在 `executor.mbt` 调用白名单校验。错误码沿用 `PROCESS_*` 前缀。
- **D-005 HTTP 加固在请求入口统一实施**：`backend/app.mbt` 在 `handle_request` 入口加并发信号量、请求超时与响应日志；`backend/router.mbt` 对 `InternalError` 响应脱敏；JSON 解析统一走 `parse_request_json`。
- **D-006 性能基线以独立工具输出 JSON**：`tools/perf` 在临时数据目录构造 1000 算子/100 步流水线与 4 并发运行，输出机器可读的毫秒/吞吐指标，不做脆弱的绝对阈值门禁。

## 4. 项目结构（新增/修改）

| 路径 | 职责 |
| --- | --- |
| `shared/json_limits.mbt` | JSON 大小/深度预扫描与受限解析 |
| `shared/log.mbt`、`shared/log_test.mbt` | 日志级别、结构化日志条目与格式；测试 |
| `runtime/log.mbt` | runtime 层结构化日志适配（`OPFORGE_LOG_LEVEL`） |
| `runtime/process_worker.mbt` | 路径规范化、cwd 包含检查、程序/参数安全策略、白名单解析/校验 |
| `runtime/executor.mbt` | 白名单校验；运行开始/结束/失败/取消日志 |
| `runtime/operator_store.mbt`、`runtime/run_store.mbt` | `schema_version` 校验与受限 JSON 解析 |
| `backend/log.mbt`、`backend/app.mbt`、`backend/router.mbt` | 请求超时、并发上限、结构化响应日志、JSON 限制、内部错误脱敏 |
| `mcp/protocol.mbt`、`mcp/log.mbt`、`mcp/server.mbt` | 协议行 JSON 限制、MCP 工具调用日志 |
| `tools/perf/` | 性能基线工具 |
| `scripts/e2e.sh`、`Makefile`、`.github/workflows/stable_check.yml` | 新增失败/超时/MCP 无效校验场景、`make e2e`、CI e2e job |
| `specs/009-*`、`docs/security.md`、`docs/performance.md`、`docs/known-issues.md`、`docs/adr/`、`docs/quality/sprint-0.1.9.md` | 规格、审计、基线、已知问题、ADR、质量报告 |

## 5. 接口与数据契约

- HTTP 环境变量：`OPFORGE_REQUEST_TIMEOUT_MS`（正整数，默认 30000）、`OPFORGE_MAX_CONCURRENCY`（正整数，默认 64）；非法/非正回退默认。
- 进程环境变量：`OPFORGE_ALLOWED_PROGRAMS`（逗号分隔 basename，空=不限制；大小写不敏感并容忍 `.exe`）。
- 日志环境变量：`OPFORGE_LOG_LEVEL`（`debug/info/warn|warning/error`，默认 `info`）。
- 日志 JSON 行：必选 `ts`/`level`/`component`/`message`，可选 `request_id`/`run_id`/`error_code`。
- 详情见 [contracts/security.md](contracts/security.md) 与 [data-model.md](data-model.md)。

## 6. 测试策略

- 共享层：`shared/log_test.mbt` 覆盖日志级别解析/阈值、日志行字段/转义/可选字段省略、JSON 大小/深度/字符串/结构边界。
- runtime：`process_worker_wbtest.mbt` 覆盖路径规范化/cwd/白名单/穿越拒绝；`operator_store_wbtest.mbt` 与 `run_store_wbtest.mbt` 覆盖不兼容 schema 与深 JSON；既有执行测试覆盖运行日志路径。
- backend：`app_wbtest.mbt` 覆盖超时/并发参数解析与请求 JSON 限制；`router_wbtest.mbt` 覆盖内部错误脱敏。
- mcp：既有 `mcp_wbtest.mbt` 协议/工具测试覆盖 stdout 与错误映射；协议行限制走共享逻辑。
- 质量：全 target check/test（native/wasm/wasm-gc）、构建、覆盖率、复杂度、变异、性能工具输出；e2e 脚本用于本地/CI 复验。

## 7. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| 请求超时误吞正常长请求 | 默认 30000ms 可通过 `OPFORGE_REQUEST_TIMEOUT_MS` 调整 |
| 内部错误脱敏使排障信息减少 | 日志保留错误码与 request_id；具体错误写 stderr/服务端 |
| JSON 限制误伤合法大文档 | 1 MiB 与 64 层与既有请求体上限一致；忽略字符串内括号/转义 |
| schema 严格校验导致旧数据无法加载 | 明确错误与 `.corrupt` 备份；迁移留待后续版本并记录已知问题 |
| 新增日志影响 MCP stdout | 所有日志使用 `eprintln`/stderr；MCP e2e 检查 stdout 纯 JSON |
| e2e 在 Windows/CI 环境差异 | e2e job 仅 Ubuntu；本地 Git Bash 复验；脚本使用 POSIX `sh` |
| 性能工具结果受机器环境影响 | 固定样例、临时目录、输出原始毫秒与吞吐，不做硬阈值断言 |

## 8. 实施阶段

1. 安全边界与共享 JSON 限制（T001–T002）。
2. 结构化日志与关键操作接入（T003）。
3. schema_version 校验与测试（T004）。
4. 性能基线工具与文档（T005）。
5. e2e/Makefile/CI（T006）。
6. 文档收口、版本提升与质量报告（T007–T009）。
7. 全门禁、变异与发布（T010）。
