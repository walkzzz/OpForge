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
    rt_api_register_worker(base, "w1", 60000)
    rt_api_register_worker(base, "w2", 60000)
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
    rt_api_register_worker(base, "w1", 60000)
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
    rt_api_register_worker(base, "w1", 60000)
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
