# Sprint 8 — v0.1.8 MCP 服务端

- 周期：第 15–16 周（2 周）
- 前置版本：`v0.1.7`
- 里程碑：M4 多形态交付贯通
- 关联文档：[roadmap.md](../roadmap.md)

## 目标

按评估报告「以 MCP 服务为生态切入点」的策略，交付标准 MCP 服务端，让大模型/Agent 能通过工具调用完成算子查询、流水线校验与运行。

## 范围

### In scope

- 独立可执行 `mcp`（native），JSON-RPC 2.0 over stdio
- MCP 初始化握手、能力声明（tools）、基础错误处理
- 工具集合：算子查询、流水线校验、运行/状态查询、取消
- 复用 `core` / `runtime` 服务，与 HTTP 后端共享业务逻辑与数据目录
- MCP 协议测试与客户端集成验证
- 接入文档

### Out of scope

- MCP Resources / Prompts / Sampling（如时间允许可加只读 resource）
- HTTP/SSE 传输（0.1.x 先保证 stdio）
- 大模型自动生成流水线的编排逻辑（0.2.x+）

## 任务清单

- [x] **S8-T1** MCP 协议层：实现 `initialize`、`notifications/initialized`、`ping`、`tools/list`、`tools/call`；严格 JSON-RPC 2.0 格式（`jsonrpc`、`id`、`result/error`）；消息逐行读取，支持协议版本协商与错误码（-32700/-32600/-32601/-32602/-32603）。
- [x] **S8-T2** 工具定义与输入输出 Schema（由 `ParamSpec` 派生 JSON Schema）：
  - `list_operators`（category/modality/status 过滤）
  - `get_operator`（id、version?）
  - `validate_pipeline`（返回 errors/warnings）
  - `run_pipeline`（接受流水线定义或已保存 id，返回 run_id）
  - `get_run`（状态、步骤、错误摘要）
  - `get_run_logs`（run_id、step_id?、offset）
  - `cancel_run`（run_id）
- [x] **S8-T3** 工具执行层：组合 `core` 注册表、校验器、运行引擎；参数类型错误返回 `isError` 工具结果并带可读原因；工具内部异常不得导致服务退出。
- [x] **S8-T4** 入口与生命周期：支持 `OPFORGE_DATA_DIR`、`--data-dir`；启动加载注册表与历史运行；stdio 保持干净（日志写 stderr 或文件）。
- [x] **S8-T5** 测试：
  - JSON-RPC golden 测试（握手、工具列表、非法方法、非法参数、未知工具、非 JSON 行）
  - 工具调用集成测试：通过 stdin/stdout 管道驱动文档全文流程
- [x] **S8-T6** 客户端集成验证：使用标准 MCP 客户端（或测试脚本）连接，完成 `initialize → tools/list → list_operators → validate_pipeline → run_pipeline → get_run → get_run_logs`。
- [x] **S8-T7** 文档：`docs/mcp.md`（启动方式、客户端配置片段、工具说明与参数/返回样例、限制说明）；README 增加 MCP 入口。

## 交付物

- MCP 服务端可执行程序
- MCP 协议与工具测试
- `docs/mcp.md` 接入文档

## 验收标准

- [x] 标准 MCP 客户端可完成握手并列出全部约定工具，名称、描述、输入 Schema 正确
- [x] 通过 MCP 可完成：查询算子 → 校验流水线 → 启动运行 → 轮询状态 → 获取日志 → 取消运行
- [x] 非法 JSON、未知方法、未知工具、参数校验失败均返回规范错误且服务不崩溃
- [x] stdio 不混入非协议输出；错误日志不影响协议通信
- [x] MCP 与 HTTP 后端操作同一数据目录时结果一致
- [x] 文档中的客户端配置可直接使用；`make verify` 全绿

## 发布动作

- [x] `CHANGELOG.md` 更新 `0.1.8`
- [x] `moon.mod` 版本更新为 `0.1.8`
- [x] 打 tag：`v0.1.8`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| MCP 协议版本细节差异 | 按官方规范实现 initialize 版本协商；golden 测试固定报文 |
| stdio 日志污染协议流 | 日志统一走 stderr 或文件；集成测试断言 stdout 每行均为合法 JSON-RPC |
| 工具调用阻塞导致超时 | 长任务异步执行，`run_pipeline` 只返回 run_id，由 `get_run` 轮询 |
| 与 HTTP 服务数据竞争 | 单实例写锁/文件原子写；文档建议同一时间只运行一个写入进程 |


## 完成情况

- 状态：`Released`（`v0.1.8`）
- 交付：`mcp` JSON-RPC 2.0 over stdio 服务端（7 工具、ParamSpec JSON Schema、异步运行/轮询/日志/取消）、runtime 两段式提交/执行 API、协议/工具/集成测试、`docs/mcp.md`、`scripts/e2e.sh` MCP 流程、质量报告 `docs/quality/sprint-0.1.8.md` 与规格包 `specs/008-sprint-0.1.8-mcp-server/`。
- 偏差：stdio EOF 关闭会话时会取消未完成后台运行（文档说明保持会话至终态）；算子存储启动时加载快照，跨进程写入后需重启（沿用单写入进程约定）。
