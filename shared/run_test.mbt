///|
test "Run model constructors provide safe defaults" {
  let summary = @shared.ErrorSummary::new("EXECUTION_FAILED", "failed")
  assert_eq(summary.step_id, None)
  let step = @shared.StepRun::new("clean")
  assert_eq(step.status, @shared.RunStatus::Pending)
  assert_eq(step.started_at, None)
  assert_eq(step.finished_at, None)
  assert_eq(step.output_refs.length(), 0)
  assert_eq(step.error, None)
  assert_eq(step.attempts, 0)
  let run = @shared.RunRecord::new("run-1", "pipeline-1", 123L)
  assert_eq(run.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(run.status, @shared.RunStatus::Pending)
  assert_eq(run.created_at, 123L)
  assert_eq(run.started_at, None)
  assert_eq(run.finished_at, None)
  assert_eq(run.steps.length(), 0)
  assert_eq(run.error, None)
  let log = @shared.LogEvent::new(
    "run-1",
    @shared.LogLevel::Warn,
    "warning",
    456L,
  )
  assert_eq(log.step_id, None)
  assert_eq(log.timestamp, 456L)
  assert_eq(log.level, @shared.LogLevel::Warn)
  assert_eq(log.message, "warning")
}

///|
test "RunRecord, StepRun and LogEvent JSON roundtrip" {
  let finished : @shared.StepRun = {
    ..@shared.StepRun::new("clean"),
    status: @shared.RunStatus::Succeeded,
    started_at: Some(1700000101000L),
    finished_at: Some(1700000102000L),
    output_refs: [@shared.DataRef::new("clean_text")],
    attempts: 1,
  }
  let failed : @shared.StepRun = {
    ..@shared.StepRun::new("count"),
    status: @shared.RunStatus::Failed,
    started_at: Some(1700000102000L),
    finished_at: Some(1700000103000L),
    attempts: 2,
    error: Some({
      ..@shared.ErrorSummary::new("EXECUTION_FAILED", "step count failed"),
      step_id: Some("count"),
    }),
  }
  let run : @shared.RunRecord = {
    ..@shared.RunRecord::new("run-1", "pipeline-1", 1700000100000L),
    status: @shared.RunStatus::Failed,
    started_at: Some(1700000101000L),
    finished_at: Some(1700000103000L),
    steps: [finished, failed],
    error: Some(@shared.ErrorSummary::new("EXECUTION_FAILED", "run failed")),
  }
  let parsed : @shared.RunRecord = @json.from_json(
    @json.parse(run.to_json().stringify()),
  )
  assert_eq(parsed, run)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
  let log : @shared.LogEvent = {
    ..@shared.LogEvent::new(
      "run-1",
      @shared.LogLevel::Info,
      "run started",
      1700000100500L,
    ),
    step_id: Some("clean"),
  }
  let parsed_log : @shared.LogEvent = @json.from_json(
    @json.parse(log.to_json().stringify()),
  )
  assert_eq(parsed_log, log)
}

///|
test "RunRecord worker_id is optional and roundtrips" {
  let run = @shared.RunRecord::new("run-1", "pipeline-1", 100L)
  assert_eq(run.worker_id, None)
  let assigned : @shared.RunRecord = { ..run, worker_id: Some("local-1"), }
  let parsed : @shared.RunRecord = @json.from_json(
    @json.parse(assigned.to_json().stringify()),
  )
  assert_eq(parsed.worker_id, Some("local-1"))
  // Legacy records without the field decode to None.
  let legacy : @shared.RunRecord = @json.from_json(
    @json.parse(run.to_json().stringify()),
  )
  assert_eq(legacy.worker_id, None)
}

///|
test "RunRecord rejects missing fields" {
  let missing : @shared.RunRecord? = Some(
    @json.from_json(@json.parse("{\"id\":\"run-1\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
}
