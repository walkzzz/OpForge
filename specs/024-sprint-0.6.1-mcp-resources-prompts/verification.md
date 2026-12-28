# Sprint 24 (v0.6.1) 独立验证记录

- 日期：2026-12-28
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`e0e1205fa2f8d11e1699b277440d4ca0aa1e13dd`（v0.6.0 发布后回写提交；tag `v0.6.0` → `4f39e16`）
- 最终门禁电池：`.csiv/s24-final.sh` / `.csiv/s24-final-out.txt`；分项 `.csiv/s24-f-*.txt`；`.mbti` diff `.csiv/s24-mbti-diff.txt`；e2e `.csiv/s24-e2e-final.txt`；定向变异 `.csiv/s24-manual-mutation.txt` / `.csiv/s24-mut-*.txt`；问题台账 `.csiv/s24-close-out.txt`；设计过程台账 `.csiv/设计过程.md`；复盘/度量/成熟度 `.csiv/s24-retro-out.txt` / `.csiv/s24-metrics-out.txt` / `.csiv/s24-maturity-out.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 能力与 dispatch | ✅ | `mcp initialize advertises resources and prompts capabilities` 验证 `capabilities` 同时含 `tools`、`resources {subscribe:false, listChanged:false}`、`prompts {listChanged:false}`；`dispatch_method` 新增 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`；`RPC_RESOURCE_NOT_FOUND = -32002` 为 additive 常量；错误码路径由 `mcp agent root resources and prompts run serially` 与 e2e id23–25 覆盖 |
| AC2 resources/list | ✅ | 白盒场景 `mcp_case_resources_list` 验证持久化 2 条 + 随包 2 条共 4 项、id/文件名升序、URI/name/title/description/mimeType、缺失 `knowledge/` 返回空随包部分；`mcp_case_empty_agent_root` 验证空根返回 0 项且不报错；非对象参数返回 -32602 |
| AC3 resources/read | ✅ | `mcp_case_resources_read` 验证持久化 `opforge://knowledge/kb-read` 返回 `text/plain` 正文、随包 `opforge://knowledge/file/a.md` 返回 `text/markdown` 原文；缺参/空/空白/非对象 uri 返回 -32602；未知 URI、`..` 穿越、`bad..md`、子目录、编码穿越、非法 id、缺失文档/文件返回 -32002（同时断言线协议字面量与符号常量）；e2e id19–20、id23、id25 复核 |
| AC4 prompts | ✅ | `mcp_case_prompts` 验证 `prompts/list` 固定顺序 `opforge-skill`、`opforge-rules` 与 title/description；`prompts/get` 返回 Skill/Rules 原文消息（`role:"user"`, `type:"text"`）；`arguments` 省略/null/`{}` 可接受；未知 prompt、空 name、非对象、数组或非空 arguments 返回 -32602 且不读文件；`mcp_case_empty_agent_root` 验证缺文件返回 -32603；e2e id21–22、id24 复核 |
| AC5 agent root 与交付一致 | ✅ | `mcp_case_resolve_agent_root` 验证 `OPFORGE_AGENT_ROOT="  /tmp/custom-agent-root  "` trim 后生效、空白值回退 cwd、未设置回退 cwd；`skills/opforge/mcp.json` 含 `cwd` 与 `env.OPFORGE_AGENT_ROOT` 占位示例并通过 JSON 校验；`skills/opforge/{SKILL.md,rules.md}`、`knowledge/{mcp-tools,opforge-overview,agent-rules}.md`、`docs/{agent,mcp,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md` 已同步，无当前态“不支持 Resources/Prompts”残留（仅历史 CHANGELOG 0.6.0 段与设计过程 0.6.0 段保留历史事实） |
| AC6 兼容与 e2e | ✅ | 既有 13 个 MCP 工具与 schema、知识往返与参数矩阵测试保持通过；mcp 包 22/22；`scripts/e2e.sh` exit 0（`e2e completed successfully`），MCP stdio 段新增 id18–25（resources/list、读持久化、读随包、prompts/list、prompts/get rules、缺失资源 -32002、未知 prompt -32602、路径穿越 -32002）并保留全部既有工具/知识断言；`.mbti` 仅新增 `RPC_RESOURCE_NOT_FOUND`、版本常量字符串变更（见下） |
| AC7 质量与发布 | ✅ | 见下方 AC7 门禁明细与“定向变异”“RELEASE”；版本 0.6.1 四处一致、`cmd` 前缀 `opforge 0.6.`；全门禁绿、cΔ WORKTREE 94.40%、定向变异 6/6 KILLED |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | initialize capabilities 与协议协商 | mcp | `mcp initialize advertises resources and prompts capabilities`；既有协议协商测试保持通过 |
| T-02 | resources/list 两类资源/排序/字段/MIME/空目录/负向 | mcp | `mcp_case_resources_list`、`mcp_case_empty_agent_root`（由 `mcp agent root resources and prompts run serially` 顺序执行） |
| T-03 | resources/read 两类 URI/内容/缺参/穿越/缺失 | mcp | `mcp_case_resources_read` |
| T-04 | prompts/list 固定顺序/非法参数 | mcp | `mcp_case_prompts` |
| T-05 | prompts/get 原文消息/空参数/未知/非对象/缺文件 | mcp | `mcp_case_prompts`、`mcp_case_empty_agent_root` |
| T-06 | agent root trim/空白回退/cwd 回退 | mcp | `mcp_case_resolve_agent_root` |
| T-07 | 交付包/文档一致性 | docs | `skills/opforge/{SKILL.md,rules.md,mcp.json}`、`knowledge/*.md`、`docs/*`、`README/CHANGELOG/roadmap` 人工核对；`mcp.json` JSON 解析通过 |
| T-08 | 版本 0.6.1 与回归 | build/docs | `shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`、`moon.mod`、`shared/version.mbt`、`shared/pkg.generated.mbti`；全 target 测试与 e2e |
| T-09 | 门禁/变异/CSIV/发布 | qsys | 见下 AC7 明细、质量报告与 RELEASE |

任务清单 `tasks.md` T01–T09 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **Git Bash PATH 与版本文件 UTF-8 BOM**：首轮 `s24-final.sh` 所有 moon 命令 exit 127（PATH 缺 `.moon/bin`）；补 `export PATH` 后 `moon.mod` 报 `lexing error at 0..3`，因 PowerShell `Set-Content -Encoding UTF8` 给 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` 写入 BOM。用 Python 去 BOM（三文件无 BOM、LF）后 info/fmt/check 恢复；`.csiv/s24-issue-env.txt`、ISS `1412f140`。
2. **MCP 并发测试共享 `OPFORGE_AGENT_ROOT`**：全量 native 出现过 `resources/list` 期望 3 实际 5。将 5 个操作进程级环境变量的场景改为 `async fn` 辅助函数，由单个 `async test` 顺序执行，capabilities 用例独立，全部断言保留；mcp 22/22；`.csiv/s24-issue-envrace.txt`、ISS `57f54cae`。
3. **高负载下时序敏感既有测试**：全量 native 首轮 432 中 2 个失败（backend worker 60s 租约中途过期；mcp cancel 等待 Running 轮询上限 2s），第二轮又 1 个同类（backend lease renewal cancel 409）。单跑均通过；仅提升测试时序容忍度：backend 非过期语义用例 Worker/任务租约 60000→300000ms（保留 `w-short` 1ms 与 expiring 30ms 过期用例不变），MCP cancel 轮询上限 400→4000（5ms 间隔，20s）；不改生产逻辑与验收阈值；`.csiv/s24-issue-flake.txt`、`s24-issue-flake2.txt`、ISS `f365d847` / `5ae1f818`。
4. **定向变异首轮 1 存活 3 INVALID**：`mcp_resource_not_found_code` 存活，因测试只断言符号常量（变异常量定义与断言同步变化）；改为同时断言线协议字面量 `-32002`。`mcp_prompts_accept_arguments`（unused `map`）、`mcp_resource_root_trim`（`String.to_owned` 类型错）变异不可编译；`mcp_shipped_read_mime` 因测试 `abort()`/模式匹配失败导致测试进程 `0xc0000409`、无 `Total tests:` 行而记 INVALID。修正测试（mimeType 用 `assert_eq`；prompts 成功匹配前加 `assert_true` 守卫）并改用可编译行为变异（`if !map.is_empty()`、`trim_start()`）；复跑 6/6 KILLED，恢复 sha256 一致；`.csiv/s24-issue-mutation.txt`、ISS `6209dc67`。
5. **CSIV sync_publish 状态**：`sync_publish.py --mode auto` 返回 `same-version-different-content`（本地/远端均 1.50.1，本地内容指纹与回执不一致）；按规则不重发同版本、不为项目任务自动升版；`doctor.sh` DOCTOR PASS，沿用本地 1.50.1 完成门禁并登记为已知限制；`.csiv/s24-sync-out.txt`、`.csiv/s24-doctor-out.txt`、ISS `7bfbda05`。

## AC7 门禁明细（最终电池 `.csiv/s24-final.sh`）

- `moon info` exit 0；`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0
- native **428/428**（基线 426，+2：MCP capabilities 与 Agent 根资源/提示词场景组）
- wasm **155/155**、wasm-gc **155/155**、js **157/157**（与基线相同；MCP 仅 native 目标，无新增跨目标测试）
- 业务覆盖 **6385/7353 = 86.84%**（基线 6202/7161 = 86.61%，+0.23pp；floor 80% PASS）；全仓 **7122/8090**（基线 6939/7898）
- 复杂度：**63 文件 / 902 函数 max=15（shared/opgen.mbt:787 generate_operator） threshold=15 violations=0**
- cΔ self-test exit 0；WORKTREE **94.40%**（118/125；changed_files=4：`mcp/protocol.mbt` ok、`mcp/resources.mbt` 121 行中 114 行覆盖、`mcp/server.mbt` 4/4、`shared/version.mbt` ok）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（无漂移）
- e2e exit 0（`.csiv/s24-e2e-final.txt`：`e2e completed successfully`；包含 id18–25 resources/prompts 正负向与既有全流程）
- 定向变异 6/6 KILLED（见下节）

## 定向变异（新增 Resources/Prompts 逻辑）

命令/脚本：`.csiv/s24-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p mcp`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s24-manual-mutation.txt` 与 `.csiv/s24-mut-*.txt`。最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `mcp_resource_not_found_code` | `mcp/protocol.mbt` | `RPC_RESOURCE_NOT_FOUND` -32002→-32602 | **KILLED** | `-32602 != -32002`（mcp/mcp_wbtest.mbt:1803） |
| `mcp_list_ignores_shipped` | `mcp/resources.mbt` | `@fs.readdir`→`[]` | **KILLED** | `1 != 3`（清单数量断言） |
| `mcp_unsafe_markdown_name` | `mcp/resources.mbt` | 去掉 `!name.contains("..")` 守卫 | **KILLED** | `4 != 3`（`bad..md` 被列出） |
| `mcp_prompts_accept_arguments` | `mcp/resources.mbt` | `if map.is_empty()`→`if !map.is_empty()` | **KILLED** | `assert_true` 失败（空 arguments 被拒导致无 result） |
| `mcp_resource_root_trim` | `mcp/resources.mbt` | `value.trim()`→`value.trim_start()` | **KILLED** | `"/tmp/custom-agent-root  " != "/tmp/custom-agent-root"` |
| `mcp_shipped_read_mime` | `mcp/resources.mbt` | 随包读取 mimeType `text/markdown`→`text/plain` | **KILLED** | `"text/plain" != "text/markdown"` |

- 合计 **6/6 KILLED**，恢复后源文件 sha256 与原始一致；单包与全量最终测试全绿。
- 边界声明：本轮是针对新增 Resources/Prompts 逻辑与错误码的定向手工变异，不构成对新增模块全部算符/分支的穷尽变异；未运行整仓工具变异（成本与 first-N 局限沿用历史台账）。分支约束另由 mcp 22 个测试（含 6 组场景）、e2e id18–25 与 cΔ WORKTREE 94.40% 共同约束。

## 公开接口 diff（`.csiv/s24-mbti-diff.txt`，全部 additive / 版本字符串）

- `mcp`：新增 `pub const RPC_RESOURCE_NOT_FOUND : Int32 = -32002`；无删除或签名破坏。
- `shared`：`OPFORGE_VERSION` `"0.6.0" -> "0.6.1"`。
- `mcp/resources.mbt` 新文件内部函数默认不公开（除通过既有 `handle_rpc_line` / `dispatch_method` 间接生效），无其他公开 API 变化。

## CSIV 硬门、度量与复盘

- CSIV 1.50.1：`sync_publish.py --mode auto` → `status=same-version-different-content`（本地/远端 1.50.1，不重发不自动升版，已知限制）；`doctor.sh` → `DOCTOR PASS`；`成熟度.py` → M1（随机型）、门禁强度低（无门禁）、`gate_fit=有效`，沿用既有口径；设计过程台账 `--check` 通过并渲染 `.csiv/设计过程.md`（S24 SPECIFY/PLAN/GREEN/VERIFY/RELEASE）。
- `度量.py --input .csiv/s24-obs.json --write --week 2026-W53 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`status=insufficient-data`（exit 3，不伪造、不写有效 `metrics.json`）；`p=1.0`、`c=0.9440`、`d=3.17`（窗口 1.0 天，非可比仅趋势），`e/tau/tfb/f=null`；`loopValue.rate=0.6842`（closed=57, asseted=39）；`escapeDerivation` 报 76 条 `noPhase`（不拿 stage 顶替，e=null）。
- `事后复盘.py --task-id S24-0.6.1-mcp-resources-prompts-2026-12-28 --level M`：exit 0，`blocking=false`；全台账 76 条，未关 19（minor 14、nit 5，blocker/major 0），已关闭 57（major 5、minor 44、nit 8）；本轮 6 条问题全部关闭并同步 `issues.json`；报告 `.csiv/复盘报告.md` 与指纹存档。
- `自我迭代.py`：生成 10 条提案（未 `--apply`），未修改 CSIV Skill。

## RELEASE 结果

- 主提交：`84d5339fb2379ffb588d6199e7e42dea799ca585`（`Sprint 24 (v0.6.1): MCP resources and prompts`）。
- 标签：本地 annotated tag `v0.6.1`（对象 `4e485a38971e16bf30ac285d7bcc2c8a61e19cab` → commit `84d5339fb2379ffb588d6199e7e42dea799ca585`）。
- GitHub 外发：Git Data API；远端 `main` 基线 `e0e1205fa2f8d11e1699b277440d4ca0aa1e13dd` 与本地父提交一致；上传 33 blobs，tree `8e040bde25a074294b77286663f8fd28d270d9e2` 与本地一致，commit 与本地逐字节一致；`main` → `84d5339`，tag `v0.6.1` 创建指向 `84d5339`（`.csiv/s24-push-out.txt` / `.csiv/s24-push-rc.txt` = 0）。
- 本地 `origin/main` 同步至 `84d5339fb2379ffb588d6199e7e42dea799ca585`（`.csiv/s24-sync-ref-out.txt`）。
- `moon publish`：`publish exit=0`，包 `walkzzz-opforge-0.6.1.zip` 校验通过、解包 `moon check` 通过，`Server status: 200 OK`（`.csiv/s24-publish-out.txt` / `.csiv/s24-publish-rc.txt`）。
- 发布后回写提交：`S24 补：verification/tasks/收口状态回写（发布后收口）`（hash 见 `git log`）。

## 结论

AC1–AC7 全部通过；新增 Resources/Prompts 方法、能力声明、错误码映射、交付包/文档与版本 0.6.1 一致；全量门禁绿（native 428/428、wasm/wasm-gc 155/155、js 157/157、业务覆盖 86.84%、复杂度违规 0、cΔ WORKTREE 94.40%、e2e exit 0、定向变异 6/6 KILLED）。边界：Resources 仅列出/读取两类白名单 URI，不支持订阅、分页、模板、二进制资源；Prompts 固定两项且无参数模板；Agent 根目录由 `OPFORGE_AGENT_ROOT`/cwd 决定，部署到独立目录时需显式配置；以上限制登记于 `docs/known-issues.md`、`docs/agent.md` 与 `docs/mcp.md`。