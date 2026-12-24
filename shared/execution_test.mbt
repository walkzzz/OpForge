///|
test "ProcessCommand and RunRequest JSON roundtrip" {
  let command = @shared.ProcessCommand::new("git", [
    "diff", "--no-index", "--output={output_dir}/out.txt", "{input_dir}/a.txt", "{input_dir}/b.txt",
  ])
  let descriptor = {
    ..@shared.OperatorDescriptor::new("git.diff", "Git Diff", "1.0.0"),
    runtime_kind: @shared.RuntimeKind::Process,
    process_command: Some(command),
  }
  let parsed_descriptor : @shared.OperatorDescriptor = @json.from_json(
    @json.parse(descriptor.to_json().stringify()),
  )
  assert_eq(parsed_descriptor, descriptor)
  assert_eq(parsed_descriptor.process_command, Some(command))
  let pipeline = @shared.PipelineDefinition::new("p", "Pipeline")
  let request = {
    ..@shared.RunRequest::new(),
    run_id: Some("run-1"),
    pipeline: Some(pipeline),
    timeout_ms: Some(500),
    run_timeout_ms: Some(1000),
    max_retries: Some(2),
    max_parallel_steps: Some(4),
  }
  let parsed_request : @shared.RunRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed_request, request)
  // Fields omitted from JSON decode to None.
  let minimal : @shared.RunRequest = @json.from_json(
    @json.parse("{\"pipeline_id\":\"p\"}"),
  )
  assert_eq(minimal.pipeline_id, Some("p"))
  assert_eq(minimal.pipeline, None)
  assert_eq(minimal.max_retries, None)
  assert_eq(minimal.max_parallel_steps, None)
}

///|
test "RunRequest worker_id is optional and roundtrips" {
  let request = { ..@shared.RunRequest::new(), worker_id: Some("local-1"), }
  let parsed : @shared.RunRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed.worker_id, Some("local-1"))
  let minimal : @shared.RunRequest = @json.from_json(
    @json.parse("{\"pipeline_id\":\"p\"}"),
  )
  assert_eq(minimal.worker_id, None)
  assert_eq(@shared.RunRequest::new().worker_id, None)
}

///|
test "LogChunk JSON roundtrip" {
  let chunk = @shared.LogChunk::new("run-1", 0, 5, "hello", false)
  let parsed : @shared.LogChunk = @json.from_json(
    @json.parse(chunk.to_json().stringify()),
  )
  assert_eq(parsed, chunk)
  let missing : @shared.LogChunk? = Some(
    @json.from_json(@json.parse("{\"run_id\":\"run-1\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
}

///|
test "RunListResult JSON roundtrip" {
  let result = @shared.RunListResult::new(
    [@shared.RunRecord::new("run-1", "pipeline-1", 100L)],
    1,
    1,
    20,
  )
  let parsed : @shared.RunListResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(parsed, result)
  assert_eq(parsed.total, 1)
  assert_eq(parsed.items[0].id, "run-1")
  let missing : @shared.RunListResult? = Some(
    @json.from_json(@json.parse("{\"total\":1}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
}
