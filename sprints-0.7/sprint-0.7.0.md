# Sprint 27（v0.7.0）：知识库生命周期治理

- 规格包：`specs/027-sprint-0.7.0-knowledge-lifecycle/`
- 档位：M（扩展 `shared` 知识列表分页/标签过滤模型、`runtime` 分页读取与锁内删除、HTTP REST 路由、MCP 工具与 CLI 命令；全部新增为 additive；不改旧列表数组行为、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.3 发布后回写提交 `91d735d3ddbd5dbdc618789ea7d8a53a60cef495`（tag `v0.6.3` → `560a288`）
- 路线图：`roadmap-0.7.md`（Sprint 27；0.7.x 知识库治理与 Agent 运维主线）
- 收口日期：2026-12-28

## 交付

1. **分页与标签过滤模型**（`shared/knowledge.mbt`）：
   - 新增 `KnowledgeListOptions { page, page_size, tag? }`、`KnowledgeListPage { documents, total, page, page_size, has_more }`（Eq/Debug/ToJson/FromJson）。
   - 常量 `DEFAULT_KNOWLEDGE_PAGE_SIZE=20`、`MAX_KNOWLEDGE_PAGE_SIZE=100`、`MAX_KNOWLEDGE_PAGE=100000`；`validate_knowledge_list_options` 校验 page 1..100000（默认 1）、page_size 1..100（默认 20）、tag trim 后非空 ≤64 字符，非法返回 `VALIDATION_ERROR`。
   - `paginate_knowledge_documents` 按 tag 精确匹配文档 tags 过滤后保序切页，`total` 为过滤后总数，`has_more` 表示后续仍有匹配文档。
2. **运行时**（`runtime/knowledge_store.mbt`）：
   - `list_knowledge_page` 分页读取；`delete_knowledge_document` 先校验 id，在 `with_data_lock` 锁内加载并删除 `<data_dir>/knowledge/<id>.json`，缺失返回 NotFound（404）、非法 id 返回 ValidationError（400）、成功返回被删文档。
3. **HTTP REST**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - `GET /api/v1/knowledge/page?page=&page_size=&tag=` 返回 `ApiResponse[KnowledgeListPage]`；非法/空整数或越界返回 400 `VALIDATION_ERROR`；非 GET 405。
   - `DELETE /api/v1/knowledge/{id}` 返回 200 `ApiResponse[KnowledgeDocument]`；缺失 404；重复删除 404；其他方法 405；`page` 作为知识路由保留字不作文档 id。
   - 旧 `GET /api/v1/knowledge` 仍返回完整文档数组；抽取 `is_knowledge_reserved_id` 与 `resolve_knowledge_item_route` 控制路由解析复杂度。
4. **MCP**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 16 → 17：`knowledge_list` schema 新增可选 `page`/`page_size`/`tag`，任一存在时返回 `KnowledgeListPage` JSON、三者皆缺省保持旧数组；新增 `knowledge_delete(id)` 返回被删文档，缺失 `NOT_FOUND`、非法 `VALIDATION_ERROR`。
   - 校验白名单、字段类型与边界；删除后 `resources/read opforge://knowledge/<id>` 返回 `RPC_RESOURCE_NOT_FOUND`。
5. **CLI**（`cmd/main/cli.mbt`）：
   - `knowledge list [--page N] [--page-size N] [--tag T]`：无选项仍走旧 `GET /api/v1/knowledge` 与旧人类输出；带选项校验后走 `/api/v1/knowledge/page` 并格式化 `total/page/page_size/has_more` 与每行文档。
   - `knowledge delete <id>` 发送 DELETE 并复用文档 JSON/人类格式化。
6. **测试与 e2e**：
   - `shared/knowledge_test.mbt` 新增 3 个测试（选项边界与 JSON、标签过滤与稳定切页、25 条带标签文档跨页 total/has_more/顺序）。
   - `runtime/knowledge_store_wbtest.mbt` 新增异步生命周期测试（分页、删除、非法/缺失与检索清理）。
   - `backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`、`cmd/main/main_wbtest.mbt` 扩展新断言。
   - `scripts/e2e.sh`：0.7.0 分页/标签/非法 page/删除/检索与列表清理段；MCP id 34–41 分页、非法 page、CLI/MCP 分页逐字段一致、delete、资源不可读与 tag cleanup total 0。
7. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/027/`、`docs/quality/sprint-0.7.0.md`、`sprints-0.7/sprint-0.7.0.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.7.0`。

## 验证（详见 specs/027 verification.md）

- `moon check --deny-warn --target all` exit 0；native **457/457**（基线 453，+4）；wasm **170/170**；wasm-gc **170/170**；js **172/172**
- 业务覆盖 **7456/8566 = 87.04%**（基线 7296/8391 = 86.95%，+0.09pp；floor 80% PASS）
- 复杂度 68 文件/1020 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **88.21%**（434/492，11 个产品文件）PASS
- e2e exit 0（`.csiv/s27-e2e-final.txt`：`knowledge page one ok: 2`、`knowledge page two ok: 2`、`deleted knowledge search cleanup ok: 1`、`knowledge delete list cleanup ok: 1`、`http/mcp knowledge_list consistency ok`、`e2e completed successfully`）
- 定向变异：新增分页/标签过滤/边界校验核心逻辑手工定向变异 **6/6 KILLED**（0 存活 / 0 INVALID），恢复后 sha256 一致

## 发布

- 主提交 `dca4bb76b44a4f9e082023f7c29a00f828b7403e`；本地 annotated tag `v0.7.0`（`b68e32deae5c05f2f24a6cacc3940c47264e4cf1` → `dca4bb7`）。
- GitHub Git Data API 外发：42 blobs、tree `195918dd077711dca3d8979cc4709230bbaa7679` 与本地 tree/commit 一致，`main` `91d735d` → `dca4bb7`，远端 tag `v0.7.0` 指向 `dca4bb7`；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/027-sprint-0.7.0-knowledge-lifecycle/verification.md` RELEASE）。

## 已知边界

- 分页为按标签精确过滤后在内存中按 id 升序切片，不支持全文过滤；`page` 保留为知识路由字。
- 删除仅支持单条且无需确认，无批量删除/清空、更新历史/版本、配额管理或后台索引缓存；删除后已保存流水线与运行记录中的 RAG 证据快照不回溯修改。
- 删除与检索均实时读盘，无缓存失效机制；工具面 17（9 平台 + 7 知识 + `suggest_pipeline`），旧 REST/CLI/MCP 无参数行为与 `SCHEMA_VERSION="1.0"` 保持兼容。