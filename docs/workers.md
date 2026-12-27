# opforge Worker 生命周期（v0.2.2）

Worker 是 opforge 的执行宿主注册单元。0.2.2 引入 Worker 描述模型、注册表持久化、心跳与读时派生的健康状态、超时摘除，以及运行准入路由。本 Sprint 仅做**准入与归属记录**：`worker_id` 决定一次运行是否被接纳并记录其归属，实际执行仍由本地引擎完成；外部进程派发预留至 0.2.3。

相关文档：REST 接口见 [api.md §6](api.md)，MCP 工具见 [mcp.md](mcp.md)，执行契约见 [execution.md](execution.md)。

## 1. 描述模型

`WorkerDescriptor`（`schema_version="1.0"`）：

| 字段 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `schema_version` | string | `"1.0"` | 快照/描述符 schema 版本 |
| `id` | string | 必填 | 唯一标识；仅允许字母/数字/`.`/`_`/`-`，禁止空/`.`/`..` |
| `name` | string | 必填 | 显示名，非空 |
| `kind` | WorkerKind | `LocalProcess` | 执行宿主类型；0.2.x 仅 `LocalProcess`（远程类型预留） |
| `capabilities` | Capabilities | `{cpu:true,gpu:false}` | 能力声明 |
| `max_parallel_steps` | int32 | `1` | 该 Worker 声明的最大并行步骤数，必须 `>0` |
| `heartbeat_timeout_ms` | int32 | `30000` | 心跳超时阈值（毫秒），必须 `>0` |
| `status` | WorkerStatus | `Active` | `Active`/`Offline`；读路径按心跳派生 |
| `registered_at` | int64 | 服务器 stamp | 注册时刻（毫秒） |
| `last_heartbeat_at` | int64 | 服务器 stamp | 最近心跳时刻（毫秒） |

注册时服务器覆盖 `registered_at`/`last_heartbeat_at`/`status=Active`，客户端传入的这三个字段被忽略。

## 2. 健康状态：读时派生

健康状态不在后台线程维护，而是在每次读取时由纯函数派生：

```
worker_effective_status(d, now_ms) =
  if now_ms - d.last_heartbeat_at > d.heartbeat_timeout_ms { Offline } else { Active }
```

边界：差值**恰等于**阈值仍为 `Active`；超过阈值才 `Offline`。`register`/`heartbeat` 写入 `last_heartbeat_at=now`、`status=Active`；`list`/`get` 返回派生后的 `status`。存储中保留的 `status` 反映最后一次写入，读路径不信任它。

## 3. 持久化

注册表快照 `WorkerSnapshot{schema_version, workers}` 持久化到 `{data_dir}/workers.json`：

- 原子写：先写 `workers.json.tmp`，再 rename 覆盖 `workers.json`。
- 缺失文件视为空注册表。
- 损坏文件备份为 `workers.json.corrupt`，返回结构化错误而不崩溃。
- 加载时严格校验 `schema_version` 与每个描述符；重复 id 视为非法快照。

## 4. 生命周期与错误语义

| 操作 | 成功 | 错误 |
| --- | --- | --- |
| 注册 `POST /workers` | 201 + 描述符 | 400 非法描述符；409 重复 id |
| 列表 `GET /workers` | 200 + 数组（派生 status） | — |
| 查询 `GET /workers/{id}` | 200 + 描述符 | 404 未知 |
| 心跳 `POST /workers/{id}/heartbeat` | 200 + 描述符（Active） | 404 未知 |
| 摘除 `DELETE /workers/{id}` | 200 + `{id}` | 404 未知 |

摘除（remove）即从注册表删除记录；超时摘除通过读时派生 `Offline` 表达，运行准入据此拒绝。

## 5. 运行准入路由

`RunRequest`/`RunOptions`/`RunRecord` 新增可选 `worker_id`（`String?`，默认 `None`）：

- 提交运行（API `POST /runs`、MCP `run_pipeline`）若带 `worker_id`，在创建运行记录**之前**做准入：
  - 未知 worker → `404 NOT_FOUND`
  - Offline worker（心跳超时）→ `409 CONFLICT`
- 准入通过后，运行记录 stamp `worker_id`，执行仍走本地引擎（串行/并行调度不变）。
- 不传 `worker_id`：行为与 0.2.1 完全一致，`RunRecord.worker_id=None`。

## 6. CLI

```bash
opforge worker register --file examples/workers/local.json
opforge worker list [--json]
opforge worker get local-1
opforge worker heartbeat local-1
opforge worker remove local-1
opforge run start --pipeline-id pipeline-count-text --worker-id local-1
```

退出码沿用既有约定：本地解析错误 `2`；服务端 4xx/5xx `1`（5xx/连接失败 `3`）。`--json` 原样输出 API 响应。

## 7. MCP

最小工具面（注册/摘除经 API/CLI，不经 MCP）：

- `worker_list`（arguments `{}`）：列出 Worker 及派生 status。
- `worker_heartbeat`（arguments `{worker_id}`，required）：刷新心跳。
- `run_pipeline` arguments 增可选 `worker_id`（string）；准入语义与 REST 一致（`NOT_FOUND`/`CONFLICT`/`VALIDATION_ERROR`）。

## 8. 兼容承诺

所有新字段可选；不传 `worker_id` 的请求/记录与 0.2.1 完全一致。`workers.json` 为新文件；旧 `RunRecord` 数据缺 `worker_id` 反序列化为 `None`。

## 9. 远程 Worker 协议（v0.4.0：租约、回收与取消）

0.4.0 复用本文的 Worker 注册模型（`POST /api/v1/workers`）、心跳（`POST /api/v1/workers/{id}/heartbeat`）与 `admit_worker` 准入（未知 `404`、离线 `409`），在 `remote-tasks.json` 队列上补充任务租约（`lease_ms`/`lease_expires_at`）、显式续租、过期回收（未耗尽 `max_attempts` 重排 `Pending`，否则 `Failed`）与取消终态 `Cancelled`。完整协议、数据模型、状态机与安全边界见 [remote-worker-protocol.md](remote-worker-protocol.md)。

边界说明：

- 远程任务协议仍是**受信回环**：参考 Worker 仅实现 `echo` 并回报完成/失败，不执行流水线步骤。
- 既有 `POST /api/v1/runs` + `worker_id` 仍只做准入与归属记录、由本地引擎执行，语义未变。
- 鉴权、TLS、多租户、心跳驱动的后台自动重派与真实跨主机调度明确推迟到后续版本。