# Sprint 29（v0.7.2）：知识库导出与导入

- 规格包：`specs/029-sprint-0.7.2-knowledge-export-import/`
- 档位：M（扩展 `shared` 导出/导入包模型与整包校验、`runtime` 导出与单次锁内导入、HTTP REST 路由、MCP 两工具与 CLI 两命令；全部新增为 additive；不改旧列表数组行为、无参 `knowledge_list`、单条/批量删除、分页/统计、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.1 发布后回写提交 `a2e95b2247c078658e2f59ba6e160546a4b4b537`（tag `v0.7.1` → `c98e5f7`）
- 路线图：`roadmap-0.7.md`（Sprint 29；0.7.x 知识库治理与 Agent 运维主线）
- 收口日期：2026-12-29

## 交付

1. **导出/导入模型与校验**（`shared/knowledge.mbt`）：
   - 新增 `KNOWLEDGE_BUNDLE_VERSION="1.0"`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS=100`、`KnowledgeExportBundle { bundle_version, document_count, documents }`、`KnowledgeImportRequest { bundle, overwrite? }`、`KnowledgeImportResult { imported_documents, skipped_existing_ids, imported_count, skipped_count }`（Eq/Debug/ToJson/FromJson）。
   - `normalize_knowledge_tag_filter`：省略/null→None；存在则 trim 后 1..64 字符，非法 `VALIDATION_ERROR`（消息 `knowledge tag filter must be 1..64 non-empty characters`）。
   - `build_knowledge_export_bundle`：可选 tag 精确过滤（`document.tags.contains(tag)`）、保持输入顺序、bundle_version 固定、document_count=选中数量。
   - `validate_knowledge_import_bundle`：校验 bundle_version、`document_count==documents.length()`、文档数 1..100；逐文档校验 `schema_version="1.0"`、合法 id、`created_at_ms>=0` 且 `updated_at_ms>=created_at_ms`、经 ingest 规则重建 title/source/tags/content 并校验 `chunk_count`；拒绝重复 id；任一失败整包 `VALIDATION_ERROR`，成功返回按输入顺序规范化文档并保留原时间戳。
2. **运行时**（`runtime/knowledge_store.mbt`）：
   - `export_knowledge_bundle`：先验证 tag，再调用 `list_knowledge_documents`（按 id 升序、跳过损坏）构造文档包。
   - `import_knowledge_bundle`：先 shared 整包校验（失败不进锁不写盘）；单次 `with_data_lock` 内按包顺序处理，文件不存在或 `overwrite=true` 时 `save_knowledge_document_unlocked` 原子写入并进入 `imported_documents`，存在且 `overwrite=false` 进入 `skipped_existing_ids`；计数与数组长度一致；覆盖可修复损坏同 id 文件，写错误直接返回 Err。
3. **HTTP REST**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - `GET /api/v1/knowledge/export[?tag=]` 返回 200 `ApiResponse[KnowledgeExportBundle]`；非法/空标签 400 `VALIDATION_ERROR`；非 GET 405。
   - `POST /api/v1/knowledge/import` body `KnowledgeImportRequest` 返回 200 `ApiResponse[KnowledgeImportResult]`；非法 JSON 400 `INVALID_JSON`；结构/整包/文档非法 400 `VALIDATION_ERROR`；非 POST 405。
   - `export`、`import` 作为知识路由保留字不作文档 id；抽取 `resolve_knowledge_reserved_route`/`get_only_route` 控制复杂度。
4. **MCP**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 19 → 21：新增第 20 个工具 `knowledge_export(tag?)`（可选字符串 tag，白名单 `tag`）与第 21 个工具 `knowledge_import(bundle, overwrite?)`（必填 bundle JSON 对象、可选布尔 overwrite，白名单 `bundle`/`overwrite`）；返回与 REST 相同载荷，未知参数/类型错误/坏包校验错误。
   - `initialize.instructions` 同步导出/导入描述；`call_extended_tool` 接入两 handler；新增 `opt_bool_field` 与 `required_knowledge_bundle_field` helper。
5. **CLI**（`cmd/main/cli.mbt`）：
   - `knowledge export [--tag tag]`：GET export；人类首行 `knowledge export: documents=X bundle_version=1.0`，随后每文档 `document: <id> <title>`；`--json` 原样输出 API JSON。
   - `knowledge import --file <bundle.json> [--overwrite]`：读取本地导出包（原始 bundle 或 `ApiResponse` 包装均可），解析为 `KnowledgeExportBundle` 后构造 `KnowledgeImportRequest` POST import；文件缺失/非法 JSON/非文档包本地报错；人类首行 `imported: X skipped: Y`，随后 `imported: <id> <title>` 与 `skipped: <id>` 行。
6. **测试与 e2e**：
   - `shared/knowledge_test.mbt` 新增 2 个测试；`runtime/knowledge_store_wbtest.mbt` 新增异步测试；`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt` 扩展新测试；MCP 工具面断言更新为 21。
   - `scripts/e2e.sh`：0.7.2 REST/CLI 导出全部/标签过滤/非法标签/非法 JSON/405、跳过/覆盖/坏整包零写入/坏文件本地拒绝/API 包装回灌与 MCP id 50–57 导出/导入/跳过/恢复/校验错误/清理。
7. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/029/`、`docs/quality/sprint-0.7.2.md`、`sprints-0.7/sprint-0.7.2.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.7.2`。

## 验证（详见 specs/029 verification.md）

- `moon check --deny-warn --target all` exit 0；native **469/469**（基线 462，+7）；wasm **174/174**；wasm-gc **174/174**；js **176/176**
- 业务覆盖 **7870/8989 = 87.55%**（基线 7621/8734 = 87.26%，+0.29pp；floor 80% PASS）
- 复杂度 68 文件/1060 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **97.29%**（215/221，9 个产品文件）PASS
- e2e exit 0（`.csiv/s29-e2e-final.txt`：`knowledge export REST/CLI ok: 5 2`、`knowledge import skip and overwrite ok: 5`、`mcp knowledge_export ok: 1`、`mcp knowledge_import skip ok`、`mcp knowledge_import restore ok`、`e2e completed successfully`）
- 定向变异：导出过滤/整包校验/运行时覆盖/后端标签/MCP 布尔/CLI 标签手工定向变异 **7/7 KILLED**（0 存活 / 0 INVALID），恢复后 sha256 一致

## 发布

- 主提交：`9f6c361078b3dca54658e76177baced73ad4b6cb`（`Sprint 29 (v0.7.2): knowledge export and import`）
- tag：本地 annotated `v0.7.2`（对象 `1f2d1f16f4ad4de141730508c078041d4429bf6e`）→ `9f6c361078b3dca54658e76177baced73ad4b6cb`；GitHub tag `v0.7.2` → `9f6c361078b3dca54658e76177baced73ad4b6cb`
- push：Git Data API 校验 tree `a6da20fb456d5be674a0e44e119ecc6cf61cd2bb` 与 commit 一致，41 blobs，`main -> 9f6c361078b3dca54658e76177baced73ad4b6cb`（exit 0）
- publish：`moon publish` exit 0，`walkzzz-opforge-0.7.2.zip` 解包二次 check 通过，Server status 200 OK
- 证据：`.csiv/s29-push-out.txt`、`.csiv/s29-push-rc.txt`、`.csiv/s29-publish-out.txt`、`.csiv/s29-publish-rc.txt`；详见 `specs/029-sprint-0.7.2-knowledge-export-import/verification.md` RELEASE。
- 发布回写提交：见 `git log` 中 `Sprint 29 docs: record v0.7.2 release evidence`。

## 已知边界

- 导出/导入单包限制 1..100 篇，超过时需按 tag 分组导出/导入；不提供清空/按标签批删、回收站/确认、更新历史、全文过滤、配额管理、压缩/加密导出、多文件分片或后台索引缓存。
- 导出跳过损坏文档，导入不做隐式修复损坏文档之外的内容变更；跳过模式保持已有同 id 文档逐字段不变，覆盖模式原子替换（可修复同 id 损坏文件），非法整包不进入锁零写入。
- 工具面 21（9 平台 + 11 知识 + `suggest_pipeline`）；旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条/批量删除、分页/统计与 `SCHEMA_VERSION="1.0"` 保持兼容；`export`、`import` 为知识路由保留字。
