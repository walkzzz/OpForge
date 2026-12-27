# Sprint 22 实施计划

## 技术方案

1. **模型与解析（shared/opgen.mbt）**：
   - `OpGenRequest` 增加 `output_name : String?`；`OpGenRequest::new` 填 `None`。
   - `GeneratedOperator` 增加 `output_name : String`。
   - 新增私有解析函数 `resolve_output_name(raw : String?) -> Result[String, OpforgeError]`：`None` 返回 `output.txt`；`Some` 校验非空、≤128 字符、仅 `[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`。默认常量可使用私有 `default_output_name()` 或字符串常量。
   - `generate_operator` 在验证请求期间解析输出名，传给 `render_script` 并写入返回的 `GeneratedOperator.output_name`。
2. **脚本渲染（shared/opgen.mbt）**：
   - `render_script` 增加 `output_name : String` 参数；docstring 用 `writes \{output_name}`；写文件行用 `py_quote(output_name)` 或先确认校验只允许安全字符后直接嵌入单引号字面量；推荐仍用 `py_quote` 避免未来放宽字符集引入转义问题。
   - 默认解析为 `output.txt` 时与既有脚本文本保持一致。
3. **HTTP / CLI**：
   - `backend/app.mbt` 已通过 `opgen_request_from_json` + `generate_operator` 流程，无需改路由或响应封装；仅靠模型字段透传。
   - `cmd/main/cli.mbt` 已用 `opgen_request_from_json`，无需改动；CLI 人类可读输出保持既有格式（`script=...`），JSON 输出自然携带 `output_name`。
4. **测试**：
   - shared：默认输出名/旧脚本兼容、显式输出名脚本内容、确定性、非法值参数化拒绝、JSON 缺失/存在字段往返。
   - backend：生成 API 指定 `output_name` 返回解析值与落盘脚本；省略时 `output.txt`；非法值 400 且不写脚本。
   - e2e：新增 0.5.0 场景直接串联两个生成算子，保留既有 0.3.3 场景（默认 output.txt）。
5. **文档与版本**：新增 `roadmap-0.5.md`、`sprints-0.5/sprint-0.5.0.md`、`docs/quality/sprint-0.5.0.md`、`specs/022/verification.md`；更新 `docs/operator-generation.md`、`docs/known-issues.md`、`docs/api.md`、README、CHANGELOG、设计过程概要；三处版本 0.5.0。

## 风险与缓解

- **兼容性风险**：默认输出名必须仍为 `output.txt` 且脚本逐字节不变；测试显式检查默认脚本包含 `open(os.path.join(output_dir, 'output.txt')` 及既有测试继续通过。
- **路径注入风险**：`output_name` 直接写入 Python 脚本文件路径；以白名单字符集 + 禁止前导点/`..` + `py_quote` 双重约束；非法值在生成前拒绝且不写脚本。
- **结构与复杂度**：解析逻辑独立小函数，保持 `generate_operator` 复杂度 ≤15；全仓复杂度门禁验证。
- **e2e 时序**：纯本地生成与流水线执行，无时间敏感租约；沿用既有 CLI/HTTP 流程。
- **覆盖与变异**：新增分支集中在 `resolve_output_name`/`render_script`；新增测试覆盖默认/合法/每类非法字符；定向变异关注校验条件与默认值。

## 测试策略

- shared 单元：默认、显式、非法校验矩阵、JSON 兼容、确定性。
- backend 集成：HTTP 200/201 响应 `output_name`、脚本落盘内容、400 无落盘。
- e2e：真实进程生成两个算子、流水线校验/保存/运行、产物内容与文件名断言、既有场景回归。
- 全量：`moon check/test` 全目标、覆盖率门、复杂度、cΔ、定向变异、e2e。