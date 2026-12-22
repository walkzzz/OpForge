# 规格：加固与 0.1.x 稳定版（v0.1.9）

- 规格 ID：`009`
- 对应版本：`0.1.9`（Sprint 9）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.9.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[008 MCP 服务端](../008-sprint-0.1.8-mcp-server/spec.md)
- 安全审计：[docs/security.md](../../docs/security.md)
- 性能基线：[docs/performance.md](../../docs/performance.md)

---

## 1. 背景与问题

Sprint 1–8 已交付 `shared`/`core`/`runtime`/`backend`/`frontend`/`cmd`/`mcp` 全栈 MVP。在作为 `0.1.x` 稳定版对外演示与试用前，仍需集中处理安全边界、可观测性、兼容性策略、性能基线、端到端演示与文档收口：

- 子进程程序/参数、工作目录与数据文件缺少统一的限制与审计清单；
- HTTP 请求缺少超时与并发上限，内部错误可能把内部信息返回给调用方；
- JSON 解析对深度和规模没有统一上限，恶意输入可能耗尽资源；
- 日志格式不统一，缺少请求/运行 id、错误码与可配置级别；
- 持久化数据未统一校验 `schema_version`，未来版本数据可能被静默误解；
- 缺少可重复的性能基线与 `make e2e` 一键端到端脚本，文档分散。

## 2. 目标

在不新增功能范围的前提下完成 0.1.x 加固与稳定版发布：安全审计清单与测试、统一结构化日志、数据/协议兼容性策略、性能基线工具与文档、覆盖成功/校验失败/执行失败/超时/取消/MCP 的端到端脚本、完整文档（安全、性能、已知问题、ADR）以及质量门禁与发布记录。

## 3. 非目标（Out of scope）

- 新增算子/流水线功能或 0.2.x 的 GPU/外部生态接入；
- 多租户、鉴权、TLS、分布式部署与跨进程写锁；
- 破坏性协议变更或数据迁移框架（0.1.9 仅严格校验并拒绝不兼容版本）；
- 外部日志/指标 SDK、追踪系统与日志轮转。

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 运维/安全审查者 | 审计子进程、路径、HTTP 与 JSON 边界 | 有清单、有明确错误码与对应测试 |
| 开发者/维护者 | 排查请求与运行问题 | 统一 JSON 日志含时间/级别/组件/请求/运行/错误码，级别可配 |
| 使用方 | 运行 `make e2e` 验证四形态链路 | 成功/校验失败/执行失败/超时/取消/MCP 全覆盖，退出码判定 |
| 升级用户 | 加载旧/未来版本数据文件 | 不兼容 `schema_version` 明确拒绝并保留备份，不静默损坏 |

## 5. 用户故事

### US-001 安全边界与审计（P0）

作为安全审查者，我希望限制子进程调用、路径、HTTP 与 JSON 资源边界，并获得可追溯的审计清单与测试。

**验收场景**

- **AC-001**：进程程序拒绝空、NUL、`..` 路径组件与 shell（`PROCESS_COMMAND_INVALID` / `PROCESS_SHELL_FORBIDDEN`）；参数替换后含 NUL 拒绝；工作目录按词法规范化后必须位于数据目录内（`PROCESS_CWD_FORBIDDEN`）。
- **AC-002**：`OPFORGE_ALLOWED_PROGRAMS` 逗号分隔、大小写不敏感、按 basename 匹配（兼容可选 `.exe`）；不匹配返回 `PROCESS_PROGRAM_FORBIDDEN`；空/未设置不额外限制。
- **AC-003**：请求体超过 `OPFORGE_MAX_BODY_BYTES`（默认 1 MiB）返回 413；请求超时由 `OPFORGE_REQUEST_TIMEOUT_MS`（默认 30000ms）控制并返回 `TIMEOUT`；并发由 `OPFORGE_MAX_CONCURRENCY`（默认 64）信号量限制。
- **AC-004**：JSON 文档超过字符上限（默认 1048576）或嵌套深度超过限制（默认 64）时在解析前拒绝，错误包含 `size limit`/`depth`；字符串内括号与转义不误判。
- **AC-005**：HTTP `INTERNAL_ERROR` 响应体不包含内部错误细节，仅返回通用 `internal server error`；日志保留错误码与请求 id。
- **AC-006**：`docs/security.md` 列出每项审计项、策略与对应测试文件/测试名。

### US-002 可观测性（P0）

作为维护者，我希望关键操作输出统一结构化日志并可按级别过滤，便于定位问题且不污染 MCP stdout。

**验收场景**

- **AC-007**：日志为单行 JSON，字段 `ts`（毫秒）、`level`（DEBUG/INFO/WARN/ERROR）、`component`（runtime/backend/mcp）、`message`，可选 `request_id`/`run_id`/`error_code`；空可选字段省略。
- **AC-008**：`OPFORGE_LOG_LEVEL` 支持大小写不敏感 `debug/info/warn|warning/error`，非法值回退 `info`；低于阈值不输出。
- **AC-009**：关键操作有记录：注册持久化、校验失败、运行开始/结束/失败/取消、MCP 工具调用（含错误码）；HTTP 响应日志含请求 id。
- **AC-010**：全部日志写 stderr，MCP stdout 仅协议 JSON。

### US-003 兼容性与数据文件校验（P0）

作为升级用户，我希望数据文件版本不兼容时被明确拒绝且不损坏原文件。

**验收场景**

- **AC-011**：`operators.json`、`runs/<id>/run.json`、`pipelines/<id>.json` 加载时校验 `schema_version == SCHEMA_VERSION (1.0)`；不匹配返回明确错误，消息含 `schema_version`。
- **AC-012**：算子存储加载到不兼容/损坏数据时备份为 `.corrupt` 后以空库继续；测试覆盖不兼容版本与深嵌套 JSON。
- **AC-013**：数据文件解析同样受 JSON 深度/大小限制，超限按损坏处理。
- **AC-014**：`.mbti` 接口经 `moon check --deny-warn --target all` 生成校验；现有测试核对 MCP 工具 schema 与 shared/API 字段一致。

### US-004 性能基线、e2e 与文档收口（P1）

作为维护者，我希望有可重复性能基线、一键端到端脚本和完整文档，支撑稳定版发布。

**验收场景**

- **AC-015**：`moon run tools/perf --target native` 在临时目录/固定样例输出 JSON：注册表 1000 算子 list/query、100 步计划、4 并发运行、日志追加吞吐。
- **AC-016**：`docs/performance.md` 记录命令、环境/样例说明与实测数据。
- **AC-017**：`sh scripts/e2e.sh`（`make e2e`）覆盖成功运行、校验失败、执行失败、超时、取消与 MCP 工具调用（含无效流水线校验），失败以非零退出码终止。
- **AC-018**：`README.mbt.md`、`docs/architecture.md`、`docs/mcp.md` 等入口与文档一致；新增 `docs/known-issues.md`、`docs/adr/`、`docs/security.md`、`docs/performance.md`。
- **AC-019**：CI 包含全 target check/test、前端构建、fmt、复杂度、覆盖率与 Ubuntu e2e job。
- **AC-020**：全门禁通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、`moon build frontend --target js`、复杂度 ≤15 零违规、覆盖率观测、变异抽样 ≥80%。

## 6. 功能需求

| 编号 | 需求 | 优先级 |
| --- | --- | --- |
| FR-001 | 进程调用安全策略：无 shell、程序/参数 NUL 与 `..` 校验、cwd 词法规范化与数据目录约束、可选程序白名单 | P0 |
| FR-002 | HTTP 边界：请求体大小（已有）、请求超时、并发上限、内部错误信息脱敏 | P0 |
| FR-003 | 共享 JSON 限制校验与受限解析，应用于后端请求、runtime 数据文件与 MCP 协议行 | P0 |
| FR-004 | 统一结构化日志格式、级别解析与 `OPFORGE_LOG_LEVEL`，接入 runtime/backend/mcp 关键操作 | P0 |
| FR-005 | 持久化数据 `schema_version` 校验与拒绝策略；损坏/不兼容算子快照备份 `.corrupt` | P0 |
| FR-006 | 性能基线可执行工具与 `docs/performance.md` | P1 |
| FR-007 | e2e 脚本覆盖成功/校验失败/执行失败/超时/取消/MCP 与 `make e2e` | P1 |
| FR-008 | 文档收口（安全、性能、已知问题、ADR、README/架构/SDD/roadmap/CHANGELOG）与版本 0.1.9 | P1 |
| FR-009 | CI 增加 e2e job；质量门禁与质量报告 `docs/quality/sprint-0.1.9.md` | P1 |

## 7. 非功能需求

| 编号 | 需求 | 验证方式 |
| --- | --- | --- |
| NFR-001 | 全 target 零错误零警告 | `moon check --deny-warn --target all` |
| NFR-002 | native/wasm/wasm-gc 测试全通过且无 flaky | `moon test --deny-warn --target ...` |
| NFR-003 | 单函数圈复杂度 ≤ 15 | `moon run tools/quality --target native -- complexity --max 15` |
| NFR-004 | 覆盖率可观测，核心逻辑 ≥ 80% | `moon coverage analyze -- -f summary` |
| NFR-005 | 变异抽样得分 ≥ 80% | `tools/quality mutation --max-mutants 20 --min-score 80` |
| NFR-006 | 性能基线可重复、在临时目录运行且不依赖网络 | `moon run tools/perf --target native` |
| NFR-007 | MCP stdout 保持纯协议流 | 现有 MCP 测试与 e2e 检查 |

## 8. 关键实体

- `LogLevel`、`LogEntry`、`format_log_line`：共享日志模型与单行 JSON 格式。
- JSON 限制：`DEFAULT_JSON_MAX_CHARS=1048576`、`DEFAULT_JSON_MAX_DEPTH=64`、`validate_json_limits`、`parse_json_limited`。
- 进程策略：`normalize_fs_path`、`validate_process_cwd`、`resolve_program_allowlist_from`、`validate_program_allowlist`、`ProcessIssue` 错误码。
- 环境变量：`OPFORGE_LOG_LEVEL`、`OPFORGE_ALLOWED_PROGRAMS`、`OPFORGE_REQUEST_TIMEOUT_MS`、`OPFORGE_MAX_CONCURRENCY`（以及既有 `OPFORGE_ADDR`/`OPFORGE_DATA_DIR`/`OPFORGE_NO_SEED`/`OPFORGE_MAX_BODY_BYTES`/`OPFORGE_SERVER`）。
- 持久化契约：`SCHEMA_VERSION = "1.0"`，`operators.json`、`runs/<id>/run.json`、`pipelines/<id>.json`。

## 9. 边界与异常

- JSON 字符串中的括号、转义引号与未闭合字符串；多余 `}` 结构错误；超限在解析前返回安全错误。
- 程序路径：空字符串、NUL、`a/../b`、Windows 驱动器与混合分隔符；白名单大小写与 `.exe`。
- cwd：`./`、重复分隔符、`..` 回退越界、驱动器切换、`/` 根目录、前缀相似目录（`/data2` 不属于 `/data`）。
- HTTP：非法/超时/并发、Content-Type 不受支持（415）、超大请求体（413）、内部错误脱敏。
- 数据文件：非法 JSON、过深 JSON、未来 `schema_version`、损坏快照备份。
- 日志：缺失/空白/非法级别回退 Info；可选字段为空字符串时省略。

## 10. 依赖与假设

- 复用 `moonbitlang/core/async`、`@fs`、`@http`、`@json`、`@env`、`@stdio` 等既有依赖，不引入外部库。
- 所有持久化数据保持 `schema_version = "1.0"`；0.1.9 不引入迁移函数。
- 本地/CI 以 native 测试与脚本验证；JS target 测试仍需 Node 环境。
- 沙箱环境不执行 `sh scripts/e2e.sh` 与 CI workflow，相关结果由本地/CI 复验并在质量报告说明。

## 11. 验收标准

- [x] roadmap 第 8 节「0.1.x 发布完成标准」全部勾选
- [x] 安全审计清单无高危项，越界/注入/超限测试全部通过
- [x] 性能基线数据记录完整
- [x] `make e2e` 覆盖要求场景（脚本更新完成，沙箱未执行，见质量报告）
- [x] 文档可读、命令可复制执行
- [x] 无未关闭 P0/P1 缺陷；已知问题登记在 `docs/known-issues.md`
- [x] 门禁通过（JS 测试与 e2e 在沙箱外复验说明见报告）；tag `v0.1.9` 创建
