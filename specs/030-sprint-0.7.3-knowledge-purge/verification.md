# Sprint 30 (v0.7.3) 独立验证记录

- 日期：2026-12-29
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`9f54501b640a5b41b8d9792761230828691cfbd3`（S29 v0.7.2 发布后文档回写提交；tag `v0.7.2` → `9f6c361`）
- 证据：`.csiv/s30-check-all.txt`、`.csiv/s30-native-coverage.txt`、`.csiv/s30-wasm.txt`、`.csiv/s30-wasm-gc.txt`、`.csiv/s30-js.txt`、`.csiv/s30-coverage-gate.txt`、`.csiv/s30-complexity.txt`、`.csiv/s30-diff-self-test.txt`、`.csiv/s30-diff-coverage.txt`、`.csiv/s30-e2e-final.txt`、`.csiv/s30-manual-mutation.txt`、`.csiv/s30-mut-*.txt`、`.csiv/s30-info-final.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 shared 清理请求/选项/结果模型与校验 | ✅ | `shared/knowledge.mbt` 新增 `KnowledgePurgeRequest`/`KnowledgePurgeOptions`/`KnowledgePurgeResult` 与 `validate_knowledge_purge_request`（tag 复用 `normalize_knowledge_tag_filter` trim 1..64；dry_run 缺省 false；非 dry-run 要求 confirm=true 否则 `VALIDATION_ERROR`）；shared `knowledge purge request validates tag and confirmation` 覆盖预览无 confirm、确认删除、默认/confirm=false 拒绝、空白/超长 tag 拒绝与 JSON 往返。 |
| AC2 dry-run 预览零删除与损坏计数 | ✅ | `runtime/knowledge_store.mbt` 新增 `scan_knowledge_documents_for_purge`/`KnowledgeScan` 与 `purge_knowledge_documents`；shared/runtime/backend/MCP/CLI 测试覆盖按 tag trim 过滤、全量命中、id 升序、`deleted_ids=[]`/`deleted_count=0`、`skipped_corrupt_count=1`、文件全部保留；e2e 预览后逐文档 GET 仍 200 且损坏文件未删。 |
| AC3 实际确认清理/清空/零删除/空库 | ✅ | runtime 测试覆盖：未确认零删除；按 tag 确认仅删命中可读文档、保留未命中与损坏文件、重跑空命中仍计损坏；全量确认清空可读文档并保留损坏文件；空库全零成功；删除后 list 只剩未命中文档、移除损坏后全量清理 skipped=0。backend/MCP/e2e 覆盖相同语义与导出备份→清空→恢复。 |
| AC4 REST 路由/保留字/错误语义 | ✅ | `backend/router.mbt` 新增 `PurgeKnowledge`、`purge` 保留字与 POST-only 分派；`backend/workflow_api.mbt` 新增 `decode_knowledge_purge_request`/`handle_knowledge_purge`/dispatch。`router_wbtest.mbt` 覆盖 POST/query 路由、GET/DELETE 405、子路径 NotFound；`workflow_api_wbtest.mbt` 覆盖预览、未确认/confirm=false/空白 tag/错误结构/非法 JSON、404/405、按 tag 与全量删除、list/stats 一致；e2e 校验 400/405 与损坏计数。 |
| AC5 MCP 工具面 22 与 `knowledge_purge` 契约 | ✅ | `mcp/protocol.mbt` 新增 `knowledge_purge_tool`（可选 tag/dry_run/confirm）加入 `tool_definitions`（21→22）与 `is_known_tool` 并更新 instructions；`mcp/tools.mbt` 新增 `tool_knowledge_purge` 接入白名单/布尔类型校验与 `call_extended_tool`。`mcp/mcp_wbtest.mbt` 工具数与名称断言更新为 22，新增 `mcp knowledge purge preview confirms and filters tags` 覆盖预览、未确认、错误类型/未知参数/空白 tag、按 tag 删除、全量预览与清空、list/get/stats 一致。 |
| AC6 CLI 解析/请求/格式化/本地拒绝 | ✅ | `cmd/main/cli.mbt` 新增 `KnowledgePurge`、`knowledge purge [--tag] [--dry-run] [--confirm]`、`parse_knowledge_purge`（本地 shared 校验并规范化 tag）、请求构建与 `format_knowledge_purge_body`；`cmd/main/cli_wbtest.mbt` 新增 `cli knowledge purge command contracts` 覆盖预览/确认解析、POST 路径与 JSON、本地拒绝缺确认/空 tag/超长 tag、dry-run/实际删除人类输出、坏响应与空 data 容错。 |
| AC7 e2e 闭环与质量门禁/变异/文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/e2e/定向变异见下；版本 0.7.3 四处一致；活动文档、Skill/知识与报告同步；`tasks.md` T1–T7 全部勾选。 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 清理请求校验与 JSON 往返 | shared | `knowledge purge request validates tag and confirmation` |
| T-02 | 预览/按标签/全量/损坏计数/未确认零删除 | runtime | `knowledge purge previews deletes tags and skips corrupt files` |
| T-03 | purge 路由/保留字/405 | backend | `knowledge purge route resolves reserved post method` |
| T-04 | REST 网关预览/拒绝/标签清理/全量清空 | backend | `knowledge purge REST gateway previews and confirms deletion` |
| T-05 | MCP 工具面 22 与清理 roundtrip | mcp | 更新工具数/名称断言；新增 `mcp knowledge purge preview confirms and filters tags` |
| T-06 | CLI 解析/请求/格式化/容错 | cmd | `cli knowledge purge command contracts` |
| T-07 | e2e REST/CLI/MCP 预览/标签清理/全量清空/恢复/清理 | e2e | `scripts/e2e.sh` 0.7.3 段与 MCP id 58–66（`.csiv/s30-e2e-final.txt`） |
| T-08 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC7 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T7 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **MCP 工具面计数**：规格初稿按“新增两个工具”误写为 21→23，实际只新增 `knowledge_purge` 一个工具（9 平台 + 12 知识 + `suggest_pipeline` = 22）；在提交前统一修正规格/路线图/计划与文档为 22。
2. **复杂度首轮 2 处超限**：新增 `parse_knowledge_operation` 与 `build_knowledge_http_request` 均达 16 > 15；抽取 `parse_knowledge_ingest` 与 `build_knowledge_page_request` 两个行为等价 helper，最终 68 文件/1072 函数 max=15 violations=0，旧 CLI 行为不变。
3. **e2e REST 非法 JSON 请求缺 Content-Type**：首轮坏 JSON 请求未带 `Content-Type: application/json` 被 415 拒绝；修正测试 helper 对 POST 统一设置 JSON 头后通过，未改后端契约。
4. **定向变异首轮 3 个 INVALID**：`shared` 守卫/归一化和 `runtime` 损坏计数变异因删除变量使用触发 `--deny-warn` unused 编译失败；`shared` 守卫变异还因测试 `abort()` 无 `Total tests:` 统计。改为保留变量使用的语义变异，并把 shared 测试成功分支的 `abort` 改为失败断言后，最终 8/8 KILLED，恢复后 sha256 一致。
5. **全量 e2e 隔离**：为避免“清空全部”删除前序 e2e 依赖的 `kb-rest`/`kb-life-1` 等文档，e2e 在清空前导出全库文档包、验证空库与损坏文件保留后再导入恢复并清理本期文档；恢复步骤同时复用 0.7.2 导入闭环，不留状态污染。

## AC7 门禁明细（最终代码与测试状态）

- `moon info`、`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0（`.csiv/s30-info-final.txt`、`.csiv/s30-check-all.txt`）
- `moon test --deny-warn --target native --enable-coverage` exit 0（`.csiv/s30-native-coverage.txt`）：native **475/475**；wasm **175/175**；wasm-gc **175/175**；js **177/177**
- 业务覆盖 **8002/9130 = 87.65%**（floor 80% PASS；基线 7870/8989 = 87.55%，+0.10pp；`.csiv/s30-coverage-gate.txt`）
- 复杂度 `68 文件 / 1072 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s30-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s30-diff-self-test.txt`）；WORKTREE **92.68%**（114/123；changed_files=9）PASS（`.csiv/s30-diff-coverage.txt`）
- e2e exit 0（`.csiv/s30-e2e-final.txt`：0.7.3 预览/标签清理/全量清空/恢复/MCP 标记与 `e2e completed successfully`）
- 定向变异 **8/8 KILLED**（`.csiv/s30-manual-mutation.txt`、`.csiv/s30-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.7.3`

## 定向变异（新增清理校验/标签过滤/损坏计数/预览计数/路由/MCP/CLI 参数）

命令/脚本：`.csiv/s30-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p <pkg>`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s30-manual-mutation.txt` 与 `.csiv/s30-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `shared_purge_confirm_guard_dropped` | `shared/knowledge.mbt` | `if !dry_run && !confirm` → `if !dry_run && confirm` | **KILLED** | `knowledge purge request validates tag and confirmation` 失败（shared 113/114） |
| `shared_purge_tag_normalization_dropped` | `shared/knowledge.mbt` | `{ tag: normalized_tag, dry_run }` → `{ tag: normalized_tag, dry_run: !dry_run }` | **KILLED** | 同一测试失败（`false != true`；shared 113/114） |
| `runtime_purge_tag_filter_inverted` | `runtime/knowledge_store.mbt` | `document.tags.contains(value)` → `!document.tags.contains(value)` | **KILLED** | `knowledge purge previews deletes tags and skips corrupt files` 失败（`["kb-b"] != ["kb-a", "kb-c"]`；runtime 147/148） |
| `runtime_purge_corrupt_count_dropped` | `runtime/knowledge_store.mbt` | 损坏计数 `+ 1` → `+ 2` | **KILLED** | 同一 runtime 测试失败（`2 != 1`；runtime 147/148） |
| `runtime_purge_preview_deleted_count_wrong` | `runtime/knowledge_store.mbt` | 预览 `deleted_count: 0` → `1` | **KILLED** | 同一 runtime 测试失败（`1 != 0`；runtime 147/148） |
| `backend_purge_reserved_id_dropped` | `backend/router.mbt` | `id == "purge"` → `id == "purge-disabled"` | **KILLED** | `knowledge purge route resolves reserved post method` 与 `knowledge purge REST gateway previews and confirms deletion` 失败（backend 73/75） |
| `mcp_purge_dry_run_reads_confirm` | `mcp/tools.mbt` | `opt_bool_field(obj, "dry_run")` → `opt_bool_field(obj, "confirm")` | **KILLED** | `mcp knowledge purge preview confirms and filters tags` 失败（mcp 26/27） |
| `cli_purge_normalized_tag_dropped` | `cmd/main/cli.mbt` | 清理请求 `tag: options.tag` → `tag: None` | **KILLED** | `cli knowledge purge command contracts` 失败（cmd 39/40） |

- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target native --enable-coverage` 全绿。
- 边界声明：本轮为针对本期新增清理关键分支的定向手工变异，不构成对全部算符/分支的穷尽变异；未运行整仓工具变异。其他分支由各层测试、e2e 与 cΔ WORKTREE 92.68% 共同约束。

## RELEASE

- 状态：已发布并完成回写（2026-12-29）
- 主提交：`e77ca3be7b275b0b69fd8d439fed794b17f4af54`（`Sprint 30 (v0.7.3): knowledge purge and clear`）
- 本地 annotated tag：`v0.7.3` → tag 对象 `d2e6ee2272b38f8cd8afd73f61d1ab46cc52a3ce` → 提交 `e77ca3be7b275b0b69fd8d439fed794b17f4af54`
- push：Git Data API；remote main `9f54501b640a5b41b8d9792761230828691cfbd3` == local parent；41 blobs uploaded；tree `b2b88a8d0a56f385ca617d35774abd0764bd877f` 与 commit `e77ca3be7b275b0b69fd8d439fed794b17f4af54` 均与本地一致；`main -> e77ca3be7b275b0b69fd8d439fed794b17f4af54`；tag `v0.7.3 created -> e77ca3be7b275b0b69fd8d439fed794b17f4af54`（`.csiv/s30-push-out.txt`、`.csiv/s30-push-rc.txt`=0）
- moon publish：exit 0；`walkzzz-opforge-0.7.3.zip` 校验通过（`moon check` + 解包二次 check）、Server status 200 OK（`.csiv/s30-publish-out.txt`、`.csiv/s30-publish-rc.txt`=0）
- 发布回写提交：见 `git log` 中 `Sprint 30 docs: record v0.7.3 release evidence`（在 v0.7.3 tag 之后的文档证据提交）