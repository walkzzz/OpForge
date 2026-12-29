# Sprint 30（v0.7.3）质量报告：知识库按标签清理与清空

- 日期：2026-12-29
- 档位：M（扩展 `shared` 清理模型与校验、`runtime` 扫描/损坏计数/锁内清理、HTTP REST 路由、MCP 第 22 工具与 CLI 新命令；全部新增为 additive；不改旧知识 REST/MCP/CLI 行为、既有 21 工具与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.2 发布后回写提交 `9f54501b640a5b41b8d9792761230828691cfbd3`（tag `v0.7.2` → `9f6c361`）
- 证据：`.csiv/s30-check-all.txt`、`.csiv/s30-native-coverage.txt`、`.csiv/s30-wasm.txt`、`.csiv/s30-wasm-gc.txt`、`.csiv/s30-js.txt`、`.csiv/s30-coverage-gate.txt`、`.csiv/s30-complexity.txt`、`.csiv/s30-diff-self-test.txt`、`.csiv/s30-diff-coverage.txt`、`.csiv/s30-e2e-final.txt`、`.csiv/s30-manual-mutation.txt`、`.csiv/s30-mut-*.txt`、`.csiv/s30-info-final.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.7.md` Sprint 30：为本地知识库补齐带预览与显式确认的按标签清理/全量清空能力，在保持旧 API/MCP/CLI 与存储契约兼容的前提下替代客户端分页遍历再分批删除，并统一损坏 `.json` 的跳过计数口径。

- `shared/knowledge.mbt`：新增 `KnowledgePurgeRequest {tag?,dry_run?,confirm?}`、`KnowledgePurgeOptions {tag?,dry_run}`、`KnowledgePurgeResult {dry_run,tag?,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}`（均 Eq/Debug，JSON 模型带 ToJson/FromJson）与 `validate_knowledge_purge_request`；tag 复用 `normalize_knowledge_tag_filter`（省略→None，存在 trim 后 1..64 字符，非法 `VALIDATION_ERROR`）；`dry_run`/`confirm` 缺省 false，非 dry-run 必须 `confirm=true`，否则 `VALIDATION_ERROR`（消息 `knowledge purge requires confirm=true unless dry_run=true`）。
- `runtime/knowledge_store.mbt`：新增私有 `KnowledgeScan`、`scan_knowledge_documents_for_purge`、`knowledge_purge_match_ids` 与公开 `purge_knowledge_documents`；先 shared 校验（失败不进锁不写盘）；扫描 `knowledge/*.json` 跳过加载失败条目并计入 `corrupt_count`、文档按 id 升序；按规范化 tag 精确匹配或全量命中；`dry_run=true` 不获取数据目录锁、不删除任何文件，返回命中 id、`deleted_ids=[]`、`deleted_count=0` 与损坏数；实际删除在单次 `with_data_lock` 内重新扫描并逐项 `@fs.remove(path, allow_missing=true)`，任一删除失败返回 `INTERNAL_ERROR`，成功返回 `deleted_ids==matched_ids`、计数一致；损坏文件始终保留。
- HTTP/REST：新增 `POST /api/v1/knowledge/purge`（body `KnowledgePurgeRequest`，200 `ApiResponse[KnowledgePurgeResult]`；非法 JSON 400 `INVALID_JSON`；结构/标签/未确认 400 `VALIDATION_ERROR`；非 POST 405）；`purge` 加入知识路由保留字，不作文档 id。
- MCP：工具面 21 → 22；新增第 22 个工具 `knowledge_purge(tag?, dry_run?, confirm?)`（均为可选：tag 字符串、dry_run/confirm 布尔；仅接受这三个字段并拒绝未知参数/错误类型），复用 runtime 返回与 REST 相同载荷；`initialize.instructions` 同步。共 9 平台 + 12 知识 + `suggest_pipeline`。
- CLI：新增 `knowledge purge [--tag tag] [--dry-run] [--confirm]`；解析阶段调用 shared 校验提前拒绝非法 tag 或未确认非 dry-run 调用、规范化 tag 后构造 POST 请求；人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>`，随后 `target: <id>` 与 `deleted: <id>` 行；`--json` 原样输出 API JSON。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/030/`、`sprints-0.7/sprint-0.7.3.md` 同步；版本升至 `0.7.3`。

**过程纠偏（5 项）**：

- 规格初稿误按“新增两个工具”写为工具面 21→23；实际只新增 `knowledge_purge` 一个工具，统一修正为 22（9 平台 + 12 知识 + `suggest_pipeline`）。
- 复杂度首轮 `parse_knowledge_operation` 与 `build_knowledge_http_request` 均 16 > 15；抽取 `parse_knowledge_ingest` 与 `build_knowledge_page_request` 行为等价 helper，最终 68 文件/1072 函数 max=15 violations=0。
- e2e 首轮 REST 非法 JSON 请求未带 `Content-Type: application/json` 被 415 拒绝；修正测试 helper 对 POST 统一设置 JSON 头（不改后端契约）。
- 定向变异首轮 3 个 INVALID：`shared` 守卫/归一化和 `runtime` 损坏计数变异因删除变量使用触发 `--deny-warn` unused 编译失败；`shared` 守卫变异还因测试 `abort()` 无 `Total tests:` 统计。改为保留变量使用的语义变异，并把 shared 测试成功分支 `abort` 改为失败断言后，最终 8/8 KILLED，恢复后 sha256 一致。
- e2e 为避免“清空全部”删除前序用例依赖的文档，清空前导出全库文档包、验证空库/损坏文件保留后再导入恢复并清理本期文档；复用 0.7.2 导入闭环且不留状态污染。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.7.2） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **475/475**；wasm **175/175**；wasm-gc **175/175**；js **177/177**（均 100%） | native 469；wasm/wasm-gc 174；js 176 | 100% | 达标（native +6；wasm/wasm-gc/js 各 +1） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 8002/9130 = **87.65%** | 7870/8989 = 87.55% | ≥87.55%（不降基线）且 ≥80% floor | 达标（**+0.10pp**） | `sh scripts/coverage-gate.sh` |
| 复杂度 | 68 文件/1072 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 68/1060，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **92.68%**（114/123；changed_files=9）PASS | 97.29%（215/221；9） | ≥80% | 达标 | `python scripts/diff-coverage-gate.py --base origin/main --head WORKTREE --threshold 80` |
| 定向变异 | 清理确认/标签归一化/标签过滤/损坏计数/预览计数/保留字/MCP 参数/CLI 归一化手工定向 **8/8 KILLED**，0 存活/0 INVALID | 7/7 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（REST/CLI 预览、未确认拒绝、按标签清理、全量预览与清空、损坏计数与保留、导出备份→清空→恢复、MCP id 58–66 预览/拒绝/标签清理/全量预览与清空/列表清理、`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约数分钟；单包与定向变异单点秒级～十余秒 | 本地 fast ≤2 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1、`backend/router.mbt` 1/1、`backend/workflow_api.mbt` 17/17、`cmd/main/cli.mbt` 35/37、`mcp/protocol.mbt` 5/5、`mcp/tools.mbt` 15/16、`runtime/knowledge_store.mbt` 29/35、`shared/knowledge.mbt` 11/11、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的清理校验、标签归一化、预览/标签过滤/损坏计数、保留字路由、MCP 参数读取与 CLI tag 归一化。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p <pkg>` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s30-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s30-manual-mutation.txt` 与 `.csiv/s30-mut-*.txt`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- | --- |
| `shared_purge_confirm_guard_dropped` | `shared/knowledge.mbt` | `if !dry_run && !confirm` → `if !dry_run && confirm` | **KILLED** | `knowledge purge request validates tag and confirmation` 失败（shared 113/114） |
| `shared_purge_tag_normalization_dropped` | `shared/knowledge.mbt` | 返回 `dry_run` → `dry_run: !dry_run` | **KILLED** | 同一测试失败（`false != true`；shared 113/114） |
| `runtime_purge_tag_filter_inverted` | `runtime/knowledge_store.mbt` | `contains(value)` → `!contains(value)` | **KILLED** | `knowledge purge previews deletes tags and skips corrupt files` 失败（`["kb-b"] != ["kb-a", "kb-c"]`；runtime 147/148） |
| `runtime_purge_corrupt_count_dropped` | `runtime/knowledge_store.mbt` | 损坏计数 `+ 1` → `+ 2` | **KILLED** | 同一测试失败（`2 != 1`；runtime 147/148） |
| `runtime_purge_preview_deleted_count_wrong` | `runtime/knowledge_store.mbt` | 预览 `deleted_count: 0` → `1` | **KILLED** | 同一测试失败（`1 != 0`；runtime 147/148） |
| `backend_purge_reserved_id_dropped` | `backend/router.mbt` | `id == "purge"` → `id == "purge-disabled"` | **KILLED** | `knowledge purge route resolves reserved post method` 与 `knowledge purge REST gateway previews and confirms deletion` 失败（backend 73/75） |
| `mcp_purge_dry_run_reads_confirm` | `mcp/tools.mbt` | 读取 `opt_bool_field(obj, "dry_run")` → `"confirm"` | **KILLED** | `mcp knowledge purge preview confirms and filters tags` 失败（mcp 26/27） |
| `cli_purge_normalized_tag_dropped` | `cmd/main/cli.mbt` | `tag: options.tag` → `tag: None` | **KILLED** | `cli knowledge purge command contracts` 失败（cmd 39/40） |

- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target native --enable-coverage` 全绿。
- 边界声明：本轮为针对本期新增清理关键分支的定向手工变异，不构成对全部算符/分支的穷尽变异；未运行整仓工具变异。其他分支由各层测试、e2e 与 cΔ WORKTREE 92.68% 共同约束。

## 4. 变更清单

- `shared/knowledge.mbt`：新增 `KnowledgePurgeRequest`/`KnowledgePurgeOptions`/`KnowledgePurgeResult` 与 `validate_knowledge_purge_request`（复用 tag filter 校验、dry-run/confirm 规则）。
- `runtime/knowledge_store.mbt`：新增 `KnowledgeScan`、`scan_knowledge_documents_for_purge`、`knowledge_purge_match_ids` 与 `purge_knowledge_documents`（预览无锁扫描、损坏计数、按标签/全量锁内删除）。
- `backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`：新增 `PurgeKnowledge` 路由、`purge` 保留字、body decoder、handler 与 dispatch；复用 POST-only 路由 helper。
- `mcp/protocol.mbt`、`mcp/tools.mbt`：新增 `knowledge_purge` 定义与 handler、白名单/类型校验；工具面 22、instructions 更新。
- `cmd/main/cli.mbt`：新增 `KnowledgePurge`、`knowledge purge [--tag] [--dry-run] [--confirm]` 解析、本地校验/归一化、请求构建、人类格式化；抽取 `parse_knowledge_ingest`/`build_knowledge_page_request` 控制复杂度。
- 测试：`shared/knowledge_test.mbt`、`runtime/knowledge_store_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`。
- `scripts/e2e.sh`：0.7.3 REST/CLI 预览/未确认拒绝/按标签清理/全量预览与清空/损坏计数与保留/导出备份恢复与 MCP id 58–66 预览/拒绝/标签清理/全量清理/清理验证。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/030/`、`docs/quality/sprint-0.7.3.md`、`sprints-0.7/sprint-0.7.3.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.7.3`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| 规格初稿工具面误写为 21→23 | 实际新增一个工具，统一修正规格/路线图/计划/文档为 22 | closed（resolved） |
| 复杂度首轮 `parse_knowledge_operation`=16、`build_knowledge_http_request`=16 | 抽取 `parse_knowledge_ingest` 与 `build_knowledge_page_request`；最终 68 文件/1072 函数 max=15 violations=0 | closed（resolved） |
| e2e 非法 JSON POST 未带 Content-Type 返回 415 | 测试 helper 对 POST 统一设置 JSON 头；后端契约不变 | closed（resolved） |
| 变异首轮 3 个 INVALID（unused_value 编译失败 / shared abort 无统计） | 改为保留变量使用的语义变异；shared 测试成功分支 `abort` 改失败断言；最终 8/8 KILLED | closed（resolved） |
| e2e 全量清空会删除前序文档影响后续 MCP 用例 | 清空前导出全库包，验证空库/损坏保留后导入恢复并清理本期文档 | closed（resolved） |

## 6. 发布记录

- 主提交：`e77ca3be7b275b0b69fd8d439fed794b17f4af54`（`Sprint 30 (v0.7.3): knowledge purge and clear`）；annotated tag `v0.7.3`（对象 `d2e6ee2272b38f8cd8afd73f61d1ab46cc52a3ce`）→ `e77ca3be7b275b0b69fd8d439fed794b17f4af54`。
- GitHub push（Git Data API）：remote main `9f54501b640a5b41b8d9792761230828691cfbd3` → `e77ca3be7b275b0b69fd8d439fed794b17f4af54`，41 blobs，tree `b2b88a8d0a56f385ca617d35774abd0764bd877f` 与 commit 均逐字节一致，`v0.7.3` created -> `e77ca3be7b275b0b69fd8d439fed794b17f4af54`。
- `moon publish`：exit 0，`walkzzz-opforge-0.7.3.zip` 解包复核 `moon check` 通过，Server status 200 OK。
- 发布回写提交：见 `git log` 中 `Sprint 30 docs: record v0.7.3 release evidence`（在 `v0.7.3` tag 之后的文档证据提交）。