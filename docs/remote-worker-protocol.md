# 远程 Worker 协议（v0.4.0：租约、超时回收与取消）

0.3.5 引入远程 Worker 协议骨架与本地回环参考 Worker；0.4.0 在保持既有端点、0.3.5 数据与 `worker_id` 本地执行语义兼容的前提下，为 `Running` 任务补齐**租约（lease）**、**显式续租**、**超时回收重排/失败**与**取消**，使 Worker 领取后崩溃或失联不再让任务永久停留在 `Running`。协议仍以 127.0.0.1 回环验证为主；**真实远程执行、鉴权、TLS、多租户与跨主机调度明确推迟**。

它不改变既有 `worker_id` 语义：`POST /api/v1/runs` 带 `worker_id` 仍只做 Worker 准入与归属记录，执行仍由本地引擎完成（见 [workers.md](workers.md) §5）。

## 1. 角色与范围

| 角色 | 说明 |
| --- | --- |
| Backend | 持有 Worker 注册表与 `remote-tasks.json` 任务队列，提供 HTTP 协议端点与租约回收 |
| Worker | 已注册且心跳有效的执行宿主（沿用既有 `WorkerDescriptor` 注册模型） |
| Dispatcher / Client | 投递、续租/查询、回收、取消任务并查询结果的一方（直接使用 HTTP） |

本版本范围内的任务 `kind` 由协议保持开放；参考 Worker 仅实现 `echo`（任务结果等于 `payload`），收到未知 `kind` 时按失败回报。流水线步骤级远程调度与心跳驱动的自动重派仍不在范围内：回收由显式 `POST /api/v1/remote-tasks/reclaim` 或目标 Worker 下一次 `claim` 触发。

## 2. 生命周期

```
Dispatcher                     Backend                         Worker
    |                             |                              |
    |-- POST /workers ----------->|  (既有注册端点)               |
    |<-- 201 / 409 ---------------|                              |
    |                             |<-- POST /workers/{id}/heartbeat --|
    |                             |--- 200 Active --------------->|
    |-- POST /remote-tasks ------>|                              |
    |   {id?, worker_id, kind,    |  校验准入 + 去重 + 持久化     |
    |    payload?, lease_ms?,     |  任务 Pending                |
    |    max_attempts?}           |                              |
    |<-- 201 RemoteTask ----------|                              |
    |                             |<-- POST /workers/{id}/tasks/claim --|
    |                             |   先回收过期任务；选最早 Pending |
    |                             |   -> Running, attempts+1,    |
    |                             |      lease_expires_at=now+lease_ms |
    |                             |--- 200 RemoteTask ----------->|
    |                             |<-- POST /remote-tasks/{id}/renew --|
    |                             |   校验 Running/Worker/未过期 |
    |                             |   延长 lease_expires_at ----->|
    |                             |                              | 执行 kind
    |                             |<-- POST /remote-tasks/{id}/complete --|
    |                             |   或 .../fail（过期则 409）   |
    |-- POST /remote-tasks/reclaim|  扫描过期 Running：           |
    |<-- 200 ReclaimResult -------|   attempts<max -> Pending；   |
    |                             |   否则 -> Failed              |
    |-- POST /remote-tasks/{id}/cancel -->| Pending/Running -> Cancelled |
    |<-- 200 RemoteTask ----------|                              |
    |-- GET /remote-tasks/{id} -->|                              |
    |<-- 200 RemoteTask ----------|                              |
```

## 3. 数据模型

所有 JSON 枚举遵循 opforge 既有约定，使用 PascalCase 字符串（`"Pending"`, `"Running"`, `"Succeeded"`, `"Failed"`, `"Cancelled"`、`"Active"` 等）；可选字段为 `None` 时从 JSON 中省略（如未完成任务的 `result`/`error`、`Pending` 的 `lease_expires_at`），Int64 时间戳按十进制字符串编码（见 [protocol.md](protocol.md)）。

### 3.1 `RemoteTask`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `schema_version` | string | `"1.0"`（保持 0.3.5 兼容） |
| `id` | string | 任务唯一标识；安全标识符（字母/数字/`.`/`_`/`-`，禁止空/`.`/`..`） |
| `worker_id` | string | 目标任务 Worker 的安全标识符 |
| `kind` | string | 任务类型（去空白后非空；参考 Worker 支持 `echo`） |
| `payload` | string | 任务载荷，缺省空字符串；原样传递 |
| `status` | `RemoteTaskStatus` | `Pending` / `Running` / `Succeeded` / `Failed` / `Cancelled` |
| `attempts` | int32 | 被领取次数；每次 `Pending -> Running` 加 1 |
| `lease_ms` | int32? | 租约时长（毫秒）；新建任务写入（缺省 30000），范围 `1..3600000`；旧快照可缺省 |
| `max_attempts` | int32? | 最大领取次数；新建任务写入（缺省 3），范围 `1..100`；旧快照缺失时按 1 处理 |
| `created_at` | int64 | 创建时刻（服务端毫秒；JSON 为十进制字符串） |
| `updated_at` | int64 | 最近状态变更/续租/回收时刻（服务端毫秒） |
| `lease_expires_at` | int64? | 仅 `Running` 可携带；领取/续租时设为 `now_ms + lease_ms`；过期判定为 `now_ms > lease_expires_at`（边界时刻仍有效） |
| `result` | string? | 仅 `Succeeded` 时非空 |
| `error` | string? | 仅 `Failed` 时非空且去空白后非空 |
| `cancel_reason` | string? | 仅 `Cancelled` 可携带；若提供则去空白后非空 |

### 3.2 请求与回报体

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `RemoteTaskRequest` | `id?`, `worker_id`, `kind`, `payload?`, `lease_ms?`, `max_attempts?` | 投递任务；`id` 缺省时服务端生成 `task-<now_ms>`，冲突则追加 `-N` 后缀；`lease_ms`/`max_attempts` 缺省用默认值并做范围校验 |
| `RemoteTaskCompletion` | `worker_id`, `result` | 完成回报；`worker_id` 必须等于任务归属 Worker |
| `RemoteTaskFailure` | `worker_id`, `error` | 失败回报；`error` 去空白后不能为空 |
| `RemoteTaskRenewal` | `worker_id` | 续租请求；必须为归属 Worker，仅接受 `Running` 且未过期任务 |
| `RemoteTaskCancelRequest` | `reason?` | 取消请求；`reason` 若提供则去空白后非空，写入 `cancel_reason` |
| `RemoteTaskReclaimResult` | `reclaimed`, `requeued`, `failed` | 回收结果；`reclaimed` 为受影响任务（队列顺序），`requeued` 为回到 `Pending` 的数量，`failed` 为转 `Failed` 的数量 |

`RemoteTaskSnapshot{schema_version, tasks}` 是 `{data_dir}/remote-tasks.json` 的落盘结构。0.3.5 旧任务 JSON 缺少新增可选字段时解码为 `None`：旧 `Running` 无租约任务不会自动过期，可被续租或取消；旧 `Pending` 领取时使用默认 `lease_ms=30000`，`max_attempts` 缺省按 1（不自动重排）。

## 4. HTTP 端点

所有响应沿用 `ApiResponse<T>` 成功信封（`{"ok": true, "data": ...}`）与错误信封 `{"ok": false, "error": {"code", "message"}}`；路由层 404/405 仍使用既有 `ApiErrorEnvelope` 约定。

| 方法与路径 | 请求体 | 成功 | 主要错误 |
| --- | --- | --- | --- |
| `POST /api/v1/remote-tasks` | `RemoteTaskRequest` | `201` + `RemoteTask` | `400 VALIDATION_ERROR/INVALID_JSON`；`404` 未知 Worker；`409` 离线 Worker 或重复任务 id |
| `GET /api/v1/remote-tasks` | — | `200` + `Array<RemoteTask>` | — |
| `GET /api/v1/remote-tasks/{id}` | — | `200` + `RemoteTask` | `404` 任务不存在 |
| `POST /api/v1/workers/{id}/tasks/claim` | 忽略 | `200` + 已领取 `RemoteTask` | `404` 未知 Worker 或无待领取任务；`409` Worker Offline |
| `POST /api/v1/remote-tasks/{id}/complete` | `RemoteTaskCompletion` | `200` + `Succeeded` `RemoteTask` | `400` 非法体/字段；`404` 任务不存在；`409` 非 Running、Worker 不匹配或租约过期 |
| `POST /api/v1/remote-tasks/{id}/fail` | `RemoteTaskFailure` | `200` + `Failed` `RemoteTask` | `400` 非法体/字段；`404` 任务不存在；`409` 非 Running、Worker 不匹配或租约过期 |
| `POST /api/v1/remote-tasks/{id}/renew` | `RemoteTaskRenewal` | `200` + 已续租 `RemoteTask` | `400` 非法体/字段；`404` 任务不存在；`409` 非 Running、Worker 不匹配或租约过期 |
| `POST /api/v1/remote-tasks/{id}/cancel` | `RemoteTaskCancelRequest`（可为 `{}`） | `200` + `Cancelled` `RemoteTask` | `400` 非法体/空原因；`404` 任务不存在；`409` 终态任务 |
| `POST /api/v1/remote-tasks/reclaim` | 忽略（可为空） | `200` + `RemoteTaskReclaimResult` | `500` 损坏快照 |

非允许 HTTP 方法返回 `405 METHOD_NOT_ALLOWED`，未知路径返回 `404 NOT_FOUND`。`GET /api/v1/remote-tasks/reclaim` 按任务 id `reclaim` 查询处理（`POST` 才是回收动作）。

## 5. 状态机、租约与回收顺序

- 合法转换：`Pending -> Running`（claim）、`Running -> Succeeded`（complete）、`Running -> Failed`（fail 或租约耗尽回收）、`Pending/Running -> Cancelled`（cancel）；租约过期且尝试未耗尽时 `Running -> Pending`。
- 终态 `Succeeded` / `Failed` / `Cancelled` 不可再次转换；对终态或 `Pending` 任务调用 complete/fail/renew/cancel（终态）返回 `409 CONFLICT`。
- complete/fail/renew 的 `worker_id` 必须等于任务的 `worker_id`，否则 `409 CONFLICT`；complete/fail/renew 在租约过期（`now_ms > lease_expires_at`）后返回 `409 CONFLICT`；cancel 仍允许取消已过期的 `Running` 任务。
- 列表与领取使用同一确定性顺序：`created_at` 升序，相同则按 `id` 字典序升序。
- `claim` 先在锁内回收所有过期 `Running` 任务（按队列顺序），再选择目标 Worker 名下最早的 `Pending` 任务；无待领取返回 `404 NOT_FOUND`（若回收产生了变更仍会先持久化）。
- 领取成功：`attempts += 1`、`updated_at = now_ms`、`lease_expires_at = now_ms + effective_lease_ms`，清空 `result/error/cancel_reason`。
- 续租成功：`lease_expires_at = now_ms + effective_lease_ms`、`updated_at = now_ms`，不改变 `attempts`；旧无租约 `Running` 任务续租时写入新租约。
- 回收规则：对 `now_ms > lease_expires_at` 的 `Running` 任务，若 `attempts < effective_max_attempts` 则回到 `Pending` 并清空租约/结果/错误；否则转为 `Failed`，`error = "remote task lease expired after <attempts> attempt(s)"`。未过期 `Running`、`Pending` 与终态任务不变。
- 投递任务与领取任务都会调用既有 `admit_worker`：未知 Worker `404`，心跳超时派生 Offline 的 Worker `409`。

## 6. 持久化与一致性

- 任务队列持久化到 `{data_dir}/remote-tasks.json`（快照写入 `remote-tasks.json.tmp` 后原子 rename）。
- 创建、领取（含自动回收）、续租、取消、完成、失败与显式回收全部经 `runtime.with_data_lock` 数据目录锁执行锁内读-改-写（复用 S16 跨进程一致性入口）；锁内不嵌套取锁。
- 缺失文件视为空队列；损坏或 schema/状态不一致的文件备份为 `remote-tasks.json.corrupt` 并返回结构化错误，不崩溃、不静默清空。校验覆盖新增配置范围、租约字段与状态组合（如 `Pending`/终态不得携带 `lease_expires_at`、`Cancelled` 不得携带 `result/error`）。
- 同一任务并发领取由数据锁串行化，恰一个调用获得任务；其余调用观察到队列已无 `Pending` 并返回 `404`。回收与领取互斥，不会出现「回收后未持久化就被领取」。

## 7. 本地回环参考实现

参考 Worker：`examples/remote_worker/loopback_worker.py`（仅 Python 3 标准库）。

```bash
# 终端 1：启动后端
OPFORGE_DATA_DIR=.opforge-data ./_build/native/debug/build/cmd/main/main.exe

# 终端 2：投递 echo 任务（示例）
python - <<'PY'
import json, urllib.request
body = {"id": "task-1", "worker_id": "loopback-1", "kind": "echo", "payload": "hello"}
req = urllib.request.Request(
    "http://127.0.0.1:8080/api/v1/remote-tasks",
    data=json.dumps(body).encode(),
    method="POST",
    headers={"Content-Type": "application/json"},
)
print(urllib.request.urlopen(req).read().decode())
PY

# 终端 2：运行参考 Worker（自动注册/心跳/领取/执行/回报）
python examples/remote_worker/loopback_worker.py --server http://127.0.0.1:8080 --worker-id loopback-1 --once
```

参考 Worker 的行为：

1. `POST /api/v1/workers` 注册（`201`；已存在 `409` 也继续）；
2. 每次循环先 `POST /api/v1/workers/{id}/heartbeat`；
3. `POST /api/v1/workers/{id}/tasks/claim`：`404` 表示当前无任务并正常结束；
4. `kind == "echo"`：`result = payload`，调用 `.../complete`；
5. 其他 `kind`：调用 `.../fail`，错误为 `unsupported task kind: <kind>`；
6. 向标准输出打印一行 JSON 摘要：`worker_id`, `register_status`, `heartbeats`, `processed`, `outcomes`。

`scripts/e2e.sh` 的 `remote worker loopback (0.3.5)` 场景覆盖空队列注册 → 投递 echo → 领取并完成 → 重复投递/重复完成 409 → 未知 Worker 404 → 未知 kind 回报 Failed → 队列耗尽；`remote task leases and cancel (0.4.0)` 场景覆盖租约过期后 complete/renew 409 → 回收重排 → 二次领取完成、耗尽 max_attempts 转 Failed、续租后完成、Pending/Running 取消与终态 409。

## 8. 安全边界与明确推迟项

- **无鉴权**：任何能访问后端端口的一方都可以注册 Worker、投递、领取、续租、取消、完成或失败任务；后端无身份校验与令牌校验。
- **无 TLS**：回环部署仅用于本机验证；不要将端点暴露到公网或不可信网络。
- **无多租户/配额**：任务队列为单数据目录全局共享，无租户隔离、公平调度或资源配额。
- **无真实远程执行**：参考 Worker 仅演示协议回环与 `echo`，不加载流水线执行引擎；流水线步骤级远程调度与心跳驱动的后台自动重派推迟。
- **显式 `fail` 不自动重试**：自动重排仅针对租约过期且 `attempts < max_attempts`；Worker 回报的业务失败仍是终态。
- **降级兼容**：回退到 0.3.5 前需归档/清理 `remote-tasks.json` 中的 `Cancelled` 记录与新增字段语义；`SCHEMA_VERSION` 保持 `1.0`，升级方向无需迁移旧 0.3.5 文件。

以上项目在 [known-issues.md](known-issues.md) 登记，待后续版本立项。

## 9. 相关文档与测试

- REST 总览：[api.md](api.md) §8
- Worker 生命周期：[workers.md](workers.md)
- 持久化与锁：[persistence.md](persistence.md)
- 路线图：[roadmap-0.4.md](../roadmap-0.4.md)
- 实现：`shared/remote_worker.mbt`、`runtime/remote_task_store.mbt`、`backend/remote_task_api.mbt`、`examples/remote_worker/loopback_worker.py`
- 测试：`shared/remote_worker_test.mbt`、`runtime/remote_task_store_wbtest.mbt`、`backend/remote_task_api_wbtest.mbt`、`scripts/e2e.sh`