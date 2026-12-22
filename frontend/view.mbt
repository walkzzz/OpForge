///|
extern "js" fn format_timestamp(ms : Int64) -> String =
  #|(ms) => {
  #|  try {
  #|    const n = typeof ms === "bigint" ? Number(ms) : Number(ms);
  #|    return new Date(n).toLocaleString();
  #|  } catch (_) {
  #|    return String(ms);
  #|  }
  #|}

///|
fn join_text(items : Array[String], separator : String) -> String {
  let builder = StringBuilder()
  let mut first = true
  for item in items {
    if !first {
      builder.write_string(separator)
    }
    first = false
    builder.write_string(item)
  }
  builder.to_string()
}

///|
fn runtime_kind_label(kind : @shared.RuntimeKind) -> String {
  match kind {
    Builtin => "builtin"
    Process => "process"
  }
}

///|
fn param_type_label(param_type : @shared.ParamType) -> String {
  match param_type {
    String => "String"
    Int => "Int"
    Float => "Float"
    Bool => "Bool"
    Enum(values) => "Enum[\{join_text(values, ", ")}]"
    Json => "Json"
    Path => "Path"
  }
}

///|
fn param_value_label(value : @shared.ParamValue) -> String {
  match value {
    StringValue(text) => text
    IntValue(number) => number.to_string()
    FloatValue(number) => number.to_string()
    BoolValue(flag) => if flag { "true" } else { "false" }
    EnumValue(text) => text
    JsonValue(json) => json.stringify()
    PathValue(path) => path
  }
}

///|
fn range_label(min_value : Double?, max_value : Double?) -> String {
  match (min_value, max_value) {
    (None, None) => "-"
    (Some(min_v), None) => ">= \{min_v}"
    (None, Some(max_v)) => "<= \{max_v}"
    (Some(min_v), Some(max_v)) => "\{min_v} .. \{max_v}"
  }
}

///|
fn view_header(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let (health_class, health_text) = match model.health.load {
    Loading => ("pill loading", "Checking backend...")
    Failed =>
      (
        "pill error",
        "Backend unreachable: \{match model.health.error { Some(m) => m; None => "unknown error" }}",
      )
    Loaded =>
      match model.health.response {
        Some(health) =>
          (
            "pill ok",
            "Backend \{health.status} · \{health.service} \{health.version}",
          )
        None => ("pill", "Backend ready")
      }
    Idle => ("pill", "Backend idle")
  }
  @html.header(class="topbar", [
    @html.div(class="brand", [
      @html.h1("opforge"),
      @html.span(class="subtitle", "Web console"),
    ]),
    @html.div(class="health-row", [
      @html.span(class=health_class, health_text),
      @html.button(
        type_="button",
        class="btn ghost",
        on_click=emit(@console.Msg::Health(@console.HealthMsg::Check)),
        "Check health",
      ),
    ]),
  ])
}

///|
fn nav_button(
  label : String,
  page : @console.Page,
  active : Bool,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let class_name = if active { "tab active" } else { "tab" }
  @html.button(
    type_="button",
    class=class_name,
    on_click=emit(@console.Msg::Navigate(page)),
    label,
  )
}

///|
fn view_nav(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let runs_active = model.page == @console.Page::PageRuns ||
    model.page == @console.Page::PageRunDetail
  @html.nav(class="tabs", [
    nav_button(
      "Operators",
      @console.Page::PageOperators,
      model.page == @console.Page::PageOperators,
      emit,
    ),
    nav_button(
      "Pipelines",
      @console.Page::PagePipelines,
      model.page == @console.Page::PagePipelines,
      emit,
    ),
    nav_button("Runs", @console.Page::PageRuns, runs_active, emit),
  ])
}

///|
fn error_box(message : String) -> @html.Html {
  @html.div(class="error-box", message)
}

///|
fn empty_box(message : String) -> @html.Html {
  @html.div(class="empty-box", message)
}

///|
fn muted(text : String) -> @html.Html {
  @html.p(class="muted", text)
}

///|
fn labeled_input(
  id : String,
  label : String,
  value : String,
  on_input : @cmd.Emit[String],
) -> @html.Html {
  @html.div(class="field", [
    @html.label(for_=id, label),
    @html.input(id~, value~, on_input~),
  ])
}

///|
fn labeled_select(
  id : String,
  label : String,
  current : String,
  options : Array[(String, String)],
  on_change : @cmd.Emit[String],
) -> @html.Html {
  let children : Array[@html.Html] = []
  for option in options {
    children.push(
      @html.option(value=option.0, selected=option.0 == current, option.1),
    )
  }
  @html.div(class="field", [
    @html.label(for_=id, label),
    @html.select(id~, on_change~, children),
  ])
}

///|
fn view_operator_filters(
  state : @console.OperatorsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  @html.section(class="card", [
    @html.div(class="section-head", [
      @html.h2("Operators"),
      @html.span(class="muted", "total \{state.total}"),
    ]),
    @html.div(class="field-row", [
      labeled_input("op-keyword", "Keyword", state.filter_keyword, text => {
        emit(
          @console.Msg::Operators(
            @console.OperatorsMsg::Filter(
              @console.OperatorFilterField::Keyword,
              text,
            ),
          ),
        )
      }),
      labeled_select(
        "op-status",
        "Status",
        state.filter_status,
        [
          ("", "All"),
          ("draft", "Draft"),
          ("active", "Active"),
          ("deprecated", "Deprecated"),
        ],
        value => {
          emit(
            @console.Msg::Operators(
              @console.OperatorsMsg::Filter(
                @console.OperatorFilterField::Status,
                value,
              ),
            ),
          )
        },
      ),
      labeled_input("op-category", "Category", state.filter_category, text => {
        emit(
          @console.Msg::Operators(
            @console.OperatorsMsg::Filter(
              @console.OperatorFilterField::Category,
              text,
            ),
          ),
        )
      }),
      labeled_input("op-modality", "Modality", state.filter_modality, text => {
        emit(
          @console.Msg::Operators(
            @console.OperatorsMsg::Filter(
              @console.OperatorFilterField::Modality,
              text,
            ),
          ),
        )
      }),
      labeled_input("op-tag", "Tag", state.filter_tag, text => {
        emit(
          @console.Msg::Operators(
            @console.OperatorsMsg::Filter(
              @console.OperatorFilterField::Tag,
              text,
            ),
          ),
        )
      }),
    ]),
    @html.div(class="actions", [
      @html.button(
        type_="button",
        class="btn primary",
        disabled=state.load == @console.LoadState::Loading,
        on_click=emit(@console.Msg::Operators(@console.OperatorsMsg::Refresh)),
        "Apply filters",
      ),
    ]),
  ])
}

///|
fn view_operator_table(
  state : @console.OperatorsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let rows : Array[@html.Html] = [
    @html.tr([
      @html.th("Operator"),
      @html.th("Name"),
      @html.th("Status"),
      @html.th("Category"),
      @html.th("Runtime"),
      @html.th("Tags"),
    ]),
  ]
  for operator in state.items {
    rows.push(
      @html.tr([
        @html.td([
          @html.button(
            type_="button",
            class="link",
            on_click=emit(
              @console.Msg::Operators(@console.OperatorsMsg::Select(operator)),
            ),
            "\{operator.id}@\{operator.version}",
          ),
        ]),
        @html.td(operator.name),
        @html.td(@console.operator_status_label(operator.status)),
        @html.td(operator.category),
        @html.td(runtime_kind_label(operator.runtime_kind)),
        @html.td(join_text(operator.tags, ", ")),
      ]),
    )
  }
  @html.div(class="table-wrap", [@html.table(rows)])
}

///|
fn view_param_table(params : Array[@shared.ParamSpec]) -> @html.Html {
  if params.is_empty() {
    return muted("No parameters declared.")
  }
  let rows : Array[@html.Html] = [
    @html.tr([
      @html.th("Parameter"),
      @html.th("Type"),
      @html.th("Required"),
      @html.th("Default"),
      @html.th("Range"),
      @html.th("Description"),
    ]),
  ]
  for param in params {
    rows.push(
      @html.tr([
        @html.td(param.name),
        @html.td(param_type_label(param.param_type)),
        @html.td(if param.required { "yes" } else { "no" }),
        @html.td(
          match param.default_value {
            Some(value) => param_value_label(value)
            None => "-"
          },
        ),
        @html.td(range_label(param.min_value, param.max_value)),
        @html.td(param.description),
      ]),
    )
  }
  @html.div(class="table-wrap", [@html.table(rows)])
}

///|
fn view_operator_detail(
  operator : @shared.OperatorDescriptor,
  state : @console.OperatorsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let busy = state.action_load == @console.LoadState::Loading
  let can_activate = operator.status == @shared.OperatorStatus::Draft && !busy
  let can_deprecate = operator.status == @shared.OperatorStatus::Active && !busy
  let process_block = match operator.process_command {
    Some(command) =>
      @html.div([
        @html.h3("Process command"),
        @html.pre(
          class="code-block",
          "\{command.program} \{join_text(command.args, " ")}",
        ),
      ])
    None => @html.nothing
  }
  @html.section(class="card detail", [
    @html.div(class="section-head", [
      @html.h2("\{operator.id}@\{operator.version}"),
      @html.button(
        type_="button",
        class="btn ghost",
        on_click=emit(
          @console.Msg::Operators(@console.OperatorsMsg::ClearSelection),
        ),
        "Close",
      ),
    ]),
    @html.p(operator.description),
    @html.div(class="meta-grid", [
      @html.span("Name: \{operator.name}"),
      @html.span("Status: \{@console.operator_status_label(operator.status)}"),
      @html.span("Category: \{operator.category}"),
      @html.span("Modalities: \{join_text(operator.modalities, ", ")}"),
      @html.span("Runtime: \{runtime_kind_label(operator.runtime_kind)}"),
      @html.span("Tags: \{join_text(operator.tags, ", ")}"),
      @html.span(
        "Capabilities: cpu=\{if operator.capabilities.cpu { "yes" } else { "no" }}, gpu=\{if operator.capabilities.gpu { "yes" } else { "no" }}",
      ),
    ]),
    @html.h3("Parameters"),
    view_param_table(operator.params),
    process_block,
    @html.div(class="actions", [
      @html.button(
        type_="button",
        class="btn primary",
        disabled=!can_activate,
        on_click=emit(
          @console.Msg::Operators(@console.OperatorsMsg::Activate(operator)),
        ),
        if busy {
          "Activating..."
        } else {
          "Activate"
        },
      ),
      @html.button(
        type_="button",
        class="btn danger",
        disabled=!can_deprecate,
        on_click=emit(
          @console.Msg::Operators(@console.OperatorsMsg::Deprecate(operator)),
        ),
        if busy {
          "Deprecating..."
        } else {
          "Deprecate"
        },
      ),
    ]),
    match state.action_message {
      Some(message) => @html.p(class="notice", message)
      None => @html.nothing
    },
    match state.action_error {
      Some(message) => error_box(message)
      None => @html.nothing
    },
  ])
}

///|
fn view_operators(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let state = model.operators
  let body = match state.load {
    Loading => muted("Loading operators...")
    Failed =>
      error_box(
        match state.error {
          Some(message) => message
          None => "Failed to load operators"
        },
      )
    Loaded =>
      if state.items.is_empty() {
        empty_box(
          "No operators match the current filters. Adjust filters or register one via the API/CLI.",
        )
      } else {
        view_operator_table(state, emit)
      }
    Idle => empty_box("Operators have not been loaded yet.")
  }
  let detail = match state.selected {
    Some(operator) => view_operator_detail(operator, state, emit)
    None => @html.nothing
  }
  @html.div(class="stack", [view_operator_filters(state, emit), body, detail])
}

///|
fn view_saved_pipeline_row(
  pipeline : @shared.PipelineDefinition,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  @html.li(class="list-row", [
    @html.div([
      @html.span(class="strong", pipeline.id),
      @html.span(
        class="muted",
        " · \{pipeline.name} · \{pipeline.steps.length()} steps",
      ),
    ]),
    @html.button(
      type_="button",
      class="btn ghost",
      on_click=emit(
        @console.Msg::Pipelines(@console.PipelinesMsg::Load(pipeline)),
      ),
      "Load",
    ),
  ])
}

///|
fn view_pipeline_list(
  state : @console.PipelinesState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let body = match state.load {
    Loading => muted("Loading saved pipelines...")
    Failed =>
      error_box(
        match state.error {
          Some(message) => message
          None => "Failed to load pipelines"
        },
      )
    Loaded =>
      if state.items.is_empty() {
        empty_box(
          "No saved pipelines yet. Validate an editor definition and click Save.",
        )
      } else {
        let rows : Array[@html.Html] = []
        for pipeline in state.items {
          rows.push(view_saved_pipeline_row(pipeline, emit))
        }
        @html.ul(class="list", rows)
      }
    Idle => empty_box("Saved pipelines have not been loaded yet.")
  }
  @html.section(class="card", [
    @html.div(class="section-head", [
      @html.h2("Saved pipelines"),
      @html.button(
        type_="button",
        class="btn ghost",
        disabled=state.load == @console.LoadState::Loading,
        on_click=emit(@console.Msg::Pipelines(@console.PipelinesMsg::Refresh)),
        "Refresh",
      ),
    ]),
    body,
  ])
}

///|
fn validation_issue_item(
  label : String,
  issue : @shared.ValidationIssue,
) -> @html.Html {
  let location = @console.validation_issue_location(issue)
  let suffix = if location.is_empty() { "" } else { " (\{location})" }
  @html.li(class="issue", [
    @html.span(class="issue-code", issue.code),
    @html.span(class="issue-text", "\{label}: \{issue.message}\{suffix}"),
  ])
}

///|
fn view_validation_panel(state : @console.PipelinesState) -> @html.Html {
  let body = match state.validation_load {
    Loading => muted("Validating pipeline...")
    Failed =>
      error_box(
        match state.validation_error {
          Some(message) => message
          None => "Validation request failed"
        },
      )
    Loaded =>
      match state.validation_report {
        Some(report) =>
          if report.valid {
            @html.p(class="notice", "Pipeline valid")
          } else {
            let items : Array[@html.Html] = []
            for issue in report.errors {
              items.push(validation_issue_item("error", issue))
            }
            for issue in report.warnings {
              items.push(validation_issue_item("warning", issue))
            }
            @html.div([
              @html.p(
                class="error-text",
                "Pipeline invalid: \{report.errors.length()} error(s), \{report.warnings.length()} warning(s)",
              ),
              @html.ul(class="issues", items),
            ])
          }
        None => muted("No validation report available.")
      }
    Idle => muted("Click Validate to check the pipeline definition.")
  }
  @html.div(class="validation", [@html.h3("Validation"), body])
}

///|
fn view_pipeline_editor(
  state : @console.PipelinesState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let validating = state.validation_load == @console.LoadState::Loading
  let saving = state.save_load == @console.LoadState::Loading
  let running = state.run_load == @console.LoadState::Loading
  @html.section(class="card", [
    @html.div(class="section-head", [
      @html.h2("Pipeline editor"),
      @html.button(
        type_="button",
        class="btn ghost",
        on_click=emit(
          @console.Msg::Pipelines(
            @console.PipelinesMsg::EditorInput(@console.default_pipeline_json()),
          ),
        ),
        "Reset template",
      ),
    ]),
    @html.label(for_="pipeline-editor", "Pipeline definition JSON"),
    @html.textarea(
      id="pipeline-editor",
      class="editor",
      rows=20,
      value=state.editor_text,
      on_input=text => {
        emit(@console.Msg::Pipelines(@console.PipelinesMsg::EditorInput(text)))
      },
      "",
    ),
    @html.div(class="actions", [
      @html.button(
        type_="button",
        class="btn primary",
        disabled=validating,
        on_click=emit(@console.Msg::Pipelines(@console.PipelinesMsg::Validate)),
        if validating {
          "Validating..."
        } else {
          "Validate"
        },
      ),
      @html.button(
        type_="button",
        class="btn",
        disabled=saving,
        on_click=emit(@console.Msg::Pipelines(@console.PipelinesMsg::Save)),
        if saving {
          "Saving..."
        } else {
          "Save"
        },
      ),
      @html.button(
        type_="button",
        class="btn primary",
        disabled=running,
        on_click=emit(@console.Msg::Pipelines(@console.PipelinesMsg::Run)),
        if running {
          "Running..."
        } else {
          "Run"
        },
      ),
    ]),
    match state.save_message {
      Some(message) => @html.p(class="notice", message)
      None => @html.nothing
    },
    match state.save_error {
      Some(message) => error_box(message)
      None => @html.nothing
    },
    match state.run_error {
      Some(message) => error_box(message)
      None => @html.nothing
    },
    view_validation_panel(state),
  ])
}

///|
fn view_pipelines(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  @html.div(class="grid-two", [
    view_pipeline_list(model.pipelines, emit),
    view_pipeline_editor(model.pipelines, emit),
  ])
}

///|
fn view_run_status_select(
  current : String,
  on_change : @cmd.Emit[String],
) -> @html.Html {
  labeled_select(
    "run-status-filter",
    "Status",
    current,
    [
      ("", "All"),
      ("pending", "Pending"),
      ("running", "Running"),
      ("succeeded", "Succeeded"),
      ("failed", "Failed"),
      ("cancelled", "Cancelled"),
    ],
    on_change,
  )
}

///|
fn view_runs_filters(
  state : @console.RunsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  @html.section(class="card", [
    @html.div(class="section-head", [
      @html.h2("Runs"),
      @html.span(class="muted", "total \{state.total}"),
    ]),
    @html.div(class="field-row", [
      view_run_status_select(state.filter_status, value => {
        emit(@console.Msg::Runs(@console.RunsMsg::FilterStatus(value)))
      }),
      labeled_input(
        "run-pipeline-filter",
        "Pipeline id",
        state.filter_pipeline_id,
        text => {
          emit(@console.Msg::Runs(@console.RunsMsg::FilterPipelineId(text)))
        },
      ),
    ]),
    @html.div(class="actions", [
      @html.button(
        type_="button",
        class="btn primary",
        disabled=state.load == @console.LoadState::Loading,
        on_click=emit(@console.Msg::Runs(@console.RunsMsg::Refresh)),
        "Apply filters / Refresh",
      ),
    ]),
  ])
}

///|
fn view_run_row(
  record : @shared.RunRecord,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  @html.tr([
    @html.td([
      @html.button(
        type_="button",
        class="link",
        on_click=emit(@console.Msg::Runs(@console.RunsMsg::Select(record.id))),
        record.id,
      ),
    ]),
    @html.td(record.pipeline_id),
    @html.td(@console.run_status_label(record.status)),
    @html.td(format_timestamp(record.created_at)),
    @html.td(@console.run_duration_label(record.started_at, record.finished_at)),
  ])
}

///|
fn view_runs_table(
  state : @console.RunsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let rows : Array[@html.Html] = [
    @html.tr([
      @html.th("Run"),
      @html.th("Pipeline"),
      @html.th("Status"),
      @html.th("Created"),
      @html.th("Duration"),
    ]),
  ]
  for record in state.items {
    rows.push(view_run_row(record, emit))
  }
  @html.div(class="table-wrap", [@html.table(rows)])
}

///|
fn view_runs_pager(
  state : @console.RunsState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let has_prev = state.page > 1
  let last_page = if state.page_size <= 0 {
    1
  } else {
    (state.total + state.page_size - 1) / state.page_size
  }
  let has_next = state.page < last_page
  @html.div(class="pager", [
    @html.span(class="muted", "Page \{state.page} / \{last_page}"),
    @html.button(
      type_="button",
      class="btn ghost",
      disabled=!has_prev,
      on_click=emit(@console.Msg::Runs(@console.RunsMsg::PageDelta(-1))),
      "Previous",
    ),
    @html.button(
      type_="button",
      class="btn ghost",
      disabled=!has_next,
      on_click=emit(@console.Msg::Runs(@console.RunsMsg::PageDelta(1))),
      "Next",
    ),
  ])
}

///|
fn view_runs(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let state = model.runs
  let body = match state.load {
    Loading => muted("Loading runs...")
    Failed =>
      error_box(
        match state.error {
          Some(message) => message
          None => "Failed to load runs"
        },
      )
    Loaded =>
      if state.items.is_empty() {
        empty_box("No runs yet. Submit a pipeline from the Pipelines page.")
      } else {
        @html.div([view_runs_table(state, emit), view_runs_pager(state, emit)])
      }
    Idle => empty_box("Runs have not been loaded yet.")
  }
  @html.div(class="stack", [view_runs_filters(state, emit), body])
}

///|
fn view_run_actions(
  state : @console.RunDetailState,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let id = state.run_id
  let can_cancel = match state.record {
    Some(record) =>
      @console.run_is_active(record.status) &&
      state.cancel_load != @console.LoadState::Loading
    None => false
  }
  let polling_label = if state.polling_enabled {
    "Pause polling"
  } else {
    "Resume polling"
  }
  @html.div(class="actions", [
    @html.button(
      type_="button",
      class="btn ghost",
      on_click=emit(@console.Msg::Navigate(@console.Page::PageRuns)),
      "Back to runs",
    ),
    @html.button(
      type_="button",
      class="btn ghost",
      on_click=emit(@console.Msg::RunDetail(@console.RunDetailMsg::Refresh)),
      "Refresh",
    ),
    @html.button(
      type_="button",
      class="btn ghost",
      on_click=emit(
        @console.Msg::RunDetail(@console.RunDetailMsg::TogglePolling),
      ),
      polling_label,
    ),
    @html.button(
      type_="button",
      class="btn danger",
      disabled=!can_cancel,
      on_click=emit(@console.Msg::RunDetail(@console.RunDetailMsg::Cancel(id))),
      if state.cancel_load == @console.LoadState::Loading {
        "Cancelling..."
      } else {
        "Cancel run"
      },
    ),
  ])
}

///|
fn view_run_summary(record : @shared.RunRecord) -> @html.Html {
  let error_line = match record.error {
    Some(error) =>
      @html.p(class="error-text", "Error: \{error.code}: \{error.message}")
    None => @html.nothing
  }
  @html.div(class="meta-grid", [
    @html.span("Run: \{record.id}"),
    @html.span("Pipeline: \{record.pipeline_id}"),
    @html.span("Status: \{@console.run_status_label(record.status)}"),
    @html.span("Created: \{format_timestamp(record.created_at)}"),
    @html.span(
      "Duration: \{@console.run_duration_label(record.started_at, record.finished_at)}",
    ),
    error_line,
  ])
}

///|
fn view_run_steps(steps : Array[@shared.StepRun]) -> @html.Html {
  if steps.is_empty() {
    return muted("No steps recorded for this run.")
  }
  let rows : Array[@html.Html] = [
    @html.tr([
      @html.th("Step"),
      @html.th("Status"),
      @html.th("Attempts"),
      @html.th("Outputs"),
      @html.th("Error"),
    ]),
  ]
  for step in steps {
    let output_names : Array[String] = []
    for output in step.output_refs {
      output_names.push(output.name)
    }
    let error_text = match step.error {
      Some(error) => "\{error.code}: \{error.message}"
      None => "-"
    }
    rows.push(
      @html.tr([
        @html.td(step.step_id),
        @html.td(@console.run_status_label(step.status)),
        @html.td(step.attempts.to_string()),
        @html.td(join_text(output_names, ", ")),
        @html.td(error_text),
      ]),
    )
  }
  @html.div([
    @html.h3("Steps"),
    @html.div(class="table-wrap", [@html.table(rows)]),
  ])
}

///|
fn view_run_logs(state : @console.RunDetailState) -> @html.Html {
  let log_content = if state.logs.is_empty() {
    if state.logs_loaded {
      "(no log output)"
    } else {
      "(loading logs...)"
    }
  } else {
    state.logs
  }
  let eof_text = if state.log_eof { "log complete" } else { "streaming" }
  let poll_text = if state.polling_enabled {
    "polling every 1.2 s"
  } else {
    "polling paused"
  }
  @html.section(class="card", [
    @html.div(class="section-head", [
      @html.h2("Logs"),
      @html.div(class="actions", [
        @html.span(class="muted", "\{eof_text} · \{poll_text}"),
        @html.button(
          type_="button",
          class="btn ghost",
          disabled=state.logs.is_empty(),
          on_click=copy_logs_cmd(state.logs),
          "Copy logs",
        ),
      ]),
    ]),
    match state.log_error {
      Some(message) => error_box(message)
      None => @html.nothing
    },
    @html.pre(id="run-log-output", class="log-output", log_content),
    @html.span(class="muted", "offset \{state.log_offset}"),
  ])
}

///|
fn view_run_detail_body(state : @console.RunDetailState) -> @html.Html {
  match state.load {
    Loading =>
      if state.record is Some(record) {
        @html.div([view_run_summary(record), view_run_steps(record.steps)])
      } else {
        muted("Loading run details...")
      }
    Failed =>
      match state.record {
        Some(record) =>
          @html.div([
            error_box(
              match state.error {
                Some(message) => message
                None => "Failed to load run"
              },
            ),
            view_run_summary(record),
            view_run_steps(record.steps),
          ])
        None =>
          error_box(
            match state.error {
              Some(message) => message
              None => "Failed to load run"
            },
          )
      }
    Loaded | Idle =>
      match state.record {
        Some(record) =>
          @html.div([view_run_summary(record), view_run_steps(record.steps)])
        None => muted("No run selected.")
      }
  }
}

///|
fn view_run_detail(
  model : @console.Model,
  emit : @cmd.Emit[@console.Msg],
) -> @html.Html {
  let state = model.run_detail
  let title = if state.run_id.is_empty() {
    "Run detail"
  } else {
    "Run \{state.run_id}"
  }
  @html.div(class="stack", [
    @html.section(class="card", [
      @html.div(class="section-head", [@html.h2(title)]),
      view_run_actions(state, emit),
      match state.cancel_message {
        Some(message) => @html.p(class="notice", message)
        None => @html.nothing
      },
      match state.cancel_error {
        Some(message) => error_box(message)
        None => @html.nothing
      },
      view_run_detail_body(state),
    ]),
    view_run_logs(state),
  ])
}

///|
fn view(model : @console.Model, emit : @cmd.Emit[@console.Msg]) -> @html.Html {
  let content = match model.page {
    PageOperators => view_operators(model, emit)
    PagePipelines => view_pipelines(model, emit)
    PageRuns => view_runs(model, emit)
    PageRunDetail => view_run_detail(model, emit)
  }
  @html.div(class="app", [
    view_header(model, emit),
    view_nav(model, emit),
    @html.div(class="content", [content]),
  ])
}
