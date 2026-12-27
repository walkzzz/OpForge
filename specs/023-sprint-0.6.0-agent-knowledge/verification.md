# Sprint 23 (v0.6.0) 独立验证记录

- 日期：2026-12-27
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3（e2e/参考 Worker）
- 基线：`6cd0b2e7fb52ada3a3686ca8c57599a42b9203b5`（v0.5.0 发布后回写提交；tag `v0.5.0` → `fe4f2e5c`）
- 最终门禁电池：`.csiv/s23-final.sh` / `.csiv/s23-final-out.txt`；分项 `.csiv/s23-f-*.txt`；覆盖率 `.csiv/s23-f-coverage.txt`、`.csiv/s23-f-cov-summary.txt`；`.mbti` diff `.csiv/s23-mbti-diff.txt`；e2e `.csiv/s23-e2e-final.txt`；手工定向变异 `.csiv/s23-manual-mutation.txt` / `.csiv/s23-mut-*.txt`；问题台账 `.csiv/s23-issues-out.txt` / `.csiv/s23-close-out.txt`；设计过程 `.csiv/s23-ledger-out.txt`；复盘与度量见 §CSIV

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 模型与纯函数 | ✅ | `shared/knowledge.mbt` 定义 `KnowledgeDocument` / `KnowledgeIngestRequest` / `KnowledgeSearchHit` / `KnowledgeSearchResult` 与常量；`shared/knowledge_test.mbt` 8 个用例覆盖分块（段落/长度/空内容/超长行硬切）、分词（英文数字小写、中文单字+二元组）、标题/标签/正文加权排序、并列确定性、snippet 截断；`.mbti` diff 显示模型、常量与 `split_knowledge_chunks`/`tokenize_knowledge_text`/`search_knowledge_documents`/`is_valid_knowledge_id`/`build_knowledge_document` 新增（仅 additive） |
| AC2 校验 | ✅ | `knowledge document validation and chunk count` / `knowledge validation chunking snippet and limit boundaries`：非法 ID（空、`.hidden`、`a..b`、空格、斜杠）、空标题、空正文、超长标题（>200）、超长正文（>200000 常量约束）、超长 source（>500）、>20 标签、空标签、空白查询/空查询结果均在 shared/runtime/MCP 返回 `VALIDATION_ERROR`；合法请求计算 `chunk_count` |
| AC3 持久化 | ✅ | `runtime/knowledge_store.mbt` 写入 `knowledge/<id>.json`（`schema_version="1.0"`、数据目录锁、临时文件原子替换）；`runtime/knowledge_store_wbtest.mbt` 3 个用例覆盖自动 ID `kb-300` 与碰撞 `kb-300-2`、同 ID 更新保留 `created_at_ms=100` 且 `updated_at_ms=200`、列表排序、检索一致、损坏 JSON 读取 `INTERNAL_ERROR` 且列表跳过、非法 ID/schema_version/目录读取失败显式报错；合法保存/读取/列表/搜索往返通过 |
| AC4 MCP 工具 | ✅ | `mcp/protocol.mbt` 注册 `knowledge_ingest/search/list/get` 与 JSON Schema，`tools/list` 数量断言更新为 13（原 9 个保留）；`mcp/mcp_wbtest.mbt` `mcp knowledge ingest search list and get roundtrip` 经 JSON-RPC `call_tool` 验证 ingest → search（含 `document_id`/`source`/snippet）→ list → get；未知字段、缺失/类型错误参数、非法 ID、NOT_FOUND、limit 越界均返回结构化 `isError`；e2e MCP 段新增 JSON-RPC 知识闭环断言 |
| AC5 Skill/Rules/知识库 | ✅ | `skills/opforge/SKILL.md`、`rules.md`（R1–R5）、`mcp.json` 与 `knowledge/opforge-overview.md`、`mcp-tools.md`、`operators-pipelines.md`、`agent-rules.md` 存在；工具名与参数与 `docs/mcp.md`/`mcp/protocol.mbt` 一致；`docs/agent.md` 给出接入、RAG 规则与边界 |
| AC6 兼容与版本 | ✅ | `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.6.0`（`cmd/main/main_wbtest.mbt` 前缀 `opforge 0.6.`）；既有 9 个 MCP 工具、`SCHEMA_VERSION="1.0"`、算子/流水线/运行测试保持通过；`.mbti` diff 仅新增加常量/模型/函数与版本字符串，无删除/破坏性签名变更；`moon info`/`moon fmt` exit 0 |
| AC7 质量门禁 | ✅ | native **426/426**、wasm **155/155**、wasm-gc **155/155**、js **157/157**；业务覆盖 **6202/7161 = 86.61%**（≥0.5.0 基线 86.20%，floor 80% PASS）；复杂度 62 文件/878 函数 max=15 违规 **0**；cΔ self-test/WORKTREE **94.88%**/真实区间 **93.64%** PASS；e2e exit 0；新增逻辑定向变异 **4/4 KILLED** |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 分块段落/长度/硬切/空内容 | shared | `knowledge chunking respects paragraphs and hard-slices long lines`、`knowledge validation chunking snippet and limit boundaries` |
| T-02 | 分词/加权排序/并列确定性/limit/空查询/snippet | shared | `knowledge tokenization handles ascii words and cjk ngrams`、`knowledge search ranks title boost and returns citation snippets`、`knowledge search supports chinese queries and deterministic ordering`、`knowledge ordering covers identical and prefix id tie breaks` |
| T-03 | 文档构建与校验矩阵 | shared | `knowledge document validation and chunk count`、`knowledge ingest request decodes missing optional fields`、`knowledge validation chunking snippet and limit boundaries` |
| T-04 | runtime 入库/更新/自动 ID/损坏/IO 与 schema 错误 | runtime | `knowledge ingest load update list and search roundtrip`、`knowledge corrupt documents are rejected and skipped in lists`、`knowledge store covers validation schema and io failures` |
| T-05 | MCP 工具定义 13 个与四个知识工具 Schema | mcp | 既有 `tools/list exposes all tools` 断言更新为 13；`mcp knowledge ingest search list and get roundtrip` |
| T-06 | MCP 知识闭环与参数错误矩阵 | mcp | `mcp knowledge ingest search list and get roundtrip`（含未知字段、缺失/类型错误参数、默认 limit、非法 ID、NOT_FOUND、limit 越界） |
| T-07 | Skill/Rules/MCP 配置/知识库文档一致性 | docs | `skills/opforge/{SKILL.md,rules.md,mcp.json}`、`knowledge/*.md`、`docs/agent.md` 内容核对（工具名/参数与协议一致） |
| T-08 | 版本 0.6.0 四处一致、文档同步、既有零回归 | build/docs | `shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`、`moon.mod`、`shared/version.mbt`、`shared/pkg.generated.mbti` = `0.6.0`/前缀 `0.6.`；全 target 既有测试保持通过 |

任务清单 `tasks.md` T01–T10 全部勾选。

## 受控纠偏（未改目标/未删测试）

1. **MCP e2e 嵌套 JSON 转义**：首次 e2e 在 `==> MCP stdio handshake and tool flow` exit 1；原因是工具结果文本是嵌套 JSON，`mcp.out` 中引号被转义，`grep -Fq '"chunk_count":2'` 不可能匹配。修复为按响应 `id` 行匹配未转义字段名（`chunk_count`/`document_id`/`VALIDATION_ERROR`），复跑 `.csiv/s23-e2e-final.txt` exit 0、`e2e completed successfully`。已记台账并关闭。
2. **AC7 覆盖率首轮低于基线**：首轮业务覆盖 `6146/7161 = 85.83%`，虽过 80% floor 但低于 AC7 要求的 v0.5.0 基线 86.20%。未改 AC/阈值，补充 shared 边界与并列排序、runtime schema/IO/校验失败、MCP 参数矩阵与默认 limit 用例；最终 `6202/7161 = 86.61%`（+0.41pp 相对基线），`diffcov WORKTREE 315/332 = 94.88%`。已记台账并关闭。
3. **MCP 定向变异首轮 INVALID**：首版 `id: None` 变异因未使用变量在 `--deny-warn` 下编译失败，判 INVALID；改用可编译的行为变异 `mcp_search_default_limit_zero`，由缺省 limit 搜索断言杀死；最终 4/4 KILLED。已记台账并关闭。
4. **新测试 deprecated API**：首轮 `moon test --deny-warn` 对 `ends_with` / `StringBuilder::new()` 报弃用告警失败；改用 `has_suffix` / `StringBuilder()` 后全绿。已记台账并关闭。
5. **CSIV sync_publish 状态**：`sync_publish.py --mode auto --project-root /d/forMoonbit365/OpForge` 返回 `status=same-version-different-content`（本地 1.50.1 / 远端 1.50.1，`content_matches_receipt=false`，exit 1）；按 CSIV 规则不重发同版本、不为本项目自动升版；`doctor.sh` 返回 `DOCTOR PASS`，沿用本地 1.50.1 完成门禁并登记为已知限制。已记台账并关闭。

## AC7 门禁明细（最终电池 `.csiv/s23-final.sh`）

- `moon info` exit 0；`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0
- native **426/426**（基线 414，新增 12：shared +8、runtime +3、mcp +1）
- wasm **155/155**（基线 147，+8：shared 新增 8 个知识用例）；wasm-gc **155/155**（+8）；js **157/157**（+8）
- 业务覆盖 **6202/7161 = 86.61%**（基线 5803/6732 = 86.20%，+0.41pp；floor 80% PASS）；全仓 **6939/7898**（基线 6519/7448）
- 复杂度：**62 文件 / 878 函数 max=15（shared/opgen.mbt:787 generate_operator） threshold=15 violations=0**
- cΔ self-test exit 0；WORKTREE **94.88%**（315/332；changed_files=5：`mcp/protocol.mbt` 22/22、`mcp/tools.mbt` 57/61、`runtime/knowledge_store.mbt` 95/107、`shared/knowledge.mbt` 141/142、`shared/version.mbt` ok）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（无漂移）
- e2e exit 0（`scripts/e2e.sh` 的 MCP stdio 段含知识 `ingest → search → list → get + 空白 query VALIDATION_ERROR`，输出 `e2e completed successfully`）
- 定向变异见下节

## 定向变异（新增知识/RAG 逻辑）

命令/脚本：`.csiv/s23-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p <pkg>`→`finally` 恢复并校验 sha256；`Total tests:` 存在才计 KILLED，编译失败记 INVALID）。证据 `.csiv/s23-manual-mutation.txt` 与 `.csiv/s23-mut-*.txt`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `shared_dotdot_guard` | `shared/knowledge.mbt` | 去掉 `value.contains("..")` 守卫 | **KILLED** | `knowledge document validation and chunk count`：`false` is not true（94 tests, 1 failed） |
| `shared_rank_score_order` | `shared/knowledge.mbt` | 反转分数比较方向 | **KILLED** | `knowledge search ranks title boost and returns citation snippets`：`"doc-tag" != "doc-title"` |
| `runtime_preserve_created_at` | `runtime/knowledge_store.mbt` | 更新时用 `now_ms` 替换保留的 `created_at_ms` | **KILLED** | `knowledge ingest load update list and search roundtrip`：`200 != 100` |
| `mcp_search_default_limit_zero` | `mcp/tools.mbt` | `knowledge_search` 缺省 limit 由 5 改为 0 | **KILLED** | `mcp knowledge ingest search list and get roundtrip`：default search 断言 `false` is not true（20 tests, 1 failed） |

- 合计 **4/4 KILLED**，恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target all` 全绿（`.csiv/s23-f-native.txt` 等）。
- 边界声明：本轮是面向新增知识/RAG 逻辑的定向手工变异，不是对全部新文件每个算符/分支的穷尽变异；未运行整仓工具变异（成本与工具 first-N 局限沿用历史台账）。分支约束另由 shared 8 个新用例、runtime 3 个新用例、MCP 往返/参数矩阵、e2e MCP 知识与 cΔ WORKTREE 94.88% 共同约束。

## 公开接口 diff（`.csiv/s23-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION` `"0.5.0" -> "0.6.0"`；新增常量 `DEFAULT_KNOWLEDGE_MAX_CHUNK_CHARS`、`DEFAULT_KNOWLEDGE_SEARCH_LIMIT`、`MAX_KNOWLEDGE_SEARCH_LIMIT`、`MAX_KNOWLEDGE_CONTENT_CHARS`、`MAX_KNOWLEDGE_TITLE_CHARS`；新增模型 `KnowledgeDocument`、`KnowledgeIngestRequest`、`KnowledgeSearchHit`、`KnowledgeSearchResult`；新增函数 `is_valid_knowledge_id`、`build_knowledge_document`、`split_knowledge_chunks`、`tokenize_knowledge_text`、`search_knowledge_documents`
- `runtime`：新增 `knowledge_dir_path`、`knowledge_file_path`、`load_knowledge_document`、`list_knowledge_documents`、`save_knowledge_document`、`ingest_knowledge_document`、`search_knowledge`
- `mcp`/`backend`/`core`/`cmd`：`.mbti` 无变化；MCP 工具数量由内部 `tool_definitions` 运行期输出 13 个，既有 9 工具签名与协议保持兼容

## CSIV 硬门、度量与复盘

- CSIV 1.50.1：`sync_publish.py --mode auto` → `status=same-version-different-content`（本地/远端均 1.50.1，receipt 指纹不一致；不重发不自动升版，已知限制）；`doctor.sh` → `DOCTOR PASS`；`成熟度.py` → 见质量报告；设计过程台账 `--check` → `status=ok records=15 violations=[]`（S23 5 条：SPECIFY/PLAN/GREEN/VERIFY/RELEASE），并渲染 `.csiv/设计过程.md`。
- `度量.py` / `事后复盘.py` / `自我迭代.py` 结果见 `docs/quality/sprint-0.6.0.md`（不伪造 `H`；不可测项如实写 `null`）。

## RELEASE 结果

- 主提交：`4f39e168696eb8ea43967a968dd62b91458ea131`（`Sprint 23 (v0.6.0): agent knowledge base and local RAG retrieval`，36 files changed，2507 insertions / 44 deletions）。
- 标签：`v0.6.0`（annotated tag `f9ddd11008be18d1a5267f05a8cfaf885767a236` → commit `4f39e168696eb8ea43967a968dd62b91458ea131`）。
- GitHub 外发：Git Data API；远端 `main` 基线 `6cd0b2e7fb52ada3a3686ca8c57599a42b9203b5` 与本地父提交一致；上传 36 blobs，tree `5156f61a27bb2b90f448285d2778877624594235` 与本地一致，commit 与本地逐字节一致；`main` → `4f39e16`，tag `v0.6.0` 创建指向 `4f39e16`。
- 本地 `origin/main` 同步至 `4f39e168696eb8ea43967a968dd62b91458ea131`。
- `moon publish`：`publish exit=0`，包 `walkzzz-opforge-0.6.0.zip` 校验通过，`Server status: 200 OK`。
- 发布后回写提交：`S23 补：verification/tasks/收口状态回写（发布后收口）`（hash 见 `git log`）。

## 结论

AC1–AC7 全部通过；代码、测试、e2e、文档与版本一致，所有可执行门禁通过（覆盖率 86.61% ≥ 基线 86.20%，复杂度违规 0，cΔ WORKTREE 94.88%，e2e exit 0，定向变异 4/4 KILLED）。残余限制：本地词法 RAG 语义召回有限、无知识删除/分页/REST/CLI 管理入口、MCP 仍仅 stdio 且无 Resources/Prompts/Sampling、无外部 Embedding/LLM 适配，均登记于 `docs/known-issues.md`、`docs/agent.md` 与 `roadmap-0.6.md`；CSIV SkillHub 1.50.1 内容指纹冲突登记为工具链已知限制。