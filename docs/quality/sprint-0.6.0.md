# Sprint 23（v0.6.0）质量报告：Agent 知识库与 RAG 检索底座

- 日期：2026-12-27
- 档位：M（跨 shared/runtime/mcp 扩展知识模型、持久化与 4 个 MCP 工具；仅 additive 公开接口；可回滚；不改既有算子/流水线/运行语义与 `SCHEMA_VERSION`）
- 基线：v0.5.0（`6cd0b2e7fb52ada3a3686ca8c57599a42b9203b5`，tag `v0.5.0` 指向 `fe4f2e5c`）
- 证据：`.csiv/s23-final.sh`、`.csiv/s23-final-out.txt`、`.csiv/s23-f-info.txt`、`.csiv/s23-f-fmt.txt`、`.csiv/s23-f-check.txt`、`.csiv/s23-f-native.txt`、`.csiv/s23-f-wasm.txt`、`.csiv/s23-f-wasmgc.txt`、`.csiv/s23-f-js.txt`、`.csiv/s23-f-coverage.txt`、`.csiv/s23-f-cov-summary.txt`、`.csiv/s23-f-complexity.txt`、`.csiv/s23-f-diffcov*.txt`、`.csiv/s23-mbti-diff.txt`、`.csiv/s23-e2e-final.txt`、`.csiv/s23-manual-mutation.txt`、`.csiv/s23-mut-*.txt`、`.csiv/s23-doctor-out.txt`、`.csiv/s23-sync-out.txt`、`.csiv/s23-maturity-out.txt`、`.csiv/s23-ledger-out.txt`、`.csiv/s23-retro-out.txt`、`.csiv/s23-metrics-out.txt`、`.csiv/s23-selfiter-out.txt`、`.csiv/s23-issues-out.txt`、`.csiv/s23-close-out.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.6.md` Sprint 23：为 OpForge 交付 Agent 可直接消费的 **MCP + Skill + Rules + 知识库 + RAG** 底座。新增 `shared/knowledge.mbt` 的文档/分块/分词/加权排序/snippet 纯函数与校验；新增 `runtime/knowledge_store.mbt` 的 `knowledge/<id>.json` 持久化（数据目录锁、临时文件原子替换、自动 ID 与碰撞处理、同 ID 更新保留 `created_at_ms`、损坏显式报错）；MCP 新增 `knowledge_ingest`、`knowledge_search`、`knowledge_list`、`knowledge_get` 四个工具（工具总数 9→13）；新增 `skills/opforge/{SKILL.md,rules.md,mcp.json}`、`knowledge/*.md` 语料与 `docs/agent.md`。版本升至 `0.6.0`，既有 9 个 MCP 工具、算子/流水线/运行行为与 `SCHEMA_VERSION="1.0"` 保持兼容。

**过程纠偏（5 项，均已登记 `.csiv/issues.jsonl` 并关闭）**：
- 首次 e2e 在 `==> MCP stdio handshake and tool flow` 失败：MCP 工具结果文本是嵌套 JSON，`mcp.out` 引号被转义，`grep -Fq '"chunk_count":2'` 无法匹配；改为按响应 `id` 行匹配未转义字段名后 e2e exit 0（`.csiv/s23-e2e-final.txt`）。
- 首轮业务覆盖 `6146/7161 = 85.83%` 低于 AC7 要求的 v0.5.0 基线 86.20%；未改 AC/阈值，补齐 shared 边界与并列排序、runtime schema/IO/校验失败、MCP 参数矩阵与默认 limit 用例后达到 `6202/7161 = 86.61%`（`.csiv/s23-f-coverage.txt`）。
- MCP 定向变异首版 `id: None` 因未使用变量在 `--deny-warn` 下编译失败（INVALID）；改用可编译的行为变异 `mcp_search_default_limit_zero` 后 4/4 KILLED（`.csiv/s23-manual-mutation.txt`）。
- 新测试首轮触发 deprecated 告警（`ends_with` / `StringBuilder::new()`）导致 `moon test --deny-warn` 失败；改为 `has_suffix` / `StringBuilder()` 后全绿。
- CSIV `sync_publish.py --mode auto` 返回 `status=same-version-different-content`（本地/远端均 1.50.1，`content_matches_receipt=false`）；按规则不重发同版本、不为项目自动升版；`doctor.sh` DOCTOR PASS，沿用本地 1.50.1 完成门禁并登记为已知限制。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.5.0） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **426/426**；wasm 155/155；wasm-gc 155/155；js 157/157（均 100%） | native 414；wasm 147；wasm-gc 147；js 149 | 100% | 达标（native +12：shared +8、runtime +3、mcp +1；其余目标 +8） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 6202/7161 = **86.61%** | 5803/6732 = 86.20% | ≥86.20%（AC7）且 ≥80% floor | 达标（**+0.41pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 6939/7898 | 6519/7448 | 参考 | 覆盖行 +420 | `moon coverage report -f summary` |
| 复杂度 | 62 文件/878 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 60/841，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **94.88%**（315/332；changed_files=5）PASS | 100.00%（22/22；2） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 新增知识/RAG 逻辑手工定向 **4/4 KILLED**，0 存活/0 invalid | 抽样 4/4 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（MCP 知识工具闭环断言通过；`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池 ~3–5 分钟（共享机器负载波动）；e2e ~1 分钟；shared/runtime/mcp 单包测试秒级；定向变异约 1 分钟 | 同量级 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；信号量受共享机器负载影响） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`mcp/protocol.mbt` 22/22、`mcp/tools.mbt` 57/61、`runtime/knowledge_store.mbt` 95/107、`shared/knowledge.mbt` 141/142、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的知识/RAG 逻辑（`shared/knowledge.mbt`、`runtime/knowledge_store.mbt`、`mcp/tools.mbt`）。整仓工具变异对单变异体需重跑大量测试、共享机器成本高且 first-N 可能落在旧代码，故采用**手工定向变异**：单点替换→按包运行 `moon test --deny-warn --target native -p <pkg>`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败记 INVALID（不混入分母）。脚本 `.csiv/s23-manual-mutation.py`，证据 `.csiv/s23-manual-mutation.txt` 与 `.csiv/s23-mut-*.txt`。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `shared_dotdot_guard` | `value.contains("..")` → `false` | **KILLED** | `knowledge document validation and chunk count`：`false` is not true（shared 94 tests, 1 failed） |
| `shared_rank_score_order` | 反转分数比较方向 | **KILLED** | `knowledge search ranks title boost and returns citation snippets`：`"doc-tag" != "doc-title"` |
| `runtime_preserve_created_at` | 更新时用 `now_ms` 替代保留的 `created_at_ms` | **KILLED** | `knowledge ingest load update list and search roundtrip`：`200 != 100`（runtime 139 tests, 1 failed） |
| `mcp_search_default_limit_zero` | `Ok(None) => DEFAULT_KNOWLEDGE_SEARCH_LIMIT` → `Ok(None) => 0` | **KILLED** | `mcp knowledge ingest search list and get roundtrip`：default search 断言 `false` is not true（mcp 20 tests, 1 failed） |

- 首版 MCP 变异 `id: None` 因未使用变量在 deny-warn 下编译失败，被判 INVALID 后弃用，改用上表行为变异；最终得分 **4/4 = 100%**。
- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target all` 全绿。
- 边界声明：本轮为针对新增逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异（工具 first-N 与单变异重跑全量 native 的成本边界沿用历史台账，未新增阻断项）。分支约束另由 shared 8 个知识用例、runtime 3 个用例、MCP 往返/参数矩阵、e2e MCP 知识与 cΔ WORKTREE 94.88% 共同约束。

## 4. 变更清单

- `shared/knowledge.mbt`：`KnowledgeDocument` / `KnowledgeIngestRequest` / `KnowledgeSearchHit` / `KnowledgeSearchResult`、知识常量、`is_valid_knowledge_id`、`build_knowledge_document`、`split_knowledge_chunks`、`tokenize_knowledge_text`、`search_knowledge_documents`
- `shared/knowledge_test.mbt`：8 个知识用例（分块/分词/校验/排序/中文/边界/并列决胜/JSON 解码往返）
- `runtime/knowledge_store.mbt`：`knowledge_dir_path`、`knowledge_file_path`、`load/list/save/ingest/search_knowledge`；`runtime/knowledge_store_wbtest.mbt`：3 个用例
- `mcp/protocol.mbt`：4 个知识工具定义与 JSON Schema、`is_known_tool`、initialize instructions；`mcp/tools.mbt`：`opt_string_array_field` 与 4 个 handler、`call_tool` 分支；`mcp/mcp_wbtest.mbt`：工具数量断言 13、知识往返与参数矩阵
- `scripts/e2e.sh`：MCP stdio 场景新增知识 `ingest → search → list → get + 空白 query VALIDATION_ERROR`
- 交付包：`skills/opforge/SKILL.md`、`rules.md`、`mcp.json`；`knowledge/opforge-overview.md`、`mcp-tools.md`、`operators-pipelines.md`、`agent-rules.md`；`docs/agent.md`
- 文档：`docs/mcp.md`（13 工具、§4.10–4.13、示例与限制）、`docs/known-issues.md`、`docs/design-process-overview.md`（0.1.0–0.6.0 共 25 条、0.6.x 主线、§7、§8 受控修订）、`docs/architecture.md`、`docs/sdd.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`sprints-0.6/sprint-0.6.0.md`、`specs/023/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.6.0`；`cmd/main/main_wbtest.mbt` 前缀断言 → `opforge 0.6.`；`.mbti` 仅 additive（见 verification.md）

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| e2e MCP 知识断言因嵌套 JSON 转义首次失败（`ISS-issuesjsonl-aa795c87`） | e2e 改为按响应 id 行匹配未转义字段名；`.csiv/s23-e2e-final.txt` exit 0 钉住 | closed（resolved） |
| 首轮业务覆盖率 85.83% 低于 AC7 基线 86.20%（`ISS-issuesjsonl-cf83e95e`） | 补 shared/runtime/mcp 边界与错误分支用例；最终 86.61%，diffcov WORKTREE 94.88% 钉住 | closed（resolved） |
| 首轮 MCP 定向变异 INVALID（`ISS-issuesjsonl-be774186`） | 改用可编译 `mcp_search_default_limit_zero`；最终 4/4 KILLED | closed（resolved） |
| 新测试使用 deprecated API（`ISS-issuesjsonl-d04c5d21`） | 改用 `has_suffix` / `StringBuilder()`；全 target 测试全绿 | closed（resolved） |
| CSIV sync `same-version-different-content`（`ISS-issuesjsonl-927111ef`） | 不重发同版本/不自动升版；doctor PASS，沿用本地 1.50.1，登记为已知限制 | closed（已知限制） |

## 6. CSIV 硬门与复盘

- `sync_publish.py --mode auto`：本地 1.50.1、远端 1.50.1，`status=same-version-different-content`（receipt 指纹来自 `D:\forDoubao\csiv-publish\...`，`content_matches_receipt=false`）；按规则不重发、不自动升版；已记台账并作为已知限制，未宣称升级/上线。
- `doctor.sh`：`DOCTOR PASS`（exit 0）。
- `成熟度.py`：M1（随机型）、门禁强度低（无门禁）、`gate_fit=有效`；L1/L2/L3 缺、L4 有；`upgradeBlocked=false`，沿用既有口径未跨级阻断。
- 设计过程台账：`设计过程.py --add` 追加 S23 5 条（SPECIFY/PLAN/GREEN/VERIFY/RELEASE），累计 15 条；`--check` 返回 `status=ok records=15 violations=[]`；渲染 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s23-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`status=insufficient-data`（exit 3，不伪造、不写有效 `metrics.json`）；`p=1.0`、`c=0.9488`、`d=3.03`（窗口跨度 0.4 天，非可比仅趋势），`e/tau/tfb/f=null`；`loopValue.rate=0.6863`（closed=51, asseted=35）；`escapeDerivation` 报 70 条 `noPhase`（历史/工具字段口径，不拿 `stage` 顶替，`e=null`）。
- `事后复盘.py --task-id S23-0.6.0-agent-knowledge-2026-12-27 --level M`：exit 0，`blocking=false`；全台账 70 条，未关 19（minor 14、nit 5、blocker/major 0），已关闭 51（major 5、minor 38、nit 8）；本轮 5 条问题全部通过 `关闭问题.py --resolution` 关闭并同步 `issues.json`；复盘报告 `.csiv/复盘报告.md` 与指纹存档 `.csiv/复盘报告-S23-0_6_0-agent-knowledge-2026-12-27-273fe2f9.md`。
- `自我迭代.py`：生成提案（未 `--apply`），留待用户决定是否统一落地；未修改 CSIV Skill。
- RELEASE：主提交 `4f39e168696eb8ea43967a968dd62b91458ea131`、tag `v0.6.0`（`f9ddd11008be18d1a5267f05a8cfaf885767a236` → `4f39e16`）；GitHub Git Data API 外发（36 blobs，tree `5156f61a27bb2b90f448285d2778877624594235`）与 `origin/main` 同步完成；`moon publish` exit 0、`Server status: 200 OK`；发布后回写提交见 `git log`（详见 `specs/023/verification.md`）。

## 7. 结论

AC1–AC7 全部通过：知识模型/分块/分词/加权排序/snippet、输入校验、原子持久化与同 ID 更新保留时间、MCP 13 工具与知识闭环、Skill/Rules/知识库交付、兼容与版本 0.6.0、质量门禁均落地；全门禁绿且相对 0.5.0 基线不降（native +12、wasm/wasm-gc/js 各 +8、业务覆盖 +0.41pp 至 86.61%、复杂度违规 0、cΔ WORKTREE 94.88%、真实区间无漂移、e2e exit 0、新增逻辑定向变异 4/4 KILLED）。本地词法 RAG 的语义召回限制、无知识删除/分页/REST/CLI 管理入口、MCP 仍仅 stdio 且无 Resources/Prompts/Sampling、无外部 Embedding/LLM 适配，以及 CSIV SkillHub 1.50.1 内容指纹冲突，均明确不在范围或登记为已知限制。RELEASE 结果见 `specs/023/verification.md`。