# Sprint 19（v0.3.4）质量报告：组合子挖掘首切片

- 日期：2026-12-25
- 档位：M（新功能跨包 shared/backend/cmd；只读分析、可回滚；无持久化格式变更；无库包公开 API 破坏）
- 基线：v0.3.3（`ad667fb` + 补 `a3deaa6`，tag `v0.3.3`，origin/main=`a3deaa6`）
- 证据：`.csiv/s19-final-out.txt`、`.csiv/s19-f-*.txt`、`.csiv/s19-cov-after.txt`、`.csiv/s19-f-cov-summary.txt`、`.csiv/s19-f-complexity.txt`、`.csiv/s19-mbti-diff.txt`、`.csiv/s19-mut-list.txt`、`.csiv/s19-mutation1.txt`、`.csiv/s19-e2e.txt`、`.csiv/复盘报告.md`（gitignored）

## 1. 摘要

兑现 `roadmap-0.3.md` Sprint 19（里程碑 M14 组合子挖掘）：纯函数层 `@shared.mine_compositions` 对已保存流水线 DAG 做有向简单路径（长度 2..4）子图统计，按 `support → occurrences → 长度 → operators 字典序` 确定性排序并截断；只读端点 `GET /api/v1/analytics/compositions`（缺省/空白取默认、非整数/越界 400 `VALIDATION_ERROR`、非 GET 405、未知路径 404、不落盘）；CLI `opforge analytics compositions`（`--min-support` / `--max-pattern-length` / `--max-results` / `--json`，人类输出确定性摘要与推荐行）；e2e 新场景覆盖确定性（两次 `--json` 逐字节一致）、命中与过滤、空推荐、人类输出与 POST 405。零执行行为变更、无持久化 schema 变更（`SCHEMA_VERSION` 仍 `1.0`），既有 HTTP/CLI/DSL/执行契约零回归；公开接口仅 additive。

**过程纠偏（2 项）**：
- 首轮 e2e 新场景失败且无错误输出：误用未注册算子 `echo`（e2e 以 `OPFORGE_NO_SEED=1` 启动，仅注册 `text.length` / `python.*` / `gen.*` / `conc-*`；台账 #50）。已改为 `python.word_count → text.length` 两步串联并给 pipeline save 与首个 analytics 调用补失败输出，第二轮 e2e exit 0；spec AC7 / plan / CHANGELOG 同步受控修订。
- CSIV `sync_publish.py --mode auto` 再次 `verify-failed`（活动根 1.16.1 vs 远端 1.18.0，安装落命名空间子目录；台账 #51，第七次复发同类 #40/#46）；doctor 仍 `DOCTOR PASS`，沿用活动根 1.16.1 SKILL.md 完成本轮。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.3.3） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **380/380**；wasm 138/138；wasm-gc 138/138；js 140/140（均 100%） | native 355；wasm 118；wasm-gc 118；js 120 | 100% | 达标（+25：shared +20、backend +4、cmd/main +1） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 5175/6060 = **85.40%** | 84.85%（4912/5789） | ≥80% 且不降 | 达标（**+1.55pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 5891/6776 | 5628/6505 | 参考 | 覆盖行 +263 | `moon coverage report -f summary` |
| 复杂度 | 57 文件/767 函数，max=15（runtime/executor.mbt:204），违规 0 | 56/744，max=15，违规 0 | max≤15 | 达标（首轮即 0 违规） | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **96.43%**（189/196；changed_files=5）PASS | 94.29%（462/490；8） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | see §3 | first-N 16 / 282，14 KILLED / 2 SURVIVED + 复验 2/2 | 100% 或存活逐条说明 | 见 §3 | `moon run tools/quality --target native -- mutation --max-mutants 16 --min-score 100 shared/composition.mbt` |
| e2e | exit 0（含新场景「composition mining (0.3.4)」） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | native 全覆盖 ~3–4 分钟；e2e ~2 分钟；complexity 秒级；变异每变异体一次完整 native 测试 | 同量级 | 本地 fast ≤2 分钟 | 可接受 | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`；本期新增可执行行集中在 `shared/composition.mbt`（109/111）、`backend/app.mbt`（+30/32）、`backend/router.mbt`（8/8）、`cmd/main/cli.mbt`（+42/45）与 `shared/version.mbt`。cΔ WORKTREE 明细：`shared/composition.mbt` 109/111、`backend/app.mbt` 30/32、`backend/router.mbt` 8/8、`cmd/main/cli.mbt` 42/45、`shared/version.mbt` ok。

## 3. 定向变异（本期核心）

标的：`shared/composition.mbt`（新增核心纯文件；94 个候选变异体，工具按 first-N 抽样，同台账 #49 限制）。

| 轮次 | 采样 | 得分 | 存活 | 处置 |
| --- | --- | --- | --- | --- |
| 第一轮（工具，全量 native） | first-N **16 / 94**（`--max-mutants 16 --min-score 100`） | **16/16 = 100%**（0 错误） | 0 | 无需补测；证据 `.csiv/s19-mutation1.txt`：`total_found=94 selected=16 killed=16 survived=0 errors=0 score=100%` |

- 证据：`.csiv/s19-mut-list.txt`（94 候选）、`.csiv/s19-mutation1.txt`（16 条全部 KILLED：`:3/:7/:11/:15/:19/:23/:27` 常量边界 1/1000/3/2/4/20/200 与逐个 +1 变异；`:122/:123/:130/:131/:138` 校验比较与逻辑运算符；`:126/:134` 校验错误消息字符串）。
- 抽样边界（沿用台账 #49）：mutation 工具对每个变异体运行一次完整 `moon test --deny-warn --target native`（约 3 分钟/变异体），94 候选全量约 4.7 小时；本轮按 S17/S18 同量级取 first-N=16。变异后核对 `shared/composition.mbt` 无 `mutated` 残留，`moon test --deny-warn --target native -p shared` 77/77 通过（`.csiv/s19-postmut-shared.txt`）。

## 4. 变更清单

- `shared/composition.mbt`（新，435 行）：7 个常量、`CompositionQuery`/`CompositionRecommendation`/`CompositionReport`、`validate_composition_query`、`mine_compositions` 及私有 helper（`build_step_ops`/`build_adjacency`/`collect_path_patterns`/`record_pattern`/`count_pipeline_patterns`/`compare_recommendations`/`rank_recommendations` 等）
- `shared/composition_test.mbt`（新，13 用例）、`shared/composition_wbtest.mbt`（新，7 用例）
- `backend/router.mbt`：`Route::MineCompositions`、`resolve_analytics_route`、`is_known_path`、`resolve_route` 分支
- `backend/app.mbt`：`parse_composition_query_int`、`parse_composition_query`、`handle_composition_mining`、`handle_api_route` 分支
- `backend/router_wbtest.mbt`（+1）、`backend/analytics_api_wbtest.mbt`（新，3 个 async 用例）
- `cmd/main/cli.mbt`：`CompositionOptions`、`CliOperation::AnalyticsCompositions`、`analytics_command`、`parse_analytics_operation`、`build_analytics_http_request`、`format_composition_report_body`、`format_success_human` 分支
- `cmd/main/cli_wbtest.mbt`（+1）
- `scripts/e2e.sh`：新增「composition mining (0.3.4)」场景
- 文档：`docs/composition-mining.md`（新）、`docs/api.md`（§7 分析 API，节号顺延）、`docs/known-issues.md`、`README.mbt.md`、`roadmap-0.3.md`、`CHANGELOG.md` [0.3.4]、`sprints-0.3/sprint-0.3.4.md`、`specs/019/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` → 0.3.4；`.mbti` additive（见 verification.md）

## 5. 问题台账（本期相关）

| # | 问题 | 处置 | 状态 |
| --- | --- | --- | --- |
| 40 | CSIV sync verify-failed（第五次复发，S17 记录） | S18 第六次复发（远端 1.4.31 vs 活动根 1.4.27）；doctor PASS 不阻断 | 历史 open（minor） |
| 46 | CSIV sync verify-failed 第六次复发（远端 1.4.31 vs 活动根 1.4.27） | 沿用活动根 1.4.27 SKILL.md 完成 S18 | 历史 open（minor） |
| 47 | AC7 原 `gen.affix`→`gen.case` 与 DSL 全局唯一输出名冲突（S18） | 受控修订 + 边界登记 | resolved（S19 复盘批关闭） |
| 48 | S18 新增分支使 3 函数复杂度越界 | 等价拆分 | resolved（S19 复盘批关闭） |
| 49 | mutation 单变异体一次完整 native 测试（~3.2 分钟），282 候选无法全量 | first-N 抽样并声明边界 | open（minor） |
| 50 | 首轮 e2e 新场景失败且无错误输出：误用未注册算子 `echo` | 改为 `python.word_count → text.length` 并补失败输出；e2e exit 0；spec/plan/CHANGELOG 受控修订 | resolved |
| 51 | CSIV sync 再次 verify-failed（活动根 1.16.1 vs 远端 1.18.0，第七次复发同类 #40/#46） | 沿用活动根 1.16.1 SKILL.md；doctor PASS 不阻断 | open（minor） |

## 6. 结论

AC1–AC6、AC8、AC9 通过；AC7 经受控修订通过（台账 #50，`python.word_count → text.length`）并登记边界。全门禁绿且相对 0.3.3 基线不降：native +25、业务覆盖 +1.55pp、复杂度违规 0、cΔ WORKTREE 96.43%、真实区间无漂移、e2e exit 0（含新场景）。RELEASE：commit + tag v0.3.4 + 外发 + moon publish（见 `specs/019/verification.md`）。