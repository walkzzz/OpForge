# Sprint 24（v0.6.1）规格：MCP Resources & Prompts

## 元数据

- 任务号：`S24-0.6.1-mcp-resources-prompts-2026-12-28`
- 档位：M（跨 `mcp` 协议/服务、交付配置与文档；新增 MCP 方法为 additive；不改既有 13 工具、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：`e0e1205fa2f8d11e1699b277440d4ca0aa1e13dd`（v0.6.0 发布后回写）
- 路线图：`roadmap-0.6.md` Sprint 24 / v0.6.1
- 范围来源：用户要求交付 Agent 智能体（MCP、Skills、RAG、Rules、知识库），S23 已交付 Tools/知识/RAG；本 Sprint 让标准 MCP 客户端可发现并读取知识资源与 Skill/Rules 提示词。

## 现状（delta）

- 当前 MCP `initialize` 只声明 `tools` 能力；`dispatch_method` 只支持 `initialize`、`ping`、`notifications/initialized`、`tools/list`、`tools/call`。
- 随包知识 `knowledge/*.md`、持久化知识 `<data_dir>/knowledge/<id>.json` 只能通过工具查询；`skills/opforge/SKILL.md` 与 `rules.md` 只能由外部直接读文件。
- `skills/opforge/rules.md` R5 与 `docs/agent.md` 等明确声明“不支持 Resources/Prompts”，与本 Sprint 目标冲突，需要同步更新。

## 需求

### R1 能力协商与协议方法

- `initialize` 的 `capabilities` 增加：
  - `resources: { "subscribe": false, "listChanged": false }`
  - `prompts: { "listChanged": false }`
  - 保留 `tools: { "listChanged": false }`。
- `dispatch_method` 新增 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`。
- `initialize.instructions` 提及 resources 与 prompts 可发现/读取。
- 新增 JSON-RPC 错误码 `RPC_RESOURCE_NOT_FOUND = -32002`。

### R2 resources/list

- 无需参数或参数为 `{}`/对象；非对象或非空格参数返回 `RPC_INVALID_PARAMS`。
- 返回 `{ "resources": [...] }`，包含两类资源，按确定顺序：
  1. 持久化知识文档：URI `opforge://knowledge/<id>`，`name = "knowledge:<id>"`，`title = document.title`，`description` 取 `source`（缺省为 `"OpForge local knowledge document"`），`mimeType = "text/plain"`。
  2. 随包知识文档：扫描 `<agent_root>/knowledge/*.md`（仅扁平安全文件名），URI `opforge://knowledge/file/<filename>`，`name = "knowledge-file:<filename>"`，`title` 取首个 `# ` 标题（否则文件名），`description = "Shipped OpForge knowledge document"`，`mimeType = "text/markdown"`。
- 持久化文档按 id 升序；随包文档按文件名升序。`knowledge/` 不存在时随包部分为空，不报错。
- 返回的资源项字段符合 MCP `Resource`：`uri`、`name`、`title`、`description`、`mimeType`（均为非空字符串）。

### R3 resources/read

- 参数必须为对象且 `uri` 为非空字符串；否则 `RPC_INVALID_PARAMS`。
- URI 合法形式：
  - `opforge://knowledge/file/<filename>`：只读取 `<agent_root>/knowledge/<filename>`，filename 必须匹配 `^[A-Za-z0-9._-]+\.md$`、不以 `.` 开头、不含 `..`；返回 `{ "contents": [ { "uri": ..., "mimeType": "text/markdown", "text": <原始 UTF-8 文本> } ] }`。
  - `opforge://knowledge/<id>`：`id` 必须经 `is_valid_knowledge_id`；读取持久化知识并返回 `mimeType = "text/plain"`、`text = document.content`。
- 无法识别/不安全的 URI 返回 `RPC_RESOURCE_NOT_FOUND`（-32002）；文档或文件不存在返回 `RPC_RESOURCE_NOT_FOUND`；读取/解析/内部故障返回 `RPC_INTERNAL_ERROR`；非法 URI 语法（缺少前缀）返回 `RPC_RESOURCE_NOT_FOUND`。
- 不得通过 URI 路径穿越读取 `knowledge/` 之外的文件。

### R4 prompts/list 与 prompts/get

- `prompts/list` 无需参数或对象；非对象返回 `RPC_INVALID_PARAMS`；返回 `{ "prompts": [ { "name": "opforge-skill", "title": ..., "description": ... }, { "name": "opforge-rules", ... } ] }`（顺序固定：skill、rules）。
- `prompts/get` 参数必须为对象且 `name` 为非空字符串；`arguments` 可省略或为空对象，非对象或非空对象返回 `RPC_INVALID_PARAMS`（本版本提示词不接受参数）。
- `opforge-skill` 读取 `<agent_root>/skills/opforge/SKILL.md`；`opforge-rules` 读取 `<agent_root>/skills/opforge/rules.md`；返回 `{ "description": ..., "messages": [ { "role": "user", "content": { "type": "text", "text": <文件原始内容> } } ] }`。
- 未知 prompt 返回 `RPC_INVALID_PARAMS`；缺少提示词文件返回 `RPC_INTERNAL_ERROR`；未知/非法 `arguments` 不执行任何文件读取。

### R5 Agent 根目录解析与交付一致性

- `resolve_agent_root`：优先环境变量 `OPFORGE_AGENT_ROOT`（trim 后非空），否则 `@env.current_dir()`；均以原始字符串参与 `skills/opforge/...` 与 `knowledge/...` 相对路径拼接，不解析任意 URI。
- `skills/opforge/mcp.json` 增加 `cwd` 与 `env.OPFORGE_AGENT_ROOT` 示例，说明替换为仓库绝对路径。
- `skills/opforge/rules.md` R5、`skills/opforge/SKILL.md`、`knowledge/mcp-tools.md`、`knowledge/agent-rules.md`、`docs/agent.md`、`docs/mcp.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`docs/quality/sprint-0.6.1.md`、`sprints-0.6/sprint-0.6.1.md`、`roadmap-0.6.md` 同步 0.6.1 与新的能力/边界；不再声明不支持 Resources/Prompts。
- 版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 为 `0.6.1`，`cmd/main/main_wbtest.mbt` CLI 前缀为 `opforge 0.6.`；`moon info && moon fmt` 后 `.mbti` 仅 additive。

### R6 兼容与不变量

- 既有 13 个 MCP 工具定义、参数与返回语义不变；`tools/list` 仍 13 个；`ping`、通知、`initialize` 协议版本协商（`2025-06-18`/`2025-03-26`/`2024-11-05`）保持兼容。
- MCP stdout 仍只输出 JSON-RPC 响应；诊断走 stderr。
- 不改 `SCHEMA_VERSION="1.0"`、知识文件 schema 与数据目录布局。

### R7 验证与质量门禁

- 新增测试：MCP 白盒测试覆盖 capabilities、resources/list（持久化+随包+排序+空目录+非法参数）、resources/read（两类 URI、内容、缺失/非法/遍历/缺参数）、prompts/list（顺序+非法参数）、prompts/get（两类提示词、空参数、未知 prompt、非空参数、非对象参数、缺失文件）、`resolve_agent_root`。
- e2e MCP stdio 段增加 resources/list、resources/read（持久化与随包）、prompts/list、prompts/get、缺失资源 -32002 与未知 prompt -32602 断言。
- 质量门禁：`moon check --deny-warn --target all`、`moon test --deny-warn --target all` 全绿；业务覆盖率不低于 v0.6.0 基线 `6202/7161 = 86.61%`（不降低阈值）；复杂度 `violations=0`；cΔ self-test/WORKTREE 通过（阈值 80%）；e2e exit 0；针对新增逻辑的定向变异全部 KILLED（或逐条说明）；CSIV doctor/设计过程台账/复盘/度量按规执行。
- 不修改既有验收阈值、不删既有测试、不伪造度量数据。

## 验收（AC）

- AC1：`initialize` 声明 tools/resources/prompts 三类能力，四个新方法可被 dispatch（含错误码映射）。
- AC2：`resources/list` 同时列出持久化知识与随包知识文档，字段/排序/MIME 正确；空知识目录可用。
- AC3：`resources/read` 可读取两类资源原文并返回标准 `contents`；缺参数、非法 URI、路径穿越、缺失资源分别返回规定错误码。
- AC4：`prompts/list` 列出 `opforge-skill` 与 `opforge-rules`；`prompts/get` 返回对应文件原文的 MCP 消息；参数/未知/缺失文件错误符合规定。
- AC5：`OPFORGE_AGENT_ROOT` 覆盖与 cwd 回退有效；`mcp.json`、Skill/Rules/知识库/文档全部同步，无“不支持 Resources/Prompts”残留。
- AC6：既有 13 工具与协议行为零回归，e2e 全流程通过。
- AC7：测试/覆盖率/复杂度/cΔ/定向变异全部达标，版本 0.6.1 四处一致，发布产物可追溯。

## 非目标

- MCP Resources 订阅/变更通知（`resources/subscribe`、`notifications/resources/updated`）与分页 cursor。
- `resources/templates/list`、二进制资源/Blob、HTTP/SSE 传输。
- Prompts 参数化模板（如注入流水线/算子参数）、Prompts 生成式采样。
- 知识库 REST/CLI 管理入口（0.6.2）、LLM/Embedding（0.6.3）。