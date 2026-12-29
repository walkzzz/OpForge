# Sprint 30（v0.7.3）：知识库按标签清理与清空

- 规格包：`specs/030-sprint-0.7.3-knowledge-purge/`
- 档位：M（扩展 `shared` 清理模型与校验、`runtime` 预览扫描/损坏计数/锁内清理、HTTP REST 路由、MCP 第 22 工具与 CLI 新命令；全部新增为 additive；不改旧知识 REST/MCP/CLI 行为、既有 21 工具、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.2 发布后回写提交 `9f54501b640a5b41b8d9792761230828691cfbd3`（tag `v0.7.2` → `9f6c361`）
- 路线图：`roadmap-0.7.md`（Sprint 30；0.7.x 知识库治理与 Agent 运维主线）
- 收口日期：2026-12-29

## 交付

1. **清理模型与校验**（`shared/knowledge.mbt`）：
   - 新增 `KnowledgePurgeRequest { tag?, dry_run?, confirm? }`、`KnowledgePurgeOptions { tag?, dry_run }`、`KnowledgePurgeResult { dry_run, tag?, matched_ids, deleted_ids, deleted_count, skipped_corrupt_count }`（Eq/Debug；请求/结果带 ToJson/FromJson）。
   - `validate_knowledge_purge_request`：`tag` 复用 `normalize_knowledge_tag_filter`（省略/null→None，否则 trim 后 1..64 字符，非法 `VALIDATION_ERROR`）；`dry_run`/`confirm` 缺省 false；非 dry-run 必须 `confirm=true`，否则 `VALIDATION_ERROR`（消息 `knowledge purge requires confirm=true unless dry_run=true`）。
2. **运行时**（`runtime/knowledge_store.mbt`）：
   - 新增私有 `KnowledgeScan` 与 `scan_knowledge_documents_for_purge`：扫描 `knowledge/*.json`，`load_knowledge_document` 失败条目跳过并累计 `corrupt_count`，成功文档按 id 升序。
   - `purge_knowledge_documents`：先 shared 校验（失败不进锁不写盘）；`dry_run=true` 不加锁不删除，返回命中可读文档 id、`deleted_ids=[]`、`deleted_count=0` 与 `skipped_corrupt_count`；实际删除在单次 `with_data_lock` 内重新扫描匹配（tag 精确过滤或全量），逐项 `@fs.remove(..., allow_missing=true)` 删除，失败返回 `INTERNAL_ERROR`，成功返回 `matched_ids`/`deleted_ids`/`deleted_count==deleted_ids.length()`；损坏文件保留。
3. **HTTP REST**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - `POST /api/v1/knowledge/purge` 返回 200 `ApiResponse[KnowledgePurgeResult]`；非法 JSON 400 `INVALID_JSON`；结构/标签/未确认 400 `VALIDATION_ERROR`；非 POST 405。
   - `purge` 作为知识路由保留字不作文档 id；新增 `decode_knowledge_purge_request` 与 `handle_knowledge_purge`。
4. **MCP**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 21 → 22：新增第 22 个工具 `knowledge_purge(tag?, dry_run?, confirm?)`（可选字符串 tag、可选布尔 dry_run/confirm；白名单仅这三字段，未知参数/类型错误 `VALIDATION_ERROR`）；返回与 REST 相同载荷；`initialize.instructions` 同步。
5. **CLI**（`cmd/main/cli.mbt`）：
   - `knowledge purge [--tag tag] [--dry-run] [--confirm]`：解析阶段调用 shared 校验提前拒绝非法 tag/未确认非 dry-run 调用、规范化 tag，POST `/api/v1/knowledge/purge`。
   - 人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>`，随后 `target: <id>` 与 `deleted: <id>` 行；`--json` 原样输出 API JSON。
   - 为控制复杂度抽取 `parse_knowledge_ingest`、`build_knowledge_page_request` 两个行为等价 helper。
6. **测试与 e2e**：
   - `shared/knowledge_test.mbt` 新增清理校验测试；`runtime/knowledge_store_wbtest.mbt` 新增预览/标签/全量/损坏/空库测试；`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt` 扩展新测试；MCP 工具面断言更新为 22。
   - `scripts/e2e.sh`：0.7.3 REST/CLI 预览、未确认拒绝、按标签清理、全量预览与清空、损坏计数与保留、导出备份→清空→恢复与 MCP id 58–66 同语义闭环。
7. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/030/`、`docs/quality/sprint-0.7.3.md`、`sprints-0.7/sprint-0.7.3.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.7.3`。

## 验证（详见 specs/030 verification.md）

- `moon check --deny-warn --target all` exit 0；native **475/475**（基线 469，+6）；wasm **175/175**；wasm-gc **175/175**；js **177/177**
- 业务覆盖 **8002/9130 = 87.65%**（基线 7870/8989 = 87.55%，+0.10pp；floor 80% PASS）
- 复杂度 68 文件/1072 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **92.68%**（114/123，9 个产品文件）PASS
- e2e exit 0（`.csiv/s30-e2e-final.txt`：`knowledge purge preview and validation ok`、`knowledge purge tag deletion ok: 2`、`knowledge purge all preview ok: 3`、`knowledge purge all deletion ok: 3`、`knowledge restore after purge ok: 5`、`mcp knowledge_purge preview ok: 2`、`mcp knowledge_purge tag delete ok: 2`、`mcp knowledge_purge all delete ok: 3`、`e2e completed successfully`）
- 定向变异：清理确认/标签归一化/标签过滤/损坏计数/预览计数/保留字/MCP 参数/CLI 归一化手工定向变异 **8/8 KILLED**（0 存活 / 0 INVALID），恢复后 sha256 一致

## 发布

- 主提交：`e77ca3be7b275b0b69fd8d439fed794b17f4af54`（`Sprint 30 (v0.7.3): knowledge purge and clear`）
- tag：本地 annotated `v0.7.3`（对象 `d2e6ee2272b38f8cd8afd73f61d1ab46cc52a3ce`）→ `e77ca3be7b275b0b69fd8d439fed794b17f4af54`；GitHub tag `v0.7.3` → `e77ca3be7b275b0b69fd8d439fed794b17f4af54`
- push：Git Data API 校验 tree `b2b88a8d0a56f385ca617d35774abd0764bd877f` 与 commit 一致，41 blobs，`main -> e77ca3be7b275b0b69fd8d439fed794b17f4af54`（exit 0）
- publish：`moon publish` exit 0，`walkzzz-opforge-0.7.3.zip` 解包二次 check 通过，Server status 200 OK
- 证据：`.csiv/s30-push-out.txt`、`.csiv/s30-push-rc.txt`、`.csiv/s30-publish-out.txt`、`.csiv/s30-publish-rc.txt`；详见 `specs/030-sprint-0.7.3-knowledge-purge/verification.md` RELEASE。
- 发布回写提交：见 `git log` 中 `Sprint 30 docs: record v0.7.3 release evidence`。

## 已知边界

- 提供带 dry-run 预览与显式 confirm 的按标签清理/清空；损坏 `.json` 跳过并计入 `skipped_corrupt_count` 且保留在磁盘，不自动删除或修复；不提供回收站/恢复、更新历史、全文过滤、配额管理、压缩/加密导出、多文件分片或后台索引缓存。
- 预览不获取数据目录锁、不写盘；实际删除在单次数据目录锁内重新扫描并逐项删除，删除中途失败直接返回 `INTERNAL_ERROR`（已删项不回滚）。
- 工具面 22（9 平台 + 12 知识 + `suggest_pipeline`）；旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条/批量删除、分页/统计、导出/导入与 `SCHEMA_VERSION="1.0"` 保持兼容；`purge` 为知识路由保留字。