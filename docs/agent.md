# OpForge Agent 能力交付（v0.7.3）

OpForge 0.7.3 在 0.6.x 基础上新增知识库生命周期治理、批量治理、可移植导出/导入与安全清理：**MCP + Skills + Rules + 知识库 + 本地 RAG + MCP Resources/Prompts + 目标驱动流水线草案建议 + 知识库 REST/CLI 管理入口 + grounded answer + 混合检索 + 分页/标签过滤 + 单条/批量删除 + 文档/分块/标签统计 + 导出/导入 + 按标签清理/清空**。Agent 可通过 MCP stdio 或 HTTP/CLI 使用同一套算子、流水线、知识检索与建议能力；默认不需要额外模型密钥或外部服务，外部 LLM 适配器仅在显式配置时启用。

## 交付物

| 目录/文件 | 作用 |
| --- | --- |
| `skills/opforge/SKILL.md` | Agent Skill 入口：适用场景、工具面、资源/提示词、标准工作流与失败处理 |
| `skills/opforge/rules.md` | Agent 硬规则：工具真实优先、引用可追溯、先校验后运行、隐私与能力边界 |
| `skills/opforge/mcp.json` | MCP 客户端配置示例（替换绝对路径、`cwd` 与数据目录） |
| `knowledge/*.md` | 随仓库交付的知识库语料（概览、MCP 工具、算子/流水线、规则），同时作为 MCP Resources 暴露 |
| `mcp/` | MCP stdio 服务：22 个工具（含 `suggest_pipeline`、`knowledge_answer`、`knowledge_hybrid_search`、`knowledge_batch_delete`、`knowledge_stats`、`knowledge_export`、`knowledge_import`、`knowledge_purge`） + `resources/list|read` + `prompts/list|get` |
| `shared/knowledge.mbt` | 知识文档模型、列表分页/标签过滤、批量删除校验、统计汇总、导出包构造与整包导入校验、分块、分词、排序、snippet 与混合检索纯函数 |
| `shared/model.mbt` | grounded answer/混合检索请求模型、确定性本地 hashing embedding、相似度、抽取式回答与引用上下文 |
| `shared/workflow.mbt` | 目标匹配、组合/RAG 证据聚合与确定性流水线草案纯函数 |
| `runtime/knowledge_store.mbt` | 知识库持久化、分页读取、锁内单条/批量删除、导出与单次锁内导入、统计与词法检索（`<data_dir>/knowledge/<id>.json`） |
| `runtime/knowledge_model.mbt` | 可选 OpenAI-compatible LLM 适配、本地回退、grounded answer 与混合检索编排 |
| `runtime/workflow.mbt` | 活跃算子/已保存流水线/RAG 证据编排，供 HTTP 与 MCP 共用 |
| `roadmap-0.6.md` | 0.6.x Agent 能力路线（0.6.2 工作流与 REST/CLI、0.6.3 可选 LLM/混合检索） |
| `roadmap-0.7.md` | 0.7.x 知识库治理与 Agent 运维路线（0.7.0 分页/标签过滤/删除，0.7.1 批量删除/统计，0.7.2 导出/导入，0.7.3 按标签清理/清空） |

## 接入步骤

1. 构建：`moon build mcp --target native`，产物为 `_build/native/debug/build/mcp/mcp.exe`（Windows）或 `_build/native/debug/build/mcp/mcp`。
2. 配置：复制 `skills/opforge/mcp.json` 到客户端配置，修改 `command` 绝对路径、`cwd`、`OPFORGE_AGENT_ROOT` 与 `--data-dir` 数据目录。
3. 启动后调用 `initialize`，确认 `capabilities` 同时包含 `tools`、`resources`、`prompts`；调用 `tools/list` 应看到 22 个工具，调用 `resources/list` 与 `prompts/list` 应看到知识资源与 `opforge-skill`/`opforge-rules`。
4. 把 `knowledge/` 下文档通过 `knowledge_ingest` 入库（可批量导入并自定义 `source` 与 `tags`），再用 `knowledge_search` 检索；需要引用回答时调用 `knowledge_answer`，需要词法+本地 embedding 融合召回时调用 `knowledge_hybrid_search`。随包 `knowledge/*.md` 无需入库即可通过 `resources/read` 读取。HTTP 后端与 CLI 也提供等价的 `/api/v1/knowledge` 与 `opforge knowledge ...` 管理入口。
5. Agent 可直接 `prompts/get` 获取 Skill/Rules 原文作为会话约束，或用 `resources/read` 读取持久化知识全文。
6. 需要从自然语言目标起草流水线时调用 `suggest_pipeline`（或 `pipeline suggest` / `POST /api/v1/pipelines/suggest`），检查返回证据后把 `pipeline` 先校验再运行。
7. 需要生成式回答时显式配置 `OPFORGE_LLM_PROVIDER=openai-compatible`、`OPFORGE_LLM_BASE_URL`、`OPFORGE_LLM_MODEL`（可选 `OPFORGE_LLM_API_KEY`）；不配置则 `knowledge_answer` 自动返回本地抽取式答案。

## 知识库生命周期治理（0.7.0）

- **分页与标签过滤**：`knowledge_list` 可选 `page`（1..100000，默认 1）、`page_size`（1..100，默认 20）、`tag`（精确匹配文档 tags，1..64 字符）；无参数保持旧数组，带任一参数返回 `KnowledgeListPage {documents,total,page,page_size,has_more}`。REST 使用 `GET /api/v1/knowledge/page?page=&page_size=&tag=`，CLI 使用 `opforge knowledge list --page N --page-size N --tag T`；无选项的 CLI `knowledge list` 继续调用旧端点和旧格式。`page` 为知识路由保留字。
- **删除**：`knowledge_delete` / `DELETE /api/v1/knowledge/{id}` / `opforge knowledge delete <id>` 在数据目录锁内删除 `knowledge/<id>.json` 并返回被删 `KnowledgeDocument`；缺失返回 `NOT_FOUND`，非法 id 返回 `VALIDATION_ERROR`。删除后文档从列表、分页、词法/混合检索、grounded answer 引用与 MCP Resource `opforge://knowledge/<id>` 中一致消失；已保存流水线/运行记录不回溯修改。
- **兼容性**：旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、既有 6 个知识工具与 9 个平台工具保持不变；0.7.0 时工具面 17（9 平台 + 7 知识 + `suggest_pipeline`），0.7.1 扩展为 19，0.7.2 扩展为 21，0.7.3 扩展为 22，`SCHEMA_VERSION="1.0"` 不变。

## 知识库批量删除与统计（0.7.1）

- **批量删除**：`knowledge_batch_delete(ids)` / `POST /api/v1/knowledge/batch-delete` / `opforge knowledge batch-delete --ids id1,id2`。`ids` 为 1..100 个唯一合法知识 id；空、超限、重复或非法 id 返回 `VALIDATION_ERROR` 且不删除任何文档；请求在单次数据目录锁内按请求顺序处理，返回 `KnowledgeBatchDeleteResult {deleted_documents,missing_ids,deleted_count,missing_count}`，缺失 id 只记入 `missing_ids`，部分缺失视为成功且不回滚已删项。CLI 对 `--ids` 按逗号拆分并 trim 各段，空段报错；人类输出首行 `deleted: X missing: Y`，随后被删文档摘要与 `missing: <id>` 行。
- **统计**：`knowledge_stats` / `GET /api/v1/knowledge/stats` / `opforge knowledge stats`。复用列表读取（损坏文档跳过），返回 `KnowledgeStats {document_count,chunk_count,tag_count,tags}`；`tags[]` 为 `{tag,document_count}`，同一文档内重复 tag 只计一次，按 tag 字典序升序。CLI 人类输出首行 `documents: X chunks: Y tags: Z`，随后每标签一行 `tag: count`。
- **路由与工具面**：`stats`、`batch-delete` 为知识路由保留字，不作文档 id；非 GET `/stats`、非 POST `/batch-delete` 返回 `405 METHOD_NOT_ALLOWED`。MCP 工具面 17 → 19（9 平台 + 9 知识：ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats + `suggest_pipeline`），`knowledge_stats` 无参数并拒绝未知字段。
- **一致性**：批量删除后被删文档从列表/分页/词法检索/混合检索/grounded answer 引用/MCP Resources 与 stats 计数中一致消失；已保存流水线/运行记录不回溯修改；重复批删同一 id 进入 `missing_ids`。

## 知识库清理与清空（0.7.3）

- **契约**：`KnowledgePurgeRequest {tag?,dry_run?,confirm?}` → `KnowledgePurgeResult {dry_run,tag?,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}`；`tag` 复用 1..64 字符 trim 校验，省略匹配全部可读文档；`dry_run=true` 只预览不加锁不写盘；`dry_run=false` 必须 `confirm=true`，否则 `400 VALIDATION_ERROR`。
- **行为**：扫描 `knowledge/*.json`，跳过损坏条目并计数，按 id 升序返回命中；实际删除在单次数据目录锁内重新扫描并逐项删除命中可读文档，未命中与损坏文件保留；删除后 list/get/stats/search/answer/MCP Resources/导出一致移除。
- **路由与工具面**：`purge` 为知识路由保留字；非 POST `/purge` 返回 `405 METHOD_NOT_ALLOWED`；REST 非法 JSON `INVALID_JSON`、结构/校验错误 `VALIDATION_ERROR`。MCP 新增 `knowledge_purge(tag?, dry_run?, confirm?)`（工具面 21 → 22，9 平台 + 12 知识 + `suggest_pipeline`），严格参数白名单并拒绝错误类型。CLI 新增 `knowledge purge [--tag] [--dry-run] [--confirm]`，本地提前拒绝非法 tag 与未确认非 dry-run 调用；人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>` 后接 `target:`/`deleted:` 行。

## 知识库导出与导入（0.7.2）

- **导出**：`knowledge_export(tag?)` / `GET /api/v1/knowledge/export[?tag=]` / `opforge knowledge export [--tag T]`。可选 `tag` trim 后 1..64 字符精确过滤（非法/空标签 `VALIDATION_ERROR`）；复用列表读取跳过损坏文档并按 id 升序，返回 `KnowledgeExportBundle {bundle_version:"1.0",document_count,documents}`；超过 100 篇时需按 tag 分组导出。
- **导入**：`knowledge_import(bundle, overwrite?)` / `POST /api/v1/knowledge/import` / `opforge knowledge import --file <bundle.json> [--overwrite]`（本地文件兼容原始 bundle 与 `knowledge export --json` 的 `ApiResponse` 包装）。先整包校验 `bundle_version="1.0"`、`document_count==documents.length()`、文档数 1..100、包内 id 唯一且逐文档 schema/id/时间戳/title/source/tags/content 与 `chunk_count` 一致；任一失败返回 `VALIDATION_ERROR` 且不写入任何文件。校验后在单次数据目录锁内按包内顺序处理：不存在 id 原子写入并进入 `imported_documents`，已存在且 `overwrite=false`（缺省）进入 `skipped_existing_ids`，`overwrite=true` 原子覆盖并进入 `imported_documents`；返回 `KnowledgeImportResult {imported_documents,skipped_existing_ids,imported_count,skipped_count}`。
- **路由与工具面**：`export`、`import` 为知识路由保留字，不作文档 id；非 GET `/export`、非 POST `/import` 返回 `405 METHOD_NOT_ALLOWED`；REST 空 `tag=`、非法 JSON（`INVALID_JSON`）与坏文档包均按错误码拒绝。MCP 工具面 19 → 21（9 平台 + 11 知识：ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats/export/import + `suggest_pipeline`）。CLI 人类输出：导包首行 `knowledge export: documents=X bundle_version=1.0` + `document: <id> <title>` 行；导入首行 `imported: X skipped: Y` + `imported:`/`skipped:` 行；`--json` 原样输出 API JSON。
- **一致性**：导入文档在 `list/page/get/stats/search` 与 MCP Resources 中可见；跳过模式保持已有同 id 文档逐字段不变，覆盖模式恢复为包内文档；已保存流水线/运行记录不回溯修改。

## 可选模型适配与混合检索（0.6.3）

- **grounded answer**：`knowledge_answer` / `POST /api/v1/knowledge/answer` / `opforge knowledge answer <question>`，输入 `question`（1..1000 字符）与可选 `limit`（1..20，默认 5），返回 `question`、`answer`、`provider`、`model`、`citations[]`、`warnings[]`。无命中时返回固定本地回答与 `warnings`；未配置外部 LLM 时返回 `provider="local-extractive"` 与抽取式引用回答。
- **外部适配器（显式启用）**：仅当 `OPFORGE_LLM_PROVIDER=openai-compatible` 时读取 `OPFORGE_LLM_BASE_URL`（需 `http://` 或 `https://`）、`OPFORGE_LLM_MODEL` 与可选 `OPFORGE_LLM_API_KEY`，向 `<base_url>/chat/completions` 发送 system/user 消息（温度 0、max_tokens 512），从 `choices[0].message.content` 取回答。未知 provider、缺失配置或请求/响应错误返回结构化错误，不静默降级。
- **混合检索**：`knowledge_hybrid_search` / `POST /api/v1/knowledge/hybrid-search` / `opforge knowledge hybrid-search <query> [--limit N] [--alpha A]`，`alpha` 取 0..1（默认 0.5）；融合分 = 词法分 + `alpha * 4.0 * dense`，其中 dense 为确定性 64 维 hashed embedding 的余弦归一相似度（词 token 权重 1.0 + ASCII 长度≥4 的 3-gram 权重 0.5）。`alpha=0` 退化为纯词法；原 `knowledge_search` 保持不变。
- **一致性**：REST、MCP 与 CLI 共用 `@runtime.answer_knowledge_question` / `@runtime.search_knowledge_hybrid`，e2e 校验 HTTP 与 MCP 返回 `data` 逐字段一致。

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
- **边界**：`knowledge_search` 保持纯本地词法检索，离线可用；0.6.3 提供独立的 `knowledge_hybrid_search` 叠加确定性 hashed embedding 相似度，仍不使用外部 Embedding 服务或向量库；grounded answer 在未显式配置 LLM 时只做抽取式引用，不做生成式推理。

## 校验与错误

- 知识 ID：1..128 字符，仅 `[A-Za-z0-9._-]`，不以 `.` 开头，不含 `..`；批量删除 `ids` 长度 1..100 且必须唯一（不做 trim）；分页 `page` 1..100000、`page_size` 1..100、`tag` 1..64 字符（精确过滤）；导出 `tag` 可省略，存在时 trim 后 1..64 字符；导入文档包 1..100 篇且包内 id 唯一。
- 标题 1..200 字符；正文 1..200000 字符；来源 ≤500 字符；标签最多 20 个、每个 1..64 字符。
- 查询/question 非空且 ≤1000 字符；`limit` 取 1..20，默认 5；混合检索 `alpha` 取 0..1，默认 0.5。
- 非法输入返回 `VALIDATION_ERROR`；不存在返回 `NOT_FOUND`；损坏文件返回 `INTERNAL_ERROR`。

## 当前边界

- 知识管理入口已对齐 REST/CLI/MCP（0.6.2），grounded answer 与混合检索已接入 REST/MCP/CLI（0.6.3），分页/标签过滤与单条删除已接入 REST/MCP/CLI（0.7.0），批量删除（1..100）与文档/分块/标签统计已接入 REST/MCP/CLI（0.7.1），导出/导入（整包校验、跳过/覆盖）已接入 REST/MCP/CLI（0.7.2），按标签清理/清空（dry-run 预览 + 显式 confirm + 损坏跳过计数）已接入 REST/MCP/CLI（0.7.3）；仍无回收站/恢复、更新历史、全文过滤、配额管理、压缩/加密导出、多文件分片或后台索引缓存；建议器只使用本地词法与已保存流水线证据，不调用 LLM，草案不自动落盘。
- 外部 LLM 适配仅支持显式配置的 OpenAI-compatible `/chat/completions` HTTP 端点，无流式、工具调用、重试与多 Provider SDK；本地 embedding 为确定性 hashed 特征而非语义模型，无向量索引/ANN。
- 仅 MCP stdio；Resources 不支持 `subscribe`/`listChanged` 通知与分页 cursor，Prompts 不支持参数化模板与 Sampling/Elicitation；HTTP/SSE 与 LLM 对话运行时仍不在本版本范围。
- `resources/list` 每次扫描 `<agent_root>/knowledge/` 与 `<data_dir>/knowledge/`，无缓存；`OPFORGE_AGENT_ROOT`/`cwd` 不正确时随包资源与提示词不可用（持久化知识资源仍可用）。
- 知识库与既有 `SCHEMA_VERSION="1.0"` 数据共用数据目录但存放于独立子目录；升级不影响旧算子、流水线与运行数据，不改变知识 `schema_version="1.0"`。