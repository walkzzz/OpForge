# 技术方案：MCP 服务端（v0.1.8）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.8`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.8.md](../../sprints/sprint-0.1.8.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 新包：`mcp`（native 可执行，依赖 `shared`/`core`/`runtime`、`@async`、`@stdio`、`@json`、`@env`、`@utf8`）
- runtime：新增提交/执行两段式 API 以支持 MCP 异步运行
- 质量门禁：复杂度 ≤ 15、覆盖率观测、变异抽样 20（≥80）；quality 默认扫描路径加入 `mcp`

## 2. Constitution Check

- [x] 规格与任务追溯（US/FR/NFR/AC ↔ 实现/测试）
- [x] 共享模型与错误模型复用 `shared`，工具错误使用 `ApiErrorEnvelope` 形状
- [x] 复用 `core` 校验与 `runtime` 存储/执行，不复制业务规则
- [x] stdout 仅协议 JSON，启动/错误日志走 stderr
- [x] 非法 JSON/未知方法/未知工具/参数错误/域错误均有规范映射与测试
- [x] 异步运行不阻塞 stdio 主循环，可轮询与取消
- [x] 文档 `docs/mcp.md`、e2e、版本发布与质量报告任务齐备

## 3. 技术决策

### D-001 逐行 JSON-RPC 2.0，纯协议层与异步执行层分离

- 选择：`mcp/protocol.mbt` 负责解析、id 保持、错误码、版本协商、工具定义；`mcp/tools.mbt` 负责参数字典解码与工具执行；`mcp/server.mbt` 负责方法分发、stdio 循环。
- 理由：纯协议/工具函数可在 native 测试直接断言；stdio 层保持薄且仅做逐行读写。
- 影响：工具定义与 schema 由 `protocol.mbt` 统一生成；工具错误不抛异常而是 `ToolOutcome`。

### D-002 7 工具输入/输出契约

- 选择：`list_operators`（过滤分页）、`get_operator`（id/version? → `{operator, params_schema}`）、`validate_pipeline`（pipeline 或 pipeline_id → ValidationReport）、`run_pipeline`（pipeline/pipeline_id/run_id/超时/重试 → `{run_id, pipeline_id, status:"pending"}`）、`get_run`、`get_run_logs`（step_id?/offset）、`cancel_run`。
- 理由：覆盖 Sprint 8 约定工具并支持内联与已保存流水线；工具参数严格校验未知字段与类型。
- 影响：业务错误返回 `isError:true` + `{"error":{"code","message"}}`；协议错误返回 JSON-RPC error；未知工具 `-32602`。

### D-003 ParamSpec 派生 JSON Schema

- 选择：`mcp/schema.mbt` 实现 `param_spec_to_json_schema`（String→string、Int→integer、Float→number、Bool→boolean、Enum→string+enum、Json→任意、Path→string+format=path，映射 default/min/max/description）与 `operator_params_schema`（object + properties + required + additionalProperties:false），由 `get_operator` 返回 `params_schema`。
- 理由：方便 Agent 构造步骤参数；与 `shared.ParamSpec` 单一事实来源一致。
- 影响：schema 与 descriptor JSON 独立，测试覆盖全部 ParamType 与 required 列表。

### D-004 异步 `run_pipeline` 与 runtime 两段式 API

- 选择：runtime 新增 `submit_pipeline_run(data_dir, pipeline, plan, run_id)`（校验 run_id/执行名，检查冲突，创建并持久化 Pending 记录）与 `execute_submitted_pipeline_run(store, data_dir, pipeline, plan, record, options)`（从 Pending 启动并执行）；原 `execute_pipeline_run` 组合两者保持既有同步语义。
- MCP `run_pipeline` 同步校验/规划/提交 Pending 记录后 `group.spawn_bg(no_wait=true)` 在后台执行 `execute_submitted_pipeline_run`，立即返回 run_id。
- 理由：保证 `run_pipeline` 返回后 `get_run` 立即可见 Pending/Running，不存在竞态；支持运行中 `get_run`/`get_run_logs`/`cancel_run`；取消由执行器轮询 cancel 标记生效。
- 影响：runtime 公共 API 增加两个函数；新增执行测试覆盖提交持久化、重复冲突与执行成功。

### D-005 stdio 生命周期与数据目录

- 选择：`mcp/cli.mbt` 解析 `--data-dir`/`--data-dir=`、`--help`、`--version`、未知参数失败；`main.mbt` 用参数或 `@runtime.resolve_data_dir()`，`load_operator_store(Some(dir))`（失败降级空 store 并 stderr 告警），`seed_example_operators`（受 `OPFORGE_NO_SEED` 控制）后 `serve_stdio`。`serve_stdio` 用 `@async.with_task_group` 创建后台任务组，`@stdio.stdin.text.read_line()` 逐行，空白跳过，响应经 `@stdio.stdout.write(utf8)` 写出；EOF 结束。
- 理由：stdout 无构建/启动诊断污染；与 backend 同一解析与种子语义；`--data-dir` 支持隔离测试与共享数据目录验证。
- 影响：任务组退出会取消未完成后台运行（客户端 EOF 关闭会话）；测试通过 in-process 任务组驱动完整轮询与取消。

### D-006 测试与 e2e 策略

- 选择：`mcp/mcp_wbtest.mbt` 使用临时目录 + 内存注册种子算子覆盖：协议解析/错误/版本协商、工具定义与 ParamSpec schema、CLI 参数、握手/列表/错误映射、算子查询与参数校验、校验→运行→轮询→日志→重复冲突/已保存流水线、慢运行取消。`scripts/e2e.sh` 在同一数据目录（已含 HTTP 注册算子/保存流水线）上以 FIFO 驱动真实 `mcp` 二进制完成握手/list/validate/get/run/poll/logs/cancel/未知工具，并断言 stdout 全为 JSON 行。
- 理由：沙箱无标准 MCP 客户端，in-process 测试覆盖协议与异步全流程，e2e 脚本覆盖真实 stdio 管道；本地另以 `moon run mcp` 管道冒烟验证 stdout 洁净。
- 影响：`moon test --deny-warn --target all` 运行 MCP native 测试；macOS/Windows 慢进程分支按 `OS` 选择 `ping.exe` 或 `/bin/sleep`。

## 4. 项目结构（新增/修改）

```text
mcp/moon.pkg             # native 可执行包依赖
mcp/main.mbt             # 入口/数据目录/加载种子/启动 stdio
mcp/cli.mbt              # --data-dir/--help/--version 解析
mcp/protocol.mbt         # JSON-RPC 解析/封装、错误码、版本协商、工具定义
mcp/schema.mbt           # ParamSpec → JSON Schema
mcp/tools.mbt            # 7 工具执行、参数校验、ToolOutcome
mcp/server.mbt           # 方法分发、tools/call、stdio 循环
mcp/mcp_wbtest.mbt       # 协议/工具/集成/取消/CLI 测试
runtime/executor.mbt     # submit_pipeline_run/execute_submitted_pipeline_run 重构
runtime/execution_wbtest.mbt # pending 提交/冲突/执行测试
tools/quality/*          # 默认扫描路径加入 mcp
scripts/e2e.sh           # MCP stdio 流程
docs/mcp.md              # 接入文档
specs/008-.../           # 本规格包
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| 协议层 | parse/通知/parse error/invalid request/id 保持、版本协商、工具定义、参数 schema | native 白盒单测 |
| 工具层 | 参数类型/未知字段/isError、算子列表/详情、校验报告、异步运行与轮询、日志偏移、取消、重复冲突 | native 异步集成测试（临时目录+任务组） |
| runtime | Pending 记录持久化、重复提交冲突、execute_submitted 成功与输出 | native 白盒测试 |
| stdio | 真实进程管道握手、工具列表、运行/轮询、stdout 全 JSON | `scripts/e2e.sh` + 本地 `moon run mcp` 冒烟 |
| 质量 | check/test、复杂度、覆盖率、变异、格式/接口 diff | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| stdio 日志污染协议 | 运行期只用 stdout 写协议行，诊断统一 eprintln；e2e/冒烟断言每行 JSON |
| 后台任务与 EOF 取消 | 提交记录先持久化；测试轮询终态；文档说明会话结束取消未完成运行 |
| 参数解析覆盖不全 | 统一字段 helper（类型/未知字段/整数范围/必填）与工具返回 `isError` 结构化错误 |
| 与 HTTP 后端并发写数据竞争 | 复用既有原子文件写与单写入进程约定；文档注明跨进程写需避免并发/重启刷新 |
| 复杂度超阈值 | tools.mbt 按工具拆分函数、schema/protocol 拆分；门禁 ≤15 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务/清单
2. runtime 两段式提交/执行 API 与测试
3. `mcp` 协议/schema/工具/stdio/cli 实现与单测
4. `scripts/e2e.sh`、`docs/mcp.md`、文档/质量报告与 `v0.1.8` 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
