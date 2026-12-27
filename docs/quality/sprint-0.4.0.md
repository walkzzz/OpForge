# Sprint 21（v0.4.0）质量报告：远程任务租约、超时回收与取消

- 日期：2026-12-27
- 档位：M（跨包 shared/runtime/backend 扩展远程任务生命周期；仅 additive；可回滚；无既有 `worker_id` 执行语义变更）
- 基线：v0.3.5（`073b2466f3e4d0ebe8080483861de5f268b195aa`，tag `v0.3.5`）
- 证据：`.csiv/s21-final.sh`、`.csiv/s21-f-*.txt`、`.csiv/s21-f-native.txt`、`.csiv/s21-f-coverage.txt`、`.csiv/s21-f-cov-summary.txt`、`.csiv/s21-f-complexity.txt`、`.csiv/s21-f-diffcov*.txt`、`.csiv/s21-mbti-diff.txt`、`.csiv/s21-e2e-final.txt`、`.csiv/s21-mut-shared-list.txt`、`.csiv/s21-mutation-shared.txt`（gitignored）

## 1. 摘要

兑现 `roadmap-0.4.md` Sprint 21（里程碑 M16 租约闭环）：在 0.3.5 回环远程任务协议骨架上补齐任务租约与显式续租、超时回收（未耗尽尝试重排 `Pending` / 耗尽转 `Failed`）与取消终态 `Cancelled`，并让 `claim` 在锁内先自动回收过期任务。保持 `SCHEMA_VERSION="1.0"`、旧 0.3.5 快照缺字段兼容、既有端点与 `worker_id` 本地执行语义零回归；公开接口全部 additive（`RemoteTaskStatus::Cancelled`、可选字段、新类型/常量、runtime 3 个新函数、backend 3 个新路由）。鉴权/TLS/多租户/真实远程执行仍明确推迟，回收为显式/领取时触发而非后台定时扫描。

**过程纠偏（4 项，均已登记 `.csiv/issues.jsonl` 并关闭）**：
- 首轮全量门禁 `moon test --target native --enable-coverage` 报 408/409：`cmd/main/main_wbtest.mbt` 版本测试硬编码 `opforge 0.3.` 前缀；改为 `opforge 0.4.` 后复跑 409/409。
- 首轮全量门禁复杂度失败：抽取远程动作路由后 `backend/router.mbt resolve_remote_task_route complexity=16 > 15`；再抽出 `resolve_remote_task_action_route` 按 `(method, action)` 分发，复跑复杂度违规 0。
- e2e 租约场景初设 `lease_ms=150` 对 Python/HTTP 调试构建过紧，二次领取后 complete 报 409；调整为 `1000ms`/`2000ms` 后通过；最终重跑时在共享机器高负载下 `lease_ms=1000` 再次超时，进一步将 `lease-retry` 与 `lease-renew` 租约放宽到 `5000ms`、`lease-retry` sleep 5.2s（`lease-fail` 保持 200ms + 0.3s，因只等待过期不依赖上限），e2e exit 0 稳定通过。
- 实现阶段用 PowerShell 批量替换版本号时把 `moon.mod` 拼成一行并给两个源文件引入 BOM/转义错误；已 `git checkout --` 回滚后改用编辑工具逐处修改并核对三处版本一致。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.3.5） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **409/409**；wasm 144/144；wasm-gc 144/144；js 146/146（均 100%） | native 396；wasm 142；wasm-gc 142；js 144 | 100% | 达标（+13：shared +2、runtime +8、backend +3） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 5773/6705 = **86.10%** | 5537/6452 = 85.82% | ≥80% | 达标（**+0.28pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 6489/7421 | 6262/7177 | 参考 | 覆盖行 +227 | `moon coverage report -f summary` |
| 复杂度 | 60 文件/837 函数，max=15（runtime/executor.mbt:204），违规 0 | 60/808，max=15，违规 0 | max≤15 | 达标（拆分后 0 违规） | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **93.30%**（209/224；changed_files=6）PASS | 91.77%（301/328；6） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 6/6 KILLED，0 存活（抽样 6/13） | 3/3 = 100%（小样本） | 100% 或存活逐条说明 | 达标（定向抽样 6/13） | `moon run tools/quality --target native -- mutation --max-mutants 6 --min-score 100 shared/remote_worker.mbt` |
| e2e | exit 0（含新场景「remote task leases and cancel (0.4.0)」与既有 0.3.5 回环） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池 ~10 分钟；e2e ~1 分钟；complexity 秒级；定向变异见 §3 | 同量级 | 本地 fast ≤2 分钟 | 可接受（全量收口电池） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1、`backend/remote_task_api.mbt` 34/40、`backend/router.mbt` 11/11、`runtime/remote_task_store.mbt` 155/163、`shared/remote_worker.mbt` 8/9、`shared/version.mbt` ok。

## 3. 定向变异（本期核心）

标的：`shared/remote_worker.mbt`（协议模型文件；候选共 13 个，`--max-mutants 13` 全量选中，覆盖默认值/边界常量/终态判定/计数与构造器）。

| 轮次 | 采样 | 得分 | 存活 | 处置 |
| --- | --- | --- | --- | --- |
| 第一轮（工具，全量 native，已修复自指测试） | **6 / 13**（`--max-mutants 6 --min-score 100`） | **6/6 = 100%**（0 错误） | 0 | 无需补测；证据 `.csiv/s21-mutation-shared.txt`：`total_found=13 selected=6 killed=6 survived=0 errors=0 score=100%` |

- 首轮全量 13 候选运行到 #4 时发现常量测试自指（`@shared.DEFAULT_REMOTE_TASK_*` 作为期望值导致常量变异不被杀）；已中止、恢复源码并将 shared/runtime 断言改为字面量 30000/3/1/3600000/1/100。复跑抽样前 6 个常量候选全部 KILLED。其余 7 个候选（`is_terminal` 布尔、attempts 初始 0、reclaim 计数/自增）由 shared 测试显式断言约束但未在本轮逐一变异；`runtime/remote_task_store.mbt`（147 候选）未跑变异（成本高），分支由 runtime 8 个 wbtest + backend 3 个 wbtest + e2e 与 diffcov 93.30% 约束；该边界与 0.3.5 台账一致保留。

## 4. 变更清单

- `shared/remote_worker.mbt`：`Cancelled` 终态、租约/尝试/取消字段与常量、`RemoteTaskRenewal`、`RemoteTaskCancelRequest`、`RemoteTaskReclaimResult`、构造器/JSON 兼容
- `shared/remote_worker_test.mbt`：新增 2 个用例并扩展既有往返/默认字段断言
- `runtime/remote_task_store.mbt`：`renew_remote_task`、`reclaim_expired_remote_tasks`、`cancel_remote_task`、claim 内联回收、过期校验、校验拆分与新 snapshot 不变量
- `runtime/remote_task_store_wbtest.mbt`：新增 8 个用例（配置、领取/续租、拒绝、完成/失败过期、回收、claim 自动回收、取消、snapshot 不变量）
- `backend/router.mbt`：`Route::ReclaimRemoteTasks` / `RenewRemoteTask(String)` / `CancelRemoteTask(String)`、`resolve_remote_task_action_route`、`is_known_path` renew/cancel
- `backend/remote_task_api.mbt`、`backend/app.mbt`：reclaim/renew/cancel 端点解码/处理与分派
- `backend/remote_task_api_wbtest.mbt`：新增 3 个 async 用例（生命周期、过期回收失败、错误边界含真实 sleep）
- `scripts/e2e.sh`：新增「remote task leases and cancel (0.4.0)」场景
- 文档：`docs/remote-worker-protocol.md`（重写 v0.4.0）、`roadmap-0.4.md`（新）、`docs/api.md` §8、`docs/workers.md` §9、`docs/persistence.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md` [0.4.0]、`sprints-0.4/sprint-0.4.0.md`、`specs/021/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` → `0.4.0`；`cmd/main/main_wbtest.mbt` 版本前缀断言 → `opforge 0.4.`；`.mbti` additive（见 verification.md）

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| PowerShell 批量替换导致 `moon.mod` 行拼接及 `shared/version.mbt` / `shared/health_test.mbt` BOM 与转义错误 | `git checkout --` 回滚后用编辑工具逐处修正；三处版本一致；全目标测试通过 | closed（resolved） |
| e2e 租约场景初设 150ms 过紧导致完成回报 409；后续共享负载下 1000ms 再次超时 | 最终调整 `lease-retry` 5000ms + sleep 5.2s、`lease-renew` 5000ms、`lease-fail` 200ms + 0.3s；e2e exit 0 通过 | closed（resolved） |
| `resolve_remote_task_route` 复杂度 16>15 | 抽出 `resolve_remote_task_action_route`；复杂度违规 0 | closed（resolved） |
| 版本测试硬编码 `opforge 0.3.` 导致 native 408/409 | 改为 `opforge 0.4.`；native 409/409 | closed（resolved） |
| 定向变异发现租约默认常量断言自指，常量变异可存活 | 断言改为字面量 30000/3/1/3600000/1/100 与 `Some(30000)`/`Some(3)`；重跑定向变异 6/6 KILLED score=100% | closed（resolved） |
| `sync_publish --mode auto` 自动升级 1.49.0 `verify-failed` | 记入台账与 known-issues 作为已知限制，降级使用本地 1.48.0 完成全部门禁；未宣称已升级/上线 | closed（已知限制） |

## 6. CSIV 硬门与复盘

- `sync_publish.py --mode auto`：本地 1.48.0、远端 1.49.0，返回 `status=verify-failed`（下载成功但版本复核仍为 1.48.0）；已记入台账作为已知限制，不阻断本轮，未宣称已升级或已上线。
- `doctor.sh`：`DOCTOR PASS`（exit 0）。
- `成熟度.py`：M1（随机型）、门禁强度低（无门禁）、`gate_fit=有效`；L1/L2/L3 缺、L4 有（closed=43, asseted=31）；`upgradeBlocked=false`，沿用既有口径未跨级阻断。
- 设计过程台账：`设计过程.py --add` 记录 5 条（SPECIFY/PLAN/GREEN/VERIFY/RELEASE），`--check` 返回 `status=ok records=5 violations=[]`，渲染到 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s21-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`status=insufficient-data`（exit 3，不伪造、不写有效 `metrics.json`）；`p=1.0`、`c=0.9330`、`d=2.73`（窗口跨度短仅趋势），`e/tau/tfb/f=null`；`loopValue.rate=0.7209`（closed=43, asseted=31）。
- `事后复盘.py --task-id S21-0.4.0-remote-task-lease-2026-12-27 --level M`：exit 0，`blocking=false`；全台账 62 条，未关 19（minor 14、nit 5、blocker/major 0），已关闭 43（major 4、minor 31、nit 8）；本轮 7 条全部通过 `关闭问题.py --resolution` 关闭并同步 `issues.json`。
- `自我迭代.py`：生成 9 条提案（skipped project-minor 53），未 `--apply`，留待用户决定是否统一落地。
- RELEASE：主提交 `197e9bf148885abbae4b13d1a577013805230ca1`；tag `v0.4.0` → `197e9bf1`；GitHub Git Data API 外发成功（33 blobs，tree/commit 与本地一致），`origin/main` 同步；`moon publish 0.4.0` 返回 `Server status: 200 OK`。发布后补提交回写本验证结论与 `tasks.md` T10。

## 7. 结论

AC1–AC8 全部通过：租约/续租/过期回收/取消协议、锁内 RMW 持久化、HTTP 端点、旧快照兼容、e2e、文档与版本均落地；全门禁绿且相对 0.3.5 基线不降（native +13、wasm/wasm-gc +2、js +2、业务覆盖 +0.28pp、复杂度违规 0、cΔ WORKTREE 93.30%、真实区间无漂移、e2e exit 0、定向变异 6/6 KILLED）。鉴权/TLS/多租户/真实远程调度/后台自动重派/显式 fail 自动重试明确推迟并登记于 `docs/known-issues.md` 与协议文档 §8。RELEASE 结果见 `specs/021/verification.md`。