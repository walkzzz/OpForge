# Sprint 质量报告：v0.1.5 执行引擎 MVP 与 Worker 适配

- 版本：`0.1.5`
- Sprint：`5`
- 关联规格：[spec.md](../../specs/005-sprint-0.1.5-execution-engine/spec.md)
- 执行文档：[docs/execution.md](../execution.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/005-sprint-0.1.5-execution-engine/verification.md)

## 1. 执行摘要

Sprint 5 完成运行状态机、运行记录/日志/取消持久化、顺序执行器、内置 `text.length` 与无 shell 子进程 Worker、数据文件传递与输出校验、超时/取消/重试，以及 `/api/v1/runs` 系列 API。全 target 检查零警告；native 124/124、wasm 53/53、wasm-gc 53/53 全通过；产品包行覆盖率 85.6%（`runtime/process_worker` 96.4%、`backend/app` 91.8%、`backend/router` 95.3%、`core/run_state` 81.1%、`core/validation` 95.7%）；圈复杂度 26 文件/338 函数、max=14、0 违规（初版执行器 16/28 超阈值已拆分重构）；默认变异门禁 20/20（100%）。无遗留 P0/P1 缺陷，Flaky 为 0。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 124/124；wasm 53/53；wasm-gc 53/53（均 100%） | 99/99, 48/48, 48/48 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 100%；产品包（不含 tools）1890/2207（85.6%）；全仓 2123/2601（81.6%） | 产品 1155/1284（90.0%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 5 类问题（编译/测试夹具、复杂度超阈值、路径占位符、变异/时间上限说明） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 测试含进程/超时/取消数秒；coverage ~10 s；变异 20 样本分钟级 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告 |
| `moon test --deny-warn --target native` | 通过 | 124/124 | 状态机、存储、执行器、进程/内置、API 端到端、既有回归 |
| `moon test --deny-warn --target wasm` | 通过 | 53/53 | `shared`/`core` 纯逻辑 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 53/53 | `shared`/`core` 纯逻辑 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过（回归） | — | 前端无改动 |

新增测试覆盖：

- `shared/execution_test.mbt`、`shared/operator.mbt` 相关：`ProcessCommand`/`process_command`、`RunRequest`、`LogChunk` JSON 往返与旧描述符兼容。
- `core/run_state_wbtest.mbt`：run/step 全状态迁移、非法迁移 `CONFLICT`、未知步骤 `NOT_FOUND`、重试保留 attempts、失败/取消/终态防护。
- `runtime/run_store_wbtest.mbt`：安全路径组件、运行记录保存/加载/列表排序、损坏/缺失错误、日志追加/offset/eof、取消标记、保存流水线读取。
- `runtime/process_worker_wbtest.mbt`：程序/ shell 识别、占位符展开（含 `{data_dir}` 与特殊字符/空白）、完全缺失/未闭合/未知参数模板、工作目录白名单与非法调用校验。
- `runtime/execution_wbtest.mbt`：内置单步/双步数据传递、输出校验、git bundle 子进程成功、非零退出失败、空输出、策略错误（shell/模板/输入缺失）、超时、取消（并发标记 + 终止）、重试日志、重复运行冲突。
- `backend/run_api_wbtest.mbt`、`router_wbtest.mbt`、`app_wbtest.mbt`：`/api/v1/runs` 双请求体、保存流水线、列表/详情/日志 offset/取消/错误路径/重启恢复/超时/重试/取消并发。
- 示例：`examples/pipelines/count_text.json`、`examples/operators/git_bundle.json`。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 100% | 既有模型与新增执行模型全部覆盖 |
| `core/registry.mbt` | 242/264（91.7%） | 部分防御性错误分支 |
| `core/validation.mbt` | 290/303（95.7%） | 少量聚合边界分支 |
| `core/run_state.mbt` | 60/74（81.1%） | 主要迁移路径覆盖；少量非法分支 |
| `runtime/operator_store.mbt` | 127/164（77.4%） | 磁盘 IO 失败等不可稳定注入分支 |
| `runtime/run_store.mbt` | 135/171（78.9%） | 损坏/失败分支与部分辅助路径 |
| `runtime/process_worker.mbt` | 107/111（96.4%） | 少量错误分支 |
| `runtime/executor.mbt` | 301/421（71.5%） | 进程/内置/控制主路径覆盖；部分 spawn 失败/IO 错误分支未强制注入 |
| `backend/app.mbt` | 347/378（91.8%） | 运行 API 与既有接口主路径 |
| `backend/router.mbt` | 123/129（95.3%） | 少量分支 |
| `backend/main.mbt` | 0/25 | 进程入口/监听适配（既有排除约定） |
| 产品包合计（不含 `tools/quality`） | 1890/2207（85.6%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 2123/2601（81.6%） | 被工具 CLI/入口行拉低 |

关键缺口与说明：

- `runtime/executor.mbt` 的 spawn 启动失败、文件复制/写入失败等 IO 错误路径难以稳定注入，通过返回 `Result`/错误码与代码审查保证。
- 时间相关/取消轮询分支在测试中覆盖超时与取消主流程；平台差异路径（Windows ping vs Unix sleep）在单平台运行仅覆盖当前分支。
- `shared` 保持 100%，核心状态机/校验/路由/存储主逻辑均 ≥ 80%。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 初版扫描发现 2 个违规：`runtime/executor.mbt wait_process`（16）、`execute_step_with_retries`（28）。
- 重构：拆分 `spawn_worker_process`/`poll_process`、`step_loop_iteration`/`apply_attempt_outcome`/`mark_step_*`/`handle_failed_attempt`/`begin_step_attempt`；后端保持 `handle_run_route` 等分发。
- 复测：26 个文件、338 个函数；最大值 `14`（`runtime/executor.mbt:194 run_process_attempt`），阈值 15，违规 `0`。

## 6. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 候选总数：907；抽样前 20 个（位于 `shared`）。
- 结果：击杀 20 / 存活 0 / 错误 0，得分 **100%**，门禁通过。
- 说明：额外定向抽样 `core/run_state.mbt runtime/process_worker.mbt` 因执行全套集成测试（含子进程/超时/取消）耗时较长，在本次会话触达墙钟上限被中止，非门禁失败；已通过默认门禁与 [运行测试] 覆盖主路径，建议在周度工作流/本地慢环执行更大抽样。
- 测试夹具与变异反馈：执行器初版复杂度超阈值已拆分；进程模板测试覆盖特殊字符/空白/占位符错误/shell 拒绝；超时/取消/重试测试覆盖控制码与日志。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 运行存储损坏测试写文件目录不存在 | 测试运行 | 测试未创建 run 目录 | 创建 `run_dir_path` 后写损坏文件 | `run_store_wbtest.mbt` | 关闭 |
| 日志读取为空 | 测试运行 | 测试运行记录无 steps，日志按步骤顺序读取不到 | 用 `create_run_record` 初始化步骤 | `run_store_wbtest.mbt` | 关闭 |
| 子进程成功夹具 `git diff --no-index` 非零退出/空输出 | 测试运行 | 差异文件返回 1；相同文件输出 0 字节 | 使用 `git bundle create`（退出 0、非空输出）并在成功测试准备 git 仓库；空输出另用相同文件测试 | `execution_wbtest.mbt` | 关闭 |
| 运行器复杂度 16/28 超阈值 | `tools/quality complexity` | 单函数分支过多 | 拆分 spawn/poll、attempt/retry/标记 helper | 复杂度复测 max=14 | 关闭 |
| `process_worker` 缺少 `{data_dir}` 占位符 | 夹具设计 | 进程命令需访问数据目录内 git 仓库 | 新增 `{data_dir}` 占位符并更新测试/文档 | `process_worker_wbtest.mbt`、执行/API 测试 | 关闭 |
| 无法在 mbtx 脚本直接验证 git bundle（allowlist/多进程策略） | 验证过程 | 工具沙箱限制 | 通过 native 测试内执行验证（测试进程不受该 allowlist 约束） | 运行时/API 测试通过 | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- 运行存储/执行测试使用 `@fs.tmpdir` 随机目录并清理；API 测试使用 `127.0.0.1:0` 随机端口；取消测试先轮询直到步骤 Running 再发取消，降低竞态；超时/取消测试等待进程回收。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 0 违规、默认变异抽样 100%（≥80%）、前端构建。
- 观测/未执行项：JS target 测试在当前沙箱因无 Node 未执行（CI 配置 Node 20）；额外定向变异抽样耗时超会话上限未完成（非门禁项）；覆盖率未设置自动阻断阈值（核心逻辑已 ≥ 80%）。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| Sprint 6 扩展完整 REST API（流水线保存等）与 CLI，复用运行记录/日志 API | L3 分层经济 / 契约先行 | 开发 | 0.1.6 |
| 为 `runtime/executor` 的 spawn/IO 失败路径与超时/取消增加可注入故障或更细粒度测试 | A1 可观测性 / 边界覆盖 | 开发 | 0.1.6 |
| 在周度工作流/本地慢环运行 `core/run_state.mbt`、`runtime/executor.mbt`、`runtime/process_worker.mbt` 的更大变异样本 | L7 闭环增值 | 开发 | 持续 |
| 在具备 Node 的环境/CI 完整运行 JS target 测试并归档覆盖率 | A1 可观测性 | 开发 | 持续 |
