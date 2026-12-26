# Sprint 20 — 远程 Worker 协议骨架（0.3.5）

## 目标

在既有 0.3.4 本地执行语义不变的前提下，交付一个可验证的远程 Worker 协议骨架：

1. 远程 Worker 协议文档：注册、心跳、任务投递、领取、完成/失败、查询与错误语义。
2. 本地回环参考实现：后端提供远程任务端点，仓库提供仅依赖 Python 3 标准库的参考 worker，在 127.0.0.1 上完成一次端到端回环。
3. 所有新的状态写入复用 S16 的 `runtime.with_data_lock` 跨进程数据锁入口；Worker 准入复用既有 `admit_worker`（未知 404、离线 409）。
4. 鉴权、TLS、多租户与真实网络调度明确推迟，不在本 Sprint 能力宣称范围内。

## 范围

- 新增 `shared/remote_worker.mbt`：远程任务状态、任务、快照、投递请求、完成请求、失败请求的类型与 JSON 往返。
- 新增 `runtime/remote_task_store.mbt`：`remote-tasks.json` 原子持久化，在数据锁内完成创建、领取、完成、失败的读-改-写；损坏文件备份 `.corrupt` 并返回结构化错误。
- 扩展 `backend/router.mbt` 与 `backend/worker_api.mbt`（或新增 `remote_task_api.mbt`）：`/api/v1/remote-tasks` 与 `/api/v1/workers/{id}/tasks/claim`。
- 新增 `examples/remote_worker/loopback_worker.py`：注册、心跳、循环领取、执行 `echo`、回报完成；未知 `kind` 回报失败。
- 扩展 `scripts/e2e.sh`：回环场景（注册 → 心跳 → 投递 → 领取 → echo → 完成 → 查询），并验证错误分支。
- 新增 `docs/remote-worker-protocol.md`，更新 `docs/workers.md`、`docs/api.md`、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.3.md`、Sprint/质量文档。

## 非目标

- 真实远程执行、流水线步骤远程调度、worker 侧执行引擎、重试/租约超时回收。
- 鉴权、授权、TLS、多租户、计费、跨主机发现。
- 变更既有 `worker_id` 在 `POST /api/v1/runs` 中的本地执行/准入语义。
- 变更 `SCHEMA_VERSION`（保持 `1.0`），变更既有 API 响应结构或 CLI 命令。
- 新增 MCP 工具或 CLI 远程任务子命令（协议骨架通过 HTTP 与参考 worker 演示）。

## 协议摘要

### 远程任务状态机

- `Pending`：已投递，等待目标 worker 领取。
- `Running`：已被目标 worker 领取（`attempts += 1`）。
- `Succeeded`：worker 回报完成并携带 `result`。
- `Failed`：worker 回报失败并携带非空 `error`。
- 仅 `Pending -> Running`、`Running -> Succeeded`、`Running -> Failed` 合法；其他转换返回 `CONFLICT`。

### HTTP 端点

| 方法与路径 | 语义 | 成功状态 |
|---|---|---|
| `POST /api/v1/remote-tasks` | 投递任务（目标 worker 必须存在且 Active） | 201 |
| `GET /api/v1/remote-tasks` | 按 `created_at` 升序、`id` 升序返回任务快照 | 200 |
| `GET /api/v1/remote-tasks/{id}` | 查询单个任务 | 200 |
| `POST /api/v1/workers/{id}/tasks/claim` | 目标 worker 领取最早的 Pending 任务 | 200 |
| `POST /api/v1/remote-tasks/{id}/complete` | 目标 worker 完成 Running 任务 | 200 |
| `POST /api/v1/remote-tasks/{id}/fail` | 目标 worker 标记 Running 任务失败 | 200 |

所有响应沿用 `ApiResponse<T>` 成功信封与 `ApiErrorEnvelope` 错误信封。

### 数据模型

`RemoteTask` 字段：`schema_version`, `id`, `worker_id`, `kind`, `payload`, `status`, `attempts`, `created_at`, `updated_at`, `result`, `error`。

- 请求体 `RemoteTaskRequest`：`id?`（缺省由服务端生成 `task-<now_ms>` 并避免冲突）、`worker_id`、`kind`、`payload?`。
- 完成体 `RemoteTaskCompletion`：`worker_id`, `result`。
- 失败体 `RemoteTaskFailure`：`worker_id`, `error`。
- `id` 与 `worker_id` 必须通过 `runtime.is_safe_component`；`kind` 去空白后非空；失败 `error` 去空白后非空。
- 参考 worker 仅实现 `echo`：`result == payload`；未知 `kind` 以 `error` 回报。

## 验收标准

- **AC1 协议类型**：`shared` 提供上述类型与构造器/状态字符串，JSON 往返稳定；枚举遵循既有协议约定以 PascalCase 字符串表示（`"Pending"`, `"Running"`, `"Succeeded"`, `"Failed"`），与 `WorkerStatus` 保持一致。
- **AC2 状态机与持久化**：`runtime` 在 `with_data_lock` 内完成所有 `remote-tasks.json` RMW；缺失文件为空、损坏文件备份 `.corrupt` 并返回 `INTERNAL_ERROR`、重复 id 返回 `CONFLICT`、错误状态/错误 worker 返回 `CONFLICT`、未知任务/无待领取任务返回 `NOT_FOUND`。
- **AC3 准入复用**：投递任务与领取任务调用 `admit_worker`；未知 worker 返回 404，离线 worker 返回 409。
- **AC4 HTTP 端点**：六个端点状态码与错误码符合上表；非允许方法返回 405，未知路径返回 404；既有端点行为不变。
- **AC5 回环参考实现**：`examples/remote_worker/loopback_worker.py --server <base> --worker-id <id> --once` 可独立完成一次注册、心跳、领取 `echo` 任务、完成回报，退出码 0；`scripts/e2e.sh` 新增回环场景并通过。
- **AC6 文档与版本**：协议文档含时序、字段、错误码、回环步骤与「鉴权推迟」声明；版本号三处同步至 `0.3.5`（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）；CHANGELOG/roadmap/known-issues/README 同步。
- **AC7 质量门禁**：`moon test --target native` 基线 380 通过且新增测试全绿；wasm/wasm-gc/js 不退化；业务覆盖率 ≥ 85.40%；复杂度违规 0；cΔ 自检/WORKTREE/真实区间通过；e2e 退出码 0；定向变异对新增 `shared/remote_worker.mbt` 无存活变异。

## 回滚

删除新增协议文件、存储、路由、示例与 e2e 场景，并回退版本文档即可回到 0.3.4；`remote-tasks.json` 为新增数据文件，不影响既有数据。