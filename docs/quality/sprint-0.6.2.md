# Sprint 25（v0.6.2）质量报告：Agent 工作流与网关对齐

- 日期：2026-12-28
- 档位：M（扩展 `shared` 建议模型、`runtime` 编排、HTTP/REST 路由、MCP 工具与 CLI 命令；新增 API/工具/命令均为 additive；不改既有 9 平台工具、4 知识工具、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.1（`506d70c16099d089a81e1d168be7a5e1a0f706d7`，tag `v0.6.1` → `84d5339`）
- 证据：`.csiv/s25-check.txt`、`.csiv/s25-test-all.txt`、`.csiv/s25-coverage.txt`、`.csiv/s25-complexity.txt`、`.csiv/s25-diffcov-self.txt`、`.csiv/s25-diffcov.txt`、`.csiv/s25-diffcov-range.txt`、`.csiv/s25-e2e.txt`、`.csiv/s25-manual-mutation.txt`、`.csiv/s25-mut-*.txt`、`.csiv/s25-shared-post.txt`、`.csiv/s25-sync-out.txt`、`.csiv/s25-doctor-out.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.6.md` Sprint 25：在 S23/S24 的知识库、MCP 工具与 Resources/Prompts 之上，新增“目标 → 算子/组合挖掘/RAG 证据 → 流水线草案建议”工作流，并把知识库管理能力对齐到 HTTP REST 与 CLI；MCP 也新增 `suggest_pipeline`，与 HTTP 共用同一实现。

- `shared/workflow.mbt`（新增）：纯函数式建议器。`PipelineSuggestionRequest` / `PipelineSuggestion` / `OperatorEvidence` / `CompositionEvidence` 模型（Eq/Debug/ToJson/FromJson）；target 必填且 trim 后非空、≤500 字符；`max_operators` 1..4（默认 3）、`max_evidence` 1..20（默认 5）；`pipeline_id` 安全规则 `[A-Za-z0-9._-]`、1..128、不以 `.` 开头、不含 `..`、非保留名 `validate|plan|suggest`。
- 匹配与打分：仅 `OperatorStatus::Active`、按 id 去重并取输入首个版本；id/name/category/tags 命中 +2.0、description 命中 +1.0、目标子串命中 id/name 额外 +2.0；排序分数降序 → Builtin 优先于 Process → id 字典序。
- 参数合成与草案：String/Path 用 target，Bool=false，Enum 取第一项（空枚举不可用），Json=`{}`，Int/Float 取范围内合法值；不可合成则算子不参与；`max_operators>=2` 时复用 `CompositionQuery` + `mine_compositions` 挖掘有序组合（仅保留全部成员均在候选中的组合，组合分=成员分之和+support×0.25），无组合时回退到最高分单算子；每步声明 `step_N_output` 输出并复制合法参数；默认 id `suggested-pipeline`、默认名 `Suggested: <target 前 80 字符...>`；草案不自动保存。
- `runtime/workflow.mbt`（新增）：`suggest_pipeline_from_store(store, request)` 分页拉取全部 Active 算子（page_size=100）、读取已保存流水线、调用本地 RAG 搜索，再交给 shared 建议器；HTTP、MCP、CLI 共用。
- HTTP/REST：`POST /api/v1/pipelines/suggest`；`GET/POST /api/v1/knowledge`、`POST /api/v1/knowledge/search`、`GET /api/v1/knowledge/{id}`（`search` 保留不作为文档 id）；`backend/workflow_api.mbt`（新增）负责请求解码、响应序列化与统一错误语义。
- MCP：工具数 13 → 14，新增 `suggest_pipeline`（target 必填，pipeline_id/name/max_operators/max_evidence 可选）；知识四工具行为不变，与 REST 共用运行时实现。
- CLI：`pipeline suggest --target ... [--pipeline-id --name --max-operators --max-evidence]`；`knowledge ingest --file`、`knowledge search <query> [--limit]`、`knowledge list`、`knowledge get <id>`；支持 JSON 与人类可读输出。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/025/`、`sprints-0.6/sprint-0.6.2.md` 同步；版本升至 `0.6.2`。

**过程纠偏（4 项）**：

- 建议器草案步骤首轮未声明 `outputs`，e2e 运行 `run-suggest-e2e` 时触发运行时 `OUTPUT_EMPTY`；为每步补 `outputs: [DataRef::new("step_N_output")]` 后 e2e 贯通。
- 复杂度门禁首轮 5 个函数超过 max=15（最高 32）；将建议器/路由/CLI 格式化逻辑拆分为小函数后违规清零（最终 66 文件/966 函数，max=15，violations=0）。
- 定向变异首轮 2 个变异体因测试分支使用 `abort()` 导致测试进程 `0xc0000409`、无 `Total tests:` 行而记 INVALID；将预期失败分支改为 `assert_true(false)` 断言后重跑，6/6 KILLED。
- CSIV `sync_publish.py --mode auto` 返回 `same-version-different-content`（本地/远端同为已发布的 CSIV 版本；内容指纹与回执不一致，已知限制）；不重发同版本、不自动升版；`doctor.sh` DOCTOR PASS，沿用本地版本完成门禁。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.6.1） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **443/443**；wasm 162/162；wasm-gc 162/162；js 164/164（均 100%） | native 428；wasm/wasm-gc 155；js 157 | 100% | 达标（native +15；wasm/wasm-gc/js 各 +7） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 6934/7978 = **86.91%** | 6385/7353 = 86.84% | ≥86.84%（不降基线）且 ≥80% floor | 达标（**+0.07pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 7677/8724 | 7122/8090 | 参考 | 覆盖行 +555 | `moon coverage report -f summary` |
| 复杂度 | 66 文件/966 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 63/902，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **87.43%**（459/525；changed_files=10）PASS | 94.40%（118/125；4） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 新增建议器核心逻辑手工定向 **6/6 KILLED**，0 存活/0 invalid | 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（新增知识 REST/CLI、建议→校验→保存→运行、MCP `suggest_pipeline` 与 HTTP/MCP 一致性断言；`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约 5–8 分钟（共享机器负载波动）；e2e 约 1–2 分钟；shared 单包与定向变异单点秒级～十余秒 | 全量电池 ~5–8 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 3/4 ok、`backend/router.mbt` 38/40 ok、`backend/workflow_api.mbt` 58/64 ok、`cmd/main/cli.mbt` 96/105 ok、`mcp/protocol.mbt` 10/10 ok、`mcp/tools.mbt` 28/32 ok、`runtime/workflow.mbt` 23/27 ok、`shared/knowledge.mbt` ok、`shared/version.mbt` ok、`shared/workflow.mbt` 203/243 ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的建议器核心逻辑（`shared/workflow.mbt`）。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p shared` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s25-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s25-manual-mutation.txt` 与 `.csiv/s25-mut-*.txt`。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `workflow_min_int_ceiling` | `candidate = candidate + 1` → `candidate = candidate` | **KILLED** | `workflow suggestion synthesizes all parameter types` 失败（1.5 的下界整数无法合成为合法 Int，建议被拒；shared 100/101） |
| `workflow_min_operators_lower_bound` | `max_operators < 1` → `max_operators < 0` | **KILLED** | `workflow suggestion validates invalid ranges ids and truncates evidence` 失败（max_operators=0 未被拒；shared 100/101） |
| `workflow_reserved_pipeline_id` | 保留名判断去掉 `"validate"` | **KILLED** | 同一测试失败（pipeline_id=validate 未被拒；shared 100/101） |
| `workflow_required_params_skipped` | `if spec.required {` → `if false {` | **KILLED** | 4 个测试失败：草案参数缺失（`selects matching operator...`）、空枚举算子被误判可用（`rejects inactive and unmatched...`）、Int 参数未合成（`synthesizes all parameter types` 报 `None != Some(IntValue(2))`）、非法 int 范围算子未拒绝（`validates invalid ranges...`）；shared 97/101 |
| `workflow_default_name_prefix` | 默认名称前缀 `Suggested: ` → `Suggestion: ` | **KILLED** | 全参数合成与长标签分支两测试失败（`"Suggestion: alpha" != "Suggested: alpha"`；shared 99/101） |
| `workflow_step_outputs_omitted` | 草案步骤 `outputs: [DataRef::new(...)]` → `outputs: []` | **KILLED** | `workflow suggestion selects matching operator and drafts params` 失败（`0 != 1`；shared 100/101） |

- 首轮 2 个 INVALID 均因负向测试分支 `abort()` 导致进程 `0xc0000409`（无 `Total tests:`）；将“预期应被拒”分支改为 `assert_true(false)` 后复跑，**6/6 KILLED = 100%**。
- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target all` 全绿。
- 边界声明：本轮为针对新增建议器逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。分支约束另由 shared 7 个新测试、runtime/backend/MCP/CLI 测试、e2e 三阶段断言与 cΔ WORKTREE 87.43% 共同约束。

## 4. 变更清单

- `shared/workflow.mbt`（新增）：建议请求/结果/证据模型、请求校验、目标分词与停用词、活跃算子筛选与确定性打分、必填参数合成、组合挖掘与打分、草案流水线与步骤生成、证据截断、告警与结果序列化。
- `shared/knowledge.mbt`：新增 `KnowledgeSearchRequest { query, limit? }`。
- `runtime/workflow.mbt`（新增）：`suggest_pipeline_from_store` 统一编排（Active 算子分页聚合、流水线读取、RAG 搜索、shared 建议）。
- `backend/router.mbt`：新增 `SuggestPipeline`、`IngestKnowledge`、`ListKnowledge`、`SearchKnowledge`、`GetKnowledge(String)` 路由及方法/冲突处理（`search` 不作知识 id、`suggest` 不作流水线 id）。
- `backend/app.mbt`：流水线与知识路由分派接线。
- `backend/workflow_api.mbt`（新增）：建议与知识接口请求解码、handler、错误映射。
- `mcp/protocol.mbt`：工具定义与已知工具列表新增 `suggest_pipeline`。
- `mcp/tools.mbt`：新增 `tool_suggest_pipeline`（参数白名单、必填/可选解析、调用 runtime、统一错误）。
- `cmd/main/cli.mbt`：新增 `pipeline suggest` 与 `knowledge ingest|search|list|get` 解析、REST 请求与 JSON/人类格式化。
- 测试：`shared/workflow_test.mbt`（7 测试）、`runtime/workflow_wbtest.mbt`、`backend/router_wbtest.mbt`（新增路由测试）、`backend/workflow_api_wbtest.mbt`（新增 HTTP 集成测试）、`mcp/mcp_wbtest.mbt`（工具面/建议器）、`cmd/main/cli_wbtest.mbt`（新命令解析/格式/容错）。
- `scripts/e2e.sh`：新增知识 REST/CLI、建议→校验→保存→运行、MCP `suggest_pipeline` 与 HTTP/MCP 深度一致性校验。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/025/`、`docs/quality/sprint-0.6.2.md`、`sprints-0.6/sprint-0.6.2.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.6.2`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| 建议器草案步骤缺 `outputs` 导致 e2e `OUTPUT_EMPTY` | 每步声明 `step_N_output` 输出；e2e 复跑通过 | closed（resolved） |
| 复杂度门禁首轮 5 个函数超 15 | 拆分为小函数；最终 66 文件/966 函数 max=15 violations=0 | closed（resolved） |
| 定向变异首轮 2 个 INVALID（`abort()` 致进程崩溃） | 负向分支改 `assert_true(false)`；复跑 6/6 KILLED | closed（resolved） |
| CSIV `sync_publish` `same-version-different-content`（已知限制） | 不重发同版本/不自动升版；`doctor.sh` DOCTOR PASS，沿用本地版本 | closed（已知限制） |