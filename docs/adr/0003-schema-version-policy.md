# ADR-0003：持久化数据 schema_version 严格校验与拒绝策略

- 状态：已接受（0.1.9）
- 日期：0.1.9 开发周期
- 关联：[specs/009](../specs/009-sprint-0.1.9-hardening/spec.md)、[docs/known-issues.md](../known-issues.md)

## 背景

opforge 持久化文件（`operators.json`、`runs/<id>/run.json`、`pipelines/<id>.json`）均携带 `schema_version`（当前 `1.0`），但 0.1.8 之前加载时未统一校验：未来或损坏版本可能被静默误解，或仅在完整解码失败时得到含糊的“corrupt”错误。

## 决策

1. 统一以 `shared/version.mbt` 的 `SCHEMA_VERSION = "1.0"` 为准。
2. 加载策略：
   - 算子快照：空版本 → Validation error；不匹配 → Internal error（消息含 `schema_version`）；不匹配/解码失败/JSON 超限按损坏流程备份 `<file>.corrupt` 后以空库继续启动。
   - 运行记录与已保存流水线：先对原始 JSON 提取 `schema_version` 并校验，不匹配返回 `InternalError`（消息含 `schema_version`）；随后受限解码，失败为 `corrupt`。
3. 0.1.9 **不实现自动迁移**；严格拒绝优于静默损坏，符合 roadmap 3.3「提供迁移函数或给出明确错误，禁止静默损坏」。
4. 所有数据文件解析同时受 ADR-0001 的 JSON 大小/深度限制。

## 备选方案

- **宽松忽略版本/字段**：可能静默误解数据，放弃。
- **自动迁移框架**：0.1.x 只有 `1.0` 单一版本，提前建设收益低且增加范围，延后到出现真实 `2.0` 需求时实现，放弃。
- **仅完整解码后检查版本**：未来数据缺少字段会被误报 corrupt，无法给出 `schema_version` 明确诊断，放弃（改为先提取原始版本）。

## 后果

- 升级到未来不兼容数据版本时启动/加载会明确失败（算子快照会保留 `.corrupt` 备份），不会损坏原文件。
- 未来引入 `schema_version = "1.1"/"2.0"` 时必须先实现迁移函数/兼容读取，并更新测试与 known-issues。
- 现有损坏/不兼容测试覆盖消息关键字与备份行为，作为回归保护。
