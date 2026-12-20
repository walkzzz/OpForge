# 契约：算子注册表 REST API（v0.1.3）

- 完整接口文档：[docs/api-operators.md](../../../docs/api-operators.md)
- 统一响应包装：`ApiResponse[T]`

## 1. 路由表

| 方法 | 路径 | 说明 | 成功状态 |
| --- | --- | --- | --- |
| POST | `/api/v1/operators` | 注册算子版本 | 201 |
| GET | `/api/v1/operators` | 列表筛选与分页 | 200 |
| GET | `/api/v1/operators/{id}` | 最新 active 版本 | 200 |
| GET | `/api/v1/operators/{id}/versions/{ver}` | 指定版本详情 | 200 |
| PUT | `/api/v1/operators/{id}/versions/{ver}` | 更新 draft 版本 | 200 |
| POST | `/api/v1/operators/{id}/versions/{ver}/activate` | 激活 draft | 200 |
| POST | `/api/v1/operators/{id}/versions/{ver}/deprecate` | 废弃 active | 200 |
| DELETE | `/api/v1/operators/{id}/versions/{ver}` | 删除 draft | 200 |

保留既有：`GET /api/v1/health`、`GET /`、`GET /frontend.js`；未知路由返回 404 `ApiErrorEnvelope`。

## 2. Query 参数（GET /api/v1/operators）

| 参数 | 类型 | 默认 | 约束 |
| --- | --- | --- | --- |
| `category` | string | 无 | 精确匹配 |
| `modality` | string | 无 | `modalities` 包含 |
| `tag` | string | 无 | `tags` 包含 |
| `status` | string | 无 | `Draft`/`Active`/`Deprecated`（大小写不敏感可接受） |
| `keyword` | string | 无 | 匹配 id/name/description/tags 子串 |
| `page` | int | 1 | `>= 1` |
| `page_size` | int | 20 | `1..100` |

非法分页/非法 status → 400 `VALIDATION_ERROR`。

## 3. 请求/响应示例

注册请求：

```json
POST /api/v1/operators
{
  "schema_version": "1.0",
  "id": "text.upper",
  "name": "Text Upper",
  "version": "1.0.0",
  "category": "text",
  "modalities": ["text"],
  "description": "Uppercase text",
  "tags": ["text"],
  "runtime_kind": "Builtin",
  "params": [],
  "capabilities": {"cpu": true, "gpu": false},
  "status": "Draft",
  "created_at": "1700000000000",
  "updated_at": "1700000000000"
}
```

成功响应（201）：

```json
{"ok": true, "data": { "schema_version": "1.0", "id": "text.upper", ... }}
```

列表响应（200）：

```json
{
  "ok": true,
  "data": {
    "items": [ ... ],
    "total": 2,
    "page": 1,
    "page_size": 20
  }
}
```

失败响应：

```json
{"ok": false, "error": {"code": "CONFLICT", "message": "..."}}
```

## 4. 错误码与 HTTP 状态映射

| ErrorCode | HTTP | 典型场景 |
| --- | --- | --- |
| `VALIDATION_ERROR` | 400 | JSON 非法、字段缺失、参数非法、分页非法 |
| `NOT_FOUND` | 404 | 算子/版本不存在、未知路由 |
| `CONFLICT` | 409 | 重复注册、非法状态迁移、非 draft 更新/删除 |
| `EXECUTION_FAILED` | 500 | 运行时执行错误（后续） |
| `TIMEOUT` | 408 | 超时（后续） |
| `CANCELLED` | 409 | 取消（后续） |
| `INTERNAL_ERROR` | 500 | 存储读写失败等内部错误 |

所有 API 成功/失败体均使用 `ApiResponse[T]`；未知路由保留既有 `ApiErrorEnvelope`（`{"error":{"code","message"}}`）以兼容 v0.1.1/v0.1.2 测试。

## 5. 持久化与种子契约

- 数据文件：`{OPFORGE_DATA_DIR:-data}/operators.json`。
- 写入为临时文件 + 原子 rename。
- 损坏文件：备份为 `operators.json.corrupt`，日志输出可读错误，服务以空库继续。
- 种子：空库且未设置 `OPFORGE_NO_SEED=1/true` 时写入 `examples/operators/text_length.json` 与 `echo.json`。
