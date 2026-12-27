///|
test "remote task types roundtrip and default fields" {
  let task = @shared.RemoteTask::new(
    "task-1", "loopback-1", "echo", "hello", 1700000000000L,
  )
  assert_eq(task.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(task.status, @shared.RemoteTaskStatus::Pending)
  assert_eq(task.attempts, 0)
  assert_eq(task.created_at, 1700000000000L)
  assert_eq(task.updated_at, 1700000000000L)
  assert_eq(task.result, None)
  assert_eq(task.error, None)
  assert_eq(@shared.DEFAULT_REMOTE_TASK_LEASE_MS, 30000)
  assert_eq(@shared.REMOTE_TASK_LEASE_MS_MIN, 1)
  assert_eq(@shared.REMOTE_TASK_LEASE_MS_MAX, 3600000)
  assert_eq(@shared.DEFAULT_REMOTE_TASK_MAX_ATTEMPTS, 3)
  assert_eq(@shared.REMOTE_TASK_MAX_ATTEMPTS_MIN, 1)
  assert_eq(@shared.REMOTE_TASK_MAX_ATTEMPTS_MAX, 100)
  assert_eq(task.lease_ms, Some(30000))
  assert_eq(task.max_attempts, Some(3))
  assert_eq(task.lease_expires_at, None)
  assert_eq(task.cancel_reason, None)
  let parsed : @shared.RemoteTask = @json.from_json(
    @json.parse(task.to_json().stringify()),
  )
  assert_eq(parsed, task)
  let serialized = task.to_json().stringify()
  assert_true(serialized.contains("\"status\":\"Pending\""))
  assert_false(@shared.RemoteTaskStatus::Pending.is_terminal())
  assert_false(@shared.RemoteTaskStatus::Running.is_terminal())
  assert_true(@shared.RemoteTaskStatus::Succeeded.is_terminal())
  assert_true(@shared.RemoteTaskStatus::Failed.is_terminal())
  assert_true(@shared.RemoteTaskStatus::Cancelled.is_terminal())
}

///|
test "remote task lease cancel and reclaim types" {
  let request : @shared.RemoteTaskRequest = {
    ..@shared.RemoteTaskRequest::new("w1", "echo"),
    lease_ms: Some(5000),
    max_attempts: Some(2),
  }
  let parsed_request : @shared.RemoteTaskRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed_request, request)
  let renewal = @shared.RemoteTaskRenewal::new("w1")
  let parsed_renewal : @shared.RemoteTaskRenewal = @json.from_json(
    @json.parse(renewal.to_json().stringify()),
  )
  assert_eq(parsed_renewal, renewal)
  let cancel = @shared.RemoteTaskCancelRequest::new(Some("no longer needed"))
  let parsed_cancel : @shared.RemoteTaskCancelRequest = @json.from_json(
    @json.parse(cancel.to_json().stringify()),
  )
  assert_eq(parsed_cancel, cancel)
  let cancelled : @shared.RemoteTask = {
    ..@shared.RemoteTask::new("t", "w1", "echo", "", 10L),
    status: @shared.RemoteTaskStatus::Cancelled,
    cancel_reason: Some("done"),
  }
  let parsed_cancelled : @shared.RemoteTask = @json.from_json(
    @json.parse(cancelled.to_json().stringify()),
  )
  assert_eq(parsed_cancelled, cancelled)
  let pending = @shared.RemoteTask::new("p", "w1", "echo", "", 11L)
  let failed : @shared.RemoteTask = {
    ..@shared.RemoteTask::new("f", "w1", "echo", "", 12L),
    status: @shared.RemoteTaskStatus::Failed,
    error: Some("lease expired"),
  }
  let result = @shared.RemoteTaskReclaimResult::new([pending, failed])
  assert_eq(result.reclaimed.length(), 2)
  assert_eq(result.requeued, 1)
  assert_eq(result.failed, 1)
  let parsed_result : @shared.RemoteTaskReclaimResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(parsed_result, result)
}

///|
test "remote task legacy snapshot decodes optional lease fields" {
  let legacy = "{\"schema_version\":\"1.0\",\"id\":\"task-1\",\"worker_id\":\"w1\",\"kind\":\"echo\",\"payload\":\"hi\",\"status\":\"Pending\",\"attempts\":0,\"created_at\":\"10\",\"updated_at\":\"10\"}"
  let task : @shared.RemoteTask = @json.from_json(@json.parse(legacy))
  assert_eq(task.id, "task-1")
  assert_eq(task.payload, "hi")
  assert_eq(task.lease_ms, None)
  assert_eq(task.max_attempts, None)
  assert_eq(task.lease_expires_at, None)
  assert_eq(task.cancel_reason, None)
  let running_legacy = "{\"schema_version\":\"1.0\",\"id\":\"task-2\",\"worker_id\":\"w1\",\"kind\":\"echo\",\"payload\":\"\",\"status\":\"Running\",\"attempts\":1,\"created_at\":\"10\",\"updated_at\":\"20\"}"
  let running : @shared.RemoteTask = @json.from_json(
    @json.parse(running_legacy),
  )
  assert_eq(running.status, @shared.RemoteTaskStatus::Running)
  assert_eq(running.lease_expires_at, None)
}

///|
test "remote task snapshot preserves schema and order" {
  let first = @shared.RemoteTask::new("a", "w1", "echo", "1", 10L)
  let second = @shared.RemoteTask::new("b", "w1", "echo", "2", 20L)
  let snapshot = @shared.RemoteTaskSnapshot::new([second, first])
  assert_eq(snapshot.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(snapshot.tasks.length(), 2)
  assert_eq(snapshot.tasks[0].id, "b")
  assert_eq(snapshot.tasks[1].id, "a")
  let parsed : @shared.RemoteTaskSnapshot = @json.from_json(
    @json.parse(snapshot.to_json().stringify()),
  )
  assert_eq(parsed, snapshot)
}

///|
test "remote task request and reports decode with defaults" {
  let request : @shared.RemoteTaskRequest = @json.from_json(
    @json.parse("{\"worker_id\":\"w1\",\"kind\":\"echo\",\"payload\":\"ping\"}"),
  )
  assert_eq(request.id, None)
  assert_eq(request.worker_id, "w1")
  assert_eq(request.kind, "echo")
  assert_eq(request.payload, Some("ping"))
  let minimal : @shared.RemoteTaskRequest = @json.from_json(
    @json.parse("{\"worker_id\":\"w1\",\"kind\":\"echo\"}"),
  )
  assert_eq(minimal.payload, None)
  let completion = @shared.RemoteTaskCompletion::new("w1", "pong")
  let parsed_completion : @shared.RemoteTaskCompletion = @json.from_json(
    @json.parse(completion.to_json().stringify()),
  )
  assert_eq(parsed_completion, completion)
  let failure = @shared.RemoteTaskFailure::new("w1", "boom")
  let parsed_failure : @shared.RemoteTaskFailure = @json.from_json(
    @json.parse(failure.to_json().stringify()),
  )
  assert_eq(parsed_failure, failure)
  let missing_completion : @shared.RemoteTaskCompletion? = Some(
    @json.from_json(@json.parse("{\"worker_id\":\"w1\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing_completion, None)
}

///|
test "remote task rejects invalid status and missing required fields" {
  let task = @shared.RemoteTask::new("t", "w", "echo", "", 1L)
  let bad_status : @shared.RemoteTask? = Some(
    @json.from_json(
      @json.parse(
        task
        .to_json()
        .stringify()
        .replace_all(old="\"Pending\"", new="\"Stuck\""),
      ),
    ),
  ) catch {
    _ => None
  }
  assert_eq(bad_status, None)
  let missing_task : @shared.RemoteTask? = Some(
    @json.from_json(@json.parse("{\"id\":\"t\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing_task, None)
  let missing_request : @shared.RemoteTaskRequest? = Some(
    @json.from_json(@json.parse("{\"worker_id\":\"w\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing_request, None)
  let missing_failure : @shared.RemoteTaskFailure? = Some(
    @json.from_json(@json.parse("{\"worker_id\":\"w\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing_failure, None)
}
