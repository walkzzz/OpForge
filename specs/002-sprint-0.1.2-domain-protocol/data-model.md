# 数据模型：Sprint 2 共享领域模型与协议

完整字段语义与 JSON 示例见 [docs/protocol.md](../../docs/protocol.md)。本文件列出类型清单、不变量与关系。

## 1. 类型清单（`shared`）

| 文件 | 类型 |
| --- | --- |
| `shared/version.mbt` | `OPFORGE_VERSION`、`SCHEMA_VERSION` |
| `shared/params.mbt` | `ParamType`、`ParamValue`、`ParamSpec`、`ParamErrorKind`、`ParamValidationError`、`validate_param_value`、`validate_params` |
| `shared/operator.mbt` | `RuntimeKind`、`OperatorStatus`、`Capabilities`、`OperatorDescriptor` |
| `shared/pipeline.mbt` | `OperatorRef`、`DataRef`、`StepSpec`、`StepEdge`、`PipelineDefinition` |
| `shared/run.mbt` | `RunStatus`、`LogLevel`、`ErrorSummary`、`StepRun`、`RunRecord`、`LogEvent` |
| `shared/error.mbt` | 既有 `ApiError`/`ApiErrorEnvelope` + 新增 `ErrorCode`、`OpforgeError`、`ApiResponse[T]` |

## 2. 关键不变量

- `schema_version`：`OperatorDescriptor`、`PipelineDefinition`、`RunRecord` 必须携带；默认构造器使用 `SCHEMA_VERSION = "1.0"`。
- `ParamSpec`：
  - `param_type=Enum(values)` 时，合法 `ParamValue` 必须是 `EnumValue(v)` 且 `values.contains(v)`；
  - `Int`/`Float` 的值必须落在 `[min_value, max_value]`（若给出）；
  - `Path` 值 trim 后非空；
  - 缺失参数：有默认值则校验默认值；无默认值且 `required=true` 返回 `MissingRequired`；
  - 传入未声明键返回 `UnknownParameter`；错误一次全部返回。
- `PipelineDefinition`：
  - `linear` 构造器按步骤顺序生成 `steps[i].id -> steps[i+1].id` 边；
  - DAG 通过显式 `edges` 表达；步骤 id 唯一性、环检测、引用完整性由 Sprint 4 校验器实现。
- `RunRecord`/`StepRun`：
  - 状态取值为 `Pending`/`Running`/`Succeeded`/`Failed`/`Cancelled`（状态迁移规则由 Sprint 5 执行引擎约束）；
  - 时间戳为 Unix 毫秒 `Int64`，JSON 编码为十进制字符串；
  - `ErrorSummary.code` 为字符串错误码（与 `ErrorCode` 语义一致）。
- `ErrorCode`：枚举与线上字符串一一映射；未知字符串解码失败。
- `ApiResponse[T]`：`ok=true` 时 `data` 存在；`ok=false` 时 `error` 存在；序列化省略 `None` 字段。

## 3. 关系图

```text
OperatorDescriptor 1 ── * ParamSpec ── 1 ParamType
                              │
                              └── ParamValue?

PipelineDefinition 1 ── * StepSpec ── 1 OperatorRef
        │                    ├── * ParamValue (by name)
        │                    ├── * DataRef (inputs)
        │                    └── * DataRef (outputs)
        └── * StepEdge

RunRecord 1 ── * StepRun ── * DataRef (output_refs)
        │              └── ErrorSummary?
        ├── ErrorSummary?
        └── LogEvent* (by run_id，独立流)

ApiResponse[T] ── T? | OpforgeError?
OpforgeError ── ErrorCode + message
```

## 4. 黄金样例

| 文件 | 模型 |
| --- | --- |
| `shared/testdata/operator_descriptor.json` | `OperatorDescriptor`（含 `ParamSpec`/`ParamValue`） |
| `shared/testdata/pipeline_definition.json` | 线性 `PipelineDefinition` |
| `shared/testdata/run_record.json` | 失败 `RunRecord`（含 Succeeded/Failed 步骤） |
| `shared/testdata/api_response_success.json` | `ApiResponse[String]` 成功 |
| `shared/testdata/api_response_failure.json` | `ApiResponse[String]` 失败 |
