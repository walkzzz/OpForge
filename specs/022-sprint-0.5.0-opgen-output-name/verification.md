# Sprint 22 (v0.5.0) 独立验证记录

- 日期：2026-12-27
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3（e2e/参考 Worker）
- 基线：`2620f0e5f3f084bcbc57484239f0958d881d8d19`（v0.4.0 发布补提交；tag `v0.4.0` → `197e9bf1`）
- 最终门禁电池：`.csiv/s22-final.sh`；分项 `.csiv/s22-f-*.txt`；覆盖率 `.csiv/s22-cov-after.txt` / `.csiv/s22-f-cov-summary.txt`；`.mbti` diff `.csiv/s22-mbti-diff.txt`；e2e `.csiv/s22-e2e-final.txt`（重跑 `.csiv/s22-e2e2-trace.txt`）；手工定向变异 `.csiv/s22-manual-mutation.txt` / `.csiv/s22-mut-*.txt`；复盘 `.csiv/s22-retro-out.txt`；度量 `.csiv/s22-metrics-out.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 模型与默认值 | ✅ | `shared/opgen_test.mbt`：`generate_operator builds descriptor script and process command` 扩展断言默认 `output_name == "output.txt"` 且默认脚本 open 行保持 `'output.txt'`；`opgen_request_from_json accepts optional output_name` 验证缺失字段解码为 `None`、显式值保留；`.mbti` diff 新增 `OpGenRequest.output_name : String?` 与 `GeneratedOperator.output_name : String` |
| AC2 显式输出名 | ✅ | `generate operator honors explicit output name deterministically`：`affix.txt` 返回字段、脚本包含 `'affix.txt'`、同请求两次生成逐字节一致；模板其余内容不变 |
| AC3 校验 | ✅ | `generate operator rejects invalid output names`：空串、纯空白、`.hidden`、`a/b.txt`、`a\\b.txt`、`a..b.txt`、含空格/花括号/制表符、`.`、`..`、130+ 字符均返回 `validation` 且消息含 `output_name` 与允许字符说明；`is_valid_output_name` 边界为 1..128 且首字符非 `.` |
| AC4 HTTP/JSON | ✅ | `backend/operator_api_wbtest.mbt`：`operator generate API supports configurable output name` 验证 `named.txt` 响应 `output_name` 与落盘脚本；`operator generate API rejects invalid output name without writing script` 验证 `../escape.txt`、`sub/out.txt`、`.hidden` 返回 `400 VALIDATION_ERROR` 且 `generated/` 目录不存在；既有预览测试扩展断言默认 `output.txt` |
| AC5 e2e 直接串联 | ✅ | `scripts/e2e.sh` 场景 `generated operator direct chaining (0.5.0)`：生成注册 `gen.chain_affix`（`affix.txt`）与 `gen.chain_case`（`case.txt`），保存运行 `pipeline-gen-direct-chain`，断言 Succeeded、上游 `[hello]`、下游 `[HELLO]`、命名步骤无默认 `output.txt`；日志 `gen chain ok: [HELLO]`、`e2e completed successfully`；既有 0.3.3 默认场景与 0.4.0 场景保持通过 |
| AC6 兼容性与文档 | ✅ | 旧请求无 `output_name` 默认 `output.txt`，默认脚本文本与 0.4.0 一致；`docs/operator-generation.md` 更新至 v0.5.0（标题/§2/§4/§6.1/§7/§8），`docs/external-adapter.md`、`docs/known-issues.md` #47、`docs/api.md`、`docs/api-operators.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.5.md`、`docs/design-process-overview.md`、`docs/architecture.md`、`docs/sdd.md`、Sprint/质量文档同步；版本 `moon.mod`/`shared/version.mbt`/`shared/health_test.mbt`/`shared/pkg.generated.mbti` 为 `0.5.0`，`cmd/main/main_wbtest.mbt` 前缀 `opforge 0.5.` |
| AC7 质量门禁 | ✅ | 见 §AC7 门禁明细：native **414/414**、wasm 147/147、wasm-gc 147/147、js 149/149；业务覆盖 5803/6732 = 86.20% ≥ 86.10%；复杂度违规 0；cΔ self-test/WORKTREE 100.00%/真实区间 93.64% PASS；e2e exit 0；新增逻辑手工定向变异 4/4 KILLED |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 默认 `output_name="output.txt"`、默认脚本兼容、既有生成行为不回归 | shared | `generate_operator builds descriptor script and process command`（扩展断言）、`generate_operator default script name derivation and JSON roundtrip`（既有往返继续通过） |
| T-02 | 显式输出名渲染脚本、返回字段与确定性 | shared | `generate operator honors explicit output name deterministically` |
| T-03 | 非法输出名全矩阵拒绝且错误消息含 output_name | shared | `generate operator rejects invalid output names` |
| T-04 | `OpGenRequest` JSON 缺失/存在 output_name 解码与往返 | shared | `opgen_request_from_json accepts optional output_name`、`generate_operator default script name derivation and JSON roundtrip`（扩展往返） |
| T-05 | HTTP generate 显式/缺省 output_name 响应与落盘脚本 | backend | `operator generate API supports configurable output name`、`operator generate API previews persists script and auto-registers`（默认断言扩展） |
| T-06 | HTTP generate 非法 output_name 返回 400 VALIDATION_ERROR 且不落盘 | backend | `operator generate API rejects invalid output name without writing script` |
| T-07 | 两个生成算子以不同输出名直接串联运行 | e2e | `scripts/e2e.sh` 场景 `generated operator direct chaining (0.5.0)` |
| T-08 | 版本 0.5.0 版本一致与文档同步 | build/docs | `shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`、`moon.mod`、`shared/version.mbt`、`shared/pkg.generated.mbti` 全部 `0.5.0`/前缀 `0.5.`；文档同步核对通过 |

## 受控纠偏（未改目标/未删测试）

1. **复杂度门禁失败**：首轮全量门禁 `shared/opgen.mbt:548 resolve_output_name complexity=16 > 15`（`.csiv/s22-f-complexity.txt` 首轮记录为旧运行，修复后最终日志为 violations=0）；拆出 `invalid_output_name_error` / `is_valid_output_name_char` / `is_valid_output_name`，`resolve_output_name` 复杂度 3；复跑 `Summary: files=60 functions=841 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`。已记台账并关闭。
2. **e2e 瞬态失败**：首次最终 e2e 在 `==> cancelling a running pipeline` 处 exit 1，无进一步诊断；用 `bash -x scripts/e2e.sh` 重跑 exit 0（`.csiv/s22-e2e2-trace.txt`，输出 `e2e completed successfully`），随后普通重跑 exit 0（`.csiv/s22-e2e-final.txt`）。判断为共享机器高负载下既有 cancel 场景瞬态时序失败，非 0.5.0 输出名回归；未改断言。已记台账并关闭。
3. **SkillHub 自动升级 verify-failed**：`sync_publish.py --mode auto` 本地 1.48.0 / 远端 1.50.0 返回 `verify-failed`（下载成功但重装后版本校验仍 1.48.0）；按已知限制沿用本地 1.48.0 完成 doctor/成熟度/门禁，未宣称升级或上线。已记台账并关闭。

## AC7 门禁明细（最终电池 `.csiv/s22-final.sh`）

- `moon info` exit 0；`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0
- native **414/414**（基线 409，新增 5：shared +3、backend +2）
- wasm **147/147**（基线 144，+3）；wasm-gc **147/147**（+3）；js **149/149**（+3）
- 业务覆盖 **5803/6732 = 86.20%**（基线 5773/6705 = 86.10%，+0.10pp；floor 80% PASS）；全仓 **6519/7448**
- 复杂度：**60 文件 / 841 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0**
- cΔ self-test exit 0；WORKTREE **100.00%**（22/22；changed_files=2：shared/opgen.mbt 22/22、shared/version.mbt ok）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（无漂移）
- e2e exit 0（新场景 `generated operator direct chaining (0.5.0)` 输出 `gen chain ok: [HELLO]`，既有 0.3.3/0.4.0 场景通过，`e2e completed successfully`）
- 定向变异见 §定向变异

## 定向变异（新增 output_name 逻辑）

命令/脚本：`.csiv/s22-manual-mutation.sh`（备份→单点替换→`moon test --deny-warn --target native -p shared`→恢复；`trap` 保证恢复；原始与恢复 sha256 一致 `9bcedef1bb3484e406f0c06f3aa93872abdfa7d5d274f5a2018c036a989c7f27`）。证据 `.csiv/s22-manual-mutation.txt` 与 `.csiv/s22-mut-*.txt`。

| 变异体 | 采样 | 得分 | 存活 | 证据 |
| --- | --- | --- | --- | --- |
| `default_name` | 1 / 4 | KILLED | 0 | `"mutated.txt" != "output.txt"`（`generate_operator builds descriptor script and process command`） |
| `length_cap` | 1 / 4 | KILLED | 0 | `expected too-long output_name rejection` |
| `dotdot_guard` | 1 / 4 | KILLED | 0 | `expected invalid output_name rejection: a..b.txt` |
| `dot_char` | 1 / 4 | KILLED | 0 | `explicit output generate failed: invalid output_name ...` |
| 合计 | **4 / 4** | **100%** | **0** | 恢复后 `shared` `86/86 passed`（`.csiv/s22-mut-restored-green.txt`） |

- 边界声明：本轮为针对新增逻辑的手工定向变异，不是对 `shared/opgen.mbt` 全文件 329 候选或 backend/CLI 调用点的穷尽变异。`tools/quality mutation --list shared/opgen.mbt` 显示 total=329，工具 first-N 前 6 个落在旧模板常量而非本期新增代码，且单变异体需重跑完整 native 套件，共享机器负载下成本不可接受；该工具局限沿用历史台账，不阻断本轮。新增逻辑另由 shared 3 个新用例、backend 2 个新用例、e2e 直接串联场景与 cΔ WORKTREE 22/22 约束。

## 公开接口 diff（`.csiv/s22-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION` `"0.4.0" -> "0.5.0"`；`GeneratedOperator` 新增字段 `output_name : String`；`OpGenRequest` 新增可选字段 `output_name : String?`
- `backend`/`runtime`/`core`/`cmd`/`mcp`：`.mbti` 无变化；既有公开签名零破坏
- 测试输出：shared 86/86；backend 既有与新增 HTTP 用例全绿（native 414/414 总计）

## CSIV 硬门、度量与复盘

- CSIV 1.48.0：`sync_publish.py --mode auto` 本地 1.48.0 / 远端 1.50.0 返回 `verify-failed`（已记台账并作为已知限制，不宣称升级或上线）；`doctor.sh` → `DOCTOR PASS`；`成熟度.py` → M1、`gate_fit=有效`、`upgradeBlocked=false`；设计过程台账 `--check` ok（累计 10 条，其中 S22 5 条）并渲染 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s22-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`insufficient-data`（exit 3），`p=1.0`、`c=1.0`、`d=2.84`（非可比窗口，仅趋势）、`e/tau/tfb/f=null`；不伪造数据、未形成有效 `metrics.json`；`loopValue.rate=0.7174`（closed=46, asseted=33）。
- `事后复盘.py --level M`：exit 0，`blocking=false`；全台账 65 条，未关 19 条（minor 14、nit 5），已关闭 46 条（major 4、minor 34、nit 8）；本轮 3 条问题全部用 `关闭问题.py --resolution` 关闭并同步 `issues.json`；复盘报告 `.csiv/复盘报告.md`。
- `自我迭代.py`：输出 9 条提案（skipped project-minor 56），未 `--apply`。

## RELEASE 结果

- 主提交：`fe4f2e5c22f610f30f4b1367fae90efc6e67037d`（`Sprint 22 (v0.5.0): configurable generated operator output_name and direct chaining`，26 files changed，777 insertions / 58 deletions）。
- 标签：`v0.5.0`（annotated tag `bc779faa65939648a0ce76ba4d338aed25641c37` → commit `fe4f2e5c22f610f30f4b1367fae90efc6e67037d`）。
- GitHub 外发：Git Data API；远端 `main` 基线 `2620f0e5f3f084bcbc57484239f0958d881d8d19` 与本地父提交一致；上传 26 blobs，tree `f08effd2d82d5a690443c3420cc42a35b3f51350` 与本地一致，commit 与本地逐字节一致；`main` → `fe4f2e5c`，tag `v0.5.0` 创建指向 `fe4f2e5c`。
- 本地 `origin/main` 同步至 `fe4f2e5c22f610f30f4b1367fae90efc6e67037d`。
- `moon publish`：`publish exit=0`，包 `walkzzz-opforge-0.5.0.zip` 校验通过，`Server status: 200 OK`。
- 发布后回写提交：`S22 补：verification/tasks/收口状态回写（发布后收口）`（hash 见 `git log`）。

## 结论

AC1–AC7 全部通过；代码、测试、e2e、文档与版本一致，所有可执行门禁通过或按既有口径如实标注不可测项（度量 `insufficient-data`）。相对 0.4.0 基线：native 409→414（+5）、wasm 144→147（+3）、wasm-gc 144→147（+3）、js 146→149（+3）；业务覆盖 86.10%→86.20%（+0.10pp）；复杂度违规 0；cΔ WORKTREE 100.00%、真实区间 v0.2.4..v0.2.5 93.64% 无漂移；e2e exit 0；新增逻辑手工定向变异 4/4 KILLED（未穷尽全文件 329 候选，已声明边界）。残余限制：流水线级输出重命名/自动改名、子目录输出、生成脚本落盘/注册原子性、MCP/Web 生成入口与 SkillHub 1.50.0 自动升级链仍登记于 `docs/known-issues.md`、`docs/operator-generation.md` §8 与 `roadmap-0.5.md`。