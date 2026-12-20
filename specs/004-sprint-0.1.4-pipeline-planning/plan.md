# 技术方案：流水线校验与执行计划（v0.1.4）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.4`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.4.md](../../sprints/sprint-0.1.4.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`shared`（全 target）、`core`（全 target，纯逻辑）、`backend`（native）
- 复用：`shared.validate_params`、`core.OperatorStore`/`compare_versions`/`latest_active_descriptor`
- 质量门禁：复杂度阈值 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 有规格与任务追溯（FR/AC ↔ 实现/测试）
- [x] 校验/计划逻辑位于 `core`，仅依赖 `OperatorStore` trait，不做 IO
- [x] 共享报告/计划模型位于 `shared`，JSON 契约可复用
- [x] 错误结构化、一次报告多个问题，字段可定位
- [x] 拓扑排序规则明确（声明索引为次级键），结果稳定
- [x] 不修改存储、无副作用
- [x] 测试覆盖合法/非法/边界/黄金快照
- [x] 文档 `docs/pipeline-dsl.md` 与质量报告任务齐备
- [x] 版本与发布动作符合 `0.1.x` 规则

## 3. 技术决策

### D-001 校验采用“报告 + 一次收集全部问题”

- 选择：内部 `analyze_pipeline` 在单次遍历中累积 `errors`/`warnings`，包括算子解析、参数、DAG、数据引用与能力检查；`validate_pipeline` 返回 `ValidationReport`，`build_execution_plan` 在无错误时构造计划，否则返回 `Err(report)`。
- 理由：一次报告多个问题符合验收；校验与计划共享分析结果避免重复逻辑。
- 影响：有结构错误时仍尽量继续检查其他步骤（如环存在时仍校验算子/参数）。

### D-002 稳定拓扑排序

- 选择：Kahn 算法；每一步从入度为 0 的节点中选择“声明索引最小”的节点；邻接表按边声明顺序遍历。
- 理由：结果确定可复现，黄金测试稳定。
- 影响：同层节点顺序由步骤声明顺序决定；文档固化该规则。

### D-003 数据引用采用声明式名称契约

- 选择：收集所有步骤输出名 → 产出步骤列表；步骤输入名无产出者视为外部输入（`source_step=None`）；有产出者时必须在消费者祖先集合中，否则 `DATA_INPUT_NOT_UPSTREAM`；重复输出名报错；媒体类型两端都声明且不同时产生警告。
- 理由：无需新增流水线级输入声明即可支持首步骤外部输入，同时捕获错误连线/下游引用。
- 影响：数据绑定记录在 `ExecutionPlan.data_bindings`。

### D-004 能力要求作为 StepSpec 可选字段

- 选择：`StepSpec.required_capabilities : Capabilities?` 默认 `None`；校验时与解析到的算子 `capabilities` 对比，不满足报 `CAPABILITY_*` 错误。
- 理由：显式表达步骤 CPU/GPU 要求，且可选字段对旧 JSON 向后兼容。
- 影响：需更新 `StepSpec::new`、协议文档与黄金样例兼容性测试。

### D-005 参数校验复用 Sprint 2 校验器并映射错误码

- 选择：调用 `@shared.validate_params`，将 `ParamErrorKind` 映射为 `PARAM_*` 问题；默认值填充在形成 `step_params` 时完成（保留已提供参数）。
- 理由：避免重复实现类型/范围/枚举/路径规则；错误定位到 `params.<name>`。
- 影响：默认值填充仅对解析到算子的步骤进行；未解析算子的步骤保留原始参数。

### D-006 后端 API 与路由重构

- 选择：新增 `POST /api/v1/pipelines/validate|plan`；路由拆出 `resolve_pipeline_route` 保持每个函数复杂度 ≤ 15；`handle_request` 将 API 路由交给 `handle_api_route` 分发。
- 理由：避免 `handle_request`/`resolve_operator_route` 分支过多超复杂度阈值。
- 影响：既有 `/api/v1/operators*`、`/api/v1/health`、静态路由与 404 契约不变。

## 4. 项目结构（新增/修改）

```text
shared/planning.mbt             # ValidationSeverity/ValidationIssue/ValidationReport/PlannedStep/DataBinding/ExecutionPlan
shared/pipeline.mbt             # StepSpec.required_capabilities
core/validation.mbt             # 校验与计划核心实现
core/validation_wbtest.mbt
backend/router.mbt              # /api/v1/pipelines/validate|plan 路由
backend/app.mbt                 # API 处理与路由分发重构
backend/operator_api_wbtest.mbt # 扩展 API 端到端（或新增 pipeline_api_wbtest.mbt）
docs/pipeline-dsl.md
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| shared | 新模型 JSON 往返、`StepSpec` 可选字段兼容 | 黑盒/白盒单元测试 |
| core | 合法线性/菱形 DAG、环、重复 id、悬空边、自环、孤立步骤选项、未知/版本缺失/draft/deprecated 算子、参数全类别、默认值填充、数据上游/重复输出/媒体类型、能力检查、稳定性 | 白盒异步/同步测试 |
| backend | 路由解析、校验/计划 API 端到端（合法/非法 JSON/无效流水线） | 进程内 HTTP 测试 |
| 全局 | check/test/complexity/coverage/mutation | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| 校验函数复杂度超限 | 拆分解析/DAG/参数/数据/能力检查为独立 helper；重构后端路由分发 |
| 拓扑排序不稳定导致测试抖动 | 显式声明索引次级排序并加稳定性测试 |
| 新增可选字段破坏旧 JSON | 可选字段缺失解码为 `None`，补充兼容测试与黄金样例回归 |
| 循环依赖导致漏报其他错误 | 各检查独立执行并累积问题，环检测不提前终止其他校验 |
| 数据契约过于严格误伤外部输入 | 无产出输入视为外部输入，仅对已存在产出但非上游的情况报错 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务文档
2. `shared` 新模型与 `StepSpec` 可选能力字段 + 测试
3. `core` 校验器与执行计划 + 单元测试
4. 后端 API、路由分发重构与端到端测试
5. 文档、质量门禁、质量报告与 v0.1.4 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
