# 契约：运行 API（v0.1.5）

- 完整文档：[docs/execution.md](../../../docs/execution.md)

## 1. 路由

| 方法 | 路径 | 说明 | 成功状态 |
| --- | --- | --- | --- |
| `POST` | `/api/v1/runs` | 提交流水线（直接 DSL 或 `RunRequest`），同步执行并返回最终 `RunRecord` | `200 OK` |
| `GET` | `/api/v1/runs` | 运行列表（按 `created_at` 降序、id 升序） | `200 OK` |
| `GET` | `/api/v1/runs/{id}` | 运行详情 | `200 OK` |
| `GET` | `/api/v1/runs/{id}/logs?offset=N` | 增量日志（`LogChunk`） | `200 OK` |
| `POST` | `/api/v1/runs/{id}/cancel` | 写入取消标记并返回当前记录 | `200 OK` |

既有 `/api/v1/operators*`、`/api/v1/pipelines/*`、`/api/v1/health` 与静态路由契约不变。

## 2. 请求体

直接 `PipelineDefinition`：

```json
{
  "schema_version": "1.0",
  "id": "pipeline-count-text",
  "name": "Count text",
  "description": "",
  "steps": [ ... ],
  "edges": []
}
```

或 `RunRequest` 包装：

```json
{
  "run_id": "run-1",
  "pipeline_id": "saved-pipeline",
  "pipeline": null,
  "timeout_ms": 1500,
  "run_timeout_ms": 5000,
  "max_retries": 2
}
```

- `pipeline` 与 `pipeline_id` 二选一；`pipeline_id` 从 `{data_dir}/pipelines/<id>.json` 读取。
- `run_id` 省略时自动生成；显式指定且已存在返回 `409 CONFLICT`。
- `timeout_ms` 步骤级超时（毫秒）；`run_timeout_ms` 运行级总超时；均须 > 0。
- `max_retries` 失败后的重试次数（默认 0，需 >= 0）。

## 3. 响应示例

最终运行记录：

```json
{
  "ok": true,
  "data": {
    "schema_version": "1.0",
    "id": "run-1",
    "pipeline_id": "pipeline-count-text",
    "status": "Succeeded",
    "created_at": "1700000000000",
    "started_at": "1700000000000",
    "finished_at": "1700000000100",
    "steps": [
      {
        "step_id": "count",
        "status": "Succeeded",
        "started_at": "1700000000010",
        "finished_at": "1700000000090",
        "output_refs": [{"name": "stats"}],
        "attempts": 1
      }
    ]
  }
}
```

日志增量：

```json
{
  "ok": true,
  "data": {
    "run_id": "run-1",
    "offset": 0,
    "next_offset": 123,
    "content": "[attempt 1] step 'count' started\n...",
    "eof": true
  }
}
```

## 4. 错误映射

| ErrorCode | HTTP | 场景 |
| --- | --- | --- |
| `VALIDATION_ERROR` | `400` | 非法 JSON、请求缺少 pipeline/pipeline_id、选项非法、流水线校验失败、offset 非法 |
| `NOT_FOUND` | `404` | 运行或保存的流水线不存在 |
| `CONFLICT` | `409` | 重复 `run_id` |
| `INTERNAL_ERROR` | `500` | 运行记录/存储读写失败或损坏 |

执行期失败（进程非零退出、超时、取消、输出缺失等）会记录在 `RunRecord.status/error` 与 `StepRun.error` 中，接口仍返回 `200` + 最终记录。

## 5. 并发取消

`POST /api/v1/runs` 同步等待执行完成；另一连接可在运行期间调用 `POST /api/v1/runs/{id}/cancel` 写入 `{data_dir}/runs/<id>/cancel`。执行器在步骤前及进程轮询期间检查该标记，终止当前子进程并返回 `Cancelled` 记录。
