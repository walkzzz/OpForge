# Sprint 质量报告：v0.1.4 流水线校验与执行计划

- 版本：`0.1.4`
- Sprint：`4`
- 关联规格：[spec.md](../../specs/004-sprint-0.1.4-pipeline-planning/spec.md)
- DSL 文档：[docs/pipeline-dsl.md](../pipeline-dsl.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/004-sprint-0.1.4-pipeline-planning/verification.md)

## 1. 执行摘要

Sprint 4 完成流水线静态校验与执行计划：`shared` 定义校验报告/执行计划模型与 `StepSpec.required_capabilities`，`core` 实现算子解析、参数校验与默认值填充、DAG/环/孤立节点、数据引用契约、能力检查和稳定拓扑排序，`backend` 暴露 `/api/v1/pipelines/validate|plan` 并加入执行计划黄金 JSON 快照测试。全 target 检查零警告；native 99/99、wasm 48/48、wasm-gc 48/48 全通过；产品包行覆盖率 90.0%（`core/validation` 95.7%、`backend/app` 92.9%、`backend/router` 96.3%）；圈复杂度 max=14、0 违规；默认变异门禁 20/20（100%），定向 `core/validation.mbt` 首轮 10/20 后通过补充字段/消息断言复测 20/20（100%）。无遗留 P0/P1 缺陷，Flaky 为 0。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 99/99；wasm 48/48；wasm-gc 48/48（均 100%） | 80/80, 34/34, 34/34 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 100%；产品包（不含 tools）1155/1284（90.0%）；全仓 1388/1678（82.7%） | 产品 810/918（88.2%） | 核心逻辑 ≥ 80% | 达标并提升 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 4 类问题（编译/类型、测试夹具、变异存活 10 个、文档字段） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 测试数秒；coverage ~10 s；变异 20 样本数分钟 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告 |
| `moon test --deny-warn --target native` | 通过 | 99/99 | 校验/计划、API、既有回归 |
| `moon test --deny-warn --target wasm` | 通过 | 48/48 | `shared`/`core` 纯逻辑 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 48/48 | `shared`/`core` 纯逻辑 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过（回归） | — | 前端无改动 |

新增测试覆盖：

- `shared/planning_test.mbt`、`shared/pipeline_test.mbt`：校验报告/执行计划 JSON 往返与失败路径、`StepSpec.required_capabilities` 缺省/提供兼容。
- `core/validation_wbtest.mbt`：合法线性流水线与默认值填充、菱形 DAG 稳定拓扑序、空流水线、空步骤 id、重复 id、悬空边（from/to）、自环、重复边、环、孤立节点（默认/允许/单步骤）、未知算子、版本不存在、无 active、draft、deprecated 警告、参数六类错误、默认值填充、外部/上游数据绑定、数据上游违规、重复输出、空数据名、媒体类型警告、能力 CPU/GPU 检查、确定性/无副作用。
- `backend/pipeline_api_wbtest.mbt`：`/validate` 与 `/plan` 端到端（合法、非法 JSON、无效流水线 400/200、种子算子示例流水线）与执行计划黄金 JSON 快照。
- `backend/router_wbtest.mbt`、`backend/app_wbtest.mbt`：流水线路由方法解析、`PipelineDefinition` 解码失败路径。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 100% | 既有模型与新增 planning 模型全部覆盖 |
| `core/registry.mbt` | 242/264（91.7%） | 未覆盖为部分防御性错误分支 |
| `core/validation.mbt` | 290/303（95.7%） | 未覆盖为部分换行/聚合边界分支 |
| `runtime/operator_store.mbt` | 126/164（76.8%） | IO 失败/备份失败等不可稳定注入分支 |
| `backend/app.mbt` | 237/255（92.9%） | 入口与部分错误分支 |
| `backend/router.mbt` | 105/109（96.3%） | 少量分支 |
| `backend/main.mbt` | 0/25 | 进程入口/监听适配（既有排除约定） |
| 产品包合计（不含 `tools/quality`） | 1155/1284（90.0%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 1388/1678（82.7%） | 被工具 CLI/入口行拉低 |

关键缺口与说明：

- `core/validation.mbt` 剩余未覆盖行集中在少数聚合辅助分支；核心校验规则、错误码与字段定位均有测试覆盖。
- `runtime` 的磁盘 IO 失败路径与 `backend/main` 入口适配维持既有测试策略，通过 `Result` 返回和代码审查保证。
- 已通过补充字段/消息断言消除定向变异的 10 个存活项。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 扫描：21 个文件，241 个函数；最大值 `14`（`backend/router.mbt:75 resolve_operator_route` 等），阈值 15，违规 `0`。
- 新增代码较高函数：`build_graph`、`validate_step_inputs`、`resolve_step_operator` 等均低于阈值；后端通过拆分 `handle_api_route`/`handle_pipeline_route`/`resolve_pipeline_route` 控制复杂度。

## 6. 变异测试

### 6.1 默认门禁抽样

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 候选总数：519；抽样前 20 个（位于 `shared`）。
- 结果：击杀 20 / 存活 0 / 错误 0，得分 **100%**。

### 6.2 新增校验器定向抽样

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80 core/validation.mbt`
- 首轮结果：候选 109，抽样 20，击杀 10 / 存活 10 / 错误 0，得分 **50%**。
- 存活变异集中在校验 issue 的 field/message 字符串与缺 from 端点分支（此前测试只断言 code 或未覆盖 from 缺失场景）。
- 反馈动作：
  - 增加 `find_issue_by_field` 断言辅助；
  - 测试补充 `STEP_ID_EMPTY` message、`STEP_ID_DUPLICATE` field/message、悬空边 from/to 各自的 code/field/message、自环 field/message 断言；
  - 补充缺 from 端点的边用例。
- 复测结果（同一 20 样本）：击杀 20 / 存活 0 / 错误 0，得分 **100%**。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| `ValidationContext`/`PipelineGraph` missing_priv 警告 | `moon check --deny-warn` | 内部类型未标记 `priv` | 改为 `priv struct` | 全 target check | 关闭 |
| `Array::find` 方法不存在 | `moon check` | 使用了不存在的数组 API | 新增 `first_unprocessed` 循环 helper | `core/validation_wbtest.mbt` | 关闭 |
| `ValidationOptions` 结构更新无效果警告 | `moon check --deny-warn` | 仅一个字段仍用 spread | 改为完整字面量 | 全 target check | 关闭 |
| 示例流水线对种子算子校验失败 | `backend/pipeline_api_wbtest.mbt` | `text.length` 种子算子要求必填 `text` 参数，示例未提供 | 示例流水线补 `text` 参数 | 示例 API 端到端测试 | 关闭 |
| 无效流水线测试夹具未构成环 | 测试运行 | 覆盖 edges 时遗漏原有 clean→count 边 | 夹具同时保留双向边构成环 | 无效流水线 API 测试 | 关闭 |
| 10 个校验器变异存活 | 定向变异测试 | 只断言 code，未断言 field/message；缺 from 端点场景 | 补充字段/消息断言与用例 | `core/validation_wbtest.mbt` 复测 100% | 关闭 |
| 契约文档示例 `source_step: null` 与派生省略语义不一致 | 文档自查 | 可选 None 字段 JSON 应省略 | 契约与 DSL 文档改为省略该字段 | `docs/pipeline-dsl.md`、契约文档 | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- 校验/计划测试使用内存 store（或临时目录 FileOperatorStore），无网络/固定时间依赖；拓扑序显式按声明索引稳定；API 测试使用 `127.0.0.1:0` 随机端口与临时目录。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 0 违规、默认变异抽样 100%（≥80%）、定向校验器变异复测 100%、前端构建。
- 观测/未执行项：JS target 测试在当前沙箱因无 Node 未执行（CI 配置 Node 20）；覆盖率未设置自动阻断阈值（核心逻辑已 ≥ 80%）。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| Sprint 5 执行引擎消费 `ExecutionPlan`（`ordered_steps`/`step_params`/`data_bindings`）并实现运行状态机、超时/取消/重试与日志 | L3 分层经济 / 契约先行 | 开发 | 0.1.5 |
| 为 `runtime` 存储 IO 失败路径与执行引擎边界设计可注入故障，提升可测性 | A1 可观测性 / 边界覆盖 | 开发 | 0.1.5 |
| 周度工作流扩大变异样本覆盖 `core/validation.mbt` 全量候选与 `backend` | L7 闭环增值 | 开发 | 持续 |
| 在具备 Node 的环境/CI 完整运行 JS target 测试并归档覆盖率 | A1 可观测性 | 开发 | 持续 |
