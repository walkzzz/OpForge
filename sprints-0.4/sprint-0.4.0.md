# Sprint 21（v0.4.0）：远程任务租约、超时回收与取消

- 规格包：`specs/021-sprint-0.4.0-remote-task-lease/`
- 档位：M（跨包 shared/runtime/backend 扩展任务生命周期；仅 additive 公开接口；可回滚；不改既有 `worker_id` 执行语义）
- 基线：v0.3.5（`073b2466f3e4d0ebe8080483861de5f268b195aa`，tag `v0.3.5`）
- 路线图：`roadmap-0.4.md`（Sprint 21；里程碑 M16 租约闭环）
- 收口日期：2026-12-27

## 交付

1. **协议模型扩展**（`shared/remote_worker.mbt`）：
   - `RemoteTaskStatus` 新增终态 `Cancelled`。
   - `RemoteTask` 新增可选字段 `lease_ms` / `max_attempts` / `lease_expires_at` / `cancel_reason`；`RemoteTask::new` 保留旧签名并默认 `lease_ms=30000`、`max_attempts=3`。
   - `RemoteTaskRequest` 新增可选 `lease_ms` / `max_attempts`；新增 `RemoteTaskRenewal{worker_id}`、`RemoteTaskCancelRequest{reason?}`、`RemoteTaskReclaimResult{reclaimed, requeued, failed}`（`new(reclaimed)` 计算计数）。
   - 新增常量 `DEFAULT_REMOTE_TASK_LEASE_MS=30000`、`REMOTE_TASK_LEASE_MS_MIN=1`、`REMOTE_TASK_LEASE_MS_MAX=3600000`、`DEFAULT_REMOTE_TASK_MAX_ATTEMPTS=3`、`REMOTE_TASK_MAX_ATTEMPTS_MIN=1`、`REMOTE_TASK_MAX_ATTEMPTS_MAX=100`。
   - 旧 0.3.5 快照缺可选字段解码为 `None`（旧 `Running` 无租约不过期，旧 `Pending` 缺 `max_attempts` 按 1）。
2. **队列状态机与持久化**（`runtime/remote_task_store.mbt`）：
   - `claim_remote_task` 锁内先自动回收过期 `Running`，再选最早 `Pending`；领取设置 `lease_expires_at = now_ms + effective_lease_ms`、`attempts += 1` 并清空结果/错误/取消原因；无待领取但发生回收仍先持久化再返回 404。
   - `renew_remote_task`：仅归属 Worker 对 `Running` 且未过期任务续租，延长 `lease_expires_at` 并更新 `updated_at`；过期/非 Running/Worker 不匹配 409。
   - `reclaim_expired_remote_tasks`：过期 `Running` 若 `attempts < effective_max_attempts` 回到 `Pending`（清租约/结果/错误），否则转 `Failed` 且 `error="remote task lease expired after <attempts> attempt(s)"`；未过期/`Pending`/终态不变。
   - `cancel_remote_task`：`Pending`/`Running` 取消为 `Cancelled`（清空 `result`/`error`/`lease_expires_at`，写入去空白 `cancel_reason`）；终态再取消 409，空白原因 400；取消后 complete/fail/claim 不再接受。
   - `complete`/`fail`/`renew` 过期判定 `now_ms > lease_expires_at` 返回 409；边界时刻仍有效。
   - 全部入口保持 `with_data_lock` 锁内 RMW + `.tmp+rename` 原子写 + `.corrupt` 备份；校验拆分为多个 helper 并将过期回收 helper 抽离，复杂度 ≤ 15。
3. **HTTP 端点与路由**（`backend/remote_task_api.mbt`、`backend/router.mbt`、`backend/app.mbt`）：
   - 新增 `POST /api/v1/remote-tasks/reclaim`（忽略请求体，200 `RemoteTaskReclaimResult`）；
   - `POST /api/v1/remote-tasks/{id}/renew`（`RemoteTaskRenewal`）；
   - `POST /api/v1/remote-tasks/{id}/cancel`（`RemoteTaskCancelRequest`，可为 `{}`）；
   - 新 `Route::ReclaimRemoteTasks`、`Route::RenewRemoteTask(String)`、`Route::CancelRemoteTask(String)`；`resolve_remote_task_action_route` 按 `(method, action)` 分发；`is_known_path` 增补 renew/cancel，方法不允许返回 405。
4. **e2e**（`scripts/e2e.sh` 新场景「remote task leases and cancel (0.4.0)」）：
   - 租约过期后 complete/renew 409 → 回收重排 → 二次领取完成（attempts=2）；
   - `max_attempts=1` 租约耗尽转为 Failed（`remote task lease expired after 1 attempt(s)`）；
   - 续租后 complete 成功；
   - Pending/Running 取消与终态再取消 409；
   - 既有 0.3.5 回环场景保持通过，整条 e2e `e2e completed successfully`。
5. **文档与版本**：`docs/remote-worker-protocol.md` 重写为 v0.4.0；`roadmap-0.4.md`、`docs/api.md` §8、`docs/workers.md` §9、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md` [0.4.0]、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`（新增 0.4.0 条目、覆盖 0.1.0–0.4.0 共 23 条、§6.2 受控修订）同步；版本三处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）升至 `0.4.0`；`cmd/main/main_wbtest.mbt` 版本前缀调整为 `opforge 0.4.`；`moon info && moon fmt` 完成，`.mbti` diff 全部 additive。

## 验证（详见 specs/021 verification.md）

- `moon check --deny-warn --target all` exit 0；native **409/409**（基线 396，+13：shared +2、runtime +8、backend +3）；wasm 144/144（+2）；wasm-gc 144/144（+2）；js 146/146（+2）
- 业务覆盖 **5773/6705 = 86.10%**（基线 5537/6452 = 85.82%，+0.28pp；floor 80% PASS）；全仓 6489/7421
- 复杂度 60 文件/837 函数，max=15（runtime/executor.mbt:204），违规 **0**
- cΔ：self-test PASS；WORKTREE **93.30%**（209/224，6 变更文件）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（含新租约/回收/取消场景与既有 0.3.5 回环场景）；`.mbti` 仅 additive
- 定向变异 `shared/remote_worker.mbt`：抽样前 6 个常量候选（6/13）全部 KILLED，6/6 = 100%（0 存活/错误；定向抽样，记录于 verification）

## 已知边界

- 无鉴权/TLS/多租户/配额：仅限受信 `127.0.0.1` 回环验证，不得暴露公网。
- 无真实远程执行：参考 Worker 仅实现 `echo`，不加载流水线执行引擎；流水线步骤级远程调度与心跳驱动的后台自动重派推迟。
- 过期回收为显式 `POST /api/v1/remote-tasks/reclaim` 或任意 `claim` 触发，无后台定时扫描。
- 显式 `fail` 回报不自动重试；自动重排仅针对租约过期且 `attempts < max_attempts`。
- `remote-tasks.json` 保持 `schema_version="1.0"`；回退到 0.3.5 前需归档含 `Cancelled` 或新字段语义的数据。
- 既有 `worker_id` 运行提交语义不变：`POST /api/v1/runs` 带 `worker_id` 仍为准入 + 归属记录 + 本地执行。