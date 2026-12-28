///|
fn rt_parse_task_payload(
  text : String,
) -> @shared.ApiResponse[@shared.RemoteTask] raise {
  @json.from_json(@json.parse(text))
}

///|
fn rt_parse_task_list_payload(
  text : String,
) -> @shared.ApiResponse[Array[@shared.RemoteTask]] raise {
  @json.from_json(@json.parse(text))
}

///|
fn rt_api_error_code(text : String) -> @shared.ErrorCode raise {
  let response : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(text),
  )
  match response.error {
    Some(error) => error.code
    None => abort("missing error payload")
  }
}

///|
fn rt_api_task_data(
  response : @shared.ApiResponse[@shared.RemoteTask],
) -> @shared.RemoteTask {
  match response.data {
    Some(task) => task
    None => abort("missing remote task data")
  }
}

///|
async fn rt_api_register_worker(
  base : String,
  id : String,
  timeout_ms : Int32,
) -> Unit {
  let descriptor : @shared.WorkerDescriptor = {
    ..@shared.WorkerDescriptor::new(id, "Worker \{id}"),
    heartbeat_timeout_ms: timeout_ms,
  }
  let (header, body) = @http.post_text(
    "\{base}/api/v1/workers",
    descriptor.to_json().stringify(),
  )
  assert_eq(header.code, 201)
  assert_true(parse_worker_payload(body.text()).ok)
}

///|
async test "remote task API loopback lifecycle" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    rt_api_register_worker(base, "w2", 300000)
    // Dispatch.
    let request = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("task-1"),
      payload: Some("pong"),
    }
    let (create_header, create_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      request.to_json().stringify(),
    )
    assert_eq(create_header.code, 201)
    let created = rt_api_task_data(rt_parse_task_payload(create_body.text()))
    assert_eq(created.id, "task-1")
    assert_eq(created.status, @shared.RemoteTaskStatus::Pending)
    assert_eq(created.payload, "pong")
    // Duplicate dispatch conflicts.
    let (dup_header, dup_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      request.to_json().stringify(),
    )
    assert_eq(dup_header.code, 409)
    assert_eq(rt_api_error_code(dup_body.text()), @shared.ErrorCode::Conflict)
    // List and get.
    let (list_header, list_body) = @http.get("\{base}/api/v1/remote-tasks")
    assert_eq(list_header.code, 200)
    match rt_parse_task_list_payload(list_body.text()).data {
      Some(tasks) => {
        assert_eq(tasks.length(), 1)
        assert_eq(tasks[0].id, "task-1")
      }
      None => abort("missing remote task list")
    }
    let (get_header, get_body) = @http.get("\{base}/api/v1/remote-tasks/task-1")
    assert_eq(get_header.code, 200)
    assert_eq(
      rt_api_task_data(rt_parse_task_payload(get_body.text())).id,
      "task-1",
    )
    let (ghost_header, ghost_body) = @http.get(
      "\{base}/api/v1/remote-tasks/ghost",
    )
    assert_eq(ghost_header.code, 404)
    assert_eq(rt_api_error_code(ghost_body.text()), @shared.ErrorCode::NotFound)
    // Claim.
    let (claim_header, claim_body) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(claim_header.code, 200)
    let claimed = rt_api_task_data(rt_parse_task_payload(claim_body.text()))
    assert_eq(claimed.status, @shared.RemoteTaskStatus::Running)
    assert_eq(claimed.attempts, 1)
    let (empty_claim_header, empty_claim_body) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(empty_claim_header.code, 404)
    assert_eq(
      rt_api_error_code(empty_claim_body.text()),
      @shared.ErrorCode::NotFound,
    )
    // Wrong worker cannot complete.
    let wrong_completion = @shared.RemoteTaskCompletion::new("w2", "pong")
    let (wrong_header, wrong_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-1/complete",
      wrong_completion.to_json().stringify(),
    )
    assert_eq(wrong_header.code, 409)
    assert_eq(rt_api_error_code(wrong_body.text()), @shared.ErrorCode::Conflict)
    // Complete.
    let completion = @shared.RemoteTaskCompletion::new("w1", "pong")
    let (complete_header, complete_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-1/complete",
      completion.to_json().stringify(),
    )
    assert_eq(complete_header.code, 200)
    let completed = rt_api_task_data(
      rt_parse_task_payload(complete_body.text()),
    )
    assert_eq(completed.status, @shared.RemoteTaskStatus::Succeeded)
    assert_eq(completed.result, Some("pong"))
    let (again_header, again_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-1/complete",
      completion.to_json().stringify(),
    )
    assert_eq(again_header.code, 409)
    assert_eq(rt_api_error_code(again_body.text()), @shared.ErrorCode::Conflict)
    // Failure path.
    let second_request = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("task-2"),
    }
    let (second_header, _) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      second_request.to_json().stringify(),
    )
    assert_eq(second_header.code, 201)
    let (claim2_header, _) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(claim2_header.code, 200)
    let (bad_fail_header, bad_fail_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-2/fail",
      @shared.RemoteTaskFailure::new("w1", "  ").to_json().stringify(),
    )
    assert_eq(bad_fail_header.code, 400)
    assert_eq(
      rt_api_error_code(bad_fail_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    let (fail_header, fail_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-2/fail",
      @shared.RemoteTaskFailure::new("w1", "boom").to_json().stringify(),
    )
    assert_eq(fail_header.code, 200)
    let failed = rt_api_task_data(rt_parse_task_payload(fail_body.text()))
    assert_eq(failed.status, @shared.RemoteTaskStatus::Failed)
    assert_eq(failed.error, Some("boom"))
    // Deterministic list order and persisted state.
    let (all_header, all_body) = @http.get("\{base}/api/v1/remote-tasks")
    assert_eq(all_header.code, 200)
    match rt_parse_task_list_payload(all_body.text()).data {
      Some(tasks) => {
        assert_eq(tasks.map(fn(task) { task.id }), ["task-1", "task-2"])
        assert_eq(tasks[0].status, @shared.RemoteTaskStatus::Succeeded)
        assert_eq(tasks[1].status, @shared.RemoteTaskStatus::Failed)
      }
      None => abort("missing remote task list")
    }
  })
}

///|
async test "remote task API rejects invalid requests and transitions" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    // Invalid JSON and invalid payload.
    let (json_header, json_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      "{",
    )
    assert_eq(json_header.code, 400)
    assert_eq(
      rt_api_error_code(json_body.text()),
      @shared.ErrorCode::InvalidJson,
    )
    let (decode_header, decode_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      "{\"worker_id\":\"w1\"}",
    )
    assert_eq(decode_header.code, 400)
    assert_eq(
      rt_api_error_code(decode_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    // Unknown worker -> 404.
    let (unknown_header, unknown_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      @shared.RemoteTaskRequest::new("ghost", "echo").to_json().stringify(),
    )
    assert_eq(unknown_header.code, 404)
    assert_eq(
      rt_api_error_code(unknown_body.text()),
      @shared.ErrorCode::NotFound,
    )
    // Unknown worker claim -> 404.
    let (unknown_claim_header, unknown_claim_body) = @http.post_text(
      "\{base}/api/v1/workers/ghost/tasks/claim",
      "",
    )
    assert_eq(unknown_claim_header.code, 404)
    assert_eq(
      rt_api_error_code(unknown_claim_body.text()),
      @shared.ErrorCode::NotFound,
    )
    // Offline worker -> 409 on dispatch and claim.
    rt_api_register_worker(base, "w-short", 1)
    @async.sleep(50)
    let (offline_header, offline_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      @shared.RemoteTaskRequest::new("w-short", "echo").to_json().stringify(),
    )
    assert_eq(offline_header.code, 409)
    assert_eq(
      rt_api_error_code(offline_body.text()),
      @shared.ErrorCode::Conflict,
    )
    let (offline_claim_header, offline_claim_body) = @http.post_text(
      "\{base}/api/v1/workers/w-short/tasks/claim",
      "",
    )
    assert_eq(offline_claim_header.code, 409)
    assert_eq(
      rt_api_error_code(offline_claim_body.text()),
      @shared.ErrorCode::Conflict,
    )
    // Invalid completion/failure bodies.
    let (bad_complete_header, bad_complete_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-x/complete",
      "{\"worker_id\":\"w1\"}",
    )
    assert_eq(bad_complete_header.code, 400)
    assert_eq(
      rt_api_error_code(bad_complete_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    let (json_complete_header, json_complete_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-x/complete",
      "{",
    )
    assert_eq(json_complete_header.code, 400)
    assert_eq(
      rt_api_error_code(json_complete_body.text()),
      @shared.ErrorCode::InvalidJson,
    )
    let (decode_fail_header, decode_fail_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-x/fail",
      "{\"worker_id\":\"w1\"}",
    )
    assert_eq(decode_fail_header.code, 400)
    assert_eq(
      rt_api_error_code(decode_fail_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    let (bad_fail_header, bad_fail_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-x/fail",
      "not-json",
    )
    assert_eq(bad_fail_header.code, 400)
    assert_eq(
      rt_api_error_code(bad_fail_body.text()),
      @shared.ErrorCode::InvalidJson,
    )
  })
}

///|
async test "remote task API method and path boundaries" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    let (delete_header, delete_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/remote-tasks",
      "",
    )
    assert_eq(delete_header.code, 405)
    assert_eq(
      rt_api_error_code(delete_body.text()),
      @shared.ErrorCode::MethodNotAllowed,
    )
    let (post_item_header, _) = @http.post_text(
      "\{base}/api/v1/remote-tasks/task-1",
      "{}",
    )
    assert_eq(post_item_header.code, 405)
    let (get_claim_header, get_claim_body) = @http.get(
      "\{base}/api/v1/workers/w1/tasks/claim",
    )
    assert_eq(get_claim_header.code, 405)
    assert_eq(
      rt_api_error_code(get_claim_body.text()),
      @shared.ErrorCode::MethodNotAllowed,
    )
    let (get_complete_header, _) = @http.get(
      "\{base}/api/v1/remote-tasks/task-1/complete",
    )
    assert_eq(get_complete_header.code, 405)
    let (unknown_header, unknown_body) = @http.get(
      "\{base}/api/v1/remote-tasks/a/b/c",
    )
    assert_eq(unknown_header.code, 404)
    assert_true(unknown_body.text().contains("NOT_FOUND"))
    let (unknown_worker_sub_header, _) = @http.get(
      "\{base}/api/v1/workers/w1/tasks/other",
    )
    assert_eq(unknown_worker_sub_header.code, 404)
    // Existing worker API remains untouched.
    let (list_header, list_body) = @http.get("\{base}/api/v1/workers")
    assert_eq(list_header.code, 200)
    match parse_worker_list_payload(list_body.text()).data {
      Some(workers) => assert_eq(workers.length(), 1)
      None => abort("missing worker list")
    }
    // A corrupt task file surfaces as an internal error and is backed up.
    @fs.write_text(@runtime.remote_task_file_path(dir), "{broken")
    let (corrupt_header, corrupt_body) = @http.get(
      "\{base}/api/v1/remote-tasks",
    )
    assert_eq(corrupt_header.code, 500)
    assert_eq(
      rt_api_error_code(corrupt_body.text()),
      @shared.ErrorCode::InternalError,
    )
    assert_true(@fs.exists("\{@runtime.remote_task_file_path(dir)}.corrupt"))
  })
}

///|
fn rt_parse_reclaim_payload(
  text : String,
) -> @shared.ApiResponse[@shared.RemoteTaskReclaimResult] raise {
  @json.from_json(@json.parse(text))
}

///|
fn rt_api_reclaim_data(
  response : @shared.ApiResponse[@shared.RemoteTaskReclaimResult],
) -> @shared.RemoteTaskReclaimResult {
  match response.data {
    Some(result) => result
    None => abort("missing remote task reclaim data")
  }
}

///|
async test "remote task API lease renewal reclaim and cancel" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    rt_api_register_worker(base, "w2", 300000)
    let request : @shared.RemoteTaskRequest = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("lease-1"),
      payload: Some("hello"),
      lease_ms: Some(300000),
      max_attempts: Some(2),
    }
    let (create_header, create_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      request.to_json().stringify(),
    )
    assert_eq(create_header.code, 201)
    let created = rt_api_task_data(rt_parse_task_payload(create_body.text()))
    assert_eq(created.lease_ms, Some(300000))
    assert_eq(created.max_attempts, Some(2))
    assert_eq(created.lease_expires_at, None)
    // Claim stamps a lease.
    let (claim_header, claim_body) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(claim_header.code, 200)
    let claimed = rt_api_task_data(rt_parse_task_payload(claim_body.text()))
    assert_eq(claimed.status, @shared.RemoteTaskStatus::Running)
    let first_expiry = match claimed.lease_expires_at {
      Some(value) => value
      None => abort("missing lease expiry after claim")
    }
    // Wrong worker cannot renew.
    let (wrong_header, wrong_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/lease-1/renew",
      @shared.RemoteTaskRenewal::new("w2").to_json().stringify(),
    )
    assert_eq(wrong_header.code, 409)
    assert_eq(rt_api_error_code(wrong_body.text()), @shared.ErrorCode::Conflict)
    let (renew_header, renew_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/lease-1/renew",
      @shared.RemoteTaskRenewal::new("w1").to_json().stringify(),
    )
    assert_eq(renew_header.code, 200)
    let renewed = rt_api_task_data(rt_parse_task_payload(renew_body.text()))
    let second_expiry = match renewed.lease_expires_at {
      Some(value) => value
      None => abort("missing lease expiry after renew")
    }
    assert_true(second_expiry >= first_expiry)
    assert_true(renewed.updated_at >= claimed.updated_at)
    // Reclaim with no expired leases is a no-op.
    let (reclaim_header, reclaim_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/reclaim",
      "",
    )
    assert_eq(reclaim_header.code, 200)
    let reclaim_result = rt_api_reclaim_data(
      rt_parse_reclaim_payload(reclaim_body.text()),
    )
    assert_eq(reclaim_result.reclaimed.length(), 0)
    assert_eq(reclaim_result.requeued, 0)
    assert_eq(reclaim_result.failed, 0)
    // Cancel a pending task with a reason.
    let pending_request = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("cancel-pending"),
    }
    let (pending_header, _) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      pending_request.to_json().stringify(),
    )
    assert_eq(pending_header.code, 201)
    let (cancel_header, cancel_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/cancel-pending/cancel",
      @shared.RemoteTaskCancelRequest::new(Some("stop")).to_json().stringify(),
    )
    assert_eq(cancel_header.code, 200)
    let cancelled = rt_api_task_data(rt_parse_task_payload(cancel_body.text()))
    assert_eq(cancelled.status, @shared.RemoteTaskStatus::Cancelled)
    assert_eq(cancelled.cancel_reason, Some("stop"))
    let (again_header, again_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/cancel-pending/cancel",
      @shared.RemoteTaskCancelRequest::new(None).to_json().stringify(),
    )
    assert_eq(again_header.code, 409)
    assert_eq(rt_api_error_code(again_body.text()), @shared.ErrorCode::Conflict)
    // Cancel a running task without a reason.
    let running_request = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("cancel-running"),
      lease_ms: Some(300000),
    }
    let (running_header, _) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      running_request.to_json().stringify(),
    )
    assert_eq(running_header.code, 201)
    let (claim_running_header, _) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(claim_running_header.code, 200)
    let (cancel_running_header, cancel_running_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/cancel-running/cancel",
      @shared.RemoteTaskCancelRequest::new(None).to_json().stringify(),
    )
    assert_eq(cancel_running_header.code, 200)
    let cancelled_running = rt_api_task_data(
      rt_parse_task_payload(cancel_running_body.text()),
    )
    assert_eq(cancelled_running.status, @shared.RemoteTaskStatus::Cancelled)
    assert_eq(cancelled_running.cancel_reason, None)
    assert_eq(cancelled_running.lease_expires_at, None)
  })
}

///|
async test "remote task API lease expiry reclaim and failure" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    let request : @shared.RemoteTaskRequest = {
      ..@shared.RemoteTaskRequest::new("w1", "echo"),
      id: Some("expiring"),
      lease_ms: Some(30),
      max_attempts: Some(2),
    }
    let (create_header, _) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      request.to_json().stringify(),
    )
    assert_eq(create_header.code, 201)
    let (claim_header, _) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(claim_header.code, 200)
    @async.sleep(80)
    let (late_complete_header, late_complete_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/expiring/complete",
      @shared.RemoteTaskCompletion::new("w1", "late").to_json().stringify(),
    )
    assert_eq(late_complete_header.code, 409)
    assert_eq(
      rt_api_error_code(late_complete_body.text()),
      @shared.ErrorCode::Conflict,
    )
    let (late_renew_header, late_renew_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/expiring/renew",
      @shared.RemoteTaskRenewal::new("w1").to_json().stringify(),
    )
    assert_eq(late_renew_header.code, 409)
    assert_eq(
      rt_api_error_code(late_renew_body.text()),
      @shared.ErrorCode::Conflict,
    )
    let (reclaim_header, reclaim_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/reclaim",
      "",
    )
    assert_eq(reclaim_header.code, 200)
    let first = rt_api_reclaim_data(
      rt_parse_reclaim_payload(reclaim_body.text()),
    )
    assert_eq(first.reclaimed.length(), 1)
    assert_eq(first.requeued, 1)
    assert_eq(first.failed, 0)
    assert_eq(first.reclaimed[0].status, @shared.RemoteTaskStatus::Pending)
    let (reclaim_claim_header, reclaim_claim_body) = @http.post_text(
      "\{base}/api/v1/workers/w1/tasks/claim",
      "",
    )
    assert_eq(reclaim_claim_header.code, 200)
    let retried = rt_api_task_data(
      rt_parse_task_payload(reclaim_claim_body.text()),
    )
    assert_eq(retried.id, "expiring")
    assert_eq(retried.attempts, 2)
    @async.sleep(80)
    let (final_reclaim_header, final_reclaim_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/reclaim",
      "",
    )
    assert_eq(final_reclaim_header.code, 200)
    let second = rt_api_reclaim_data(
      rt_parse_reclaim_payload(final_reclaim_body.text()),
    )
    assert_eq(second.reclaimed.length(), 1)
    assert_eq(second.requeued, 0)
    assert_eq(second.failed, 1)
    assert_eq(second.reclaimed[0].status, @shared.RemoteTaskStatus::Failed)
    assert_eq(
      second.reclaimed[0].error,
      Some("remote task lease expired after 2 attempt(s)"),
    )
  })
}

///|
async test "remote task API lease and cancel errors" {
  let dir = @fs.tmpdir(prefix="opforge-remote-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    rt_api_register_worker(base, "w1", 300000)
    let (bad_dispatch_header, bad_dispatch_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks",
      { ..@shared.RemoteTaskRequest::new("w1", "echo"), lease_ms: Some(0), }
      .to_json()
      .stringify(),
    )
    assert_eq(bad_dispatch_header.code, 400)
    assert_eq(
      rt_api_error_code(bad_dispatch_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    // Missing worker field is a validation error.
    let (missing_renew_header, missing_renew_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/renew",
      "{}",
    )
    assert_eq(missing_renew_header.code, 400)
    assert_eq(
      rt_api_error_code(missing_renew_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    let (json_renew_header, json_renew_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/renew",
      "{",
    )
    assert_eq(json_renew_header.code, 400)
    assert_eq(
      rt_api_error_code(json_renew_body.text()),
      @shared.ErrorCode::InvalidJson,
    )
    let (unknown_renew_header, unknown_renew_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/renew",
      @shared.RemoteTaskRenewal::new("w1").to_json().stringify(),
    )
    assert_eq(unknown_renew_header.code, 404)
    assert_eq(
      rt_api_error_code(unknown_renew_body.text()),
      @shared.ErrorCode::NotFound,
    )
    let (bad_cancel_header, bad_cancel_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/cancel",
      @shared.RemoteTaskCancelRequest::new(Some("  ")).to_json().stringify(),
    )
    assert_eq(bad_cancel_header.code, 400)
    assert_eq(
      rt_api_error_code(bad_cancel_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    let (json_cancel_header, json_cancel_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/cancel",
      "{",
    )
    assert_eq(json_cancel_header.code, 400)
    assert_eq(
      rt_api_error_code(json_cancel_body.text()),
      @shared.ErrorCode::InvalidJson,
    )
    let (unknown_cancel_header, unknown_cancel_body) = @http.post_text(
      "\{base}/api/v1/remote-tasks/ghost/cancel",
      "{}",
    )
    assert_eq(unknown_cancel_header.code, 404)
    assert_eq(
      rt_api_error_code(unknown_cancel_body.text()),
      @shared.ErrorCode::NotFound,
    )
    let (get_renew_header, get_renew_body) = @http.get(
      "\{base}/api/v1/remote-tasks/ghost/renew",
    )
    assert_eq(get_renew_header.code, 405)
    assert_eq(
      rt_api_error_code(get_renew_body.text()),
      @shared.ErrorCode::MethodNotAllowed,
    )
    let (get_cancel_header, get_cancel_body) = @http.get(
      "\{base}/api/v1/remote-tasks/ghost/cancel",
    )
    assert_eq(get_cancel_header.code, 405)
    assert_eq(
      rt_api_error_code(get_cancel_body.text()),
      @shared.ErrorCode::MethodNotAllowed,
    )
    let (delete_reclaim_header, delete_reclaim_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/remote-tasks/reclaim",
      "",
    )
    assert_eq(delete_reclaim_header.code, 405)
    assert_eq(
      rt_api_error_code(delete_reclaim_body.text()),
      @shared.ErrorCode::MethodNotAllowed,
    )
  })
}
