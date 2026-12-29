# Sprint 28 (v0.7.1) 独立验证记录

- 日期：2026-12-29
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`565ec27dd9bd54a9aa32503fd1769c195d7ae74e`（S27 v0.7.0 发布后文档回写提交；tag `v0.7.0` → `dca4bb7`）
- 证据：`.csiv/s28-check-all.txt`、`.csiv/s28-test-native-cov.txt`、`.csiv/s28-test-wasm.txt`、`.csiv/s28-test-wasm-gc.txt`、`.csiv/s28-test-js.txt`、`.csiv/s28-coverage.txt`、`.csiv/s28-complexity.txt`、`.csiv/s28-diffcov-self.txt`、`.csiv/s28-diffcov.txt`、`.csiv/s28-e2e-final.txt`、`.csiv/s28-manual-mutation.txt`、`.csiv/s28-mut-*.txt`、`.csiv/s28-test-shared-3.txt`、`.csiv/s28-test-runtime-1.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 合法批量删除结果、顺序与部分缺失 | ✅ | `shared/knowledge.mbt` 新增 `KnowledgeBatchDeleteRequest`/`KnowledgeBatchDeleteResult` 与 `validate_knowledge_batch_delete_ids`；`runtime/knowledge_store.mbt` 在单次 `with_data_lock` 内按请求顺序加载/删除，缺失进入 `missing_ids`，其它错误直接返回。`runtime/knowledge_store_wbtest.mbt` 断言 `["kb-b","kb-missing","kb-a"]` → deleted_count=2/missing_count=1、deleted 顺序 kb-b/kb-a、missing=[kb-missing]、重复批删进入 missing；`backend/workflow_api_wbtest.mbt` 断言 REST 返回同形结果且 get 已删 id 404；MCP 测试断言 payload 字段与顺序；e2e 断言 `deleted_count=2/missing_count=1` 与缺失行。 |
| AC2 非法请求零删除与错误语义 | ✅ | shared `knowledge batch delete validates ids and roundtrips` 覆盖空数组、101 个唯一 id、重复 id、`../escape`、带空格 id 均 `Err` 且消息含 `1..100`；runtime 测试覆盖空/重复/非法 ids 均 `VALIDATION_ERROR`；backend REST 覆盖非法 JSON 400 `INVALID_JSON`、错误形状/空/重复/非法 id 400 `VALIDATION_ERROR`、非 POST 405；MCP 覆盖缺 ids/非数组/非字符串元素/空/重复/非法/101 个/未知字段 `isError`；CLI 覆盖缺 `--ids`、尾随空段、重复、非法 id、101 个 id 本地拒绝。 |
| AC3 统计去重、排序、分块求和与空库 | ✅ | shared `knowledge stats summarize documents tags and chunks` 构造 3 文档（一个重复 `rag` tag、一个两段正文 `chunk_count=2`），断言 document_count=3、chunk_count=4、tag_count=3、tags 升序 agent/ops/rag 及计数 3/1/1、JSON 往返、空集合全零；runtime 测试断言 3 文档 stats 3/3/3 与批删后收敛 1/1/1；backend REST 断言 stats 前后收敛；MCP 与 CLI 分别断言相同结构与排序；e2e 断言 `s28tag=2`、`s28only=1`、`s28extra=1` 与批删后收敛。 |
| AC4 CLI 新命令解析/请求/格式化 | ✅ | `cmd/main/cli.mbt` 新增 `KnowledgeBatchDelete`/`KnowledgeStats` 枚举、argparse 子命令、`parse_knowledge_batch_delete`（逗号分段 trim 非空 + shared 校验）、`build_knowledge_http_request`（POST `/api/v1/knowledge/batch-delete` body `{"ids":[...]}` / GET `/api/v1/knowledge/stats`）与人类格式化。`cmd/main/cli_wbtest.mbt` 覆盖请求方法/路径/body、五类失败消息、`knowledge stats` 解析与输出、批删/统计格式化及非法/空响应容错。 |
| AC5 MCP 工具面 19 与两工具契约 | ✅ | `mcp/protocol.mbt` initialize instructions 更新、`knowledge_batch_delete_tool`（数组 schema `minItems=1`/`maxItems=100`）与 `knowledge_stats_tool`（无属性、required=[]）加入 `tool_definitions`/`is_known_tool`；`mcp/tools.mbt` 新增 handler 并接入 `call_extended_tool`。`mcp/mcp_wbtest.mbt` 工具数与工具名断言更新为 19；新增 `mcp knowledge batch delete and stats roundtrip`：stats 3/3/2 升序、未知字段、缺/错类型/错元素/空/重复/非法/101/未知参数拒绝、批删部分缺失与重复批删、stats 收敛 1/1/1。 |
| AC6 e2e REST/MCP/CLI 闭环与一致性 | ✅ | `scripts/e2e.sh` exit 0（`.csiv/s28-e2e-final.txt`）：`knowledge stats ok: 5 6 6`、`knowledge batch delete ok: 2 1`、`knowledge stats after batch delete ok: 3`、`http/mcp knowledge_stats consistency ok`、`http/mcp knowledge_stats after batch delete ok`、`mcp knowledge batch cleanup ok`，末行 `e2e completed successfully`；MCP id 42–49 新段与 CLI 统计/批删段覆盖。 |
| AC7 质量门禁、变异与文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/定向变异见下；版本 0.7.1 四处一致；活动文档、Skill/知识与报告同步；本规格包 tasks T1–T7 全部勾选。 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 批量删除校验与统计汇总纯函数 | shared | `knowledge batch delete validates ids and roundtrips`、`knowledge stats summarize documents tags and chunks` |
| T-02 | 锁内批量删除部分缺失与统计一致性 | runtime | `knowledge batch delete reports missing ids and stats stay consistent` |
| T-03 | stats/batch-delete 路由/保留字/405/404 | backend | `knowledge stats and batch delete routes resolve reserved methods` |
| T-04 | REST 网关 stats/批删全链路与负向 | backend | `workflow and knowledge REST gateway end to end` 新增 stats、POST/DELETE 405、非法 JSON/形状/空/重复/非法 id 400、部分缺失批删、批删后 stats 归零与 GET 404 断言 |
| T-05 | MCP 工具面 19 与批删/统计 roundtrip | mcp | 更新工具数/工具名断言；新增 `mcp knowledge batch delete and stats roundtrip`（成功、负向、收敛与重复删除） |
| T-06 | CLI 解析/请求/格式化/容错 | cmd | `cli knowledge commands parse build and format` 扩展 batch-delete/stats 分支；`cli workflow formatters tolerate invalid and empty responses` 扩展两个新格式化函数 |
| T-07 | e2e stats/批删/清理与 MCP 一致性 | e2e | `scripts/e2e.sh` 0.7.1 段与 MCP id 42–49（`.csiv/s28-e2e-final.txt`） |
| T-08 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC7 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T7 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **CLI StringView 迭代类型**：`raw.split(",").collect()` 类型不匹配；改为 `.map(fn(part) { part.to_owned() }).collect()`，`to_string` 弃用告警改用 `to_owned`。
2. **backend 非法 JSON 断言**：初版断言 batch-delete 非法 JSON 返回 `VALIDATION_ERROR`，实际统一为 `INVALID_JSON`；修正断言并新增错误形状返回 `VALIDATION_ERROR` 的覆盖。
3. **e2e MCP 嵌套转义 grep**：MCP 响应中 payload JSON 为转义字符串，直接 grep 带引号 `missing_ids` 数组不匹配；改为 grep `missing_ids` 与缺失 id 明文。
4. **复杂度首轮 `handle_knowledge_route` 16>15**：抽取 `handle_knowledge_post_route` 承担全部 POST body 分派；最终 68 文件/1036 函数 max=15 violations=0。
5. **变异首轮 max_count 存活**：101 个 id 夹具全部重复 `"kb-1"`，放宽数量上限后仍被重复校验拒；夹具改为 101 个唯一 id 后 KILLED。共享统计夹具增加两段正文文档，使 chunk 求和与文档数可区分，`chunk_count + 1` 变异被点名 KILLED。
6. **变异首轮 duplicate/runtime 分支 INVALID**：测试 `abort`/panic 导致未输出 `Total tests:`；调整变异为正常断言失败（重复校验条件恒假、缺失报告写入错误 id），最终 6/6 KILLED。

## AC7 门禁明细（最终代码与测试状态）

- `moon info`、`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0（`.csiv/s28-info1.txt`、`.csiv/s28-fmt7.txt`、`.csiv/s28-check-all.txt`）
- `moon test --deny-warn --target native --enable-coverage` exit 0（`.csiv/s28-test-native-cov.txt`）：native **462/462**；wasm **172/172**；wasm-gc **172/172**；js **174/174**
- 业务覆盖 **7621/8734 = 87.26%**（floor 80% PASS；基线 7456/8566 = 87.04%，+0.22pp；`.csiv/s28-coverage.txt`）
- 复杂度 `68 文件 / 1036 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s28-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s28-diffcov-self.txt`）；WORKTREE **90.05%**（570/633；changed_files=11）PASS（`.csiv/s28-diffcov.txt`）
- e2e exit 0（`.csiv/s28-e2e-final.txt`：0.7.1 stats/批删/清理标记与 `e2e completed successfully`）
- 定向变异 **6/6 KILLED**（`.csiv/s28-manual-mutation.txt`、`.csiv/s28-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.7.1`

## 定向变异（新增知识批量删除校验/统计与运行时缺失报告）

命令/脚本：`.csiv/s28-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p <pkg>`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s28-manual-mutation.txt` 与 `.csiv/s28-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `knowledge_batch_max_count` | `shared/knowledge.mbt` | `> MAX_KNOWLEDGE_BATCH_DELETE` → `> 1000` | **KILLED** | `knowledge batch delete validates ids and roundtrips` 失败（101 个唯一 id 未被拒；shared 110/111） |
| `knowledge_batch_duplicate` | `shared/knowledge.mbt` | `if existing == id` → `if existing == id && id == "never"` | **KILLED** | 同一测试失败（重复 id 未被拒；shared 110/111） |
| `knowledge_stats_dedupe_tag` | `shared/knowledge.mbt` | `if duplicate_in_document` → `if !duplicate_in_document` | **KILLED** | `knowledge stats summarize documents tags and chunks` 失败（tag 数 `1 != 3`；shared 110/111） |
| `knowledge_stats_chunk_sum` | `shared/knowledge.mbt` | `chunk_count + document.chunk_count` → `chunk_count + 1` | **KILLED** | 同一测试失败（chunk_count `3 != 4`；shared 110/111） |
| `runtime_batch_missing_value` | `runtime/knowledge_store.mbt` | `missing.push(id)` → `missing.push("kb-mutated")` | **KILLED** | `knowledge batch delete reports missing ids and stats stay consistent` 失败（`["kb-mutated"] != ["kb-missing"]`；runtime 145/146） |
| `runtime_batch_missing_count` | `runtime/knowledge_store.mbt` | `missing_count: missing.length()` → `missing_count: 0` | **KILLED** | 同一测试失败（`0 != 1`；runtime 145/146） |

- 边界声明：本轮为针对新增批量删除/统计校验与运行时缺失报告的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。REST/MCP/CLI 分支由新增集成测试、e2e 与 cΔ WORKTREE 90.05% 共同约束。

## RELEASE

- 状态：已发布并完成回写（2026-12-29）
- 主提交：`c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`（`Sprint 28 (v0.7.1): knowledge batch delete and stats`）
- 本地 annotated tag：`v0.7.1` → tag 对象 `5d10c467b39e1e91ec062a67e6defecd5cbc57a4` → 提交 `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`
- push：Git Data API；remote main `565ec27dd9bd54a9aa32503fd1769c195d7ae74e` == local parent；41 blobs uploaded；tree `8f654d19013f102442b9f16ff9474461f3bc29bf` 与 commit `c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f` 均与本地一致；`main -> c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`；tag `v0.7.1 created -> c98e5f794a0b2d2600bb21c7a12a6d702be4ad7f`（.csiv/s28-push-out.txt、.csiv/s28-push-rc.txt=0）
- moon publish：exit 0；`walkzzz-opforge-0.7.1.zip` 校验通过（`moon check` + 解包二次 check）、Server status 200 OK（.csiv/s28-publish-out.txt、.csiv/s28-publish-rc.txt=0）
- 发布回写提交：见 `git log` 中 `Sprint 28 docs: record v0.7.1 release evidence`（在 v0.7.1 tag 之后的文档证据提交）
