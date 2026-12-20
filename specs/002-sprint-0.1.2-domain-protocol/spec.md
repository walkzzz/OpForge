# 规格：共享领域模型与协议（v0.1.2）

- 规格 ID：`002`
- 对应版本：`0.1.2`（Sprint 2）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.2.md)、[SDD 流程](../../docs/sdd.md)
- 协议文档：[docs/protocol.md](../../docs/protocol.md)
- 前置规格：[001 全栈骨架](../001-sprint-0.1.1-fullstack-skeleton/spec.md)

---

## 1. 背景与问题

Sprint 1 仅建立了全栈骨架与健康检查契约。算子注册、流水线编排、运行执行、CLI、Web 与 MCP 都需要一套统一的领域模型与 JSON 协议，否则各层会各自定义结构，导致前后端漂移、校验分散、错误码不统一。本迭代冻结 `0.1.x` 的共享协议基线。

## 2. 目标

在 `shared` 中定义算子描述、参数 Schema、流水线定义、运行/日志模型、统一错误码与 `ApiResponse[T]` 协议，提供纯函数参数校验、完整 JSON 契约测试与黄金样例，并形成 `docs/protocol.md`。

## 3. 非目标（Out of scope）

- 注册表业务逻辑与持久化（Sprint 3）
- 流水线 DAG 静态校验、拓扑规划与执行计划（Sprint 4）
- 执行引擎与状态迁移逻辑（Sprint 5）
- 前端页面、REST API、MCP 工具实现（Sprint 6–8）

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 后端/前端/CLI/MCP 开发者 | 共享同一套类型与 JSON 编解码 | 类型唯一来源、往返一致、失败可诊断 |
| 算子作者 | 用 ParamSpec 声明参数 | 校验覆盖必填/类型/范围/枚举/未知参数 |
| 维护者 | 评审协议兼容性 | schema 版本、黄金样例、错误码表可核对 |

## 5. 用户故事

### US-001 算子与参数描述（P0）

作为算子作者，我希望用 `OperatorDescriptor` 和 `ParamSpec` 描述算子及参数，以便注册表、API 与前端统一展示和校验。

**验收场景**

- **AC-001**：Given 一个包含 String/Int/Float/Bool/Enum/Json/Path 参数的描述符，When JSON 往返，Then 解析结果 `Eq` 相等。
- **AC-002**：Given 参数表存在必填缺失、类型不符、枚举越界、数值越界、未知参数或空路径，When 调用 `validate_params`，Then 返回对应 `ParamErrorKind` 的结构化错误。

### US-002 流水线定义（P0）

作为编排者，我希望定义线性或 DAG 流水线模型，以便后续校验与执行。

**验收场景**

- **AC-003**：Given 步骤列表，When 使用 `PipelineDefinition::linear`，Then 自动生成连续 `StepEdge`，JSON 往返一致。
- **AC-004**：Given 显式 DAG 边，When JSON 往返，Then 边与步骤完整保留且 `schema_version` 存在。

### US-003 运行与日志模型（P0）

作为执行引擎开发者，我希望有统一的运行、步骤、错误摘要与日志事件模型。

**验收场景**

- **AC-005**：Given 含成功/失败步骤的 `RunRecord` 与 `LogEvent`，When JSON 往返，Then 字段与时间戳（Int64 字符串）一致。

### US-004 统一错误与响应（P0）

作为 API/CLI/MCP 开发者，我希望错误码与响应包装统一，以便各形态一致处理。

**验收场景**

- **AC-006**：Given 七种 `ErrorCode`，When `as_code`/JSON 编码/解码，Then 映射到约定大写字符串且非法码解析失败。
- **AC-007**：Given `ApiResponse::success`/`failure`，Then JSON 分别为 `{"ok":true,"data":...}` 与 `{"ok":false,"error":{"code","message"}}`，可选字段省略。

### US-005 契约与文档（P1）

作为维护者，我希望每个公共类型都有 JSON 往返测试、非法输入失败用例和黄金样例文件，并有协议文档。

**验收场景**

- **AC-008**：Given `shared/testdata/*.json`，When 读取并解码为对应模型，Then 与内存模型 `Eq` 相等。
- **AC-009**：Given 缺字段、非法 JSON、非法枚举值，When 解码，Then 返回错误不 panic。
- **AC-010**：`docs/protocol.md` 的字段、枚举、错误码与黄金样例一致。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | `shared` 定义 `ParamType`、`ParamValue`、`ParamSpec`、`ParamErrorKind`、`ParamValidationError` | P0 | US-001 |
| FR-002 | 实现 `validate_param_value` 与 `validate_params`，覆盖必填、类型、枚举、范围、未知参数、空路径 | P0 | US-001 |
| FR-003 | 定义 `OperatorDescriptor`、`RuntimeKind`、`OperatorStatus`、`Capabilities` 与构造器 | P0 | US-001 |
| FR-004 | 定义 `OperatorRef`、`DataRef`、`StepSpec`、`StepEdge`、`PipelineDefinition`，支持线性构造与 DAG | P0 | US-002 |
| FR-005 | 定义 `RunStatus`、`LogLevel`、`ErrorSummary`、`StepRun`、`RunRecord`、`LogEvent` | P0 | US-003 |
| FR-006 | 定义 `ErrorCode`（7 种）、`OpforgeError`、`ApiResponse[T]`，错误码线上字符串映射与 JSON 编解码 | P0 | US-004 |
| FR-007 | 所有聚合模型带 `schema_version`；构造器填默认值 `SCHEMA_VERSION` | P0 | US-001/002/003 |
| FR-008 | 全部公共类型实现 `Eq`、`Debug`、`ToJson`、`FromJson`（泛型 `ApiResponse[T]` 通过派生实现） | P0 | US-005 |
| FR-009 | `shared/testdata/` 提供 5 个黄金样例并通过 native 测试核对 | P1 | US-005 |
| FR-010 | `docs/protocol.md` 描述模型、JSON 约定、错误码表、校验规则与兼容策略 | P1 | US-005 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查/测试零警告 | `moon check/test --deny-warn --target all` 退出码 0 |
| NFR-002 | 现有 Sprint 1 契约不破坏 | `HealthResponse`/`ApiErrorEnvelope` 测试继续通过 |
| NFR-003 | 非法输入可诊断 | 缺字段/非法枚举/非法错误码抛结构化错误，不 panic |
| NFR-004 | 复杂度门禁 | `tools/quality complexity` 0 违规（阈值 15） |
| NFR-005 | 共享包保持在所有 target 可用 | shared 测试在 native/wasm/wasm-gc 通过 |

## 8. 边界与异常场景

- 可选字段缺失 → `None`；必填字段缺失 → 解码失败。
- Int64 时间戳在 JSON 中用十进制字符串表示，接受字符串解码。
- `ErrorCode::from_code` 未知字符串返回 `None`；解码非法值抛 `JsonDecodeError`。
- 参数默认值本身不合法时，`validate_params` 返回校验错误。
- 枚举值不在 `Enum` 列表/数值越界/空路径返回对应错误类型，且一次报告全部参数错误。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-007 全部通过
- [x] AC-008 黄金样例读取解码一致
- [x] AC-009 缺字段/非法 JSON/非法枚举失败不 panic
- [x] AC-010 `docs/protocol.md` 与实现/黄金样例一致
- [x] 全 target check/test 通过、复杂度零违规
- [x] 质量报告 `docs/quality/sprint-0.1.2.md` 完成

## 10. 依赖与假设

- 依赖 Sprint 1 全栈骨架与 `shared` 既有类型。
- `docs/protocol.md` 与 `shared/testdata/` 为协议唯一说明与样例来源。
- 黄金样例通过 `backend/golden_wbtest.mbt` 在 native 环境读取核对（`shared` 测试保持 target 无关，不依赖文件 IO）。

## 11. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| 枚举 JSON 形状如何统一？ | 采用 MoonBit 派生 flat 风格：无载荷为字符串，有载荷为 `["Case", payload...]` | 文档与黄金样例固定该形状 |
| 时间戳为何用字符串？ | MoonBit Int64 派生 JSON 为十进制字符串，避免精度损失 | 协议文档明确 Int64 编码规则 |
| 新错误模型是否替换 Sprint 1 `ApiErrorEnvelope`？ | 保留 `ApiErrorEnvelope` 兼容既有接口，新协议使用 `OpforgeError`/`ApiResponse[T]` | 不破坏 v0.1.1 测试与契约 |
| 是否有独立校验函数用于参数 Schema？ | 提供 `validate_params` 与 `validate_param_value` 纯函数 | Sprint 4 直接复用 |
| 黄金样例是否在 `shared` 内读取文件？ | 在 `backend` native 测试中读取 `shared/testdata/`，避免 shared 引入文件 IO 依赖 | 全 target 编译保持稳定 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.2 实现 | 初版规格，模型与契约实现完成 |
