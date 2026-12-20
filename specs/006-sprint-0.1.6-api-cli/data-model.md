# 数据模型：Sprint 6 完整 API 与 CLI

## 1. 共享模型新增/扩展

### ErrorCode（`shared/error.mbt`）

| 枚举 | 线上字符串 | HTTP 状态 | 场景 |
| --- | --- | --- | --- |
| `ValidationError` | `VALIDATION_ERROR` | 400 | 模型/参数非法、请求选项非法 |
| `InvalidJson` | `INVALID_JSON` | 400 | 请求体不是合法 JSON |
| `NotFound` | `NOT_FOUND` | 404 | 资源/步骤/路由不存在 |
| `MethodNotAllowed` | `METHOD_NOT_ALLOWED` | 405 | 已知路径方法不支持 |
| `Conflict` | `CONFLICT` | 409 | 重复创建、非法状态迁移 |
| `PayloadTooLarge` | `PAYLOAD_TOO_LARGE` | 413 | 请求体超限 |
| `UnsupportedMediaType` | `UNSUPPORTED_MEDIA_TYPE` | 415 | Content-Type 不支持 |
| `UnprocessableEntity` | `UNPROCESSABLE_ENTITY` | 422 | 流水线语义校验失败（创建/更新） |
| `ExecutionFailed` | `EXECUTION_FAILED` | 500 | 执行失败 |
| `Timeout` | `TIMEOUT` | 408 | 超时 |
| `Cancelled` | `CANCELLED` | 409 | 取消 |
| `InternalError` | `INTERNAL_ERROR` | 500 | 内部错误 |

构造器新增：`invalid_json`、`payload_too_large`、`method_not_allowed`、`unsupported_media_type`、`unprocessable_entity`。

### RunListResult（`shared/execution.mbt`）

```json
{
  "items": [ ...RunRecord... ],
  "total": 3,
  "page": 1,
  "page_size": 20
}
```

`GET /api/v1/runs?status=&pipeline_id=&page=&page_size=` 返回 `ApiResponse[RunListResult]`。

## 2. 流水线持久化（`runtime/run_store.mbt`）

- 路径：`{data_dir}/pipelines/<pipeline_id>.json`（临时文件+原子 rename）。
- id 约束：安全路径组件；保留 id `validate`/`plan` 拒绝（`VALIDATION_ERROR`）。
- 操作：
  - `pipeline_exists(data_dir, id) -> Bool`
  - `save_pipeline(data_dir, pipeline) -> Result[Unit, OpforgeError]`
  - `list_pipelines(data_dir) -> Result[Array[PipelineDefinition], OpforgeError]`（按 id 升序）
  - `delete_pipeline(data_dir, id) -> Result[PipelineDefinition, OpforgeError]`（缺失 NotFound，返回被删定义）
- API 语义：
  - POST 创建：已存在 409；保存前构建执行计划校验，失败 422。
  - GET 列表/详情：详情缺失 404。
  - PUT 更新：缺失 404；body.id 必须等于路径 id（否则 400）；重新校验，失败 422。
  - DELETE：缺失 404；成功返回被删定义。

## 3. 运行 API 完整化

- `GET /api/v1/runs` 查询参数：`status`（Pending/Running/Succeeded/Failed/Cancelled，大小写不敏感）、`pipeline_id`、`page`（>=1）、`page_size`（1..100，默认 20）。排序保持 created_at 降序、id 升序；过滤后分页。
- `GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=N`：读取单步骤日志，返回 `LogChunk`；运行或步骤不存在 404；offset 非法/负数 400。
- 既有 `POST /api/v1/runs`（内联或 `pipeline_id`）与 `GET /api/v1/runs/{id}`、`/logs`、`/cancel` 保持。

## 4. 请求边界与状态码

| 情况 | status | code |
| --- | --- | --- |
| 请求体超过 `OPFORGE_MAX_BODY_BYTES`（默认 1048576） | 413 | `PAYLOAD_TOO_LARGE` |
| JSON 解析失败 | 400 | `INVALID_JSON` |
| JSON 合法但字段/类型/选项错误 | 400 | `VALIDATION_ERROR` |
| 流水线创建/更新语义校验失败 | 422 | `UNPROCESSABLE_ENTITY` |
| 已知路径错误方法 | 405 | `METHOD_NOT_ALLOWED` |
| Content-Type 非空且不含 `application/json`/`text/plain` | 415 | `UNSUPPORTED_MEDIA_TYPE` |
| 未知路由 | 404 | 既有 `ApiErrorEnvelope` `NOT_FOUND` |
| 内部错误 | 500 | `INTERNAL_ERROR` |

## 5. CLI 命令模型

- 全局：`--server <url>`（默认 `http://127.0.0.1:8080`，`OPFORGE_SERVER` 覆盖）、`--json`。
- 命令：
  - `version`
  - `operator list|get <id> [--version <ver>]|register --file <path>|activate <id> <ver>|deprecate <id> <ver>`
  - `pipeline validate --file <path>|save --file <path>|list|get <id>|delete <id>`
  - `run start (--file <path> | --pipeline-id <id>) [--run-id] [--timeout-ms] [--run-timeout-ms] [--max-retries]`
  - `run list [--status] [--pipeline-id] [--page] [--page-size]`
  - `run get <id>`
  - `run logs <id> [--offset N] [--step <step_id>]`
  - `run cancel <id>`
- 请求构建：
  - JSON 写请求带 `Content-Type: application/json`。
  - `pipeline save`：先 `POST /api/v1/pipelines`；若 409 则 `PUT /api/v1/pipelines/{id}`。
  - `run start --file`：解析文件为 `PipelineDefinition`，构造 `RunRequest` 序列化发送。
- 退出码：0 成功；1 通用错误/本地文件失败/API 4xx/`pipeline validate` 无效；2 参数错误；3 API 5xx 或连接失败。
- `--json`：原样输出 API 响应 JSON（`ApiResponse` 包装）；version 输出 `{"version":"<ver>"}`；本地/连接错误输出 `{"ok":false,"error":{"code":"...","message":"..."}}`。
