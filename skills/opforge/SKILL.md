---
name: opforge
description: Use OpForge MCP tools to discover operators, suggest draft pipelines from targets with evidence, validate and run pipelines, inspect logs, retrieve citation-grounded knowledge from the local OpForge knowledge base, answer questions with citations, run hybrid lexical/embedding retrieval, paginate, inspect stats, batch-delete or delete knowledge documents, export/import portable knowledge bundles, preview/confirm tag or full knowledge purges, read knowledge resources, and load the OpForge Skill/Rules prompts. Use when the user asks about OpForge operators, pipelines, operator generation, MCP integration, knowledge resources, grounded answers, or needs RAG evidence from OpForge documentation.
---

# OpForge Agent Skill

## 适用场景

- 查询 OpForge 算子、参数 Schema、流水线定义或运行状态。
- 校验、提交、轮询、取消流水线运行。
- 把用户提供的文档写入本地知识库，并基于检索片段回答问题。
- 需要 OpForge 规则与边界说明（见 [rules.md](rules.md)）。

## 前置配置

1. 构建 MCP 服务：在 OpForge 仓库执行 `moon build mcp --target native`。
2. 将 [mcp.json](mcp.json) 中的可执行文件路径替换为实际绝对路径，把 `--data-dir` 指向 OpForge 数据目录，并设置 `cwd` 与 `OPFORGE_AGENT_ROOT` 为 OpForge 仓库根（或启动服务时当前目录为仓库根）。
3. 启动后确认 `tools/list` 返回 22 个工具（9 个平台工具 + `knowledge_ingest`、`knowledge_search`、`knowledge_answer`、`knowledge_hybrid_search`、`knowledge_list`、`knowledge_get`、`knowledge_delete`、`knowledge_batch_delete`、`knowledge_stats`、`knowledge_export`、`knowledge_import`、`knowledge_purge` + `suggest_pipeline`），`resources/list` 返回知识资源，`prompts/list` 返回 `opforge-skill` 与 `opforge-rules`。

## 工具面

- 平台工具：`list_operators`、`get_operator`、`validate_pipeline`、`run_pipeline`、`get_run`、`get_run_logs`、`cancel_run`、`worker_list`、`worker_heartbeat`。
- 知识工具：`knowledge_ingest`、`knowledge_search`、`knowledge_answer`、`knowledge_hybrid_search`、`knowledge_list`（可选 `page`/`page_size`/`tag`）、`knowledge_get`、`knowledge_delete`、`knowledge_batch_delete`（`ids` 1..100 唯一合法 id，部分缺失报告）、`knowledge_stats`（无参数）、`knowledge_export`（可选 `tag` 1..64 字符精确过滤）、`knowledge_import`（必填 `bundle` 导出包对象，可选 `overwrite` 布尔默认 false 跳过已有 id）、`knowledge_purge`（可选 `tag` 1..64 字符精确过滤；`dry_run` 布尔默认 false；实际删除必须 `confirm=true`，损坏文件跳过计数且保留）。
- 工作流工具：`suggest_pipeline`（目标 → 算子/组合/RAG 证据 → 草案流水线）。

## Resources 与 Prompts（v0.6.1）

- 知识资源（`resources/list` / `resources/read`）：
  - `opforge://knowledge/<id>`：本地持久化知识文档（`text/plain`）。
  - `opforge://knowledge/file/<filename>`：随包 `knowledge/*.md`（`text/markdown`）。
- 提示词（`prompts/list` / `prompts/get`）：`opforge-skill`（本文件）与 `opforge-rules`（[rules.md](rules.md)）。
- 仅标准 `list`/`read`/`get`，无订阅通知、分页或提示词参数；不得宣称支持 Sampling/Elicitation 或 HTTP/SSE。

## 标准工作流

1. **先检索知识**：涉及 OpForge 文档、边界或用法时，先调用 `knowledge_search`（`query`，可选 `limit` 1..20，默认 5）；需要带引用的直接回答时调用 `knowledge_answer`（`question`，可选 `limit`），需要词法+本地 embedding 融合召回时调用 `knowledge_hybrid_search`（`query`、可选 `limit`/`alpha` 0..1）；需要某篇知识全文时可调用 `knowledge_get`，或对 `resources/list` 中的 URI 调用 `resources/read`；需要分页或按标签过滤时调用 `knowledge_list`（无参数保持旧数组，带 `page`/`page_size`/`tag` 返回分页对象）。
2. **核对引用**：回答中引用命中的 `document_id`、`chunk_index`、`source` 与 `snippet`，不要虚构未命中的内容；需要全文时调用 `knowledge_get` 或读取对应 resource。
3. **核对算子**：用 `list_operators` 找候选，再用 `get_operator` 读取参数 Schema，禁止猜测参数名或默认值。
4. **先校验后运行**：需要草案时先调用 `suggest_pipeline` 并核对证据，再对返回的 `pipeline` 调用 `validate_pipeline`；校验无误后再调用 `run_pipeline`，记录返回的 `run_id`。
5. **轮询与收尾**：用 `get_run` 轮询到终态，失败时用 `get_run_logs` 定位；需要中止时调用 `cancel_run`。
6. **知识入库与清理**：用户提供文档或需要补充语料时，调用 `knowledge_ingest`（`title`、`content`，可选 `id`、`source`、`tags`），或使用 HTTP/CLI 知识管理入口；重复 ID 会更新并保留创建时间。需要移除单篇文档时调用 `knowledge_delete`（`id`，缺失返回 `NOT_FOUND`）；需要批量移除（1..100 唯一 id）时调用 `knowledge_batch_delete`（`ids`），缺失 id 进入 `missing_ids` 而非工具错误；需要了解库规模时调用 `knowledge_stats`（无参数，返回文档数、分块总数、去重标签数及每标签计数）。需要备份或跨实例迁移时，先调用 `knowledge_export`（可带 `tag` 过滤，单包 1..100 篇）取得文档包，在目标数据目录调用 `knowledge_import`（默认跳过已有 id，确认需要替换时传 `overwrite=true`；非法整包返回 `VALIDATION_ERROR` 且不写入任何文档）。需要清理某个标签下全部文档或清空知识库时，先调用 `knowledge_purge`（`tag` 可选，`dry_run=true` 只预览命中 id 且不删除），核对 `matched_ids` 与 `skipped_corrupt_count` 后再带 `confirm=true` 执行；未确认、`tag` 非法或 `dry_run=false` 且 `confirm` 非 true 返回 `VALIDATION_ERROR` 且零删除，损坏文件不会被删除。删除后文档不再出现在检索、回答引用、Resources 与 stats 计数中，执行前确认目标 id/tag。

## 示例：生成算子直接串联

1. 确认 `text.affix`、`text.case` 或生成模板的参数（`list_operators` / `get_operator` 或 `operator generate` 文档）。
2. 为两个生成算子设置不同的 `output_name`（例如 `affix.txt`、`case.txt`），在流水线步骤 `outputs` 中使用同名 `DataRef`。
3. `validate_pipeline` → `run_pipeline` → `get_run` 直到终态。

## 失败处理

- MCP 工具返回 `isError=true` 时读取 JSON 中的 `error.code` 与 `error.message`，按 `VALIDATION_ERROR` / `NOT_FOUND` / `CONFLICT` / `TIMEOUT` / `INTERNAL_ERROR` 分类处理。
- 不重试确定性校验错误；对暂时性冲突或超时，先检查 `get_run` 与 Worker 状态再决定是否重试。
- 规则冲突时遵循 [rules.md](rules.md)。