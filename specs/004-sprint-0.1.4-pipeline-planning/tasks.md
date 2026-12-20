# 任务清单：流水线校验与执行计划（v0.1.4）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.4`
- 状态：`Verified`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-001, US-005 | AC-001, AC-012 | T001 | S4-T1 |
| FR-002, FR-008 | US-004 | AC-011 | T002, T005 | S4-T1, S4-T4 |
| FR-003, FR-004 | US-002, US-007 | AC-003, AC-004, AC-018 | T003, T004 | S4-T2 |
| FR-005 | US-002 | AC-005, AC-006 | T004 | S4-T3 |
| FR-006 | US-003, US-005 | AC-007, AC-008, AC-012 | T003, T005 | S4-T4, S4-T5 |
| FR-007 | US-003, US-005 | AC-009, AC-010, AC-013 | T004, T005 | S4-T4, S4-T5 |
| FR-009 | US-001–007 | AC-001–AC-014, AC-018 | T006 | S4-T2–T5 |
| FR-010 | US-006 | AC-015, AC-016 | T007, T008 | S4-T6 |
| FR-011 | US-006 | AC-017 | T010 | S4-T8 |
| FR-012 | US-001–007 | AC-001–AC-018 | T009 | S4-T7 |

## Phase 1：共享模型

- [x] **T001** 在 `shared/planning.mbt` 定义 `ValidationSeverity`、`ValidationIssue`、`ValidationReport`、`PlannedStep`、`DataBinding`、`ExecutionPlan` 及构造器/派生实现
  - 文件：`shared/planning.mbt`、`shared/planning_test.mbt`
  - 验收：JSON 往返、缺字段失败
  - 映射：FR-001 / AC-001

- [x] **T002** `StepSpec` 增加可选 `required_capabilities : Capabilities?`
  - 文件：`shared/pipeline.mbt`、`shared/pipeline_test.mbt`
  - 验收：构造器默认 None；省略/提供该字段 JSON 往返；黄金样例回归
  - 映射：FR-002 / AC-011

## Phase 2：核心校验与计划

- [x] **T003** 实现 `ValidationOptions`、`ValidationReport`/问题构造 helper、DAG 构建与稳定拓扑排序
  - 文件：`core/validation.mbt`
  - 验收：Kahn 拓扑序稳定、环/重复 id/悬空边/自环/孤立节点检测
  - 映射：FR-003, FR-006 / AC-007, AC-008, AC-012

- [x] **T004** 实现算子解析、参数校验与默认值填充、能力检查、数据引用/绑定校验
  - 文件：`core/validation.mbt`
  - 验收：对应 `OPERATOR_*`/`PARAM_*`/`DATA_*`/`CAPABILITY_*` 问题与默认值填充
  - 映射：FR-004, FR-005, FR-007, FR-008 / AC-003–AC-006, AC-009–AC-011

- [x] **T005** 实现 `validate_pipeline*` 与 `build_execution_plan*` 公开 API
  - 文件：`core/validation.mbt`
  - 验收：非法返回 `Err(report)`、合法生成计划、重复调用结果一致且不改 store
  - 映射：FR-009 / AC-012–AC-014, AC-018

- [x] **T006** 编写 `core/validation_wbtest.mbt`
  - 文件：`core/validation_wbtest.mbt`
  - 验收：合法线性/菱形 DAG、环、重复 id、悬空边、自环、孤立选项、未知/版本/draft/deprecated 算子、参数全类别、默认值、数据上游/重复输出/媒体类型、能力、稳定性
  - 映射：FR-012 / AC-001–AC-018

## Phase 3：后端 API

- [x] **T007** 扩展路由支持 `POST /api/v1/pipelines/validate|plan`，并拆分路由函数控制复杂度
  - 文件：`backend/router.mbt`、`backend/router_wbtest.mbt`
  - 验收：新路由解析正确，旧路由与 404 契约回归通过
  - 映射：FR-010 / AC-015

- [x] **T008** 接入流水线 JSON 解码、校验/计划处理与错误响应，重构 `handle_request` 分发
  - 文件：`backend/app.mbt`、`backend/pipeline_api_wbtest.mbt`
  - 验收：合法/非法 JSON、有效/无效流水线端到端测试通过
  - 映射：FR-010 / AC-015, AC-016

- [x] **T009** 扩展端到端测试到流水线 API 并加入黄金输出快照
  - 文件：`backend/pipeline_api_wbtest.mbt`、`backend/operator_api_wbtest.mbt`
  - 验收：校验报告与执行计划 JSON 形状稳定，黄金快照匹配
  - 映射：FR-012 / AC-001–AC-016

## Phase 4：文档、质量与发布

- [x] **T010** 编写 `docs/pipeline-dsl.md` 并更新协议/架构/README/路线图/示例
  - 文件：`docs/pipeline-dsl.md`、`docs/protocol.md`、`examples/pipelines/*.json` 等
  - 验收：与实现、错误码、示例一致
  - 映射：FR-011 / AC-017

- [x] **T011** 执行质量门禁、生成 `docs/quality/sprint-0.1.4.md` 与验证记录
  - 文件：全仓库、`docs/quality/sprint-0.1.4.md`、`verification.md`
  - 验收：check/test/复杂度/覆盖率/变异通过并记录
  - 映射：NFR-001–NFR-007

- [x] **T012** 发布 `v0.1.4`：更新 `CHANGELOG.md`、`moon.mod`、`shared/version.mbt`，创建 tag
  - 文件：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`
  - 验收：版本一致，tag 指向发布提交
  - 映射：发布清单
