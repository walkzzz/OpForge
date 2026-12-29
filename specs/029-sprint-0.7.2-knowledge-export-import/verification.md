# Sprint 29 (v0.7.2) 独立验证记录

- 日期：2026-12-29
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`a2e95b2247c078658e2f59ba6e160546a4b4b537`（S28 v0.7.1 发布后文档回写提交；tag `v0.7.1` → `c98e5f7`）
- 证据：`.csiv/s29-check-all.txt`、`.csiv/s29-native-coverage.txt`、`.csiv/s29-wasm.txt`、`.csiv/s29-wasm-gc.txt`、`.csiv/s29-js.txt`、`.csiv/s29-coverage-gate.txt`、`.csiv/s29-complexity.txt`、`.csiv/s29-diff-self-test.txt`、`.csiv/s29-diff-coverage.txt`、`.csiv/s29-e2e-final.txt`、`.csiv/s29-manual-mutation.txt`、`.csiv/s29-mut-*.txt`、`.csiv/s29-green-shared.txt`、`.csiv/s29-green-runtime.txt`、`.csiv/s29-green-backend.txt`、`.csiv/s29-green-mcp.txt`、`.csiv/s29-green-cli.txt`、`.csiv/s29-red-shared.txt`、`.csiv/s29-red-runtime.txt`、`.csiv/s29-red-backend.txt`、`.csiv/s29-red-mcp.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 导包构造、标签过滤、顺序与非法 tag | ✅ | `shared/knowledge.mbt` 新增 `normalize_knowledge_tag_filter`/`build_knowledge_export_bundle`（省略 None、存在 trim 1..64、精确过滤保持输入顺序、bundle_version 固定、count=选中数）；`runtime/knowledge_store.mbt` `export_knowledge_bundle` 复用列表读取按 id 升序跳过损坏项。shared `knowledge export bundle filters tags and validates options` 覆盖省略/trim/精确过滤/非法空/超长、JSON 往返；runtime 测试覆盖导出排序/标签/非法 tag；backend REST 与 MCP/CLI 覆盖相同过滤；e2e `knowledge export REST/CLI ok: 5 2` 校验全库与 s29tag 两篇。 |
| AC2 整包校验所有失败分支 | ✅ | `validate_knowledge_import_bundle` 校验版本、`document_count==documents.length()`、1..100、逐文档 `schema_version="1.0"`、合法 id、`created_at_ms>=0` 且 `updated_at_ms>=created_at_ms`、ingest 规则重建 title/source/tags/content、`chunk_count` 一致、包内 id 唯一。shared 测试 `knowledge import bundle validates documents and roundtrips` 覆盖成功规范化/保留时间戳、JSON 往返与全部非法分支（空包、101 篇、重复 id、错误版本、错误计数、错误 schema、非法 id、非法 title/source/tags/content/chunk_count、非法时间戳）均 `VALIDATION_ERROR`。 |
| AC3 跳过/覆盖/非法整包零写入 | ✅ | runtime 异步测试覆盖：空目标全导入、重复导入全跳过、删 kb-b 后按包顺序部分跳过并导入、ingest 修改后跳过保持更新版、覆盖还原原版、写坏 kb-a 文件后覆盖修复、非法整包不写入 kb-new；单次 `with_data_lock` 内顺序处理与计数一致。backend REST 覆盖跳过不改既有、覆盖还原、stats 与 get 验证；MCP 覆盖跳过/覆盖/坏版本错误；e2e 覆盖跳过 `imported:1 skipped:4`、覆盖 `imported:5 skipped:0` 还原、坏整包 VALIDATION_ERROR 且 kb-s29-new NOT_FOUND。 |
| AC4 REST 路由/保留字/错误语义 | ✅ | `backend/router.mbt` 新增 `ExportKnowledge`/`ImportKnowledge`、`is_knowledge_reserved_id` 加 `export`/`import`、GET export / POST import 方法约束；`workflow_api.mbt` 新增 tag 存在性解析（空 `?tag=` 400）、JSON 解码映射非法 JSON `INVALID_JSON`、结构/坏包 `VALIDATION_ERROR`、405。`router_wbtest.mbt` 覆盖保留字路由与 405；`workflow_api_wbtest.mbt` `knowledge export and import REST gateway roundtrip` 覆盖导出全部/tag、非法/空白 tag、405、非法 JSON、错误形状、错误版本、跳过/覆盖/stats/get；e2e 校验 400/405 与 MCP/CLI 一致。 |
| AC5 MCP 工具面 21 与两工具契约 | ✅ | `mcp/protocol.mbt` 新增 `knowledge_export_tool`（可选 tag）、`knowledge_import_tool`（必填 bundle object、可选 overwrite boolean）加入 `tool_definitions`（19→21）与 `is_known_tool`，instructions 更新；`mcp/tools.mbt` 新增 `opt_bool_field`、`required_knowledge_bundle_field`、`tool_knowledge_export`、`tool_knowledge_import` 并接入 `call_extended_tool`。`mcp/mcp_wbtest.mbt` 工具数/名称更新为 21 并新增 `mcp knowledge export and import roundtrip` 覆盖导出/tag trim/未知参数/错误类型/空 tag/缺 bundle/错误 bundle 类型/错误 overwrite/未知 force/bad_version/重复跳过/删+改后混合覆盖/overwrite 还原。 |
| AC6 CLI 解析/请求/格式化/本地拒绝 | ✅ | `cmd/main/cli.mbt` 新增 `KnowledgeExport(String?)`/`KnowledgeImport(String, Bool)`、`knowledge export [--tag]` 与 `knowledge import --file [--overwrite]` argparse、`parse_knowledge_export`/`parse_knowledge_import`、导出/导入请求构建 helper、`parse_knowledge_export_bundle`（兼容原始 bundle 与 ApiResponse 包装）与人类格式化。`cmd/main/cli_wbtest.mbt` `cli knowledge export and import command contracts` 覆盖省略/trim tag、空白/超长 tag 本地拒绝、缺 `--file`、overwrite 标志、缺文件/坏 JSON/非 bundle/空 data 本地错误、请求方法/路径/body、API 包装解析、导出/导入人类首行与逐行格式、坏/空响应容错。 |
| AC7 e2e 闭环与质量门禁/变异/文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/e2e/定向变异见下；版本 0.7.2 四处一致；活动文档、Skill/知识与报告同步；`tasks.md` T1–T7 全部勾选。 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 导出包构造与整包校验纯函数 | shared | `knowledge export bundle filters tags and validates options`、`knowledge import bundle validates documents and roundtrips` |
| T-02 | 运行时锁内导出/导入跳过/覆盖/损坏修复/零写入 | runtime | `knowledge export and import honor skip overwrite and validation` |
| T-03 | export/import 路由/保留字/405 | backend | `knowledge export and import routes resolve reserved methods` |
| T-04 | REST 网关导出/导入全链路与负向 | backend | `knowledge export and import REST gateway roundtrip` |
| T-05 | MCP 工具面 21 与导出/导入 roundtrip | mcp | 更新工具数/工具名断言；新增 `mcp knowledge export and import roundtrip` |
| T-06 | CLI 解析/请求/格式化/容错 | cmd | `cli knowledge export and import command contracts` |
| T-07 | e2e REST/CLI/MCP 导出/导入/清理 | e2e | `scripts/e2e.sh` 0.7.2 段与 MCP id 50–57（`.csiv/s29-e2e-final.txt`） |
| T-08 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC7 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T7 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **CLI import 缺 `--file` 消息**：argparse `required=true` 抢先报错；改为本地选项解析 + `require_option` 返回 `missing required option --file`。
2. **REST 空白 tag 语义**：查询解析不做 URL 解码，`%20%20` 被视为合法字面标签；按契约区分参数存在性，`?tag=` 空值交 shared 返回 400 `VALIDATION_ERROR`。
3. **e2e 导包文件命名**：替换目标错误导致读取不存在文件；改为替换 `-export-all-api.json`，并按全库 5 篇调整跳过/覆盖计数。
4. **复杂度首轮两函数 18>15**：抽取 export/import 请求构建与 `resolve_knowledge_reserved_route`；最终 68 文件/1060 函数 max=15 violations=0。
5. **变异首轮 runtime INVALID**：删除 overwrite 使用触发 `--deny-warn` unused_value；改为 `if exists && overwrite` 保留变量使用并反转语义，7/7 KILLED。
6. **CLI `--json` 导出与 import 文件格式打通**：`parse_knowledge_export_bundle` 同时接受原始 bundle 与 `ApiResponse` 包装，单元与 e2e 覆盖直接回灌。

## AC7 门禁明细（最终代码与测试状态）

- `moon info`、`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0（`.csiv/s29-info-final.txt`、`.csiv/s29-check-all.txt`）
- `moon test --deny-warn --target native --enable-coverage` exit 0（`.csiv/s29-native-coverage.txt`）：native **469/469**；wasm **174/174**；wasm-gc **174/174**；js **176/176**
- 业务覆盖 **7870/8989 = 87.55%**（floor 80% PASS；基线 7621/8734 = 87.26%，+0.29pp；`.csiv/s29-coverage-gate.txt`）
- 复杂度 `68 文件 / 1060 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s29-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s29-diff-self-test.txt`）；WORKTREE **97.29%**（215/221；changed_files=9）PASS（`.csiv/s29-diff-coverage.txt`）
- e2e exit 0（`.csiv/s29-e2e-final.txt`：0.7.2 导出/导入/跳过/覆盖/坏包/API 包装/MCP 标记与 `e2e completed successfully`）
- 定向变异 **7/7 KILLED**（`.csiv/s29-manual-mutation.txt`、`.csiv/s29-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.7.2`

## 定向变异（新增导出过滤/导入校验/覆盖与各入口参数）

命令/脚本：`.csiv/s29-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p <pkg>`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s29-manual-mutation.txt` 与 `.csiv/s29-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `shared_export_tag_filter_inverted` | `shared/knowledge.mbt` | `contains` → `!contains` | **KILLED** | `knowledge export bundle filters tags and validates options`（`1 != 2`；shared 112/113） |
| `shared_import_document_count_unchecked` | `shared/knowledge.mbt` | `document_count != count` → `document_count < 0` | **KILLED** | `knowledge import bundle validates documents and roundtrips`（shared 112/113） |
| `shared_import_chunk_count_unchecked` | `shared/knowledge.mbt` | `chunk_count != rebuilt.chunk_count` → `false` | **KILLED** | 同一测试（shared 112/113） |
| `runtime_import_overwrite_ignored` | `runtime/knowledge_store.mbt` | `exists && !overwrite` → `exists && overwrite` | **KILLED** | `knowledge export and import honor skip overwrite and validation`（`3 != 0`；runtime 146/147） |
| `backend_export_tag_presence_dropped` | `backend/workflow_api.mbt` | `normalize(Some(raw))` → `Ok(None)` | **KILLED** | `knowledge export and import REST gateway roundtrip`（`2 != 1`；backend 72/73） |
| `mcp_import_overwrite_bool_inverted` | `mcp/tools.mbt` | `Some(True) => Some(true)` → `Some(false)` | **KILLED** | `mcp knowledge export and import roundtrip`（`0 != 2`；mcp 25/26） |
| `cli_export_tag_query_dropped` | `cmd/main/cli.mbt` | 标签 query 入队 → 丢弃 | **KILLED** | `cli knowledge export and import command contracts`（路径缺少 `?tag=agent`；cmd 38/39） |

- 边界声明：本轮为针对本期新增导出/导入关键分支的定向手工变异，不构成全部算符/分支穷尽变异；未运行整仓工具变异。其他分支由各层测试、e2e 与 cΔ WORKTREE 97.29% 共同约束。

## RELEASE

- 状态：已发布并完成回写（2026-12-29）
- 主提交：`9f6c361078b3dca54658e76177baced73ad4b6cb`（`Sprint 29 (v0.7.2): knowledge export and import`）
- 本地 annotated tag：`v0.7.2` → tag 对象 `1f2d1f16f4ad4de141730508c078041d4429bf6e` → 提交 `9f6c361078b3dca54658e76177baced73ad4b6cb`
- push：Git Data API；remote main `a2e95b2247c078658e2f59ba6e160546a4b4b537` == local parent；41 blobs uploaded；tree `a6da20fb456d5be674a0e44e119ecc6cf61cd2bb` 与 commit `9f6c361078b3dca54658e76177baced73ad4b6cb` 均与本地一致；`main -> 9f6c361078b3dca54658e76177baced73ad4b6cb`；tag `v0.7.2 created -> 9f6c361078b3dca54658e76177baced73ad4b6cb`（.csiv/s29-push-out.txt、.csiv/s29-push-rc.txt=0）
- moon publish：exit 0；`walkzzz-opforge-0.7.2.zip` 校验通过（`moon check` + 解包二次 check）、Server status 200 OK（.csiv/s29-publish-out.txt、.csiv/s29-publish-rc.txt=0）
- 发布回写提交：见 `git log` 中 `Sprint 29 docs: record v0.7.2 release evidence`（在 v0.7.2 tag 之后的文档证据提交）
