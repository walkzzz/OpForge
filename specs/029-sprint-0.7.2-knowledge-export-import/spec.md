# Sprint 29 (v0.7.2) 规格：知识库导出与导入

## 背景与现行事实

- 0.7.0/0.7.1 已交付知识列表分页/标签过滤、单条删除、批量删除（部分缺失报告）与统计：`GET /api/v1/knowledge/page`、`DELETE /api/v1/knowledge/{id}`、`POST /api/v1/knowledge/batch-delete`、`GET /api/v1/knowledge/stats`、MCP 19 工具与对应 CLI。
- 当前知识持久化在 `<data_dir>/knowledge/<id>.json`；客户端可以在同一实例内管理文档，但缺少可移植的离线备份/迁移格式：不能一次导出全部或按标签筛选的文档包，也不能把文档包批量导回另一实例。
- 既有 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页、批量删除/统计、`SCHEMA_VERSION="1.0"` 与既有 19 个 MCP 工具必须保持兼容。

## 本次变更（delta）

### R1 可移植知识文档包（additive）

- shared 新增常量 `KNOWLEDGE_BUNDLE_VERSION : String = "1.0"`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS : Int32 = 100`。
- 新增 `KnowledgeExportBundle { bundle_version : String, document_count : Int32, documents : Array[KnowledgeDocument] }`（Eq/Debug/ToJson/FromJson），不包含时间戳等随运行变化字段，保证同一知识库内容导出逐字段稳定。
- 新增 `KnowledgeImportRequest { bundle : KnowledgeExportBundle, overwrite : Bool? }` 与 `KnowledgeImportResult { imported_documents : Array[KnowledgeDocument], skipped_existing_ids : Array[String], imported_count : Int32, skipped_count : Int32 }`（均 Eq/Debug/ToJson/FromJson）。
- `normalize_knowledge_tag_filter(tag : String?) -> Result[String?, OpforgeError]`：tag 省略/null 返回 None；否则 trim 后必须 1..64 字符，空或超长返回 `VALIDATION_ERROR`（与列表标签过滤规则一致）。
- `build_knowledge_export_bundle(documents : Array[KnowledgeDocument], tag : String?) -> Result[KnowledgeExportBundle, OpforgeError]`：按 tag 精确过滤（同一文档包含该 tag 即保留），保持输入顺序；`bundle_version = KNOWLEDGE_BUNDLE_VERSION`，`document_count = documents.length()`。
- `validate_knowledge_import_bundle(bundle : KnowledgeExportBundle) -> Result[Array[KnowledgeDocument], OpforgeError]`：
  - `bundle_version` 必须等于 `KNOWLEDGE_BUNDLE_VERSION`，否则 `VALIDATION_ERROR`；
  - `document_count` 必须等于 `documents.length()`，否则 `VALIDATION_ERROR`；
  - 文档数量必须为 1..100，否则 `VALIDATION_ERROR`；
  - 每篇文档 `schema_version` 必须等于 `SCHEMA_VERSION`；id 必须满足 `is_valid_knowledge_id`；必须以 `KnowledgeIngestRequest` 重新校验 title/source/tags/content（trim 后非空、长度、tag 1..64 且最多 20 个），并校验 `chunk_count == split_knowledge_chunks(content).length()`；
  - 时间戳必须 `created_at_ms >= 0` 且 `updated_at_ms >= created_at_ms`；
  - 同一文档包内重复 id 拒绝；任一文档不合法时整包拒绝且不写入任何文档；成功返回按输入顺序的规范化文档（保留 id/timestamps）。

### R2 运行时导出与导入（additive）

- runtime 新增 `export_knowledge_bundle(data_dir, tag : String?) -> Result[KnowledgeExportBundle, OpforgeError]`：先按 shared 规则校验/规范化 tag；复用 `list_knowledge_documents`（跳过损坏项、按 id 升序）后调用 `build_knowledge_export_bundle`。
- runtime 新增 `import_knowledge_bundle(data_dir, request : KnowledgeImportRequest) -> Result[KnowledgeImportResult, OpforgeError]`：
  - 先调用 shared 校验文档包（失败时不进入锁、不写任何文件）；
  - `overwrite` 缺省或 false 为跳过模式，true 为覆盖模式；
  - 在单次 `with_data_lock` 内按文档包顺序处理每篇文档：目标 `knowledge/<id>.json` 不存在则原子写入并计入 `imported_documents`；存在且 `overwrite=false` 则跳过并计入 `skipped_existing_ids`；存在且 `overwrite=true` 则以文档包内容原子替换并计入 `imported_documents`；
  - `imported_documents` 与 `skipped_existing_ids` 均保持文档包内相对顺序，计数与数组长度一致；
  - 覆盖模式可修复损坏的同 id 文档文件；写入错误直接返回错误，不报告部分成功结果；已写入项采用原子替换，不回滚。

### R3 REST / MCP / CLI（additive）

- REST：
  - `GET /api/v1/knowledge/export`：可选查询参数 `tag`（trim 后 1..64），成功 200 `ApiResponse[KnowledgeExportBundle]`；`tag` 非法 400 `VALIDATION_ERROR`；非 GET 405；
  - `POST /api/v1/knowledge/import`：请求体 `KnowledgeImportRequest`（`{"bundle":{...},"overwrite":false}`，`overwrite` 可省略默认 false），成功 200 `ApiResponse[KnowledgeImportResult]`；非法 JSON 400 `INVALID_JSON`；结构/文档包/文档校验失败 400 `VALIDATION_ERROR`；非 POST 405；
  - `export`、`import` 作为知识路由保留字，不作文档 id。
- MCP：
  - 新增第 20 个工具 `knowledge_export(tag?)`（可选 `tag` 字符串参数；未知参数/类型错误返回校验错误）与第 21 个工具 `knowledge_import(bundle, overwrite?)`（必填 `bundle` JSON 对象、可选布尔 `overwrite`；未知参数/类型错误返回校验错误）；返回与 REST 相同载荷；
  - 工具面 19 → 21（9 平台 + 11 知识：ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats/export/import + `suggest_pipeline`）。
- CLI：
  - `opforge knowledge export [--tag tag]`：请求 `GET /api/v1/knowledge/export`，`--tag` 省略即导出全部；人类输出首行 `knowledge export: documents=X bundle_version=1.0`，随后每个文档一行 `document: <id> <title>`；`--json` 原样输出 API JSON（可直接重定向为备份文件）。
  - `opforge knowledge import --file <bundle.json> [--overwrite]`：读取本地导出包文件，解析为 `KnowledgeExportBundle` 后构造 `KnowledgeImportRequest` POST `/api/v1/knowledge/import`；文件缺失/非法 JSON/非文档包在本地返回错误；`--overwrite` 设置覆盖模式（缺省跳过已存在 id）；人类输出首行 `imported: X skipped: Y`，随后 `imported: <id> <title>` 与 `skipped: <id>` 行。
  - 保留既有 `knowledge` 子命令行为不变。

### R4 一致性

- 导出包导入到目标实例后，`knowledge list/page`、`knowledge get`、`stats` 与 `search` 可见导入文档；跳过模式下已有同 id 文档保持逐字段不变；覆盖模式下同 id 文档替换为导入文档；文档包内文档被拒绝时目标知识库无任何新增或改动。
- 导出包可跨实例迁移；同一实例导出→导入（跳过）返回 `imported_count=0` 且 `skipped_existing_ids` 含全部 id（受文档包上限 100 限制，超过 100 篇时须用 `--tag` 分组导出/导入）。
- 已保存流水线与运行记录不因导入发生变化；`SCHEMA_VERSION="1.0"` 与旧知识文件布局保持兼容。

## 验收标准（Given/When/Then）

- AC1 Given 知识库含多篇文档（含相同/不同标签），When 调用 shared 导出构造与 runtime 导出，Then 返回 `bundle_version="1.0"`、按 id 升序的 `documents`、`document_count` 一致；`tag` 精确过滤只保留带该标签文档；非法 tag 返回 `VALIDATION_ERROR`。
- AC2 Given 合法文档包，When 调用 shared `validate_knowledge_import_bundle`，Then 返回规范化文档；空包、超过 100 篇、重复 id、错误 `bundle_version`/`document_count`/`schema_version`、非法 id、非法 title/content/tags、错误 `chunk_count`、非法时间戳均返回 `VALIDATION_ERROR`。
- AC3 Given 目标实例已有同 id 文档，When 以 `overwrite=false` 导入，Then 已存在 id 进入 `skipped_existing_ids`，新 id 写入 `imported_documents`，既有文档逐字段不变且顺序确定；When 以 `overwrite=true` 导入，Then 同 id 文档被原子替换为导入文档；被拒绝的整包不产生任何写入。
- AC4 Given REST，When `GET /api/v1/knowledge/export[?tag=]` 与 `POST /api/v1/knowledge/import`，Then 分别返回 200 `ApiResponse[KnowledgeExportBundle]` / `ApiResponse[KnowledgeImportResult]`；非法 JSON 返回 400 `INVALID_JSON`，校验/结构错误返回 400 `VALIDATION_ERROR`；非 GET/POST 返回 405；`export`/`import` 为保留字并拒绝作为文档 id。
- AC5 Given MCP，When `tools/list`，Then 返回 21 个工具且包含 `knowledge_export`/`knowledge_import`；两工具 roundtrip、参数白名单/类型/边界/错误语义与 REST 一致。
- AC6 Given CLI，When `knowledge export [--tag]` 与 `knowledge import --file [--overwrite]`，Then 构造正确 HTTP 请求并格式化人类输出；本地拒绝缺文件、非法 JSON、非法 bundle；JSON 模式原样输出。
- AC7 Given e2e，When 执行导出、导入（跳过/覆盖）、stats/list/search 一致性检查与 MCP 对比，Then 跨入口闭环一致、被跳过已有文档不变、导入文档在 list/page/get/stats/search 可见；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。

## 非目标

- 清空知识库、按标签批量删除、回收站、更新历史/版本、全文过滤、配额管理。
- 持久化索引/缓存、压缩包/加密导出、多文件分片、导入冲突逐条合并（同一 id 仅支持跳过或整篇覆盖）。
- MCP 传输扩展（HTTP/SSE）、鉴权/TLS；改变旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页/批量删除/统计行为或 `SCHEMA_VERSION="1.0"`。
