///|
fn sample_operator(
  status : @shared.OperatorStatus,
) -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    status,
  }
}

///|
fn sample_pipeline(id : String) -> @shared.PipelineDefinition {
  @shared.PipelineDefinition::new(id, "Demo Pipeline")
}

///|
fn sample_run(id : String, status : @shared.RunStatus) -> @shared.RunRecord {
  {
    ..@shared.RunRecord::new(id, "pipeline-a", 100L),
    status,
    started_at: Some(100L),
    finished_at: Some(250L),
  }
}

///|
fn sample_list_result(
  operator : @shared.OperatorDescriptor,
) -> @shared.OperatorListResult {
  @shared.OperatorListResult::new([operator], 1, 1, 20)
}

///|
fn sample_run_list(record : @shared.RunRecord) -> @shared.RunListResult {
  @shared.RunListResult::new([record], 1, 1, 20)
}

///|
fn sample_issue(
  code : String,
  step_id : String?,
  field : String?,
) -> @shared.ValidationIssue {
  @shared.ValidationIssue::new(
    code,
    step_id,
    field,
    "issue message",
    @shared.ValidationSeverity::Error,
  )
}

///|
fn sample_chunk(
  offset : Int32,
  next_offset : Int32,
  content : String,
  eof : Bool,
) -> @shared.LogChunk {
  @shared.LogChunk::new("run-1", offset, next_offset, content, eof)
}

///|
test "initial update sets loading states and initial effects" {
  let update = initial_update()
  assert_eq(update.model.page, PageOperators)
  assert_eq(update.model.health.load, Loading)
  assert_eq(update.model.operators.load, Loading)
  assert_eq(update.model.pipelines.run_load, Idle)
  assert_eq(update.effects, [
    CheckHealth,
    FetchOperators("/api/v1/operators?page=1&page_size=20"),
  ])
  assert_eq(update.model.pipelines.editor_text, default_pipeline_json())
}

///|
test "default pipeline template is valid JSON pipeline" {
  let parsed : @shared.PipelineDefinition = @json.from_json(
    @json.parse(default_pipeline_json()),
  )
  assert_eq(parsed.id, "pipeline-web-demo")
  assert_eq(parsed.steps.length(), 1)
}

///|
test "operator query path includes filters and run query includes paging" {
  let model = initial_update().model
  let model = update(model, Operators(Filter(Status, "active"))).model
  let model = update(model, Operators(Filter(Category, "text"))).model
  let model = update(model, Operators(Filter(Modality, "text"))).model
  let model = update(model, Operators(Filter(Tag, "demo"))).model
  let model = update(model, Operators(Filter(Keyword, "len"))).model
  assert_eq(
    operator_query_path(model),
    "/api/v1/operators?page=1&page_size=20&status=active&category=text&modality=text&tag=demo&keyword=len",
  )
  let model = update(model, Runs(FilterStatus("failed"))).model
  let model = update(model, Runs(FilterPipelineId("pipeline-a"))).model
  assert_eq(
    run_query_path(model),
    "/api/v1/runs?page=1&page_size=20&status=failed&pipeline_id=pipeline-a",
  )
  let model = update(model, Runs(PageDelta(1))).model
  assert_eq(model.runs.page, 2)
  assert_eq(
    run_query_path(model),
    "/api/v1/runs?page=2&page_size=20&status=failed&pipeline_id=pipeline-a",
  )
}

///|
test "navigation lazily loads pages and avoids duplicate effects" {
  let model = initial_model()
  let to_pipelines = update(model, Navigate(PagePipelines))
  assert_eq(to_pipelines.model.page, PagePipelines)
  assert_eq(to_pipelines.model.pipelines.load, Loading)
  assert_eq(to_pipelines.effects, [FetchPipelines])
  let to_runs = update(model, Navigate(PageRuns))
  assert_eq(to_runs.model.page, PageRuns)
  assert_eq(to_runs.model.runs.load, Loading)
  assert_eq(to_runs.effects, [FetchRuns("/api/v1/runs?page=1&page_size=20")])
  let loaded_model = {
    ..model,
    pipelines: { ..model.pipelines, load: Loaded, },
    runs: { ..model.runs, load: Loaded, },
  }
  assert_eq(update(loaded_model, Navigate(PagePipelines)).effects, [])
  assert_eq(update(loaded_model, Navigate(PageRuns)).effects, [])
  let detail = update(model, Navigate(PageRunDetail))
  assert_eq(detail.model.page, PageRunDetail)
  assert_eq(detail.effects, [])
}

///|
test "health messages update loading loaded and failed states" {
  let model = initial_model()
  let checking = update(model, Health(Check))
  assert_eq(checking.model.health.load, Loading)
  assert_eq(checking.effects, [CheckHealth])
  let health = @shared.HealthResponse::ok()
  let loaded = update(model, Health(Checked(Ok(health))))
  assert_eq(loaded.model.health.load, Loaded)
  assert_eq(loaded.model.health.response, Some(health))
  assert_eq(loaded.effects, [])
  let failed = update(model, Health(Checked(Err("offline"))))
  assert_eq(failed.model.health.load, Failed)
  assert_eq(failed.model.health.error, Some("offline"))
}

///|
test "operator refresh filter select and clear work" {
  let model = update(initial_model(), Navigate(PageOperators)).model
  let refreshed = update(model, Operators(Filter(Status, "active")))
  assert_eq(refreshed.model.operators.filter_status, "active")
  assert_eq(refreshed.effects, [])
  let fetch = update(refreshed.model, Operators(Refresh))
  assert_eq(fetch.model.operators.load, Loading)
  assert_eq(fetch.effects, [
    FetchOperators("/api/v1/operators?page=1&page_size=20&status=active"),
  ])
  let descriptor = sample_operator(@shared.OperatorStatus::Active)
  let selected = update(fetch.model, Operators(Select(descriptor)))
  assert_eq(selected.model.operators.selected, Some(descriptor))
  let cleared = update(selected.model, Operators(ClearSelection))
  assert_eq(cleared.model.operators.selected, None)
}

///|
test "operator list result handles success failure and empty data" {
  let model = initial_model()
  let operator = sample_operator(@shared.OperatorStatus::Active)
  let response : @shared.ApiResponse[@shared.OperatorListResult] = @shared.ApiResponse::success(
    sample_list_result(operator),
  )
  let loaded = update(model, Operators(Loaded(Ok(response))))
  assert_eq(loaded.model.operators.load, Loaded)
  assert_eq(loaded.model.operators.items.length(), 1)
  assert_eq(loaded.model.operators.total, 1)
  assert_eq(loaded.model.operators.error, None)
  let failure : @shared.ApiResponse[@shared.OperatorListResult] = @shared.ApiResponse::failure(
    @shared.OpforgeError::validation("bad filter"),
  )
  let failed = update(model, Operators(Loaded(Ok(failure))))
  assert_eq(failed.model.operators.load, Failed)
  assert_eq(failed.model.operators.error, Some("VALIDATION_ERROR: bad filter"))
  let transport = update(model, Operators(Loaded(Err("request failed"))))
  assert_eq(transport.model.operators.load, Failed)
  assert_eq(transport.model.operators.error, Some("request failed"))
  let empty : @shared.ApiResponse[@shared.OperatorListResult] = @shared.ApiResponse::success(
    @shared.OperatorListResult::new([], 0, 1, 20),
  )
  let empty_loaded = update(model, Operators(Loaded(Ok(empty))))
  assert_eq(empty_loaded.model.operators.load, Loaded)
  assert_eq(empty_loaded.model.operators.items.length(), 0)
}

///|
test "operator activate and deprecate enforce lifecycle states" {
  let model = initial_model()
  let draft = sample_operator(@shared.OperatorStatus::Draft)
  let activating = update(model, Operators(Activate(draft)))
  assert_eq(activating.model.operators.action_load, Loading)
  assert_eq(activating.effects, [ActivateOperator("text.length", "1.0.0")])
  let active = sample_operator(@shared.OperatorStatus::Active)
  let bad_activate = update(model, Operators(Activate(active)))
  assert_eq(bad_activate.effects, [])
  assert_eq(
    bad_activate.model.operators.action_error,
    Some("Only Draft operators can be activated"),
  )
  let deprecating = update(model, Operators(Deprecate(active)))
  assert_eq(deprecating.model.operators.action_load, Loading)
  assert_eq(deprecating.effects, [DeprecateOperator("text.length", "1.0.0")])
  let bad_deprecate = update(model, Operators(Deprecate(draft)))
  assert_eq(bad_deprecate.effects, [])
  assert_eq(
    bad_deprecate.model.operators.action_error,
    Some("Only Active operators can be deprecated"),
  )
}

///|
test "operator action results update selection and refresh list" {
  let model = initial_model()
  let deprecated = sample_operator(@shared.OperatorStatus::Deprecated)
  let response : @shared.ApiResponse[@shared.OperatorDescriptor] = @shared.ApiResponse::success(
    deprecated,
  )
  let done = update(model, Operators(ActionDone(Ok(response))))
  assert_eq(done.model.operators.action_load, Loaded)
  assert_eq(done.model.operators.selected, Some(deprecated))
  match done.model.operators.action_message {
    Some(message) => {
      assert_true(message.contains("text.length@1.0.0"))
      assert_true(message.contains("deprecated"))
    }
    None => abort("missing action success message")
  }
  assert_eq(done.effects, [
    FetchOperators("/api/v1/operators?page=1&page_size=20"),
  ])
  let failure : @shared.ApiResponse[@shared.OperatorDescriptor] = @shared.ApiResponse::failure(
    @shared.OpforgeError::conflict("cannot activate"),
  )
  let failed = update(model, Operators(ActionDone(Ok(failure))))
  assert_eq(failed.model.operators.action_load, Failed)
  assert_eq(
    failed.model.operators.action_error,
    Some("CONFLICT: cannot activate"),
  )
  assert_eq(failed.effects, [])
  let transport = update(model, Operators(ActionDone(Err("network down"))))
  assert_eq(transport.model.operators.action_error, Some("network down"))
}

///|
test "pipeline load edit validate and errors" {
  let model = initial_model()
  let pipeline = sample_pipeline("p1")
  let loaded_into_editor = update(model, Pipelines(Load(pipeline)))
  assert_eq(
    loaded_into_editor.model.pipelines.editor_text,
    pipeline.to_json().stringify(),
  )
  let edited = update(loaded_into_editor.model, Pipelines(EditorInput("{}")))
  assert_eq(edited.model.pipelines.editor_text, "{}")
  let empty_model = {
    ..edited.model,
    pipelines: { ..edited.model.pipelines, editor_text: "   ", },
  }
  let empty_validate = update(empty_model, Pipelines(Validate))
  assert_eq(empty_validate.effects, [])
  assert_eq(
    empty_validate.model.pipelines.validation_error,
    Some("Pipeline JSON is empty"),
  )
  let validating = update(edited.model, Pipelines(Validate))
  assert_eq(validating.model.pipelines.validation_load, Loading)
  assert_eq(validating.effects, [ValidatePipeline("{}")])
  let issue = sample_issue("STEP_BAD", Some("count"), Some("params.text"))
  let report = @shared.ValidationReport::new([issue], [])
  let report_response : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    report,
  )
  let validated = update(
    validating.model,
    Pipelines(Validated(Ok(report_response))),
  )
  assert_eq(validated.model.pipelines.validation_load, Loaded)
  assert_eq(validated.model.pipelines.validation_report, Some(report))
  let invalid_json : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::failure(
    @shared.OpforgeError::invalid_json("request body must be valid JSON"),
  )
  let invalid = update(validating.model, Pipelines(Validated(Ok(invalid_json))))
  assert_eq(invalid.model.pipelines.validation_load, Failed)
  assert_eq(
    invalid.model.pipelines.validation_error,
    Some("INVALID_JSON: request body must be valid JSON"),
  )
  let transport = update(
    validating.model,
    Pipelines(Validated(Err("request failed"))),
  )
  assert_eq(transport.model.pipelines.validation_error, Some("request failed"))
  let listed : @shared.ApiResponse[Array[@shared.PipelineDefinition]] = @shared.ApiResponse::success([
      pipeline,
    ],
  )
  let list_loaded = update(model, Pipelines(Loaded(Ok(listed))))
  assert_eq(list_loaded.model.pipelines.load, Loaded)
  assert_eq(list_loaded.model.pipelines.items.length(), 1)
  let failed_list = update(model, Pipelines(Loaded(Err("offline"))))
  assert_eq(failed_list.model.pipelines.load, Failed)
  assert_eq(failed_list.model.pipelines.error, Some("offline"))
}

///|
test "pipeline save creates falls back to put on conflict and reports errors" {
  let model = initial_model()
  let saving = update(model, Pipelines(Save))
  assert_eq(saving.model.pipelines.save_load, Loading)
  assert_eq(saving.effects, [SavePipelineCreate(model.pipelines.editor_text)])
  let conflict : @shared.ApiResponse[@shared.PipelineDefinition] = @shared.ApiResponse::failure(
    @shared.OpforgeError::conflict("pipeline exists"),
  )
  let fallback = update(saving.model, Pipelines(Saved(Ok(conflict))))
  assert_true(fallback.model.pipelines.save_updating)
  assert_eq(fallback.effects, [
    SavePipelineUpdate("pipeline-web-demo", model.pipelines.editor_text),
  ])
  let pipeline = sample_pipeline("pipeline-web-demo")
  let saved_response : @shared.ApiResponse[@shared.PipelineDefinition] = @shared.ApiResponse::success(
    pipeline,
  )
  let saved = update(fallback.model, Pipelines(Saved(Ok(saved_response))))
  assert_eq(saved.model.pipelines.save_load, Loaded)
  assert_eq(
    saved.model.pipelines.save_message,
    Some("Saved pipeline pipeline-web-demo: Demo Pipeline"),
  )
  assert_true(!saved.model.pipelines.save_updating)
  assert_eq(saved.effects, [FetchPipelines])
  let conflict_again = update(fallback.model, Pipelines(Saved(Ok(conflict))))
  assert_eq(conflict_again.effects, [])
  assert_eq(
    conflict_again.model.pipelines.save_error,
    Some("CONFLICT: pipeline exists"),
  )
  let other_error : @shared.ApiResponse[@shared.PipelineDefinition] = @shared.ApiResponse::failure(
    @shared.OpforgeError::unprocessable_entity("pipeline invalid"),
  )
  let failed = update(saving.model, Pipelines(Saved(Ok(other_error))))
  assert_eq(failed.model.pipelines.save_load, Failed)
  assert_eq(
    failed.model.pipelines.save_error,
    Some("UNPROCESSABLE_ENTITY: pipeline invalid"),
  )
  let transport = update(saving.model, Pipelines(Saved(Err("offline"))))
  assert_eq(transport.model.pipelines.save_error, Some("offline"))
  let bad_editor_model = {
    ..saving.model,
    pipelines: { ..saving.model.pipelines, editor_text: "not json", },
  }
  let bad_conflict = update(bad_editor_model, Pipelines(Saved(Ok(conflict))))
  assert_eq(bad_conflict.effects, [])
  assert_eq(
    bad_conflict.model.pipelines.save_error,
    Some("CONFLICT: pipeline exists"),
  )
  let empty_model = {
    ..model,
    pipelines: { ..model.pipelines, editor_text: " ", },
  }
  let empty_save = update(empty_model, Pipelines(Save))
  assert_eq(empty_save.effects, [])
  assert_eq(
    empty_save.model.pipelines.save_error,
    Some("Pipeline JSON is empty"),
  )
}

///|
test "pipeline run submits and jumps to run detail" {
  let model = initial_model()
  let running = update(model, Pipelines(Run))
  assert_eq(running.model.pipelines.run_load, Loading)
  assert_eq(running.effects, [RunPipeline(model.pipelines.editor_text)])
  let record = sample_run("run-1", @shared.RunStatus::Running)
  let response : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success(
    record,
  )
  let done = update(running.model, Pipelines(RunDone(Ok(response))))
  assert_eq(done.model.page, PageRunDetail)
  assert_eq(done.model.run_detail.run_id, "run-1")
  assert_eq(done.model.run_detail.load, Loaded)
  assert_eq(done.model.run_detail.record, Some(record))
  assert_eq(done.effects[0], FetchRunLogs("run-1", 0))
  assert_eq(done.effects[1], PollRun("run-1", 0))
  assert_eq(done.model.runs.load, Idle)
  let terminal = sample_run("run-2", @shared.RunStatus::Succeeded)
  let terminal_response : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success(
    terminal,
  )
  let terminal_done = update(
    running.model,
    Pipelines(RunDone(Ok(terminal_response))),
  )
  assert_eq(terminal_done.effects, [FetchRunLogs("run-2", 0)])
  let failure : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::failure(
    @shared.OpforgeError::validation("pipeline validation failed"),
  )
  let failed = update(running.model, Pipelines(RunDone(Ok(failure))))
  assert_eq(failed.model.pipelines.run_load, Failed)
  assert_eq(
    failed.model.pipelines.run_error,
    Some("VALIDATION_ERROR: pipeline validation failed"),
  )
  assert_eq(failed.effects, [])
  let transport = update(running.model, Pipelines(RunDone(Err("offline"))))
  assert_eq(transport.model.pipelines.run_error, Some("offline"))
  let empty_model = {
    ..model,
    pipelines: { ..model.pipelines, editor_text: "", },
  }
  let empty_run = update(empty_model, Pipelines(Run))
  assert_eq(empty_run.effects, [])
  assert_eq(empty_run.model.pipelines.run_error, Some("Pipeline JSON is empty"))
}

///|
test "runs list filtering paging and selection" {
  let model = initial_model()
  let refreshed = update(model, Runs(Refresh))
  assert_eq(refreshed.model.runs.load, Loading)
  assert_eq(refreshed.effects, [FetchRuns("/api/v1/runs?page=1&page_size=20")])
  let record = sample_run("run-1", @shared.RunStatus::Failed)
  let response : @shared.ApiResponse[@shared.RunListResult] = @shared.ApiResponse::success(
    sample_run_list(record),
  )
  let loaded = update(refreshed.model, Runs(Loaded(Ok(response))))
  assert_eq(loaded.model.runs.load, Loaded)
  assert_eq(loaded.model.runs.items.length(), 1)
  assert_eq(loaded.model.runs.total, 1)
  let failure : @shared.ApiResponse[@shared.RunListResult] = @shared.ApiResponse::failure(
    @shared.OpforgeError::validation("bad page"),
  )
  let failed = update(refreshed.model, Runs(Loaded(Ok(failure))))
  assert_eq(failed.model.runs.load, Failed)
  assert_eq(failed.model.runs.error, Some("VALIDATION_ERROR: bad page"))
  let transport = update(refreshed.model, Runs(Loaded(Err("offline"))))
  assert_eq(transport.model.runs.error, Some("offline"))
  let filtered_step = update(loaded.model, Runs(FilterStatus("failed")))
  assert_eq(filtered_step.model.runs.filter_status, "failed")
  assert_eq(filtered_step.model.runs.page, 1)
  let filtered_step = update(filtered_step.model, Runs(FilterPipelineId("p1")))
  assert_eq(filtered_step.model.runs.filter_pipeline_id, "p1")
  assert_eq(filtered_step.effects, [])
  let filtered = filtered_step.model
  let paged = update(filtered, Runs(PageDelta(-1)))
  assert_eq(paged.effects, [])
  assert_eq(paged.model.runs.page, 1)
  let next_page = update(filtered, Runs(PageDelta(1)))
  assert_eq(next_page.model.runs.page, 2)
  assert_eq(next_page.effects, [
    FetchRuns("/api/v1/runs?page=2&page_size=20&status=failed&pipeline_id=p1"),
  ])
  let selected = update(loaded.model, Runs(Select("run-9")))
  assert_eq(selected.model.page, PageRunDetail)
  assert_eq(selected.model.run_detail.run_id, "run-9")
  assert_eq(selected.model.run_detail.load, Loading)
  assert_eq(selected.effects, [
    FetchRunDetail("run-9"),
    FetchRunLogs("run-9", 0),
  ])
}

///|
test "run detail logs polling cancel and stale responses" {
  let base = update(initial_model(), Runs(Select("run-1"))).model
  let record = sample_run("run-1", @shared.RunStatus::Running)
  let detail_response : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success(
    record,
  )
  let loaded = update(
    base,
    RunDetail(DetailLoaded("run-1", Ok(detail_response))),
  )
  assert_eq(loaded.model.run_detail.load, Loaded)
  assert_eq(loaded.model.run_detail.record, Some(record))
  assert_eq(loaded.effects, [PollRun("run-1", 0)])
  let stale = update(
    base,
    RunDetail(DetailLoaded("other-run", Ok(detail_response))),
  )
  assert_eq(stale.model.run_detail.load, Loading)
  assert_eq(stale.effects, [])
  let paused = update(loaded.model, RunDetail(TogglePolling))
  assert_eq(paused.model.run_detail.polling_enabled, false)
  assert_eq(paused.effects, [])
  let resumed = update(paused.model, RunDetail(TogglePolling))
  assert_eq(resumed.model.run_detail.polling_enabled, true)
  assert_eq(resumed.effects, [PollRun("run-1", 0)])
  let first_logs = update(
    loaded.model,
    RunDetail(
      LogsLoaded(
        "run-1",
        Ok(@shared.ApiResponse::success(sample_chunk(0, 5, "hello", false))),
      ),
    ),
  )
  assert_eq(first_logs.model.run_detail.logs, "hello")
  assert_eq(first_logs.model.run_detail.log_offset, 5)
  assert_eq(first_logs.model.run_detail.log_eof, false)
  let duplicate = update(
    first_logs.model,
    RunDetail(
      LogsLoaded(
        "run-1",
        Ok(@shared.ApiResponse::success(sample_chunk(0, 5, "hello", false))),
      ),
    ),
  )
  assert_eq(duplicate.model.run_detail.logs, "hello")
  assert_eq(duplicate.model.run_detail.log_offset, 5)
  let second = update(
    first_logs.model,
    RunDetail(
      LogsLoaded(
        "run-1",
        Ok(@shared.ApiResponse::success(sample_chunk(5, 10, "world", true))),
      ),
    ),
  )
  assert_eq(second.model.run_detail.logs, "helloworld")
  assert_eq(second.model.run_detail.log_offset, 10)
  assert_true(second.model.run_detail.log_eof)
  let wrong_id_logs = update(
    first_logs.model,
    RunDetail(
      LogsLoaded(
        "other-run",
        Ok(@shared.ApiResponse::success(sample_chunk(5, 8, "bad", false))),
      ),
    ),
  )
  assert_eq(wrong_id_logs.model.run_detail.logs, "hello")
  let log_failure : @shared.ApiResponse[@shared.LogChunk] = @shared.ApiResponse::failure(
    @shared.OpforgeError::not_found("run missing"),
  )
  let failed_logs = update(
    first_logs.model,
    RunDetail(LogsLoaded("run-1", Ok(log_failure))),
  )
  assert_eq(
    failed_logs.model.run_detail.log_error,
    Some("NOT_FOUND: run missing"),
  )
  assert_true(failed_logs.model.run_detail.logs_loaded)
  let transport_logs = update(
    first_logs.model,
    RunDetail(LogsLoaded("run-1", Err("offline"))),
  )
  assert_eq(transport_logs.model.run_detail.log_error, Some("offline"))
  let refreshing = update(second.model, RunDetail(Refresh))
  assert_eq(refreshing.effects, [
    FetchRunDetail("run-1"),
    FetchRunLogs("run-1", 10),
  ])
  let cancelling = update(loaded.model, RunDetail(Cancel("run-1")))
  assert_eq(cancelling.model.run_detail.cancel_load, Loading)
  assert_eq(cancelling.effects, [CancelRun("run-1")])
  let duplicate_cancel = update(cancelling.model, RunDetail(Cancel("run-1")))
  assert_eq(duplicate_cancel.effects, [])
  let cancel_response : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success({
      ..record,
      status: @shared.RunStatus::Cancelled,
    },
  )
  let cancelled = update(
    cancelling.model,
    RunDetail(CancelDone("run-1", Ok(cancel_response))),
  )
  assert_eq(cancelled.model.run_detail.cancel_load, Loaded)
  assert_eq(
    cancelled.model.run_detail.cancel_message,
    Some("Cancellation requested"),
  )
  assert_eq(cancelled.effects, [])
  let stale_cancel = update(
    cancelling.model,
    RunDetail(CancelDone("other-run", Err("offline"))),
  )
  assert_eq(stale_cancel.model.run_detail.cancel_load, Loading)
  let terminal = sample_run("run-1", @shared.RunStatus::Succeeded)
  let terminal_response : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success(
    terminal,
  )
  let terminal_model = update(
      base,
      RunDetail(DetailLoaded("run-1", Ok(terminal_response))),
    ).model
  assert_eq(terminal_model.run_detail.record, Some(terminal))
  let terminal_cancel = update(terminal_model, RunDetail(Cancel("run-1")))
  assert_eq(terminal_cancel.effects, [])
  assert_eq(
    terminal_cancel.model.run_detail.cancel_error,
    Some("Run is already finished"),
  )
  let failed_detail : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::failure(
    @shared.OpforgeError::not_found("run missing"),
  )
  let detail_failed = update(
    base,
    RunDetail(DetailLoaded("run-1", Ok(failed_detail))),
  )
  assert_eq(detail_failed.model.run_detail.load, Failed)
  assert_eq(
    detail_failed.model.run_detail.error,
    Some("NOT_FOUND: run missing"),
  )
  let detail_transport = update(
    base,
    RunDetail(DetailLoaded("run-1", Err("offline"))),
  )
  assert_eq(detail_transport.model.run_detail.error, Some("offline"))
  let cancel_failed = update(
    cancelling.model,
    RunDetail(CancelDone("run-1", Err("offline"))),
  )
  assert_eq(cancel_failed.model.run_detail.cancel_load, Failed)
  assert_eq(cancel_failed.model.run_detail.cancel_error, Some("offline"))
}

///|
test "labels durations locations and paths" {
  assert_true(run_is_active(@shared.RunStatus::Pending))
  assert_true(run_is_active(@shared.RunStatus::Running))
  assert_true(!run_is_active(@shared.RunStatus::Succeeded))
  assert_eq(run_status_label(@shared.RunStatus::Failed), "failed")
  assert_eq(operator_status_label(@shared.OperatorStatus::Draft), "draft")
  assert_eq(run_duration_label(None, None), "-")
  assert_eq(run_duration_label(Some(100L), None), "running")
  assert_eq(run_duration_label(Some(100L), Some(150L)), "50 ms")
  assert_eq(run_duration_label(Some(100L), Some(3250L)), "3 s")
  assert_eq(run_duration_label(Some(100L), Some(121000L)), "2 min")
  assert_eq(run_duration_label(Some(100L), Some(50L)), "0 ms")
  assert_eq(
    validation_issue_location(sample_issue("E", Some("s1"), None)),
    "step=s1",
  )
  assert_eq(
    validation_issue_location(sample_issue("E", None, Some("field"))),
    "field=field",
  )
  assert_eq(
    validation_issue_location(sample_issue("E", Some("s1"), Some("f"))),
    "step=s1 field=f",
  )
  assert_eq(validation_issue_location(sample_issue("E", None, None)), "")
  assert_eq(
    operator_action_path("text.length", "1.0.0", "activate"),
    "/api/v1/operators/text.length/versions/1.0.0/activate",
  )
  assert_eq(pipeline_path("p1"), "/api/v1/pipelines/p1")
  assert_eq(run_detail_path("run-1"), "/api/v1/runs/run-1")
  assert_eq(run_logs_path("run-1", 42), "/api/v1/runs/run-1/logs?offset=42")
  assert_eq(run_cancel_path("run-1"), "/api/v1/runs/run-1/cancel")
}

///|
test "append log chunk handles matching and mismatched offsets" {
  let (logs, offset, eof) = append_log_chunk(
    "",
    0,
    false,
    sample_chunk(0, 3, "abc", false),
  )
  assert_eq(logs, "abc")
  assert_eq(offset, 3)
  assert_eq(eof, false)
  let (logs2, offset2, eof2) = append_log_chunk(
    logs,
    offset,
    eof,
    sample_chunk(0, 3, "dup", false),
  )
  assert_eq(logs2, "abc")
  assert_eq(offset2, 3)
  assert_eq(eof2, false)
  let (logs3, offset3, eof3) = append_log_chunk(
    logs,
    offset,
    eof,
    sample_chunk(3, 4, "d", true),
  )
  assert_eq(logs3, "abcd")
  assert_eq(offset3, 4)
  assert_eq(eof3, true)
}

///|
test "api error text handles success and failure responses" {
  let success : @shared.ApiResponse[String] = @shared.ApiResponse::success("ok")
  assert_eq(api_error_text(success), "request failed")
  let failure : @shared.ApiResponse[String] = @shared.ApiResponse::failure(
    @shared.OpforgeError::not_found("missing"),
  )
  assert_eq(api_error_text(failure), "NOT_FOUND: missing")
  let data = response_data(failure)
  assert_true(data is Err("NOT_FOUND: missing"))
  let ok = response_data(success)
  assert_eq(ok, Ok("ok"))
  let empty : @shared.ApiResponse[String] = { ..success, data: None, }
  assert_true(response_data(empty) is Err("response data is missing"))
}

///|
test "console navigation and pipeline result edge branches" {
  let base = initial_model()
  let idle_operators = { ..base, operators: { ..base.operators, load: Idle, }, }
  let nav = update(idle_operators, Msg::Navigate(PageOperators))
  assert_eq(nav.model.page, PageOperators)
  assert_eq(nav.model.operators.load, Loading)
  assert_eq(nav.model.operators.error, None)
  assert_eq(nav.effects, [
    FetchOperators("/api/v1/operators?page=1&page_size=20"),
  ])

  let missing_list_data : @shared.ApiResponse[Array[@shared.PipelineDefinition]] = {
    ..@shared.ApiResponse::success([]),
    data: None,
  }
  let list_step = update(
    base,
    Msg::Pipelines(PipelinesMsg::Loaded(Ok(missing_list_data))),
  )
  assert_eq(list_step.model.pipelines.load, Failed)
  assert_eq(list_step.model.pipelines.error, Some("response data is missing"))
  assert_eq(list_step.effects, [])

  let missing_saved_data : @shared.ApiResponse[@shared.PipelineDefinition] = {
    ..@shared.ApiResponse::success(sample_pipeline("p")),
    data: None,
  }
  let saved_no_data = update(
    base,
    Msg::Pipelines(PipelinesMsg::Saved(Ok(missing_saved_data))),
  )
  assert_eq(saved_no_data.model.pipelines.save_load, Failed)
  assert_eq(
    saved_no_data.model.pipelines.save_error,
    Some("response data is missing"),
  )
  assert_eq(saved_no_data.effects, [])

  let failed_without_error : @shared.ApiResponse[@shared.PipelineDefinition] = {
    ok: false,
    data: None,
    error: None,
  }
  let saved_no_error = update(
    base,
    Msg::Pipelines(PipelinesMsg::Saved(Ok(failed_without_error))),
  )
  assert_eq(saved_no_error.model.pipelines.save_load, Failed)
  assert_eq(saved_no_error.model.pipelines.save_error, Some("request failed"))

  let refreshed = update(base, Msg::Pipelines(PipelinesMsg::Refresh))
  assert_eq(refreshed.model.pipelines.load, Loading)
  assert_eq(refreshed.model.pipelines.error, None)
  assert_eq(refreshed.effects, [FetchPipelines])
}

///|
test "status labels and query joining cover all variants" {
  let empty_parts : Array[String] = []
  assert_eq(join_query("base", empty_parts), "base")
  assert_eq(join_query("base", ["a=1"]), "base?a=1")
  assert_eq(join_query("base", ["a=1", "b=2"]), "base?a=1&b=2")
  assert_eq(run_status_label(@shared.RunStatus::Pending), "pending")
  assert_eq(run_status_label(@shared.RunStatus::Running), "running")
  assert_eq(run_status_label(@shared.RunStatus::Succeeded), "succeeded")
  assert_eq(run_status_label(@shared.RunStatus::Failed), "failed")
  assert_eq(run_status_label(@shared.RunStatus::Cancelled), "cancelled")
  assert_eq(operator_status_label(@shared.OperatorStatus::Draft), "draft")
  assert_eq(operator_status_label(@shared.OperatorStatus::Active), "active")
  assert_eq(
    operator_status_label(@shared.OperatorStatus::Deprecated),
    "deprecated",
  )
}
