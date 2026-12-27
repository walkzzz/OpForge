# Sprint 21 实施计划

## 技术方案

1. **协议层（shared）**：
   - `RemoteTaskStatus` 增加 `Cancelled`，`is_terminal` 覆盖 `Succeeded | Failed | Cancelled`。
   - `RemoteTask` 增加可选字段 `lease_ms : Int32?`、`max_attempts : Int32?`、`lease_expires_at : Int64?`、`cancel_reason : String?`；保留 `RemoteTask::new(id, worker_id, kind, payload, now_ms)` 旧签名并填充 `Some(30000)` / `Some(3)`，其余 `None`。
   - 常量 `DEFAULT_REMOTE_TASK_LEASE_MS = 30000`、`REMOTE_TASK_LEASE_MS_MIN = 1`、`REMOTE_TASK_LEASE_MS_MAX = 3600000`、`DEFAULT_REMOTE_TASK_MAX_ATTEMPTS = 3`、`REMOTE_TASK_MAX_ATTEMPTS_MIN = 1`、`REMOTE_TASK_MAX_ATTEMPTS_MAX = 100`。
   - `RemoteTaskRequest` 增加可选 `lease_ms` / `max_attempts`；新增 `RemoteTaskRenewal{worker_id}`、`RemoteTaskCancelRequest{reason?}`、`RemoteTaskReclaimResult{reclaimed, requeued, failed}` 及构造器。
2. **存储层（runtime）**：
   - 校验拆分：身份/基础字段、租约配置、按状态分派的 outcome 校验（每个函数保持低复杂度）。
   - `create_remote_task` 解析默认值并校验范围；`claim_remote_task` 在锁内先调用扫描回收再领取，领取时写 `lease_expires_at`；无待领取但发生回收时先持久化回收结果再返回 `404`。
   - 新增 `reclaim_expired_remote_tasks(data_dir, now_ms)`：排序后扫描、更新、必要时原子保存，返回 `RemoteTaskReclaimResult`。
   - 新增 `renew_remote_task(data_dir, id, renewal, now_ms)` 与 `cancel_remote_task(data_dir, id, request, now_ms)`；均走 `with_data_lock` 锁内 RMW。
   - `complete_remote_task` / `fail_remote_task` 检查租约是否过期并清理租约字段。
   - 统一过期判定 `now_ms > lease_expires_at`；旧任务缺省 `lease_ms` 用默认值、缺省 `max_attempts` 按 1。
3. **API 层（backend）**：
   - `router.mbt`：`Route` 增加 `ReclaimRemoteTasks`、`RenewRemoteTask(id)`、`CancelRemoteTask(id)`；`/remote-tasks/reclaim` 的 POST 与 `/remote-tasks/{id}` 的 GET 按方法共存；`is_known_path` 补 `cancel`/`renew`。
   - `remote_task_api.mbt`：新增两个 body 解码器与三个 handler；`ReclaimRemoteTasks` 忽略请求体。
   - `app.mbt`：分派新路由。
4. **端到端与参考 Worker**：`scripts/e2e.sh` 新增场景，通过 Python 标准库直接调用 HTTP 端点验证租约重试、耗尽失败、续租后完成、Pending/Running 取消与错误分支；参考 Worker 无需改动即可消费新增可选字段。

## 风险与缓解

- **时间敏感测试**：runtime 测试通过显式 `now_ms` 完全确定性；backend/e2e 使用 `@async.now()`，采用短租约（如 50–200 ms）+ 充足睡眠，避免依赖过紧时序。
- **复杂度阈值（≤15）**：outcome 校验、回收扫描、过期判定拆小函数；完成后运行 `moon run tools/quality --target native -- complexity` 核对。
- **向后兼容**：不改变 `RemoteTask::new` 签名与既有端点路径/响应结构；新增字段可选，旧 JSON 缺字段解码为 `None`，并在 shared 测试中钉住。
- **并发一致性**：回收与领取在同一锁内完成，避免「回收后未持久化就领取」丢更新；回收端点与领取互斥。
- **覆盖率**：新增分支较多，测试覆盖每条状态转换、错误码与旧快照兼容分支。

## 测试策略

- shared：新枚举终态、默认字段、租约/取消/回收类型往返、旧任务 JSON 兼容、请求可选配置。
- runtime：配置校验、领取写入租约、续租成功/过期/错 Worker/非 Running、完成/失败过期冲突、回收重排/耗尽失败/无变化、claim 自动回收、取消各状态与错误、快照非法不变量。
- backend：新端点成功/错误、空 reclaim、取消/续租非法体、405/404、既有生命周期回归。
- e2e：真实进程 + HTTP 覆盖租约重试、耗尽失败、续租、Pending/Running 取消与 409。
- 全量门禁与定向变异：沿用 `moon check/test`、覆盖率门、复杂度、cΔ、e2e、变异脚本。