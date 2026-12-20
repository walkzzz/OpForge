# 技术调研记录（Sprint 2：共享领域模型与协议）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)

## R-001 MoonBit JSON 派生行为

- 验证：使用临时 MoonBit 脚本检查当前工具链 `#derive(Eq, Debug, ToJson, FromJson)`。
- 结论：
  - 结构体字段按声明顺序编码为 `snake_case` 对象键；
  - `Option` 为 `None` 的字段在序列化时省略，反序列化缺失字段得到 `None`；必填字段缺失抛 `JsonDecodeError`；
  - 无载荷枚举编码为字符串（`"Active"`）；有载荷枚举编码为 `["Case", payload...]`（如 `["IntValue", 100]`）；
  - `Int64` 编码为十进制字符串（避免 JSON 数字精度问题）；
  - 泛型结构体可派生 `ToJson`/`FromJson`（如 `ApiResponse[T]`），但不能用 `pub extend[T]` 暴露方法式 `to_json`，需使用 `ToJson::to_json(x)`。
- 影响：上述规则写入 `docs/protocol.md` 并由黄金样例固定。

## R-002 手动错误码映射

- 验证：临时脚本确认可手动实现 `ToJson` 与 `@moonbitlang/core/json.FromJson`，并可通过 `extend` 暴露方法式 `to_json`。
- 结论：`ErrorCode` 手动映射到 `VALIDATION_ERROR`、`NOT_FOUND`、`CONFLICT`、`EXECUTION_FAILED`、`TIMEOUT`、`CANCELLED`、`INTERNAL_ERROR`；未知字符串 throw `path.error`。
- 影响：与 Sprint 1 既有 REST 错误字符串风格一致，不破坏旧契约。

## R-003 与 Sprint 1 错误契约兼容

- 现状：`ApiError` / `ApiErrorEnvelope` 已被健康检查 404/503 与测试使用。
- 决策：保留既有类型与端点形状；新增 `OpforgeError` / `ApiResponse[T]` 供新接口使用，文档说明两者关系。
- 影响：零破坏性变更，Sprint 1 测试保持通过。

## R-004 黄金样例测试位置

- 约束：`shared` 为 target 无关包，测试需在 native/wasm/wasm-gc 全部通过，避免在 `shared` 测试引入文件 IO。
- 决策：黄金 JSON 文件放 `shared/testdata/`，由 native 包 `backend/golden_wbtest.mbt` 读取并解码比对。
- 备选：在 `shared` 测试中引入 `moonbitlang/core/async/fs`（可能污染跨 target 编译）。
- 影响：`moon test --target native` 覆盖文件核对；shared 单元测试覆盖内存往返。

## R-005 参数校验边界

- 需求：必填缺失、类型不符、枚举越界、数值范围、未知参数；另有空路径处理。
- 决策：校验函数保持纯逻辑，不修改输入；返回全部错误列表；提供 `validate_param_value` 供 Sprint 4 单值校验复用。
- 备注：`ParamErrorKind::PathInvalid` 为路径类参数补充的错误分类，已在 `docs/protocol.md` 记录。
