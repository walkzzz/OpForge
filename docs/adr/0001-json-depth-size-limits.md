# ADR-0001：JSON 深度与大小限制前置校验

- 状态：已接受（0.1.9）
- 日期：0.1.9 开发周期
- 关联：[specs/009](../specs/009-sprint-0.1.9-hardening/spec.md)、[docs/security.md](../security.md)

## 背景

后端请求体、runtime 数据文件（算子快照/运行记录/流水线）与 MCP 协议行均直接调用 `@json.parse`。超深嵌套或超大 JSON 可能在解析阶段消耗大量栈/内存，且不同入口错误口径不一致。

## 决策

1. 在 `shared/json_limits.mbt` 增加 target 无关的预扫描：
   - `DEFAULT_JSON_MAX_CHARS = 1048576`（与默认请求体 1 MiB 对齐）；
   - `DEFAULT_JSON_MAX_DEPTH = 64`；
   - `validate_json_limits(text, max_chars, max_depth)` 处理字符串/转义、括号深度、明显结构错误；
   - `parse_json_limited` 在限制通过后再 `@json.parse`，解析失败统一返回 `invalid JSON`。
2. 在 backend 请求解析、runtime 数据文件加载、MCP 协议行解析统一使用该模块。
3. 对超限/结构错误返回安全文案（含 `size limit` 或 `depth`），不暴露解析器内部细节。
4. 限制值为代码常量，不新增环境变量。

## 备选方案

- **各调用点自行检查**：口径易漂移，重复实现字符串/转义处理，放弃。
- **依赖 `@json.parse` 自然失败**：无法在解析前阻止资源消耗，且错误不可控，放弃。
- **外部 JSON 库/流式解析**：引入依赖与复杂度，0.1.x 不必要，放弃。

## 后果

- 合法大文档超过 1 MiB 或 64 层会被拒绝；需要时可调整常量并同步测试/文档。
- 字符串中的括号与转义不会误判；但预扫描不替代完整语法校验，最终合法性仍由 `@json.parse` 保证。
- MCP 超限协议行返回 `-32700` 且服务继续处理后续行；HTTP 返回 `INVALID_JSON`；数据文件按损坏处理（算子快照备份 `.corrupt`）。
