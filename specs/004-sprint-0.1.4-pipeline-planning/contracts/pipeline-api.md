# 契约：流水线校验与执行计划 API（v0.1.4）

- 完整 DSL 文档：[docs/pipeline-dsl.md](../../../docs/pipeline-dsl.md)
- 协议模型：[docs/protocol.md](../../../docs/protocol.md)

## 1. 路由

| 方法 | 路径 | 说明 | 成功状态 |
| --- | --- | --- | --- |
| `POST` | `/api/v1/pipelines/validate` | 校验流水线，返回 `ValidationReport` | `200 OK` |
| `POST` | `/api/v1/pipelines/plan` | 校验并生成 `ExecutionPlan` | `200 OK` |

- 两个接口请求体均为 `PipelineDefinition` JSON。
- 非法 JSON / 角色不符 → `400 VALIDATION_ERROR`。
- `/validate` 即使 `valid=false` 也返回 `200` + `ApiResponse[ValidationReport]`，便于展示完整错误列表。
- `/plan` 在存在错误时返回 `400 VALIDATION_ERROR`，`error.message` 汇总首个问题；合法（含仅有警告）时返回 `200` + `ApiResponse[ExecutionPlan]`。

## 2. 响应示例

校验成功（`valid=true`，仅警告）：

```json
{
  "ok": true,
  "data": {
    "valid": true,
    "errors": [],
    "warnings": [
      {
        "code": "OPERATOR_DEPRECATED",
        "step_id": "count",
        "field": "operator_ref.version",
        "message": "operator 'text.length' version '0.9.0' is deprecated",
        "severity": "Warning"
      }
    ]
  }
}
```

校验失败（`valid=false`）：

```json
{
  "ok": true,
  "data": {
    "valid": false,
    "errors": [
      {
        "code": "PARAM_RANGE_VIOLATION",
        "step_id": "count",
        "field": "params.max_chars",
        "message": "value 0 is below minimum 1",
        "severity": "Error"
      }
    ],
    "warnings": []
  }
}
```

执行计划：

```json
{
  "ok": true,
  "data": {
    "schema_version": "1.0",
    "pipeline_id": "pipeline-1",
    "ordered_steps": [
      {
        "step_id": "clean",
        "operator_id": "text.trim",
        "operator_version": "1.0.0",
        "runtime_kind": "Builtin"
      }
    ],
    "step_params": {
      "clean": {}
    },
    "data_bindings": [
      {
        "step_id": "clean",
        "input_name": "raw_text"
      }
    ]
  }
}
```

## 3. 与既有接口的关系

- 既有 `/api/v1/operators*`、`/api/v1/health`、`/`、`/frontend.js` 与未知路由 `ApiErrorEnvelope` 契约不变。
- 新接口使用 `ApiResponse[T]` 与统一错误码映射。
