# Sprint 23（v0.6.0）：Agent 知识库与 RAG 检索底座

- 规格包：`specs/023-sprint-0.6.0-agent-knowledge/`
- 档位：M（跨 shared/runtime/mcp 扩展知识模型、持久化与 4 个 MCP 工具；仅 additive 公开接口；可回滚；不改既有算子/流水线/运行语义与 `SCHEMA_VERSION`）
- 基线：v0.5.0（`6cd0b2e7fb52ada3a3686ca8c57599a42b9203b5`，tag `v0.5.0` → `fe4f2e5c`）
- 路线图：`roadmap-0.6.md`（Sprint 23；0.6.x Agent 能力主线首个版本）
- 收口日期：2026-12-27

## 交付

1. **知识模型与纯函数**（`shared/knowledge.mbt`）：
   - 新增 `KnowledgeDocument`、`KnowledgeIngestRequest`、`KnowledgeSearchHit`、`KnowledgeSearchResult` 与常量（块长 480、默认/最大搜索 limit 5/20、标题 200、正文 200000）。
   - `is_valid_knowledge_id`：1..128 字符、仅 `[A-Za-z0-9._-]`、不以 `.` 开头且不含 `..`；`build_knowledge_document` 校验标题/正文/source/标签并计算 `chunk_count`。
   - `split_knowledge_chunks` 段落感知聚合 + 超长行硬切；`tokenize_knowledge_text` 英文数字小写词 + 中文单字/相邻二元组；`search_knowledge_documents` 正文 1.0/标题 2.0/标签 1.5 加权 + 重复命中微加权 + `document_id`/`chunk_index` 确定性决胜 + 240 字符 snippet。
2. **知识库持久化**（`runtime/knowledge_store.mbt`）：
   - 文档保存为 `<data_dir>/knowledge/<id>.json`，`schema_version="1.0"`；写入经 `with_data_lock` + 临时文件 + 原子替换。
   - `ingest_knowledge_document` 缺省 ID 生成 `kb-<now_ms>` 并处理碰撞后缀；同 ID 更新保留 `created_at_ms`、更新 `updated_at_ms`；`list/load/search_knowledge` 支持排序列表、损坏跳过诊断、查询空/超 1000 字符与 limit 1..20 校验。
3. **MCP 知识工具**（`mcp/protocol.mbt`、`mcp/tools.mbt`、`mcp/mcp_wbtest.mbt`）：
   - 新增 `knowledge_ingest`、`knowledge_search`、`knowledge_list`、`knowledge_get` 及 JSON Schema；`tools/list` 由 9 工具扩至 13，`initialize.instructions` 补充知识检索说明；既有 9 工具语义不变。
   - 参数拒绝未知字段/缺失必填/类型错误/非法 tags/非法 ID，错误以结构化 `isError` 返回；`mcp/mcp_wbtest.mbt` 新增 JSON-RPC 知识闭环与参数矩阵。
4. **Agent 交付包**：
   - `skills/opforge/SKILL.md`（技能入口与工作流）、`rules.md`（R1–R5 硬规则：工具真实优先、引用可追溯、先校验后运行、隐私与边界诚实等）、`mcp.json`（MCP 配置示例）。
   - `knowledge/opforge-overview.md`、`mcp-tools.md`、`operators-pipelines.md`、`agent-rules.md`；`docs/agent.md` 给出接入、RAG 规则与边界。
5. **测试与 e2e**：
   - shared 8 个知识用例（分块/分词/校验/排序/中文/边界/并列决胜）；runtime 3 个用例（往返、自动 ID/更新、损坏/IO/参数边界）；MCP 20 个用例含知识往返与错误矩阵。
   - `scripts/e2e.sh` MCP stdio 场景新增 `knowledge_ingest → knowledge_search → knowledge_list → knowledge_get + 空白 query VALIDATION_ERROR` 断言。
6. **文档与版本**：`README.mbt.md`、`CHANGELOG.md`、`docs/mcp.md`（13 工具与 §4.10–4.13）、`docs/agent.md`、`docs/known-issues.md`、`docs/design-process-overview.md`（0.1.0–0.6.0 共 25 条、0.6.x 主线、§7 0.6.x、§8 受控修订）、`docs/architecture.md`、`docs/sdd.md`、`roadmap-0.6.md` 同步；版本四处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti`）升至 `0.6.0`，`cmd/main/main_wbtest.mbt` 前缀改为 `opforge 0.6.`；`moon info && moon fmt` 完成，`.mbti` 仅 additive。

## 验证（详见 specs/023 verification.md）

- `moon check --deny-warn --target all` exit 0；native **426/426**（基线 414，+12：shared +8、runtime +3、mcp +1）；wasm 155/155（+8）；wasm-gc 155/155（+8）；js 157/157（+8）
- 业务覆盖 **6202/7161 = 86.61%**（基线 5803/6732 = 86.20%，+0.41pp；floor 80% PASS）；全仓 6939/7898
- 复杂度 62 文件/878 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **94.88%**（315/332，5 个产品文件）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（含 MCP 知识闭环断言，`e2e completed successfully`）
- 定向变异：对新增知识/RAG 逻辑手工定向变异 **4/4 KILLED**（ID `..` 守卫、排序方向、`created_at_ms` 保留、MCP 默认 limit），恢复后 sha256 一致、全量测试全绿；未做全文件穷尽变异（边界见质量报告）
- CSIV：`doctor.sh` DOCTOR PASS；成熟度 M1/gate_fit 有效；`sync_publish --mode auto` 返回 `same-version-different-content`（本地/远端 1.50.1，已知限制，不重发不升版）；设计过程台账、复盘、度量与问题关闭见 `docs/quality/sprint-0.6.0.md` 与 `specs/023/verification.md`

## 发布

- 主提交 `4f39e168696eb8ea43967a968dd62b91458ea131`，tag `v0.6.0`（`f9ddd11008be18d1a5267f05a8cfaf885767a236` → `4f39e16`）；GitHub Git Data API 外发并经 `origin/main` 同步；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/023-sprint-0.6.0-agent-knowledge/verification.md`）。

## 已知边界

- 本地词法 RAG 无外部 Embedding/向量库/LLM，语义召回与跨语言检索有限；只返回排序片段与引用证据，不自动生成自然语言答案。
- MCP 仍仅 stdio JSON-RPC，无 Resources/Prompts/Sampling、HTTP/SSE；知识库无删除/分页/后台索引缓存与 REST/CLI 管理入口。
- 知识 ID 仅支持扁平安全文件名，不支持子目录；每次搜索读取全部知识文件，规模增大后需索引缓存；损坏文档读取显式失败、列表跳过并输出 stderr 诊断。
- 既有 9 个 MCP 工具、算子/流水线/运行行为与 `SCHEMA_VERSION="1.0"` 保持不变。