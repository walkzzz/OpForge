# Contract 011 · Worker API / CLI / MCP（additive）

## REST（/api/v1）

| 方法/路径 | 成功 | 错误 |
| --- | --- | --- |
| POST /workers | 201 + ApiResponse[WorkerDescriptor]（服务器 stamp registered_at/last_heartbeat_at/status=Active） | 400 非法描述符；409 重复 id |
| GET /workers | 200 + ApiResponse[Array[WorkerDescriptor]]（status 读时派生） | — |
| GET /workers/{id} | 200 + WorkerDescriptor（派生 status） | 404 未知 |
| POST /workers/{id}/heartbeat | 200 + WorkerDescriptor（last_heartbeat=now，Active） | 404 未知 |
| DELETE /workers/{id} | 200 + {id} 确认 | 404 未知 |
| POST /runs（worker_id 可选） | 既有语义 + RunRecord.worker_id | 404 未知 worker；409 Offline worker |

注册请求体 = WorkerDescriptor JSON；服务器覆盖时间戳/status 字段（客户端传值忽略）。id/name 必填校验；heartbeat_timeout_ms/max_parallel_steps 必须 >0（缺省用默认）。

## CLI

- `worker register --file <path>`（POST /workers）
- `worker list [--json]` / `worker get <id>` / `worker heartbeat <id>` / `worker remove <id>`
- `run start ... [--worker-id <id>]`（透传 RunRequest.worker_id）
- 本地解析错误退出码 2；服务端 4xx/5xx 退出码 1（沿用既有约定）。

## MCP

- 新工具 `worker_list`（arguments: {}）、`worker_heartbeat`（arguments: {worker_id}，required）
- `run_pipeline` arguments 增可选 `worker_id`（string）；schema additive；白名单同步
- 错误语义与 REST 一致（NOT_FOUND/CONFLICT/VALIDATION_ERROR 文本）

## 兼容承诺

所有新字段可选；不传 worker_id 的请求/记录与 0.2.1 完全一致。workers.json 为新文件；RunRecord 旧数据缺 worker_id → None。