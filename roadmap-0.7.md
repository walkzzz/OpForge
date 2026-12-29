# OpForge 0.7.x：知识库治理与 Agent 运维

基线：v0.6.3（`560a2881`）。0.6.x 已交付知识库/RAG、MCP Resources/Prompts、工作流建议、可选 LLM 适配与混合检索；0.7.x 聚焦知识库生命周期治理与后续 Agent 运维闭环。

状态：Sprint 30（v0.7.3 知识库按标签清理与清空）已于 2026-12-29 交付（v0.7.3，主提交 `e77ca3b`，annotated tag `d2e6ee2`，已推送 `walkzzz/OpForge` 并发布至 MoonBit 注册表 200 OK；[规格](specs/030-sprint-0.7.3-knowledge-purge/spec.md)、[验证](specs/030-sprint-0.7.3-knowledge-purge/verification.md)、[质量报告](docs/quality/sprint-0.7.3.md)）。Sprint 29（v0.7.2 知识库导出与导入）已于 2026-12-29 交付（v0.7.2，主提交 `9f6c361`，annotated tag `1f2d1f1`，已推送 `walkzzz/OpForge` 并发布至 MoonBit 注册表 200 OK；[规格](specs/029-sprint-0.7.2-knowledge-export-import/spec.md)、[验证](specs/029-sprint-0.7.2-knowledge-export-import/verification.md)、[质量报告](docs/quality/sprint-0.7.2.md)）。Sprint 28 已于 2026-12-29 交付（v0.7.1，主提交 `c98e5f7`，annotated tag `5d10c46`，已推送 `walkzzz/OpForge` 并发布至 MoonBit 注册表 200 OK；[规格](specs/028-sprint-0.7.1-knowledge-batch-stats/spec.md)、[验证](specs/028-sprint-0.7.1-knowledge-batch-stats/verification.md)、[质量报告](docs/quality/sprint-0.7.1.md)）；Sprint 27 已于 2026-12-28 交付（v0.7.0，主提交 `dca4bb7`；[规格](specs/027-sprint-0.7.0-knowledge-lifecycle/spec.md)、[验证](specs/027-sprint-0.7.0-knowledge-lifecycle/verification.md)、[质量报告](docs/quality/sprint-0.7.0.md)）。

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| 30 | 0.7.3 | 知识库按标签清理与清空 | 安全清理（`KnowledgePurgeRequest`/`KnowledgePurgeResult`、`POST /api/v1/knowledge/purge`、MCP `knowledge_purge`、CLI `knowledge purge [--tag] [--dry-run] [--confirm]`）；dry-run 预览、显式 confirm、损坏文件跳过计数、锁内删除；工具面 21 → 22 | 预览零删除；未确认实际删除被拒绝；按标签/清空仅删命中可读文档且跨入口一致；损坏文件保留；全门禁绿 |
| 27 | 0.7.0 | 知识库生命周期治理 | 知识列表分页/标签过滤（`KnowledgeListOptions`/`KnowledgeListPage`、`GET /api/v1/knowledge/page`、MCP `knowledge_list` 可选分页参数、CLI `knowledge list --page/--page-size/--tag`）；知识删除（`DELETE /api/v1/knowledge/{id}`、MCP `knowledge_delete`、CLI `knowledge delete`）；删除后列表/检索/回答/资源一致移除 | 分页与删除可经 REST/MCP/CLI 闭环；旧 `GET /api/v1/knowledge` 行为不变；删除文档不再出现在检索/回答/Resources；全门禁绿 |
| 29 | 0.7.2 | 知识库导出与导入 | 可移植文档包（`KnowledgeExportBundle`、`KnowledgeImportRequest`/`KnowledgeImportResult`、`GET /api/v1/knowledge/export?tag=`、`POST /api/v1/knowledge/import`、MCP `knowledge_export`/`knowledge_import`、CLI `knowledge export [--tag]`/`knowledge import --file [--overwrite]`）；跳过/覆盖已有 id、整包校验与原子写入；工具面 19 → 21 | 导出→导入跨实例迁移闭环；跳过不改既有文档、覆盖替换同 id；非法包无写入；全门禁绿 |
| 28 | 0.7.1 | 知识库批量治理与统计 | 批量删除（`KnowledgeBatchDeleteRequest`/`KnowledgeBatchDeleteResult`、`POST /api/v1/knowledge/batch-delete`、MCP `knowledge_batch_delete`、CLI `knowledge batch-delete --ids`）；文档/标签统计（`KnowledgeStats`/`KnowledgeTagSummary`、`GET /api/v1/knowledge/stats`、MCP `knowledge_stats`、CLI `knowledge stats`）；工具面 17 → 19 | 批量删除支持部分缺失报告且全入口清理一致；stats 与分页/删除数一致；旧列表、单删与 `SCHEMA_VERSION` 兼容；全门禁绿 |

## 0.7.3 范围

- In scope：`shared/knowledge.mbt` 清理请求/选项/结果模型与校验；`runtime/knowledge_store.mbt` 预览扫描、损坏计数、按标签或全量锁内删除；REST `POST /api/v1/knowledge/purge`；MCP `knowledge_purge(tag?, dry_run?, confirm?)`（工具面 21 → 22）；CLI `knowledge purge [--tag] [--dry-run] [--confirm]`；e2e 覆盖预览、未确认拒绝、按标签清理、清空全部与跨入口一致性。
- Out of scope：回收站/恢复、更新历史/版本、全文过滤、配额管理、定时清理策略；删除或修复损坏文件；压缩包/加密导出、多文件分片；倒排索引/缓存；鉴权/TLS、MCP 传输扩展。
- 兼容性：旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页、批量删除/统计、导出/导入、`SCHEMA_VERSION="1.0"`、既有 21 个工具与 `<data_dir>/knowledge/<id>.json` 布局不变；`purge` 作为知识路由保留字不作文档 id。
- 退出标志：dry-run 不写盘不删文件并报告命中 id 与损坏条目数；实际删除缺 `confirm=true` 返回 `VALIDATION_ERROR` 且零删除；按标签精确命中与全量清空均只删除命中可读文档、保留未命中与损坏文件；清理后 list/get/stats/search/answer/MCP Resources/导出一致移除；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。

## 0.7.2 范围

- In scope：`shared/knowledge.mbt` 可移植文档包/导入请求/结果模型、标签过滤与整包校验纯函数；`runtime/knowledge_store.mbt` 导出与单次锁内导入（跳过/覆盖模式、保留文档顺序）；REST `GET /api/v1/knowledge/export`、`POST /api/v1/knowledge/import`；MCP `knowledge_export(tag?)`、`knowledge_import(bundle, overwrite?)`（工具面 19 → 21）；CLI `knowledge export [--tag]`、`knowledge import --file <bundle.json> [--overwrite]`；e2e 覆盖导出→导入、标签过滤、跳过/覆盖、非法包拒绝、stats/list/search 一致性。
- Out of scope：清空知识库/按标签批量删除/回收站、更新历史/版本、全文过滤、配额管理；压缩包/加密导出、多文件分片、逐字段合并；倒排索引/缓存；鉴权/TLS、MCP 传输扩展。
- 兼容性：旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页、批量删除/统计、`SCHEMA_VERSION="1.0"`、既有 19 个工具与 `<data_dir>/knowledge/<id>.json` 布局不变；`export`、`import` 作为知识路由保留字不作文档 id。
- 退出标志：同一实例导出→导入（跳过）零写入且全部 id 进入 skipped；覆盖模式替换同 id；非法/超限/重复/损坏文档包 400 且无任何写入；导入文档在 list/page/get/stats/search 可见且 MCP/CLI/REST 一致；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。

## 0.7.1 范围

- In scope：`shared/knowledge.mbt` 批量删除请求/结果/统计模型与纯函数；`runtime/knowledge_store.mbt` 单次锁内批量删除与统计读取；REST `POST /api/v1/knowledge/batch-delete`、`GET /api/v1/knowledge/stats`；MCP `knowledge_batch_delete(ids)`、`knowledge_stats`（工具面 17 → 19）；CLI `knowledge batch-delete --ids a,b`、`knowledge stats`；e2e 覆盖批删部分缺失、非法请求、清理一致性与 stats。
- Out of scope：清空知识库/按标签批量删除/回收站、删除确认、更新历史/版本、全文过滤、配额管理；倒排索引/缓存、导入导出；鉴权/TLS、MCP 传输扩展。
- 兼容性：旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条 `DELETE /api/v1/knowledge/{id}`、`SCHEMA_VERSION="1.0"` 与持久化布局不变；`stats`、`batch-delete` 作为知识路由保留字，不作文档 id。
- 退出标志：批量删除部分缺失返回 `deleted_documents`/`missing_ids`，非法/重复/空 ids 400 且无删除；stats 文档/分块/标签计数与 list/删除一致；批量删除后 list/search/hybrid-search/answer/Resources 一致不可见；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。

## 0.7.0 范围

- In scope：`shared/knowledge.mbt` 列表选项校验与纯分页/标签过滤函数；`runtime/knowledge_store.mbt` 分页读取与加锁删除；REST `GET /api/v1/knowledge/page?page=&page_size=&tag=`、`DELETE /api/v1/knowledge/{id}`；MCP `knowledge_list` 可选 `page`/`page_size`/`tag` 与新增 `knowledge_delete`（工具面 16 → 17）；CLI `knowledge list [--page --page-size --tag]` 与 `knowledge delete <id>`；e2e 覆盖分页、删除及与检索/回答/MCP Resources 的一致性。
- Out of scope：倒排索引/向量库持久化缓存、批量删除/清空、知识更新历史/版本、鉴权/TLS、知识列表全文过滤（仅按标签精确过滤）、MCP 传输扩展。
- 兼容性：旧 `GET /api/v1/knowledge` 仍返回 `Array[KnowledgeDocument]`（全部文档、按 id 升序）；MCP `knowledge_list` 无分页参数时仍返回数组；`SCHEMA_VERSION` 保持 `"1.0"`，持久化布局不变；`page` 保留为知识路由保留字，不作文档 id。
- 退出标志：带参数分页/标签过滤与删除经 REST/MCP/CLI 与 e2e 验证；删除文档在 list/page/search/hybrid-search/answer 与 `opforge://knowledge/<id>` 资源中均不可见；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。