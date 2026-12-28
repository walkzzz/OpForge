# Sprint 24（v0.6.1）质量报告：MCP Resources & Prompts

- 日期：2026-12-28
- 档位：M（扩展 `mcp` 协议/服务、交付配置与文档；新增 MCP 方法为 additive；不改既有 13 工具、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.0（`e0e1205fa2f8d11e1699b277440d4ca0aa1e13dd`，tag `v0.6.0` → `4f39e16`）
- 证据：`.csiv/s24-final.sh`、`.csiv/s24-final-out.txt`、`.csiv/s24-f-info.txt`、`.csiv/s24-f-fmt.txt`、`.csiv/s24-f-check.txt`、`.csiv/s24-f-native.txt`、`.csiv/s24-f-wasm.txt`、`.csiv/s24-f-wasmgc.txt`、`.csiv/s24-f-js.txt`、`.csiv/s24-f-coverage.txt`、`.csiv/s24-f-cov-summary.txt`、`.csiv/s24-f-complexity.txt`、`.csiv/s24-f-diffcov-self.txt`、`.csiv/s24-f-diffcov.txt`、`.csiv/s24-f-diffcov-range.txt`、`.csiv/s24-mbti-diff.txt`、`.csiv/s24-e2e-final.txt`、`.csiv/s24-manual-mutation.txt`、`.csiv/s24-mut-*.txt`、`.csiv/s24-doctor-out.txt`、`.csiv/s24-sync-out.txt`、`.csiv/s24-maturity-out.txt`、`.csiv/s24-ledger-*.txt`、`.csiv/s24-retro-out.txt`、`.csiv/s24-metrics-out.txt`、`.csiv/s24-selfiter-out.txt`、`.csiv/s24-close-out.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.6.md` Sprint 24：在 S23 的 13 个 MCP 工具、Skill/Rules 与本地知识库之上，让标准 MCP 客户端通过 **Resources** 发现并读取知识资源，通过 **Prompts** 读取 `opforge-skill` / `opforge-rules` 原文。

- `mcp/protocol.mbt`：新增 `RPC_RESOURCE_NOT_FOUND : Int32 = -32002`；`initialize.capabilities` 增加 `resources {subscribe:false, listChanged:false}` 与 `prompts {listChanged:false}`，保留 `tools`；instructions 补充 resources/prompts。
- `mcp/resources.mbt`（新增）：`resolve_agent_root`（`OPFORGE_AGENT_ROOT` trim 后非空优先，否则 cwd）、两类白名单资源 URI（`opforge://knowledge/<id>` 持久化 `text/plain`、`opforge://knowledge/file/<filename>` 随包 `text/markdown`）、安全文件名（`.md`、非 `.` 开头、不含 `..`、`is_safe_component`）、Markdown 标题提取、资源列表/读取、提示词定义与读取、参数与错误码处理。
- `mcp/server.mbt`：`dispatch_method` 新增 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`。
- `mcp/moon.pkg`：主程序 imports 增加 `moonbitlang/core/async/fs`，支持运行时读盘。
- 交付包与文档：`skills/opforge/{mcp.json,SKILL.md,rules.md}`、`knowledge/{mcp-tools,opforge-overview,agent-rules}.md`、`docs/{agent,mcp,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`specs/024/`、`sprints-0.6/sprint-0.6.1.md` 同步；版本升至 `0.6.1`。

**过程纠偏（6 项，均已登记 `.csiv/issues.jsonl` 并关闭）**：

- Git Bash 门禁脚本 PATH 缺 `.moon/bin`（全 moon exit 127）且版本 bump 写入 UTF-8 BOM 导致 `moon.mod lexing error`；加 PATH、Python 去 BOM 后恢复（ISS `1412f140`）。
- 全量 native 首轮两个既有测试在高负载下失败：backend Worker 60000ms 租约中途过期；MCP cancel 等待 Running 轮询上限 400×5ms=2s；单跑通过，仅提升测试时序容忍度（backend 租约 300000ms、MCP 4000×5ms=20s），不改生产逻辑与验收阈值（ISS `f365d847`）。
- 全量 native 第二轮另一同类用例（backend lease renewal reclaim and cancel line 484 返回 409）因 60s 租约过期；该文件非过期语义测试统一 300000ms（保留 `w-short` 1ms 与 expiring 30ms 过期语义测试）（ISS `5ae1f818`）。
- MCP 并发白盒测试共享进程级 `OPFORGE_AGENT_ROOT` 导致 `resources/list` 期望 3 实际 5；将 5 个场景改为 async fn 由单个 async test 顺序执行，断言全保留（ISS `57f54cae`）。
- 定向变异首轮 1 SURVIVED（错误码测试只断言符号常量）+ 3 INVALID（两变异不可编译；一测试用 `abort` 导致进程 `0xc0000409` 无测试统计）；改为断言线协议字面量 `-32002`、mimeType 用 `assert_eq`、prompts 成功匹配加 `assert_true` 守卫，变异体改为可编译行为变异后 6/6 KILLED（ISS `6209dc67`）。
- CSIV `sync_publish.py --mode auto` 返回 `status=same-version-different-content`（本地/远端 1.50.1，内容指纹与回执不一致）；按规则不重发同版本、不自动升版；`doctor.sh` DOCTOR PASS，沿用本地 1.50.1 完成门禁并登记为已知限制（ISS `7bfbda05`）。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.6.0） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **428/428**；wasm 155/155；wasm-gc 155/155；js 157/157（均 100%） | native 426；wasm/wasm-gc 155；js 157 | 100% | 达标（native +2：MCP capabilities + Agent 根资源/提示词场景组；其余目标不变） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 6385/7353 = **86.84%** | 6202/7161 = 86.61% | ≥86.61%（不降基线）且 ≥80% floor | 达标（**+0.23pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 7122/8090 | 6939/7898 | 参考 | 覆盖行 +183 | `moon coverage report -f summary` |
| 复杂度 | 63 文件/902 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 62/878，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **94.40%**（118/125；changed_files=4）PASS | 94.88%（315/332；5） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 新增 Resources/Prompts 逻辑手工定向 **6/6 KILLED**，0 存活/0 invalid | 4/4 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（MCP stdio 段新增 id18–25 Resources/Prompts 正负向；`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约 5–8 分钟（共享机器负载波动）；e2e ~1 分钟；mcp 单包秒级～十余秒；定向变异 6 变异约 4–5 分钟 | 全量电池 ~3–5 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`mcp/protocol.mbt` ok、`mcp/resources.mbt` executable=121 covered=114 ok、`mcp/server.mbt` 4/4 ok、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的 MCP Resources/Prompts 逻辑与协议错误码（`mcp/resources.mbt`、`mcp/protocol.mbt`）。采用**手工定向变异**：单点替换→按包运行 `moon test --deny-warn --target native -p mcp`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s24-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s24-manual-mutation.txt` 与 `.csiv/s24-mut-*.txt`。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `mcp_resource_not_found_code` | `RPC_RESOURCE_NOT_FOUND` -32002→-32602 | **KILLED** | `-32602 != -32002`（`mcp/mcp_wbtest.mbt:1803`；mcp 22 tests, 1 failed） |
| `mcp_list_ignores_shipped` | `@fs.readdir(dir, sort=true)` → `[]` | **KILLED** | 资源清单数量 `1 != 3` |
| `mcp_unsafe_markdown_name` | 去掉 `!name.contains("..")` | **KILLED** | 资源清单数量 `4 != 3`（`bad..md` 被列出） |
| `mcp_prompts_accept_arguments` | `if map.is_empty()`→`if !map.is_empty()` | **KILLED** | `assert_true` 失败（`arguments:{}` 被拒、无 result） |
| `mcp_resource_root_trim` | `value.trim()`→`value.trim_start()` | **KILLED** | `"/tmp/custom-agent-root  " != "/tmp/custom-agent-root"` |
| `mcp_shipped_read_mime` | 随包读取 `text/markdown`→`text/plain` | **KILLED** | `"text/plain" != "text/markdown"` |

- 首轮暴露 1 存活 + 3 INVALID（断言未钉死线协议码、变异不可编译、`abort()` 导致进程崩溃）；按 §1 纠偏后最终 **6/6 KILLED = 100%**。
- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target all` 全绿。
- 边界声明：本轮为针对新增逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异（工具 first-N 与单变异重跑全量 native 的成本边界沿用历史台账，未新增阻断项）。分支约束另由 mcp 22 个测试（含 6 组场景）、e2e id18–25 与 cΔ WORKTREE 94.40% 共同约束。

## 4. 变更清单

- `mcp/resources.mbt`（新增）：agent root 解析/拼接/读盘、资源安全文件名与标题提取、持久化/随包资源列表与读取、提示词定义/参数校验/读取、`resources/list|read` 与 `prompts/list|get` handler。
- `mcp/protocol.mbt`：`RPC_RESOURCE_NOT_FOUND=-32002`、capabilities 增 resources/prompts、instructions 更新。
- `mcp/server.mbt`：dispatch 四个新方法。
- `mcp/moon.pkg`：主程序引入 `moonbitlang/core/async/fs`。
- `mcp/mcp_wbtest.mbt`：新增 capabilities 测试与顺序执行的 Agent 根资源/提示词场景组（6 组场景：list/read/prompts/empty root/resolve root/capabilities），22/22 passed；既有 20 个测试全部保留。
- `backend/remote_task_api_wbtest.mbt`：非过期语义时序测试租约 60000→300000ms，保留短租约过期语义用例。
- `scripts/e2e.sh`：MCP stdio 段初始化检查 resources/prompts，新增 id18–25（resources/list、read 两类、prompts/list、prompts/get rules、缺失资源 -32002、未知 prompt -32602、路径穿越 -32002）。
- 交付包：`skills/opforge/{mcp.json,SKILL.md,rules.md}`；`knowledge/{mcp-tools,opforge-overview,agent-rules}.md`。
- 文档：`docs/{agent,mcp,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`docs/quality/sprint-0.6.1.md`、`sprints-0.6/sprint-0.6.1.md`、`specs/024/`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.6.1`；`cmd/main/main_wbtest.mbt` 前缀断言 `opforge 0.6.`；`.mbti` 仅新增 `RPC_RESOURCE_NOT_FOUND` 与版本常量字符串变更。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| Git Bash PATH 缺 moon 与版本文件 BOM（`ISS-issuesjsonl-1412f140`） | 脚本 export PATH；Python 去 BOM；最终门禁 FINAL_RC=0 | closed（resolved） |
| CSIV sync `same-version-different-content`（`ISS-issuesjsonl-7bfbda05`） | 不重发同版本/不自动升版；doctor PASS，沿用本地 1.50.1，登记已知限制 | closed（已知限制） |
| 全量 native 首轮两个时序敏感用例（`ISS-issuesjsonl-f365d847`） | 仅测试租约/轮询容忍度提高；最终 native 428/428 | closed（resolved） |
| 全量 native 第二轮 lease renewal cancel 用例 409（`ISS-issuesjsonl-5ae1f818`） | 非过期语义测试租约统一 300000ms；backend 67/67、native 428/428 | closed（resolved） |
| MCP 并发测试共享 `OPFORGE_AGENT_ROOT`（`ISS-issuesjsonl-57f54cae`） | 5 场景由单个 async test 顺序执行，断言保留；mcp 22/22 | closed（resolved） |
| 定向变异首轮 1 存活 3 INVALID（`ISS-issuesjsonl-6209dc67`） | 测试钉死 -32002 字面量与 mimeType、加 assert_true 守卫；变异改可编译行为；6/6 KILLED | closed（resolved） |

## 6. CSIV 硬门与复盘

- `sync_publish.py --mode auto`：本地 1.50.1、远端 1.50.1，`status=same-version-different-content`（内容指纹与回执不一致）；按规则不重发、不自动升版；已记台账并作为已知限制，未宣称升级/上线。
- `doctor.sh`：`DOCTOR PASS`（exit 0）。
- `成熟度.py`：M1（随机型）、门禁强度低（无门禁）、`gate_fit=有效`；L1/L2/L3 缺、L4 有；`upgradeBlocked=false`，沿用既有口径未跨级阻断。
- 设计过程台账：S24 追加 SPECIFY/PLAN/GREEN/VERIFY/RELEASE 共 5 条，累计 20 条；`--check` 返回 `status=ok records=20 violations=[]`；渲染 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s24-obs.json --write --week 2026-W53 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`status=insufficient-data`（exit 3，不伪造、不写有效 `metrics.json`）；`p=1.0`、`c=0.9440`、`d=3.17`（窗口 1.0 天，非可比仅趋势），`e/tau/tfb/f=null`；`loopValue.rate=0.6842`（closed=57, asseted=39）；`escapeDerivation` 报 76 条 `noPhase`（历史/工具字段口径，不拿 `stage` 顶替，`e=null`）。
- `事后复盘.py --task-id S24-0.6.1-mcp-resources-prompts-2026-12-28 --level M`：exit 0，`blocking=false`；全台账 76 条，未关 19（minor 14、nit 5，blocker/major 0），已关闭 57（major 5、minor 44、nit 8）；本轮 6 条问题全部关闭并同步 `issues.json`；报告 `.csiv/复盘报告.md` 与指纹存档。
- `自我迭代.py`：生成 10 条提案（未 `--apply`），留待用户决定；未修改 CSIV Skill。
- RELEASE：主提交 `84d5339fb2379ffb588d6199e7e42dea799ca585`、本地 annotated tag `v0.6.1`（`4e485a38971e16bf30ac285d7bcc2c8a61e19cab` → `84d5339`）；GitHub Git Data API 外发（33 blobs，tree `8e040bde25a074294b77286663f8fd28d270d9e2` 与本地一致，commit 逐字节一致；`main` → `84d5339`，tag `v0.6.1` 创建指向 `84d5339`）与 `origin/main` 同步完成；`moon publish` exit 0、`Server status: 200 OK`；发布后回写提交见 `git log`（详见 `specs/024/verification.md`）。

## 7. 结论

AC1–AC7 全部通过：MCP capabilities 声明 tools/resources/prompts；`resources/list|read` 覆盖持久化与随包知识、排序/字段/MIME/路径安全；`prompts/list|get` 返回 Skill/Rules 原文并拒绝非空参数与未知提示词；agent root 覆盖与回退生效；交付包/文档同步且版本 0.6.1 一致；既有 13 工具/知识 schema 零回归；全门禁绿且相对 0.6.0 基线不降（native +2、业务覆盖 +0.23pp 至 86.84%、复杂度违规 0、cΔ WORKTREE 94.40%、真实区间无漂移、e2e exit 0、定向变异 6/6 KILLED）。Resources 不支持订阅/变更通知/分页/模板/二进制，Prompts 固定两项无参数模板，MCP 仍仅 stdio，Agent 根目录依赖 `OPFORGE_AGENT_ROOT`/cwd，以及 CSIV SkillHub 1.50.1 内容指纹冲突，均明确不在范围或登记为已知限制。