# Sprint 19 (v0.3.4) 独立验证记录

- 日期：2026-12-25
- 环境：Windows + Git Bash；moon 工具链；证据文件 `.csiv/s19-*.txt`（gitignored）
- 基线：origin/main = `a3deaa6`（v0.3.3 主提交 `ad667fb` + S18 specs 补提交 `a3deaa6`，tag `v0.3.3`）
- 最终门禁电池：`.csiv/s19-final-out.txt`；分项 `.csiv/s19-f-*.txt`；覆盖率 `.csiv/s19-cov-after.txt` / `.csiv/s19-f-cov-summary.txt`；`.mbti` diff `.csiv/s19-mbti-diff.txt`；e2e `.csiv/s19-e2e.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 统计口径 | ✅ | `shared/composition_test.mbt`：`composition mining linear chains accumulates support and occurrences`（`a→b→c` 产出 `[a,b]`、`[b,c]`、`[a,b,c]`）；`composition mining counts repeats within one pipeline once for support`（同流水线多次出现 support=1、occurrences 累加）；`composition mining diamond DAG counts each directed path`（菱形多路径 occurrences 累加、support 仍 1）；`composition mining ignores operator versions and params`（同 id 不同版本/参数归并）；`composition mining single step pipelines produce no patterns`（单步无组合）；`composition mining on empty data returns empty report`（空数据） |
| AC2 确定性 | ✅ | `composition mining is independent of pipeline input order`（逆序输入报告逐字段一致）；`composition mining ranking uses full deterministic tie-break order`（support/occurrences/长度/字典序四层平局）；`composition mining min_support filters and max_results truncates`（`total_patterns` 截断前总数、`truncated=true`、推荐前 K 条）；`composition mining keeps distinct operator sequences separate`、`composition report JSON round trip`；`shared/composition_wbtest.mbt` 7 用例覆盖比较器/键分隔/邻接容错/路径收集（`composition compare_recommendations covers every tie-break level` 等） |
| AC3 查询校验 | ✅ | `composition query defaults and validation`：默认 1/3/20；`min_support` 0/1001、`max_pattern_length` 1/5、`max_results` 0/201 全部 `VALIDATION_ERROR` 且消息为 `min_support must be between 1 and 1000` / `max_pattern_length must be between 2 and 4` / `max_results must be between 1 and 200`；`min_support` 过滤生效（`composition mining min_support filters and max_results truncates`） |
| AC4 安全容忍 | ✅ | `composition mining tolerates cycles duplicate edges and missing steps`（环 `a→b→a`、自环、重复 edge、缺端点 edge 均不崩溃且按 visited 防环/边去重口径统计）；`composition adjacency ignores unknown endpoints and dedupes edges`、`composition collect_path_patterns stops at max_len and avoids cycles`（wbtest） |
| AC5 HTTP 端点 | ✅ | `backend/router_wbtest.mbt`：`analytics compositions route resolves GET only`（GET 解析、POST/PUT/DELETE 405、未知 analytics 路径 404）；`backend/analytics_api_wbtest.mbt`：`analytics compositions endpoint returns deterministic report and stays read-only`（200 报告、默认/显式参数、过滤与截断、数据目录快照前后一致不落盘）、`analytics compositions rejects invalid query values`（非整数/越界 400 `VALIDATION_ERROR`，9 例）、`analytics compositions rejects non GET methods and unknown paths`（405/404）；既有 backend 测试零回归（backend 59/59） |
| AC6 CLI | ✅ | `cmd/main/cli_wbtest.mbt`：`cli analytics compositions parses builds and formats`（默认/显式 `--min-support`/`--max-pattern-length`/`--max-results` 解析，整数错误 `<label> must be an integer`，请求路径与查询串仅含显式参数，人类首行 `pipelines: N analyzed, total patterns: M, shown: K, truncated: <true|false>` 与推荐行格式，`--json` 透传）；既有 CLI 测试零回归（cmd/main 35/35） |
| AC7 端到端 | ✅（受控修订，台账 #50） | `scripts/e2e.sh` 新场景「composition mining (0.3.4)」：保存两条 `python.word_count → text.length` 专用流水线（`e2e-mine-a`、`e2e-mine-b`）→ `analytics compositions --min-support 2 --json` 两次输出 `cmp` 逐字节一致 → python 断言报告命中 `["python.word_count","text.length"]` 且 `pipeline_ids` 含两条 → `--min-support 999` 空推荐断言 → 人类输出 grep → python urllib POST 断言 405 + `METHOD_NOT_ALLOWED`；e2e exit 0（`.csiv/s19-e2e.txt`） |
| AC8 门禁不降 | ✅ | `.csiv/s19-final-out.txt`（最终电池）：`moon info`/`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0；native **380/380**（基线 355，+25）；wasm **138/138**（基线 118）；wasm-gc **138/138**（基线 118）；js **140/140**（基线 120）；业务覆盖 **5175/6060 = 85.40%** PASS（floor 80；基线 84.85% = 4912/5789，**+1.55pp**）；全仓 **5891/6776**（基线 5628/6505）；复杂度 **57 文件/767 函数 max=15**（runtime/executor.mbt:204）违规 **0**；cΔ self-test PASS、WORKTREE **96.43%（189/196，changed_files=5）** PASS、真实区间 v0.2.4..v0.2.5 **93.64%（103/110）** PASS（无漂移）；e2e exit 0；定向变异见 §定向变异 |
| AC9 版本/文档/发布 | ✅ | 版本 0.3.4 三处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）；`.mbti` diff 逐条见 §公开接口 diff（additive）；CHANGELOG [0.3.4]（Added/Changed/Compatibility/Known boundaries）；`docs/composition-mining.md`（新）+ api.md / known-issues.md / README；roadmap-0.3 链接；`sprints-0.3/sprint-0.3.4.md`；`docs/quality/sprint-0.3.4.md`；本文件；RELEASE 见 §RELEASE 结果 |

## 受控修订（AC7，台账 #50）

- 现象：首轮 `sh scripts/e2e.sh` 在新增「composition mining (0.3.4)」场景失败且 `.csiv/s19-e2e.txt` 无 stderr，仅停在场景标题。
- 根因：e2e 以 `OPFORGE_NO_SEED=1` 启动，仅注册 `text.length`、`e2e.slow`、`conc-*`、`python.*`、`gen.*`；首版场景使用未注册算子 `echo` 作为两步流水线首步，`pipeline save` 校验失败；脚本未在保存失败分支输出响应体，导致失败不可见。
- 处置（受控修订，不改 e2e 注册集、不扩大本期范围）：第一条步骤改为已注册的 `python.word_count`（输出 `wc.json`）→ `text.length`（输入 `wc.json`，输出 `stats`），断言组合与 grep 同步改为 `python.word_count -> text.length`；pipeline save 与首个 analytics 调用补失败响应输出。`specs/019/spec.md` AC7、`plan.md`、`CHANGELOG.md` 同步修订并登记台账 #50（resolved）。第二轮 e2e exit 0，输出含 `mining ok: ['python.word_count', 'text.length'] 2 ['e2e-mine-a', 'e2e-mine-b']`、`empty mining ok`、`analytics POST rejected with 405`。

## 定向变异（`shared/composition.mbt`）

命令：`moon run tools/quality --target native -- mutation --max-mutants 16 --min-score 100 shared/composition.mbt`；证据 `.csiv/s19-mut-list.txt`（94 候选）、`.csiv/s19-mutation1.txt`（`total_found=94 selected=16 killed=16 survived=0 errors=0 score=100%`）、`.csiv/s19-postmut-shared.txt`。

| 轮次 | 结果 | 证据 |
| --- | --- | --- |
| 第一轮（工具抽样 first-N 16 / 94） | **16/16 KILLED，0 SURVIVED，0 ERROR，score 100%** | `.csiv/s19-mutation1.txt`：常量边界 `:3` 1→2、`:7` 1000→1001、`:11` 3→4、`:15` 2→3、`:19` 4→5、`:23` 20→21、`:27` 200→201；校验比较/逻辑 `:122` `<→>=`、`:122` `||→&&`、`:123` `>→<=`、`:130` `<→>=`、`:130` `||→&&`、`:131` `>→<=`、`:138` `<→>=`；错误消息 `:126`、`:134` 字符串改 `"mutated"` 均被测试杀死 |

- 抽样边界（台账 #49 同类）：每变异体一次完整 native 测试（实测约 3 分钟），94 候选全量约 4.7 小时；按 S17/S18 先例取 first-N=16。运行后核对 `grep -c mutated shared/composition.mbt == 0` 且 `moon test --deny-warn --target native -p shared` 77/77 通过（`.csiv/s19-postmut-shared.txt`）。

## 公开接口 diff（`.csiv/s19-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION = "0.3.4"`；新增常量 `COMPOSITION_MIN_SUPPORT_DEFAULT = 1`、`COMPOSITION_MIN_SUPPORT_MAX = 1000`、`COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT = 3`、`COMPOSITION_MAX_PATTERN_LENGTH_MIN = 2`、`COMPOSITION_MAX_PATTERN_LENGTH_MAX = 4`、`COMPOSITION_MAX_RESULTS_DEFAULT = 20`、`COMPOSITION_MAX_RESULTS_MAX = 200`；新增函数 `validate_composition_query(CompositionQuery) -> Result[Unit, OpforgeError]`、`mine_compositions(Array[PipelineDefinition], CompositionQuery) -> Result[CompositionReport, OpforgeError]`；新增类型 `CompositionQuery{min_support, max_pattern_length, max_results}`（`new(Int32, Int32, Int32)` / `default()`）、`CompositionRecommendation{operators: Array[String], support: Int32, occurrences: Int32, pipeline_ids: Array[String]}`、`CompositionReport{pipelines_analyzed, total_patterns, truncated, min_support, max_pattern_length, max_results, recommendations: Array[CompositionRecommendation]}`（均派生 `Eq`/`Debug`/`FromJson`/`ToJson`）
- `backend`：`Route` 新增 `MineCompositions`（枚举项 additive）
- `cmd/main`：`CliOperation` 新增 `AnalyticsCompositions(CompositionOptions)`；新增 `CompositionOptions{min_support: Int32?, max_pattern_length: Int32?, max_results: Int32?}`（派生 `Eq`/`Debug`）
- 其余 `.mbti` 无变化；既有公开签名零破坏

## 硬门与台账

- CSIV 硬门（2026-12-25）：活动根 SKILL.md 版本 **1.16.1**，`sync_publish.py --mode auto` 返回 `verify-failed`（远端 1.18.0；安装落 `@user_c9c99682` 子目录），`doctor.sh` **DOCTOR PASS**；沿用活动根 1.16.1 完成本轮。台账 #51 open（minor，不阻断，同 #40/#46 第七次复发）。
- 本轮新增台账：`.csiv/issues.jsonl` #50（首轮 e2e 未注册算子 `echo` + 无失败输出，resolved/受控修订）、#51（sync verify-failed 第七次复发，open/minor）。
- 复盘关闭：按 SKILL 1.16.1 §零.6 使用 `scripts/关闭问题.py` 关闭 32 条已解决/已缓解历史问题（含 4 条 major 历史项与本期 #50）；`事后复盘.py` 复跑 exit 0、`blocking=false`。

## RELEASE 结果

- commit `b98ae00ac72f16cc272d99c149a2ce5d122def03`（28 文件，parent `a3deaa6`，+2125/-11），tree `5be2af9b4ce797fb842aa85799bcee6a55a4c188`；tag `v0.3.4` 指向该提交（`.csiv/s19-commit-out.txt`）。
- 外发（Git Data API，`.csiv/s19-push-out.txt`）：remote main `a3deaa6` == local parent；28 blobs 上传；tree / commit SHA 逐字节一致（`match: True`）；`main -> b98ae00`；`tag v0.3.4 created -> b98ae00`；本地 `origin/main` 同步至 `b98ae00`。
- `moon publish`（`.csiv/s19-publish-out.txt`）：`Check passed` → 打包校验 → 解包 `moon check` 通过，`Server status: 200 OK`（版本 0.3.4）。
- 复盘（`.csiv/复盘报告.md` / `retro-s19-out.txt`）与自迭代（`.csiv/selfiter-s19-out.txt`）见 §复盘摘要；`state.json` 定稿 S19 DONE / G5_pass / converged。

## 复盘摘要

- `事后复盘.py`（`.csiv/retro-s19-out.txt`，exit 0）：台账 51 条 — 未关 19（0 blocker / 0 major / 14 minor / 5 nit），已关闭 32（0 blocker / 4 major / 20 minor / 8 nit）；`blocking=false`。32 条关闭经 `关闭问题.py --resolution` 逐条落到原修复说明与回归证据（4 条 major：native 超时类 ×2、GitHub OAuth workflow scope、S18 #47 输出名冲突）。
- `自我迭代.py`（`.csiv/selfiter-s19-out.txt`，exit 0）：9 提案，**未 `--apply`**，留待用户决定。
- `成熟度.py`：M1（随机型）、门禁强度 none、`gate_fit=有效`（L4 有，L1/L2/L3 缺：无准出判据/无 `.csiv/metrics.json`/state 无 gate_mode）；沿用既有 qsys/门禁电池口径，不因 M1 跨级阻断。
- `state.json` 定稿：`current_state=DONE` / `gate=G5_pass` / `tier=M` / `retrospective=converged`；`release.commit` / `moon_publish=0.3.4 Server status 200 OK`。

## 结论

AC1–AC6、AC8、AC9 全部通过；AC7 按受控修订（#50）通过并登记边界。最终门禁电池全绿且相对 0.3.3 基线不降：native 380/380、wasm 138/138、wasm-gc 138/138、js 140/140；业务覆盖 5175/6060=85.40%；复杂度 57 文件/767 函数 max=15 违规 0；cΔ WORKTREE 96.43%（189/196）、真实区间 93.64% 无漂移；e2e exit 0（含新场景）。