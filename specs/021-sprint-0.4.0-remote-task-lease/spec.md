# Sprint 21 — 远程任务租约、超时回收与取消（0.4.0）

## 目标

在 0.3.5 远程 Worker 协议骨架上补齐「Worker 领取后崩溃/失联」与「任务撤销」的受控闭环，同时保持既有 0.3.5 端点、数据与 `worker_id` 本地执行语义兼容：

1. 为 `Running` 任务引入有期限租约（`lease_expires_at`）与显式续租端点。
2. 提供超时回收：过期 `Running` 任务在 `max_attempts` 未耗尽时重新进入 `Pending`，耗尽时转为 `Failed`。
3. 提供取消端点：`Pending` / `Running` 任务可转为终态 `Cancelled`，并记录可选原因。
4. 所有新增状态写入继续经 `runtime.with_data_lock` 跨进程数据锁与原子替换；保持 `SCHEMA_VERSION = "1.0"`，新增字段均为可选且缺省可解码旧快照。
5. 鉴权、TLS、多租户、真实跨主机调度与流水线步骤远程调度仍明确推迟。

## 范围

- `shared/remote_worker.mbt`：扩展 `RemoteTaskStatus`（新增 `Cancelled`）、`RemoteTask`（新增可选 `lease_ms` / `max_attempts` / `lease_expires_at` / `cancel_reason`）；新增 `RemoteTaskRenewal`、`RemoteTaskCancelRequest`、`RemoteTaskReclaimResult` 与默认租约/重试常量；扩展 `RemoteTaskRequest` 可选的 `lease_ms` / `max_attempts`。
- `runtime/remote_task_store.mbt`：校验新增字段与状态不变量；`claim` 设置租约；新增 `renew_remote_task`、`cancel_remote_task`、`reclaim_expired_remote_tasks`；`claim` 内自动回收过期任务；`complete` / `fail` 拒绝过期租约并清理租约字段。
- `backend/router.mbt`、`backend/app.mbt`、`backend/remote_task_api.mbt`：新增 `POST /api/v1/remote-tasks/reclaim`、`POST /api/v1/remote-tasks/{id}/renew`、`POST /api/v1/remote-tasks/{id}/cancel`。
- 测试：`shared/remote_worker_test.mbt`、`runtime/remote_task_store_wbtest.mbt`、`backend/remote_task_api_wbtest.mbt`；`scripts/e2e.sh` 新增 0.4.0 场景；参考 Worker 保持可用。
- 文档与版本：`docs/remote-worker-protocol.md`、`docs/api.md`、`docs/persistence.md`、`docs/known-issues.md`、`roadmap-0.4.md`、`README.mbt.md`、`CHANGELOG.md`、`docs/design-process-overview.md`、`sprints-0.4/sprint-0.4.0.md`、`docs/quality/sprint-0.4.0.md`；版本三处升至 `0.4.0`。

## 非目标

- 鉴权、授权、TLS、多租户、配额、跨主机服务发现。
- 流水线步骤级远程调度与真实远程执行引擎。
- Worker 主动轮询取消状态或服务端推送取消；`Cancelled` 通过后续 `complete` / `fail` 返回 `409` 体现。
- 对显式 `fail` 回报自动重试（显式业务失败仍为终态；自动重试仅针对租约过期）。
- 变更既有 `worker_id` 在 `POST /api/v1/runs` 中的本地执行/准入语义。
- 新增 CLI/MCP 命令；不改变既有响应结构（仅新增可选字段/新端点）。

## 状态机与语义

```
Pending --claim--> Running --complete--> Succeeded
   |                  |------fail------> Failed
   |                  |--lease expiry--> Pending（attempts < max_attempts）或 Failed（耗尽）
   |                  |--cancel--------> Cancelled
   +--cancel---------------------------> Cancelled
```

- `Cancelled` 为终态；所有终态（`Succeeded` / `Failed` / `Cancelled`）不可再次转换。
- 新建任务默认 `lease_ms = 30000`、`max_attempts = 3`；请求可分别覆盖，合法范围 `lease_ms ∈ [1, 3600000]`、`max_attempts ∈ [1, 100]`。
- 0.3.5 旧快照缺少新增可选字段时解码为 `None`：旧 `Running` 任务无租约（不自动过期），旧 `Pending` 任务领取时使用默认 `lease_ms`，`max_attempts` 缺省按 1 处理以保持旧任务不自动重派。
- `claim` 成功时：`status = Running`、`attempts += 1`、`updated_at = now_ms`、`lease_expires_at = now_ms + effective_lease_ms`、清空 `result/error/cancel_reason`。
- `renew` 仅接受目标 Worker 对 `Running` 任务的续租：未过期（`now_ms <= lease_expires_at`）时把 `lease_expires_at` 设为 `now_ms + effective_lease_ms` 并更新 `updated_at`；过期、非 `Running` 或 Worker 不匹配返回 `409`；旧 `Running` 无租约任务可续租并写入新租约。
- 租约过期判定为 `now_ms > lease_expires_at`（边界时刻仍有效）。过期后 `complete` / `fail` / `renew` 返回 `409`；`cancel` 仍允许将任务取消。
- 回收（`reclaim` 端点或 `claim` 内部自动执行）：按任务队列顺序扫描过期 `Running` 任务；若 `attempts < effective_max_attempts` 则回到 `Pending`（清租约、`updated_at = now_ms`），否则转为 `Failed`，`error = "remote task lease expired after <attempts> attempt(s)"`。回收结果返回受影响任务、`requeued` 与 `failed` 计数。
- `cancel` 请求体 `RemoteTaskCancelRequest{reason?}`：`reason` 若提供则去空白后不得为空；成功转为 `Cancelled`，清空 `result/error/lease_expires_at`，写入 `cancel_reason`（去空白）。终态任务再取消返回 `409`。
- 错误码：非法 JSON `400 INVALID_JSON`；字段/配置非法 `400 VALIDATION_ERROR`；未知任务/无待领取 `404 NOT_FOUND`；状态冲突、Worker 不匹配、租约过期、离线 Worker `409 CONFLICT`。

## HTTP 端点（新增）

| 方法与路径 | 请求体 | 成功 | 主要错误 |
| --- | --- | --- | --- |
| `POST /api/v1/remote-tasks/reclaim` | 忽略（可为空） | `200` + `RemoteTaskReclaimResult` | 损坏快照 `500` |
| `POST /api/v1/remote-tasks/{id}/renew` | `RemoteTaskRenewal{worker_id}` | `200` + `RemoteTask` | `400` 非法体；`404` 未知任务；`409` 非 Running/Worker 不匹配/租约过期 |
| `POST /api/v1/remote-tasks/{id}/cancel` | `RemoteTaskCancelRequest{reason?}` | `200` + `RemoteTask` | `400` 非法体/空原因；`404` 未知任务；`409` 终态任务 |

`GET` 等方法对上述子路径返回 `405 METHOD_NOT_ALLOWED`；`POST /api/v1/remote-tasks` 投递请求新增可选 `lease_ms` / `max_attempts`，返回的 `RemoteTask` 携带相应可选字段。

## 验收标准

- **AC1 协议模型**：`RemoteTaskStatus` 含 `Cancelled` 且 `is_terminal` 为真；`RemoteTask::new` 保留旧签名并填充默认租约配置；新增类型/常量 JSON 往返稳定；0.3.5 旧任务 JSON（缺新增字段）可解码。
- **AC2 租约生命周期**：`claim` 设置 `lease_expires_at`；`renew` 延长租约并校验 Worker/状态/过期；`complete` / `fail` 清租约且过期后 `409`；旧快照 `Running` 无租约兼容。
- **AC3 超时回收**：`reclaim_expired_remote_tasks` 将未耗尽尝试的过期任务重排为 `Pending`（下一次 `claim` `attempts=2`），耗尽任务转 `Failed`；未过期/`Pending`/终态任务不变；`claim` 内部自动回收；全部在数据锁内完成并原子持久化。
- **AC4 取消**：`Pending` / `Running` 可取消为 `Cancelled` 并记录去空白原因；终态取消 `409`；取消后 `complete` / `fail` / `claim` 不再接受该任务；空白原因 `400 VALIDATION_ERROR`。
- **AC5 HTTP 端点**：新增三个端点状态码/错误码符合上表；`405` / `404` 边界正确；既有 0.3.5 端点行为不回归；参考 Worker 回环场景继续通过。
- **AC6 校验与持久化**：新增可选字段范围校验；快照不变量拒绝非法租约/状态组合；损坏快照仍备份 `.corrupt`；`SCHEMA_VERSION` 保持 `1.0`。
- **AC7 端到端与文档**：`scripts/e2e.sh` 新增 `remote task leases and cancel (0.4.0)` 场景覆盖重试、耗尽失败、续租、取消；协议/API/持久化/已知问题/README/CHANGELOG/roadmap/设计概要同步；版本三处为 `0.4.0`。
- **AC8 质量门禁**：`moon check --deny-warn --target all` 通过；native 基线 396 通过且新增测试全绿；wasm/wasm-gc/js 不退化；业务覆盖率不低于 0.3.5 的 85.82%；复杂度违规 0；cΔ 与定向变异通过；e2e 退出 0。

## 回滚

新增端点、存储函数与模型字段均为 additive；回退代码与版本文档即可回到 0.3.5。旧版会忽略新增 JSON 字段（`FromJson` 对未知字段容忍的行为与既有协议一致）；若需降级且旧版严格拒绝新状态 `Cancelled`，需先清理/归档 `remote-tasks.json` 中的 `Cancelled` 记录（文档在协议 §8 声明）。