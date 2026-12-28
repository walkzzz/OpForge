# OpForge Agent 能力交付（v0.6.2）

OpForge 0.6.2 在 0.6.0/0.6.1 的基础上补齐 Agent 工作流与网关对齐：**MCP + Skills + Rules + 知识库 + 本地 RAG + MCP Resources/Prompts + 目标驱动流水线草案建议 + 知识库 REST/CLI 管理入口**。Agent 可通过 MCP stdio 或 HTTP/CLI 使用同一套算子、流水线、知识检索与建议能力，不需要额外模型密钥或外部服务。

## 交付物

| 目录/文件 | 作用 |
| --- | --- |
| `skills/opforge/SKILL.md` | Agent Skill 入口：适用场景、工具面、资源/提示词、标准工作流与失败处理 |
| `skills/opforge/rules.md` | Agent 硬规则：工具真实优先、引用可追溯、先校验后运行、隐私与能力边界 |
| `skills/opforge/mcp.json` | MCP 客户端配置示例（替换绝对路径、`cwd` 与数据目录） |
| `knowledge/*.md` | 随仓库交付的知识库语料（概览、MCP 工具、算子/流水线、规则），同时作为 MCP Resources 暴露 |
| `mcp/` | MCP stdio 服务：14 个工具（含 `suggest_pipeline`） + `resources/list|read` + `prompts/list|get` |
| `shared/knowledge.mbt` | 知识文档模型、分块、分词、排序与 snippet 纯函数 |
| `shared/workflow.mbt` | 目标匹配、组合/RAG 证据聚合与确定性流水线草案纯函数 |
| `runtime/knowledge_store.mbt` | 知识库持久化与检索（`<data_dir>/knowledge/<id>.json`） |
| `runtime/workflow.mbt` | 活跃算子/已保存流水线/RAG 证据编排，供 HTTP 与 MCP 共用 |
| `roadmap-0.6.md` | 0.6.x Agent 能力路线（0.6.2 工作流与 REST/CLI、0.6.3 可选 LLM/混合检索） |

## 接入步骤

1. 构建：`moon build mcp --target native`，产物为 `_build/native/debug/build/mcp/mcp.exe`（Windows）或 `_build/native/debug/build/mcp/mcp`。
2. 配置：复制 `skills/opforge/mcp.json` 到客户端配置，修改 `command` 绝对路径、`cwd`、`OPFORGE_AGENT_ROOT` 与 `--data-dir` 数据目录。
3. 启动后调用 `initialize`，确认 `capabilities` 同时包含 `tools`、`resources`、`prompts`；调用 `tools/list` 应看到 14 个工具，调用 `resources/list` 与 `prompts/list` 应看到知识资源与 `opforge-skill`/`opforge-rules`。
4. 把 `knowledge/` 下文档通过 `knowledge_ingest` 入库（可批量导入并自定义 `source` 与 `tags`），再用 `knowledge_search` 检索；随包 `knowledge/*.md` 无需入库即可通过 `resources/read` 读取。HTTP 后端与 CLI 也提供等价的 `/api/v1/knowledge` 与 `opforge knowledge ...` 管理入口。
5. Agent 可直接 `prompts/get` 获取 Skill/Rules 原文作为会话约束，或用 `resources/read` 读取持久化知识全文。
6. 需要从自然语言目标起草流水线时调用 `suggest_pipeline`（或 `pipeline suggest` / `POST /api/v1/pipelines/suggest`），检查返回证据后把 `pipeline` 先校验再运行。

## 工作流建议与网关对齐（0.6.2）

- `suggest_pipeline` / `POST /api/v1/pipelines/suggest`：输入 `target`（1..500 字符）与可选 `pipeline_id`、`name`、`max_operators`（1..4）、`max_evidence`（1..20），返回 `PipelineSuggestion`。同一运行时实现保证 HTTP 与 MCP `data` 逐字段一致。
- 证据链：`operator_evidence`（活跃算子分词匹配分与命中词）、`composition_evidence`（已保存流水线组合挖掘，仅保留全活跃且相关组合并标注 `selected`）、`knowledge_evidence`（本地 RAG 命中片段）；`warnings` 明示缺失证据。
- 草案生成：按选中组合或最高分单算子生成 step（`step_1...`），为必填无默认参数合成合法值；草案 `pipeline` 不自动保存，可原样 `validate_pipeline` / `run_pipeline`。
- 知识库 REST/CLI：`GET/POST /api/v1/knowledge`、`POST /api/v1/knowledge/search`、`GET /api/v1/knowledge/{id}` 与 `opforge knowledge ingest|search|list|get`，与 MCP 四个知识工具共用 `@runtime` 实现。

## MCP Resources 与 Prompts（0.6.1）

- **能力声明**：`initialize.capabilities.resources = { subscribe: false, listChanged: false }`，`initialize.capabilities.prompts = { listChanged: false }`；未实现订阅通知与分页。
- **Resources**：
  - `opforge://knowledge/<id>`：持久化知识文档，`mimeType = "text/plain"`，返回 `content` 原文；仅接受合法知识 ID。
  - `opforge://knowledge/file/<filename>`：随包 `knowledge/*.md`，`mimeType = "text/markdown"`；仅接受扁平安全 Markdown 文件名，拒绝 `..`、子目录与其它路径。
  - `resources/list` 先列持久化文档（按 id 升序），再列随包文档（按文件名升序）；`resources/read` 返回 `{contents:[{uri,mimeType,text}]}`。
- **Prompts**：
  - `opforge-skill` → `<agent_root>/skills/opforge/SKILL.md`
  - `opforge-rules` → `<agent_root>/skills/opforge/rules.md`
  - `prompts/get` 返回 `{description, messages:[{role:"user", content:{type:"text", text}}]}`；本版本提示词不接受 `arguments`（省略或 `{}`）。
- **Agent 根目录**：优先 `OPFORGE_AGENT_ROOT`（trim 后非空），否则当前工作目录；根目录下需存在 `skills/opforge/` 与 `knowledge/`。标准 MCP 客户端可通过配置 `cwd` 或 `env.OPFORGE_AGENT_ROOT` 指向 OpForge 仓库根。
- **错误码**：`resources/read` 缺 `uri`/参数非对象 → `-32602`；未知 URI、缺失资源、非法文件名/ID、路径穿越 → `-32002`；读取/解析内部故障与缺失提示词文件 → `-32603`；`prompts/get` 未知名称、非空/非法 `arguments` → `-32602`。

## RAG 检索说明

- **分块**：按空行/换行分段，目标块长 480 字符；超长行硬切分，片段上限 240 字符并附 `...`。
- **分词**：英文数字转小写按词切分；中文按单字与相邻二元组切分。
- **打分**：正文命中每次 +1.0（重复命中 +0.25），标题命中 +2.0（重复 +0.5），标签命中 +1.5（重复 +0.25）；按分数降序、`document_id`/`chunk_index` 升序决胜，确定性可复现。
- **结果**：`knowledge_search` 返回 `query`、`hits[]`、`total_documents`、`total_chunks`；每条 hit 带 `document_id`、`title`、`source`、`chunk_index`、`score`、`snippet`。
- **边界**：纯本地词法检索，不使用 Embedding/向量库/LLM，离线可用；语义召回有限，后续 0.6.3 可扩展混合检索。

## 校验与错误

- 知识 ID：1..128 字符，仅 `[A-Za-z0-9._-]`，不以 `.` 开头，不含 `..`。
- 标题 1..200 字符；正文 1..200000 字符；来源 ≤500 字符；标签最多 20 个、每个 1..64 字符。
- 查询非空且 ≤1000 字符；`limit` 取 1..20，默认 5。
- 非法输入返回 `VALIDATION_ERROR`；不存在返回 `NOT_FOUND`；损坏文件返回 `INTERNAL_ERROR`。

## 当前边界

- 知识管理入口已对齐 REST/CLI/MCP（0.6.2），但仍无删除接口、列表分页或后台索引；建议器只使用本地词法与已保存流水线证据，不调用 LLM，草案不自动落盘。
- 仅 MCP stdio；Resources 不支持 `subscribe`/`listChanged` 通知与分页 cursor，Prompts 不支持参数化模板与 Sampling/Elicitation；HTTP/SSE 与 LLM 对话运行时仍不在本版本范围。
- `resources/list` 每次扫描 `<agent_root>/knowledge/` 与 `<data_dir>/knowledge/`，无缓存；`OPFORGE_AGENT_ROOT`/`cwd` 不正确时随包资源与提示词不可用（持久化知识资源仍可用）。
- 知识库与既有 `SCHEMA_VERSION="1.0"` 数据共用数据目录但存放于独立子目录；升级不影响旧算子、流水线与运行数据，不改变知识 `schema_version="1.0"`。