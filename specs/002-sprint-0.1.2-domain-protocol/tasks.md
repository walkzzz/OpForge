# 任务清单：共享领域模型与协议（v0.1.2）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.2`
- 状态：`Verified`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001, FR-002 | US-001 | AC-002 | T002, T003 | S2-T1, S2-T2 |
| FR-003 | US-001 | AC-001 | T004 | S2-T1 |
| FR-004 | US-002 | AC-003, AC-004 | T005 | S2-T3 |
| FR-005 | US-003 | AC-005 | T006 | S2-T4 |
| FR-006 | US-004 | AC-006, AC-007 | T007 | S2-T5 |
| FR-007, FR-008 | US-001–004 | AC-001–AC-007 | T001–T007 | S2-T6 |
| FR-009 | US-005 | AC-008, AC-009 | T008, T009 | S2-T7 |
| FR-010 | US-005 | AC-010 | T010 | S2-T8 |

## Phase 1：常量与参数模型

- [x] **T001** 在 `shared/version.mbt` 增加 `SCHEMA_VERSION = "1.0"`
  - 文件：`shared/version.mbt`
  - 依赖：无
  - 验收：常量可被所有聚合模型引用
  - 映射：FR-007

- [x] **T002** 实现 `ParamType`、`ParamValue`、`ParamSpec`、`ParamErrorKind`、`ParamValidationError` 及构造器/派生实现
  - 文件：`shared/params.mbt`
  - 依赖：T001
  - 验收：类型 JSON 往返测试通过
  - 映射：FR-001 / AC-001

- [x] **T003** 实现 `validate_param_value` 与 `validate_params`
  - 文件：`shared/params.mbt`、`shared/params_test.mbt`
  - 依赖：T002
  - 验收：必填/类型/枚举/范围/未知/路径/默认值用例全部通过
  - 映射：FR-002 / AC-002

## Phase 2：领域模型

- [x] **T004** 实现 `OperatorDescriptor`、`RuntimeKind`、`OperatorStatus`、`Capabilities` 及构造器
  - 文件：`shared/operator.mbt`、`shared/operator_test.mbt`
  - 依赖：T002
  - 验收：JSON 往返、schema 版本、缺字段/非法枚举失败
  - 映射：FR-003 / AC-001

- [x] **T005** 实现流水线模型 `OperatorRef`、`DataRef`、`StepSpec`、`StepEdge`、`PipelineDefinition` 与 linear 构造
  - 文件：`shared/pipeline.mbt`、`shared/pipeline_test.mbt`
  - 依赖：T002
  - 验收：线性边生成、DAG 边保留、JSON 往返、非法 JSON 失败
  - 映射：FR-004 / AC-003, AC-004

- [x] **T006** 实现运行模型 `RunStatus`、`LogLevel`、`ErrorSummary`、`StepRun`、`RunRecord`、`LogEvent`
  - 文件：`shared/run.mbt`、`shared/run_test.mbt`
  - 依赖：T005
  - 验收：JSON 往返、时间戳字符串编码、缺字段失败
  - 映射：FR-005 / AC-005

## Phase 3：统一错误与响应

- [x] **T007** 实现 `ErrorCode`、`OpforgeError`、`ApiResponse[T]`，保留既有 `ApiErrorEnvelope`
  - 文件：`shared/error.mbt`、`shared/protocol_test.mbt`
  - 依赖：T001
  - 验收：7 种错误码映射、非法码失败、成功/失败响应 JSON 形状正确
  - 映射：FR-006 / AC-006, AC-007

## Phase 4：契约与文档

- [x] **T008** 编写全部公共类型契约测试（往返、缺字段、非法 JSON、非法枚举）
  - 文件：`shared/*_test.mbt`
  - 依赖：T002–T007
  - 验收：`moon test --deny-warn --target native shared` 全通过
  - 映射：FR-008 / AC-009

- [x] **T009** 生成 `shared/testdata/` 黄金样例并添加 native 核对测试
  - 文件：`shared/testdata/*.json`、`backend/golden_wbtest.mbt`
  - 依赖：T002–T007
  - 验收：黄金样例解码后与模型 `Eq` 相等
  - 映射：FR-009 / AC-008

- [x] **T010** 编写 `docs/protocol.md` 描述模型、字段、编码约定、错误码与兼容规则
  - 文件：`docs/protocol.md`
  - 依赖：T002–T007
  - 验收：文档与实现/黄金样例/错误码表一致
  - 映射：FR-010 / AC-010

## Phase 5：验证与发布

- [x] **T011** 执行全 target 检查/测试、复杂度/覆盖率/变异门禁
  - 文件：全仓库
  - 依赖：T008–T010
  - 验收：`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试通过；复杂度 0 违规
  - 映射：NFR-001–NFR-005

- [x] **T012** 生成 `docs/quality/sprint-0.1.2.md` 并处理质量反馈项
  - 文件：`docs/quality/sprint-0.1.2.md`
  - 依赖：T011
  - 验收：状态向量、覆盖率、复杂度、变异、缺陷闭环记录完整
  - 映射：质量系统要求

- [x] **T013** 发布 `v0.1.2`：更新 `CHANGELOG.md`、`moon.mod`、`shared/version.mbt`，创建 tag `v0.1.2`
  - 文件：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`
  - 依赖：T012
  - 验收：版本号一致，tag 指向发布提交，测试通过
  - 映射：发布清单
