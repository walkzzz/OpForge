# 远程 Worker 协议骨架（v0.3.5）

0.3.5 引入远程 Worker 协议骨架：后端新增远程任务队列与领取/完成/失败端点，仓库提供一个仅依赖 Python 3 标准库的本地回环参考 Worker。协议目标是先把**消息格式、状态机、持久化与错误码**固定下来，并用 127.0.0.1 回环端到端验证；**真实远程执行、鉴权、TLS、多租户与跨主机调度明确推迟**。

它不改变既有 `worker_id` 语义：`POST /api/v1/runs` 带 `worker_id` 仍只做 Worker 准入与归属记录，执行仍由本地引擎完成（见 [workers.md](workers.md) §5）。

## 1. 角色与范围

| 角色 | 说明 |
| --- | --- |
| Backend | 持有 Worker 注册表与 `remote-tasks.json` 任务队列，提供 HTTP 协议端点 |
| Worker | 已注册且心跳有效的执行宿主（0.3.5 使用既有 `WorkerDescriptor` 注册模型） |
| Dispatcher / Client | 投递任务并查询结果的一方（当前无独立客户端库，直接使用 HTTP） |

本版本范围内的任务 `kind` 由协议保持开放；参考 Worker 仅实现 `echo`（任务结果等于 `payload`），收到未知 `kind` 时按失败回报。流水线步骤级远程调度、重试、租约回收和心跳驱动的任务重派均不在范围内。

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
    |    payload?}                |  任务 Pending                |
    |<-- 201 RemoteTask ----------|                              |
    |                             |<-- POST /workers/{id}/tasks/claim --|
    |                             |   选最早 Pending -> Running  |
    |                             |--- 200 RemoteTask (attempts+1) ->|
    |                             |                              | 执行 kind
    |                             |<-- POST /remote-tasks/{id}/complete --|
    |                             |   或 .../fail                |
    |                             |--- 200 Succeeded/Failed ----->|
    |-- GET /remote-tasks/{id} -->|                              |
    |<-- 200 RemoteTask ----------|                              |
```

## 3. 数据模型

所有 JSON 枚举遵循 opforge 既有约定，使用 PascalCase 字符串（`"Pending"`, `"Running"`, `"Succeeded"`, `"Failed"`、`"Active"` 等）；可选字段为 `None` 时从 JSON 中省略（如未完成任务的 `result`/`error`），Int64 时间戳按十进制字符串编码（见 [protocol.md](protocol.md)）。

### 3.1 `RemoteTask`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `schema_version` | string | `"1.0"` |
| `id` | string | 任务唯一标识；安全标识符（字母/数字/`.`/`_`/`-`，禁止空/`.`/`..`） |
| `worker_id` | string | 目标任务 Worker 的安全标识符 |
| `kind` | string | 任务类型（去空白后非空；参考 Worker 支持 `echo`） |
| `payload` | string | 任务载荷，缺省空字符串；原样传递 |
| `status` | `RemoteTaskStatus` | `Pending` / `Running` / `Succeeded` / `Failed` |
| `attempts` | int32 | 被领取次数；每次 `Pending -> Running` 加 1 |
| `created_at` | int64 | 创建时刻（服务端毫秒；JSON 为十进制字符串） |
| `updated_at` | int64 | 最近状态变更时刻（服务端毫秒；JSON 为十进制字符串） |
| `result` | string? | 仅 `Succeeded` 时非空 |
| `error` | string? | 仅 `Failed` 时非空且去空白后非空 |

### 3.2 请求与回报体

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `RemoteTaskRequest` | `id?`, `worker_id`, `kind`, `payload?` | 投递任务；`id` 缺省时服务端生成 `task-<now_ms>`，冲突则追加 `-N` 后缀 |
| `RemoteTaskCompletion` | `worker_id`, `result` | 完成回报；`worker_id` 必须等于任务归属 Worker |
| `RemoteTaskFailure` | `worker_id`, `error` | 失败回报；`error` 去空白后不能为空 |

`RemoteTaskSnapshot{schema_version, tasks}` 是 `{data_dir}/remote-tasks.json` 的落盘结构。

## 4. HTTP 端点

所有响应沿用 `ApiResponse<T>` 成功信封（`{"ok": true, "data": ...}`）与错误信封 `{"ok": false, "error": {"code", "message"}}`；路由层 404/405 仍使用既有 `ApiErrorEnvelope` 约定。

| 方法与路径 | 请求体 | 成功 | 主要错误 |
| --- | --- | --- | --- |
| `POST /api/v1/remote-tasks` | `RemoteTaskRequest` | `201` + `RemoteTask` | `400 VALIDATION_ERROR/INVALID_JSON`；`404` 未知 Worker；`409` 离线 Worker 或重复任务 id |
| `GET /api/v1/remote-tasks` | — | `200` + `Array<RemoteTask>` | — |
| `GET /api/v1/remote-tasks/{id}` | — | `200` + `RemoteTask` | `404` 任务不存在 |
| `POST /api/v1/workers/{id}/tasks/claim` | 忽略 | `200` + 已领取 `RemoteTask` | `404` 未知 Worker 或无待领取任务；`409` Worker Offline |
| `POST /api/v1/remote-tasks/{id}/complete` | `RemoteTaskCompletion` | `200` + `Succeeded` `RemoteTask` | `400` 非法体/字段；`404` 任务不存在；`409` 非 Running 或 Worker 不匹配 |
| `POST /api/v1/remote-tasks/{id}/fail` | `RemoteTaskFailure` | `200` + `Failed` `RemoteTask` | `400` 非法体/字段；`404` 任务不存在；`409` 非 Running 或 Worker 不匹配 |

非允许 HTTP 方法返回 `405 METHOD_NOT_ALLOWED`，未知路径返回 `404 NOT_FOUND`。

## 5. 状态机与队列顺序

- 合法转换只有：`Pending -> Running`（claim）、`Running -> Succeeded`（complete）、`Running -> Failed`（fail）。
- 终态任务不可再次转换；对终态或 `Pending` 任务调用 complete/fail 返回 `409 CONFLICT`。
- complete/fail 的 `worker_id` 必须等于任务的 `worker_id`，否则 `409 CONFLICT`。
- 列表与领取使用同一确定性顺序：`created_at` 升序，相同则按 `id` 字典序升序。
- claim 只选择目标 Worker 名下最早的 `Pending` 任务；无任务返回 `404 NOT_FOUND`。
- 投递任务与领取任务都会调用既有 `admit_worker`：未知 Worker `404`，心跳超时派生 Offline 的 Worker `409`。

## 6. 持久化与一致性

- 任务队列持久化到 `{data_dir}/remote-tasks.json`（快照写入 `remote-tasks.json.tmp` 后原子 rename）。
- 创建、领取、完成、失败全部经 `runtime.with_data_lock` 数据目录锁执行锁内读-改-写（复用 S16 跨进程一致性入口）；锁内不嵌套取锁。
- 缺失文件视为空队列；损坏或 schema/状态不一致的文件备份为 `remote-tasks.json.corrupt` 并返回结构化错误，不崩溃、不静默清空。
- 同一任务并发领取由数据锁串行化，恰一个调用获得任务；其余调用观察到队列已无 Pending 并返回 `404`。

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

`scripts/e2e.sh` 的 `remote worker loopback (0.3.5)` 场景覆盖：空队列注册 → 投递 echo → 领取并完成 → 重复投递/重复完成 409 → 未知 Worker 404 → 未知 kind 回报 Failed → 队列耗尽。

## 8. 安全边界与明确推迟项

- **无鉴权**：任何能访问后端端口的一方都可以注册 Worker、投递、领取、完成或失败任务；后端无身份校验与令牌校验。
- **无 TLS**：回环部署仅用于本机验证；不要将端点暴露到公网或不可信网络。
- **无多租户/配额**：任务队列为单数据目录全局共享，无租户隔离、公平调度或资源配额。
- **无租约/重试**：任务领取后若 Worker 崩溃，任务停留在 `Running`，协议不自动回收或重派；当前无取消端点。
- **无远程执行**：参考 Worker 仅演示协议回环与 `echo`，不加载流水线执行引擎。

以上项目在 [known-issues.md](known-issues.md) 登记，待后续版本立项。

## 9. 相关文档与测试

- REST 总览：[api.md](api.md) §8
- Worker 生命周期：[workers.md](workers.md)
- 持久化与锁：[persistence.md](persistence.md)
- 实现：`shared/remote_worker.mbt`、`runtime/remote_task_store.mbt`、`backend/remote_task_api.mbt`、`examples/remote_worker/loopback_worker.py`
- 测试：`shared/remote_worker_test.mbt`、`runtime/remote_task_store_wbtest.mbt`、`backend/remote_task_api_wbtest.mbt`、`scripts/e2e.sh`