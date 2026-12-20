# 数据模型：Sprint 4 流水线校验与执行计划

## 1. 类型清单（`shared/planning.mbt`）

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `ValidationSeverity` | `Error` / `Warning` | 问题严重级别 |
| `ValidationIssue` | `code : String`、`step_id : String?`、`field : String?`、`message : String`、`severity : ValidationSeverity` | 单条校验问题 |
| `ValidationReport` | `valid : Bool`、`errors : Array[ValidationIssue]`、`warnings : Array[ValidationIssue]` | 校验报告；`valid = errors.is_empty()` |
| `PlannedStep` | `step_id`、`operator_id`、`operator_version`、`runtime_kind : RuntimeKind` | 拓扑序中的已解析步骤 |
| `DataBinding` | `step_id`、`input_name`、`source_step : String?` | 输入数据绑定，`source_step=None` 表示外部输入 |
| `ExecutionPlan` | `schema_version`、`pipeline_id`、`ordered_steps`、`step_params : Map[String, Map[String, ParamValue]]`、`data_bindings` | 可直接被运行时消费的执行计划 |

`StepSpec` 新增可选字段：

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `required_capabilities` | `Capabilities?` | 否 | 步骤必需硬件能力（`None` 表示无要求；缺失 JSON 解码为 `None`） |

## 2. 核心 API（`core/validation.mbt`）

- `ValidationOptions { allow_isolated_steps : Bool }`（默认 `false`）
- `validate_pipeline(store, pipeline) -> ValidationReport`
- `validate_pipeline_with_options(store, pipeline, options) -> ValidationReport`
- `build_execution_plan(store, pipeline) -> Result[ExecutionPlan, ValidationReport]`
- `build_execution_plan_with_options(store, pipeline, options) -> Result[ExecutionPlan, ValidationReport]`

## 3. 错误码与警告码

| code | severity | 定位 | 说明 |
| --- | --- | --- | --- |
| `PIPELINE_EMPTY` | Error | field `steps` | 流水线无步骤 |
| `STEP_ID_EMPTY` | Error | step_id（空）/ field `steps.<i>.id` | 步骤 id 为空 |
| `STEP_ID_DUPLICATE` | Error | step_id / field `steps.<i>.id` | 步骤 id 重复 |
| `STEP_ISOLATED` | Error | step_id | 多步骤流水线中无任何边（可配置忽略） |
| `EDGE_ENDPOINT_NOT_FOUND` | Error | field `edges.<i>.from_step`/`to_step` | 悬空边 |
| `EDGE_SELF_LOOP` | Error | step_id / field `edges.<i>` | 自环 |
| `EDGE_DUPLICATE` | Warning | field `edges.<i>` | 重复边 |
| `DAG_CYCLE` | Error | step_id（剩余节点之一） | 存在环 |
| `OPERATOR_NOT_FOUND` | Error | step_id / field `operator_ref.id` | 算子不存在 |
| `OPERATOR_NO_ACTIVE_VERSION` | Error | step_id / field `operator_ref.id` | 无 active 版本 |
| `OPERATOR_VERSION_NOT_FOUND` | Error | step_id / field `operator_ref.version` | 指定版本不存在 |
| `OPERATOR_NOT_ACTIVE` | Error | step_id / field `operator_ref.version` | 指定版为 draft |
| `OPERATOR_DEPRECATED` | Warning | step_id / field `operator_ref.version` | 指定版已废弃 |
| `PARAM_MISSING_REQUIRED` | Error | step_id / field `params.<name>` | 必填缺失 |
| `PARAM_UNKNOWN` | Error | step_id / field `params.<name>` | 未知参数 |
| `PARAM_TYPE_MISMATCH` | Error | step_id / field `params.<name>` | 类型不符 |
| `PARAM_ENUM_OUT_OF_RANGE` | Error | step_id / field `params.<name>` | 枚举越界 |
| `PARAM_RANGE_VIOLATION` | Error | step_id / field `params.<name>` | 数值越界 |
| `PARAM_PATH_INVALID` | Error | step_id / field `params.<name>` | 空路径 |
| `DATA_REF_EMPTY` | Error | step_id / field `inputs.<i>.name`/`outputs.<i>.name` | 数据名为空 |
| `DATA_OUTPUT_DUPLICATE` | Error | step_id / field `outputs.<name>` | 输出名重复 |
| `DATA_INPUT_NOT_UPSTREAM` | Error | step_id / field `inputs.<name>` | 输入产出来源不是祖先步骤 |
| `DATA_MEDIA_TYPE_MISMATCH` | Warning | step_id / field `inputs.<name>` | 输入与产出媒体类型声明不一致 |
| `CAPABILITY_CPU_UNSUPPORTED` | Error | step_id / field `required_capabilities.cpu` | 要求 CPU 但算子不支持 |
| `CAPABILITY_GPU_UNSUPPORTED` | Error | step_id / field `required_capabilities.gpu` | 要求 GPU 但算子不支持 |

## 4. 执行计划不变量

- `ordered_steps` 为稳定拓扑序：Kahn 算法，每个就绪集合取步骤声明索引最小者。
- `step_params` 包含每个步骤的参数映射：已提供参数 + 缺失时的默认值。
- `data_bindings` 按步骤声明顺序、每步输入顺序生成；有上游产出时 `source_step=Some(producer)`，否则 `None`（外部输入）。
- `schema_version` 为 `SCHEMA_VERSION`。
