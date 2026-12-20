# 流水线 DSL、校验规则与执行计划（v0.1.4）

- 对应版本：`0.1.4`（Sprint 4）
- 规格包：[specs/004-sprint-0.1.4-pipeline-planning/spec.md](../specs/004-sprint-0.1.4-pipeline-planning/spec.md)
- 协议模型：[docs/protocol.md](protocol.md)
- 示例文件：`examples/pipelines/echo_and_count.json`

---

## 1. 流水线定义（PipelineDefinition）

```json
{
  "schema_version": "1.0",
  "id": "pipeline-echo-count",
  "name": "Echo and count",
  "description": "Echo input text then count characters",
  "steps": [
    {
      "id": "echo",
      "operator_ref": {"id": "echo"},
      "params": {"message": ["StringValue", "hello"]},
      "inputs": [{"name": "raw_text"}],
      "outputs": [{"name": "echoed_text"}]
    },
    {
      "id": "count",
      "operator_ref": {"id": "text.length"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [{"name": "echoed_text"}],
      "outputs": [{"name": "stats"}]
    }
  ],
  "edges": [
    {"from_step": "echo", "to_step": "count"}
  ]
}
```

### 字段说明

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `schema_version` | `String` | 当前固定 `"1.0"` |
| `id` / `name` / `description` | `String` | 流水线标识与展示信息 |
| `steps` | `Array[StepSpec]` | 步骤列表，至少一个步骤 |
| `edges` | `Array[StepEdge]` | DAG 有向边（`from_step -> to_step`） |

`StepSpec`：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `id` | `String` | 是 | 步骤唯一标识（非空、不重复） |
| `operator_ref` | `OperatorRef` | 是 | `{ "id": "..." }` 表示最新 active；`{ "id": "...", "version": "x.y.z" }` 指定版本 |
| `params` | `Map[String, ParamValue]` | 是 | 步骤参数（缺省由算子默认值填充） |
| `inputs` | `Array[DataRef]` | 是 | 输入数据引用（`name` + 可选 `media_type`） |
| `outputs` | `Array[DataRef]` | 是 | 输出数据引用 |
| `required_capabilities` | `Capabilities?` | 否 | 步骤必需能力（`cpu`/`gpu`），省略表示无要求 |

`PipelineDefinition` 提供两种构造方式：

- `PipelineDefinition::linear(id, name, steps)`：按步骤顺序生成相邻边 `s[i] -> s[i+1]`。
- 显式 DAG：设置 `steps` 与 `edges`（例如菱形 `a->b`, `a->c`, `b->d`, `c->d`）。

---

## 2. 校验规则

校验入口：

- `core.validate_pipeline(store, pipeline) -> ValidationReport`
- `core.validate_pipeline_with_options(store, pipeline, options)`
- `core.build_execution_plan(store, pipeline) -> Result[ExecutionPlan, ValidationReport]`

报告结构：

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

- `valid = errors.is_empty()`；仅 warnings 时 `valid=true`，仍可生成执行计划。
- 一次校验收集并返回全部可检测问题；每条含 `code`、`message`、`severity`，可定位时带 `step_id` 与 `field`。
- 校验/计划不修改注册表，同一输入重复调用结果一致。

### 2.1 算子解析

| 情况 | code | severity |
| --- | --- | --- |
| 算子 id 为空 / 算子不存在 | `OPERATOR_NOT_FOUND` | Error |
| 指定 `version` 不存在 | `OPERATOR_VERSION_NOT_FOUND` | Error |
| 未指定版本且该 id 无 active 版本 | `OPERATOR_NO_ACTIVE_VERSION` | Error |
| 指定版本为 `Draft` | `OPERATOR_NOT_ACTIVE` | Error |
| 指定版本为 `Deprecated` | `OPERATOR_DEPRECATED` | Warning |

未指定版本时选择版本号最高的 `Active` 版本（点分数字语义，缺失段补 0，非数字回退字典序）。

### 2.2 参数校验与默认值

复用 `shared.validate_params`，错误类型映射：

| ParamErrorKind | code |
| --- | --- |
| `MissingRequired` | `PARAM_MISSING_REQUIRED` |
| `UnknownParameter` | `PARAM_UNKNOWN` |
| `TypeMismatch` | `PARAM_TYPE_MISMATCH` |
| `EnumOutOfRange` | `PARAM_ENUM_OUT_OF_RANGE` |
| `RangeViolation` | `PARAM_RANGE_VIOLATION` |
| `PathInvalid` | `PARAM_PATH_INVALID` |

定位字段为 `params.<name>`。可选参数声明了 `default_value` 且步骤未提供时，执行计划的 `step_params` 自动补入默认值。

### 2.3 DAG 校验

| 情况 | code | severity |
| --- | --- | --- |
| 流水线无步骤 | `PIPELINE_EMPTY` | Error |
| 步骤 id 为空 | `STEP_ID_EMPTY` | Error |
| 步骤 id 重复 | `STEP_ID_DUPLICATE` | Error |
| 边端点不存在（悬空边） | `EDGE_ENDPOINT_NOT_FOUND` | Error |
| 边自环 | `EDGE_SELF_LOOP` | Error |
| 重复边 | `EDGE_DUPLICATE` | Warning |
| 存在环 | `DAG_CYCLE` | Error |
| 多步骤流水线中无任何边的步骤 | `STEP_ISOLATED` | Error（可配置忽略） |

- 孤立步骤：`ValidationOptions { allow_isolated_steps: true }` 时忽略；单步骤流水线不判定为孤立。
- 拓扑排序使用 Kahn 算法；就绪节点按**步骤声明顺序**优先，保证输出稳定。

### 2.4 数据引用契约

- 输入/输出名为空 → `DATA_REF_EMPTY`（Error）。
- 两个步骤（或同一步骤）声明相同输出名 → `DATA_OUTPUT_DUPLICATE`（Error）。
- 输入的查找规则：
  - 若没有任何步骤产出该名称，则视为**外部输入**（允许，绑定 `source_step=None`）；
  - 若有步骤产出该名称，则产出步骤必须是当前步骤的祖先（上游），否则 `DATA_INPUT_NOT_UPSTREAM`（Error）；
  - 若多个上游步骤产出同名数据，按步骤声明顺序选择第一个上游产出者。
- 输入声明与上游输出都声明了 `media_type` 且不一致 → `DATA_MEDIA_TYPE_MISMATCH`（Warning）。

### 2.5 能力声明检查

`StepSpec.required_capabilities` 与解析到的算子 `capabilities` 对照：

| 情况 | code | severity |
| --- | --- | --- |
| 要求 CPU 但算子 `capabilities.cpu=false` | `CAPABILITY_CPU_UNSUPPORTED` | Error |
| 要求 GPU 但算子 `capabilities.gpu=false` | `CAPABILITY_GPU_UNSUPPORTED` | Error |

---

## 3. 执行计划（ExecutionPlan）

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
    },
    {
      "step_id": "count",
      "operator_id": "text.length",
      "operator_version": "1.0.0",
      "runtime_kind": "Builtin"
    }
  ],
  "step_params": {
    "clean": {},
    "count": {"max_chars": ["IntValue", 5]}
  },
  "data_bindings": [
    {"step_id": "clean", "input_name": "raw_text"},
    {"step_id": "count", "input_name": "clean_text", "source_step": "clean"}
  ]
}
```

- `ordered_steps`：稳定拓扑序的已解析步骤，包含解析到的算子 id/版本与 `runtime_kind`。
- `step_params`：每个步骤的参数映射（已提供参数 + 默认值）。
- `data_bindings`：每个步骤输入的来源；`source_step` 省略（`None`）表示外部输入。
- `schema_version` 固定为当前 `SCHEMA_VERSION`。
- 只有 `valid=true` 时才会生成计划；存在错误时 `build_execution_plan` 返回 `Err(ValidationReport)`。

---

## 4. REST API

| 方法 | 路径 | 请求体 | 成功响应 | 失败场景 |
| --- | --- | --- | --- | --- |
| `POST` | `/api/v1/pipelines/validate` | `PipelineDefinition` | `200` `ApiResponse[ValidationReport]`（无效流水线也返回 200，`valid=false`） | 非法 JSON/模型 → `400 VALIDATION_ERROR` |
| `POST` | `/api/v1/pipelines/plan` | `PipelineDefinition` | `200` `ApiResponse[ExecutionPlan]` | 非法 JSON → `400 VALIDATION_ERROR`；存在校验错误 → `400 VALIDATION_ERROR`（message 含首个错误） |

接口错误响应统一为：

```json
{"ok": false, "error": {"code": "VALIDATION_ERROR", "message": "pipeline validation failed (1 error(s)): ..."}}
```

---

## 5. 限制与后续

- 本版本仅做声明式静态校验，不做跨步骤数据推断或复杂媒体类型兼容矩阵（0.2.x）。
- 执行计划只描述步骤顺序、参数与数据绑定；实际执行、并发、超时/取消/重试由 Sprint 5 执行引擎实现。
- 流水线可视化编辑不在 0.1.x 范围。
