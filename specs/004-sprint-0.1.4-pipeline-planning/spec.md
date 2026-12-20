# 规格：流水线校验与执行计划（v0.1.4）

- 规格 ID：`004`
- 对应版本：`0.1.4`（Sprint 4）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.4.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[003 算子注册表](../003-sprint-0.1.3-operator-registry/spec.md)
- DSL 文档：[docs/pipeline-dsl.md](../../docs/pipeline-dsl.md)（实现后补齐）

---

## 1. 背景与问题

Sprint 2 冻结了 `PipelineDefinition` 模型，Sprint 3 提供了算子注册表与版本解析，但流水线仍无法在运行前被可靠校验：步骤引用、DAG 结构、参数与默认值、数据流契约和能力声明都缺少统一检查，也没有确定性的执行计划供运行时消费。

## 2. 目标

在 `shared` 定义校验报告与执行计划模型；在 `core` 实现静态校验器（算子解析、参数校验与默认值填充、DAG/环/孤立节点、数据引用、能力声明）与稳定拓扑排序的执行计划生成器；通过后端 REST API 暴露校验与计划接口，并配套 DSL 文档、测试与质量报告。

## 3. 非目标（Out of scope）

- 实际执行、并发调度（Sprint 5）
- 流水线可视化编辑
- 跨步骤数据推断（仅做声明式类型/媒体类型检查）
- 动态参数或运行时重规划

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 流水线作者 | 提交流水线定义做校验 | 一次返回完整错误/警告列表，可定位到步骤/字段 |
| 执行引擎开发者 | 获取执行计划 | 稳定拓扑序、已填默认参数、数据绑定可直接消费 |
| API 使用者 | 调用校验/计划接口 | 统一 `ApiResponse` 与明确 HTTP 状态/错误码 |
| 维护者 | 修改校验规则或错误码 | 文档、测试与错误码表一致 |

## 5. 用户故事

### US-001 校验报告与错误定位（P0）

作为流水线作者，我希望校验一次报告全部问题，每条问题包含 code、步骤与字段定位。

**验收场景**

- **AC-001**：Given 含多个问题的流水线，When 校验，Then `errors` 包含全部问题且每条含 `code`、`message`、`severity` 与可用的 `step_id`/`field`。
- **AC-002**：Given 仅存在警告（如废弃算子），Then `valid=true` 且 `warnings` 非空。

### US-002 算子解析与参数校验（P0）

作为流水线作者，我希望步骤能按指定版本或最新 active 解析算子，并校验参数、填充默认值。

**验收场景**

- **AC-003**：Given `operator_ref.version=None`，When 存在 active 版本，Then 解析到最高 active；无 active 或未知算子返回对应错误。
- **AC-004**：Given 指定版本不存在/为 draft/为 deprecated，Then 分别返回版本不存在错误、非 active 错误、废弃警告。
- **AC-005**：Given 参数缺失必填、类型不符、枚举越界、范围越界、未知参数、空路径，Then 返回对应 `PARAM_*` 问题。
- **AC-006**：Given 参数缺失且算子声明默认值，Then 校验通过且执行计划中该参数被填充默认值。

### US-003 DAG 与数据契约校验（P0）

作为流水线作者，我希望校验步骤 id、边、环、孤立节点与数据引用上游关系。

**验收场景**

- **AC-007**：Given 重复步骤 id、悬空边、自环、环依赖、孤立步骤，Then 返回对应 `STEP_*`/`EDGE_*`/`DAG_CYCLE` 错误；单步骤流水线不被判孤立。
- **AC-008**：Given `allow_isolated_steps=true`，Then 孤立步骤不报错。
- **AC-009**：Given 步骤输入名由某个下游/无关步骤产出，Then 返回 `DATA_INPUT_NOT_UPSTREAM`；无任何产出的输入视为外部输入允许。
- **AC-010**：Given 重复输出名、空数据名、媒体类型声明不一致，Then 分别返回 `DATA_OUTPUT_DUPLICATE`、`DATA_REF_EMPTY` 错误与 `DATA_MEDIA_TYPE_MISMATCH` 警告。

### US-004 能力声明检查（P0）

作为流水线作者，我希望步骤声明的必需能力得到检查。

**验收场景**

- **AC-011**：Given 步骤 `required_capabilities` 要求 GPU 但解析到的算子 `capabilities.gpu=false`，Then 返回 `CAPABILITY_GPU_UNSUPPORTED` 错误；CPU 类似。

### US-005 稳定执行计划（P0）

作为执行引擎开发者，我希望合法流水线生成稳定拓扑序与完整绑定信息。

**验收场景**

- **AC-012**：Given 合法线性流水线与菱形 DAG，When 生成计划，Then `ordered_steps` 拓扑序正确，且同一层按步骤声明顺序稳定排序。
- **AC-013**：Given 合法流水线，`step_params` 包含每步参数（含默认值），`data_bindings` 标明每步输入的来源步骤或外部输入。
- **AC-014**：Given 非法流水线，`build_execution_plan` 返回 `Err(ValidationReport)` 且不产生计划。

### US-006 后端 API 与文档（P0）

作为 API 使用者，我希望通过 REST 调用校验与计划接口。

**验收场景**

- **AC-015**：Given 合法/非法流水线，`POST /api/v1/pipelines/validate` 返回 200 `ApiResponse[ValidationReport]`。
- **AC-016**：Given 合法流水线，`POST /api/v1/pipelines/plan` 返回 200 `ApiResponse[ExecutionPlan]`；Given 非法流水线，返回 400 `VALIDATION_ERROR` 失败响应。
- **AC-017**：`docs/pipeline-dsl.md` 与实现、错误码、测试一致。

### US-007 确定性与无副作用（P1）

作为维护者，我希望校验/计划是纯函数（除读取存储接口外无副作用），重复调用结果一致。

**验收场景**

- **AC-018**：同一输入多次校验/生成计划得到 `Eq` 相等的报告与计划；存储不被修改。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | `shared` 定义 `ValidationSeverity`、`ValidationIssue`、`ValidationReport`、`PlannedStep`、`DataBinding`、`ExecutionPlan` | P0 | US-001/005 |
| FR-002 | `StepSpec` 增加可选 `required_capabilities : Capabilities?`，保持既有 JSON 向后兼容 | P0 | US-004 |
| FR-003 | `core` 支持 `ValidationOptions { allow_isolated_steps }` 与默认选项 | P0 | US-003 |
| FR-004 | 算子解析：按版本或最新 active 解析，未找到/版本不存在/无 active/draft 错误、deprecated 警告 | P0 | US-002 |
| FR-005 | 参数校验复用 `shared.validate_params` 并映射为结构化 `PARAM_*` 问题；默认值填入 `step_params` | P0 | US-002 |
| FR-006 | DAG 校验：步骤 id 唯一、边端点存在、自环/环检测、孤立步骤（可配置）、稳定拓扑排序 | P0 | US-003/005 |
| FR-007 | 数据引用校验：输出名校验与唯一性、输入只能来自上游输出或外部输入、媒体类型不匹配警告；生成 `data_bindings` | P0 | US-003/005 |
| FR-008 | 能力检查：`required_capabilities` 与算子 `capabilities` 对照，不满足返回 `CAPABILITY_*` 错误 | P0 | US-004 |
| FR-009 | `validate_pipeline` / `validate_pipeline_with_options` / `build_execution_plan` 公开 API，报告一次包含全部问题 | P0 | US-001–005 |
| FR-010 | 后端 `POST /api/v1/pipelines/validate` 与 `POST /api/v1/pipelines/plan` | P0 | US-006 |
| FR-011 | `docs/pipeline-dsl.md` 描述 DSL、校验规则、错误码/警告码与示例 | P1 | US-006 |
| FR-012 | 测试覆盖合法/非法用例、默认值填充、废弃警告、稳定拓扑序与黄金输出快照 | P0 | US-001–007 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查/测试零警告 | `moon check/test --deny-warn --target all` 退出码 0（JS 测试需 Node） |
| NFR-002 | 既有 Sprint 1–3 契约不破坏 | 既有测试继续通过 |
| NFR-003 | 稳定性 | 同一输入多次调用结果 `Eq` 相等；拓扑序按声明索引稳定 |
| NFR-004 | 无副作用 | 校验/计划不修改 store 中算子数据 |
| NFR-005 | 复杂度门禁 | `tools/quality complexity --max 15` 0 违规 |
| NFR-006 | 覆盖率与变异观测 | 新增核心逻辑有单测；变异抽样得分 ≥ 80 |
| NFR-007 | 错误可定位 | 每个问题带 `code`/`severity`/`message`，可定位时带 `step_id` 与 `field` |

## 8. 边界与异常场景

- 空流水线（无步骤）→ `PIPELINE_EMPTY` 错误。
- 步骤 id 为空或重复 → `STEP_ID_EMPTY` / `STEP_ID_DUPLICATE`。
- 边端点不存在 → `EDGE_ENDPOINT_NOT_FOUND`；自环 → `EDGE_SELF_LOOP`；重复边 → `EDGE_DUPLICATE` 警告；存在环 → `DAG_CYCLE`（仍继续报告其他可检测问题）。
- 多步骤流水线中无任何边的步骤 → `STEP_ISOLATED` 错误；`allow_isolated_steps=true` 时不报告；单步骤流水线不判孤立。
- 未知算子/指定版本不存在/无 active 版本/draft 版本 → 对应 `OPERATOR_*` 错误；deprecated → `OPERATOR_DEPRECATED` 警告（仍可生成计划）。
- 重复输出名 → `DATA_OUTPUT_DUPLICATE`；空输入/输出名 → `DATA_REF_EMPTY`；输入名有产出但产出步骤不是祖先 → `DATA_INPUT_NOT_UPSTREAM`；无产出 → 视为外部输入。
- 媒体类型两端都有声明且不一致 → `DATA_MEDIA_TYPE_MISMATCH` 警告。
- 能力不满足 → `CAPABILITY_CPU_UNSUPPORTED` / `CAPABILITY_GPU_UNSUPPORTED` 错误。
- 参数问题一次全部映射：`PARAM_MISSING_REQUIRED`、`PARAM_UNKNOWN`、`PARAM_TYPE_MISMATCH`、`PARAM_ENUM_OUT_OF_RANGE`、`PARAM_RANGE_VIOLATION`、`PARAM_PATH_INVALID`。
- 请求体非法 JSON/不符合 `PipelineDefinition` → API 400 `VALIDATION_ERROR`。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-018 全部通过
- [x] 合法/非法流水线、默认值填充、废弃警告、稳定拓扑序与黄金快照测试通过
- [x] 全 target check/test 通过、复杂度零违规、质量报告完成
- [x] `docs/pipeline-dsl.md` 与实现一致

## 10. 依赖与假设

- 依赖 Sprint 2 的 `PipelineDefinition`/`ParamSpec`/`validate_params` 与 Sprint 3 的 `OperatorStore`/版本比较/`get_operator` 语义。
- 数据引用采用声明式名称匹配：没有产出者的输入视为外部输入；有产出者时必须由上游（祖先步骤）产出。
- `ExecutionPlan` 仅描述声明式结果，不执行任何算子。

## 11. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| 无产出的步骤输入是否报错？ | 不报错，视为外部输入（`source_step=None`） | 首步骤可消费外部数据 |
| 输入存在多个产出步骤如何绑定？ | 优先选择上游产出步骤（按步骤声明顺序）；无上游产出则报错 | 绑定稳定可复现 |
| 废弃算子是否可生成计划？ | 可，产生 `OPERATOR_DEPRECATED` 警告，`valid` 仍为 true | 平滑迁移旧版本 |
| draft 算子是否可用？ | 不可，`OPERATOR_NOT_ACTIVE` 错误 | 强制先激活 |
| 孤立步骤默认行为？ | 多步骤流水线中默认报错；`allow_isolated_steps=true` 时忽略；单步骤不判孤立 | 可通过选项放宽 |
| 校验 API 无效流水线返回什么状态？ | 校验接口返回 200 + `ValidationReport`（`valid=false`）；计划接口返回 400 `VALIDATION_ERROR` | 便于前端展示完整报告 |
| 能力要求如何声明？ | `StepSpec.required_capabilities : Capabilities?`（可选，JSON 省略兼容旧数据） | 支持 CPU/GPU 能力检查 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.4 实现 | 初版规格，静态校验、执行计划与 API 落地 |
