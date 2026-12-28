# Sprint 27 (v0.7.0) 规格：知识库生命周期治理

## 背景与现行事实

- 知识库位于 `<data_dir>/knowledge/<id>.json`；`shared.KnowledgeDocument` 带 `schema_version="1.0"`。
- 现有读取入口：REST `GET /api/v1/knowledge`（返回全部文档数组）、`GET /api/v1/knowledge/{id}`；MCP `knowledge_list`（无参数返回数组）、`knowledge_get`；CLI `knowledge list|get`。
- 现有检索/回答入口：`knowledge_search`、`knowledge_answer`、`knowledge_hybrid_search` 每次从磁盘读取文档；MCP Resources `opforge://knowledge/<id>` 读取持久化文档。
- 当前无分页/标签过滤，也无删除入口，`docs/known-issues.md` 已登记该边界。

## 本次变更（delta）

### R1 列表分页与标签过滤（additive）

- 新增 shared 模型：`KnowledgeListOptions { page, page_size, tag? }`、`KnowledgeListPage { documents, total, page, page_size, has_more }`（Eq/Debug/ToJson/FromJson）。
- 常量：`DEFAULT_KNOWLEDGE_PAGE_SIZE=20`、`MAX_KNOWLEDGE_PAGE_SIZE=100`、`MAX_KNOWLEDGE_PAGE=100000`。
- `validate_knowledge_list_options(page?, page_size?, tag?)`：
  - `page` 缺省 1，范围 1..100000；
  - `page_size` 缺省 20，范围 1..100；
  - `tag` 可选：trim 后非空且 ≤64 字符；非法返回 `VALIDATION_ERROR`。
- `paginate_knowledge_documents(documents, options)`：先按 `tag` 精确匹配文档 tags 过滤（缺省不过滤），再按输入顺序切页；`total` 为过滤后总数，`has_more` 表示当前页后仍有匹配文档。
- REST 新增 `GET /api/v1/knowledge/page?page=&page_size=&tag=`，响应 `ApiResponse[KnowledgeListPage]`；缺失/空参数使用默认值，非法整数或越界返回 400 `VALIDATION_ERROR`；非 GET 405。`page` 作为保留字不得作为文档 id。
- MCP `knowledge_list` 新增可选参数 `page`/`page_size`/`tag`：三者皆缺省时保持旧行为返回数组；任一存在时返回 `KnowledgeListPage` JSON。参数白名单、类型与边界校验。
- CLI `knowledge list` 新增 `--page`/`--page-size`/`--tag`：无任一选项时走旧 `GET /api/v1/knowledge` 与旧输出；任一存在时走 `GET /api/v1/knowledge/page?...` 并格式化分页摘要。

### R2 删除（additive）

- runtime `delete_knowledge_document(data_dir, id)`：校验 id；在 `with_data_lock` 锁内加载文档（不存在 404，非法 id 400），删除文件；失败返回内部错误；成功返回被删除的 `KnowledgeDocument`。
- REST `DELETE /api/v1/knowledge/{id}` → 200 `ApiResponse[KnowledgeDocument]`；不存在 404；`GET` / 分页路由保持原行为；其他方法 405。
- MCP 新增 `knowledge_delete(id)`（工具面 16 → 17；9 平台工具 + 7 知识工具 + `suggest_pipeline`），返回被删除文档 JSON；缺失/非法返回统一错误。
- CLI 新增 `knowledge delete <id>` 走 `DELETE /api/v1/knowledge/{id}`，JSON 与人类输出复用文档格式化。

### R3 一致性

- 删除后该文档不再出现在 `GET /api/v1/knowledge`、分页列表、`knowledge_search`、`knowledge_hybrid_search`、`knowledge_answer` 引用中，也不再作为 MCP Resource `opforge://knowledge/<id>` 可读；重复删除返回 404。
- 已保存流水线/运行记录不因知识删除而修改（RAG 证据为生成时快照）。

## 验收标准（Given/When/Then）

- AC1 Given 25 条文档且带标签，When GET `/api/v1/knowledge/page?page=2&page_size=10&tag=agent`，Then 返回第 2 页匹配文档、`total`/`has_more` 正确且按 id 升序。
- AC2 Given 非法 page/page_size/tag 或非整数参数，When 调用分页路由，Then 400 `VALIDATION_ERROR`；`GET /api/v1/knowledge` 仍返回完整数组。
- AC3 Given 存在文档，When `DELETE /api/v1/knowledge/{id}`，Then 200 返回被删文档；再次 DELETE 或 GET 返回 404；删除后 search/hybrid/answer 无该文档，MCP resource 不可读且不在 list 中。
- AC4 Given MCP `knowledge_list` 无分页参数，Then 返回数组保持旧行为；带 page/page_size/tag 返回分页对象且非法参数 `VALIDATION_ERROR`；`knowledge_delete` 成功与缺失错误符合契约。
- AC5 Given CLI `knowledge list` 无参数与带分页选项，Then 前者路径/输出保持旧行为，后者调用分页路由并格式化摘要；`knowledge delete <id>` 发送 DELETE 并格式化为文档摘要。
- AC6 e2e 覆盖上述 REST/MCP/CLI 闭环与 HTTP/MCP 分页结果逐字段一致。

## 非目标

- 倒排索引/持久化缓存、全文过滤、批量删除/清空、版本历史、鉴权/TLS、MCP 传输扩展。