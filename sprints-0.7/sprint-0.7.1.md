# Sprint 28（v0.7.1）：知识库批量删除与统计

- 规格包：`specs/028-sprint-0.7.1-knowledge-batch-stats/`
- 档位：M（扩展 `shared` 批量删除/统计模型、`runtime` 单次锁内批量删除与统计读取、HTTP REST 路由、MCP 两工具与 CLI 两命令；全部新增为 additive；不改旧列表数组行为、无参 `knowledge_list`、单条删除/分页、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.0 发布后回写提交 `565ec27dd9bd54a9aa32503fd1769c195d7ae74e`（tag `v0.7.0` → `dca4bb7`）
- 路线图：`roadmap-0.7.md`（Sprint 28；0.7.x 知识库治理与 Agent 运维主线）
- 收口日期：2026-12-29

## 交付

1. **批量删除与统计模型**（`shared/knowledge.mbt`）：
   - 新增 `MAX_KNOWLEDGE_BATCH_DELETE=100`、`KnowledgeBatchDeleteRequest { ids }`、`KnowledgeBatchDeleteResult { deleted_documents, missing_ids, deleted_count, missing_count }`（Eq/Debug/ToJson/FromJson）。
   - `validate_knowledge_batch_delete_ids`：数量 1..100，逐项严格 `is_valid_knowledge_id`（不 trim），拒绝重复 id；非法返回 `VALIDATION_ERROR`。
   - 新增 `KnowledgeTagSummary { tag, document_count }`、`KnowledgeStats { document_count, chunk_count, tag_count, tags }` 与 `summarize_knowledge_documents`：同一文档重复 tag 只计一次、tag 字典序升序、`chunk_count` 为各文档分块之和。
2. **运行时**（`runtime/knowledge_store.mbt`）：
   - `batch_delete_knowledge_documents`：先 shared 校验，在单次 `with_data_lock` 内按请求顺序加载/删除；Ok 删除 `<data_dir>/knowledge/<id>.json` 并加入 `deleted_documents`，缺失 id 加入 `missing_ids`，其他读取/删除错误直接返回；部分缺失视为成功。
   - `get_knowledge_stats`：复用 `list_knowledge_documents`（损坏项跳过）后调用 shared 汇总。
3. **HTTP REST**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - `POST /api/v1/knowledge/batch-delete`（body `{"ids":[...]}`）返回 200 `ApiResponse[KnowledgeBatchDeleteResult]`；非法 JSON 400 `INVALID_JSON`，结构/空/超 100/重复/非法 id 400 `VALIDATION_ERROR`，非 POST 405。
   - `GET /api/v1/knowledge/stats` 返回 200 `ApiResponse[KnowledgeStats]`；非 GET 405。
   - `stats`、`batch-delete` 作为知识路由保留字不作文档 id；抽取 `handle_knowledge_post_route` 承担全部 POST body 分派控制复杂度。
4. **MCP**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 17 → 19：新增第 18 个工具 `knowledge_batch_delete(ids)`（字符串数组 schema `minItems=1`/`maxItems=100`，未知字段拒绝，部分缺失正常返回结果）与第 19 个工具 `knowledge_stats`（无参数、空属性 schema、拒绝未知字段），共 9 平台 + 9 知识 + `suggest_pipeline`。
   - `initialize.instructions` 同步批量删除与统计描述；`call_extended_tool` 接入两 handler。
5. **CLI**（`cmd/main/cli.mbt`）：
   - `knowledge batch-delete --ids id1,id2`：逗号分段 trim 后拒绝空段，本地调用 shared 校验（数量/重复/格式），POST `/api/v1/knowledge/batch-delete`；JSON 原样输出，人类输出 `deleted: X missing: Y` 加被删文档摘要与 `missing: <id>` 行。
   - `knowledge stats`：GET `/api/v1/knowledge/stats`；人类输出 `documents: X chunks: Y tags: Z` 加每标签一行 `tag: count`。
6. **测试与 e2e**：
   - `shared/knowledge_test.mbt` 新增 2 个测试（批量删除校验/JSON、统计去重/排序/分块求和/空集合/JSON）。
   - `runtime/knowledge_store_wbtest.mbt` 新增异步测试（3 文档 stats、批删部分缺失、顺序、收敛与重复批删、非法请求）。
   - `backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt` 扩展新断言；MCP 工具面断言更新为 19。
   - `scripts/e2e.sh`：0.7.1 CLI stats/批删部分缺失/重复拒绝/清理与 MCP id 42–49 stats/非法重复/部分缺失/HTTP-MCP 逐字段一致/清理。
7. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/028/`、`docs/quality/sprint-0.7.1.md`、`sprints-0.7/sprint-0.7.1.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.7.1`。

## 验证（详见 specs/028 verification.md）

- `moon check --deny-warn --target all` exit 0；native **462/462**（基线 457，+5）；wasm **172/172**；wasm-gc **172/172**；js **174/174**
- 业务覆盖 **7621/8734 = 87.26%**（基线 7456/8566 = 87.04%，+0.22pp；floor 80% PASS）
- 复杂度 68 文件/1036 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **90.05%**（570/633，11 个产品文件）PASS
- e2e exit 0（`.csiv/s28-e2e-final.txt`：`knowledge stats ok: 5 6 6`、`knowledge batch delete ok: 2 1`、`knowledge stats after batch delete ok: 3`、`http/mcp knowledge_stats consistency ok`、`mcp knowledge batch cleanup ok`、`e2e completed successfully`）
- 定向变异：新增批量删除校验/统计与运行时缺失报告手工定向变异 **6/6 KILLED**（0 存活 / 0 INVALID），恢复后 sha256 一致

## 发布

- 主提交：`c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`（`Sprint 28 (v0.7.1): knowledge batch delete and stats`）
- tag：本地 annotated `v0.7.1`（对象 `5d10c467b39e1e91ec062a67e6defecd5cbc57a4`）→ `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`；GitHub tag `v0.7.1` → `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`
- push：Git Data API 校验 tree `8f654d19013f102442b9f16ff9474461f3bc29bf` 与 commit 一致，41 blobs，`main -> c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`（exit 0）
- publish：`moon publish` exit 0，`walkzzz-opforge-0.7.1.zip` 解包二次 check 通过，Server status 200 OK
- 证据：`.csiv/s28-push-out.txt`、`.csiv/s28-push-rc.txt`、`.csiv/s28-publish-out.txt`、`.csiv/s28-publish-rc.txt`；详见 `specs/028-sprint-0.7.1-knowledge-batch-stats/verification.md` RELEASE。

## 已知边界

- 批量删除仅接受 1..100 个唯一合法 id，不支持清空知识库、按标签批量删除、回收站/删除确认或配额管理；缺失 id 仅报告不回滚，已保存流水线与运行记录中的 RAG 证据快照不回溯修改。
- 统计为实时读盘汇总（跳过损坏项），无持久化索引/缓存；同一文档重复 tag 只计一次；`stats`、`batch-delete` 保留为知识路由字。
- 工具面 19（9 平台 + 9 知识 + `suggest_pipeline`），旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除/分页与 `SCHEMA_VERSION="1.0"` 保持兼容。