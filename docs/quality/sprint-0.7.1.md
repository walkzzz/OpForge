# Sprint 28（v0.7.1）质量报告：知识库批量删除与统计

- 日期：2026-12-29
- 档位：M（扩展 `shared` 批量删除/统计模型与校验、`runtime` 单次锁内批量删除与统计读取、HTTP REST 路由、MCP 两工具与 CLI 两命令；全部新增为 additive；不改旧 `GET /api/v1/knowledge` 数组行为、无参 MCP `knowledge_list`、单条删除/分页、既有 17 工具与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.0 发布后回写提交 `565ec27dd9bd54a9aa32503fd1769c195d7ae74e`（tag `v0.7.0` → `dca4bb7`）
- 证据：`.csiv/s28-check-all.txt`、`.csiv/s28-test-native-cov.txt`、`.csiv/s28-test-wasm.txt`、`.csiv/s28-test-wasm-gc.txt`、`.csiv/s28-test-js.txt`、`.csiv/s28-coverage.txt`、`.csiv/s28-complexity.txt`、`.csiv/s28-diffcov-self.txt`、`.csiv/s28-diffcov.txt`、`.csiv/s28-e2e-final.txt`、`.csiv/s28-manual-mutation.txt`、`.csiv/s28-mut-*.txt`、`.csiv/s28-test-shared-*.txt`、`.csiv/s28-test-runtime-1.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.7.md` Sprint 28：为本地知识库补齐批量删除与只读统计，在保持旧 API/工具/存储契约兼容的前提下，一次请求按请求顺序删除 1..100 个唯一合法知识文档并报告缺失 id，同时提供文档/分块/去重标签统计。

- `shared/knowledge.mbt`：新增 `MAX_KNOWLEDGE_BATCH_DELETE=100`、`KnowledgeBatchDeleteRequest` / `KnowledgeBatchDeleteResult`、`validate_knowledge_batch_delete_ids`（数量 1..100、逐项严格 `is_valid_knowledge_id` 不 trim、拒绝重复）、`KnowledgeTagSummary` / `KnowledgeStats` 与纯函数 `summarize_knowledge_documents`（同一文档重复 tag 只计一次、tag 字典序升序、分块求和）。
- `runtime/knowledge_store.mbt`：新增 `batch_delete_knowledge_documents`（先校验，再在单次 `with_data_lock` 内按请求顺序加载/删除，缺失 id 收集到 `missing_ids`，其他错误直接返回）与 `get_knowledge_stats`（复用 `list_knowledge_documents` 跳过损坏项后汇总）。
- HTTP/REST：新增 `POST /api/v1/knowledge/batch-delete`（body `{"ids":[...]}`，200 `KnowledgeBatchDeleteResult`）与 `GET /api/v1/knowledge/stats`（200 `KnowledgeStats`）；`stats`、`batch-delete` 作为知识路由保留字；非法 JSON 400 `INVALID_JSON`、结构或 ids 非法 400 `VALIDATION_ERROR`、非对应方法 405；抽取 `handle_knowledge_post_route` 控制路由分派复杂度。
- MCP：工具数 17 → 19；新增 `knowledge_batch_delete(ids)`（字符串数组 schema，`minItems=1`/`maxItems=100`，未知字段拒绝，部分缺失正常返回）与 `knowledge_stats`（无参数空对象，拒绝未知字段），共 9 平台 + 9 知识 + `suggest_pipeline`。
- CLI：新增 `knowledge batch-delete --ids id1,id2`（逗号分段 trim 后非空并本地校验；JSON 原样输出，人类输出 `deleted: X missing: Y` + 被删文档摘要 + `missing: <id>` 行）与 `knowledge stats`（人类输出 `documents: X chunks: Y tags: Z` + 每标签 `tag: count`）。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/028/`、`sprints-0.7/sprint-0.7.1.md` 同步；版本升至 `0.7.1`。

**过程纠偏（6 项）**：

- CLI 解析初版 `raw.split(",").collect()` 返回 `Iter[StringView]` 类型不匹配；改用 `.map(fn(part) { part.to_owned() }).collect()`（`to_string` 已弃用，`-deny-warn` 拒绝）。
- backend 测试首轮断言批量删除非法 JSON 返回 `VALIDATION_ERROR`，实际统一映射为 `INVALID_JSON`；修正断言并新增合法 JSON 错误形状返回 `VALIDATION_ERROR` 的覆盖。
- e2e 首轮 MCP 断言直接 grep `"missing_ids":["kb-mcp-s28-missing"]`，但 MCP 响应把 payload JSON 作为转义字符串嵌套，未匹配；改为 grep `missing_ids` 与缺失 id 明文字样。
- 复杂度首轮 `handle_knowledge_route` 16 > 15；抽取 `handle_knowledge_post_route` 处理全部 POST body 分派，最终 68 文件/1036 函数 max=15 violations=0。
- 定向变异首轮 `knowledge_batch_max_count` 存活：101 个 id 测试夹具全部为重复 `"kb-1"`，放宽数量上限后仍被重复校验拒绝；改为 101 个唯一 id（`kb-0..kb-100`）后变异体被点名 KILLED。
- 定向变异首轮 duplicate 与 runtime missing 分支变异因测试 `abort`/panic 提前退出、未打印 `Total tests:` 记 INVALID；调整变异为正常断言失败（重复校验条件恒假、缺失报告写入错误 id）。同时为 shared 统计夹具增加两段正文文档（`chunk_count=2`），使 `chunk_count + 1` 变异能被分块求和断言点名 KILLED。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.7.0） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **462/462**；wasm **172/172**；wasm-gc **172/172**；js **174/174**（均 100%） | native 457；wasm/wasm-gc 170；js 172 | 100% | 达标（native +5；wasm/wasm-gc/js 各 +2） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 7621/8734 = **87.26%** | 7456/8566 = 87.04% | ≥87.04%（不降基线）且 ≥80% floor | 达标（**+0.22pp**） | `sh scripts/coverage-gate.sh` |
| 复杂度 | 68 文件/1036 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 68/1020，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **90.05%**（570/633；changed_files=11）PASS | 88.21%（434/492；11） | ≥80% | 达标 | `python scripts/diff-coverage-gate.py --base origin/main --head WORKTREE --threshold 80` |
| 定向变异 | 批量删除/统计校验与运行时缺失报告手工定向 **6/6 KILLED**，0 存活/0 INVALID | 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（CLI 批删部分缺失与重复拒绝、stats 前后收敛、MCP 两工具与 HTTP/MCP 逐字段一致、批删后清理、`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约数分钟；single package 与定向变异单点秒级～十余秒 | 本地 fast ≤2 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1、`backend/router.mbt` 16/16、`backend/workflow_api.mbt` 72/79、`cmd/main/cli.mbt` 137/151、`mcp/protocol.mbt` 30/30、`mcp/tools.mbt` 70/80、`runtime/knowledge_model.mbt` 80/97、`runtime/knowledge_store.mbt` 29/36、`shared/knowledge.mbt` 72/75、`shared/model.mbt` 63/68、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的知识批量删除校验/统计汇总核心逻辑（`shared/knowledge.mbt`）与运行时批量删除缺失报告（`runtime/knowledge_store.mbt`）。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p <pkg>` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s28-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s28-manual-mutation.txt` 与 `.csiv/s28-mut-*.txt`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- | --- |
| `knowledge_batch_max_count` | `shared/knowledge.mbt` | `count > MAX_KNOWLEDGE_BATCH_DELETE` → `count > 1000` | **KILLED** | `knowledge batch delete validates ids and roundtrips` 失败（101 个唯一 id 未被拒；shared 110/111） |
| `knowledge_batch_duplicate` | `shared/knowledge.mbt` | `if existing == id` → `if existing == id && id == "never"` | **KILLED** | 同一测试失败（重复 id 未被拒；shared 110/111） |
| `knowledge_stats_dedupe_tag` | `shared/knowledge.mbt` | `if duplicate_in_document` → `if !duplicate_in_document` | **KILLED** | `knowledge stats summarize documents tags and chunks` 失败（tag 数 `1 != 3`；shared 110/111） |
| `knowledge_stats_chunk_sum` | `shared/knowledge.mbt` | `chunk_count + document.chunk_count` → `chunk_count + 1` | **KILLED** | 同一测试失败（chunk_count `3 != 4`；shared 110/111） |
| `runtime_batch_missing_value` | `runtime/knowledge_store.mbt` | `missing.push(id)` → `missing.push("kb-mutated")` | **KILLED** | `knowledge batch delete reports missing ids and stats stay consistent` 失败（`["kb-mutated"] != ["kb-missing"]`；runtime 145/146） |
| `runtime_batch_missing_count` | `runtime/knowledge_store.mbt` | `missing_count: missing.length()` → `missing_count: 0` | **KILLED** | 同一测试失败（`0 != 1`；runtime 145/146） |

- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target native --enable-coverage` 全绿。
- 边界声明：本轮为针对新增批量删除/统计校验与运行时缺失报告的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。REST/MCP/CLI 分支由新增集成测试、e2e 与 cΔ WORKTREE 90.05% 共同约束。

## 4. 变更清单

- `shared/knowledge.mbt`：新增批量删除常量/请求/结果/校验与 `KnowledgeTagSummary`/`KnowledgeStats`/`summarize_knowledge_documents`。
- `runtime/knowledge_store.mbt`：新增锁内 `batch_delete_knowledge_documents` 与 `get_knowledge_stats`。
- `backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`：新增 stats/batch-delete 路由、分派、decoder 与 handler；抽取 `handle_knowledge_post_route` 控制复杂度。
- `mcp/protocol.mbt`、`mcp/tools.mbt`：新增 `knowledge_batch_delete`、`knowledge_stats` 定义与 handler；工具面 19、instructions 更新。
- `cmd/main/cli.mbt`：新增 `knowledge batch-delete --ids` 与 `knowledge stats` 解析、请求构建与人类格式化。
- 测试：`shared/knowledge_test.mbt`、`runtime/knowledge_store_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`。
- `scripts/e2e.sh`：0.7.1 CLI 批量删除/stats 收敛、非法重复拒绝与 MCP id 42–49、HTTP/MCP stats 逐字段一致、清理验证。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/028/`、`docs/quality/sprint-0.7.1.md`、`sprints-0.7/sprint-0.7.1.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.7.1`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| CLI `split(",").collect()` 返回 `StringView` 迭代类型不匹配 | `.map(part => part.to_owned()).collect()`；`to_string` 弃用告警改用 `to_owned` | closed（resolved） |
| backend 批量删除非法 JSON 断言错误码不符 | 实际为 `INVALID_JSON`；修正并补错误形状 `VALIDATION_ERROR` 案例 | closed（resolved） |
| e2e MCP 嵌套 JSON 字符串导致引号 grep 不匹配 | 改为 grep `missing_ids` 与缺失 id 明文 | closed（resolved） |
| 复杂度首轮 `handle_knowledge_route` 16>15 | 抽取 `handle_knowledge_post_route`；最终 68 文件/1036 函数 max=15 violations=0 | closed（resolved） |
| 变异首轮 max_count 存活（夹具全重复） | 夹具改为 101 个唯一 id 后 KILLED | closed（resolved） |
| 变异首轮 duplicate/runtime 分支 INVALID（测试 panic 无统计） | 调整变异为正常断言失败；共享统计夹具加两段正文保证分块求和可区分 | closed（resolved） |

## 6. 发布记录

- 主提交：`c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`；annotated tag `v0.7.1`（对象 `5d10c467b39e1e91ec062a67e6defecd5cbc57a4`）→ `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`。
- GitHub push（Git Data API）：remote main `565ec27` → `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`，41 blobs，tree `8f654d19013f102442b9f16ff9474461f3bc29bf` 与 commit 均逐字节一致，`v0.7.1` created -> `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`。
- `moon publish`：exit 0，`walkzzz-opforge-0.7.1.zip` 解包复核通过，Server status 200 OK。
