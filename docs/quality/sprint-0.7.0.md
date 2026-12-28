# Sprint 27（v0.7.0）质量报告：知识库生命周期治理

- 日期：2026-12-28
- 档位：M（扩展 `shared` 知识列表分页/标签过滤模型与校验、`runtime` 锁内删除与分页读取、HTTP REST 路由、MCP 工具与 CLI 命令；全部新增为 additive；不改旧 `GET /api/v1/knowledge` 数组行为、无参 MCP `knowledge_list`、既有 16 工具与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.3 发布后回写提交 `91d735d3ddbd5dbdc618789ea7d8a53a60cef495`（tag `v0.6.3` → `560a288`）
- 证据：`.csiv/s27-check-all.txt`、`.csiv/s27-test-native-final.txt`、`.csiv/s27-test-wasm.txt`、`.csiv/s27-test-wasm-gc.txt`、`.csiv/s27-test-js.txt`、`.csiv/s27-coverage.txt`、`.csiv/s27-complexity.txt`、`.csiv/s27-diffcov-self.txt`、`.csiv/s27-diffcov.txt`、`.csiv/s27-e2e-final.txt`、`.csiv/s27-manual-mutation.txt`、`.csiv/s27-mut-*.txt`、`.csiv/s27-test-shared-ac1.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.7.md` Sprint 27：为本地知识库补齐列表生命周期治理，在保持旧 API/工具/存储契约兼容的前提下新增分页与标签精确过滤、锁内单条删除，并保证删除后列表、分页、检索、混合检索、grounded answer 引用与 MCP Resources 一致移除。

- `shared/knowledge.mbt`：新增 `KnowledgeListOptions` / `KnowledgeListPage`（Eq/Debug/ToJson/FromJson）、常量 `DEFAULT_KNOWLEDGE_PAGE_SIZE=20`、`MAX_KNOWLEDGE_PAGE_SIZE=100`、`MAX_KNOWLEDGE_PAGE=100000`、`validate_knowledge_list_options` 与纯函数 `paginate_knowledge_documents`（先按 tag 精确过滤再保序切页，返回 total/has_more）。
- `runtime/knowledge_store.mbt`：新增 `list_knowledge_page` 与 `delete_knowledge_document`（校验 id、数据目录锁内加载并删除 `<data_dir>/knowledge/<id>.json`、缺失返回 NotFound、返回被删文档）。
- HTTP/REST：新增 `GET /api/v1/knowledge/page?page=&page_size=&tag=`（`ApiResponse[KnowledgeListPage]`）与 `DELETE /api/v1/knowledge/{id}`（200 返回被删 `KnowledgeDocument`）；`page` 作为知识路由保留字；旧 `GET /api/v1/knowledge` 仍返回完整数组。
- MCP：工具数 16 → 17；`knowledge_list` 新增可选 `page`/`page_size`/`tag`（无参数仍返回旧数组，任一存在返回分页对象）；新增 `knowledge_delete(id)`（9 平台 + 7 知识 + `suggest_pipeline`）。
- CLI：`knowledge list [--page N] [--page-size N] [--tag T]`（无选项保持旧端点/旧输出）与 `knowledge delete <id>`，新增分页摘要格式化。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/027/`、`sprints-0.7/sprint-0.7.0.md` 同步；版本升至 `0.7.0`。

**过程纠偏（9 项）**：

- `paginate_knowledge_documents` 初版将 MoonBit 保留字 `include` 用作局部变量导致编译失败；改名 `tag_matches`。
- runtime 白盒测试中本地同步 `fn` 包裹 async 调用失败；改为 request 数组循环。
- MCP `knowledge_list` 的 `tag` 初版用 `opt_trimmed_string_field` 吞掉空白字符串；改用 `opt_string_field` 进入 shared 校验返回 `VALIDATION_ERROR`。
- runtime 删除后检索测试 query `"alpha"` 仍命中其他文档；改用被删文档唯一特征词后通过。
- e2e 首轮 CLI 非法 page=0 在本地解析阻断输出校验消息而非 `VALIDATION_ERROR`；断言匹配实际消息。
- e2e 第 2 轮 `grep isError` 误判成功响应 `"isError":false`；改为 `grep '"isError":true'`。
- 文档批量补丁在 `docs/mcp.md` 因 old string 多写 `- ` 前缀中止；重读单层 bullet 并分批重跑。
- 版本提升后 `cmd/main/main_wbtest.mbt` 仍断言 `opforge 0.6.` 导致首轮 native 455/456；更新为 `opforge 0.7.`。
- 复杂度首轮 `resolve_knowledge_route` 17>15；抽取 `is_knowledge_reserved_id` 与 `resolve_knowledge_item_route`，最终 0 违规。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.6.3） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **457/457**；wasm **170/170**；wasm-gc **170/170**；js **172/172**（均 100%） | native 453；wasm/wasm-gc 167；js 169 | 100% | 达标（native +4；wasm/wasm-gc/js 各 +3） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 7456/8566 = **87.04%** | 7296/8391 = 86.95% | ≥86.95%（不降基线）且 ≥80% floor | 达标（**+0.09pp**） | `sh scripts/coverage-gate.sh` |
| 复杂度 | 68 文件/1020 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 68/1006，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **88.21%**（434/492；changed_files=11）PASS | 87.65%（298/340；10） | ≥80% | 达标 | `python scripts/diff-coverage-gate.py --base origin/main --head WORKTREE --threshold 80` |
| 定向变异 | 新增分页/标签过滤/边界校验手工定向 **6/6 KILLED**，0 存活/0 INVALID | 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（分页 page1/page2、非法 page 拒绝、删除、检索/列表清理、MCP 分页/delete/资源不可读/tag cleanup total 0、HTTP/MCP 逐字段一致；`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约数分钟；single package 与定向变异单点秒级～十余秒 | 本地 fast ≤2 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1、`backend/router.mbt` 12/12、`backend/workflow_api.mbt` 50/56、`cmd/main/cli.mbt` 92/106、`mcp/protocol.mbt` 22/22、`mcp/tools.mbt` 53/63、`runtime/knowledge_model.mbt` 80/97、`runtime/knowledge_store.mbt` 13/16、`shared/knowledge.mbt` 48/51、`shared/model.mbt` 63/68、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的知识列表分页/标签过滤/边界校验核心逻辑（`shared/knowledge.mbt`）。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p shared` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s27-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s27-manual-mutation.txt` 与 `.csiv/s27-mut-*.txt`。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `knowledge_page_lower_bound` | page 下界 `resolved_page < 1` → `< 0` | **KILLED** | `knowledge list options validate pagination and tag` 失败（page=0 未被拒；shared 107/108） |
| `knowledge_page_size_upper_bound` | page_size 上界 `> MAX_KNOWLEDGE_PAGE_SIZE` → `> 1000` | **KILLED** | 同一测试失败（page_size=101 未被拒；shared 107/108） |
| `knowledge_list_tag_max_length` | `trimmed.length() > 64` → `> 100` | **KILLED** | 同一测试失败（65 字符 tag 未被拒；shared 107/108） |
| `knowledge_list_tag_filter` | `Some(tag) => document.tags.contains(tag)` → `Some(_tag) => true` | **KILLED** | `knowledge pagination filters tags and slices deterministically` 失败（total `5 != 3`；shared 107/108） |
| `knowledge_page_offset` | `(options.page - 1) * options.page_size` → `options.page * options.page_size` | **KILLED** | 同一测试失败（页内文档数 `0 != 1`；shared 107/108） |
| `knowledge_page_has_more` | `has_more: index < total` → `has_more: index <= total` | **KILLED** | 同一测试失败（`has_more` `true != false`；shared 107/108） |

- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target native --enable-coverage` 全绿。
- 边界声明：本轮为针对新增分页/标签过滤/边界校验逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。REST/MCP/CLI/运行时分支由新增集成测试、e2e 与 cΔ WORKTREE 88.21% 共同约束。

## 4. 变更清单

- `shared/knowledge.mbt`：新增分页常量、`KnowledgeListOptions`/`KnowledgeListPage`、`validate_knowledge_list_options`、`paginate_knowledge_documents`。
- `runtime/knowledge_store.mbt`：新增 `list_knowledge_page`、`delete_knowledge_document`。
- `backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`：新增 page/delete 路由、分派、查询解析与 handler；抽取知识路由 helper 控制复杂度。
- `mcp/protocol.mbt`、`mcp/tools.mbt`：`knowledge_list` 可选分页/标签参数、新增 `knowledge_delete`；工具面 17。
- `cmd/main/cli.mbt`：新增 `knowledge list` 选项与 `knowledge delete`、分页格式化。
- 测试：`shared/knowledge_test.mbt`、`runtime/knowledge_store_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`、`cmd/main/main_wbtest.mbt`。
- `scripts/e2e.sh`：0.7.0 分页/删除/检索清理与 MCP id 34–41、HTTP/MCP 分页逐字段一致。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.7.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/027/`、`docs/quality/sprint-0.7.0.md`、`sprints-0.7/sprint-0.7.0.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.7.0`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| `paginate_knowledge_documents` 使用 MoonBit 保留字 `include` | 改名 `tag_matches` | closed（resolved） |
| runtime 白盒异步测试本地同步闭包编译失败 | 改为 request 数组循环异步调用 | closed（resolved） |
| MCP 空 tag 被 `opt_trimmed_string_field` 吞掉 | `tag` 改用 `opt_string_field` 进入 shared 校验 | closed（resolved） |
| runtime 删除后 search query 不唯一 | 测试改用被删文档唯一特征词 | closed（resolved） |
| e2e CLI 非法 page 本地校验错误文本不匹配 | 断言匹配 `knowledge list page must be 1..100000` | closed（resolved） |
| e2e MCP `isError` 误判成功响应 | 改为 `grep '"isError":true'` | closed（resolved） |
| 文档补丁 old string 多写 `- ` 前缀中止 | 重读实际 bullet 并分批重跑成功 | closed（resolved） |
| 版本测试仍断言 `opforge 0.6.` | 更新为 `opforge 0.7.` | closed（resolved） |
| 复杂度首轮 `resolve_knowledge_route` 17>15 | 抽取保留字与 item 路由 helper；最终 68 文件/1020 函数 max=15 violations=0 | closed（resolved） |