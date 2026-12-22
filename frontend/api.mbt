///|
/// Resolve an API path against the configurable console base URL.
/// Priority: `?api=` query parameter, then `globalThis.OPFORGE_API_BASE`,
/// then same-origin relative path.
extern "js" fn api_url(path : String) -> String =
  #|(path) => {
  #|  let base = "";
  #|  try {
  #|    const params = new URLSearchParams(globalThis.location?.search || "");
  #|    base = params.get("api") || "";
  #|  } catch (_) {}
  #|  if (!base) {
  #|    base = (globalThis.OPFORGE_API_BASE || "").toString();
  #|  }
  #|  if (!base) return path;
  #|  base = base.replace(/\/+$/, "");
  #|  return base + (path.startsWith("/") ? path : "/" + path);
  #|}

///|
extern "js" fn copy_text_to_clipboard(text : String) -> Unit =
  #|(text) => {
  #|  try {
  #|    globalThis.navigator?.clipboard?.writeText(text);
  #|  } catch (_) {}
  #|}

///|
extern "js" fn scroll_logs_to_bottom() -> Unit =
  #|() => {
  #|  try {
  #|    const el = globalThis.document?.getElementById("run-log-output");
  #|    if (el) el.scrollTop = el.scrollHeight;
  #|  } catch (_) {}
  #|}

///|
fn[T] wrap_result(result : Result[T, Error]) -> Result[T, String] {
  match result {
    Ok(value) => Ok(value)
    Err(err) => Err("request failed: \{err}")
  }
}

///|
fn cmd_health(emit : @cmd.Emit[@console.Msg]) -> @cmd.Cmd {
  @rhttp.get(api_url("/api/v1/health")).expect_json(result => {
    emit(@console.Msg::Health(@console.HealthMsg::Checked(wrap_result(result))))
  })
}

///|
fn cmd_fetch_operators(
  path : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  @rhttp.get(api_url(path)).expect_json(result => {
    emit(
      @console.Msg::Operators(
        @console.OperatorsMsg::Loaded(wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_operator_action(
  operator_id : String,
  version : String,
  action : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  let path = @console.operator_action_path(operator_id, version, action)
  @rhttp.post(api_url(path))
  .with_text("")
  .expect_json(result => {
    emit(
      @console.Msg::Operators(
        @console.OperatorsMsg::ActionDone(wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_fetch_pipelines(emit : @cmd.Emit[@console.Msg]) -> @cmd.Cmd {
  @rhttp.get(api_url("/api/v1/pipelines")).expect_json(result => {
    emit(
      @console.Msg::Pipelines(
        @console.PipelinesMsg::Loaded(wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_validate_pipeline(
  text : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  @rhttp.post(api_url("/api/v1/pipelines/validate"))
  .with_text(text)
  .expect_json(result => {
    emit(
      @console.Msg::Pipelines(
        @console.PipelinesMsg::Validated(wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_save_pipeline_create(
  text : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  @rhttp.post(api_url("/api/v1/pipelines"))
  .with_text(text)
  .expect_json(result => {
    emit(
      @console.Msg::Pipelines(@console.PipelinesMsg::Saved(wrap_result(result))),
    )
  })
}

///|
fn cmd_save_pipeline_update(
  pipeline_id : String,
  text : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  let path = @console.pipeline_path(pipeline_id)
  @rhttp.put(api_url(path))
  .with_text(text)
  .expect_json(result => {
    emit(
      @console.Msg::Pipelines(@console.PipelinesMsg::Saved(wrap_result(result))),
    )
  })
}

///|
fn cmd_run_pipeline(text : String, emit : @cmd.Emit[@console.Msg]) -> @cmd.Cmd {
  @rhttp.post(api_url("/api/v1/runs"))
  .with_text(text)
  .expect_json(result => {
    emit(
      @console.Msg::Pipelines(
        @console.PipelinesMsg::RunDone(wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_fetch_runs(path : String, emit : @cmd.Emit[@console.Msg]) -> @cmd.Cmd {
  @rhttp.get(api_url(path)).expect_json(result => {
    emit(@console.Msg::Runs(@console.RunsMsg::Loaded(wrap_result(result))))
  })
}

///|
fn cmd_fetch_run_detail(
  run_id : String,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  let path = @console.run_detail_path(run_id)
  @rhttp.get(api_url(path)).expect_json(result => {
    emit(
      @console.Msg::RunDetail(
        @console.RunDetailMsg::DetailLoaded(run_id, wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_fetch_run_logs(
  run_id : String,
  offset : Int32,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  let path = @console.run_logs_path(run_id, offset)
  @rhttp.get(api_url(path)).expect_json(result => {
    emit(
      @console.Msg::RunDetail(
        @console.RunDetailMsg::LogsLoaded(run_id, wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_cancel_run(run_id : String, emit : @cmd.Emit[@console.Msg]) -> @cmd.Cmd {
  let path = @console.run_cancel_path(run_id)
  @rhttp.post(api_url(path))
  .with_text("")
  .expect_json(result => {
    emit(
      @console.Msg::RunDetail(
        @console.RunDetailMsg::CancelDone(run_id, wrap_result(result)),
      ),
    )
  })
}

///|
fn cmd_poll_run(
  run_id : String,
  offset : Int32,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  let batch = @rabbita.batch([
    cmd_fetch_run_detail(run_id, emit),
    cmd_fetch_run_logs(run_id, offset, emit),
  ])
  @rabbita.delay(batch, 1200)
}

///|
fn command_for_effect(
  effect : @console.Effect,
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  match effect {
    CheckHealth => cmd_health(emit)
    FetchOperators(path) => cmd_fetch_operators(path, emit)
    ActivateOperator(id, version) =>
      cmd_operator_action(id, version, "activate", emit)
    DeprecateOperator(id, version) =>
      cmd_operator_action(id, version, "deprecate", emit)
    FetchPipelines => cmd_fetch_pipelines(emit)
    ValidatePipeline(text) => cmd_validate_pipeline(text, emit)
    SavePipelineCreate(text) => cmd_save_pipeline_create(text, emit)
    SavePipelineUpdate(id, text) => cmd_save_pipeline_update(id, text, emit)
    RunPipeline(text) => cmd_run_pipeline(text, emit)
    FetchRuns(path) => cmd_fetch_runs(path, emit)
    FetchRunDetail(id) => cmd_fetch_run_detail(id, emit)
    FetchRunLogs(id, offset) => cmd_fetch_run_logs(id, offset, emit)
    CancelRun(id) => cmd_cancel_run(id, emit)
    PollRun(id, offset) => cmd_poll_run(id, offset, emit)
  }
}

///|
pub fn commands_for_effects(
  effects : Array[@console.Effect],
  emit : @cmd.Emit[@console.Msg],
) -> @cmd.Cmd {
  if effects.is_empty() {
    @cmd.none
  } else {
    @rabbita.batch(effects.map(effect => command_for_effect(effect, emit)))
  }
}

///|
pub fn copy_logs_cmd(text : String) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => copy_text_to_clipboard(text))
}

///|
pub fn scroll_logs_cmd() -> @cmd.Cmd {
  @cmd.custom_cmd(_ => scroll_logs_to_bottom(), kind=@cmd.after_render)
}

///|
fn scroll_cmd_for_msg(msg : @console.Msg) -> @cmd.Cmd {
  match msg {
    @console.Msg::RunDetail(_) => scroll_logs_cmd()
    _ => @cmd.none
  }
}

///|
pub fn scroll_for_message(msg : @console.Msg) -> @cmd.Cmd {
  scroll_cmd_for_msg(msg)
}
