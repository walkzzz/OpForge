# Sprint 27 (v0.7.0) 独立验证记录

- 日期：2026-12-28
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`91d735d3ddbd5dbdc618789ea7d8a53a60cef495`（S26 v0.6.3 发布后文档回写提交；tag `v0.6.3` → `560a288`）
- 证据：`.csiv/s27-check-all.txt`、`.csiv/s27-test-native-final.txt`、`.csiv/s27-test-wasm.txt`、`.csiv/s27-test-wasm-gc.txt`、`.csiv/s27-test-js.txt`、`.csiv/s27-coverage.txt`、`.csiv/s27-complexity.txt`、`.csiv/s27-diffcov-self.txt`、`.csiv/s27-diffcov.txt`、`.csiv/s27-e2e-final.txt`、`.csiv/s27-manual-mutation.txt`、`.csiv/s27-mut-*.txt`、`.csiv/s27-test-shared-ac1.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 25 条带标签文档分页与总览 | ✅ | `shared/knowledge.mbt` 新增 `KnowledgeListOptions`/`KnowledgeListPage`、常量、`validate_knowledge_list_options` 与 `paginate_knowledge_documents`；`knowledge pagination handles 25 tagged documents across pages` 构造 25 条 agent/ops 交替标签文档，断言 `page=1&page_size=10&tag=agent` 命中 10 条、total=13、has_more=true 且首尾为 kb-1/kb-19，`page=2&page_size=10&tag=agent` 命中 kb-21/23/25、total=13、has_more=false；既有 `knowledge pagination filters tags and slices deterministically` 覆盖默认值、越界页、JSON 往返与输出保序。 |
| AC2 非法分页参数与旧列表兼容 | ✅ | shared `knowledge list options validate pagination and tag` 覆盖 page=0/100001、page_size=0/101、空白 tag、65 字符 tag 均 `VALIDATION_ERROR`；`backend/workflow_api_wbtest.mbt` 覆盖非法 page/page_size、非整数参数、超长 tag 返回 400 且 `GET /api/v1/knowledge` 仍返回完整数组；`backend/router_wbtest.mbt` 覆盖 `/page` POST 405、保留字与额外段 404。 |
| AC3 删除及全链路一致清理 | ✅ | `runtime/knowledge_store.mbt` 新增锁内 `delete_knowledge_document`（非法 id 校验、缺失 404、删除并返回被删文档）；REST `DELETE /api/v1/knowledge/{id}` 成功 200、重复 DELETE/GET 404；`backend/workflow_api_wbtest.mbt` 断言删除后 search/page 不再含被删 id；`runtime/knowledge_store_wbtest.mbt` 覆盖分页列表、删除与检索清理；`mcp/mcp_wbtest.mbt` 断言删除后文件消失、list 为空、search total_documents=0 且 hits 空、重复删除 NOT_FOUND、resources/read 返回 RPC_RESOURCE_NOT_FOUND；e2e 覆盖删除后唯一词检索不再命中与 `opforge://knowledge/kb-e2e` 返回 `-32002`。 |
| AC4 MCP 工具契约与工具面 17 | ✅ | `mcp/protocol.mbt` 工具面 16→17，`knowledge_list` 新增可选 page/page_size/tag，新增 `knowledge_delete`；`mcp/mcp_wbtest.mbt` 断言工具数/工具名、无参旧数组、带分页对象、非法 page/tag/类型 `VALIDATION_ERROR`、delete 白名单/必填/类型错误/成功/重复删除错误。 |
| AC5 CLI 新命令与旧行为兼容 | ✅ | `cmd/main/cli.mbt` 新增 `knowledge list --page/--page-size/--tag`（无选项保持旧端点和旧输出）与 `knowledge delete <id>`；`cmd/main/cli_wbtest.mbt` 覆盖选项解析、分页请求路径、无效 page/非整数 page-size/空 tag、DELETE 请求、分页摘要与文档摘要格式化。 |
| AC6 e2e REST/MCP/CLI 闭环与一致性 | ✅ | `scripts/e2e.sh` exit 0（`.csiv/s27-e2e-final.txt`）：`knowledge page one ok: 2`、`knowledge page two ok: 2`、`deleted knowledge search cleanup ok: 1`、`knowledge delete list cleanup ok: 1`、`http/mcp knowledge_list consistency ok`，末行 `e2e completed successfully`；MCP 段覆盖 id 34–41 分页/非法 page/CLI 逐字段一致/delete/资源不可读/清理后 total 0。 |
| AC7 质量门禁、变异与文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/定向变异见下；版本 0.7.0 四处一致；活动文档、Skill/知识与报告同步；本规格包 tasks T1–T7 全部勾选。 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 分页模型、边界校验、标签过滤与稳定切页 | shared | `knowledge list options validate pagination and tag`、`knowledge pagination filters tags and slices deterministically`、`knowledge pagination handles 25 tagged documents across pages` |
| T-02 | 锁内分页读取与删除生命周期 | runtime | `knowledge paginated list and delete lifecycle`（并更新运行时知识测试） |
| T-03 | 路由解析/保留字/405/404 | backend | `knowledge routes resolve collection search and item methods` 新增 page GET/POST405、DELETE id、delete page 405、page 额外段 404、POST id 405 断言 |
| T-04 | REST 网关分页/标签/删除全链路 | backend | `workflow and knowledge REST gateway end to end` 新增 ingest 3 文档、分页/标签过滤、非法参数 400、DELETE 成功、GET/重复 DELETE 404、search/page 清理断言 |
| T-05 | MCP 工具面 17 与分页/删除 roundtrip | mcp | 更新工具数/工具名断言；新增分页、非法参数、delete、清理与资源不可读断言（含 `mcp knowledge answer and hybrid search roundtrip` 扩展） |
| T-06 | CLI 解析/请求/格式化/容错 | cmd | `cli knowledge commands parse build and format` 扩展分页选项与 delete 分支；`main_wbtest` 版本前缀更新 |
| T-07 | e2e 分页/删除与检索/资源一致性 | e2e | `scripts/e2e.sh` 0.7.0 段与 MCP id 34–41（`.csiv/s27-e2e-final.txt`） |
| T-08 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC7 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T7 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **`include` 保留字**：`paginate_knowledge_documents` 初版以 `include` 作局部变量，MoonBit 编译报错；改名 `tag_matches` 后通过。
2. **runtime 测试本地异步闭包**：白盒测试中本地同步 `fn` 包裹 async 调用失败；改为 request 数组循环调用，异步测试通过。
3. **MCP 空 tag 被吞**：`knowledge_list` 的 `tag` 初版用 `opt_trimmed_string_field`，`"   "` 被当成缺省而静默忽略；改用 `opt_string_field` 交由 shared 校验返回 `VALIDATION_ERROR`。
4. **runtime 删除后检索断言非唯一**：初版删除后用 query `"alpha"` 仍命中其他文档导致断言失败；改为引用被删文档唯一特征词后测试通过。
5. **e2e 本地校验错误文本**：首轮 CLI 非法 page=0 在本地解析阻断，输出 `knowledge list page must be 1..100000` 而非 `VALIDATION_ERROR`；断言改为匹配实际校验消息。
6. **e2e MCP `isError` 误判**：第 2 轮用 `grep isError` 将成功响应的 `"isError":false` 判为错误；改为 `grep '"isError":true'`，第 3 轮及最终复核通过。
7. **文档补丁 old string 前缀**：批量文档脚本在 `docs/mcp.md` 因 old string 多写 `- ` 前缀中止；重读实际单层 bullet 并分批重跑，全部目标文档写入成功。
8. **既有版本测试前缀**：版本升至 0.7.0 后 `cmd/main/main_wbtest.mbt` 仍断言 `opforge 0.6.`，全量 native 首轮 456 total/455 pass/1 fail；更新为 `opforge 0.7.` 后通过。
9. **复杂度首轮 `resolve_knowledge_route` 17>15**：抽取 `is_knowledge_reserved_id` 与 `resolve_knowledge_item_route` 两个私有 helper；最终 68 文件/1020 函数 max=15 violations=0。

## AC7 门禁明细（最终代码与测试状态）

- `moon info`、`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0（`.csiv/s27-info.txt`、`.csiv/s27-fmt-final3.txt`、`.csiv/s27-check-all.txt`）
- `moon test --deny-warn --target native --enable-coverage` exit 0（`.csiv/s27-test-native-final.txt`）：native **457/457**；wasm **170/170**；wasm-gc **170/170**；js **172/172**
- 业务覆盖 **7456/8566 = 87.04%**（floor 80% PASS；基线 7296/8391 = 86.95%，+0.09pp；`.csiv/s27-coverage.txt`）
- 复杂度 `68 文件 / 1020 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s27-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s27-diffcov-self.txt`）；WORKTREE **88.21%**（434/492；changed_files=11）PASS（`.csiv/s27-diffcov.txt`）
- e2e exit 0（`.csiv/s27-e2e-final.txt`：0.7.0 分页/删除/清理标记与 `e2e completed successfully`）
- 定向变异 **6/6 KILLED**（`.csiv/s27-manual-mutation.txt`、`.csiv/s27-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.7.0`

## 定向变异（新增知识分页/标签过滤核心逻辑）

命令/脚本：`.csiv/s27-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p shared`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s27-manual-mutation.txt` 与 `.csiv/s27-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `knowledge_page_lower_bound` | `shared/knowledge.mbt` | page 下界 `< 1` → `< 0` | **KILLED** | `knowledge list options validate pagination and tag` 失败（page=0 未被拒；shared 107/108） |
| `knowledge_page_size_upper_bound` | `shared/knowledge.mbt` | page_size 上界 `> MAX_KNOWLEDGE_PAGE_SIZE` → `> 1000` | **KILLED** | 同一测试失败（page_size=101 未被拒；shared 107/108） |
| `knowledge_list_tag_max_length` | `shared/knowledge.mbt` | `trimmed.length() > 64` → `> 100` | **KILLED** | 同一测试失败（65 字符 tag 未被拒；shared 107/108） |
| `knowledge_list_tag_filter` | `shared/knowledge.mbt` | `Some(tag) => document.tags.contains(tag)` → `Some(_tag) => true` | **KILLED** | `knowledge pagination filters tags and slices deterministically` 失败（total `5 != 3`；shared 107/108） |
| `knowledge_page_offset` | `shared/knowledge.mbt` | `(options.page - 1) * options.page_size` → `options.page * options.page_size` | **KILLED** | 同一测试失败（页内文档数 `0 != 1`；shared 107/108） |
| `knowledge_page_has_more` | `shared/knowledge.mbt` | `has_more: index < total` → `has_more: index <= total` | **KILLED** | 同一测试失败（`has_more` `true != false`；shared 107/108） |

- 边界声明：本轮为针对新增分页/标签过滤/边界校验逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。REST/MCP/CLI/运行时分支由新增集成测试、e2e 与 cΔ WORKTREE 88.21% 共同约束。

## RELEASE

- 主提交：`dca4bb76b44a4f9e082023f7c29a00f828b7403e`（`Sprint 27 (v0.7.0): knowledge lifecycle governance`，父提交 `91d735d3ddbd5dbdc618789ea7d8a53a60cef495`）。
- 本地 annotated tag：`v0.7.0`（tag 对象 `b68e32deae5c05f2f24a6cacc3940c47264e4cf1` → 提交 `dca4bb76b44a4f9e082023f7c29a00f828b7403e`）。
- GitHub 远端同步（Git Data API，`.csiv/s27-push.sh` / `.csiv/github-push-api-s27.py`）：初始发布上传 42 个 blob，tree `195918dd077711dca3d8979cc4709230bbaa7679` 与本地一致，commit 与本地一致，`main` `91d735d` → `dca4bb7`，远端 tag `v0.7.0` 创建指向 `dca4bb7`；发布后回写 followup 见 `.csiv/state.json`（`.csiv/s27-push-out.txt`）。
- `moon publish`（`.csiv/s27-publish.sh` / `.csiv/s27-publish-out.txt`）：exit 0；`walkzzz-opforge-0.7.0.zip` 打包与解包校验 `Check passed`；`Server status: 200 OK`。