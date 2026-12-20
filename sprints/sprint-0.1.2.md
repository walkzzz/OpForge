# Sprint 2 — v0.1.2 共享领域模型与协议

- 周期：第 3–4 周（2 周）
- 前置版本：`v0.1.1`
- 里程碑：M1 全栈可运行
- 状态：`Done`（已实现并完成 v0.1.2，验证记录见 SDD 规格包）
- 关联文档：[roadmap.md](../roadmap.md)
- SDD 规格：[spec.md](../specs/002-sprint-0.1.2-domain-protocol/spec.md) ｜ [plan.md](../specs/002-sprint-0.1.2-domain-protocol/plan.md) ｜ [tasks.md](../specs/002-sprint-0.1.2-domain-protocol/tasks.md)
- 协议文档：[docs/protocol.md](../docs/protocol.md)
- 质量报告：[docs/quality/sprint-0.1.2.md](../docs/quality/sprint-0.1.2.md)

## 目标

定义 opforge 前后端、CLI、MCP 共用的领域模型与协议契约，确保同一套类型与校验逻辑贯穿所有形态。

## 范围

### In scope

- 算子描述与参数 Schema 模型
- 流水线定义模型（步骤、数据引用、DAG 边）
- 运行/步骤运行/日志事件/状态模型
- 统一 API 响应包装与错误码体系
- JSON 编解码、schema 版本号、校验纯函数
- 契约测试与黄金样例

### Out of scope

- 持久化格式细节与 IO（属于 `runtime` / Sprint 3）
- 具体算子实现
- 前端页面与 API 实现

## 任务清单

- [x] **S2-T1** `OperatorDescriptor`：`id`、`name`、`version`、`category`、`modalities`、`description`、`tags`、`runtime_kind`（builtin/process）、`params: Array[ParamSpec]`、`capabilities`（cpu/gpu 元数据）、`status`（draft/active/deprecated）、`created_at`/`updated_at`。
- [x] **S2-T2** `ParamSpec` 与类型化取值：`String` / `Int` / `Float` / `Bool` / `Enum(Array[String])` / `Json` / `Path`，含 `required`、`default`、范围约束与描述；实现取值校验函数，返回结构化错误。
- [x] **S2-T3** 流水线模型：`PipelineDefinition { id, name, description, schema_version, steps, edges }`、`StepSpec { id, operator_ref(id+version), params, inputs, outputs }`、数据引用 `DataRef`；明确线性与 DAG 两种表达。
- [x] **S2-T4** 运行模型：`RunStatus`（pending/running/succeeded/failed/cancelled）、`StepRun`、`RunRecord`、`LogLevel`、`LogEvent`、时间戳与错误摘要字段。
- [x] **S2-T5** 统一错误模型：`OpforgeError`（校验错误、未找到、冲突、执行失败、超时、取消、内部错误）与 `ErrorCode`；`ApiResponse[T]` / 错误响应的 JSON 形状统一。
- [x] **S2-T6** 所有公共类型实现 `Eq`、`Show`（或 Debug）与 `ToJson`/`FromJson`，并在 `.mbti` 中冻结对外形状；补充 `schema_version` 字段。
- [x] **S2-T7** 契约测试：每个类型 JSON 往返测试；非法 JSON 解析失败用例；错误码与响应包装的黄金样例文件（`shared/testdata/`）。
- [x] **S2-T8** 文档：`docs/protocol.md` 描述模型、字段语义、错误码表与版本兼容规则；`shared` 导出 API 文档注释。

## 交付物

- `shared` 完整领域模型与校验函数
- 黄金样例与契约测试
- `docs/protocol.md`

## 验收标准

- [x] `shared` 全部模型可通过 `@json.from_json(@json.parse(x.to_json().stringify()))` 往返且 `Eq` 相等
- [x] 参数校验覆盖：必填缺失、类型不符、枚举越界、数值范围越界、未知参数
- [x] 非法 JSON / 缺字段解析产生明确错误，不 panic
- [x] 错误码表与 `docs/protocol.md` 一致
- [x] `moon check/test --deny-warn --target all` 通过；`.mbti` diff 已评审

## 发布动作

- [x] `CHANGELOG.md` 更新 `0.1.2`
- [x] `moon.mod` 版本更新为 `0.1.2`
- [x] 打 tag：`v0.1.2`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| 模型过早复杂化 | 只保留 0.1.x 必需字段；预留扩展用可选字段，protobuf 式演进 |
| 前后端 JSON 表示差异 | 统一在 `shared` 提供编解码入口；黄金样例同时被前后端测试引用 |
| 破坏性改动频繁 | 每 Sprint 评审 `.mbti` diff；变更记入 CHANGELOG Breaking |
