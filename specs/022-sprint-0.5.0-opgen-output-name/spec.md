# Sprint 22 — 生成算子输出名可配置与直接串联（0.5.0）

## 目标

补齐 0.3.3 算子生成 MVP 留下的已知缺口（`docs/known-issues.md` #47）：生成脚本固定写 `output.txt`，而流水线 DSL 要求输出数据名全局唯一，导致两个生成算子无法直接串联。本 Sprint 以最小、向后兼容的方式增加可配置输出文件名：

1. `OpGenRequest` 新增可选 `output_name`；缺省或缺失时解析为 `output.txt`，保持既有请求、脚本与流水线零变化。
2. 显式 `output_name` 经过严格文件名校验后写入生成脚本与 `GeneratedOperator.output_name`，客户端可据此声明流水线步骤输出。
3. HTTP `POST /api/v1/operators/generate` 与 CLI 透传该可选字段；非法值返回 `400 VALIDATION_ERROR` 且不落盘脚本。
4. e2e 覆盖两个生成算子以不同输出名直接串联（`gen.chain_affix` → `gen.chain_case`）。
5. 不引入流水线 DSL 重命名、不修改执行引擎、不改 `SCHEMA_VERSION`。

## 范围

- `shared/opgen.mbt`：`OpGenRequest` 新增 `output_name : String?`；`GeneratedOperator` 新增 `output_name : String`；`generate_operator` 解析/校验输出名并传给脚本渲染；默认常量/默认值 `output.txt`；`render_script` 在脚本说明与写文件处使用实际输出名。
- 测试：`shared/opgen_test.mbt`（默认/显式/非法/JSON 兼容/往返）、`backend/operator_api_wbtest.mbt`（HTTP 返回与错误无落盘）；如需要同步 `cmd/main/cli_wbtest.mbt`。
- `scripts/e2e.sh`：新增 0.5.0 场景，生成两个指定输出名的算子并直接串联运行，同时保留既有默认 `output.txt` 场景。
- 文档与版本：`docs/operator-generation.md`、`docs/api.md`、`docs/known-issues.md`、`roadmap-0.5.md`、`README.mbt.md`、`CHANGELOG.md`、`docs/design-process-overview.md`、`sprints-0.5/sprint-0.5.0.md`、`docs/quality/sprint-0.5.0.md`、`specs/022/`；版本三处升至 `0.5.0`，`cmd/main/main_wbtest.mbt` 前缀断言改为 `opforge 0.5.`。

## 非目标

- 流水线级输出重命名、自动重写生成脚本中的文件名、执行器根据步骤输出自动改名。
- 可配置输入文件名、多输出生成算子、模板新增（仍为 `text.affix`/`text.case`/`text.repeat`/`text.replace`）。
- 生成脚本的 `program` 白名单策略、脚本落盘/注册原子性改造、孤儿脚本清理。
- MCP 暴露生成端点、Web 控制台新增生成表单。
- 现有默认 `output.txt` 行为与脚本内容变化。

## 语义与校验

- 请求 `output_name: String?`：`None` → `output.txt`；`Some(value)` 必须满足：
  - 非空；
  - 字符集仅 `[A-Za-z0-9._-]`（因此拒绝路径分隔符 `/`、`\`、空白、占位符花括号等）；
  - 不以 `.` 开头，且不包含 `..`；
  - 长度不超过 128 字符。
- 不合法时返回 `OpforgeError::validation`，消息包含 `output_name` 与允许字符说明；HTTP 为 `400 VALIDATION_ERROR`，脚本不落盘。
- 合法时：`GeneratedOperator.output_name` 等于最终文件名；生成脚本说明与 `open(os.path.join(output_dir, '<output_name>'), ...)` 使用该文件名；同请求两次生成逐字节一致。
- 默认 `output.txt` 的脚本内容与 0.4.0 逐字节一致（说明文字仍为 `writes output.txt`）。
- 生成算子之间直接串联方式：上游生成描述符声明 `output_name: "affix.txt"`，流水线中该步骤 `outputs` 声明 `affix.txt`；下游步骤 `inputs` 使用 `affix.txt`、`outputs` 使用 `case.txt`（与下游生成描述符的 `output_name` 一致），即满足 DSL 全局唯一输出名约束。

## 验收标准

- **AC1 模型与默认值**：`OpGenRequest` 可解码缺失 `output_name`（`None`）；`generate_operator` 默认返回 `output_name = "output.txt"`，默认脚本与既有断言/内容兼容。
- **AC2 显式输出名**：指定 `output_name = "affix.txt"` 时，`GeneratedOperator.output_name` 为 `affix.txt`，脚本写入 `affix.txt` 且不再写 `output.txt`；确定性保持。
- **AC3 校验**：空串、纯空白、`.hidden`、`a/b.txt`、`a\\b.txt`、`a..b.txt`、含空格/花括号、超 128 字符均返回 `VALIDATION_ERROR`；错误消息包含 `output_name`。
- **AC4 HTTP/JSON**：`POST /api/v1/operators/generate` 接受可选 `output_name`，响应 `data.output_name` 为解析后的值；缺省请求返回 `output.txt`；非法值 `400 VALIDATION_ERROR` 且无脚本文件生成；`opgen_request_from_json` 兼容缺失/存在字段。
- **AC5 e2e 直接串联**：`scripts/e2e.sh` 新增 0.5.0 场景：生成 `gen.chain_affix`（`affix.txt`）与 `gen.chain_case`（`case.txt`）并注册；包含两步串联的流水线校验/保存/运行成功；上游产物 `affix.txt` 内容 `[hello]`，下游产物 `case.txt` 内容 `[HELLO]`；既有默认 `output.txt` 场景保持通过。
- **AC6 兼容性与文档**：旧请求（无 `output_name`）与旧流水线无需修改；`docs/operator-generation.md` §2/§4/§8、`docs/known-issues.md` #47、`docs/api.md`、README、CHANGELOG、roadmap-0.5、设计过程概要、Sprint/质量文档同步；版本三处为 `0.5.0`。
- **AC7 质量门禁**：`moon info && moon fmt`；`moon check --deny-warn --target all` 通过；native 基线 409 且新增测试全绿；wasm/wasm-gc/js 不退化；业务覆盖率不低于 0.4.0 的 86.10%；复杂度违规 0；cΔ 与定向变异通过；e2e 退出 0。

## 回滚

新增 `output_name` 字段为可选且默认行为不变；回退 `shared/opgen.mbt`、测试、e2e 场景与版本文档即可回到 0.4.0。已生成的 0.5.0 描述符/脚本在回退后仍可运行（脚本本身已写入所选输出文件名，描述符结构未变）；依赖新字段的客户端请求会被旧版 `FromJson` 按既有未知字段处理策略忽略。若需降级且旧版拒绝未知请求字段，移除请求中的 `output_name` 即可恢复默认 `output.txt`。