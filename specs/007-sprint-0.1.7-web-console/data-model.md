# 数据模型：Sprint 7 Web 控制台

## 1. `console` 包状态模型

### 1.1 枚举

- `Page`：`Operators`｜`Pipelines`｜`Runs`｜`RunDetail`
- `LoadState`：`Idle`｜`Loading`｜`Loaded`｜`Failed`
- `OperatorFilterField`：`Status`｜`Keyword`｜`Category`｜`Modality`｜`Tag`

### 1.2 Model 结构

```text
Model
├── page : Page
├── health : HealthState { load, response : HealthResponse?, error? }
├── operators : OperatorsState
│   ├── load, items : Array[OperatorDescriptor], total, page, page_size, error?
│   ├── filter_status/filter_keyword/filter_category/filter_modality/filter_tag
│   └── selected : OperatorDescriptor?, action_error?, action_message?
├── pipelines : PipelinesState
│   ├── load, items : Array[PipelineDefinition], error?
│   ├── editor_text : String
│   ├── validation_load, validation_report : ValidationReport?, validation_error?
│   ├── save_load, save_message?, save_error?
│   └── run_load, run_error?
├── runs : RunsState
│   ├── load, items : Array[RunRecord], total, page, page_size, error?
│   └── filter_status, filter_pipeline_id
└── run_detail : RunDetailState
    ├── run_id, load, record : RunRecord?, error?
    ├── logs : String, log_offset : Int32, log_eof : Bool, logs_loaded : Bool, log_error?
    ├── polling_enabled : Bool
    └── cancel_load, cancel_error?, cancel_message?
```

所有状态类型 `#derive(Eq, Debug)`，便于 Rabbita 状态比较与测试断言。

### 1.3 消息分组

- `HealthMsg`：`Check`、`Result(Result[HealthResponse, String])`
- `OperatorsMsg`：`Refresh`、`Filter(OperatorFilterField, String)`、`Result(Result[ApiResponse[OperatorListResult], String])`、`Select(OperatorDescriptor)`、`ClearSelection`、`Activate(OperatorDescriptor)`、`Deprecate(OperatorDescriptor)`、`ActionResult(Result[ApiResponse[OperatorDescriptor], String])`
- `PipelinesMsg`：`Refresh`、`Result(Result[ApiResponse[Array[PipelineDefinition]], String])`、`Load(PipelineDefinition)`、`EditorInput(String)`、`Validate`、`ValidateResult(Result[ApiResponse[ValidationReport], String])`、`Save`、`SaveResult(Result[ApiResponse[PipelineDefinition], String])`、`Run`、`RunResult(Result[ApiResponse[RunRecord], String])`
- `RunsMsg`：`Refresh`、`FilterStatus(String)`、`FilterPipelineId(String)`、`PageDelta(Int32)`、`Result(Result[ApiResponse[RunListResult], String])`、`Select(String)`
- `RunDetailMsg`：`Refresh`、`DetailResult(String, Result[ApiResponse[RunRecord], String])`、`LogsResult(String, Result[ApiResponse[LogChunk], String])`、`TogglePolling`、`Cancel(String)`、`CancelResult(String, Result[ApiResponse[RunRecord], String])`
- 顶层 `Msg`：`Navigate(Page)`、`Health(HealthMsg)`、`Operators(OperatorsMsg)`、`Pipelines(PipelinesMsg)`、`Runs(RunsMsg)`、`RunDetail(RunDetailMsg)`

### 1.4 Effect 与更新结果

`Update { model : Model, effects : Array[Effect] }`

Effect 枚举：

```text
CheckHealth
FetchOperators(String path)
ActivateOperator(id, version)
DeprecateOperator(id, version)
FetchPipelines
ValidatePipeline(text)
SavePipelineCreate(text)
SavePipelineUpdate(id, text)
RunPipeline(text)
FetchRuns(String path)
FetchRunDetail(run_id)
FetchRunLogs(run_id, offset)
CancelRun(run_id)
PollRun(run_id, offset)
```

### 1.5 纯辅助函数

- `initial_update() -> Update`：初始 Model（Operators 页、health/operators Loading）+ `[CheckHealth, FetchOperators(path)]`
- `operator_query_path(model) -> String`：`/api/v1/operators?page=&page_size=&status=&category=&modality=&tag=&keyword=`
- `run_query_path(model) -> String`：`/api/v1/runs?page=&page_size=&status=&pipeline_id=`
- `operator_action_path(id, version, action)`、`pipeline_path(id)`、`run_detail_path(id)`、`run_logs_path(id, offset)`、`run_cancel_path(id)`
- `append_log_chunk(logs, offset, eof, chunk) -> (String, Int32, Bool)`：仅当 `chunk.offset == offset` 追加 `chunk.content` 并更新 offset/eof
- `run_status_label`、`operator_status_label`、`run_duration_label(started?, finished?)`
- `api_error_text(response)`：`CODE: message` 或通用失败文本

## 2. 前端接口映射（`frontend/api.mbt`）

| Effect | HTTP 请求 | 解码类型 | 结果消息 |
| --- | --- | --- | --- |
| CheckHealth | `GET /api/v1/health` | `HealthResponse` | `HealthMsg::Result` |
| FetchOperators(path) | `GET <path>` | `ApiResponse[OperatorListResult]` | `OperatorsMsg::Result` |
| Activate/Deprecate | `POST /api/v1/operators/{id}/versions/{ver}/{action}` | `ApiResponse[OperatorDescriptor]` | `OperatorsMsg::ActionResult` |
| FetchPipelines | `GET /api/v1/pipelines` | `ApiResponse[Array[PipelineDefinition]]` | `PipelinesMsg::Result` |
| ValidatePipeline(text) | `POST /api/v1/pipelines/validate` body 原文 | `ApiResponse[ValidationReport]` | `PipelinesMsg::ValidateResult` |
| SavePipelineCreate(text) | `POST /api/v1/pipelines` body 原文 | `ApiResponse[PipelineDefinition]` | `PipelinesMsg::SaveResult` |
| SavePipelineUpdate(id,text) | `PUT /api/v1/pipelines/{id}` body 原文 | `ApiResponse[PipelineDefinition]` | `PipelinesMsg::SaveResult` |
| RunPipeline(text) | `POST /api/v1/runs` body 原文 | `ApiResponse[RunRecord]` | `PipelinesMsg::RunResult` |
| FetchRuns(path) | `GET <path>` | `ApiResponse[RunListResult]` | `RunsMsg::Result` |
| FetchRunDetail(id) | `GET /api/v1/runs/{id}` | `ApiResponse[RunRecord]` | `RunDetailMsg::DetailResult` |
| FetchRunLogs(id, offset) | `GET /api/v1/runs/{id}/logs?offset=` | `ApiResponse[LogChunk]` | `RunDetailMsg::LogsResult` |
| CancelRun(id) | `POST /api/v1/runs/{id}/cancel` | `ApiResponse[RunRecord]` | `RunDetailMsg::CancelResult` |
| PollRun(id, offset) | 延迟 1.2s 批量执行 FetchRunDetail + FetchRunLogs | 组合 | 上述两类结果 |

请求体使用 `with_text`（后端接受 `text/plain` 或 `application/json`）；API 错误从 `ApiResponse.error` 转为 `CODE: message`。
