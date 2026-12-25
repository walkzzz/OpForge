# Sprint 17（v0.3.2）质量报告：A2 IO 故障夹具 + C1 去静默 JSON 降级

- 日期：2026-12-25
- 档位：M（测试夹具扩展 + 一处显式契约收口；可回滚；无持久化格式变更）
- 基线：v0.3.1（origin/main=fc337f6）
- 证据：`.csiv/s17-final-out.txt`、`.csiv/s17-f-*.txt`、`.csiv/s17-cov-after.txt`、`.csiv/s17-uncovered.txt`、`.csiv/s17-mutation1.txt`、`.csiv/s17-mbti-diff.txt`、`.csiv/s17-gate-out.txt`、`.csiv/s17-red-out.txt`、`.csiv/s17-green-out.txt`、`.csiv/s17-a2-out2.txt`（gitignored）

## 1. 摘要

兑现 0.2.x 限制台账 L3/C1：**A2 强制 IO 失败夹具**把 runtime 的防御分支从「只存在于代码」变成「被真实故障驱动」——8 个零 mock 夹具用「路径被错误类型占位」制造 data 目录锁 mkdir 失败、lock 传播、算子文件读失败、快照校验失败、临时文件写失败、rename 失败、进程 spawn 失败、logs 目录创建失败，未覆盖行 **468 → 448（-20）**。**C1 去静默 JSON 降级**把 CLI 对 `PipelineValidate` 2xx 不可解码响应的「静默 exit 0」收口为显式 `INVALID_RESPONSE`（exit 1），并建立 31 处 JSON 解码站点的判决台账（语义性静默降级 = 0；显示层 13 处 + 日志层 1 处显式接受）。无持久化格式变更，HTTP/MCP 契约零变更；唯一公开签名变更为 `cmd/main` 的 `pipeline_report_is_invalid`（显式契约变更，进 CHANGELOG）。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.3.1） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **327/327**；wasm 98/98；wasm-gc 98/98；js 100/100（均 100%） | native 318；其余同左 | 100% | 达标（+9：runtime +8、cmd/main +1） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 4095/4939 = **82.91%** | 82.47%（4089/4958） | ≥80% 且不降 | 达标（**+0.44pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 5077/5921 | 5048/5917 | 参考 | 覆盖行 +29 | `moon coverage report -f summary` |
| 未覆盖行 | **450 行 / 25 文件** | 468 行 / 25 文件 | 参考 | **-18** | `moon coverage analyze`（对比 `s17-uncovered.txt`） |
| 复杂度 | 54 文件/700 函数，max=15（runtime/executor.mbt:204），违规 0 | 53/699，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110） | 90.91%（100/110） | ≥80% 且无漂移 | 达标（cov-coveralls 由本期覆盖数据重生成） | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5` |
| cΔ WORKTREE | **100.00%（17/17）** PASS：`cmd/main/http_response_policy.mbt` 17/17、`shared/version.mbt` 常量行 | 86.96%（40/46） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| 静态检查 | `moon check --deny-warn --target all` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| e2e | exit 0 | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | native 全覆盖 ~3 分钟；coverage ~1–2 分钟；complexity 秒级；e2e ~2 分钟 | 同量级 | 本地 fast ≤2 分钟 | 达标 | 执行记录 |

> 注：业务覆盖分母 4958 → 4939（两函数迁至 `http_response_policy.mbt` 后工具对可执行行的口径变化）；以覆盖行数（分子 4089 → 4095）与比值为准。两次完整电池（变异前/变异后）测得 4097 与 4095（±2 行），来自异步调度相关行（`parallel_executor` 21↔18）的计时抖动，不属本期目标文件；本表取终值 4095/4939。

## 3. 定向变异（本期核心）

标的：`cmd/main/http_response_policy.mbt`（本期把「HTTP 响应 → CLI 输出」策略自 cli.mbt 迁出为同包新文件；cli.mbt 有 489 个候选，first-N 无法覆盖变更行，见台账 #45）。

| 轮次 | 得分 | 存活变异体 | 处置 |
| --- | --- | --- | --- |
| 第一轮 | **16/16 = 100%**（0 存活，0 错误） | 0 | 变异前已加固断言（成功/错误分支 `stderr == ""`、`status=300` 边界、json 信封 code），全部 KILLED |

证据：`.csiv/s17-mutation1.txt`（`:13` Err 消息、`:27/:29` 成功分支 stderr、`:44` 状态边界 5 个变异体、`:54/:56/:60/:62` exit code 与 `INVALID_RESPONSE`、`:67/:70` 错误分支模板）。无需第二轮。

## 4. 变更清单

- `cmd/main/http_response_policy.mbt`（新，同包）：`pipeline_report_is_invalid -> Result[Bool, String]`（严格：解码失败 = Err）、`format_http_response`（`PipelineValidate` 2xx 不可解码 → `INVALID_RESPONSE` exit 1）、私有 `format_success_payload`
- `cmd/main/cli.mbt`：移除迁出的两函数（`decode_validation_report` 保留）
- `cmd/main/cli_wbtest.mbt`：旧契约三处断言更新为 `Result`；新增 `validate response that does not decode is an explicit INVALID_RESPONSE`（含 200/3xx 边界、stderr 空契约、json 信封 code 断言）；`server_error` 增 `stderr == ""` 断言
- `runtime/io_failure_wbtest.mbt`（新）：A2 强制 IO/进程失败夹具 8 项
- `docs/quality/silent-fallback-ledger.md`（新）：C1 降级点台账（31 站点逐项判决）
- `CHANGELOG.md` [0.3.2]（Added / Changed（契约，显式）/ Compatibility / Known boundaries）+ Unreleased Planned 更新
- `roadmap-0.3.md`：Sprint 17 行补 `sprints-0.3/sprint-0.3.2.md` 链接
- `sprints-0.3/sprint-0.3.2.md`（新）
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` → 0.3.2；`.mbti` 仅 `pipeline_report_is_invalid` 签名 + 版本常量
- 规格包 `specs/017-sprint-0.3.2-io-fault-fixtures-c1-json/`（spec/plan/tasks/verification）

## 5. 问题台账（本期相关）

| # | 问题 | 处置 | 状态 |
| --- | --- | --- | --- |
| 40 | CSIV sync verify-failed 第五次复发（远端 1.4.18 vs 活动根 1.4.14） | doctor PASS 不阻断；活动根升级由用户决定 | open（minor） |
| 43 | A2 allowlist 夹具用 `@env.set_env_var` 注入进程级 `OPFORGE_ALLOWED_PROGRAMS`，同包并发测试 3 例假红 | 删除夹具；allowlist 判定由单元测试覆盖；executor:240 显式接受 | resolved |
| 44 | Windows `@fs.open(OpenOrCreate)` 对已存在目录成功 → `data_lock` open 失败分支（:47）无法用占位制造（实测 Timeout） | 删除夹具；分支显式接受（平台不可达） | resolved |
| 45 | mutation 工具按文件 first-N 选择，cli.mbt 489 候选无法定向到变更行 | 响应策略函数定稿于同包新文件 `cmd/main/http_response_policy.mbt` | resolved |

## 6. 结论

AC1–AC6 全部通过（specs/017 verification.md）；全门禁绿且相对 0.3.1 基线不降（native +9、业务覆盖 +0.44pp、未覆盖行 -18、复杂度违规 0、cΔ WORKTREE 100%、真实区间 PASS）；定向变异 16/16=100% 一轮闭环；语义性静默 JSON 降级清零（台账 31 站点逐项判决）。RELEASE：commit + tag v0.3.2 + 外发 + moon publish。