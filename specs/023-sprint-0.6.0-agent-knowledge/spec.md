# Sprint 23（v0.6.0）：Agent 知识库与 RAG 检索底座

## 目标

为 OpForge 交付 Agent 可直接使用的能力包：**知识库 + 本地 RAG 检索 + MCP 知识工具 + Skill + Rules + 随包知识文档**。外部 Agent 通过 MCP 即可完成“知识入库 → 检索 → 带引用片段”的闭环，并可按 `skills/opforge/SKILL.md` 与 `rules.md` 驱动 OpForge 算子和流水线。

## 范围

### In scope

- `shared/knowledge.mbt`：知识文档/分块/检索请求与结果模型；分块、分词、排序纯函数；输入校验。
- `runtime/knowledge_store.mbt`：`<data_dir>/knowledge/<id>.json` 持久化（`schema_version="1.0"`、数据目录锁、临时文件+重命名）；入库（缺省 ID 自动生成、同 ID 更新）、列表、读取、检索。
- `mcp`：新增 `knowledge_ingest`、`knowledge_search`、`knowledge_list`、`knowledge_get` 四个工具及 JSON Schema；既有 9 个工具语义不变。
- `skills/opforge/`：Agent Skill 入口（`SKILL.md`）、硬规则（`rules.md`）、MCP 配置示例（`mcp.json`）。
- `knowledge/`：随仓库交付的 OpForge Agent 知识库 Markdown 文档。
- 文档与版本：`docs/agent.md`、`docs/mcp.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md`、`docs/design-process-overview.md` 同步；版本升至 `0.6.0`。

### Out of scope

- 向量数据库、外部 Embedding 服务与 C FFI；本 Sprint 采用纯 MoonBit 本地词法检索。
- MCP Resources/Prompts/Sampling、HTTP/SSE 传输（后续 0.6.x）。
- 知识库 REST API/CLI 子命令与 Web 控制台页面（后续 0.6.x）。
- 外部 LLM 调用或自动生成自然语言答案；RAG 只返回排序片段与引用证据。

## 验收标准

- **AC1 模型与纯函数**：`shared` 提供 `KnowledgeDocument`、`KnowledgeIngestRequest`、`KnowledgeSearchHit`、`KnowledgeSearchResult`；`split_knowledge_chunks` 按段落/长度分块；`search_knowledge_documents` 对标题/标签/正文做确定性排序并返回 snippet。
- **AC2 校验**：非法知识 ID、空标题、空正文、超长标题/正文/标签、空白查询返回 `VALIDATION_ERROR`；合法请求构建文档并计算 `chunk_count`。
- **AC3 持久化**：`ingest_knowledge_document` 写入 `knowledge/<id>.json`，缺省 ID 自动生成且不覆盖已有文档；同 ID 重入库保留 `created_at_ms` 并更新 `updated_at_ms`；列表/读取/检索读回一致；损坏文件显式报错。
- **AC4 MCP 工具**：`tools/list` 从 9 个增至 13 个，新增四个知识工具，参数拒绝未知字段且非法参数/非法 ID 返回结构化 `isError`；`knowledge_ingest → knowledge_search → knowledge_list → knowledge_get` 经 JSON-RPC 往返成功。
- **AC5 Skill/Rules/知识库交付**：`skills/opforge/SKILL.md`、`rules.md`、`mcp.json` 与 `knowledge/*.md` 存在且与 MCP 工具名/参数一致；`docs/agent.md` 给出接入步骤。
- **AC6 兼容与版本**：既有 MCP 9 工具、`SCHEMA_VERSION="1.0"`、算子/流水线/运行行为零回归；版本四处一致为 `0.6.0`，`.mbti` 仅 additive。
- **AC7 质量门禁**：native/wasm/wasm-gc/js 全绿；覆盖率不低于 0.5.0 基线（86.20%）；复杂度违规 0；e2e exit 0；新增逻辑具备定向变异证据。