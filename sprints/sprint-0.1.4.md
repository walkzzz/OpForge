# Sprint 4 — v0.1.4 流水线校验与执行计划

- 周期：第 7–8 周（2 周）
- 前置版本：`v0.1.3`
- 里程碑：M2 领域核心可用
- 状态：`Done`（`v0.1.4` 已发布，规格包 [specs/004-sprint-0.1.4-pipeline-planning/](../specs/004-sprint-0.1.4-pipeline-planning/spec.md)，DSL 文档 [docs/pipeline-dsl.md](../docs/pipeline-dsl.md)，质量报告 [docs/quality/sprint-0.1.4.md](../docs/quality/sprint-0.1.4.md)）
- 关联文档：[roadmap.md](../roadmap.md)

## 目标

实现流水线的静态校验与执行计划生成，为运行引擎提供可靠输入；错误报告要结构化、可定位。

## 范围

### In scope

- 流水线 DAG 校验：引用完整性、环检测、孤立节点
- 步骤算子解析（按 id + 版本或最新 active）
- 参数校验与默认值填充
- 数据引用输入/输出契约校验
- 能力声明检查（如步骤要求 gpu 但版本不支持时给出警告/错误）
- 拓扑排序生成执行计划
- 校验 API 与测试

### Out of scope

- 实际执行、并发调度
- 流水线可视化编辑
- 跨步骤数据推断（仅做声明式类型检查）

## 任务清单

- [x] **S4-T1** 定义校验结果结构：`ValidationReport { valid, errors, warnings }`，每条 `ValidationIssue { code, step_id?, field?, message, severity }`。
- [x] **S4-T2** 步骤与算子解析：按 `operator_ref` 查找 `OperatorDescriptor`（指定版本或最新 active）；未找到/版本不存在/已废弃产出对应错误或警告。
- [x] **S4-T3** 参数校验：**S2-T2** 的参数校验器应用到步骤参数；填充默认值；未知参数报错；类型与范围检查。
- [x] **S4-T4** DAG 校验：步骤 id 唯一；`edges` 端点存在；无环（Kahn 算法）；无孤立步骤（允许配置）；输入引用只能来自上游输出。
- [x] **S4-T5** 执行计划：`ExecutionPlan { pipeline_id, ordered_steps, step_params(已填默认), data_bindings }`；拓扑序稳定（按声明顺序作为次级排序），输出可直接被运行时消费。
- [x] **S4-T6** 后端 API：`POST /api/v1/pipelines/validate`，接受 `PipelineDefinition`，返回 `ValidationReport`；可附加 `?plan=true` 返回计划或单独端点 `POST /api/v1/pipelines/plan`。
- [x] **S4-T7** 测试：覆盖合法线性流水线、菱形 DAG、环、重复步骤 id、悬空边、未知算子、参数缺失/越界、默认值填充、废弃算子警告；黄金输出快照。
- [x] **S4-T8** 文档：`docs/pipeline-dsl.md` 描述流水线格式、校验规则与错误码。

## 交付物

- `core` 校验器与计划生成器
- 校验/计划 API
- 测试与 DSL 文档

## 验收标准

- [x] 合法流水线返回 `valid=true` 且执行计划拓扑序正确、稳定
- [x] 非法流水线返回完整错误列表（一次报告多个问题），字段可定位到步骤与参数
- [x] 循环依赖、悬空边、重复 id、未知算子、参数非法等用例全部覆盖
- [x] 默认参数正确填充到执行计划
- [x] 校验对输入无副作用、重复调用结果一致
- [x] `make verify` 通过，快照测试稳定

## 发布动作

- [x] `CHANGELOG.md` 更新 `0.1.4`
- [x] `moon.mod` 版本更新为 `0.1.4`
- [x] 打 tag：`v0.1.4`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| 校验规则蔓延导致复杂度失控 | 0.1.x 仅做静态声明式校验；复杂数据推断放入 0.2.x |
| 拓扑排序结果不稳定导致测试抖动 | 明确次级排序规则（按步骤声明索引），黄金用例固化 |
| 错误信息不友好 | 每个 issue 带 code + step_id + field；文档给出修复示例 |
