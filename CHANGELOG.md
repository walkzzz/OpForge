# Changelog

本文件记录 opforge 的所有重要变更，格式遵循 Keep a Changelog，版本号遵循迭代计划（0.1.x 见 [roadmap.md](roadmap.md)，0.2.x 见 [roadmap-0.2.md](roadmap-0.2.md)，0.3.x 见 [roadmap-0.3.md](roadmap-0.3.md)，0.4.x 见 [roadmap-0.4.md](roadmap-0.4.md)，0.5.x 见 [roadmap-0.5.md](roadmap-0.5.md)，0.6.x 见 [roadmap-0.6.md](roadmap-0.6.md)，0.7.x 见 [roadmap-0.7.md](roadmap-0.7.md)）。

## [Unreleased]

### Planned

- 0.7.x 后续候选：见 `roadmap-0.7.md`
- 0.5.x 后续候选：流水线级输出重命名/自动改名、更多算子模板等（未承诺），见 `roadmap-0.5.md`
- 远程 Worker 鉴权/TLS、真实远程调度等（未承诺），见 `roadmap-0.4.md` 与 `docs/known-issues.md`
- 离线分叉快照合并（tombstone/版本向量）：仅当出现「持陈旧快照整体覆盖写」的真实需求时立项（RMW 入口已覆盖全部受支持变更流，见 `docs/persistence.md` §2.3）

## [0.7.3] - 0.7.x Sprint 30：知识库按标签清理与清空

### Added

- `shared/knowledge.mbt`：`KnowledgePurgeRequest`、`KnowledgePurgeOptions`、`KnowledgePurgeResult` 与 `validate_knowledge_purge_request`（可选 tag 复用 `normalize_knowledge_tag_filter` 校验/trim；`dry_run` 缺省 false；实际删除要求 `confirm=true`，否则 `VALIDATION_ERROR`）
- 运行时：`purge_knowledge_documents`（先 shared 校验且失败不进入锁不写盘；扫描 `knowledge/*.json` 跳过损坏条目并计数；按 tag 精确过滤或全量命中；`dry_run=true` 不加锁不删除仅返回命中 id 与计数；实际删除在单次 `with_data_lock` 内重新扫描并逐项移除，返回排序后的 `matched_ids`/`deleted_ids`/`deleted_count`/`skipped_corrupt_count`）
- REST：`POST /api/v1/knowledge/purge`（200 `KnowledgePurgeResult`；非法 JSON 400 `INVALID_JSON`；结构/标签/未确认 400 `VALIDATION_ERROR`；非 POST 405）；`purge` 加入知识路由保留字
- MCP：新增第 22 个工具 `knowledge_purge(tag?, dry_run?, confirm?)`，严格参数白名单与布尔类型校验，与 REST 共用 runtime 与相同载荷；`tools/list` 返回 22 个工具（9 平台 + 12 知识 + `suggest_pipeline`），`initialize.instructions` 同步
- CLI：`opforge knowledge purge [--tag tag] [--dry-run] [--confirm]`（本地校验非法 tag/未确认非 dry-run 调用；POST `/api/v1/knowledge/purge`；人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>` 后接 `target:`/`deleted:` 行；`--json` 原样输出 API JSON）
- 测试与 e2e：shared/runtime/backend/MCP/CLI 全分支测试；`scripts/e2e.sh` 覆盖预览零删除、未确认拒绝、按标签清理、全量预览与清空、损坏文件跳过计数与保留、导出备份→清空→恢复、HTTP/MCP/CLI 一致性及 MCP id 58–66
- 文档与规格：`specs/030-sprint-0.7.3-knowledge-purge/`、`sprints-0.7/sprint-0.7.3.md`、`docs/quality/sprint-0.7.3.md`、`roadmap-0.7.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti`：版本提升至 `0.7.3`
- `backend/{router,app,workflow_api}.mbt`、`mcp/{protocol,tools}.mbt`、`cmd/main/cli.mbt`：接入知识库按标签清理与清空
- 活动文档、Agent Skill 与随包知识语料同步工具面 22、清理预览/确认契约与 CLI 命令

### Compatibility

- 旧知识 REST/MCP/CLI 入口、`SCHEMA_VERSION="1.0"`、`<data_dir>/knowledge/<id>.json` 布局与既有 21 个 MCP 工具保持兼容；`purge` 为知识路由保留字不作文档 id
- `dry_run=true` 不获取数据目录锁、不写盘、不删文件；实际删除未带 `confirm=true` 返回 `VALIDATION_ERROR` 且零删除；损坏文件不参与删除，仅计入 `skipped_corrupt_count`

## [0.7.2] - 0.7.x Sprint 29：知识库导出与导入

### Added

- `shared/knowledge.mbt`：`KNOWLEDGE_BUNDLE_VERSION="1.0"`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS=100`、`KnowledgeExportBundle` / `KnowledgeImportRequest` / `KnowledgeImportResult` 模型、`normalize_knowledge_tag_filter`（可选标签 1..64 字符）、`build_knowledge_export_bundle`（标签精确过滤、保持输入顺序）与 `validate_knowledge_import_bundle`（版本/计数/1..100 篇、逐文档 schema、合法 id、时间戳、title/source/tags/content 重建校验与 chunk_count 一致性、拒绝重复 id；失败整包拒绝，成功返回规范化文档）
- 运行时：`export_knowledge_bundle`（标签校验后复用列表读取并构造文档包）与 `import_knowledge_bundle`（先整包校验且失败不进入锁不写盘；单次数据目录锁内按包顺序处理，默认跳过已有 id、`overwrite=true` 原子覆盖并修复损坏同 id 文件，计数与数组长度一致）
- REST：`GET /api/v1/knowledge/export[?tag=]`（200 `KnowledgeExportBundle`，非法/空标签 400 `VALIDATION_ERROR`，非 GET 405）与 `POST /api/v1/knowledge/import`（body `KnowledgeImportRequest`，200 `KnowledgeImportResult`，非法 JSON 400 `INVALID_JSON`，结构/整包/文档非法 400 `VALIDATION_ERROR`，非 POST 405）；`export`、`import` 为知识路由保留字
- MCP：新增第 20 个工具 `knowledge_export(tag?)` 与第 21 个工具 `knowledge_import(bundle, overwrite?)`，与 REST 共用 `@runtime` 实现与相同载荷；拒绝未知参数/错误类型；`tools/list` 返回 21 个工具（9 平台 + 11 知识 + `suggest_pipeline`）
- CLI：`opforge knowledge export [--tag tag]`（GET export；人类首行 `knowledge export: documents=X bundle_version=1.0` 后接 `document: <id> <title>` 行；`--json` 原样输出 API JSON）与 `opforge knowledge import --file <bundle.json> [--overwrite]`（本地读取并解析导出包，兼容原始 bundle 与 `knowledge export --json` 的 `ApiResponse` 包装，缺失/非法 JSON/非文档包本地报错；人类首行 `imported: X skipped: Y` 后接 `imported:`/`skipped:` 行）
- 测试与 e2e：shared/runtime/backend/MCP/CLI 全分支测试；`scripts/e2e.sh` 覆盖导出全部/标签过滤、REST 非法标签/非法 JSON/405、跳过不改既有文档、覆盖还原、非法整包零写入、坏文件本地拒绝、MCP 导出/导入/跳过/恢复/校验错误与清理
- 文档与规格：`specs/029-sprint-0.7.2-knowledge-export-import/`、`sprints-0.7/sprint-0.7.2.md`、`docs/quality/sprint-0.7.2.md`、`roadmap-0.7.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti`：版本提升至 `0.7.2`
- `backend/{router,app,workflow_api}.mbt`、`mcp/{protocol,tools}.mbt`、`cmd/main/cli.mbt`：接入知识库导出与导入
- 活动文档、Agent Skill 与随包知识语料同步工具面 21、导出/导入契约与 CLI 命令

### Compatibility

- 旧知识 REST/MCP/CLI 入口、`SCHEMA_VERSION="1.0"` 与 `<data_dir>/knowledge/<id>.json` 布局不变；`export`、`import` 为知识路由保留字不作文档 id
- 跳过模式下已有同 id 文档逐字段不变；覆盖模式原子替换；非法整包不产生任何写入；已保存流水线与运行记录不受导入影响

## [0.7.1] - 0.7.x Sprint 28：知识库批量删除与统计

### Added

- `shared/knowledge.mbt`：`MAX_KNOWLEDGE_BATCH_DELETE=100`、`KnowledgeBatchDeleteRequest` / `KnowledgeBatchDeleteResult`、`validate_knowledge_batch_delete_ids`（1..100 唯一合法 id、不 trim、空/重复/非法返回 `VALIDATION_ERROR`）、`KnowledgeTagSummary` / `KnowledgeStats` 与纯函数 `summarize_knowledge_documents`（同文档重复 tag 只计一次、tag 字典序升序）
- 运行时：`batch_delete_knowledge_documents`（先校验，再在单次数据目录锁内按请求顺序删除，缺失 id 进入 `missing_ids`，部分缺失仍成功）与 `get_knowledge_stats`（复用列表读取并跳过损坏项）
- REST：`POST /api/v1/knowledge/batch-delete`（body `{"ids":[...]}`，200 `KnowledgeBatchDeleteResult`）与 `GET /api/v1/knowledge/stats`（200 `KnowledgeStats`）；`stats`、`batch-delete` 为知识路由保留字；非法 JSON 400 `INVALID_JSON`、结构/ids 非法 400 `VALIDATION_ERROR`、非对应方法 405
- MCP：新增第 18 个工具 `knowledge_batch_delete(ids)`（字符串数组 schema，1..100；部分缺失正常返回）与第 19 个工具 `knowledge_stats`（无参数、拒绝未知字段）；`tools/list` 返回 19 个工具（9 平台 + 9 知识 + `suggest_pipeline`）
- CLI：`opforge knowledge batch-delete --ids id1,id2`（逗号分段 trim 后非空并本地校验；人类输出 `deleted: X missing: Y` + 被删文档摘要 + `missing: <id>` 行）与 `opforge knowledge stats`（人类输出 `documents: X chunks: Y tags: Z` + 每标签一行 `tag: count`）
- 测试与 e2e：shared/runtime/backend/MCP/CLI 全分支测试；`scripts/e2e.sh` 覆盖 0.7.1 CLI 批删部分缺失与重复拒绝、stats 前后收敛、MCP 两工具与 HTTP/MCP 逐字段一致、批删后清理
- 文档与规格：`specs/028-sprint-0.7.1-knowledge-batch-stats/`、`sprints-0.7/sprint-0.7.1.md`、`docs/quality/sprint-0.7.1.md`、`roadmap-0.7.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti`：版本提升至 `0.7.1`
- `backend/{router,app,workflow_api}.mbt`、`mcp/{protocol,tools}.mbt`、`cmd/main/cli.mbt`：接入知识批量删除与统计
- 活动文档、Agent Skill 与随包知识语料同步工具面 19、批量删除与统计契约

### Compatibility

- 旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页行为、`SCHEMA_VERSION="1.0"` 与知识持久化布局不变；`stats`/`batch-delete` 为路由保留字不作文档 id
- 批量删除失败请求不删除任何文档；已保存流水线与运行记录不因删除回溯修改

## [0.7.0] - 0.7.x Sprint 27：知识库生命周期治理

### Added

- `shared/knowledge.mbt`：`KnowledgeListOptions` / `KnowledgeListPage` 模型、常量（默认页大小 20、最大页大小 100、最大页号 100000）、`validate_knowledge_list_options` 与纯函数 `paginate_knowledge_documents`（标签精确过滤后稳定切页）
- 运行时：`list_knowledge_page` 与数据目录锁内 `delete_knowledge_document`（缺失 404、非法 id 校验、返回被删文档）
- REST：`GET /api/v1/knowledge/page?page=&page_size=&tag=`（返回 `KnowledgeListPage`）与 `DELETE /api/v1/knowledge/{id}`（200 返回被删 `KnowledgeDocument`）；`page` 作为保留字不作文档 id；旧 `GET /api/v1/knowledge` 保持返回全部文档数组
- MCP：`knowledge_list` 新增可选 `page`/`page_size`/`tag`（无参数仍返回旧数组，任一分页/过滤参数存在时返回 `KnowledgeListPage`）；新增第 17 个工具 `knowledge_delete(id)`，`tools/list` 返回 17 个工具（9 平台 + 7 知识 + `suggest_pipeline`）
- CLI：`opforge knowledge list [--page N] [--page-size N] [--tag T]`（无选项保持旧路径/输出）与 `opforge knowledge delete <id>`
- 测试与 e2e：分页/标签过滤/删除全分支单测与 REST/MCP/CLI 集成测试；`scripts/e2e.sh` 校验分页 HTTP/MCP 逐字段一致、删除后 GET/重复删除 404、检索清理与 MCP Resources 不可读
- 文档与规格：`roadmap-0.7.md`、`specs/027-sprint-0.7.0-knowledge-lifecycle/`、`sprints-0.7/sprint-0.7.0.md`、`docs/quality/sprint-0.7.0.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.7.0`
- `backend/{router,app,workflow_api}.mbt`、`mcp/{protocol,tools}.mbt`、`cmd/main/cli.mbt`：接入知识分页、标签过滤与删除
- 活动文档与 Agent Skill/随包知识语料同步工具面 17 与知识治理契约

### Compatibility

- 公开接口仅 additive：无分页参数时 REST `GET /api/v1/knowledge` 与 MCP `knowledge_list` 的旧数组形状不变；`SCHEMA_VERSION="1.0"` 与知识持久化布局不变
- 删除仅移除 `<data_dir>/knowledge/<id>.json`；已保存流水线/运行记录不回溯修改（RAG 证据为生成时快照）

### Known boundaries

- 无批量删除/清空、删除确认、知识更新历史/版本、全文过滤、后台索引缓存或倒排索引
- 分页列表按 id 升序并在内存中过滤切片；`page` 保留为路由字，不可作为知识文档 id

## [0.6.3] - 0.6.x Sprint 26：可选模型适配与混合检索

### Added

- `shared/model.mbt`：grounded answer 与混合检索模型（`KnowledgeAnswerRequest`、`KnowledgeAnswer`、`KnowledgeHybridSearchRequest`）、请求校验、确定性 64 维本地 hashed embedding、余弦归一相似度、抽取式回答与引用上下文构造
- `shared/knowledge.mbt`：`search_knowledge_documents_hybrid` 词法分 + `alpha` 稠密相似度融合检索；`alpha=0` 退化为纯词法
- `runtime/knowledge_model.mbt`：显式环境配置的 OpenAI-compatible LLM 适配层（`OPFORGE_LLM_PROVIDER=openai-compatible`、`OPFORGE_LLM_BASE_URL`、`OPFORGE_LLM_MODEL`、可选 `OPFORGE_LLM_API_KEY`）；未配置时返回确定性本地抽取式回答并附 `local-extractive` 与 warnings；`answer_knowledge_question` 与 `search_knowledge_hybrid`
- REST：`POST /api/v1/knowledge/answer`、`POST /api/v1/knowledge/hybrid-search`
- MCP：新增第 15/16 个工具 `knowledge_answer`、`knowledge_hybrid_search`；`tools/list` 返回 16 个工具
- CLI：`opforge knowledge answer <question>`、`opforge knowledge hybrid-search <query> [--limit N] [--alpha A]` 与人类可读输出
- 测试：`shared/model_test.mbt`、`runtime/knowledge_model_wbtest.mbt`、REST/MCP/CLI 新用例；`scripts/e2e.sh` 新增 grounded answer、hybrid-search 与 HTTP/MCP 逐字段一致性校验
- 文档与规格：`specs/026-sprint-0.6.3-model-adapter-hybrid-retrieval/`、`sprints-0.6/sprint-0.6.3.md`、`docs/quality/sprint-0.6.3.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.6.3`
- `backend/router.mbt`、`backend/workflow_api.mbt`、`backend/app.mbt`：新增 knowledge answer 与 hybrid-search 路由与处理
- `runtime/moon.pkg`：引入 `moonbitlang/core/async/http` 以支持可选外部 LLM 适配器

### Compatibility

- 公开接口仅 additive；未配置外部 LLM 或密钥时仍完全本地运行，既有 `knowledge_search` 词法检索行为不变
- 不改变 `SCHEMA_VERSION="1.0"` 与存储布局；外部适配器调用失败返回结构化 `INTERNAL_ERROR`，不会静默回退或伪造回答

### Known boundaries

- 本地 embedding 为确定性 hashed 特征（词 token + ASCII 3-gram），不是语义模型；向量索引/外部 Embedding 服务仍未实现
- LLM 适配仅支持显式配置的 OpenAI-compatible `/chat/completions` HTTP 端点；无流式、工具调用与重试策略
- 外部适配器错误映射为 `INTERNAL_ERROR`，无自动降级到本地回答（避免掩盖配置或网络问题）

## [0.6.2] - 0.6.x Sprint 25：Agent 工作流与网关对齐

### Added

- `shared/workflow.mbt`：目标驱动流水线建议纯函数与模型（`PipelineSuggestionRequest`、`PipelineSuggestion`、`OperatorEvidence`、`CompositionEvidence`）
  - 校验 `target`（1..500）、`pipeline_id` 安全 id、`max_operators` 1..4、`max_evidence` 1..20
  - 对 Active 算子按目标分词匹配 id/name/category/tags/description 打分（Builtin 优先、id 升序决胜），为必填无默认参数合成合法草案值
  - 复用组合挖掘，仅保留全活跃算子且与目标相关的组合并标注 `selected`；透传本地 RAG 命中作为 `knowledge_evidence`；生成未保存的线性草案 `pipeline` 与 `warnings`
- `shared/knowledge.mbt`：新增 `KnowledgeSearchRequest`（`query`、可选 `limit`）供 REST/CLI 共用
- `runtime/workflow.mbt`：`suggest_pipeline_from_store` 加载活跃算子（分页聚合）、已保存流水线与 RAG 结果，供 HTTP/MCP/CLI 共用
- `backend/workflow_api.mbt` 与路由：`POST /api/v1/pipelines/suggest`；知识库 REST `GET/POST /api/v1/knowledge`、`POST /api/v1/knowledge/search`、`GET /api/v1/knowledge/{id}`
- `mcp/protocol.mbt` / `mcp/tools.mbt`：第 14 个工具 `suggest_pipeline`，与 HTTP 共用运行时实现；`tools/list` 返回 14 个工具
- CLI：`opforge pipeline suggest` 与 `opforge knowledge ingest|search|list|get`，支持 `--json` 与人类可读摘要
- 测试：`shared/workflow_test.mbt`、`runtime/workflow_wbtest.mbt`、MCP/CLI/router 新用例；`scripts/e2e.sh` 新增知识 REST/CLI、建议→校验→运行闭环与 HTTP/MCP 建议逐字段一致性校验
- 文档与规格：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/025-sprint-0.6.2-agent-workflow-gateway/`、`sprints-0.6/sprint-0.6.2.md`、`docs/quality/sprint-0.6.2.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.6.2`
- `backend/router.mbt`：新增 `SuggestPipeline` 与知识库路由解析、已知路径边界；保留 `suggest` 不作为流水线 id

### Compatibility

- 公开接口仅 additive：新增 REST/CLI 知识入口与建议端点/工具；既有 13 个 MCP 工具、Resources/Prompts、全部算子/流水线与运行 API 行为不变
- 草案建议只读、不自动保存；不改变 `SCHEMA_VERSION="1.0"` 与存储布局

### Known boundaries

- 建议器仅使用本地词法匹配、已保存流水线组合与本地 RAG，不调用 LLM；草案会为必填无默认参数合成保守合法值，运行前仍应审阅并校验
- 知识库仍无删除/分页/后台索引；MCP 仍仅 stdio，Resources/Prompts 边界同 0.6.1

## [0.6.1] - 0.6.x Sprint 24：MCP Resources & Prompts

### Added

- `mcp/resources.mbt`：MCP 知识 Resources 与 Skill/Rules Prompts
  - `resolve_agent_root`：`OPFORGE_AGENT_ROOT`（trim 后非空）优先，否则当前工作目录
  - `resources/list`：先列持久化知识（`opforge://knowledge/<id>`，`text/plain`，id 升序），再列随包 `knowledge/*.md`（`opforge://knowledge/file/<filename>`，`text/markdown`，文件名升序，仅扁平安全 Markdown 文件名）；每项含 `uri`/`name`/`title`/`description`/`mimeType`
  - `resources/read`：按两类 URI 读取原文并返回 `{contents:[{uri,mimeType,text}]}`；缺 `uri`/参数非对象 → `-32602`；未知/不安全 URI、缺失资源或路径穿越 → `-32002`；内部故障 → `-32603`
  - `prompts/list` 与 `prompts/get`：固定 `opforge-skill`（`skills/opforge/SKILL.md`）与 `opforge-rules`（`skills/opforge/rules.md`）；返回 `{description,messages:[{role:"user",content:{type:"text",text}}]}`；未知 prompt/非空或非法 `arguments`/参数非对象 → `-32602`；提示词文件缺失 → `-32603`
- `mcp/protocol.mbt`：新增 `RPC_RESOURCE_NOT_FOUND = -32002`；`initialize.capabilities` 新增 `resources {subscribe:false,listChanged:false}` 与 `prompts {listChanged:false}`；`instructions` 增补 resources/prompts 说明
- `mcp/server.mbt`：`dispatch_method` 新增 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`
- `mcp/moon.pkg`：主程序引入 `moonbitlang/core/async/fs` 用于实时读取随包知识/提示词文件
- 测试：`mcp/mcp_wbtest.mbt` 新增 2 个测试（`initialize` capabilities；顺序执行的 Agent 根资源/提示词场景组，覆盖 resources list/read 与负向、prompts list/get 与负向、缺失目录/文件容错、agent root 优先级）；既有 20 个 MCP 测试保持通过；`scripts/e2e.sh` MCP stdio 段新增 resources/prompts 正负向断言（id 18–25）
- 文档与交付：`skills/opforge/{SKILL.md,rules.md,mcp.json}`、`knowledge/{opforge-overview,mcp-tools,agent-rules}.md`、`docs/agent.md`、`docs/mcp.md`、`docs/known-issues.md`、`README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`roadmap-0.6.md`、`specs/024-sprint-0.6.1-mcp-resources-prompts/`、`sprints-0.6/sprint-0.6.1.md`、`docs/quality/sprint-0.6.1.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.6.1`（`cmd/main/main_wbtest.mbt` 前缀断言 `opforge 0.6.` 保持不变）
- `skills/opforge/mcp.json`：示例配置新增 `cwd` 与 `env.OPFORGE_AGENT_ROOT`
- 边界表述更新：不再声明“不支持 Resources/Prompts”；明确仅支持 `resources/list|read`、`prompts/list|get`，无订阅通知/分页/参数化提示词/Sampling/Elicitation/HTTP/SSE

### Compatibility

- 公开接口仅 additive：MCP 新增协议方法、能力声明与错误码常量；既有 13 个工具、`tools/list`、协议版本协商、知识库 schema（`schema_version="1.0"`）与全部算子/流水线/运行行为不变
- `initialize` 仅新增 `capabilities.resources`/`prompts` 字段，旧客户端忽略即可；不改 `SCHEMA_VERSION="1.0"` 与数据目录布局

### Known boundaries

- MCP 仍仅 stdio；Resources 不支持 `subscribe`/`listChanged` 通知、分页 cursor、模板列表与二进制 Blob；Prompts 固定两项且不接受参数；不支持 Sampling/Elicitation
- 随包知识与提示词依赖 `OPFORGE_AGENT_ROOT` 或 cwd 指向 OpForge 仓库根；无缓存，每次请求实时扫描/读盘
- RAG 与知识库工具边界同 0.6.0（本地词法检索、无删除/分页/后台索引、无 REST/CLI 入口）

## [0.6.0] - 0.6.x Sprint 23：Agent 知识库与 RAG 检索底座

### Added

- `shared/knowledge.mbt`：知识库与本地 RAG 纯函数层
  - 模型：`KnowledgeDocument`、`KnowledgeIngestRequest`、`KnowledgeSearchHit`、`KnowledgeSearchResult`（字段 `snake_case`，`schema_version="1.0"`，均支持 ToJson/FromJson 往返）
  - 常量：`DEFAULT_KNOWLEDGE_MAX_CHUNK_CHARS=480`、`DEFAULT_KNOWLEDGE_SEARCH_LIMIT=5`、`MAX_KNOWLEDGE_SEARCH_LIMIT=20`、`MAX_KNOWLEDGE_CONTENT_CHARS=200000`、`MAX_KNOWLEDGE_TITLE_CHARS=200`
  - `is_valid_knowledge_id`（1..128 字符 `[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`）、`build_knowledge_document`（标题/正文/来源/标签校验并计算 `chunk_count`）
  - `split_knowledge_chunks`（段落感知、块长上限 480、超长行硬切）、`tokenize_knowledge_text`（英文数字小写词 + 中文单字/二元组）、`search_knowledge_documents`（正文 1.0、标题 2.0、标签 1.5 加权，按分数与 `document_id`/`chunk_index` 确定性排序，返回最长 240 字符 snippet）
- `runtime/knowledge_store.mbt`：知识库持久化
  - 存放于 `<data_dir>/knowledge/<id>.json`，沿用数据目录锁、临时文件+原子重命名与 `schema_version="1.0"` 严格校验
  - `ingest_knowledge_document`（缺省 ID 生成 `kb-<now_ms>` 及碰撞后缀；同 ID 更新保留 `created_at_ms`）、`load_knowledge_document`、`list_knowledge_documents`（按 id 排序、跳过损坏项并输出诊断）、`save_knowledge_document`、`search_knowledge`（查询非空且 ≤1000 字符、`limit` 1..20）
- MCP 新增 4 个知识工具（9 → 13）：`knowledge_ingest`、`knowledge_search`、`knowledge_list`、`knowledge_get`，含 JSON Schema、未知参数拒绝与结构化错误映射；`initialize.instructions` 更新
- Agent 交付包：`skills/opforge/SKILL.md`、`skills/opforge/rules.md`、`skills/opforge/mcp.json`、`knowledge/*.md`（概览、MCP 工具、算子/流水线、规则）与 `docs/agent.md`
- 测试：`shared/knowledge_test.mbt`（5 个）、`runtime/knowledge_store_wbtest.mbt`（2 个）、`mcp/mcp_wbtest.mbt` 新增知识往返用例并更新工具定义断言（9 → 13）
- 文档：新增 `roadmap-0.6.md`、`specs/023-sprint-0.6.0-agent-knowledge/`、`sprints-0.6/sprint-0.6.0.md`、`docs/quality/sprint-0.6.0.md`；`docs/design-process-overview.md` 补 0.6.0

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`：版本提升至 `0.6.0`
- `docs/mcp.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`README.mbt.md`：同步 0.6.0 知识库/RAG、Agent Skill/Rules 与边界

### Compatibility

- 公开接口仅 additive：`shared` 新增知识模型/常量/函数；`runtime` 新增知识存储函数；MCP 新增 4 工具，既有 9 工具语义与参数不变
- 不改算子/流水线/运行/Worker/远程任务行为与 `SCHEMA_VERSION="1.0"`；旧数据目录可直接使用，知识数据位于独立 `knowledge/` 子目录

### Known boundaries

- RAG 为本地词法检索（英文小写词 + 中文单字/二元组 + 标题/标签加权），不调用外部 Embedding/向量库/LLM，语义召回有限
- 仅 MCP stdio；Resources/Prompts/Sampling、HTTP/SSE、知识库 REST/CLI 管理入口与删除接口不在本版范围
- 知识库无后台索引缓存，每次搜索从 `knowledge/*.json` 读取并分块；知识文档无自动清理策略

## [0.5.0] - 0.5.x Sprint 22：生成算子输出名可配置与直接串联

### Added

- `shared/opgen.mbt`：模板生成算子输出名配置
  - `OpGenRequest` 新增可选字段 `output_name : String?`（`OpGenRequest::new` 默认 `None`）；`OpGenRequest` JSON 解码接受可选 `output_name`，缺失按 `None` 处理
  - `GeneratedOperator` 新增字段 `output_name : String`，返回解析后的最终输出文件名
  - 新增 `resolve_output_name` 校验：`None` → `output.txt`；`Some` 必须 1..128 字符、仅 `[A-Za-z0-9._-]`、不以 `.` 开头且不含 `..`，非法值返回 `OpforgeError::validation`（消息含 `output_name` 与允许字符说明）
  - `render_script` 按解析后的输出名生成写文件语句（`os.path.join(output_dir, <py_quote(output_name)>)`），默认输出名的脚本文本与旧版一致；脚本 docstring 改为 `writes <output_name> in OPFORGE_OUTPUT_DIR`
- 测试：`shared/opgen_test.mbt` 扩展默认脚本断言并新增显式输出名确定性、非法输出名拒绝、JSON 可选 `output_name` 解码；`backend/operator_api_wbtest.mbt` 扩展预览断言并新增可配置输出名生成与非法输出名零落盘 HTTP 测试
- `scripts/e2e.sh`：新增「generated operator direct chaining (0.5.0)」场景（`gen.chain_affix` 输出 `affix.txt` → `gen.chain_case` 输入 `affix.txt` 输出 `case.txt`，流水线 Succeeded，产物 `[hello]` / `[HELLO]`，无默认 `output.txt`）
- 文档：新增 `roadmap-0.5.md`、`specs/022-sprint-0.5.0-opgen-output-name/`、`sprints-0.5/sprint-0.5.0.md`、`docs/quality/sprint-0.5.0.md`；`docs/operator-generation.md` 更新为 v0.5.0；设计过程概要补全 0.5.0

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`：版本提升至 `0.5.0`
- `docs/operator-generation.md`、`docs/external-adapter.md`、`docs/known-issues.md`、`docs/api.md`、`docs/api-operators.md`、`docs/architecture.md`、`docs/sdd.md`、`README.mbt.md`：同步 0.5.0 输出名配置、串联能力、版本与边界

### Compatibility

- 公开接口仅 additive（`.mbti` diff 见 `specs/022-sprint-0.5.0-opgen-output-name/verification.md`）：`OpGenRequest.output_name : String?`、`GeneratedOperator.output_name : String`
- 旧请求（无 `output_name`）生成的脚本文本、默认 `output.txt` 行为、既有 http/CLI 输出格式与旧流水线零回归；不改流水线 DSL、执行引擎、`SCHEMA_VERSION` 仍 `1.0`

### Known boundaries

- 流水线级输出重命名与自动改名仍不在范围；未设置 `output_name` 的两个生成算子仍因全局唯一输出名不能直接串联，需要显式配置不同输出名或接可自定义输出名的下游步骤。
- `output_name` 仅允许扁平文件名（禁止路径分隔符/`..`/占位符），不支持子目录输出。

## [0.4.0] - 0.4.x Sprint 21：远程任务租约、超时回收与取消

### Added

- `shared/remote_worker.mbt`：任务生命周期模型扩展
  - `RemoteTaskStatus` 新增终态 `Cancelled`
  - `RemoteTask` 新增可选字段 `lease_ms`、`max_attempts`、`lease_expires_at`、`cancel_reason`；`RemoteTask::new` 默认 `lease_ms=30000`、`max_attempts=3`
  - `RemoteTaskRequest` 新增可选 `lease_ms`、`max_attempts`
  - 新类型：`RemoteTaskRenewal{worker_id}`、`RemoteTaskCancelRequest{reason?}`、`RemoteTaskReclaimResult{reclaimed, requeued, failed}`（`new(reclaimed)` 计算计数）
  - 新常量：`DEFAULT_REMOTE_TASK_LEASE_MS=30000`、`REMOTE_TASK_LEASE_MS_MIN=1`、`REMOTE_TASK_LEASE_MS_MAX=3600000`、`DEFAULT_REMOTE_TASK_MAX_ATTEMPTS=3`、`REMOTE_TASK_MAX_ATTEMPTS_MIN=1`、`REMOTE_TASK_MAX_ATTEMPTS_MAX=100`
- `runtime/remote_task_store.mbt`：租约/回收/取消状态机
  - `renew_remote_task(data_dir, id, renewal, now_ms)`：仅归属 Worker 可续租 `Running` 且未过期任务（过期/非 Running/Worker 不匹配返回 409）
  - `reclaim_expired_remote_tasks(data_dir, now_ms)` / `sweep_expired_remote_tasks`：扫描过期 `Running`，`attempts < max_attempts` 重排 `Pending`（清租约/结果/错误），否则转 `Failed`（`remote task lease expired after <attempts> attempt(s)`）
  - `cancel_remote_task(data_dir, id, request, now_ms)`：`Pending`/`Running` 取消为 `Cancelled`（清空 `result`/`error`/`lease_expires_at`，写入去空白 `cancel_reason`），终态再取消 409、空白原因 400
  - `claim_remote_task` 在锁内先自动回收过期任务，再选最早 `Pending`（无待领取但发生回收仍先持久化再返回 404）；`complete`/`fail`/`renew` 过期返回 409；新建/领取写入 `lease_expires_at = now_ms + effective_lease_ms`
  - 校验覆盖租约配置范围、租约字段与状态组合、`Cancelled` 终态约束；旧 0.3.5 快照缺可选字段解码为 `None`（旧 `Running` 无租约不过期，旧 `Pending` 缺 `max_attempts` 按 1）
- `backend`：新增远程任务生命周期端点与路由
  - `POST /api/v1/remote-tasks/reclaim`（忽略请求体，200 `RemoteTaskReclaimResult`）
  - `POST /api/v1/remote-tasks/{id}/renew`（`RemoteTaskRenewal` → 续租后 `RemoteTask`）
  - `POST /api/v1/remote-tasks/{id}/cancel`（`RemoteTaskCancelRequest`，可为 `{}` → `Cancelled` `RemoteTask`）
  - `Route` 新增 `ReclaimRemoteTasks`、`RenewRemoteTask(String)`、`CancelRemoteTask(String)`；`is_known_path` 补充 renew/cancel 方法边界（405）
- 测试：`shared/remote_worker_test.mbt`（新增 2 个 + 既有往返断言扩展）、`runtime/remote_task_store_wbtest.mbt`（新增 8 个）、`backend/remote_task_api_wbtest.mbt`（新增 3 个）
- `scripts/e2e.sh`：新增「remote task leases and cancel (0.4.0)」场景（租约过期后 complete/renew 409 → 回收重排 → 二次领取完成；耗尽 `max_attempts` 转 Failed；续租后完成；Pending/Running 取消与终态 409）
- 文档：`docs/remote-worker-protocol.md` 重写为 v0.4.0；新增 `roadmap-0.4.md`、`specs/021-sprint-0.4.0-remote-task-lease/`、`sprints-0.4/sprint-0.4.0.md`、`docs/quality/sprint-0.4.0.md`；设计过程概要补全 0.4.0

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.4.0`
- `docs/api.md`、`docs/workers.md`、`docs/persistence.md`、`docs/known-issues.md`、`docs/remote-worker-protocol.md`、`docs/architecture.md`、`docs/sdd.md`、`README.mbt.md`：同步 0.4.0 协议、版本与边界

### Compatibility

- 公开接口仅 additive（`.mbti` diff 见 `specs/021-sprint-0.4.0-remote-task-lease/verification.md`）：`RemoteTaskStatus::Cancelled`、`RemoteTask` 可选字段、新请求/结果类型与常量、runtime 三个新公开函数、backend 三个新路由
- 不改既有 `worker_id` 运行提交语义、CLI/MCP/流水线 DSL/执行/并行/校验行为；`SCHEMA_VERSION` 仍 `1.0`，既有 `workers.json`/运行/算子/流水线文件格式不变，0.3.5 旧 `remote-tasks.json` 可继续加载

### Known boundaries

- 无鉴权/TLS/多租户：仍仅限受信 127.0.0.1 回环验证，不得暴露公网。
- 无真实远程执行：参考 Worker 仅实现 `echo`，不执行流水线步骤。
- 回收由显式 `POST /api/v1/remote-tasks/reclaim` 或 `claim` 触发，无后台定时扫描或心跳驱动的自动重派。
- 显式 `fail` 回报不自动重试；自动重排仅针对租约过期且未耗尽 `max_attempts`。
- 回退到 0.3.5 前需归档/清理含 `Cancelled` 或新增字段语义的 `remote-tasks.json`。

## [0.3.5] - 0.3.x Sprint 20：远程 Worker 协议骨架

### Added

- `shared/remote_worker.mbt`（新）：远程任务协议模型
  - `RemoteTaskStatus`（`Pending` / `Running` / `Succeeded` / `Failed`，`is_terminal`）与 `RemoteTask{schema_version, id, worker_id, kind, payload, status, attempts, created_at, updated_at, result, error}`
  - `RemoteTaskSnapshot{schema_version, tasks}`、`RemoteTaskRequest{id?, worker_id, kind, payload?}`、`RemoteTaskCompletion{worker_id, result}`、`RemoteTaskFailure{worker_id, error}` 及构造器（JSON 往返稳定）
- `runtime/remote_task_store.mbt`（新）：`{data_dir}/remote-tasks.json` 队列存储与状态机
  - `remote_task_file_path`、`load_remote_tasks`、`save_remote_tasks`
  - `create_remote_task`（锁内校验 + `admit_worker` + 重复 id 409 + 缺省 id `task-<now_ms>[-N]`）
  - `list_remote_tasks`（`created_at` 升序、`id` 升序）、`get_remote_task`
  - `claim_remote_task`（锁内准入 + 领取目标 Worker 最早 `Pending` 任务，`attempts += 1`）
  - `complete_remote_task` / `fail_remote_task`（仅 `Running` 且 Worker 匹配；终态/错误状态 409；失败 `error` 非空）
  - 全部 RMW 复用 S16 `with_data_lock`；损坏/不一致快照备份 `.corrupt` 并返回结构化错误
- `backend`：远程任务 HTTP 端点（`backend/remote_task_api.mbt` 新 + `backend/router.mbt` 路由）
  - `POST /api/v1/remote-tasks`（201）、`GET /api/v1/remote-tasks`、`GET /api/v1/remote-tasks/{id}`
  - `POST /api/v1/workers/{id}/tasks/claim`、`POST /api/v1/remote-tasks/{id}/complete`、`POST /api/v1/remote-tasks/{id}/fail`
  - 错误语义：400 非法 JSON/字段、404 未知 Worker/任务、409 离线 Worker/重复 id/非法状态或 Worker 不匹配、405 方法、404 未知路径
- `examples/remote_worker/loopback_worker.py`（新）：仅 Python 3 标准库的本地回环参考 Worker（注册、心跳、领取、`echo` 完成、未知 `kind` 失败回报、单次/批量模式）
- `docs/remote-worker-protocol.md`（新）：协议生命周期、数据模型、端点、错误语义、状态机、持久化一致性、回环参考用法与安全边界（无鉴权/TLS、无租约/重试、鉴权推迟声明）
- 测试：`shared/remote_worker_test.mbt`（4）、`runtime/remote_task_store_wbtest.mbt`（9）、`backend/remote_task_api_wbtest.mbt`（3）
- `scripts/e2e.sh`：新增「remote worker loopback (0.3.5)」场景（空队列注册 → echo 投递/领取/完成 → 重复投递与重复完成 409 → 未知 Worker 404 → 未知 kind Failed → 队列耗尽）
- 规格包 `specs/020-sprint-0.3.5-remote-worker-protocol/`、`sprints-0.3/sprint-0.3.5.md`、质量报告 `docs/quality/sprint-0.3.5.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.3.5`
- `roadmap-0.3.md`：Sprint 20 链接 `sprints-0.3/sprint-0.3.5.md`
- `docs/workers.md`：新增 §9 远程 Worker 协议骨架边界；`docs/api.md`：新增 §8 远程 Worker 协议 API（节号顺延）；`docs/persistence.md`：登记 `remote-tasks.json` 锁内 RMW；`docs/known-issues.md`、`README.mbt.md` 补充入口与明确推迟项

### Compatibility

- 公开接口仅 additive（`.mbti` diff 逐条见 `specs/020/verification.md`）：`shared` 新增 6 个远程任务类型/枚举与 `is_terminal`；`runtime` 新增 `remote_task_file_path`、`load_remote_tasks`、`save_remote_tasks`、`create_remote_task`、`list_remote_tasks`、`get_remote_task`、`claim_remote_task`、`complete_remote_task`、`fail_remote_task`；`backend` 新增 `Route::CreateRemoteTask`/`ListRemoteTasks`/`GetRemoteTask`/`ClaimWorkerTask`/`CompleteRemoteTask`/`FailRemoteTask`
- 不改既有 `worker_id` 运行提交语义（仍准入 + 归属记录 + 本地执行）；不改既有 CLI/MCP/流水线 DSL/执行/并行/校验行为；`SCHEMA_VERSION` 仍 `1.0`，既有 `workers.json`/运行/算子/流水线文件格式不变

### Known boundaries

- 回环骨架：参考 Worker 仅实现 `echo`，不执行流水线步骤；真实远程执行/调度推迟。
- 无鉴权/TLS/多租户：仅限受信 127.0.0.1 回环验证，不得暴露公网。
- 无任务租约、重试、自动回收与取消端点：Worker 领取后崩溃会使任务停留在 `Running`。
- `remote-tasks.json` 仅支持 `schema_version="1.0"`，历史格式迁移入口待未来首个格式变更时接入 `runtime/schema_migration.mbt` 框架。

## [0.3.4] - 0.3.x Sprint 19：组合子挖掘首切片

### Added

- `shared/composition.mbt`（新）：组合子挖掘纯函数层与只读报告模型
  - `CompositionQuery{ min_support, max_pattern_length, max_results }`（`new`/`default`）与常量 `COMPOSITION_MIN_SUPPORT_DEFAULT=1`、`COMPOSITION_MIN_SUPPORT_MAX=1000`、`COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT=3`、`COMPOSITION_MAX_PATTERN_LENGTH_MIN=2`、`COMPOSITION_MAX_PATTERN_LENGTH_MAX=4`、`COMPOSITION_MAX_RESULTS_DEFAULT=20`、`COMPOSITION_MAX_RESULTS_MAX=200`
  - `validate_composition_query(query)`：范围校验 `VALIDATION_ERROR`（消息含字段与区间）
  - `mine_compositions(pipelines, query)`：枚举已保存流水线 DAG 中长度 `2..max_pattern_length` 的有向简单路径（按 `operator_ref.id` 序列），统计 `support`（不同流水线数）、`occurrences`（路径出现总次数）与升序 `pipeline_ids`；按 `support` 降序 → `occurrences` 降序 → 长度降序 → 算子 id 序列字典序升序 排序；`total_patterns` 为 `min_support` 过滤后总数，`max_results` 截断确定性（`truncated`）；含环/自环/重复 edge/缺端点 edge 安全容忍
  - 新公开类型：`CompositionQuery`、`CompositionRecommendation{ operators, support, occurrences, pipeline_ids }`、`CompositionReport{ pipelines_analyzed, total_patterns, truncated, min_support, max_pattern_length, max_results, recommendations }`
- `backend`：`GET /api/v1/analytics/compositions`（只读，读取 `<data_dir>/pipelines/*.json`；查询参数 `min_support`/`max_pattern_length`/`max_results`，空白取默认、非整数或越界 `400 VALIDATION_ERROR`；非 GET `405 METHOD_NOT_ALLOWED`；未知 analytics 路径 404）
- `cmd/main`：`opforge analytics compositions [--min-support N] [--max-pattern-length N] [--max-results N] [--json]`（新顶层 `analytics` 命令组；人类输出摘要行 + 编号推荐行）
- `docs/composition-mining.md`（新）：统计口径、确定性排序与截断、查询边界、HTTP/CLI 形态、公开纯函数与已知边界
- 测试：`shared/composition_test.mbt`、`shared/composition_wbtest.mbt`、`backend/analytics_api_wbtest.mbt`（新）；`backend/router_wbtest.mbt`、`cmd/main/cli_wbtest.mbt` 追加路由与 CLI 用例
- `scripts/e2e.sh`：新增「composition mining (0.3.4)」场景（保存两条 `python.word_count → text.length` 专用流水线 → `min_support=2` 命中且 `pipeline_ids` 含两条 → 两次输出逐字节一致 → `min_support=999` 返回空推荐 → 人类输出断言 → `POST` 405）
- 规格包 `specs/019-sprint-0.3.4-composition-mining/`、`sprints-0.3/sprint-0.3.4.md`、质量报告 `docs/quality/sprint-0.3.4.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.3.4`
- `roadmap-0.3.md`：Sprint 19 链接 `sprints-0.3/sprint-0.3.4.md`
- `docs/api.md`：新增 §7 分析 API 与 CLI 对应行；`docs/known-issues.md`、`README.mbt.md` 补充组合子挖掘入口与边界

### Compatibility

- 公开接口仅 additive（`.mbti` diff 逐条见 `specs/019/verification.md`）：`shared` 新增 `mine_compositions`、`validate_composition_query`、`CompositionQuery`/`CompositionRecommendation`/`CompositionReport` 与 7 个常量；`backend` 新增 `Route::MineCompositions`；`cmd/main` 新增 `CompositionOptions` 与 `CliOperation::AnalyticsCompositions`
- 只读分析：不写任何文件、不改任何存储格式与 `SCHEMA_VERSION`（仍 `1.0`）；既有 HTTP/CLI/MCP/流水线 DSL/执行/并行/校验语义零变更

### Known boundaries

- 数据源仅为 `<data_dir>/pipelines/*.json` 已保存流水线（不含 `run start --file` 临时定义、运行历史、参数取值）；损坏文件由 `list_pipelines` 跳过并在 stderr 记录。
- 组合是算子 id 序列，忽略版本与参数（同 id 不同版本视为同一算子）。
- 病态高分支 DAG 的简单路径数量随分支增长，`max_pattern_length` 上限 4、`max_results` 上限 200 限制输出，但未设单流水线路径预算。
- MCP 不暴露该端点（既有只读工具集不变）。

## [0.3.3] - 0.3.x Sprint 18：算子自动生成 MVP

### Added

- `shared/opgen.mbt`（新）：模板驱动算子生成纯函数层
  - 模板目录 `opgen_template_names()` = `["text.affix", "text.case", "text.repeat", "text.replace"]`（确定性顺序）；每模板给出槽位 `ParamSpec` 与 Python 行为行
  - `derive_param_specs(template, decls) -> Result[Array[ParamSpec], OpforgeError]`：按槽位顺序合并声明（`default_value`/`min_value`/`max_value`/`description` 可覆盖，`param_type` 恒取槽位），`required := 默认值缺失`；未知模板/非槽位参数/重复声明/默认值类型或范围非法/`min>max` 均 `VALIDATION_ERROR`
  - `generate_operator(request, script_dir) -> Result[GeneratedOperator, OpforgeError]`：确定性产出 Python 3 标准库脚本（读 `OPFORGE_INPUT_DIR` 首个普通文件 → 写 `OPFORGE_OUTPUT_DIR/output.txt`）与 `Process` 描述符（`args = [script_path, "--<p>", "{param.<p>}", ...]`）；`id`/`script_name`/`script_dir`/`program` 做路径与占位符注入校验（拒 `..`/NUL/`{`/`}`）
  - `default_script_name(id)`（非字母数字 → `_` + `.py`）、`opgen_request_from_json(json)`（容忍缺失 `params`）
  - 新公开类型：`OpGenParamDecl`、`OpGenRequest`（`params` 为 `Array[OpGenParamDecl]`，非 Optional）、`GeneratedOperator{ descriptor, template, script_name, script, script_path }`
- `shared/registry.mbt`：`OperatorBatchRequest{ operators }`
- `core/registry.mbt`：`register_operators(store, descriptors)` 两阶段原子批量注册（先全量校验 + 批内/在库 `id@version` 冲突检查，再应用；任一项失败零写入；Active 同 id 多版本时前者被废弃）
- `runtime/opgen_store.mbt`（新）：`generated_scripts_dir(data_dir)`、`generated_script_path(data_dir, script_name)`、`async save_generated_script(data_dir, script_name, script)`——幂等落盘（同内容 `Ok`、不同内容 `CONFLICT`、IO 失败 `INTERNAL_ERROR`）；数据目录 `\` 归一为 `/`
- `backend`：`POST /api/v1/operators/generate`（预览 `200 GeneratedOperator`／`auto_register=true` 经 RMW 注册 `201`／校验失败 `400` 且无脚本落盘／重复 `409`）与 `POST /api/v1/operators/batch`（`201` 数组／`400`／`409` 原子零写入）；`GET` 两者 `405`；保留段 `generate`/`batch` 不可作算子 id
- `cmd/main`：`opforge operator generate --file <spec.json> [--register] [--json]` 与 `opforge operator register-batch --file <batch.json> [--json]`
- `docs/operator-generation.md`（新）：模板目录、schema 推导、请求字段、落盘、HTTP/CLI 形态与已知边界
- 测试：`shared/opgen_test.mbt`、`shared/opgen_wbtest.mbt`、`runtime/opgen_store_wbtest.mbt`（新）；`core/registry_wbtest.mbt`（+6 批量注册）、`backend/router_wbtest.mbt`、`backend/operator_api_wbtest.mbt`、`cmd/main/cli_wbtest.mbt` 各追加生成/批量端点与 CLI 用例
- `scripts/e2e.sh`：新增「operator generation MVP (0.3.3)」场景（generate+register、preview 未注册、双 backend 并发 `register-batch`、生成算子流水线运行与产物内容断言）
- 规格包 `specs/018-sprint-0.3.3-operator-generation-mvp/`、`sprints-0.3/sprint-0.3.3.md`、质量报告 `docs/quality/sprint-0.3.3.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.3.3`
- `roadmap-0.3.md`：Sprint 18 链接 `sprints-0.3/sprint-0.3.3.md`
- **受控 AC7 修订（登记台账 #47）**：原始 AC7 要求两步流水线「`gen.affix` → `gen.case` 产物 `output.txt` 为 `[HELLO]`」，但流水线 DSL 要求输出数据名全局唯一（`DATA_OUTPUT_DUPLICATE`）而生成脚本固定写 `output.txt`，两个生成算子无法直接串联。e2e 改为：生成 `gen.affix` → 内置 `text.length` 两步串联（校验/保存/运行 Succeeded，`output.txt = "[hello]"`、下游 `stats.txt = "7"`）＋ 独立 `gen.case` 流水线（`output.txt = "HELLO"`），串联能力边界写入 CHANGELOG、`docs/operator-generation.md` §8 与 `docs/quality/sprint-0.3.3.md`
- `specs/018/plan.md` 中 `OpGenRequest.params` 记为 Optional 与实现/测试（非 Optional 数组，`new` 默认 `[]`，JSON 缺失由 `opgen_request_from_json` 兜底）不一致——以实现为准，见 `specs/018/verification.md`

### Compatibility

- 公开接口仅 additive（`.mbti` diff 逐条见 `specs/018/verification.md`）：`shared` 新增 `opgen_template_names`、`derive_param_specs`、`generate_operator`、`default_script_name`、`opgen_request_from_json`、类型 `OpGenParamDecl`/`OpGenRequest`/`GeneratedOperator`/`OperatorBatchRequest`；`core` 新增 `register_operators`；`runtime` 新增 `generated_scripts_dir`/`generated_script_path`/`save_generated_script`；`backend` 新增 `Route::GenerateOperator`/`BatchRegisterOperator`；`cmd/main` 新增 `OperatorGenerateOptions` 与 `CliOperation::OperatorGenerate`/`OperatorRegisterBatch`
- 既有 HTTP 算子端点、CLI 命令、流水线 DSL 校验规则、执行语义逐字节不变；无持久化 schema 变更（`SCHEMA_VERSION` 仍 `1.0`；`<data_dir>/generated/` 为非 schema 制品目录）
- MCP 只读契约不变，不暴露生成端点

### Known boundaries

- **生成算子不能直接串联**：见上文 AC7 受控修订与 `docs/operator-generation.md` §8（需后续输出名重命名 / 可配置输出名）。
- **脚本路径要求绝对 `OPFORGE_DATA_DIR`**：相对数据目录下子进程 cwd 不同可能找不到脚本（与既有外部算子一致）。
- **落盘与注册非原子**：注册失败可能留下孤儿脚本，不影响注册表。
- **脚本同名冲突**（`a.b` vs `a_b`）：内容相同幂等共享，不同则 `CONFLICT`，不静默覆盖。
- **`program` 无生成期白名单**：沿用运行时 `OPFORGE_ALLOWED_PROGRAMS` / `PROCESS_PROGRAM_FORBIDDEN`。

## [0.3.2] - 0.3.x Sprint 17：A2 IO 故障夹具 + C1 去静默 JSON 降级

### Added

- `runtime/io_failure_wbtest.mbt`（新）：A2 强制 IO/进程失败夹具 8 项（无 mock，真实占位制造失败）——data_dir 为普通文件 → 锁 mkdir 失败 `INTERNAL_ERROR`；`with_data_lock` 获取失败直接 Err 且不执行 action；`operators.json` 为目录 → `load_operator_store`/`mutate_operator_store` 读失败（不备份不覆盖）；可解码但校验失败的快照（重复 id@version）→ `VALIDATION_ERROR` 且文件字节不变；`operators.json.tmp` 为目录 → save 临时写失败；`operators.json` 为目录 → save rename 失败且清理临时文件；不存在的程序 → spawn 失败 `EXECUTION_FAILED("failed to start process")`；`runs/<run_id>/logs` 为普通文件 → `EXECUTION_FAILED("failed to create data directory")`
- `docs/quality/silent-fallback-ledger.md`（新）：静默 JSON 降级点台账——产品代码 31 处 `@json.parse`/`@json.from_json` 站点逐项判决（16 显式错误 / 1 本期收口 / 13 显示层显式接受 / 1 日志层显式接受），语义性静默降级 = 0
- `cmd/main/http_response_policy.mbt`（新，同包）：HTTP 响应 → CLI 输出策略独立成文件（`pipeline_report_is_invalid`、`format_http_response`、私有 `format_success_payload`），便于定向变异
- 规格包 `specs/017-sprint-0.3.2-io-fault-fixtures-c1-json/`、`sprints-0.3/sprint-0.3.2.md`、质量报告 `docs/quality/sprint-0.3.2.md`

### Changed（契约变更，显式）

- **`pipeline_report_is_invalid : (String) -> Bool` → `(String) -> Result[Bool, String]`**（`cmd/main`）：响应体不可解码为 `ApiResponse<ValidationReport>` 时返回 `Err(message)` 而非旧的 `false`（旧行为把「服务端返回了非预期响应」静默当成「流水线有效」）
- **`format_http_response` 的 `PipelineValidate` 2xx 分支**：不可解码 body → `format_error_output("INVALID_RESPONSE", message, json_mode, 1)`——human 模式 `stdout=""`、`stderr="opforge: …"`、exit 1；`--json` 模式 `stdout={"ok":false,"error":{"code":"INVALID_RESPONSE","message":…}}`、exit 1。可解码 body 的 exit code 不变（valid → 0，`valid=false` → 1）；非 2xx 路径不变
- `cmd/main/cli.mbt`：`pipeline_report_is_invalid` / `format_http_response` 迁至 `cmd/main/http_response_policy.mbt`（同包同签名之外无其它 `.mbti` 变化；`decode_validation_report` 留在 cli.mbt）
- `cmd/main/cli_wbtest.mbt`：旧契约断言 `!pipeline_report_is_invalid(bad)` 更新为 `Err` 断言；新增 `validate response that does not decode is an explicit INVALID_RESPONSE`（含 200/3xx 边界与 stderr 契约）
- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.3.2`；`roadmap-0.3.md` Sprint 17 链接

### Compatibility

- 公开接口变更仅 `cmd/main` 包 `pipeline_report_is_invalid` 签名（`.mbti` diff 逐条列出），该包为可执行入口，无跨包引用；库包（`shared` / `core` / `runtime` / `backend` / `mcp`）公开接口零变更
- 无持久化格式变更；`SCHEMA_VERSION` 仍为 `1.0`；HTTP API / MCP 契约零变更
- CLI 人类可读排版的 `None => body` 回退（13 处显示层）**保持不变**，属既有契约并在台账中显式接受

### Known boundaries

- `runtime/data_lock.mbt:47-51`（lock open 失败）与 `runtime/executor.mbt:240`（执行器 allowlist 拒绝）在 Windows/同包并发测试环境下无法用占位或环境变量安全强制，记为显式接受（见 `specs/017/verification.md`）

## [0.3.1] - 0.3.x Sprint 16：算子注册表跨进程一致性（RMW 变更入口，L1 收口）

### Added

- `runtime/operator_rmw.mbt`（新）：`pub async fn[T] mutate_operator_store(store, mutation, migrations?=[])`——进程内 store 锁 + 数据目录锁内**重读磁盘快照 → 应用变更 → 原子写回**。跨进程并发变更无丢失更新、删除不复活、同 id@version 竞争恰一成功；锁内重读失败（损坏盘）直接报错，不备份、不清空、不静默丢数据；mutation 失败不写盘
- `runtime/operator_rmw_wbtest.mbt`（新）：9 项双 store 并发回归——丢失更新/删除不复活/恰一成功/失败不写/损坏盘不备份/缺文件创建/缺文件清空陈旧内存/迁移透传/**旧式整体快照写丢失更新的证伪对照**
- `scripts/e2e.sh` 并发场景扩展：双 backend 并行注册算子 + 跨进程 HTTP DELETE draft，断言终态含全部新增且被删项不复活（经最后写者读取磁盘真值）
- `roadmap-0.3.md`（新）：0.3.x 路线图（主题「算子生态扩张与多进程一致性」，Sprint 16–20，里程碑 M11–M15）
- 规格包 `specs/016-sprint-0.3.1-operator-registry-rmw/`、`sprints-0.3/sprint-0.3.1.md`、质量报告 `docs/quality/sprint-0.3.1.md`

### Changed

- `backend/app.mbt`：五个算子变更 handler（register/update/activate/deprecate/delete）改经 `mutate_operator_store`；`respond_persisted` 重构为 `respond_operator_result`（仅日志+响应，保存已在 RMW 内完成）。HTTP 请求/响应/状态码/错误语义零回归
- `docs/persistence.md` §2.3：算子注册表 RMW 一致性升为**保证**（L1 对受支持变更流收口）；剩余边界重述为「整体快照保存的分叉覆盖（单写者批量接口）」与「跨进程读新鲜度」
- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`cmd/main/main_wbtest.mbt` 前缀黄金串：版本提升至 `0.3.1`

### Compatibility

- 公开 API 仅 additive：新增 `mutate_operator_store`；`.mbti` 其余变化仅版本常量。HTTP 契约逐字节不变（既有 operator_api_wbtest 全绿）
- 无持久化格式变更；`SCHEMA_VERSION` 仍为 `1.0`。`save_operator_store` 保留为单写者批量接口（启动播种等），文档声明边界
- MCP 对算子只读、CLI 经 HTTP，自动受益于 RMW；seed_example_operators 幂等播种不变

## [0.2.6] - 0.2.x Sprint 15：cΔ 未跟踪文件盲区修复 + 0.2.x 收官

### Fixed

- `scripts/diff-coverage-gate.py`：`--head WORKTREE` 模式纳入未跟踪的产品 `.mbt` 新文件——`git ls-files --others --exclude-standard` 枚举（与既有排除规则同源过滤）→ `git add -N` intent-to-add 使其进入 `git diff` → `try/finally` 中 `git reset -q` 仅还原本次占位；已 stage 内容与 worktree 不受影响，输出透明化提示（纳入 N 个未跟踪文件）。修复 Sprint 14 发现的传感器盲区（新文件在 `git add -A` 前对 cΔ 不可见）
- `--self-test` 新增夹具：新文件 diff 形状（`--- /dev/null` + `@@ -0,0 +1,3 @@`）解析、未插桩新文件 not-instrumented 判定、未跟踪候选排除规则同源断言

### Added

- `docs/quality/0.2.x-closure.md`（新）：0.2.x 收官复盘——Sprint 10–15 退出标志矩阵、累计指标演进（native 251→309、业务覆盖 81.80%→82.41%、cΔ 门禁从无到盲区清零）、已知限制台账 L1–L8、0.3.x 候选方向
- 规格包 `specs/015-sprint-0.2.6-cdelta-untracked-closure/`、`sprints-0.2/sprint-0.2.6.md`、质量报告 `docs/quality/sprint-0.2.6.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.6`
- `docs/testing-system.md` §9.6：WORKTREE 未跟踪纳入机制与 self-test 夹具说明
- `roadmap-0.2.md`：Sprint 15 行 + 收口说明 + 里程碑 M9/M10 + 0.2.x 收官标注

### Compatibility

- 无 MoonBit 产品行为变更；`.mbti` 仅版本常量 `0.2.5→0.2.6`。`SCHEMA_VERSION` 仍为 `1.0`
- cΔ 真实区间口径复核：`v0.2.4..v0.2.5` = 90.91%（100/110）不漂移；WORKTREE 无产品变更时 trivial PASS
- sh 包装与 CI（push `HEAD~1`、PR `origin/base_ref`）不变

## [0.2.5] - 0.2.x Sprint 14：C2 跨进程数据目录锁 + schema_version 迁移框架

### Added

- `runtime/data_lock.mbt`（新）：OS 级数据目录锁——`{data_dir}/.opforge.lock` + `File::try_lock(Exclusive)` 退避重试（10ms 起倍增封顶 50ms，默认超时 `DEFAULT_DATA_LOCK_TIMEOUT_MS=10000`ms → `ErrorCode::Timeout`）；进程死亡由 OS 自动释放，无陈旧锁。公开 `acquire_data_lock` / `DataLock::release` / `with_data_lock`（持锁执行、成功/失败均释放）/ `data_lock_path` / `DEFAULT_DATA_LOCK_TIMEOUT_MS`
- `runtime/schema_migration.mbt`（新）：`SchemaMigration{from_version,to_version,migrate}` + `apply_migrations`——注册序 BFS 最短链、visited 防环、逐跳错误透传、**终态 schema_version 强制校验**；无路径/失败跳/终态不符均明确报错，绝不静默损坏
- 四个写边界接入锁（私有 `*_unlocked` 变体防嵌套死锁）：`save_operator_store`、`save_workers`、`save_run_record`、`save_pipeline`；`register_worker`/`heartbeat_worker`/`remove_worker` 整个读-改-写持锁（锁内重读磁盘，跨进程无丢失更新）
- 四个加载入口新增可选参数 `migrations? : Array[SchemaMigration] = []`：`load_operator_store`、`load_workers`、`load_run_record`、`load_pipeline_by_id`；空注册表行为与 0.2.4 逐字节一致，非空时旧版本先经迁移链
- 测试 +21：`runtime/data_lock_wbtest.mbt`（7：获取/嵌套目录递归创建/竞争超时/释放/助手成功与错误/零超时/默认超时常量黄金断言）、`runtime/schema_migration_wbtest.mbt`（14：identity/单跳/多跳/无路径/环/失败跳/终态校验/终态缺版本/最短路径优先 + operator/worker/run/pipeline 四路径成功集成 + 四路径失败拒绝）
- `scripts/e2e.sh` 新场景「concurrent data-dir writers (C2, 0.2.5)」：双 backend 共享数据目录，并行 worker 注册与 pipeline 保存，断言全部持久化且无 `.corrupt`
- `docs/persistence.md`（新）：存储布局、锁机制/接入纪律/保证边界（含算子注册表跨进程复制与日志追加的已知边界）、迁移框架政策/API/注册示例
- 规格包 `specs/014-sprint-0.2.5-c2-lock-migration/`、`sprints-0.2/sprint-0.2.5.md`、质量报告 `docs/quality/sprint-0.2.5.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.5`
- `roadmap-0.2.md`：Sprint 14 收口（链接 + 已知边界说明）

### Compatibility

- 公开 API 全部 additive：新增 7 个公开项（`acquire_data_lock`/`DataLock::release`/`with_data_lock`/`data_lock_path`/`DEFAULT_DATA_LOCK_TIMEOUT_MS`/`apply_migrations`/`SchemaMigration`），4 个加载函数新增可选参数；`.mbti` 无破坏性变更。
- 缺省行为零回归：空迁移注册表下加载/拒绝/`.corrupt` 备份流与 0.2.4 一致；读路径仍无锁（原子 tmp+rename 保证读完整性）。
- 不引入新持久化格式；`SCHEMA_VERSION` 仍为 `1.0`。锁文件 `.opforge.lock` 为新增运行时文件（OS 建议锁，进程退出自动释放）。

## [0.2.4] - 0.2.x Sprint 13：测试系统全面加固（理论驱动）

### Added

- `scripts/diff-coverage-gate.py`（新）：变更覆盖率 cΔ 门禁——基于 `moon coverage report -f coveralls` 逐行覆盖（null=非可执行 / 0=未覆盖 / ≥1=已覆盖）∩ `git diff --unified=0` 变更行；排除 `tools/*`、测试文件、`.mbti`、入口适配 `main.mbt`；`--self-test` 内建夹具自证（计算/阈值/diff 解析/排除规则）；阈值默认 80%，低于阈值退出 1、无可执行变更退出 0
- `scripts/diff-coverage-gate.sh`（新）：包装（python/python3 探测、`moon coverage analyze` 采集 trace、coveralls 生成）；`--base/--head/--threshold/--self-test`
- 回归测试（8 条，真实断言）：`runtime/operator_store_wbtest.mbt`（`validate_snapshot` 拒绝非法 descriptor + 加载时备份 `.corrupt`；`resolve_data_dir`  honoring `OPFORGE_DATA_DIR` + 反斜杠路径归一化——变异存活驱动补断言）、`runtime/worker_store_wbtest.mbt`（非法 worker descriptor + 重复条目加载拒绝并备份）、`runtime/run_store_wbtest.mbt`（列表跳过损坏记录、created_at 同值按 id 排序、无 schema_version 的合法 JSON 对象判损坏）
- 规格包 `specs/013-sprint-0.2.4-hardening/`、`sprints-0.2/sprint-0.2.4.md`、质量报告 `docs/quality/sprint-0.2.4.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.4`
- `Makefile`：新增 `diff-coverage` 目标，`gate` 纳入 diff-coverage
- `scripts/quality.sh` / `scripts/quality.ps1`（`quality.cmd` 透传）：新增 `diff-coverage` 任务
- `.github/workflows/stable_check.yml`：新增 `diff-coverage` job（fetch-depth 0；PR 以 `origin/<base_ref>`、push 以 `HEAD~1` 为基线，floor 80%）
- `docs/testing-system.md`：基线同步（complexity max=13→15、业务覆盖约 82%、0.2.x 成熟度）；cΔ 门禁落地更新（§5.1/§5.2/§8/§9.1/§9.4/§9.5 + 新增 §9.6）；§9.3 增补变异中断安全纪律
- `roadmap.md`：移除指向已删除评估报告的悬空链接，改为有效文档链接
- `roadmap-0.2.md`：Sprint 13=测试系统加固（0.2.4），C2 顺延 Sprint 14（0.2.5）

### Compatibility

- 零产品行为变更、零公开 API 变更：新增为门禁脚本/回归测试/文档/CI；`.mbti` 仅版本相关变化。
- 不引入新持久化格式；`schema_version` 策略不变。既有 API/MCP/CLI 契约与缺省行为零回归。

## [0.2.3] - 0.2.x Sprint 12：外部算子适配协议

### Added

- `docs/external-adapter.md`（新）：形式化外部算子进程边界契约——环境变量（`OPFORGE_INPUT_DIR/OUTPUT_DIR/DATA_DIR/RUN_ID/STEP_ID/ATTEMPT`）、argv 占位符（`{data_dir}/{input_dir}/{output_dir}/{run_id}/{step_id}/{param.x}`）、输入/输出与退出码、日志捕获、超时/取消/重试、安全约束（无 shell/cwd 限制/NUL 与 `..` 拒绝/可选白名单）、路径可移植性（Windows `cygpath -m`）、端到端流程与约束限制
- Python 参考包装器（仅标准库）：`examples/external/python/word_count.py`（`wc.json`）、`char_count.py`（`cc.json`）、`merge_stats.py`（`merged.json`），遵守 env I/O + 退出码契约
- 示例算子描述符：`examples/operators/python_{word_count,char_count,merge_stats}.json`（`runtime_kind=Process` + `process_command`，`@ADAPTER_DIR@` 占位符）
- 示例流水线：`examples/pipelines/python_parallel.json`（菱形 DAG：`wc`/`cc` 独立并行 → `merge` 汇聚）
- 规格包 `specs/012-sprint-0.2.3-external-adapter/`、`sprints-0.2/sprint-0.2.3.md`、质量报告 `docs/quality/sprint-0.2.3.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.3`
- `scripts/e2e.sh`：增「external Python adapter protocol」场景（python/python3 探测、`cygpath -m` 路径、注册三算子、校验/保存/并行运行、三输出存在性断言）
- `roadmap-0.2.md`：Sprint 12 聚焦外部适配协议（0.2.3），C2 数据目录锁/迁移框架移至 Sprint 13（0.2.4）；M8 外部生态起步
- README：特性/示例/文档表引用外部算子适配协议

### Compatibility

- 无引擎执行机制改动：外部算子复用既有 `Process` 契约（`runtime/process_worker.mbt`、`runtime/executor.mbt`），所有新增为文档/示例/e2e，additive 可回滚。
- 不引入新持久化格式；`schema_version` 策略不变。既有 API/MCP/CLI 契约与缺省行为零回归。

## [0.2.2] - 0.2.x Sprint 11：Worker 注册与健康检查

### Added

- `shared/worker.mbt`：`WorkerKind`（仅 `LocalProcess`，远程类型预留）、`WorkerStatus`（`Active`/`Offline`）、`WorkerDescriptor`（id/name/kind/capabilities/max_parallel_steps/heartbeat_timeout_ms/status/registered_at/last_heartbeat_at，`schema_version="1.0"`）、`WorkerSnapshot`；均 additive，`WorkerDescriptor::new` 默认 max_parallel_steps=1、heartbeat_timeout_ms=30000、status=Active
- `core/worker.mbt`：`validate_worker_descriptor`（id/name 必填、id 路径安全、超时/并行度正整数）、`worker_effective_status`（读时派生：`now-last_heartbeat > timeout` → Offline，恰等于阈值仍 Active）
- `runtime/worker_store.mbt`：函数式 Worker 存储（沿用 run_store 模式）——`workers.json` 原子写（tmp+rename）、损坏备份 `.corrupt`、`parse_json_limited` + schema 严格校验；`register_worker`（重复 id 409、服务器 stamp 时间戳/status）、`list_workers`/`get_worker`（派生 status）、`heartbeat_worker`（刷新 Active）、`remove_worker`、`admit_worker`（未知 404 / Offline 409）
- 运行准入路由（additive）：`shared.RunRequest.worker_id`、`shared.RunRecord.worker_id`、`runtime.RunOptions.worker_id`（均 `String?` 默认 None）；`execute_submitted_pipeline_run` 在 start_run 后 stamp `worker_id`，覆盖串行/并行与 MCP 异步两路径；准入与执行分离——worker_id 只做准入+归属记录，执行仍本地引擎（外部派发预留 0.2.3）
- backend：`router.mbt` 增 5 个 Worker 路由变体与 `resolve_worker_route`；`worker_api.mbt` 注册/列表/查询/心跳/摘除 handler；`handle_create_run` 提交前 `admit_worker` 准入
- CLI：`worker register|list|get|heartbeat|remove` 子命令；`run start --worker-id <id>` 透传；本地解析错退出码 2、服务端错 1（沿用既有约定）
- MCP：新工具 `worker_list`（arguments {}）、`worker_heartbeat`（arguments {worker_id} required）；`run_pipeline` 白名单与 inputSchema 增可选 `worker_id`，submit 前准入；注册/摘除经 API/CLI（最小工具面）
- 测试：shared/core/runtime worker 模型/校验/存储/路由 stamp 回归；backend worker_api 生命周期+准入三态；CLI worker 解析/请求构造/格式化；MCP worker_list/heartbeat/run 路由准入集成
- 文档：`docs/workers.md`（新）、`docs/api.md §6`、`docs/mcp.md §4.8/4.9`、README/roadmap-0.2 引用、`examples/workers/local.json`、规格包 `specs/011-sprint-0.2.2-worker-lifecycle/`、`sprints-0.2/sprint-0.2.2.md`、质量报告 `docs/quality/sprint-0.2.2.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.2`
- `scripts/e2e.sh`：增 Worker 注册/心跳/准入运行/超时摘除场景

### Compatibility

- 所有新字段可选；不传 `worker_id` 的请求/记录与 0.2.1 完全一致。`workers.json` 为新文件；旧 `RunRecord` 缺 `worker_id` 反序列化为 None。健康状态读时派生，无后台线程。

## [0.2.1] - 0.2.x Sprint 10：并行调度 MVP

### Added

- `shared.ExecutionPlan.parallel_groups`：确定性拓扑分层（组间层号升序、组内按 ordered_steps 相对序；不相交且覆盖全部步骤）；`ExecutionPlan::new` 签名不变，默认每步一组（保守顺序分组）；计划不持久化，新增输出字段为 additive
- `core/parallel.mbt`：最长路径分层算法（`compute_parallel_groups`），计划构建时填充真实分层
- `runtime/parallel_executor.mbt`：层同步并行执行——层间串行、层内按 `max_parallel_steps` 分批并发（async TaskGroup）；批内任务只做 IO，全部 RunRecord 状态迁移由单一所有者在批间顺序应用（单写者不变量）；失败/重试/取消/超时语义与串行一致
- `runtime.RunOptions.max_parallel_steps`（默认 1=串行零回归）；`shared.RunRequest.max_parallel_steps` 可选字段（≤0 → 422）
- CLI `run start --max-parallel-steps <n>`（正整数校验，非法退出码 2）；MCP `run_pipeline` 参数白名单与 inputSchema 增补 `max_parallel_steps`（integer, minimum 1）
- 测试夹具 `tools/stepfix`（互等/延时/失败模式进程，仅测试用）；`runtime/parallel_wbtest.mbt` 7 组并行回归（互等夹具证明真实重叠、并发上限、失败停止跳层、重试、取消、超时、线性兼容）；core 六类 DAG 分层黄金用例；shared/backend/cli/mcp 契约测试
- `scripts/e2e.sh` 并行场景（fan-out 流水线 `--max-parallel-steps 2` 运行成功 + 非法并行度退出码 2）
- 文档：`roadmap-0.2.md`、`sprints-0.2/sprint-0.2.1.md`、规格包 `specs/010-sprint-0.2.1-parallel-scheduling/`、`docs/execution.md §1.2`、`docs/api.md`/`docs/mcp.md`/README 并行参数说明、质量报告 `docs/quality/sprint-0.2.1.md`

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.2.1`
- backend 计划 API 黄金快照增补 `parallel_groups` 字段（契约 additive，消费方按旧方式顺序消费仍然正确）
- `mcp/mcp_wbtest.mbt` 轮询预算 1200→3000 次（并发测试拥塞下的时序稳健性，断言不变）

### Known limitations

- 层尾屏障：批内步骤状态迁移在整批结束后落盘，批执行期间批内步骤均显示 Running；完全异步事件驱动调度留待后续版本

## [0.1.10] - 0.1.x 稳定性与覆盖率加固

### Added

- `frontend/frontend_wbtest.mbt`：前端 JS 目标纯函数测试（视图标签辅助、API 基址解析、结果包装与滚动消息映射），结束 `frontend` 包 0 测试状态
- 测试补强（仅测试文件，无产品契约变更）：`cmd/main/cli_wbtest.mbt` 覆盖 CLI 解析错误与请求构造分支；`console/model_wbtest.mbt` 覆盖导航与流水线缺数据/无错误载荷分支；`core/validation_wbtest.mbt` 覆盖祖先图与计划构造缺省分支；`mcp/mcp_wbtest.mbt` 覆盖 7 个 MCP 工具参数校验与报告消息分支
- `cmd/main/cli_wbtest.mbt`：新增 7 个 CLI 回归测试（`format_error_output`/`format_connection_error`/`format_version_output` 双模式、`exit_code_for_status` 状态码分桶、`build_pipeline_put_request`、`strip_trailing_slashes` 边界、`extract_pipeline_id` 非法输入）
- `docs/quality/enhancement-2026-12-23.md`：质量与工程卫生加固报告（前后指标、验证命令、后续 backlog）
- 业务包行覆盖率 80.75%→83.01%，全目标测试 wasm 85/85、wasm-gc 85/85、js 87/87、native 238/238

### Changed

- `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`：版本提升至 `0.1.10`，健康检查黄金字符串同步
- `.githooks/pre-commit`：在 `moon check --deny-warn --target all` 之外增加 `moon fmt --check`，拦截未格式化提交
- `scripts/ci/{stable_check,quality}.yml`：与 `.github/workflows/` 同步（补齐 e2e job），消除陈旧副本漂移
- `.github/workflows/stable_check.yml`：格式检查步骤增加 `moon info` + `git diff --exit-code`（接口 `.mbti` 漂移检查，落实 roadmap §3.4）
- `tools/perf/main.mbt`：拆分 `main` 为计时辅助函数（原 16，现 ≤15），并将 `tools/perf` 纳入复杂度门禁扫描路径
- `scripts/coverage-gate.sh` + Makefile `coverage-gate` + CI `coverage-gate` 作业：业务包行覆盖率门禁（≥80%，排除 tools/*）
- `CHANGELOG.md`：合并重复的 `## [0.1.1]` 两张标题为单节

## [0.1.9] - 0.1.x Sprint 9（0.1.x 稳定版）

### Added

- `shared/json_limits.mbt`：JSON 预扫描大小/深度限制（`DEFAULT_JSON_MAX_CHARS=1048576`、`DEFAULT_JSON_MAX_DEPTH=64`、`validate_json_limits`、`parse_json_limited`），处理字符串/转义与结构错误
- `shared/log.mbt`：结构化日志模型（`LogLevel`、`LogEntry`、`format_log_line`、`parse_log_level`、`resolve_log_level_from`、`log_level_enabled`），stderr 单行 JSON 字段 `ts`/`level`/`component`/`message` 与可选 `request_id`/`run_id`/`error_code`
- 进程安全策略：`normalize_fs_path` 词法规范化、`validate_process_cwd` 数据目录包含检查、程序空/NUL/`..` 与参数 NUL 拒绝、shell 拒绝、`OPFORGE_ALLOWED_PROGRAMS` 白名单解析/校验（basename 大小写不敏感、容忍 `.exe`）
- HTTP 加固：`OPFORGE_REQUEST_TIMEOUT_MS` 请求超时、`OPFORGE_MAX_CONCURRENCY` 并发信号量、`InternalError` 响应消息脱敏为 `internal server error`、请求/持久化/校验失败/取消的结构化日志与 request_id
- 可观测性接入：runtime 运行开始/结束/失败/取消日志（`run_id`/错误码）；backend 响应日志（方法/路径/状态/request_id/error_code）；MCP 工具调用日志（工具名/request_id/可选 run_id/error_code）
- 持久化数据 `schema_version` 校验：operators/run/pipeline 加载拒绝不兼容版本（错误含 `schema_version`），算子快照损坏/不兼容备份 `.corrupt`，数据文件解析应用 JSON 限制
- 性能基线工具 `tools/perf`（1000 算子 list/query、100 步计划、4 并发运行、300 次日志追加吞吐）与 `docs/performance.md`
- 安全审计 [docs/security.md](docs/security.md)、已知问题 [docs/known-issues.md](docs/known-issues.md)、ADR [docs/adr/](docs/adr/)（JSON 限制、结构化日志、schema 策略）、Sprint 9 规格包 `specs/009-sprint-0.1.9-hardening/`、质量报告 `docs/quality/sprint-0.1.9.md`
- 测试：`shared/log_test.mbt`（日志级别/格式/JSON 限制）、`runtime/process_worker_wbtest.mbt`（路径/cwd/白名单）、`runtime/operator_store_wbtest.mbt` 与 `runtime/run_store_wbtest.mbt`（schema 不匹配/深 JSON）、`backend/app_wbtest.mbt`（超时/并发/请求 JSON 限制）、`backend/router_wbtest.mbt`（内部错误脱敏）
- 端到端脚本扩展：校验失败、进程执行失败、运行超时、MCP 无效流水线校验；`Makefile` 的 `e2e` 目标真正执行 `scripts/e2e.sh`；CI 新增 Ubuntu `e2e` job

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.9`；`shared` 健康检查黄金字符串更新为 `0.1.9`
- backend 请求日志从 stdout 文本行改为 stderr 结构化 JSON 行（含 request_id/error_code）
- 并发/超时环境变量非法或非正时回退默认值（30000ms / 64）
- 持久化数据严格校验 `schema_version = "1.0"`，不匹配明确拒绝（不自动迁移）；详见 `docs/adr/0003-schema-version-policy.md`
- `README.mbt.md`、`docs/architecture.md`、`docs/mcp.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.9.md` 更新；CI 增加 e2e job

### Fixed

- `normalize_fs_path` 与 `validate_json_limits` 圈复杂度超过 15，拆分辅助函数后满足门禁
- 未来 `schema_version` 数据缺少字段时误报 corrupt，改为先从原始 JSON 提取版本并优先返回含 `schema_version` 的错误
- 白名单匹配支持 Windows `git.exe` 与配置 `git`/`GIT` 的大小写/后缀差异
- 补齐日志级别解析/阈值测试，消除变异存活项（原 17/20 提升至 20/20）

## [0.1.8] - 0.1.x Sprint 8

### Added

- 新增 `mcp` native 可执行包：JSON-RPC 2.0 over stdio 服务端，支持 `initialize`（含协议版本协商，支持 `2025-06-18`/`2025-03-26`/`2024-11-05`）、`notifications/initialized`、`ping`、`tools/list`、`tools/call`；错误码 `-32700/-32600/-32601/-32602/-32603`；stdout 仅协议 JSON，日志走 stderr
- 7 个 MCP 工具：`list_operators`（category/modality/status/tag/keyword/page/page_size 过滤分页）、`get_operator`（id/version + 由 `ParamSpec` 派生的参数 JSON Schema）、`validate_pipeline`（内联或已保存流水线）、`run_pipeline`（异步提交返回 run_id/超时/重试）、`get_run`、`get_run_logs`（step_id?/offset）、`cancel_run`
- `mcp` 入口与生命周期：`--data-dir <dir>`/`--data-dir=<dir>`/`--help`/`--version`、`OPFORGE_DATA_DIR` 默认目录、加载算子存储与示例种子降级
- `runtime` 两段式运行 API：`submit_pipeline_run`（校验并持久化 Pending 记录、重复冲突）与 `execute_submitted_pipeline_run`（从 Pending 启动并顺序执行）；`execute_pipeline_run` 组合两者保持向后兼容
- 测试：`mcp/mcp_wbtest.mbt` 协议解析/错误/版本协商、工具定义与 ParamSpec schema、CLI 参数、握手/列表/错误映射、算子查询与参数校验、校验→运行→轮询→日志→重复冲突/已保存流水线、慢运行取消；`runtime/execution_wbtest.mbt` 新增 pending 提交/冲突/执行回归
- 文档与脚本：`docs/mcp.md` 接入文档与客户端配置/工具样例；`scripts/e2e.sh` 增加同一数据目录下的 MCP stdio（FIFO）全流程与 stdout 全 JSON 校验；SDD 规格包 `specs/008-sprint-0.1.8-mcp-server/`、质量报告 `docs/quality/sprint-0.1.8.md`
- 质量工具：complexity/mutation 默认扫描路径加入 `mcp`

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.8`；`shared` 健康检查黄金字符串更新为 `0.1.8`
- `README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.8.md` 更新
- 工具业务/参数错误返回 MCP `isError:true` 与 `ApiErrorEnvelope` 形状 error；未知工具/缺名称/非法 params 返回 `-32602`

### Fixed

- Windows CI 修复：`runtime/execution_wbtest.mbt` 临时 Git 仓库清理在 Windows 因 `.git/objects` 只读文件失败，改为 best-effort 清理（详见提交 `fix(test): make execution temp dir cleanup best-effort on Windows`）

## [0.1.7] - 0.1.x Sprint 7

### Added

- 新增 target 无关 `console` 包：Web 控制台 Model/Msg/Effect/Update 纯状态机、初始加载、查询/路径构建、错误映射、日志 offset 追加去重/轮询/取消/过期响应处理与状态标签；`console/model_wbtest.mbt` 覆盖 17 组纯逻辑测试（native/wasm/wasm-gc 可运行）
- Rabbita Web 控制台（`frontend`）：顶部健康状态与导航；算子目录筛选/搜索、详情参数 Schema/能力/进程命令、激活/废弃操作；流水线 JSON 编辑器、校验报告逐条定位（code/step/field/message）、保存（409 自动 PUT 更新）、加载已保存流水线、提交运行并跳转详情；运行列表过滤/分页、运行详情步骤/错误/耗时、增量日志轮询（1.2s，可暂停/恢复、offset 去重、eof、复制、自动滚动）、取消运行（终态禁用）
- 可配置 API 基地址：`?api=<url>` > `globalThis.OPFORGE_API_BASE` > 同源相对路径
- `backend/index.html` 响应式无障碍样式（CSS 变量、明暗配色、tabs/卡片/表格/表单/日志/错误与空态，无外部 CDN 依赖）
- 文档：`docs/web-manual-test.md` 浏览器手测清单；SDD 规格包 `specs/007-sprint-0.1.7-web-console/`、质量报告 `docs/quality/sprint-0.1.7.md`
- 质量工具：复杂度默认扫描路径加入 `console` 包

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.7`；`shared` 健康检查黄金字符串更新为 `0.1.7`
- `README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.7.md` 更新

## [0.1.6] - 0.1.x Sprint 6

### Added

- `shared` 新错误码 `InvalidJson`、`MethodNotAllowed`、`PayloadTooLarge`、`UnsupportedMediaType`、`UnprocessableEntity` 及构造器；新增 `RunListResult { items, total, page, page_size }`
- `runtime` 流水线持久化：`save_pipeline`（原子写 `pipelines/<id>.json`）、`pipeline_exists`、`list_pipelines`、`delete_pipeline`、`read_step_logs`、保留 id `validate`/`plan` 与安全 id 校验
- 后端流水线 CRUD API：`POST/GET /api/v1/pipelines`、`GET/PUT/DELETE /api/v1/pipelines/{id}`（创建/更新保存前校验，201/409/422/404/200）
- 运行 API 完整化：`GET /api/v1/runs?status=&pipeline_id=&page=&page_size=` 返回 `RunListResult`；`GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=`
- 请求边界统一：请求体上限（默认 1 MiB，`OPFORGE_MAX_BODY_BYTES` 可覆盖）→ 413；非法 JSON → `INVALID_JSON`；已知路径错误方法 → 405；非 JSON `Content-Type` → 415；流水线语义校验失败 → 422
- 完整 `opforge` CLI（`argparse`）：全局 `--server`/`--json`、`OPFORGE_SERVER`；`version`、`operator list|get|register|activate|deprecate`、`pipeline validate|save|list|get|delete`、`run start|list|get|logs|cancel`；`pipeline save` 遇 409 自动 PUT；退出码 0/1/2/3 与 `--json` 原样输出
- 文档：`docs/api.md`、README CLI 快速开始、`scripts/e2e.sh` 端到端脚本；SDD 规格包 `specs/006-sprint-0.1.6-api-cli/` 与质量报告 `docs/quality/sprint-0.1.6.md`

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.6`；`shared` 健康检查黄金字符串更新为 `0.1.6`
- `docs/protocol.md` 错误码表与运行列表/步骤日志协议更新；`docs/architecture.md`、`roadmap.md`、`docs/sdd.md` 更新
- 已知路径使用不支持的方法从 404 调整为 405 `METHOD_NOT_ALLOWED`（未知路径仍 404）
- 非法 JSON 请求体从 `VALIDATION_ERROR` 细分为 `INVALID_JSON`

### Breaking

- `GET /api/v1/runs` 响应 `data` 从 `Array[RunRecord]` 升级为 `RunListResult { items, total, page, page_size }`；分页/过滤参数与算子列表一致，CLI 与文档已同步

### Fixed

- 修复 `core.start_step` 尝试计数（`attempts`）递增方向错误导致重试次数判断异常/无限重试的问题，并补齐回归覆盖

## [0.1.5] - 0.1.x Sprint 5

### Added

- `shared` 执行模型：`ProcessCommand`（`OperatorDescriptor.process_command` 可选字段）、`RunRequest`、`LogChunk`
- `core` 运行状态机：`create_run_record`、`start_run`/`start_step`、`complete_step_succeeded/failed/cancelled`、`prepare_step_retry`、`finish_run_succeeded/failed/cancelled`（非法迁移 `CONFLICT`）
- `runtime` 运行持久化：`runs/<run_id>/run.json` 原子写、运行列表、步骤日志追加/增量读取、取消标记、保存流水线加载、安全路径组件校验
- `runtime` 执行器：按 `ExecutionPlan` 顺序执行、输入/输出目录准备与数据文件复制、内置 `text.length`、无 shell 子进程 Worker（占位符展开、环境变量注入、shell/cwd 白名单、stdout/stderr 采集、非零退出失败）、输出非空校验
- 控制能力：步骤 `timeout_ms`、运行 `run_timeout_ms`、取消终止进程、`max_retries` 重试与每次尝试日志
- 后端运行 API：`POST/GET /api/v1/runs`、`GET /api/v1/runs/{id}`、`GET /api/v1/runs/{id}/logs?offset=`、`POST /api/v1/runs/{id}/cancel`
- 示例：`examples/pipelines/count_text.json`、`examples/operators/git_bundle.json`
- 文档 `docs/execution.md`、SDD 规格包 `specs/005-sprint-0.1.5-execution-engine/`、质量报告 `docs/quality/sprint-0.1.5.md`

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.5`
- `shared` 版本常量与健康检查黄金字符串更新为 `0.1.5`
- `docs/protocol.md` 增加执行/运行/日志协议；`README.mbt.md`、`docs/architecture.md`、`roadmap.md`、`docs/sdd.md` 更新

## [0.1.4] - 0.1.x Sprint 4

### Added

- `shared` 校验报告与执行计划模型：`ValidationSeverity`、`ValidationIssue`、`ValidationReport`、`PlannedStep`、`DataBinding`、`ExecutionPlan`
- `StepSpec` 新增可选 `required_capabilities : Capabilities?`（向后兼容旧 JSON）
- `core` 流水线静态校验：算子解析（版本/最新 active/draft 错误/deprecated 警告）、参数校验复用与 `PARAM_*` 映射、DAG 校验（重复 id/悬空边/自环/重复边/环/孤立节点可配置/稳定拓扑排序）、数据引用与上游绑定、媒体类型警告、能力检查
- `core` 执行计划：`validate_pipeline`、`validate_pipeline_with_options`、`build_execution_plan`、`build_execution_plan_with_options`（默认值填充、稳定拓扑序、`data_bindings`）
- 后端流水线 API：`POST /api/v1/pipelines/validate`、`POST /api/v1/pipelines/plan` 与路由分发重构
- 示例流水线 `examples/pipelines/echo_and_count.json`、DSL 文档 `docs/pipeline-dsl.md`、SDD 规格包 `specs/004-sprint-0.1.4-pipeline-planning/`
- 测试：核心校验/计划单测、API 端到端与执行计划黄金 JSON 快照、质量报告 `docs/quality/sprint-0.1.4.md`

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.4`
- `shared` 版本常量与健康检查黄金字符串更新为 `0.1.4`
- `docs/protocol.md` 增加校验报告与执行计划协议；`README.mbt.md`、`docs/architecture.md`、`roadmap.md`、`docs/sdd.md` 更新

## [0.1.3] - 0.1.x Sprint 3

### Added

- `shared` 注册表协议：`OperatorListResult`、`OperatorSnapshot` 及 JSON 契约测试
- `core` 注册表服务：`OperatorStore` trait、`MemoryOperatorStore`、注册/查询/更新/激活/废弃/删除、筛选分页与版本语义比较
- 生命周期状态机 `draft -> active -> deprecated`、active 唯一性自动降级、非法迁移冲突错误
- `runtime` `FileOperatorStore`：`data/operators.json`（`OPFORGE_DATA_DIR` 覆盖）、临时文件 + 原子 rename、启动加载、损坏文件备份 `.corrupt` 与可读日志恢复
- 种子算子 `examples/operators/text.length.json`（Builtin）与 `echo.json`（Process），空库写入并支持 `OPFORGE_NO_SEED`
- 后端算子 REST API（注册/列表筛选/详情/更新草稿/激活/废弃/删除）、统一 `ApiResponse` 与错误码到 HTTP 状态映射
- `docs/api-operators.md` 接口文档、SDD 规格包 `specs/003-sprint-0.1.3-operator-registry/`、质量报告 `docs/quality/sprint-0.1.3.md`
- 本地推送脚本：`scripts/push.ps1`、`scripts/push.cmd`、`scripts/push.sh`（校验分支/远端/工作区、fetch 落后检查、一次推送分支与全部标签、支持 `--dry-run`）

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.3`
- `shared` 版本常量与健康检查黄金字符串更新为 `0.1.3`
- `docs/protocol.md` 增加注册表与持久化协议章节；`README.mbt.md`、`docs/architecture.md`、`roadmap.md`、`docs/sdd.md` 更新

## [0.1.2] - 0.1.x Sprint 2

### Added

- `shared` 参数协议：`ParamType`、`ParamValue`、`ParamSpec`、`ParamErrorKind`、`ParamValidationError`
- 参数校验纯函数：`validate_param_value`、`validate_params`（必填/类型/枚举/范围/未知参数/空路径）
- 算子模型：`OperatorDescriptor`、`RuntimeKind`、`OperatorStatus`、`Capabilities`
- 流水线模型：`OperatorRef`、`DataRef`、`StepSpec`、`StepEdge`、`PipelineDefinition`（支持线性与显式 DAG）
- 运行模型：`RunStatus`、`LogLevel`、`ErrorSummary`、`StepRun`、`RunRecord`、`LogEvent`
- 统一协议：`ErrorCode`（7 种标准错误码）、`OpforgeError`、`ApiResponse[T]`
- `SCHEMA_VERSION = "1.0"`，聚合模型携带 `schema_version`
- 契约测试（全模型 JSON 往返、非法输入失败、参数校验矩阵）与 5 份黄金样例 `shared/testdata/`
- `docs/protocol.md` 协议文档与 SDD 规格包 `specs/002-sprint-0.1.2-domain-protocol/`
- 质量报告 `docs/quality/sprint-0.1.2.md` 与验证记录 `verification.md`

### Changed

- `moon.mod` 与 `OPFORGE_VERSION` 提升为 `0.1.2`

## [0.1.1] - 0.1.x Sprint 1

### Added

- 测试系统规范 `docs/testing-system.md` 与质量报告模板 `docs/templates/sprint-quality-report.md`
- 质量工具包 `tools/quality/`：MoonBit 实现的圈复杂度检查与变异测试（含词法分析器与白盒测试）
- Makefile `test-fast`、`coverage`、`complexity`、`mutation`、`quality`、`gate` 目标
- CI 增加圈复杂度与覆盖率步骤，新增周度/手动 `quality.yml` 变异测试工作流
- Sprint 1 质量报告 `docs/quality/sprint-0.1.1.md`
- 测试系统落地：覆盖率驱动补齐 backend/cmd 错误分支与入口内纯函数测试
- 本地终端质量脚本：`scripts/quality.ps1`、`scripts/quality.cmd`、`scripts/quality.sh`（复杂度/变异/覆盖率/门禁任务）
- MoonBit 单模块多 target 全栈骨架：`shared` / `core` / `runtime` / `backend` / `frontend` / `cmd/main`
- `shared`：`HealthResponse`、`ApiError`、`ApiErrorEnvelope`、`OPFORGE_VERSION` 及 JSON 契约测试
- `backend`：native HTTP 服务、`GET /api/v1/health`、统一 404 JSON 错误、静态资源托管（`/` 与 `/frontend.js`）、前端未构建提示（503）与 HTTP 集成测试
- `frontend`：Rabbita JS 页面，加载/成功/失败状态与重试，同源调用健康检查接口
- `cmd/main`：`opforge version`、帮助与未知子命令处理（退出码 2）
- `Makefile`、增强的 CI 工作流（全 target 检查/测试、前端构建、格式检查）
- 架构文档 `docs/architecture.md`、README 快速开始、SDD 规格与验证记录

### Changed

- `docs/sdd.md`、`specs/constitution.md`、`roadmap.md`、`README.mbt.md` 纳入测试系统四层模型、双环反馈与质量报告要求
- `moon.mod`：`preferred_target` 改为 `native`，增加 `supported_targets`，引入 `moonbit-community/rabbita@0.18.0`
- `.githooks/pre-commit` 改为 `moon check --deny-warn --target all`

### Planned

- Sprint 2 (0.1.2)：共享领域模型与协议

## [0.1.0] - 基线

### Added

- MoonBit 项目模板初始化（`walkzzz/opforge`）
- 产品技术可行性与价值评估报告
- 0.1.x 迭代路线图与 Sprint 计划文档
