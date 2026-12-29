# Sprint 29（v0.7.2）质量报告：知识库导出与导入

- 日期：2026-12-29
- 档位：M（扩展 `shared` 导出/导入包模型与整包校验、`runtime` 导出与单次锁内导入、HTTP REST 路由、MCP 两工具与 CLI 两命令；全部新增为 additive；不改旧 `GET /api/v1/knowledge` 数组行为、无参 MCP `knowledge_list`、单条/批量删除、分页/统计、既有 19 工具与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.7.1 发布后回写提交 `a2e95b2247c078658e2f59ba6e160546a4b4b537`（tag `v0.7.1` → `c98e5f7`）
- 证据：`.csiv/s29-check-all.txt`、`.csiv/s29-native-coverage.txt`、`.csiv/s29-wasm.txt`、`.csiv/s29-wasm-gc.txt`、`.csiv/s29-js.txt`、`.csiv/s29-coverage-gate.txt`、`.csiv/s29-complexity.txt`、`.csiv/s29-diff-self-test.txt`、`.csiv/s29-diff-coverage.txt`、`.csiv/s29-e2e-final.txt`、`.csiv/s29-manual-mutation.txt`、`.csiv/s29-mut-*.txt`、`.csiv/s29-green-*.txt`、`.csiv/s29-red-*.txt`、`.csiv/s29-info-final.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.7.md` Sprint 29：为本地知识库补齐可移植文档包导出与整包校验导入，在保持旧 REST/MCP/CLI 与存储契约兼容的前提下支持备份、跨实例迁移、默认跳过已有 id 或显式原子覆盖，并保证非法整包零写入。

- `shared/knowledge.mbt`：新增 `KNOWLEDGE_BUNDLE_VERSION="1.0"`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS=100`、`KnowledgeExportBundle {bundle_version,document_count,documents}`、`KnowledgeImportRequest {bundle,overwrite?}`、`KnowledgeImportResult {imported_documents,skipped_existing_ids,imported_count,skipped_count}`（均 Eq/Debug/ToJson/FromJson）、`normalize_knowledge_tag_filter`（省略/null→None，存在则 trim 后 1..64 字符，非法 `VALIDATION_ERROR`）、`build_knowledge_export_bundle`（标签精确过滤、保持输入顺序、bundle_version 固定、document_count=选中数量）与 `validate_knowledge_import_bundle`（版本匹配、`document_count==documents.length()`、文档数 1..100、包内 id 唯一、逐文档 `schema_version="1.0"`、合法 id、`created_at_ms>=0` 且 `updated_at_ms>=created_at_ms`、通过 ingest 规则重建 title/source/tags/content 并校验 `chunk_count`，成功返回按输入顺序规范化的文档并保留时间戳；任一失败整包 `VALIDATION_ERROR`）。
- `runtime/knowledge_store.mbt`：新增 `export_knowledge_bundle`（先验证/规范化 tag，再复用列表读取跳过损坏文档按 id 升序构造文档包）与 `import_knowledge_bundle`（先 shared 整包校验，失败不进入锁不写盘；单次 `with_data_lock` 内按包顺序处理，文件不存在或 `overwrite=true` 时 `save_knowledge_document_unlocked` 原子写入并进入 `imported_documents`，已存在且 `overwrite=false` 进入 `skipped_existing_ids`，覆盖可修复损坏同 id 文件；计数与数组长度一致，写错误直接返回）。
- HTTP/REST：新增 `GET /api/v1/knowledge/export[?tag=]`（200 `ApiResponse[KnowledgeExportBundle]`；非法/空标签 400 `VALIDATION_ERROR`；非 GET 405）与 `POST /api/v1/knowledge/import`（body `KnowledgeImportRequest`，200 `ApiResponse[KnowledgeImportResult]`；非法 JSON 400 `INVALID_JSON`；结构/整包/文档非法 400 `VALIDATION_ERROR`；非 POST 405）；`export`、`import` 作为知识路由保留字，不作文档 id；抽取 `resolve_knowledge_reserved_route` 分派保留字路由控制复杂度。
- MCP：工具数 19 → 21；新增第 20 个工具 `knowledge_export(tag?)`（可选字符串 `tag`）与第 21 个工具 `knowledge_import(bundle, overwrite?)`（必填 bundle JSON 对象、可选布尔 overwrite），复用 runtime 返回与 REST 相同载荷，严格参数白名单并新增 `opt_bool_field`/bundle 解码 helper，未知参数/类型错误/坏包返回 `VALIDATION_ERROR`；共 9 平台 + 11 知识 + `suggest_pipeline`。
- CLI：新增 `knowledge export [--tag tag]`（GET export；人类输出首行 `knowledge export: documents=X bundle_version=1.0`，随后每文档 `document: <id> <title>`；`--json` 原样输出 API JSON）与 `knowledge import --file <bundle.json> [--overwrite]`（本地读取并解析导出包，兼容原始 bundle 与 `knowledge export --json` 的 `ApiResponse` 包装，缺失/非法 JSON/非文档包本地报错；POST import；人类输出首行 `imported: X skipped: Y` 后接 `imported:`/`skipped:` 行）。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/029/`、`sprints-0.7/sprint-0.7.2.md` 同步；版本升至 `0.7.2`。

**过程纠偏（5 项）**：

- CLI 初版 `knowledge import` 的 `--file` 选项设 `required=true`，argparse 在解析阶段先报自带缺参错误；改为解析选项后由 `require_option` 返回统一消息 `missing required option --file`，并覆盖缺文件本地错误。
- e2e 首轮 REST 空白标签用 `%20%20` 但后端查询解析不 URL 解码，按字面 6 字符视为合法标签返回 200；按契约改为在 `parse_knowledge_export_tag` 区分参数存在性（`?tag=` 空值交 shared 校验返回 400），并同步 backend 测试与 e2e。
- e2e 首轮脚本导包文件命名替换表达式错误（`replace("-all-api.json", ...)` 生成 `kb-s29-export-bundle.json` 但后续读取 `kb-s29-bundle.json`），修正为替换 `-export-all-api.json`；另按全库导出 5 篇的既有 e2e 文档调整跳过/覆盖计数与恢复文档按 id 选取。
- 复杂度首轮 `build_knowledge_http_request`=18、`resolve_knowledge_route`=18 超阈值 15；分别抽取 `build_knowledge_export_request`/`build_knowledge_import_request` 与 `get_only_route`/`resolve_knowledge_reserved_route`，最终 68 文件/1060 函数 max=15 violations=0。
- 定向变异首轮 runtime 变异删除 overwrite 使用导致 `--deny-warn` 编译失败（unused_value）记 INVALID；改为 `if exists && overwrite`（保留变量使用、语义反转）后 7/7 KILLED，恢复后源文件 sha256 一致。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.7.1） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **469/469**；wasm **174/174**；wasm-gc **174/174**；js **176/176**（均 100%） | native 462；wasm/wasm-gc 172；js 174 | 100% | 达标（native +7；wasm/wasm-gc/js 各 +2） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 7870/8989 = **87.55%** | 7621/8734 = 87.26% | ≥87.26%（不降基线）且 ≥80% floor | 达标（**+0.29pp**） | `sh scripts/coverage-gate.sh` |
| 复杂度 | 68 文件/1060 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 68/1036，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **97.29%**（215/221；changed_files=9）PASS | 90.05%（570/633；11） | ≥80% | 达标 | `python scripts/diff-coverage-gate.py --base origin/main --head WORKTREE --threshold 80` |
| 定向变异 | 导出过滤/整包校验（计数、分块）/运行时覆盖/后端标签解码/MCP 布尔参数/CLI 标签请求手工定向 **7/7 KILLED**，0 存活/0 INVALID | 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（REST/CLI 导出全部与标签过滤、非法标签/非法 JSON/405、跳过不改既有文档、覆盖还原、整包非法零写入、坏文件本地拒绝、API 包装回灌、MCP id 50–57 导出/导入/跳过/恢复/校验错误/清理、`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约数分钟；single package 与定向变异单点秒级～十余秒 | 本地 fast ≤2 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1、`backend/router.mbt` 13/14、`backend/workflow_api.mbt` 27/28、`cmd/main/cli.mbt` 67/69、`mcp/protocol.mbt` 9/9、`mcp/tools.mbt` 36/36、`runtime/knowledge_store.mbt` 21/23、`shared/knowledge.mbt` 41/41、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的导出标签过滤、导入整包校验核心逻辑（`shared/knowledge.mbt`）、运行时覆盖语义（`runtime/knowledge_store.mbt`）、REST 标签参数解码（`backend/workflow_api.mbt`）、MCP 布尔参数（`mcp/tools.mbt`）与 CLI 标签查询构建（`cmd/main/cli.mbt`）。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p <pkg>` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s29-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s29-manual-mutation.txt` 与 `.csiv/s29-mut-*.txt`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- | --- |
| `shared_export_tag_filter_inverted` | `shared/knowledge.mbt` | `document.tags.contains(value)` → `!document.tags.contains(value)` | **KILLED** | `knowledge export bundle filters tags and validates options` 失败（`1 != 2`；shared 112/113） |
| `shared_import_document_count_unchecked` | `shared/knowledge.mbt` | `bundle.document_count != count` → `bundle.document_count < 0` | **KILLED** | `knowledge import bundle validates documents and roundtrips` 失败（计数不一致未被拒；shared 112/113） |
| `shared_import_chunk_count_unchecked` | `shared/knowledge.mbt` | `document.chunk_count != rebuilt.chunk_count` → `false` | **KILLED** | 同一测试失败（chunk_count 不一致未被拒；shared 112/113） |
| `runtime_import_overwrite_ignored` | `runtime/knowledge_store.mbt` | `if exists && !overwrite` → `if exists && overwrite` | **KILLED** | `knowledge export and import honor skip overwrite and validation` 失败（`3 != 0`；runtime 146/147） |
| `backend_export_tag_presence_dropped` | `backend/workflow_api.mbt` | `Some(raw) => normalize(Some(raw))` → `Some(_) => Ok(None)` | **KILLED** | `knowledge export and import REST gateway roundtrip` 失败（标签过滤篇数 `2 != 1`；backend 72/73） |
| `mcp_import_overwrite_bool_inverted` | `mcp/tools.mbt` | `Some(True) => Ok(Some(true))` → `Some(True) => Ok(Some(false))` | **KILLED** | `mcp knowledge export and import roundtrip` 失败（`0 != 2`；mcp 25/26） |
| `cli_export_tag_query_dropped` | `cmd/main/cli.mbt` | `Some(value) => query.push(("tag", value))` → `Some(_) => ()` | **KILLED** | `cli knowledge export and import command contracts` 失败（路径缺少 `?tag=agent`；cmd 38/39） |

- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target native --enable-coverage` 全绿。
- 边界声明：本轮为针对本期新增导出/导入关键分支的定向手工变异，不构成对全部算符/分支的穷尽变异；未运行整仓工具变异。未覆盖的其他分支由各层测试、e2e 与 cΔ WORKTREE 97.29% 共同约束。

## 4. 变更清单

- `shared/knowledge.mbt`：新增文档包常量/模型、标签规范化、导出包构造与整包导入校验纯函数。
- `runtime/knowledge_store.mbt`：新增 `export_knowledge_bundle` 与单次锁内 `import_knowledge_bundle`（跳过/覆盖/损坏修复/整包原子拒绝）。
- `backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`：新增 export/import 路由、分派、保留字、query/body decoder 与 handler；抽取保留字路由 helper 控制复杂度。
- `mcp/protocol.mbt`、`mcp/tools.mbt`：新增 `knowledge_export`、`knowledge_import` 定义与 handler、`opt_bool_field`/bundle 解码 helper；工具面 21、instructions 更新。
- `cmd/main/cli.mbt`：新增 `knowledge export [--tag]` 与 `knowledge import --file [--overwrite]` 解析、请求构建（导出/导入 helper）、本地 bundle/API 包装解析与人类格式化。
- 测试：`shared/knowledge_test.mbt`、`runtime/knowledge_store_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`。
- `scripts/e2e.sh`：0.7.2 REST/CLI 导出/导入/标签过滤/跳过/覆盖/非法整包/坏文件/API 包装回灌与 MCP id 50–57 导出/导入/跳过/恢复/错误/清理。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/029/`、`docs/quality/sprint-0.7.2.md`、`sprints-0.7/sprint-0.7.2.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.7.2`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| CLI import `--file` argparse `required=true` 先于本地统一错误 | 改为选项解析 + `require_option` 统一消息并覆盖缺文件 | closed（resolved） |
| REST `?tag=%20%20` 因 query 不 URL 解码被视为字面合法标签 | 按契约区分参数存在性，空 `?tag=` 交 shared 校验 400；测试/e2e 同步 | closed（resolved） |
| e2e 导包文件命名替换错误导致读取不存在文件 | 修正 replace 目标；跳过/覆盖计数与恢复断言按全库 5 篇精确化 | closed（resolved） |
| 复杂度首轮 `build_knowledge_http_request`=18、`resolve_knowledge_route`=18 | 抽取 export/import 请求构建与保留字路由 helper；最终 68 文件/1060 函数 max=15 violations=0 | closed（resolved） |
| 变异首轮 runtime 删除 overwrite 使用触发 `--deny-warn` unused_value 编译失败 INVALID | 改为 `if exists && overwrite` 保持变量使用并反转语义；最终 7/7 KILLED | closed（resolved） |
| CLI `--json` 导出为 `ApiResponse` 包装而 import 初版仅接受原始 bundle | `parse_knowledge_export_bundle` 兼容原始 bundle 与 `ApiResponse` 包装，单元与 e2e 覆盖 | closed（resolved） |

## 6. 发布记录

- 主提交：`9f6c361078b3dca54658e76177baced73ad4b6cb`（`Sprint 29 (v0.7.2): knowledge export and import`）；annotated tag `v0.7.2`（对象 `1f2d1f16f4ad4de141730508c078041d4429bf6e`）→ `9f6c361078b3dca54658e76177baced73ad4b6cb`。
- GitHub push（Git Data API）：remote main `a2e95b2247c078658e2f59ba6e160546a4b4b537` → `9f6c361078b3dca54658e76177baced73ad4b6cb`，41 blobs，tree `a6da20fb456d5be674a0e44e119ecc6cf61cd2bb` 与 commit 均逐字节一致，`v0.7.2` created -> `9f6c361078b3dca54658e76177baced73ad4b6cb`。
- `moon publish`：exit 0，`walkzzz-opforge-0.7.2.zip` 解包复核 `moon check` 通过，Server status 200 OK。
- 发布回写提交：见 `git log` 中 `Sprint 29 docs: record v0.7.2 release evidence`（在 `v0.7.2` tag 之后的文档证据提交）。
