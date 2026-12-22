# Sprint 质量报告：v0.1.8 MCP 服务端

- 版本：`0.1.8`
- Sprint：`8`
- 关联规格：[spec.md](../../specs/008-sprint-0.1.8-mcp-server/spec.md)
- 接入文档：[docs/mcp.md](../mcp.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/008-sprint-0.1.8-mcp-server/verification.md)

## 1. 执行摘要

Sprint 8 交付 JSON-RPC 2.0 over stdio 的 `mcp` 服务端：`initialize`（协议版本协商）、`notifications/initialized`、`ping`、`tools/list`、`tools/call`；7 个工具（`list_operators`、`get_operator` + ParamSpec JSON Schema、`validate_pipeline`、`run_pipeline`、`get_run`、`get_run_logs`、`cancel_run`）；`run_pipeline` 预创建 Pending 记录并后台异步执行、立即返回 run_id；runtime 新增提交/执行两段式 API；补充协议/工具/集成测试、e2e MCP 流程与接入文档。全 target 检查零警告；native 169/169、wasm 71/71、wasm-gc 71/71；全仓覆盖率 81.6%（产品包 83.7%、`mcp` 逻辑 80.1%）；复杂度 38 文件/599 函数 max=14 0 违规；默认变异 20/20（100%）。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 169/169；wasm 71/71；wasm-gc 71/71（均 100%） | 162/162, 71/71, 71/71 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 156/156（100%）；`mcp` 474/620（76.5%，入口 main 0/28，逻辑 474/592=80.1%）；产品包 3571/4269（83.7%）；全仓 3804/4663（81.6%） | 产品 2932/3489（84.0%）；全仓 3321/4039（82.2%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 4 类问题（rpc_method 保留字、Json Bool 模式、复杂度拆分、stdio 冒烟检测大小写） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 暖测试 ~4 s；coverage ~10 s；complexity 秒级；变异抽样分钟级 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告（含 mcp native 与既有 js/wasm） |
| `moon test --deny-warn --target native` | 通过 | 169/169 | 既有 162 + `runtime` pending 提交 1 + `mcp` 6 |
| `moon test --deny-warn --target wasm` | 通过 | 71/71 | `shared`/`core`/`console` 纯逻辑 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 71/71 | 同上 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过 | — | Rabbita bundle 构建成功 |
| `moon build mcp --target native` | 通过 | — | 生成 `mcp.exe` |
| 真实 stdio 冒烟 | 通过 | — | `moon run mcp` 管道：initialize/list/ping/错误/运行+轮询+日志，stdout 全 JSON 行 |

新增测试覆盖：

- `runtime/execution_wbtest.mbt`：`submit_pipeline_run` 持久化 Pending、重复提交 CONFLICT、`execute_submitted_pipeline_run` 执行成功并写输出。
- `mcp/mcp_wbtest.mbt`（6 组）：
  - 协议解析/通知/parse error/invalid request/非法 id/版本协商与支持列表。
  - 7 工具定义名称/描述/输入 Schema `additionalProperties:false`；ParamSpec 全类型（String/Int/Float/Bool/Enum/Path/Json）schema 派生、default/min/max/description、object required。
  - CLI 参数：`--data-dir`/`--data-dir=`/`--help`/`--version`、缺失值/未知参数失败。
  - 服务握手/版本协商/通知无响应/ping/tools list/未知方法/非法 JSON/未知工具/缺名称错误码。
  - `list_operators` 过滤分页、`get_operator` operator+params_schema、缺失 NOT_FOUND、错误类型/未知字段/arguments 非对象/分页非法校验。
  - `validate_pipeline` 有效/无效/不存在 pipeline_id；`run_pipeline` 异步返回 pending、重复 CONFLICT、无效流水线/超时校验、轮询至 Succeeded、run/step 日志、offset 校验、缺失运行；已保存 pipeline_id 运行；慢运行 Running→cancel→Cancelled 与取消日志；cancel 缺失 NOT_FOUND。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`（native 测试后）：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 156/156（100%） | 模型、错误码、协议与版本常量全部覆盖 |
| `mcp/protocol.mbt` | 118/121（97.5%） | 协议解析/错误/版本协商/工具定义 |
| `mcp/schema.mbt` | 65/70（92.9%） | ParamSpec→JSON Schema |
| `mcp/cli.mbt` | 22/24（91.7%） | 启动参数解析 |
| `mcp/tools.mbt` | 225/308（73.1%） | 7 工具主路径与错误路径，部分防御分支 |
| `mcp/server.mbt` | 44/69（63.8%） | 分发/stdio 循环，EOF 与 I/O 错误分支 |
| `mcp/main.mbt` | 0/28 | 进程入口（沿用入口排除约定） |
| `console/model.mbt` | 367/388（94.6%） | 既有控制台状态机 |
| `core/registry.mbt` | 242/264（91.7%） | 既有注册表 |
| `core/validation.mbt` | 290/303（95.7%） | 既有校验 |
| `core/run_state.mbt` | 60/74（81.1%） | 既有状态机 |
| `runtime/executor.mbt` | 310/425（72.9%） | 新增 submit/execute 两段式，其余执行/IO 分支 |
| `runtime/operator_store.mbt` | 127/164（77.4%） | 磁盘 IO 错误分支 |
| `runtime/run_store.mbt` | 206/274（75.2%） | 流水线/日志/运行 IO 错误分支 |
| `runtime/process_worker.mbt` | 107/111（96.4%） | 进程策略 |
| `backend/app.mbt` | 529/578（91.5%） | 既有 API |
| `backend/router.mbt` | 153/160（95.6%） | 既有路由 |
| `cmd/main/cli.mbt` | 532/694（76.7%） | 既有 CLI |
| 产品包合计（不含 `tools/quality`） | 3571/4269（83.7%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 3804/4663（81.6%） | 含 `tools/quality` |

说明：`frontend/*.mbt` 为 js-only，native 覆盖率不统计；`mcp/main.mbt`/`backend/main.mbt` 进程入口不计入逻辑达标判断。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 默认扫描路径加入 `mcp`；`mcp/tools.mbt` 将运行选项解析抽为 `parse_run_options_arguments`，各工具与 schema/protocol 文件分离。
- 结果：38 个文件、599 个函数；最大值 `14`（`runtime/executor.mbt:194 run_process_attempt`），阈值 15，违规 `0`。

## 6. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 结果：`Mutation summary: total_found=1893 selected=20 killed=20 survived=0 errors=0 score=100%`
- 候选前 20 个位于 `shared/run.mbt` 与 `shared/error.mbt` 错误码映射，全部被测试击杀。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| `mcp` 协议字段 `method` 触发 reserved_keyword | `moon check --deny-warn` | MoonBit 保留字 | 模型字段改名 `rpc_method`（JSON 键不变） | `moon check`、MCP 协议测试 | 关闭 |
| Json `Bool` 构造器不存在导致测试类型错误 | 测试编译 | `Json` 只有 `True/False` 变体 | 改用 `True/False` 模式判断 `isError` | MCP 工具结果测试 | 关闭 |
| `tool_run_pipeline` 复杂度 17 超阈值 | complexity 门禁 | 三条选项解析分支集中 | 抽出 `parse_run_options_arguments` | complexity 0 违规 | 关闭 |
| 本地 stdio 冒烟轮询未识别 `Succeeded` | stdio 冒烟 | 测试脚本假设小写状态，实际 RunRecord 为 `Succeeded` | 修正冒烟与 e2e 状态匹配大小写 | `scripts/e2e.sh`、MCP 轮询测试 | 关闭 |
| 后台运行记录可见性竞态风险 | 设计审查 | 直接后台执行可能 run_pipeline 返回时记录未落盘 | runtime 新增 submit（持久化 Pending）+ execute 两段式 API | `runtime/execution_wbtest.mbt`、`mcp/mcp_wbtest.mbt` | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- MCP 测试使用独立临时目录；慢运行使用 `ping.exe`（Windows）或 `/bin/sleep`（Unix）并轮询至终态；清理为 best-effort 避免 Windows 只读文件影响。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、`moon build frontend --target js`、`moon build mcp --target native`、复杂度 0 违规、默认变异 20/20（100%）。
- 未执行/说明：JS target 测试在沙箱无 Node 未执行（CI 配置 Node 20）；标准 MCP 客户端交互以本地 `moon run mcp` 管道冒烟与 in-process 测试替代；`sh scripts/e2e.sh` 含真实 stdio FIFO 流程，建议在本地/Git Bash 复验。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| 本地运行 `sh scripts/e2e.sh` 验证 MCP FIFO 流程与 HTTP 同数据目录一致性 | 端到端验证 | 开发 | 0.1.9 前 |
| 用标准 MCP 客户端（如支持 stdio 的 agent 客户端）配置 `docs/mcp.md` 示例复验握手与全流程 | 客户端集成 | 开发 | 0.1.9 前 |
| 在具备 Node 的环境运行 JS target 测试与前端覆盖率 | A1 可观测性 | 开发 | 持续 |
| Sprint 9 按路线图完成安全审计、性能基线、e2e（含 MCP 全流程）、文档收口与 `v0.1.9` | L3/L4 质量闭环 | 开发 | 0.1.9 |
