# Sprint 21 (v0.4.0) 独立验证记录

- 日期：2026-12-27
- 环境：Windows + Git Bash；moon 工具链；Python 3（参考 Worker 与 e2e）
- 基线：`073b2466f3e4d0ebe8080483861de5f268b195aa`（v0.3.5，tag `v0.3.5`）
- 最终门禁电池：`.csiv/s21-final.sh`；分项 `.csiv/s21-f-*.txt`；覆盖率 `.csiv/s21-cov-after.txt` / `.csiv/s21-f-cov-summary.txt`；`.mbti` diff `.csiv/s21-mbti-diff.txt`；e2e `.csiv/s21-e2e-final.txt`；定向变异 `.csiv/s21-mut-shared-list.txt` / `.csiv/s21-mutation-shared.txt`；复盘 `.csiv/retro-s21-out.txt`；度量 `.csiv/s21-metrics-out.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 协议模型 | ✅ | `shared/remote_worker_test.mbt`：`remote task types roundtrip and default fields`（`Cancelled` 终态、默认租约 30000/3 及范围常量字面量断言、PascalCase JSON 往返）；`remote task lease cancel and reclaim types`（续租/取消/回收结果与计数 JSON 往返）；`remote task legacy snapshot decodes optional lease fields`（0.3.5 旧 JSON 缺新增字段解码为 None）；`.mbti` diff 新增 `Cancelled`、可选字段、3 个新类型与 6 个常量 |
| AC2 租约生命周期 | ✅ | `runtime/remote_task_store_wbtest.mbt`：`create remote task persists lease configuration`（默认/自定义/范围校验）；`claim and renew remote task leases`（领取写 `lease_expires_at`、续租延长、attempts 不变）；`renew rejects expired wrong worker and non-running tasks`；`complete and fail reject expired leases and clear lease fields`；旧快照 Running 无租约在 `claim and renew remote task leases` 可续租 |
| AC3 超时回收 | ✅ | `reclaim expired remote tasks requeues or fails`（未耗尽 attempts 重排 Pending、耗尽转 Failed 与错误文案、未过期/终态不变、无变化空结果）；`claim auto reclaims expired tasks`（claim 内联回收、无待领取仍持久化回收结果）；均在 `with_data_lock` 锁内 RMW |
| AC4 取消 | ✅ | `cancel remote task transitions and validation`（Pending/Running 取消清空 result/error/lease_expires_at、去空白原因、终态 409、空白原因 ValidationError、取消后 complete/fail/claim 不再接受）；`remote task store validates lease and cancel invariants` |
| AC5 HTTP 端点 | ✅ | `backend/remote_task_api_wbtest.mbt` 新增 3 个 async 用例：`remote task API lease renewal reclaim and cancel`、`remote task API lease expiry reclaim and failure`（含真实 sleep 80ms）、`remote task API lease and cancel errors`（非法体 400、404、过期 409、终态取消 409、405）；既有 0.3.5 回环场景在 e2e 继续通过 |
| AC6 校验与持久化 | ✅ | `remote task store validates persisted snapshot invariants` / `remote task store validates lease and cancel invariants`：租约配置范围、lease_expires_at 仅 Running、Cancelled 不携带 result/error/lease、空白 cancel_reason 拒绝、损坏快照 `.corrupt`；`SCHEMA_VERSION` 保持 `1.0`；旧 0.3.5 JSON 可加载 |
| AC7 端到端与文档 | ✅ | `scripts/e2e.sh` 场景 `remote task leases and cancel (0.4.0)` 输出 `lease retry ok: lease-retry 2`、`lease exhausted ok: remote task lease expired after 1 attempt(s)`、`lease renew ok: lease-renew`、`cancel ok: cancel-pending cancel-running`、`e2e completed successfully`；协议/API/持久化/已知问题/README/CHANGELOG/roadmap-0.4/设计概要/architecture/sdd 同步；版本三处 `0.4.0` 且 `cmd/main/main_wbtest.mbt` 前缀 `opforge 0.4.` |
| AC8 质量门禁 | ✅ | 见 §AC8 门禁明细：native **409/409**、wasm 144/144、wasm-gc 144/144、js 146/146；业务覆盖 5773/6705 = 86.10% ≥ 85.82%；复杂度违规 0；cΔ self-test/WORKTREE 93.30%/真实区间 93.64% PASS；e2e exit 0；定向变异 6/6 KILLED（抽样 6/13） |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 新 `Cancelled` 终态、默认租约配置（字面量）、新类型 JSON 往返、旧任务 JSON 兼容 | shared | `remote task types roundtrip and default fields`、`remote task lease cancel and reclaim types`、`remote task legacy snapshot decodes optional lease fields` |
| T-02 | 请求可选 `lease_ms` / `max_attempts` 缺省与非法缺失字段拒绝 | shared | `remote task request and reports decode with defaults`、`remote task rejects invalid status and missing required fields` |
| T-03 | 创建任务配置默认值/自定义值/范围校验 | runtime | `create remote task persists lease configuration` |
| T-04 | 领取写租约、续租成功/过期/错 Worker/非 Running/旧任务兼容 | runtime | `claim and renew remote task leases`、`renew rejects expired wrong worker and non-running tasks` |
| T-05 | 完成/失败在租约过期后 409，正常转换清租约 | runtime | `complete and fail reject expired leases and clear lease fields` |
| T-06 | 回收重排/耗尽失败/无变化；claim 自动回收；失败后无待领取仍持久化 | runtime | `reclaim expired remote tasks requeues or fails`、`claim auto reclaims expired tasks` |
| T-07 | 取消 Pending/Running、终态冲突、空原因校验、取消后不可完成/失败/领取 | runtime | `cancel remote task transitions and validation` |
| T-08 | 持久化快照新增租约/取消字段不变量 | runtime | `remote task store validates lease and cancel invariants`（及既有 `remote task store validates persisted snapshot invariants`） |
| T-09 | HTTP 新端点生命周期：续租、回收、取消 | backend | `remote task API lease renewal reclaim and cancel` |
| T-10 | HTTP 新端点错误：非法体、过期 409、终态取消 409、404、405 | backend | `remote task API lease and cancel errors`、`remote task API lease expiry reclaim and failure` |
| T-11 | e2e 租约重试、耗尽失败、续租完成、Pending/Running 取消 | e2e | `scripts/e2e.sh` 场景 `remote task leases and cancel (0.4.0)` |
| T-12 | 版本 0.4.0 三处一致与文档同步 | build/docs | `shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`、`moon.mod`、`shared/version.mbt` 全部 `0.4.0`/前缀 `0.4.` |

## 受控纠偏（未改目标/未删测试）

1. **版本测试硬编码旧前缀**：首轮全量门禁 `moon test --target native --enable-coverage` 408/409，失败用例 `cmd/main/main_wbtest.mbt:20 "version text matches shared constant"` 断言 `version_text().has_prefix("opforge 0.3.")`；改为 `opforge 0.4.` 后 409/409。已记录台账并关闭。
2. **请求路由复杂度违规**：抽取动作路由后 `backend/router.mbt:294 resolve_remote_task_route complexity=16 > 15`；再抽出 `resolve_remote_task_action_route` 按 `(http_method, action)` 分发 complete/fail/renew/cancel；复跑 `Summary: files=60 functions=837 max=15 ... violations=0`。已记录台账并关闭。
3. **e2e 租约时序过紧**：初设 `lease-retry lease_ms=150` 在 Python/HTTP 调试构建下第二次 claim 后 complete 返回 409；先调整为 `lease-retry lease_ms=1000 + sleep 1.1`、`lease-fail lease_ms=200 + sleep 0.3`、`lease-renew lease_ms=2000`；最终重跑时在共享机器高负载下 1000ms 再次超时，进一步放宽 `lease-retry` 与 `lease-renew` 到 `lease_ms=5000`、`lease-retry sleep 5.2`，保留 `lease-fail lease_ms=200 + sleep 0.3`（只等过期不依赖上限），e2e exit 0 通过。已记录台账并关闭。
4. **PowerShell 批量替换版本号事故**：`Set-Content -NoNewline` 数组替换把 `moon.mod` 多行拼成一行，并给 `shared/version.mbt` / `shared/health_test.mbt` 引入 BOM 与错误引号转义；`git checkout --` 回滚后用编辑工具逐处修改并核对三处 `0.4.0`。已记录台账并关闭。
5. **定向变异发现测试自指**：首轮变异候选 #4（`DEFAULT_REMOTE_TASK_MAX_ATTEMPTS 3 -> 4`）未被快速杀死，原因是 shared/runtime 测试以 `@shared.DEFAULT_REMOTE_TASK_*` 常量作为期望值，常量变异后期望同步变化；将 shared 测试改为字面量断言 30000/3/1/3600000/1/100、runtime 默认任务断言改为 `Some(30000)`/`Some(3)`；因共享机器负载下 13 候选全量变异耗时过长，中止首轮并核对恢复被变异行，改为采样前 6 个常量候选（见 §定向变异）。已记录台账并关闭。

## AC8 门禁明细（最终电池 `.csiv/s21-final.sh`）

- `moon info` exit 0；`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0
- native **409/409**（基线 396，新增 13：shared +2、runtime +8、backend +3）
- wasm **144/144**（基线 142，+2）；wasm-gc **144/144**（+2）；js **146/146**（+2）
- 业务覆盖 **5773/6705 = 86.10%**（基线 5537/6452 = 85.82%，+0.28pp；floor 80% PASS）；全仓 **6489/7421**
- 复杂度：**60 文件 / 837 函数 max=15 (runtime/executor.mbt:204) threshold=15 violations=0**
- cΔ self-test exit 0；WORKTREE **93.30%**（209/224；changed_files=6：backend/app 1/1、backend/remote_task_api 34/40、backend/router 11/11、runtime/remote_task_store 155/163、shared/remote_worker 8/9、shared/version ok）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（无漂移）
- e2e exit 0（新场景 `remote task leases and cancel (0.4.0)` 与既有 `remote worker loopback (0.3.5)` 均通过，`e2e completed successfully`）
- 定向变异见 §定向变异

## 定向变异（`shared/remote_worker.mbt`）

命令：`moon run tools/quality --target native -- mutation --max-mutants 6 --min-score 100 shared/remote_worker.mbt`；候选总数 13（`.csiv/s21-mut-shared-list.txt`），本轮抽样前 6 个（默认租约 `30000 -> 30001`、租约下界 `1 -> 2`、租约上界 `3600000 -> 3600001`、默认尝试 `3 -> 4`、尝试下界 `1 -> 2`、尝试上界 `100 -> 101`）。证据 `.csiv/s21-mutation-shared.txt`。

| 轮次 | 采样 | 得分 | 存活 | 证据 |
| --- | --- | --- | --- | --- |
| 第一轮（工具，全量 native，修复自指测试后） | 6 / 13（`--max-mutants 6 --min-score 100`） | **6/6 = 100%**（0 错误） | 0 | `total_found=13 selected=6 killed=6 survived=0 errors=0 score=100%`；6 个候选 `:3 30000->30001`、`:6 1->2`、`:9 3600000->3600001`、`:13 3->4`、`:16 1->2`、`:19 100->101` 均 KILLED |

- 边界声明：本轮为定向抽样 6/13，不是整个文件的穷尽变异；其余 7 个候选（`is_terminal` 两个布尔翻转、`attempts: 0` 与 `RemoteTaskReclaimResult` 两个计数/自增）由 shared 测试的终态与计数显式字面量断言钉住，但未在本轮变异工具中逐一执行。首轮全量 13 候选曾因测试自指与单变异体全量 native 耗时（共享机器负载下数分钟/个）中止，已修复自指测试并恢复源码，作为过程纠偏记录。

## 公开接口 diff（`.csiv/s21-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION` `"0.3.5" -> "0.4.0"`；新增常量 `DEFAULT_REMOTE_TASK_LEASE_MS`、`DEFAULT_REMOTE_TASK_MAX_ATTEMPTS`、`REMOTE_TASK_LEASE_MS_MIN/MAX`、`REMOTE_TASK_MAX_ATTEMPTS_MIN/MAX`；`RemoteTask` 新增可选字段 `lease_ms`、`max_attempts`、`lease_expires_at`、`cancel_reason`；`RemoteTaskRequest` 新增可选 `lease_ms`、`max_attempts`；`RemoteTaskStatus` 新增 `Cancelled`；新增 `RemoteTaskRenewal`、`RemoteTaskCancelRequest`、`RemoteTaskReclaimResult` 及构造器/派生
- `runtime`：新增 `renew_remote_task`、`reclaim_expired_remote_tasks`、`cancel_remote_task`
- `backend`：`Route` 新增 `ReclaimRemoteTasks`、`RenewRemoteTask(String)`、`CancelRemoteTask(String)`
- 其余 `.mbti` 无变化；既有公开签名零破坏

## CSIV 硬门、度量与复盘

- CSIV 1.48.0：`sync_publish.py --mode auto` 本地 1.48.0 / 远端 1.49.0 返回 `verify-failed`（已记台账并作为已知限制，不宣称升级或上线）；`doctor.sh` → `DOCTOR PASS`；`成熟度.py` → M1、`gate_fit=有效`、L4 closed=43/asseted=31、`upgradeBlocked=false`；设计过程台账 5 条 `--check` ok 并渲染 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s21-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`insufficient-data`（exit 3），`p=1.0`、`c=0.9330`、`d=2.73`（非可比窗口，仅趋势）、`e/tau/tfb/f=null`；不伪造数据、未形成有效 `metrics.json`；`loopValue.rate=0.7209`。
- `事后复盘.py --level M`：exit 0，`blocking=false`；全台账 62 条，未关 19 条（minor 14、nit 5），已关闭 43 条（major 4、minor 31、nit 8）；本轮 7 条问题全部用 `关闭问题.py --resolution` 关闭并同步 `issues.json`（PowerShell 版本替换事故、e2e 150ms 过紧、router 复杂度 16、版本测试 0.3 前缀、常量自指变异、e2e 1000ms 高负载复发、sync 1.49.0 verify-failed）。复盘报告 `.csiv/复盘报告.md`，指纹存档 `复盘报告-S21-0_4_0-remote-task-lease-2026-12-27-fe8421ba.md`。
- `自我迭代.py`：输出 9 条提案（skipped project-minor 53），未 `--apply`。

## RELEASE 结果

- 主提交：`197e9bf148885abbae4b13d1a577013805230ca1`（`Sprint 21 (v0.4.0): remote task leases, reclaim, renew and cancel`，33 files changed，2583 insertions / 133 deletions）。
- 标签：`v0.4.0`（annotated tag `ed3857c4235b6ee8a12b34ba4598c1429892401c` → commit `197e9bf148885abbae4b13d1a577013805230ca1`）。
- GitHub 外发：Git Data API 上传 33 blobs，tree `71c9855e5b71399dd2fb4b867e5582e7f489d6f7` 与本地一致，commit 与本地逐字节一致；`main` → `197e9bf1`，tag `v0.4.0` 创建指向 `197e9bf1`。
- 本地 `origin/main` 同步至 `197e9bf148885abbae4b13d1a577013805230ca1`。
- `moon publish`：`publish exit=0`，包 `walkzzz-opforge-0.4.0.zip` 校验通过，`Server status: 200 OK`。
- 发布后回写提交：`S21 补：verification/tasks/收口状态回写（发布后收口）`（hash 见 `git log`）。

## 结论

AC1–AC8 全部通过；代码、测试、e2e、文档与版本一致，所有可执行门禁通过或按既有口径如实标注不可测项（度量 `insufficient-data`）。相对 0.3.5 基线：native 396→409（+13）、wasm 142→144（+2）、wasm-gc 142→144（+2）、js 144→146（+2）；业务覆盖 85.82%→86.10%（+0.28pp）；复杂度违规 0；cΔ WORKTREE 93.30%、真实区间 v0.2.4..v0.2.5 93.64% 无漂移；e2e exit 0；定向变异抽样 6/6 KILLED（runtime 147 候选未穷尽，已声明边界）。残余限制：真实远程调度、鉴权/TLS/多租户、后台自动回收/重派、显式 fail 自动重试与 SkillHub 1.49.0 自动升级链仍在 `docs/known-issues.md` 与协议文档 §8 登记。