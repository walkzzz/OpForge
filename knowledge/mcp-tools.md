# OpForge MCP 工具与资源参考（22 个工具 + Resources/Prompts）

OpForge MCP 使用 JSON-RPC 2.0 over stdio，支持 `initialize`、`tools/list`、`tools/call`、`resources/list`、`resources/read`、`prompts/list`、`prompts/get` 与 `ping`。当前协议版本优先 `2025-06-18`，兼容 `2025-03-26` 与 `2024-11-05`。`initialize` 的 `capabilities` 同时声明 `tools`、`resources` 与 `prompts`。

## 平台工具（9 个）

| 工具 | 作用 | 关键参数 |
| --- | --- | --- |
| `list_operators` | 分页查询已注册算子 | `category`、`modality`、`status`、`tag`、`keyword`、`page`、`page_size` |
| `get_operator` | 读取算子描述与参数 JSON Schema | `id`，可选 `version` |
| `validate_pipeline` | 校验内联或已保存的流水线 | `pipeline` 或 `pipeline_id` |
| `run_pipeline` | 异步提交运行并立即返回 `run_id` | `pipeline`/`pipeline_id`，可选 `run_id`、超时、重试、并行度、`worker_id` |
| `get_run` | 查询运行状态、步骤与错误摘要 | `run_id` |
| `get_run_logs` | 读取整体或指定步骤日志 | `run_id`，可选 `step_id`、`offset` |
| `cancel_run` | 请求取消 pending/running 运行 | `run_id` |
| `worker_list` | 列出 Worker 及派生存活状态 | 无 |
| `worker_heartbeat` | 刷新 Worker 心跳使其恢复 active | `worker_id` |

## 知识库工具（12 个，v0.6.0 起；v0.6.3 新增 grounded answer 与混合检索；v0.7.0 本地知识治理；v0.7.1 批量删除与统计；v0.7.2 导出与导入；v0.7.3 按标签清理与清空）

| 工具 | 作用 | 参数 |
| --- | --- | --- |
| `knowledge_ingest` | 入库或更新知识文档 | 必填 `title`（1..200 字符）、`content`（1..200000 字符）；可选 `id`（1..128 字符 `[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`）、`source`（≤500 字符）、`tags`（最多 20 个，每个 1..64 字符） |
| `knowledge_search` | 检索知识库并返回带引用片段 | 必填 `query`（≤1000 字符、非空）；可选 `limit`（1..20，默认 5） |
| `knowledge_answer` | 基于本地知识证据返回 grounded answer 与引用 | 必填 `question`（1..1000 字符、非空）；可选 `limit`（1..20，默认 5）。未配置外部 LLM 时 `provider=local-extractive` |
| `knowledge_hybrid_search` | 词法分 + 本地 hashed embedding 相似度融合检索 | 必填 `query`（1..1000 字符、非空）；可选 `limit`（1..20，默认 5）、`alpha`（0..1，默认 0.5，`0` 为纯词法） |
| `knowledge_list` | 按 id 排序分页/按标签过滤列出知识文档 | 均可选 `page`（1..100000，默认 1）、`page_size`（1..100，默认 20）、`tag`（1..64 字符精确过滤）；无参数返回旧数组，带任一参数返回 `KnowledgeListPage` |
| `knowledge_get` | 读取单个知识文档全文与元数据 | `id` |
| `knowledge_delete` | 删除单个知识文档并返回被删文档 | 必填 `id`；不存在返回 `NOT_FOUND` |
| `knowledge_batch_delete` | 批量删除 1..100 个知识文档，报告缺失 id | 必填 `ids`（唯一合法知识 id 数组，1..100）；返回 `deleted_documents`/`missing_ids`/`deleted_count`/`missing_count`，部分缺失仍成功；空/重复/非法/超限返回 `VALIDATION_ERROR` |
| `knowledge_stats` | 返回文档数、分块总数、去重标签数及每标签文档计数 | 无参数（空对象或省略），拒绝未知字段；`tags` 按 tag 字典序升序，同文档重复 tag 只计一次 |
| `knowledge_export` | 导出可移植知识文档包 | 可选 `tag`（trim 后 1..64 字符，精确过滤；省略全部），拒绝未知/重复参数与错误类型；返回 `KnowledgeExportBundle {bundle_version:"1.0",document_count,documents}` 按 id 升序 |
| `knowledge_import` | 整包校验并导入知识文档包 | 必填 `bundle`（导出包 JSON 对象）、可选 `overwrite`（布尔，默认 false 跳过已有 id，true 覆盖）；返回 `KnowledgeImportResult {imported_documents,skipped_existing_ids,imported_count,skipped_count}`；非法文档包整包 `VALIDATION_ERROR` 且零写入 |
| `knowledge_purge` | 预览或按标签/全量删除可读知识文档 | 均可选 `tag`（trim 后 1..64 字符精确过滤；省略全部可读文档）、`dry_run`（默认 false；true 只预览不删）、`confirm`（默认 false；非 dry-run 必须 true）；返回 `KnowledgePurgeResult {dry_run,tag?,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}`；未确认返回 `VALIDATION_ERROR` 且零删除，损坏文件跳过计数且保留 |

## 工作流工具（1 个，v0.6.2 新增）

| 工具 | 作用 | 参数 |
| --- | --- | --- |
| `suggest_pipeline` | 按目标生成未保存的流水线草案，并返回算子/组合/RAG 三类证据 | 必填 `target`（1..500 字符）；可选 `pipeline_id`（安全 id，默认 `suggested-pipeline`）、`name`、`max_operators`（1..4，默认 3）、`max_evidence`（1..20，默认 5） |

## 错误模型

工具失败返回 `isError=true` 与结构化错误 JSON（`error.code`、`error.message`）。常见错误码：`VALIDATION_ERROR`（参数/输入非法）、`NOT_FOUND`（文档或运行不存在）、`CONFLICT`、`TIMEOUT`、`INTERNAL_ERROR`。未知参数会被拒绝。

## Resources 与 Prompts（v0.6.1 新增）

- **`resources/list`**：返回 `{resources:[...]}`。先列持久化知识文档（`opforge://knowledge/<id>`、`text/plain`，按 id 升序），再列随包 `knowledge/*.md`（`opforge://knowledge/file/<filename>`、`text/markdown`，按文件名升序）；每项包含 `uri`、`name`、`title`、`description`、`mimeType`。
- **`resources/read`**：参数 `{uri}`；返回 `{contents:[{uri,mimeType,text}]}`，读取原文。缺 `uri`/参数非对象返回 `-32602`；未知 URI、缺失资源、非法文件名/ID 或路径穿越返回 `-32002`；内部读取/解析失败返回 `-32603`。
- **`prompts/list`**：返回两个提示词：`opforge-skill`（`skills/opforge/SKILL.md`）与 `opforge-rules`（`skills/opforge/rules.md`）。
- **`prompts/get`**：参数 `{name}`，可选 `arguments:{}`；返回 `{description,messages:[{role:"user",content:{type:"text",text}}]}`，`text` 为对应文件原文。未知 prompt、非空/非法 `arguments` 或参数非对象返回 `-32602`；提示词文件缺失返回 `-32603`。
- **Agent 根目录**：优先 `OPFORGE_AGENT_ROOT`，否则当前工作目录；根目录下需有 `skills/opforge/` 与 `knowledge/`。`resources/list` 只暴露 `knowledge/` 顶层匹配 `^[A-Za-z0-9._-]+\.md$` 且不含 `..` 的文件。

## 使用说明

- `knowledge_ingest` 缺省 `id` 时生成 `kb-<时间戳>`，碰撞时追加数字后缀；同 id 重入库保留 `created_at_ms` 并更新 `updated_at_ms`。
- 知识文档持久化在 `<data_dir>/knowledge/<id>.json`；损坏文档在列表时跳过并在读取时返回 `INTERNAL_ERROR`。
- `knowledge_search` 返回字段：`query`、`hits[]`（`document_id`、`title`、`source`、`chunk_index`、`score`、`snippet`）、`total_documents`、`total_chunks`。
- `knowledge_answer` 返回 `question`、`answer`、`provider`、`model`（可空）、`citations[]`、`warnings[]`；无命中或未配置 LLM 时回退本地确定性回答并写入 `warnings`。外部 OpenAI-compatible 适配器仅在显式配置 `OPFORGE_LLM_PROVIDER=openai-compatible`、`OPFORGE_LLM_BASE_URL`、`OPFORGE_LLM_MODEL`（可选 `OPFORGE_LLM_API_KEY`）时启用，错误不静默降级。
- `knowledge_hybrid_search` 返回同 `KnowledgeSearchResult`；融合分 `score = 词法分 + alpha * 4.0 * dense`，其中 `dense = 2*dot(a,b)/(||a||²+||b||²)` 来自确定性 64 维 hashed embedding（词 token 权重 1.0 + ASCII 长度≥4 的 3-gram 权重 0.5）。原 `knowledge_search` 词法行为不变。
- 回答时引用命中片段，并可用 `knowledge_get` 或 `resources/read` 读取全文核对上下文。
- `knowledge_delete` 在数据目录锁内删除 `knowledge/<id>.json` 并返回被删文档；删除后该文档不再出现在列表、检索、混合检索、回答引用与 `opforge://knowledge/<id>` 资源中，重复删除返回 `NOT_FOUND`。旧 `knowledge_list` 无参数行为保持不变。
- `knowledge_batch_delete` 先校验全部 ids（1..100、唯一、严格格式）再在单次数据目录锁内按请求顺序处理；缺失 id 只进入 `missing_ids`，不因缺失回滚已删项，重复批删同一 id 进入 `missing_ids`。`knowledge_stats` 跳过损坏文档，`chunk_count` 为各文档 `chunk_count` 之和。批量删除后被删文档从列表/检索/混合检索/回答引用/Resources 与 stats 计数中一致消失。
- `knowledge_export` 跳过损坏文档并按 id 升序打包，`document_count` 等于数组长度；超过 100 篇时需按 tag 分组导出。`knowledge_import` 先校验包版本、计数、1..100 篇、包内 id 唯一及逐文档 schema/id/时间戳/title/source/tags/content 与 `chunk_count` 一致性（任一失败不进入锁、不写任何文件），再在单次锁内按包顺序处理：新 id 原子写入、已有 id 在 `overwrite=false` 时跳过且逐字段不变、`overwrite=true` 时原子覆盖（可修复损坏同 id 文件）；导入文档在列表/分页/检索/回答引用/Resources/stats 中一致可见。
- 本版本统一 MCP `resources/list|read`、`prompts/list|get` 仅支持上述能力：无 Resource 订阅通知/分页，Prompts 不接受参数，也无 Sampling/Elicitation 或 HTTP/SSE。
- `suggest_pipeline` 与 HTTP `POST /api/v1/pipelines/suggest`、CLI `pipeline suggest` 共用同一运行时实现；知识库也可通过 `GET/POST /api/v1/knowledge`、`GET /api/v1/knowledge/page|stats|export`、`DELETE /api/v1/knowledge/{id}`、`POST /api/v1/knowledge/batch-delete`、`POST /api/v1/knowledge/import`、`POST /api/v1/knowledge/search|answer|hybrid-search` 及 `opforge knowledge ...`（含 `batch-delete --ids`、`stats`、`export`、`import`）管理。草案不自动保存。