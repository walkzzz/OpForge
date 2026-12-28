# OpForge 0.7.x：知识库治理与 Agent 运维

基线：v0.6.3（`560a2881`）。0.6.x 已交付知识库/RAG、MCP Resources/Prompts、工作流建议、可选 LLM 适配与混合检索；0.7.x 聚焦知识库生命周期治理与后续 Agent 运维闭环。

状态：Sprint 27 已于 2026-12-28 交付（v0.7.0，主提交 `dca4bb7`；[规格](specs/027-sprint-0.7.0-knowledge-lifecycle/spec.md)、[验证](specs/027-sprint-0.7.0-knowledge-lifecycle/verification.md)、[质量报告](docs/quality/sprint-0.7.0.md)）。

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| 27 | 0.7.0 | 知识库生命周期治理 | 知识列表分页/标签过滤（`KnowledgeListOptions`/`KnowledgeListPage`、`GET /api/v1/knowledge/page`、MCP `knowledge_list` 可选分页参数、CLI `knowledge list --page/--page-size/--tag`）；知识删除（`DELETE /api/v1/knowledge/{id}`、MCP `knowledge_delete`、CLI `knowledge delete`）；删除后列表/检索/回答/资源一致移除 | 分页与删除可经 REST/MCP/CLI 闭环；旧 `GET /api/v1/knowledge` 行为不变；删除文档不再出现在检索/回答/Resources；全门禁绿 |

## 0.7.0 范围

- In scope：`shared/knowledge.mbt` 列表选项校验与纯分页/标签过滤函数；`runtime/knowledge_store.mbt` 分页读取与加锁删除；REST `GET /api/v1/knowledge/page?page=&page_size=&tag=`、`DELETE /api/v1/knowledge/{id}`；MCP `knowledge_list` 可选 `page`/`page_size`/`tag` 与新增 `knowledge_delete`（工具面 16 → 17）；CLI `knowledge list [--page --page-size --tag]` 与 `knowledge delete <id>`；e2e 覆盖分页、删除及与检索/回答/MCP Resources 的一致性。
- Out of scope：倒排索引/向量库持久化缓存、批量删除/清空、知识更新历史/版本、鉴权/TLS、知识列表全文过滤（仅按标签精确过滤）、MCP 传输扩展。
- 兼容性：旧 `GET /api/v1/knowledge` 仍返回 `Array[KnowledgeDocument]`（全部文档、按 id 升序）；MCP `knowledge_list` 无分页参数时仍返回数组；`SCHEMA_VERSION` 保持 `"1.0"`，持久化布局不变；`page` 保留为知识路由保留字，不作文档 id。
- 退出标志：带参数分页/标签过滤与删除经 REST/MCP/CLI 与 e2e 验证；删除文档在 list/page/search/hybrid-search/answer 与 `opforge://knowledge/<id>` 资源中均不可见；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。