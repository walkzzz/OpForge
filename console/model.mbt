///|
/// Top-level page currently shown in the web console.
#derive(Eq, Debug)
pub(all) enum Page {
  PageOperators
  PagePipelines
  PageRuns
  PageRunDetail
}

///|
/// Async loading state shared by console sections.
#derive(Eq, Debug)
pub(all) enum LoadState {
  Idle
  Loading
  Loaded
  Failed
}

///|
/// Operator list filter fields.
#derive(Eq, Debug)
pub(all) enum OperatorFilterField {
  Status
  Keyword
  Category
  Modality
  Tag
}

///|
/// Health check status shown in the top bar.
#derive(Eq, Debug)
pub(all) struct HealthState {
  load : LoadState
  response : @shared.HealthResponse?
  error : String?
}

///|
/// Operators catalog state.
#derive(Eq, Debug)
pub(all) struct OperatorsState {
  load : LoadState
  items : Array[@shared.OperatorDescriptor]
  total : Int32
  page : Int32
  page_size : Int32
  error : String?
  filter_status : String
  filter_keyword : String
  filter_category : String
  filter_modality : String
  filter_tag : String
  selected : @shared.OperatorDescriptor?
  action_load : LoadState
  action_error : String?
  action_message : String?
}

///|
/// Pipelines workspace state.
#derive(Eq, Debug)
pub(all) struct PipelinesState {
  load : LoadState
  items : Array[@shared.PipelineDefinition]
  error : String?
  editor_text : String
  validation_load : LoadState
  validation_report : @shared.ValidationReport?
  validation_error : String?
  save_load : LoadState
  save_message : String?
  save_error : String?
  save_updating : Bool
  run_load : LoadState
  run_error : String?
}

///|
/// Runs list state.
#derive(Eq, Debug)
pub(all) struct RunsState {
  load : LoadState
  items : Array[@shared.RunRecord]
  total : Int32
  page : Int32
  page_size : Int32
  error : String?
  filter_status : String
  filter_pipeline_id : String
}

///|
/// Run detail and incremental log state.
#derive(Eq, Debug)
pub(all) struct RunDetailState {
  run_id : String
  load : LoadState
  record : @shared.RunRecord?
  error : String?
  logs : String
  log_offset : Int32
  log_eof : Bool
  logs_loaded : Bool
  log_error : String?
  polling_enabled : Bool
  cancel_load : LoadState
  cancel_error : String?
  cancel_message : String?
}

///|
/// Complete console model.
#derive(Eq, Debug)
pub(all) struct Model {
  page : Page
  health : HealthState
  operators : OperatorsState
  pipelines : PipelinesState
  runs : RunsState
  run_detail : RunDetailState
}

///|
/// Side-effect request produced by the pure update function.
#derive(Eq, Debug)
pub(all) enum Effect {
  CheckHealth
  FetchOperators(String)
  ActivateOperator(String, String)
  DeprecateOperator(String, String)
  FetchPipelines
  ValidatePipeline(String)
  SavePipelineCreate(String)
  SavePipelineUpdate(String, String)
  RunPipeline(String)
  FetchRuns(String)
  FetchRunDetail(String)
  FetchRunLogs(String, Int32)
  CancelRun(String)
  PollRun(String, Int32)
}

///|
/// Result of updating the model: next model plus effects to execute.
#derive(Eq, Debug)
pub(all) struct Update {
  model : Model
  effects : Array[Effect]
}

///|
#derive(Eq, Debug)
pub(all) enum HealthMsg {
  Check
  Checked(Result[@shared.HealthResponse, String])
}

///|
#derive(Eq, Debug)
pub(all) enum OperatorsMsg {
  Refresh
  Filter(OperatorFilterField, String)
  Loaded(Result[@shared.ApiResponse[@shared.OperatorListResult], String])
  Select(@shared.OperatorDescriptor)
  ClearSelection
  Activate(@shared.OperatorDescriptor)
  Deprecate(@shared.OperatorDescriptor)
  ActionDone(Result[@shared.ApiResponse[@shared.OperatorDescriptor], String])
}

///|
#derive(Eq, Debug)
pub(all) enum PipelinesMsg {
  Refresh
  Loaded(Result[@shared.ApiResponse[Array[@shared.PipelineDefinition]], String])
  Load(@shared.PipelineDefinition)
  EditorInput(String)
  Validate
  Validated(Result[@shared.ApiResponse[@shared.ValidationReport], String])
  Save
  Saved(Result[@shared.ApiResponse[@shared.PipelineDefinition], String])
  Run
  RunDone(Result[@shared.ApiResponse[@shared.RunRecord], String])
}

///|
#derive(Eq, Debug)
pub(all) enum RunsMsg {
  Refresh
  FilterStatus(String)
  FilterPipelineId(String)
  PageDelta(Int32)
  Loaded(Result[@shared.ApiResponse[@shared.RunListResult], String])
  Select(String)
}

///|
#derive(Eq, Debug)
pub(all) enum RunDetailMsg {
  Refresh
  DetailLoaded(String, Result[@shared.ApiResponse[@shared.RunRecord], String])
  LogsLoaded(String, Result[@shared.ApiResponse[@shared.LogChunk], String])
  TogglePolling
  Cancel(String)
  CancelDone(String, Result[@shared.ApiResponse[@shared.RunRecord], String])
}

///|
/// Messages handled by the console state machine.
#derive(Eq, Debug)
pub(all) enum Msg {
  Navigate(Page)
  Health(HealthMsg)
  Operators(OperatorsMsg)
  Pipelines(PipelinesMsg)
  Runs(RunsMsg)
  RunDetail(RunDetailMsg)
}

///|
/// Default pipeline JSON shown in the editor on first load.
pub fn default_pipeline_json() -> String {
  let json =
    #|{
    #|  "schema_version": "1.0",
    #|  "id": "pipeline-web-demo",
    #|  "name": "Web demo",
    #|  "description": "Count inline text with builtin text.length",
    #|  "steps": [
    #|    {
    #|      "id": "count",
    #|      "operator_ref": {"id": "text.length"},
    #|      "params": {"text": ["StringValue", "hello world"]},
    #|      "inputs": [],
    #|      "outputs": [{"name": "stats"}]
    #|    }
    #|  ],
    #|  "edges": []
    #|}
  json
}

///|
fn empty_run_detail() -> RunDetailState {
  {
    run_id: "",
    load: Idle,
    record: None,
    error: None,
    logs: "",
    log_offset: 0,
    log_eof: false,
    logs_loaded: false,
    log_error: None,
    polling_enabled: true,
    cancel_load: Idle,
    cancel_error: None,
    cancel_message: None,
  }
}

///|
fn fresh_run_detail(run_id : String) -> RunDetailState {
  { ..empty_run_detail(), run_id, load: Loading, }
}

///|
fn initial_model() -> Model {
  {
    page: PageOperators,
    health: { load: Loading, response: None, error: None, },
    operators: {
      load: Loading,
      items: [],
      total: 0,
      page: 1,
      page_size: 20,
      error: None,
      filter_status: "",
      filter_keyword: "",
      filter_category: "",
      filter_modality: "",
      filter_tag: "",
      selected: None,
      action_load: Idle,
      action_error: None,
      action_message: None,
    },
    pipelines: {
      load: Idle,
      items: [],
      error: None,
      editor_text: default_pipeline_json(),
      validation_load: Idle,
      validation_report: None,
      validation_error: None,
      save_load: Idle,
      save_message: None,
      save_error: None,
      save_updating: false,
      run_load: Idle,
      run_error: None,
    },
    runs: {
      load: Idle,
      items: [],
      total: 0,
      page: 1,
      page_size: 20,
      error: None,
      filter_status: "",
      filter_pipeline_id: "",
    },
    run_detail: empty_run_detail(),
  }
}

///|
fn with_effects(model : Model, effects : Array[Effect]) -> Update {
  { model, effects, }
}

///|
fn no_effect(model : Model) -> Update {
  with_effects(model, [])
}

///|
/// Initial model and effects loaded on page start.
pub fn initial_update() -> Update {
  let model = initial_model()
  { model, effects: [CheckHealth, FetchOperators(operator_query_path(model))], }
}

///|
fn trim_to_option(value : String) -> String? {
  let trimmed = value.trim().to_owned()
  if trimmed.is_empty() {
    None
  } else {
    Some(trimmed)
  }
}

///|
fn join_query(base : String, parts : Array[String]) -> String {
  if parts.is_empty() {
    return base
  }
  let builder = StringBuilder()
  builder.write_string(base)
  builder.write_string("?")
  let mut first = true
  for part in parts {
    if !first {
      builder.write_string("&")
    }
    first = false
    builder.write_string(part)
  }
  builder.to_string()
}

///|
/// Build `/api/v1/operators` query path from the current filter state.
pub fn operator_query_path(model : Model) -> String {
  let state = model.operators
  let parts : Array[String] = [
    "page=\{state.page}",
    "page_size=\{state.page_size}",
  ]
  for
    pair in [
      ("status", state.filter_status),
      ("category", state.filter_category),
      ("modality", state.filter_modality),
      ("tag", state.filter_tag),
      ("keyword", state.filter_keyword),
    ] {
    match trim_to_option(pair.1) {
      Some(value) => parts.push("\{pair.0}=\{value}")
      None => ()
    }
  }
  join_query("/api/v1/operators", parts)
}

///|
/// Build `/api/v1/runs` query path from the current filter/page state.
pub fn run_query_path(model : Model) -> String {
  let state = model.runs
  let parts : Array[String] = [
    "page=\{state.page}",
    "page_size=\{state.page_size}",
  ]
  match trim_to_option(state.filter_status) {
    Some(value) => parts.push("status=\{value}")
    None => ()
  }
  match trim_to_option(state.filter_pipeline_id) {
    Some(value) => parts.push("pipeline_id=\{value}")
    None => ()
  }
  join_query("/api/v1/runs", parts)
}

///|
/// Path for operator lifecycle actions (`activate` or `deprecate`).
pub fn operator_action_path(
  operator_id : String,
  version : String,
  action : String,
) -> String {
  "/api/v1/operators/\{operator_id}/versions/\{version}/\{action}"
}

///|
/// Path for a saved pipeline.
pub fn pipeline_path(pipeline_id : String) -> String {
  "/api/v1/pipelines/\{pipeline_id}"
}

///|
/// Path for a run record.
pub fn run_detail_path(run_id : String) -> String {
  "/api/v1/runs/\{run_id}"
}

///|
/// Path for incremental run logs at `offset`.
pub fn run_logs_path(run_id : String, offset : Int32) -> String {
  "/api/v1/runs/\{run_id}/logs?offset=\{offset}"
}

///|
/// Path for requesting cancellation of a run.
pub fn run_cancel_path(run_id : String) -> String {
  "/api/v1/runs/\{run_id}/cancel"
}

///|
/// Human readable error text for a failed API response.
pub fn[T] api_error_text(response : @shared.ApiResponse[T]) -> String {
  match response.error {
    Some(error) => "\{error.code.as_code()}: \{error.message}"
    None => "request failed"
  }
}

///|
fn[T] response_data(response : @shared.ApiResponse[T]) -> Result[T, String] {
  if response.ok {
    match response.data {
      Some(data) => Ok(data)
      None => Err("response data is missing")
    }
  } else {
    Err(api_error_text(response))
  }
}

///|
fn run_status_base(status : @shared.RunStatus) -> String {
  match status {
    Pending => "pending"
    Running => "running"
    Succeeded => "succeeded"
    Failed => "failed"
    Cancelled => "cancelled"
  }
}

///|
pub fn run_status_label(status : @shared.RunStatus) -> String {
  run_status_base(status)
}

///|
pub fn operator_status_label(status : @shared.OperatorStatus) -> String {
  match status {
    Draft => "draft"
    Active => "active"
    Deprecated => "deprecated"
  }
}

///|
pub fn run_is_active(status : @shared.RunStatus) -> Bool {
  match status {
    Pending | Running => true
    Succeeded | Failed | Cancelled => false
  }
}

///|
pub fn run_duration_label(started : Int64?, finished : Int64?) -> String {
  match (started, finished) {
    (None, _) => "-"
    (Some(_), None) => "running"
    (Some(start), Some(end)) => {
      let diff = if end > start { end - start } else { 0L }
      if diff < 1000L {
        "\{diff} ms"
      } else if diff < 60000L {
        "\{diff / 1000L} s"
      } else {
        "\{diff / 60000L} min"
      }
    }
  }
}

///|
pub fn validation_issue_location(issue : @shared.ValidationIssue) -> String {
  let step = match issue.step_id {
    Some(step_id) => "step=\{step_id}"
    None => ""
  }
  let field = match issue.field {
    Some(field) => "field=\{field}"
    None => ""
  }
  if step.is_empty() {
    field
  } else if field.is_empty() {
    step
  } else {
    "\{step} \{field}"
  }
}

///|
fn parse_pipeline_id(text : String) -> String? {
  let parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
    _ => None
  }
  match parsed {
    Some(pipeline) => Some(pipeline.id)
    None => None
  }
}

///|
/// Append a log chunk only when its offset matches the current position.
pub fn append_log_chunk(
  logs : String,
  offset : Int32,
  eof : Bool,
  chunk : @shared.LogChunk,
) -> (String, Int32, Bool) {
  if chunk.offset != offset {
    (logs, offset, eof)
  } else {
    ("\{logs}\{chunk.content}", chunk.next_offset, chunk.eof)
  }
}

///|
fn navigate_to(model : Model, page : Page) -> Update {
  match page {
    PageOperators =>
      if model.operators.load == Idle {
        let operators = { ..model.operators, load: Loading, error: None, }
        let next = { ..model, page, operators, }
        with_effects(next, [FetchOperators(operator_query_path(next))])
      } else {
        no_effect({ ..model, page, })
      }
    PagePipelines =>
      if model.pipelines.load == Idle {
        let pipelines = { ..model.pipelines, load: Loading, error: None, }
        with_effects({ ..model, page, pipelines, }, [FetchPipelines])
      } else {
        no_effect({ ..model, page, })
      }
    PageRuns =>
      if model.runs.load == Idle {
        let runs = { ..model.runs, load: Loading, error: None, }
        let next = { ..model, page, runs, }
        with_effects(next, [FetchRuns(run_query_path(next))])
      } else {
        no_effect({ ..model, page, })
      }
    PageRunDetail => no_effect({ ..model, page, })
  }
}

///|
fn update_health(model : Model, msg : HealthMsg) -> Update {
  match msg {
    Check => {
      let health = { ..model.health, load: Loading, error: None, }
      with_effects({ ..model, health, }, [CheckHealth])
    }
    Checked(Ok(response)) =>
      no_effect({
        ..model,
        health: { load: Loaded, response: Some(response), error: None, },
      })
    Checked(Err(message)) =>
      no_effect({
        ..model,
        health: { ..model.health, load: Failed, error: Some(message), },
      })
  }
}

///|
fn apply_operator_filter(
  state : OperatorsState,
  field : OperatorFilterField,
  value : String,
) -> OperatorsState {
  match field {
    Status => { ..state, filter_status: value, page: 1, }
    Keyword => { ..state, filter_keyword: value, page: 1, }
    Category => { ..state, filter_category: value, page: 1, }
    Modality => { ..state, filter_modality: value, page: 1, }
    Tag => { ..state, filter_tag: value, page: 1, }
  }
}

///|
fn operator_result_ok(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.OperatorListResult], String],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(listed) => {
          let state = {
            ..model.operators,
            load: Loaded,
            items: listed.items,
            total: listed.total,
            page: listed.page,
            page_size: listed.page_size,
            error: None,
          }
          no_effect({ ..model, operators: state, })
        }
        Err(message) => {
          let state = { ..model.operators, load: Failed, error: Some(message), }
          no_effect({ ..model, operators: state, })
        }
      }
    Err(message) => {
      let state = { ..model.operators, load: Failed, error: Some(message), }
      no_effect({ ..model, operators: state, })
    }
  }
}

///|
fn operator_action(
  model : Model,
  descriptor : @shared.OperatorDescriptor,
  activating : Bool,
) -> Update {
  let allowed = if activating {
    descriptor.status == @shared.OperatorStatus::Draft
  } else {
    descriptor.status == @shared.OperatorStatus::Active
  }
  if !allowed {
    let message = if activating {
      "Only Draft operators can be activated"
    } else {
      "Only Active operators can be deprecated"
    }
    let state = { ..model.operators, action_error: Some(message), }
    return no_effect({ ..model, operators: state, })
  }
  let state = {
    ..model.operators,
    action_load: Loading,
    action_error: None,
    action_message: Some(
      if activating {
        "Activating \{descriptor.id}@\{descriptor.version}..."
      } else {
        "Deprecating \{descriptor.id}@\{descriptor.version}..."
      },
    ),
  }
  let effect = if activating {
    ActivateOperator(descriptor.id, descriptor.version)
  } else {
    DeprecateOperator(descriptor.id, descriptor.version)
  }
  let next = { ..model, operators: state, }
  with_effects(next, [effect])
}

///|
fn operator_action_result(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.OperatorDescriptor], String],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(descriptor) => {
          let state = {
            ..model.operators,
            action_load: Loaded,
            action_error: None,
            action_message: Some(
              "Updated \{descriptor.id}@\{descriptor.version} (\{operator_status_label(descriptor.status)})",
            ),
            selected: Some(descriptor),
          }
          let next = { ..model, operators: state, }
          with_effects(next, [FetchOperators(operator_query_path(next))])
        }
        Err(message) => {
          let state = {
            ..model.operators,
            action_load: Failed,
            action_error: Some(message),
            action_message: None,
          }
          no_effect({ ..model, operators: state, })
        }
      }
    Err(message) => {
      let state = {
        ..model.operators,
        action_load: Failed,
        action_error: Some(message),
        action_message: None,
      }
      no_effect({ ..model, operators: state, })
    }
  }
}

///|
fn update_operators(model : Model, msg : OperatorsMsg) -> Update {
  match msg {
    Refresh => {
      let state = {
        ..model.operators,
        load: Loading,
        error: None,
        action_error: None,
        action_message: None,
      }
      let next = { ..model, operators: state, }
      with_effects(next, [FetchOperators(operator_query_path(next))])
    }
    Filter(field, value) => {
      let state = apply_operator_filter(model.operators, field, value)
      no_effect({ ..model, operators: state, })
    }
    Loaded(result) => operator_result_ok(model, result)
    Select(descriptor) => {
      let state = {
        ..model.operators,
        selected: Some(descriptor),
        action_error: None,
        action_message: None,
      }
      no_effect({ ..model, operators: state, })
    }
    ClearSelection => {
      let state = {
        ..model.operators,
        selected: None,
        action_error: None,
        action_message: None,
      }
      no_effect({ ..model, operators: state, })
    }
    Activate(descriptor) => operator_action(model, descriptor, true)
    Deprecate(descriptor) => operator_action(model, descriptor, false)
    ActionDone(result) => operator_action_result(model, result)
  }
}

///|
fn pipeline_list_result(
  model : Model,
  result : Result[
    @shared.ApiResponse[Array[@shared.PipelineDefinition]],
    String,
  ],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(items) => {
          let state = { ..model.pipelines, load: Loaded, items, error: None, }
          no_effect({ ..model, pipelines: state, })
        }
        Err(message) => {
          let state = { ..model.pipelines, load: Failed, error: Some(message), }
          no_effect({ ..model, pipelines: state, })
        }
      }
    Err(message) => {
      let state = { ..model.pipelines, load: Failed, error: Some(message), }
      no_effect({ ..model, pipelines: state, })
    }
  }
}

///|
fn pipeline_load_into_editor(
  model : Model,
  pipeline : @shared.PipelineDefinition,
) -> Update {
  let state = {
    ..model.pipelines,
    editor_text: pipeline.to_json().stringify(),
    validation_load: Idle,
    validation_report: None,
    validation_error: None,
    save_load: Idle,
    save_message: None,
    save_error: None,
    save_updating: false,
    run_load: Idle,
    run_error: None,
  }
  no_effect({ ..model, pipelines: state, })
}

///|
fn pipeline_editor_input(model : Model, text : String) -> Update {
  let state = {
    ..model.pipelines,
    editor_text: text,
    validation_load: Idle,
    validation_report: None,
    validation_error: None,
    save_load: Idle,
    save_message: None,
    save_error: None,
    save_updating: false,
    run_load: Idle,
    run_error: None,
  }
  no_effect({ ..model, pipelines: state, })
}

///|
fn pipeline_validation_result(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.ValidationReport], String],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(report) => {
          let state = {
            ..model.pipelines,
            validation_load: Loaded,
            validation_report: Some(report),
            validation_error: None,
          }
          no_effect({ ..model, pipelines: state, })
        }
        Err(message) => {
          let state = {
            ..model.pipelines,
            validation_load: Failed,
            validation_report: None,
            validation_error: Some(message),
          }
          no_effect({ ..model, pipelines: state, })
        }
      }
    Err(message) => {
      let state = {
        ..model.pipelines,
        validation_load: Failed,
        validation_report: None,
        validation_error: Some(message),
      }
      no_effect({ ..model, pipelines: state, })
    }
  }
}

///|
fn pipeline_saved(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.PipelineDefinition], String],
) -> Update {
  match result {
    Ok(response) =>
      if response.ok {
        match response.data {
          Some(pipeline) => {
            let state = {
              ..model.pipelines,
              save_load: Loaded,
              save_message: Some(
                "Saved pipeline \{pipeline.id}: \{pipeline.name}",
              ),
              save_error: None,
              save_updating: false,
            }
            let next = { ..model, pipelines: state, }
            with_effects(next, [FetchPipelines])
          }
          None => {
            let state = {
              ..model.pipelines,
              save_load: Failed,
              save_message: None,
              save_error: Some("response data is missing"),
              save_updating: false,
            }
            no_effect({ ..model, pipelines: state, })
          }
        }
      } else {
        let is_conflict = match response.error {
          Some(error) => error.code == @shared.ErrorCode::Conflict
          None => false
        }
        if is_conflict && !model.pipelines.save_updating {
          match parse_pipeline_id(model.pipelines.editor_text) {
            Some(pipeline_id) => {
              let state = {
                ..model.pipelines,
                save_load: Loading,
                save_message: Some(
                  "Pipeline exists; updating \{pipeline_id}...",
                ),
                save_error: None,
                save_updating: true,
              }
              let next = { ..model, pipelines: state, }
              with_effects(next, [
                SavePipelineUpdate(pipeline_id, model.pipelines.editor_text),
              ])
            }
            None => {
              let state = {
                ..model.pipelines,
                save_load: Failed,
                save_message: None,
                save_error: Some(api_error_text(response)),
                save_updating: false,
              }
              no_effect({ ..model, pipelines: state, })
            }
          }
        } else {
          let state = {
            ..model.pipelines,
            save_load: Failed,
            save_message: None,
            save_error: Some(api_error_text(response)),
            save_updating: false,
          }
          no_effect({ ..model, pipelines: state, })
        }
      }
    Err(message) => {
      let state = {
        ..model.pipelines,
        save_load: Failed,
        save_message: None,
        save_error: Some(message),
        save_updating: false,
      }
      no_effect({ ..model, pipelines: state, })
    }
  }
}

///|
fn pipeline_run_done(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.RunRecord], String],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(record) => {
          let pipelines = {
            ..model.pipelines,
            run_load: Loaded,
            run_error: None,
          }
          let runs = { ..model.runs, load: Idle, error: None, }
          let run_detail = {
            ..fresh_run_detail(record.id),
            load: Loaded,
            record: Some(record),
          }
          let effects : Array[Effect] = [FetchRunLogs(record.id, 0)]
          if run_is_active(record.status) {
            effects.push(PollRun(record.id, 0))
          }
          let next = {
            ..model,
            page: PageRunDetail,
            pipelines,
            runs,
            run_detail,
          }
          with_effects(next, effects)
        }
        Err(message) => {
          let pipelines = {
            ..model.pipelines,
            run_load: Failed,
            run_error: Some(message),
          }
          no_effect({ ..model, pipelines, })
        }
      }
    Err(message) => {
      let pipelines = {
        ..model.pipelines,
        run_load: Failed,
        run_error: Some(message),
      }
      no_effect({ ..model, pipelines, })
    }
  }
}

///|
fn update_pipelines(model : Model, msg : PipelinesMsg) -> Update {
  match msg {
    Refresh => {
      let state = { ..model.pipelines, load: Loading, error: None, }
      let next = { ..model, pipelines: state, }
      with_effects(next, [FetchPipelines])
    }
    Loaded(result) => pipeline_list_result(model, result)
    Load(pipeline) => pipeline_load_into_editor(model, pipeline)
    EditorInput(text) => pipeline_editor_input(model, text)
    Validate =>
      if model.pipelines.editor_text.trim().is_empty() {
        let state = {
          ..model.pipelines,
          validation_load: Failed,
          validation_report: None,
          validation_error: Some("Pipeline JSON is empty"),
        }
        no_effect({ ..model, pipelines: state, })
      } else {
        let state = {
          ..model.pipelines,
          validation_load: Loading,
          validation_report: None,
          validation_error: None,
        }
        let next = { ..model, pipelines: state, }
        with_effects(next, [ValidatePipeline(model.pipelines.editor_text)])
      }
    Validated(result) => pipeline_validation_result(model, result)
    Save =>
      if model.pipelines.editor_text.trim().is_empty() {
        let state = {
          ..model.pipelines,
          save_load: Failed,
          save_message: None,
          save_error: Some("Pipeline JSON is empty"),
        }
        no_effect({ ..model, pipelines: state, })
      } else {
        let state = {
          ..model.pipelines,
          save_load: Loading,
          save_message: None,
          save_error: None,
          save_updating: false,
        }
        let next = { ..model, pipelines: state, }
        with_effects(next, [SavePipelineCreate(model.pipelines.editor_text)])
      }
    Saved(result) => pipeline_saved(model, result)
    Run =>
      if model.pipelines.editor_text.trim().is_empty() {
        let state = {
          ..model.pipelines,
          run_load: Failed,
          run_error: Some("Pipeline JSON is empty"),
        }
        no_effect({ ..model, pipelines: state, })
      } else {
        let state = { ..model.pipelines, run_load: Loading, run_error: None, }
        let next = { ..model, pipelines: state, }
        with_effects(next, [RunPipeline(model.pipelines.editor_text)])
      }
    RunDone(result) => pipeline_run_done(model, result)
  }
}

///|
fn run_list_result(
  model : Model,
  result : Result[@shared.ApiResponse[@shared.RunListResult], String],
) -> Update {
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(listed) => {
          let state = {
            ..model.runs,
            load: Loaded,
            items: listed.items,
            total: listed.total,
            page: listed.page,
            page_size: listed.page_size,
            error: None,
          }
          no_effect({ ..model, runs: state, })
        }
        Err(message) => {
          let state = { ..model.runs, load: Failed, error: Some(message), }
          no_effect({ ..model, runs: state, })
        }
      }
    Err(message) => {
      let state = { ..model.runs, load: Failed, error: Some(message), }
      no_effect({ ..model, runs: state, })
    }
  }
}

///|
fn update_runs(model : Model, msg : RunsMsg) -> Update {
  match msg {
    Refresh => {
      let state = { ..model.runs, load: Loading, error: None, }
      let next = { ..model, runs: state, }
      with_effects(next, [FetchRuns(run_query_path(next))])
    }
    FilterStatus(value) => {
      let state = { ..model.runs, filter_status: value, page: 1, }
      no_effect({ ..model, runs: state, })
    }
    FilterPipelineId(value) => {
      let state = { ..model.runs, filter_pipeline_id: value, page: 1, }
      no_effect({ ..model, runs: state, })
    }
    PageDelta(delta) => {
      let page = model.runs.page + delta
      if page < 1 {
        no_effect(model)
      } else {
        let state = { ..model.runs, page, load: Loading, error: None, }
        let next = { ..model, runs: state, }
        with_effects(next, [FetchRuns(run_query_path(next))])
      }
    }
    Loaded(result) => run_list_result(model, result)
    Select(run_id) => {
      let detail = fresh_run_detail(run_id)
      let next = { ..model, page: PageRunDetail, run_detail: detail, }
      with_effects(next, [FetchRunDetail(run_id), FetchRunLogs(run_id, 0)])
    }
  }
}

///|
fn run_detail_result(
  model : Model,
  run_id : String,
  result : Result[@shared.ApiResponse[@shared.RunRecord], String],
) -> Update {
  if run_id != model.run_detail.run_id {
    return no_effect(model)
  }
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(record) => {
          let detail = {
            ..model.run_detail,
            load: Loaded,
            record: Some(record),
            error: None,
          }
          let next = { ..model, run_detail: detail, }
          if run_is_active(record.status) && detail.polling_enabled {
            with_effects(next, [PollRun(run_id, detail.log_offset)])
          } else {
            no_effect(next)
          }
        }
        Err(message) => {
          let detail = {
            ..model.run_detail,
            load: Failed,
            error: Some(message),
          }
          no_effect({ ..model, run_detail: detail, })
        }
      }
    Err(message) => {
      let detail = { ..model.run_detail, load: Failed, error: Some(message), }
      no_effect({ ..model, run_detail: detail, })
    }
  }
}

///|
fn run_logs_result(
  model : Model,
  run_id : String,
  result : Result[@shared.ApiResponse[@shared.LogChunk], String],
) -> Update {
  if run_id != model.run_detail.run_id {
    return no_effect(model)
  }
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(chunk) => {
          let (logs, offset, eof) = append_log_chunk(
            model.run_detail.logs,
            model.run_detail.log_offset,
            model.run_detail.log_eof,
            chunk,
          )
          let detail = {
            ..model.run_detail,
            logs,
            log_offset: offset,
            log_eof: eof,
            logs_loaded: true,
            log_error: None,
          }
          no_effect({ ..model, run_detail: detail, })
        }
        Err(message) => {
          let detail = {
            ..model.run_detail,
            logs_loaded: true,
            log_error: Some(message),
          }
          no_effect({ ..model, run_detail: detail, })
        }
      }
    Err(message) => {
      let detail = {
        ..model.run_detail,
        logs_loaded: true,
        log_error: Some(message),
      }
      no_effect({ ..model, run_detail: detail, })
    }
  }
}

///|
fn run_cancel_done(
  model : Model,
  run_id : String,
  result : Result[@shared.ApiResponse[@shared.RunRecord], String],
) -> Update {
  if run_id != model.run_detail.run_id {
    return no_effect(model)
  }
  match result {
    Ok(response) =>
      match response_data(response) {
        Ok(record) => {
          let detail = {
            ..model.run_detail,
            record: Some(record),
            load: Loaded,
            cancel_load: Loaded,
            cancel_error: None,
            cancel_message: Some("Cancellation requested"),
          }
          no_effect({ ..model, run_detail: detail, })
        }
        Err(message) => {
          let detail = {
            ..model.run_detail,
            cancel_load: Failed,
            cancel_error: Some(message),
            cancel_message: None,
          }
          no_effect({ ..model, run_detail: detail, })
        }
      }
    Err(message) => {
      let detail = {
        ..model.run_detail,
        cancel_load: Failed,
        cancel_error: Some(message),
        cancel_message: None,
      }
      no_effect({ ..model, run_detail: detail, })
    }
  }
}

///|
fn update_run_detail(model : Model, msg : RunDetailMsg) -> Update {
  match msg {
    Refresh => {
      let id = model.run_detail.run_id
      if id.is_empty() {
        no_effect(model)
      } else {
        let detail = {
          ..model.run_detail,
          load: Loading,
          error: None,
          log_error: None,
        }
        let next = { ..model, run_detail: detail, }
        with_effects(next, [
          FetchRunDetail(id),
          FetchRunLogs(id, model.run_detail.log_offset),
        ])
      }
    }
    DetailLoaded(id, result) => run_detail_result(model, id, result)
    LogsLoaded(id, result) => run_logs_result(model, id, result)
    TogglePolling => {
      let enabled = !model.run_detail.polling_enabled
      let detail = { ..model.run_detail, polling_enabled: enabled, }
      let next = { ..model, run_detail: detail, }
      if enabled {
        match model.run_detail.record {
          Some(record) if run_is_active(record.status) =>
            with_effects(next, [
              PollRun(model.run_detail.run_id, model.run_detail.log_offset),
            ])
          _ => no_effect(next)
        }
      } else {
        no_effect(next)
      }
    }
    Cancel(id) =>
      if id != model.run_detail.run_id {
        no_effect(model)
      } else {
        match model.run_detail.record {
          Some(record) if run_is_active(record.status) =>
            if model.run_detail.cancel_load == Loading {
              no_effect(model)
            } else {
              let detail = {
                ..model.run_detail,
                cancel_load: Loading,
                cancel_error: None,
                cancel_message: Some("Requesting cancellation..."),
              }
              let next = { ..model, run_detail: detail, }
              with_effects(next, [CancelRun(id)])
            }
          _ => {
            let detail = {
              ..model.run_detail,
              cancel_error: Some("Run is already finished"),
              cancel_message: None,
            }
            no_effect({ ..model, run_detail: detail, })
          }
        }
      }
    CancelDone(id, result) => run_cancel_done(model, id, result)
  }
}

///|
/// Pure state transition for the console.
pub fn update(model : Model, msg : Msg) -> Update {
  match msg {
    Navigate(page) => navigate_to(model, page)
    Health(msg) => update_health(model, msg)
    Operators(msg) => update_operators(model, msg)
    Pipelines(msg) => update_pipelines(model, msg)
    Runs(msg) => update_runs(model, msg)
    RunDetail(msg) => update_run_detail(model, msg)
  }
}
