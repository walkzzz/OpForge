# Sprint 25 (v0.6.2) 独立验证记录

- 日期：2026-12-28
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`506d70c16099d089a81e1d168be7a5e1a0f706d7`（v0.6.1 发布后回写提交；tag `v0.6.1` → `84d5339`）
- 证据：`.csiv/s25-check.txt`、`.csiv/s25-test-all.txt`、`.csiv/s25-coverage.txt`、`.csiv/s25-complexity.txt`、`.csiv/s25-diffcov-self.txt`、`.csiv/s25-diffcov.txt`、`.csiv/s25-diffcov-range.txt`、`.csiv/s25-e2e.txt`、`.csiv/s25-manual-mutation.txt`、`.csiv/s25-mut-*.txt`、`.csiv/s25-shared-post.txt`、`.csiv/s25-sync-out.txt`、`.csiv/s25-doctor-out.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 建议模型与请求校验 | ✅ | `shared/workflow.mbt` 新增请求/结果/证据模型（Eq/Debug/ToJson/FromJson）与 `validate_pipeline_suggestion_request`；`workflow suggestion validates request bounds` 覆盖空 target、max_operators=5、max_evidence=0、路径型 pipeline_id；`workflow suggestion validates invalid ranges ids and truncates evidence` 覆盖保留名 `validate`、`a/b`、`.hidden`、max_operators=0、max_evidence=21、501 字符 target；`edge branches...` 覆盖默认值/长标签/非法 float 范围 |
| AC2 算子匹配/参数合成/组合挖掘/草案确定性 | ✅ | `selects matching operator and drafts params` 验证仅选 `text.length`、id `draft-text`、步骤 `step_1`、输出 `step_1_output`、算子 pin `1.0.0`、String 参数=target、算子证据与 `no composition` 告警；`uses selected composition evidence` 验证有序组合 `["text.count","text.length"]`、2 步 1 边、`selected:true`、support=2；`rejects inactive and unmatched operators` 验证非活跃与空枚举算子不参与；`synthesizes all parameter types` 验证 Int 下界 1.5→2、Float=0.5、Bool=false、Path=target、Enum 取首项、Json=`{}`、默认 id/name 与双告警；`validates invalid ranges...` 验证非法 int 范围算子不参与、重复算子取首版本、证据按 max_evidence 截断；`edge branches...` 验证 max_operators=1 不做组合、含非候选成员的混合组合被排除、无 RAG 仍可出草案、长标签 `...` 截断 |
| AC3 运行时统一编排 | ✅ | `runtime/workflow.mbt` 的 `suggest_pipeline_from_store` 校验请求、分页 `@core.list_operators` 仅取 Active、`list_pipelines`、`search_knowledge` 后调用 shared 建议器；`workflow runtime suggestion uses registry, pipelines and RAG` 在注册算子/保存流水线/入库知识后校验草案 id、选中 `text.length`、RAG 命中 `kb-workflow` |
| AC4 HTTP REST 网关 | ✅ | `backend/router.mbt` 新增流水线 suggest 路由与知识集合/search/item 路由；`backend/workflow_api.mbt` 新增解码与 handler；router 白盒测试覆盖 suggest POST/GET/ID 保留、knowledge 各方法与 405/404、search 不作 id；`backend/workflow_api_wbtest.mbt` 走真实 `with_api_server` 覆盖知识 ingest/list/get/缺失 404/search/默认 limit/非法 JSON/非法模型/空 query 与建议成功/非法 JSON/非法模型/空 target/无匹配算子/GET 405/knowledge search GET 405 |
| AC5 MCP `suggest_pipeline` 与兼容 | ✅ | `mcp/protocol.mbt` 工具数 13→14、已知工具列表加入 `suggest_pipeline`；`mcp/tools.mbt` 白名单解析+可选字段+统一错误；`mcp/mcp_wbtest.mbt` 工具数/工具名断言更新，新增 `mcp suggest_pipeline reuses shared workflow suggestion` 覆盖成功 payload、空 target `VALIDATION_ERROR`、未知参数拒绝、越界 max_operators 拒绝；既有 9 平台工具+4 知识工具测试保持通过 |
| AC6 CLI 命令 | ✅ | `cmd/main/cli.mbt` 新增 `pipeline suggest` 与 `knowledge ingest|search|list|get`；`cmd/main/cli_wbtest.mbt` 覆盖解析、REST 请求体、JSON/人类格式化、空响应与非法响应容错 |
| AC7 e2e 建议→校验→运行与 HTTP/MCP 一致性 | ✅ | `scripts/e2e.sh` exit 0（`.csiv/s25-e2e.txt`）：知识 REST/CLI 入库/列表/读取/检索贯通；`pipeline suggest --target "character length" ...` 输出 selected `text.length`、id `suggested-e2e`、1 step、参数与知识证据 `kb-rest`；随后 `validate` 为 valid、`save`、`run start run-suggest-e2e`、`run get status=succeeded`；MCP stdio 新增 `suggest_pipeline`、`knowledge_get`、`knowledge_list`、空 target 负向；对同参数 CLI（HTTP）与 MCP 建议结果逐字段比较并输出 `http/mcp suggestion consistency ok: suggested-consistency` |
| AC8 质量门禁与文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/定向变异见下；版本 0.6.2 四处一致；文档同步且本规格包 tasks 全部勾选 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 请求边界校验 | shared | `workflow suggestion validates request bounds`、`workflow suggestion validates invalid ranges ids and truncates evidence` |
| T-02 | 算子选择、参数合成、输出声明 | shared | `workflow suggestion selects matching operator and drafts params`、`workflow suggestion synthesizes all parameter types` |
| T-03 | 组合挖掘与混合组合排除 | shared | `workflow suggestion uses selected composition evidence`、`workflow suggestion edge branches skip composition and truncate long labels` |
| T-04 | 非活跃/空枚举/非法范围拒绝 | shared | `workflow suggestion rejects inactive and unmatched operators`、`workflow suggestion edge branches skip composition and truncate long labels` |
| T-05 | 证据截断/去重/默认名称 | shared | `workflow suggestion validates invalid ranges ids and truncates evidence`、`workflow suggestion edge branches skip composition and truncate long labels` |
| T-06 | runtime 注册表+流水线+RAG 编排 | runtime | `workflow runtime suggestion uses registry, pipelines and RAG` |
| T-07 | HTTP 路由解析/保留字/405/404 | backend | `backend/router_wbtest.mbt` 新增的 suggest 与 knowledge 路由测试 |
| T-08 | HTTP 网关端到端（知识+建议） | backend | `workflow and knowledge REST gateway end to end` |
| T-09 | MCP 工具面与 `suggest_pipeline` | mcp | `mcp suggest_pipeline reuses shared workflow suggestion`（并更新工具数/工具名断言） |
| T-10 | CLI 新命令解析/格式/容错 | cmd | `cmd/main/cli_wbtest.mbt` 新增 pipeline suggest 与 knowledge 四命令测试 |
| T-11 | e2e 建议→校验→保存→运行与 HTTP/MCP 一致性 | e2e | `scripts/e2e.sh` 全流程（`suggestion ok: ['text.length'] suggested-e2e`、`http/mcp suggestion consistency ok: suggested-consistency`、`e2e completed successfully`） |
| T-12 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC8 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T7 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **建议器草案步骤缺 outputs**：首轮 e2e 在 `run-suggest-e2e` 运行阶段报 `OUTPUT_EMPTY`，根因为 `draft_operator_step` 未声明步骤输出。为每步添加 `outputs: [DataRef::new("\{step_id}_output")]`，并在 shared 测试断言 `step.outputs[0].name == "step_1_output"`；e2e 复跑通过。
2. **复杂度门禁首轮 5 个函数违规**：拆分建议器参数合成/候选收集/组合打分/链选择/名称解析/步骤生成等小函数，并拆分 router 与 CLI 格式化分派；最终 `max=15`、violations=0。
3. **定向变异首轮 2 个 INVALID**：`workflow_min_int_ceiling` 与 `workflow_required_params_skipped` 命中负向测试的 `abort()` 分支导致测试进程 `0xc0000409`、无 `Total tests:` 行，按规则记 INVALID。将负向分支改为 `assert_true(false)` 后复跑，6/6 KILLED；未删断言、未改生产逻辑。
4. **CSIV `sync_publish` 状态**：`sync_publish.py --mode auto` 返回 `same-version-different-content`（本地/远端同为已发布的 CSIV 版本），`doctor.sh` DOCTOR PASS；按规则不重发同版本、不自动升版，沿用本地版本完成门禁。

## AC8 门禁明细

- `moon info` exit 0、`moon fmt` exit 0、`moon check --deny-warn --target all` exit 0（`.csiv/s25-check.txt`）
- `moon test --deny-warn --target all` exit 0（`.csiv/s25-test-all.txt`）：native **443/443**；wasm **162/162**；wasm-gc **162/162**；js **164/164**
- 业务覆盖 **6934/7978 = 86.91%**（floor 80% PASS；基线 6385/7353 = 86.84%，+0.07pp；`.csiv/s25-coverage.txt`）；全仓 **7677/8724**
- 复杂度 `66 文件 / 966 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s25-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s25-diffcov-self.txt`）；WORKTREE **87.43%**（459/525；changed_files=10）PASS（`.csiv/s25-diffcov.txt`）；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（`.csiv/s25-diffcov-range.txt`）
- e2e exit 0（`.csiv/s25-e2e.txt`：`e2e completed successfully`）
- 定向变异 **6/6 KILLED**（`.csiv/s25-manual-mutation.txt`、`.csiv/s25-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.6.2`

## 定向变异（新增建议器核心逻辑）

命令/脚本：`.csiv/s25-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p shared`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s25-manual-mutation.txt` 与 `.csiv/s25-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `workflow_min_int_ceiling` | `shared/workflow.mbt` | 下界整数取整少加 1 | **KILLED** | `workflow suggestion synthesizes all parameter types` 断言失败（shared 100/101） |
| `workflow_min_operators_lower_bound` | `shared/workflow.mbt` | max_operators 下界 `<1` → `<0` | **KILLED** | `workflow suggestion validates invalid ranges...` 失败（shared 100/101） |
| `workflow_reserved_pipeline_id` | `shared/workflow.mbt` | 保留名去掉 `validate` | **KILLED** | 同一测试失败（shared 100/101） |
| `workflow_required_params_skipped` | `shared/workflow.mbt` | 必填参数合成条件恒假 | **KILLED** | 4 个测试失败（参数缺失/空枚举误判/Int 未合成/非法范围未拒；shared 97/101） |
| `workflow_default_name_prefix` | `shared/workflow.mbt` | 默认名 `Suggested:` → `Suggestion:` | **KILLED** | 2 个测试失败（`"Suggestion: alpha" != "Suggested: alpha"`；shared 99/101） |
| `workflow_step_outputs_omitted` | `shared/workflow.mbt` | 步骤 outputs 清空 | **KILLED** | `workflow suggestion selects matching operator...` 报 `0 != 1`（shared 100/101） |

- 首轮 2 个 INVALID 已按受控纠偏记录；最终无存活、无 INVALID。
- 边界声明：本轮为针对新增建议器核心逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。

## RELEASE

- 主提交：`3729b332b9c5c26673dc68dbab5cab1266b7d6f6`（`Sprint 25 (v0.6.2): agent workflow and gateway alignment`，父提交 `506d70c16099d089a81e1d168be7a5e1a0f706d7`）。
- 本地 annotated tag：`v0.6.2`（tag 对象 `7789fb78646eb010cea2d65c2651af59bdc87f6f` → 提交 `3729b33`）。
- GitHub 远端同步（Git Data API，`.csiv/s25-push.sh` / `.csiv/github-push-api-s25.py` / `.csiv/s25-push-out.txt`）：上传 42 个 blob；tree `34b7e125ec9a81f995b365f2dcf2c155c46c01f3` 与本地一致；commit 与本地一致；`main` `506d70c` → `3729b33`；远端 tag `v0.6.2` 指向 `3729b33`；`git fetch origin` 后本地 `origin/main` = `3729b33`。
- `moon publish`（`.csiv/s25-publish.sh` / `.csiv/s25-publish-out.txt`）：exit 0；`walkzzz-opforge-0.6.2.zip` 打包与解包校验 `Check passed`；`Server status: 200 OK`。