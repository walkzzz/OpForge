# OpForge 概览：算子、流水线与 Agent 能力

OpForge 是纯 MoonBit 的通用数据处理算子与流水线编排平台，提供算子注册表、参数 Schema、流水线校验与执行、异步运行记录、日志读取、取消、远程 Worker 租约、模板生成算子与 MCP stdio 服务。

## 核心概念

- **算子（Operator）**：带 id、版本、分类、模态、标签、参数 Schema 与运行时的执行单元；运行时支持内置、进程、Python 模块等。
- **流水线（Pipeline）**：由步骤（`StepSpec`）、边（`edges`）与数据引用（`DataRef`）组成；`linear` 构造单链流水线。
- **运行（Run）**：异步提交后返回 `run_id`，通过状态轮询与日志读取观察终态；支持取消、超时、重试与并行步骤。
- **模板生成算子**：`text.affix`、`text.case`、`text.repeat`、`text.replace`；v0.5.0 起支持可选 `output_name`（默认 `output.txt`），可让两个生成算子以不同输出名直接串联。
- **MCP 服务**：通过 stdio 暴露能力给外部 Agent；v0.6.0 起包含 9 个平台工具与知识库工具，v0.6.1 起追加 `resources/list|read`（知识资源）与 `prompts/list|get`（Skill/Rules 提示词），v0.6.2 起追加 `suggest_pipeline` 并把知识库管理对齐到 REST/CLI，v0.6.3 起追加 `knowledge_answer` 与 `knowledge_hybrid_search`，v0.7.0 起知识库支持分页/标签过滤与 `knowledge_delete`，v0.7.1 起支持 `knowledge_batch_delete` 与 `knowledge_stats`，v0.7.2 起支持 `knowledge_export` 与 `knowledge_import`，v0.7.3 起支持 `knowledge_purge`（共 22 个工具）。

## Agent 能力包（v0.7.3）

- **Skill**：`skills/opforge/SKILL.md` 描述何时以及如何调用 MCP 工具、资源与提示词。
- **Rules**：`skills/opforge/rules.md` 定义工具真实优先、引用可追溯、先校验后运行、数据隐私与能力边界。
- **知识库**：`knowledge/*.md` 是随仓库交付的语料；运行时通过 `knowledge_ingest` 写入数据目录，并可作为 MCP Resources 读取。
- **RAG**：`knowledge_search` 对分块后的文档做本地词法排序并返回 `document_id`、`chunk_index`、`source`、`score` 与 `snippet`；`knowledge_hybrid_search` 叠加确定性本地 hashed embedding 相似度（`alpha` 可调，`0` 为纯词法）。
- **Grounded answer（v0.6.3）**：`knowledge_answer` / `POST /api/v1/knowledge/answer` / `opforge knowledge answer` 返回带引用的回答；默认 `provider=local-extractive`，仅显式配置 OpenAI-compatible 环境变量时调用外部 LLM。
- **知识库治理（v0.7.0）**：`knowledge_list` 可选 `page`/`page_size`/`tag` 返回 `KnowledgeListPage`，REST `GET /api/v1/knowledge/page` 与 CLI `knowledge list --page/--page-size/--tag` 等价；`knowledge_delete` / `DELETE /api/v1/knowledge/{id}` / `opforge knowledge delete <id>` 删除文档并返回被删内容，缺失返回 `NOT_FOUND`；删除后不会再出现在检索、回答引用与 Resources 中。
- **批量删除与统计（v0.7.1）**：`knowledge_batch_delete` / `POST /api/v1/knowledge/batch-delete` / `opforge knowledge batch-delete --ids a,b` 在单次锁内按请求顺序删除 1..100 个唯一合法 id，返回 `deleted_documents`/`missing_ids`/`deleted_count`/`missing_count`，部分缺失仍成功；`knowledge_stats` / `GET /api/v1/knowledge/stats` / `opforge knowledge stats` 返回文档数、分块总数、去重标签数及按 tag 升序的每标签文档计数（同文档重复 tag 只计一次）。
- **导出与导入（v0.7.2）**：`knowledge_export` / `GET /api/v1/knowledge/export[?tag=]` / `opforge knowledge export [--tag]` 按 id 升序导出可移植文档包（`bundle_version="1.0"`、`document_count`、`documents`；可选 tag 精确过滤）；`knowledge_import` / `POST /api/v1/knowledge/import` / `opforge knowledge import --file [--overwrite]` 先整包校验（1..100 篇、包内 id 唯一、版本/计数/字段/`chunk_count`/时间戳），失败零写入；校验后单次锁内按包顺序导入，已有 id 默认跳过，`overwrite=true` 原子覆盖；返回 `imported_documents`/`skipped_existing_ids`/`imported_count`/`skipped_count`。
- **清理与清空（v0.7.3）**：`knowledge_purge` / `POST /api/v1/knowledge/purge` / `opforge knowledge purge [--tag] [--dry-run] [--confirm]` 按 tag 精确过滤或清空全部可读文档；`dry_run=true` 只预览命中 id、不写盘不加锁，实际删除必须 `confirm=true`；扫描跳过损坏 `.json` 并计入 `skipped_corrupt_count`（损坏文件保留），实际清理在单次数据目录锁内执行；返回 `KnowledgePurgeResult {dry_run,tag?,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}`。
- **MCP**：22 个工具 + `resources/list|read` + `prompts/list|get`；持久化资源 URI 为 `opforge://knowledge/<id>`，随包资源 URI 为 `opforge://knowledge/file/<filename>`。
- **工作流建议（v0.6.2）**：`suggest_pipeline`（MCP）、`POST /api/v1/pipelines/suggest`、`opforge pipeline suggest` 共用同一实现，把目标文本与活跃算子、组合挖掘及 RAG 证据合成为未保存的草案流水线；HTTP 与 MCP 行为一致。

## 数据目录

- 算子/流水线/运行数据位于数据目录下各自子目录；知识文档位于 `<data_dir>/knowledge/<id>.json`，`schema_version` 为 `"1.0"`。
- 建议同一时间只有一个写入进程操作同一数据目录；写入通过数据目录锁与原子替换完成。

## 能力边界

- MCP 当前仅支持 stdio；Resources 不支持订阅通知与分页，Prompts 仅提供 `opforge-skill`/`opforge-rules` 且不接受参数；不支持 Sampling/Elicitation 或 HTTP/SSE。
- RAG 默认是本地词法检索，混合检索叠加确定性 hashed embedding 而非语义模型；不使用外部 Embedding 服务或向量数据库，结果可离线复现但语义召回有限。
- 外部 LLM 适配器仅支持显式配置的 OpenAI-compatible `/chat/completions` 非流式端点；未配置时不发起外部请求。
- 知识库提供分页/标签过滤、单条删除、批量删除（1..100）、文档/分块/标签统计、可移植导出/导入（1..100 篇整包校验、跳过/覆盖）与按标签清理/清空（dry-run 预览 + 显式 confirm，损坏文件保留并计数），但无回收站/恢复、更新历史、全文过滤、配额管理、压缩/加密导出、多文件分片或后台索引缓存。
- 知识库为平台级语料，不替代用户私有数据；不要把密钥或敏感信息写入知识库。