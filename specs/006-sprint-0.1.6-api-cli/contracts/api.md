# 契约：完整 REST API（v0.1.6）

- 完整接口文档：[docs/api.md](../../../docs/api.md)
- 协议模型：[docs/protocol.md](../../../docs/protocol.md)

## 1. 路由总表

| 方法 | 路径 | 说明 | 成功状态 |
| --- | --- | --- | --- |
| GET | `/api/v1/health` | 健康检查 | 200 |
| POST | `/api/v1/operators` | 注册算子 | 201 |
| GET | `/api/v1/operators` | 算子列表（筛选/分页） | 200 |
| GET | `/api/v1/operators/{id}` | 最新 active | 200 |
| GET | `/api/v1/operators/{id}/versions/{ver}` | 指定版本 | 200 |
| PUT | `/api/v1/operators/{id}/versions/{ver}` | 更新草稿 | 200 |
| POST | `/api/v1/operators/{id}/versions/{ver}/activate` | 激活 | 200 |
| POST | `/api/v1/operators/{id}/versions/{ver}/deprecate` | 废弃 | 200 |
| DELETE | `/api/v1/operators/{id}/versions/{ver}` | 删除草稿 | 200 |
| POST | `/api/v1/pipelines` | 创建流水线（先校验） | 201 |
| GET | `/api/v1/pipelines` | 流水线列表 | 200 |
| GET | `/api/v1/pipelines/{id}` | 流水线详情 | 200 |
| PUT | `/api/v1/pipelines/{id}` | 更新流水线（重新校验） | 200 |
| DELETE | `/api/v1/pipelines/{id}` | 删除流水线 | 200 |
| POST | `/api/v1/pipelines/validate` | 校验流水线 | 200 |
| POST | `/api/v1/pipelines/plan` | 生成执行计划 | 200 |
| POST | `/api/v1/runs` | 提交运行（内联或 `pipeline_id`） | 200 |
| GET | `/api/v1/runs` | 运行列表（过滤/分页） | 200 |
| GET | `/api/v1/runs/{id}` | 运行详情 | 200 |
| GET | `/api/v1/runs/{id}/logs?offset=` | 全运行日志增量 | 200 |
| GET | `/api/v1/runs/{id}/steps/{step_id}/logs?offset=` | 单步骤日志增量 | 200 |
| POST | `/api/v1/runs/{id}/cancel` | 取消运行 | 200 |

## 2. 状态码与错误码

| status | code | 场景 |
| --- | --- | --- |
| 400 | `INVALID_JSON` | JSON 解析失败 |
| 400 | `VALIDATION_ERROR` | 字段/参数/分页/Content-Type 之外的请求校验失败 |
| 404 | `NOT_FOUND` | 资源/步骤不存在；未知路由（`ApiErrorEnvelope`） |
| 405 | `METHOD_NOT_ALLOWED` | 已知路径方法不支持 |
| 409 | `CONFLICT` | 重复创建/运行 id、非法状态迁移 |
| 413 | `PAYLOAD_TOO_LARGE` | 请求体超过限制 |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | Content-Type 不支持 |
| 422 | `UNPROCESSABLE_ENTITY` | 流水线创建/更新语义校验失败 |
| 500 | `INTERNAL_ERROR` / `EXECUTION_FAILED` | 内部/执行错误 |

说明：未知路由保留 Sprint 1 的 `ApiErrorEnvelope`（`{"error":{"code":"NOT_FOUND","message":"..."}}`）兼容既有接口；其余 API 统一使用 `ApiResponse[T]`。

## 3. 请求体限制与 Content-Type

- 默认最大请求体 1,048,576 字节；环境变量 `OPFORGE_MAX_BODY_BYTES` 可覆盖（非正数/非法值回退默认）。
- 超限返回 413 `PAYLOAD_TOO_LARGE`。
- JSON 解析失败返回 400 `INVALID_JSON`。
- Content-Type 为空接受；包含 `application/json` 或 `text/plain` 接受；否则 415 `UNSUPPORTED_MEDIA_TYPE`。

## 4. 流水线 CRUD 示例

创建：

```http
POST /api/v1/pipelines
Content-Type: application/json

{ ...PipelineDefinition... }
```

- 201：`{"ok":true,"data":{...}}`
- 409：已存在同 id
- 422：流水线校验失败（message 含首个校验问题）

更新：`PUT /api/v1/pipelines/{id}` 要求 body.id 与路径一致；缺失 404；重新校验失败 422。
删除：`DELETE /api/v1/pipelines/{id}` 返回被删除定义；缺失 404。

## 5. 运行列表与步骤日志

`GET /api/v1/runs?status=Active?`（状态取 `Pending|Running|Succeeded|Failed|Cancelled`，大小写不敏感）`&pipeline_id=...&page=1&page_size=20`

```json
{
  "ok": true,
  "data": {
    "items": [ ...RunRecord... ],
    "total": 3,
    "page": 1,
    "page_size": 20
  }
}
```

`GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=0` 返回 `LogChunk`（同 `/runs/{id}/logs`）。
