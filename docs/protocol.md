# opforge 协议与领域模型（schema 1.0）

本文档定义 `shared` 包中的公共领域模型、JSON 契约、参数校验与错误规范。实现见 `shared/`，黄金样例见 `shared/testdata/`，规格背景见 [specs/002-sprint-0.1.2-domain-protocol/spec.md](../specs/002-sprint-0.1.2-domain-protocol/spec.md)。

---

## 1. 版本与编码约定

- 当前常量：`SCHEMA_VERSION = "1.0"`；聚合模型（算子、流水线、运行记录）携带 `schema_version` 字段。
- 编码：UTF-8 JSON。
- 字段命名：`snake_case`。
- **可选字段为 `None` 时从 JSON 中省略**（`default_value`、`min_value`、`max_value`、`media_type`、`version`、`started_at`、`finished_at`、`error`、`step_id` 等）；反序列化缺失可选字段得到 `None`。
- **Int64 时间戳按十进制字符串编码**（避免 JS/JSON 精度损失），例如 `"created_at": "1700000000000"`。
- **枚举编码（MoonBit 派生 flat 风格）**：
  - 无载荷枚举：字符串，如 `"Active"`、`"Builtin"`、`"Failed"`。
  - 有载荷枚举：数组 `["Case", payload...]`，如 `["Enum", ["fast","slow"]]`、`["IntValue", 100]`、`["JsonValue", {...}]`。
- `Map[String, ParamValue]` 编码为 JSON 对象；`Array` 编码为 JSON 数组。
- 未知字段/缺失必填字段/非法枚举值均解析失败（抛结构化 `JsonDecodeError`），不静默降级。
- 向后兼容规则：新增字段必须可选；已有字段语义不变；破坏性结构变化提升 `schema_version` 或主版本号，并在 `CHANGELOG.md` Breaking 记录。

---

## 2. 参数模型（`shared/params.mbt`）

### 2.1 ParamType

| 枚举 | JSON | 说明 |
| --- | --- | --- |
| `String` | `"String"` | 字符串 |
| `Int` | `"Int"` | 整数（`Int32`） |
| `Float` | `"Float"` | 浮点数（`Double`） |
| `Bool` | `"Bool"` | 布尔值 |
| `Enum(Array[String])` | `["Enum", ["a","b"]]` | 限定枚举取值 |
| `Json` | `"Json"` | 任意 JSON 值 |
| `Path` | `"Path"` | 非空路径字符串 |

### 2.2 ParamValue

| 构造 | JSON | 对应 ParamType |
| --- | --- | --- |
| `StringValue(String)` | `["StringValue","x"]` | `String` |
| `IntValue(Int32)` | `["IntValue",42]` | `Int` |
| `FloatValue(Double)` | `["FloatValue",1.5]` | `Float` |
| `BoolValue(Bool)` | `["BoolValue",true]` | `Bool` |
| `EnumValue(String)` | `["EnumValue","fast"]` | `Enum` |
| `JsonValue(Json)` | `["JsonValue", {...}]` | `Json` |
| `PathValue(String)` | `["PathValue","data/in.txt"]` | `Path` |

### 2.3 ParamSpec

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `name` | `String` | 是 | 参数名（同一算子内唯一） |
| `param_type` | `ParamType` | 是 | 参数类型与枚举约束 |
| `required` | `Bool` | 是 | 是否必填 |
| `default_value` | `ParamValue?` | 否 | 缺失时的默认值 |
| `min_value` | `Double?` | 否 | `Int`/`Float` 下界（含） |
| `max_value` | `Double?` | 否 | `Int`/`Float` 上界（含） |
| `description` | `String` | 是 | 参数说明 |

### 2.4 校验函数

`validate_param_value(spec, value) -> ParamValidationError?`：校验单个值。

`validate_params(specs, provided) -> Array[ParamValidationError]`：校验参数表，行为：

1. 遍历 `specs`：
   - 提供的值按 `ParamSpec` 校验；
   - 未提供时：若有 `default_value` 则校验默认值；否则 `required=true` 返回 `MissingRequired`；`required=false` 通过；
2. 遍历 `provided`：不在 `specs` 中的键返回 `UnknownParameter`；
3. 返回全部错误（不因首个错误中断）。

`ParamErrorKind` 枚举（JSON 为对应字符串）：

| 枚举 | 含义 |
| --- | --- |
| `MissingRequired` | 必填参数缺失且无默认值 |
| `UnknownParameter` | 传入了未声明的参数 |
| `TypeMismatch` | 值类型与 `ParamType` 不匹配 |
| `EnumOutOfRange` | 值不在 `Enum` 允许列表 |
| `RangeViolation` | 数值超出 `min_value`/`max_value` |
| `PathInvalid` | 空路径/空白路径 |

`ParamValidationError`：`{ param_name, kind, message }`。

---

## 3. 算子模型（`shared/operator.mbt`）

### 3.1 枚举与能力

- `RuntimeKind`：`Builtin`（进程内实现）｜`Process`（子进程算子，Sprint 5 起实现执行适配）。
- `OperatorStatus`：`Draft`｜`Active`｜`Deprecated`。
- `Capabilities`：`{ cpu : Bool, gpu : Bool }`，声明所需/支持的硬件能力（0.1.x 仅元数据）。

### 3.2 OperatorDescriptor

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `schema_version` | `String` | 固定 `"1.0"`（当前） |
| `id` | `String` | 算子唯一标识（如 `text.length`） |
| `name` | `String` | 展示名称 |
| `version` | `String` | 版本号（同 id 可多版本） |
| `category` | `String` | 分类 |
| `modalities` | `Array[String]` | 模态列表（text/image/audio/...） |
| `description` | `String` | 描述 |
| `tags` | `Array[String]` | 标签 |
| `runtime_kind` | `RuntimeKind` | 执行类型 |
| `params` | `Array[ParamSpec]` | 参数定义 |
| `capabilities` | `Capabilities` | 能力声明 |
| `status` | `OperatorStatus` | 生命周期状态 |
| `created_at` / `updated_at` | `Int64` | 毫秒时间戳（JSON 为字符串） |
| `process_command` | `ProcessCommand?` | 可选（Sprint 5 新增）；进程算子命令模板 `{ program, args }`，省略时为 `None` |

构造函数：`OperatorDescriptor::new(id, name, version)` 提供安全默认值（`schema_version="1.0"`、`Builtin`、`Draft`、CPU 能力、空参数等）。

---

## 4. 流水线模型（`shared/pipeline.mbt`）

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `OperatorRef` | `id : String`，`version : String?` | 引用算子；`version=None` 表示最新 active 版本 |
| `DataRef` | `name : String`，`media_type : String?` | 步骤间数据引用 |
| `StepSpec` | `id`，`operator_ref`，`params : Map[String, ParamValue]`，`inputs : Array[DataRef]`，`outputs : Array[DataRef]`，`required_capabilities : Capabilities?` | 单个步骤（可选能力要求省略时为 `None`，Sprint 4 新增） |
| `StepEdge` | `from_step : String`，`to_step : String` | DAG 有向边 |
| `PipelineDefinition` | `schema_version`，`id`，`name`，`description`，`steps`，`edges` | 流水线定义 |

两种表达：

- **线性流水线**：使用 `PipelineDefinition::linear(id, name, steps)`，自动按步骤顺序生成相邻边（`s1 -> s2 -> ...`）。
- **DAG 流水线**：使用 `PipelineDefinition::new` 后显式设置 `steps` 与 `edges`。

静态校验（引用完整性、环检测、参数校验、能力检查、拓扑排序）在 Sprint 4 实现；Sprint 2 只冻结模型与契约。

---

## 5. 运行模型（`shared/run.mbt`）

| 类型 | 字段/枚举 | 说明 |
| --- | --- | --- |
| `RunStatus` | `Pending`｜`Running`｜`Succeeded`｜`Failed`｜`Cancelled` | 运行与步骤状态 |
| `LogLevel` | `Debug`｜`Info`｜`Warn`｜`Error` | 日志级别 |
| `ErrorSummary` | `code : String`，`message : String`，`step_id : String?` | 失败摘要 |
| `StepRun` | `step_id`，`status`，`started_at : Int64?`，`finished_at : Int64?`，`output_refs : Array[DataRef]`，`error : ErrorSummary?`，`attempts : Int32` | 步骤执行记录 |
| `RunRecord` | `schema_version`，`id`，`pipeline_id`，`status`，`created_at : Int64`，`started_at/ finished_at : Int64?`，`steps : Array[StepRun]`，`error : ErrorSummary?` | 一次流水线运行记录 |
| `LogEvent` | `run_id`，`step_id : String?`，`timestamp : Int64`，`level`，`message` | 结构化日志事件 |

时间戳均为 Unix 毫秒、JSON 编码为十进制字符串。状态迁移规则由执行引擎（Sprint 5）实现，模型只约束取值集合。

---

## 6. 统一错误与响应包装（`shared/error.mbt`）

### 6.1 ErrorCode

| 枚举 | 线上字符串（JSON） | 语义 |
| --- | --- | --- |
| `ValidationError` | `"VALIDATION_ERROR"` | 参数/输入校验失败 |
| `InvalidJson` | `"INVALID_JSON"` | 请求体不是合法 JSON |
| `NotFound` | `"NOT_FOUND"` | 资源/路由/算子不存在 |
| `MethodNotAllowed` | `"METHOD_NOT_ALLOWED"` | 已知路径方法不支持 |
| `Conflict` | `"CONFLICT"` | 版本/状态冲突 |
| `PayloadTooLarge` | `"PAYLOAD_TOO_LARGE"` | 请求体超过大小限制 |
| `UnsupportedMediaType` | `"UNSUPPORTED_MEDIA_TYPE"` | Content-Type 不支持 |
| `UnprocessableEntity` | `"UNPROCESSABLE_ENTITY"` | 流水线语义校验失败 |
| `ExecutionFailed` | `"EXECUTION_FAILED"` | 算子或步骤执行失败 |
| `Timeout` | `"TIMEOUT"` | 超时 |
| `Cancelled` | `"CANCELLED"` | 用户/系统取消 |
| `InternalError` | `"INTERNAL_ERROR"` | 内部错误 |

提供 `ErrorCode::as_code() -> String`、`ErrorCode::from_code(String) -> ErrorCode?`；`ToJson` 输出上表字符串，`FromJson` 拒绝未知码与非字符串。

### 6.2 OpforgeError

```json
{"code": "NOT_FOUND", "message": "operator not found"}
```

构造函数：`new(code, message)` 及 `validation` / `invalid_json` / `not_found` / `method_not_allowed` / `conflict` / `payload_too_large` / `unsupported_media_type` / `unprocessable_entity` / `execution_failed` / `timeout` / `cancelled` / `internal`。

### 6.3 ApiResponse[T]

统一响应包装（泛型）：

- 成功：`ApiResponse::success(data)` → `{"ok":true,"data":...}`（`error` 省略）
- 失败：`ApiResponse::failure(error)` → `{"ok":false,"error":{"code":"...","message":"..."}}`（`data` 省略）

字段：`ok : Bool`、`data : T?`、`error : OpforgeError?`。反序列化缺失必填 `ok` 或 `error.code` 非法会失败。

### 6.4 与 Sprint 1 错误契约的关系

- Sprint 1 既有接口（`GET /api/v1/health` 及其 404/503）继续使用 `ApiError` / `ApiErrorEnvelope`（`{"error":{"code","message"}}`），保持已有契约兼容，不破坏既有前端与测试。
- 新增协议统一使用 `OpforgeError` / `ApiResponse[T]`；错误码表以 `ErrorCode` 为准。后续 Sprint 在新接口中采用 `ApiResponse`，并在需要时按版本演进兼容旧形状。

---

## 7. 黄金样例与验证

`shared/testdata/` 下的文件是协议的黄金样例：

| 文件 | 模型 |
| --- | --- |
| `operator_descriptor.json` | `OperatorDescriptor`（含 `ParamSpec` 与 `ParamValue`） |
| `pipeline_definition.json` | 线性 `PipelineDefinition` |
| `run_record.json` | 含成功/失败步骤的 `RunRecord` |
| `api_response_success.json` | `ApiResponse[String]` 成功 |
| `api_response_failure.json` | `ApiResponse[String]` 失败 |

验证方式：

```bash
moon test --deny-warn --target native shared
moon test --deny-warn --target native backend --filter "golden"
```

`shared/*_test.mbt` 覆盖所有公共类型 JSON 往返、缺字段/非法 JSON/非法枚举失败与参数校验矩阵；`backend/golden_wbtest.mbt` 读取 `shared/testdata/` 并与模型编码/解码结果比对。

---

## 8. 示例

```json
{
  "schema_version": "1.0",
  "id": "pipeline-1",
  "name": "Trim and count",
  "description": "",
  "steps": [
    {
      "id": "clean",
      "operator_ref": {"id": "text.trim", "version": "1.0.0"},
      "params": {},
      "inputs": [{"name": "raw_text"}],
      "outputs": [{"name": "clean_text"}]
    }
  ],
  "edges": []
}
```
---

## 9. 注册表与持久化协议（v0.1.3，`shared/registry.mbt`）

### 9.1 OperatorListResult

列表分页结果：

```json
{
  "items": [ ...OperatorDescriptor... ],
  "total": 3,
  "page": 1,
  "page_size": 20
}
```

- `items`：当前页的算子描述符数组。
- `total`：筛选后的总条数（不是当前页条数）。
- `page >= 1`，`1 <= page_size <= 100`。
- 排序规则：`id` 字典序升序；同 `id` 版本号降序（点分数字版本语义）。

### 9.2 OperatorSnapshot

持久化快照（`data/operators.json`，可用 `OPFORGE_DATA_DIR` 覆盖目录）：

```json
{
  "schema_version": "1.0",
  "operators": [ ...OperatorDescriptor... ]
}
```

- 写入采用临时文件 `operators.json.tmp` + 原子 `rename`。
- 加载校验：`schema_version` 非空、每个描述符合法、`(id, version)` 不重复。
- 损坏文件：备份为 `operators.json.corrupt`，输出可读日志，并以空库继续（不崩溃）。
- 每个 `id` 最多一个 `Active` 版本；新 active 产生时同 id 旧 active 自动变为 `Deprecated`。

### 9.3 REST API

算子注册表接口详见 [docs/api-operators.md](api-operators.md)。所有新接口使用 `ApiResponse[T]` 包装，错误码与 HTTP 状态映射见接口文档；既有 `/api/v1/health`、`/`、`/frontend.js` 与未知路由的 `ApiErrorEnvelope` 契约保持不变。

### 9.4 种子数据

- `examples/operators/text_length.json`：`text.length`（`Builtin`，`Active`）。
- `examples/operators/echo.json`：`echo`（`Process`，`Active`）。
- 仅在注册表为空且未设置 `OPFORGE_NO_SEED=1/true` 时写入。
---

## 10. 校验报告与执行计划协议（v0.1.4，`shared/planning.mbt`）

校验与计划规则详见 [docs/pipeline-dsl.md](pipeline-dsl.md)。

### 10.1 ValidationReport / ValidationIssue

```json
{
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
```

- `ValidationSeverity`：`"Error"` / `"Warning"`。
- `ValidationIssue`：`code`、`step_id?`、`field?`、`message`、`severity`；可选字段为 `None` 时省略。
- `ValidationReport`：`valid`（`errors` 为空即 true）、`errors`、`warnings`。

### 10.2 ExecutionPlan

```json
{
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
```

- `PlannedStep`：`step_id`、`operator_id`、`operator_version`、`runtime_kind`。
- `DataBinding`：`step_id`、`input_name`、`source_step?`（省略表示外部输入）。
- `step_params`：`Map[String, Map[String, ParamValue]]`，包含步骤参数与填充的默认值。
- `ordered_steps` 为按步骤声明顺序稳定排序的拓扑序。
---

## 11. 运行提交与日志协议（v0.1.5，`shared/execution.mbt`）

执行模型、数据目录布局、子进程算子契约与错误码详见 [docs/execution.md](execution.md)。

### 11.1 ProcessCommand

```json
{
  "program": "git",
  "args": ["-C", "{data_dir}/repo", "bundle", "create", "{output_dir}/out.bundle", "--all"]
}
```

- `program` 与 `args` 直接作为 argv 执行，不经过 shell；占位符见执行文档。
- 作为 `OperatorDescriptor.process_command` 可选字段保存；旧 JSON 省略该字段时解码为 `None`。

### 11.2 RunRequest

```json
{
  "run_id": "run-1",
  "pipeline_id": "saved-pipeline",
  "pipeline": null,
  "timeout_ms": 1000,
  "run_timeout_ms": 5000,
  "max_retries": 2
}
```

- 全部字段可选；`pipeline` 与 `pipeline_id` 至少提供一个。
- `timeout_ms`（步骤超时）、`run_timeout_ms`（运行总超时）须为正整数；`max_retries` 须非负。
- 运行接口详见 [specs/005-sprint-0.1.5-execution-engine/contracts/run-api.md](../specs/005-sprint-0.1.5-execution-engine/contracts/run-api.md)。

### 11.3 LogChunk

```json
{
  "run_id": "run-1",
  "offset": 0,
  "next_offset": 123,
  "content": "...",
  "eof": true
}
```

- 按 `offset` 从步骤日志顺序拼接结果中读取增量；`eof` 在运行终态且已读到当前日志末尾时为 `true`。

### 11.4 RunListResult（v0.1.6）

`GET /api/v1/runs` 的分页/过滤结果模型：

```json
{
  "items": [ ...RunRecord... ],
  "total": 3,
  "page": 1,
  "page_size": 20
}
```

- 支持查询参数 `status`（`Pending|Running|Succeeded|Failed|Cancelled`，大小写不敏感）、`pipeline_id`、`page`（>=1）、`page_size`（1..100）。
- 排序保持 `created_at` 降序、`id` 升序；过滤后分页。
- `GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=` 返回单步骤 `LogChunk`（同全运行日志结构）。

### 11.5 运行数据目录

- `runs/<run_id>/run.json`：`RunRecord`（原子写）。
- `runs/<run_id>/logs/<step_id>.log`：步骤日志（追加）。
- `runs/<run_id>/steps/<step_id>/{input,output}`：数据文件目录。
- `runs/<run_id>/cancel`：取消标记。
- `inputs/<name>`：外部输入；`pipelines/<pipeline_id>.json`：保存的流水线。
