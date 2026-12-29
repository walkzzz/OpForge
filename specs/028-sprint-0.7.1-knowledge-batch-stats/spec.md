# Sprint 28 (v0.7.1) 规格：知识库批量删除与统计

## 背景与现行事实

- 0.7.0 已交付单条知识删除与分页/标签过滤：`DELETE /api/v1/knowledge/{id}`、MCP `knowledge_delete`、CLI `knowledge delete`、`knowledge_list` 分页。
- 现有批量清理需要客户端逐条 DELETE；Agent 也无法在不拉取全部文档的情况下获知文档/分块/标签规模。
- 知识库仍无批量删除、文档/标签统计、持久化索引；`GET /api/v1/knowledge`、`knowledge_list` 无参数行为与 `SCHEMA_VERSION="1.0"` 必须保持兼容。

## 本次变更（delta）

### R1 批量删除（additive）

- shared 新增常量 `MAX_KNOWLEDGE_BATCH_DELETE = 100`，请求模型 `KnowledgeBatchDeleteRequest { ids : Array[String] }` 与结果模型 `KnowledgeBatchDeleteResult { deleted_documents : Array[KnowledgeDocument], missing_ids : Array[String], deleted_count : Int32, missing_count : Int32 }`（均 Eq/Debug/ToJson/FromJson）。
- `validate_knowledge_batch_delete_ids(ids : Array[String]) -> Result[Array[String], OpforgeError]`：
  - `ids` 长度必须为 1..100，否则 `VALIDATION_ERROR`；
  - 每个 id 必须满足 `is_valid_knowledge_id`（不做 trim，与单条删除一致）；
  - 重复 id 拒绝并返回 `VALIDATION_ERROR`。
- runtime 新增 `batch_delete_knowledge_documents(data_dir, ids)`：
  - 先校验 ids；在单次 `with_data_lock` 内按请求顺序处理；
  - 已存在文档删除并加入 `deleted_documents`；不存在 id 加入 `missing_ids`；其它读取/删除错误直接返回错误；
  - 返回 `KnowledgeBatchDeleteResult`，其中 `deleted_count`/`missing_count` 与数组长度一致；
  - 部分缺失视为成功（200/正常结果），不因缺失回滚已删除文档；重复/非法/空请求在进入锁前返回 `VALIDATION_ERROR`。
- REST 新增 `POST /api/v1/knowledge/batch-delete`（body `{ids:[...]}`），成功 200 `ApiResponse[KnowledgeBatchDeleteResult]`；非 POST 405；非法 JSON/ids 400 `VALIDATION_ERROR`；`batch-delete` 作为知识路由保留字。
- MCP 新增第 18 个工具 `knowledge_batch_delete(ids)`（需数组 1..100 字符串；返回与 REST 相同结果）；缺失/非法/重复返回统一错误语义（缺失 id 进入 `missing_ids` 而非 tool error）。工具面 17 → 18。
- CLI 新增 `opforge knowledge batch-delete --ids id1,id2`：逗号分隔 id（各段 trim 后非空），调用批量删除端点；JSON 原样输出，人类输出 `deleted: X missing: Y` 加被删文档/缺失 id 列表。

### R2 知识库统计（additive）

- shared 新增 `KnowledgeTagSummary { tag : String, document_count : Int32 }`、`KnowledgeStats { document_count : Int32, chunk_count : Int32, tag_count : Int32, tags : Array[KnowledgeTagSummary] }`（Eq/Debug/ToJson/FromJson）。
- `summarize_knowledge_documents(documents)`：`document_count` 为文档数，`chunk_count` 为各文档 `chunk_count` 之和，`tag_count` 为去重标签数，`tags` 按文档 tags 计数（同一文档内重复标签只计一次）并按 tag 字典序升序。
- runtime 新增 `get_knowledge_stats(data_dir)`：复用 `list_knowledge_documents`（损坏文档跳过）后调用 shared 汇总。
- REST 新增 `GET /api/v1/knowledge/stats`，成功 200 `ApiResponse[KnowledgeStats]`；非 GET 405；`stats` 作为知识路由保留字。
- MCP 新增第 19 个工具 `knowledge_stats`（无参数，拒绝未知字段）。
- CLI 新增 `opforge knowledge stats`，调用 stats 端点；人类输出 `documents: X chunks: Y tags: Z` 加每行 `tag: count`。
- 工具面 17 → 19（9 平台 + 9 知识：ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats + `suggest_pipeline`）。

### R3 一致性

- 批量删除返回被删文档后，这些文档不再出现在 `GET /api/v1/knowledge`、分页、list、search/hybrid-search/answer 引用、MCP Resources 与 stats 计数中。
- 已保存流水线/运行记录不因批量删除回溯修改；缺失 id 不影响成功删除项；重复删除返回的缺失 id 语义稳定。

## 验收标准（Given/When/Then）

- AC1 Given 合法 ids（1..100、唯一、合法格式），When 调用批量删除，Then 返回 `deleted_documents/missing_ids/deleted_count/missing_count`，现有文档被删除、缺失 id 被报告，顺序确定。
- AC2 Given 空 ids、超过 100、重复 id、非法 id 或非法 JSON，When 调用 REST/MCP/CLI，Then 返回 400 / `VALIDATION_ERROR`，不删除任何文档。
- AC3 Given 持久化/随包文档混合知识库，When 调用 stats，Then 返回文档数、分块总数、去重标签数及按 tag 升序的每标签文档计数；同一文档重复 tag 只计一次。
- AC4 Given CLI，When `knowledge stats` 与 `knowledge batch-delete --ids a,b`，Then 分别请求 `GET /api/v1/knowledge/stats` / `POST /api/v1/knowledge/batch-delete` 并格式化人类输出；JSON 模式原样输出。
- AC5 Given MCP，When `tools/list`，Then 返回 19 个工具并包含 `knowledge_batch_delete`/`knowledge_stats`；两工具 roundtrip、参数白名单/类型/边界与错误语义符合契约。
- AC6 Given e2e，When 执行 stats、批删（含缺失）、非法请求与后续 list/search/resources 检查，Then REST/MCP/CLI 闭环一致且删除项在各入口消失。

## 非目标

- 清空知识库、按标签批量删除、删除确认/回收站、更新历史/版本、全文过滤、配额管理。
- 倒排索引/持久化缓存、知识库导入导出、MCP 传输扩展、鉴权/TLS。
- 改变旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页行为或 `SCHEMA_VERSION="1.0"`。