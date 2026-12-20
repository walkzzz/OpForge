# 契约：共享协议（v0.1.2）

- 完整协议文档：[docs/protocol.md](../../../docs/protocol.md)
- 黄金样例目录：`shared/testdata/`

## 1. JSON 编解码约定

| 约定 | 规则 |
| --- | --- |
| 字段命名 | `snake_case` |
| 可选字段为 None | JSON 中省略；解码缺失为 `None` |
| 必填字段缺失 | 解码失败（`JsonDecodeError`，不 panic） |
| Int64 | 十进制字符串 |
| 无载荷枚举 | JSON 字符串，如 `"Active"` |
| 有载荷枚举 | JSON 数组 `["Case", payload...]`，如 `["IntValue", 100]` |
| Map[String, ...] | JSON 对象 |
| 未知错误码/枚举值 | 解码失败 |

## 2. 错误码映射

| ErrorCode | 线上字符串 |
| --- | --- |
| `ValidationError` | `VALIDATION_ERROR` |
| `NotFound` | `NOT_FOUND` |
| `Conflict` | `CONFLICT` |
| `ExecutionFailed` | `EXECUTION_FAILED` |
| `Timeout` | `TIMEOUT` |
| `Cancelled` | `CANCELLED` |
| `InternalError` | `INTERNAL_ERROR` |

## 3. 响应包装

成功：

```json
{"ok": true, "data": ...}
```

失败：

```json
{"ok": false, "error": {"code": "NOT_FOUND", "message": "..."}}
```

## 4. 黄金样例文件清单

- `shared/testdata/operator_descriptor.json`
- `shared/testdata/pipeline_definition.json`
- `shared/testdata/run_record.json`
- `shared/testdata/api_response_success.json`
- `shared/testdata/api_response_failure.json`

契约变更时必须同步更新 `docs/protocol.md`、黄金样例、`shared/*_test.mbt` 与 `CHANGELOG.md`。
