# 规格：MCP 服务端（v0.1.8）

- 规格 ID：`008`
- 对应版本：`0.1.8`（Sprint 8）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.8.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[007 Rabbita Web 控制台](../007-sprint-0.1.7-web-console/spec.md)
- 接入文档：[docs/mcp.md](../../docs/mcp.md)

---

## 1. 背景与问题

Sprint 1–7 已交付 HTTP API、CLI、执行引擎与 Web 控制台，但大模型/Agent 无法通过标准工具协议直接调用 opforge。需要交付基于 JSON-RPC 2.0 over stdio 的独立 MCP 服务端，复用 `core`/`runtime` 与同一数据目录，使标准 MCP 客户端可完成算子查询、流水线校验、异步运行、状态与日志轮询和取消。

## 2. 目标

实现 `mcp` native 可执行程序：逐行 JSON-RPC 2.0 协议、初始化握手与版本协商、`ping`、`tools/list`、`tools/call`；暴露 `list_operators`、`get_operator`、`validate_pipeline`、`run_pipeline`、`get_run`、`get_run_logs`、`cancel_run`；`get_operator` 由 `ParamSpec` 派生参数 JSON Schema；`run_pipeline` 提交后立即返回 `run_id` 并在后台执行；stdout 仅输出协议 JSON，日志写 stderr；提供测试、文档与端到端脚本覆盖。

## 3. 非目标（Out of scope）

- MCP Resources / Prompts / Sampling / Elicitation
- HTTP/SSE 传输（0.1.x 仅 stdio）
- 通过 MCP 注册或修改算子/流水线（只读查询算子、校验/运行流水线）
- 多进程并发写同一数据目录的锁协调（文档沿用单写入进程约定）

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| MCP 客户端/Agent | 握手、列出工具、查询算子与参数 Schema | 标准报文、可读错误、服务不崩溃 |
| Agent 编排者 | 校验流水线、提交运行、轮询状态与日志 | `run_pipeline` 快速返回 run_id，可轮询/取消 |
| 维护者 | 同一数据目录与 HTTP/CLI 联用、回归测试 | 数据一致、stdio 干净、测试可本地运行 |

## 5. 用户故事

### US-001 协议握手与工具发现（P0）

作为 MCP 客户端，我希望完成 JSON-RPC 2.0 握手、协议版本协商、ping 与工具列表查询，并在非法报文时得到规范错误。

**验收场景**

- **AC-001**：`initialize` 返回协商后的 `protocolVersion`、`capabilities.tools`、`serverInfo {name:"opforge", version}` 与说明。
- **AC-002**：`notifications/initialized` 等通知不产生响应；`ping` 返回 `{}`；`tools/list` 返回 7 个约定工具及含 `additionalProperties:false` 的输入 Schema。
- **AC-003**：非法 JSON 返回 `-32700`（id 为 null）；非对象/缺 jsonrpc/错误版本/非法 id 返回 `-32600`；未知方法 `-32601`；`tools/call` 缺名称或未知工具 `-32602`；服务持续处理后续行。

### US-002 算子查询与参数 Schema（P0）

作为 Agent，我希望按条件列出算子、查询单个算子及版本，并获得由 ParamSpec 派生的参数 JSON Schema。

**验收场景**

- **AC-004**：`list_operators` 支持 category/modality/status/tag/keyword/page/page_size 过滤分页，结果与 HTTP 后端同一数据目录一致。
- **AC-005**：`get_operator` 支持 id 与可选 version 返回 `{operator, params_schema}`；`params_schema` 由 ParamSpec 派生 type/enum/min/max/default/description/required。
- **AC-006**：不存在算子、非法状态过滤、错误参数类型、未知参数均返回 `isError:true` 结构化错误且不终止服务。

### US-003 流水线校验、异步运行、日志与取消（P0）

作为 Agent 编排者，我希望校验内联或已保存流水线，提交运行后立即拿到 run_id，轮询运行/日志并在需要时取消。

**验收场景**

- **AC-007**：`validate_pipeline` 支持 `pipeline` 内联对象或 `pipeline_id`，返回 `ValidationReport`（valid/errors/warnings），不存在的已保存流水线返回 `NOT_FOUND` 工具错误。
- **AC-008**：`run_pipeline` 支持内联/已保存流水线、run_id、timeout_ms、run_timeout_ms、max_retries；校验通过后预创建 Pending 运行记录并后台执行，立即返回 `{run_id, pipeline_id, status:"pending"}`；重复 run_id 返回 `CONFLICT`。
- **AC-009**：`get_run` 返回 RunRecord（状态/步骤/错误）；`get_run_logs` 支持 run_id、可选 step_id、offset 非负，返回 LogChunk；错误参数/不存在运行有结构化错误。
- **AC-010**：`cancel_run` 为运行中任务写入取消标记，随后 `get_run` 变为 `Cancelled` 且步骤状态/日志包含取消；未知运行返回 `NOT_FOUND`。

### US-004 数据目录、stdio 洁净与测试文档（P0/P1）

作为维护者，我希望 MCP 与 HTTP 后端共享数据目录、stdout 严格为协议流，并有协议/工具/API 测试与接入文档。

**验收场景**

- **AC-011**：支持 `--data-dir` 与 `OPFORGE_DATA_DIR`，默认 `data`；启动加载算子存储并（未禁用时）种子示例算子，日志全走 stderr；`--help`/`--version` 可用。
- **AC-012**：`handle_rpc_line`/工具层测试覆盖握手、工具列表、非法报文、未知工具/方法、参数错误、算子查询、校验、运行/轮询/日志/取消；真实 stdio 冒烟验证 stdout 每行均为 JSON-RPC。
- **AC-013**：`docs/mcp.md` 提供启动方式、客户端配置、7 工具参数/返回样例与限制；`scripts/e2e.sh` 覆盖同一数据目录下的 MCP 全流程。
- **AC-014**：`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 ≤15、变异抽样 ≥80%、覆盖率观测完成。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | JSON-RPC 2.0 逐行解析/响应、错误码、通知、版本协商、initialize/ping/tools/list/tools/call | P0 | US-001 |
| FR-002 | 7 个 MCP 工具定义与输入 Schema，含 ParamSpec→JSON Schema 派生 | P0 | US-001/002 |
| FR-003 | 工具执行层：参数类型校验、域错误映射、`isError` 结果、未知工具/参数协议错误、异常隔离 | P0 | US-002/003 |
| FR-004 | `run_pipeline` 异步：预创建 Pending 记录 + 后台执行；runtime 提供 submit/execute 两段 API | P0 | US-003 |
| FR-005 | stdio 生命周期：`--data-dir`/环境变量、加载存储与种子、日志写 stderr、EOF 退出 | P0 | US-004 |
| FR-006 | 测试：协议 golden/解析错误、工具定义/ParamSpec schema、工具调用集成（校验→运行→轮询→日志→取消）、CLI 参数解析 | P0 | US-004 |
| FR-007 | 文档与脚本：`docs/mcp.md`、README/架构/SDD/roadmap/质量报告、`scripts/e2e.sh` MCP 流程、质量工具默认扫描 `mcp` | P1 | US-004 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查零警告 | `moon check --deny-warn --target all` 退出码 0 |
| NFR-002 | 既有行为不破坏 | Sprint 1–7 测试全通过；HTTP/CLI 接口不变 |
| NFR-003 | stdio 洁净 | 服务运行期 stdout 每行均为合法 JSON-RPC；诊断仅 stderr |
| NFR-004 | 健壮性 | 非法 JSON/未知方法/未知工具/参数错误/运行不存在均返回规范错误且不崩溃 |
| NFR-005 | 复杂度门禁 | `tools/quality complexity --max 15` 0 违规 |
| NFR-006 | 质量观测 | 覆盖率报告与变异抽样 ≥80% |
| NFR-007 | 平台 | `mcp` native 可执行；Windows/Unix 测试无平台专属假设（慢进程测试按 OS 分支） |

## 8. 边界与异常场景

- 非法/空行：空行忽略；无法解析行返回 `-32700` 后继续服务。
- 通知：无 id 不回复；无状态依赖。
- 工具参数：非对象/未知字段/缺必填/类型错误/数值越界均返回 `isError:true` 与 `ApiErrorEnvelope` 格式 error（code/message）。
- 流水线：同时给 pipeline 与 pipeline_id、都未给、非合法定义、校验失败均有可读错误；保存的 pipeline_id 不存在返回 NOT_FOUND。
- 运行：重复 run_id CONFLICT；取消未知运行 NOT_FOUND；日志 offset 负数校验失败；取消后步骤/运行状态与日志可见。
- 数据目录：存储损坏时降级为空存储并 stderr 告警；HTTP 与 MCP 同时写同一目录按既有风险约定由用户避免。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-014 全部通过
- [x] 7 个工具与异步运行/取消/日志流程测试通过，stdio 冒烟通过
- [x] 文档、脚本、版本与质量报告完成
- [x] 版本 `0.1.8` 与 tag 完成

## 10. 依赖与假设

- 依赖 Sprint 2–6 的 `shared`/`core`/`runtime` 模型、校验/执行引擎、算子/流水线/运行持久化。
- 依赖 `moonbitlang/core/async/stdio` 逐行读写。
- 标准 MCP 客户端以 JSON-RPC 2.0 行协议连接；协议版本支持 `2025-06-18`/`2025-03-26`/`2024-11-05`，未知请求版本回落最新支持版本。

## 11. 澄清记录

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| `run_pipeline` 是否等待完成 | 否；预创建 Pending 记录后立即返回 `run_id`，后台任务执行，`get_run` 轮询 | runtime 新增 submit/execute 两段 API；客户端用 `get_run` 等待终态 |
| 工具错误 vs JSON-RPC 错误 | 工具业务/参数错误返回 `isError:true` 结果（`{error:{code,message}}`）；未知工具/缺名称/非法 params 返回 `-32602` | 客户端统一先判 JSON-RPC error 再解析工具 content |
| run_pipeline 返回载荷 | `{run_id, pipeline_id, status:"pending"}` | get_run 返回完整 RunRecord |
| get_operator 输出 | `{operator, params_schema}`，schema 由 ParamSpec 派生 | 满足 Agent 构造步骤参数需求，同时保留原 descriptor |
| 协议版本 | 支持三版并协商，未知回落 `2025-06-18` | 兼容主流 MCP 客户端 |
| 存储刷新 | 启动加载一次，与 HTTP 后端内存模型一致；跨进程写需重启/单写者 | 文档说明限制 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.8 实现 | 初版规格：stdio JSON-RPC、7 工具、异步运行、测试、文档与质量门禁 |
| 0.1.8 发布 | 实现/测试/文档/质量报告完成，状态更新为 `Released` |
