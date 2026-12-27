///|
async fn with_remote_task_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-remote-task-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run(dir)
}

///|
fn rt_worker_descriptor(id : String) -> @shared.WorkerDescriptor {
  {
    ..@shared.WorkerDescriptor::new(id, "Worker \{id}"),
    heartbeat_timeout_ms: 60000,
  }
}

///|
fn rt_short_lived_worker(id : String) -> @shared.WorkerDescriptor {
  {
    ..@shared.WorkerDescriptor::new(id, "Short Worker \{id}"),
    heartbeat_timeout_ms: 1000,
  }
}

///|
fn[T] rt_unwrap(result : Result[T, @shared.OpforgeError]) -> T {
  match result {
    Ok(value) => value
    Err(error) => abort("unexpected remote task error: \{error.message}")
  }
}

///|
fn[T] rt_expect_code(
  result : Result[T, @shared.OpforgeError],
  code : @shared.ErrorCode,
) -> Unit {
  match result {
    Ok(_) => abort("expected an error result")
    Err(error) =>
      if error.code != code {
        abort("unexpected error code: \{error.message}")
      }
  }
}

///|
async fn rt_register_worker(dir : String, id : String, now_ms : Int64) -> Unit {
  ignore(rt_unwrap(register_worker(dir, rt_worker_descriptor(id), now_ms)))
}

///|
fn rt_request(
  id : String?,
  worker_id : String,
  kind : String,
  payload : String?,
) -> @shared.RemoteTaskRequest {
  { id, worker_id, kind, payload, lease_ms: None, max_attempts: None, }
}

///|
test "remote_task_file_path joins data dir" {
  assert_eq(remote_task_file_path("data"), "data/remote-tasks.json")
  assert_eq(remote_task_file_path("data/"), "data/remote-tasks.json")
  assert_eq(remote_task_file_path(""), "remote-tasks.json")
}

///|
async test "create remote task generates id and persists" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    let first = rt_unwrap(
      create_remote_task(
        dir,
        rt_request(None, "w1", "  echo  ", Some("ping")),
        6000L,
      ),
    )
    assert_eq(first.id, "task-6000")
    assert_eq(first.worker_id, "w1")
    assert_eq(first.kind, "echo")
    assert_eq(first.payload, "ping")
    assert_eq(first.status, @shared.RemoteTaskStatus::Pending)
    assert_eq(first.attempts, 0)
    assert_eq(first.created_at, 6000L)
    assert_eq(first.updated_at, 6000L)
    let second = rt_unwrap(
      create_remote_task(dir, rt_request(None, "w1", "echo", None), 6000L),
    )
    assert_eq(second.id, "task-6000-1")
    assert_eq(second.payload, "")
    let third = rt_unwrap(
      create_remote_task(
        dir,
        rt_request(Some("explicit"), "w1", "echo", None),
        6000L,
      ),
    )
    assert_eq(third.id, "explicit")
    assert_true(@fs.exists(remote_task_file_path(dir)))
    assert_true(!@fs.exists("\{remote_task_file_path(dir)}.tmp"))
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 3)
    let fetched = rt_unwrap(get_remote_task(dir, "task-6000"))
    assert_eq(fetched, first)
    let listed = rt_unwrap(list_remote_tasks(dir))
    assert_eq(listed.map(fn(task) { task.id }), [
      "explicit", "task-6000", "task-6000-1",
    ])
  })
}

///|
async test "create remote task enforces admission and validation" {
  with_remote_task_dir(async fn(dir) {
    assert_eq(rt_unwrap(list_remote_tasks(dir)).length(), 0)
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(register_worker(dir, rt_short_lived_worker("w-short"), 5000L)),
    )
    // Unknown worker is 404; offline worker is 409.
    rt_expect_code(
      create_remote_task(dir, rt_request(None, "ghost", "echo", None), 6000L),
      @shared.ErrorCode::NotFound,
    )
    rt_expect_code(
      create_remote_task(dir, rt_request(None, "w-short", "echo", None), 6001L),
      @shared.ErrorCode::Conflict,
    )
    // Validation failures.
    rt_expect_code(
      create_remote_task(
        dir,
        rt_request(None, "../escape", "echo", None),
        6000L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    rt_expect_code(
      create_remote_task(
        dir,
        rt_request(Some("bad id"), "w1", "echo", None),
        6000L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    rt_expect_code(
      create_remote_task(dir, rt_request(None, "w1", "   ", None), 6000L),
      @shared.ErrorCode::ValidationError,
    )
    let created = rt_unwrap(
      create_remote_task(
        dir,
        rt_request(Some("dup"), "w1", "echo", None),
        6000L,
      ),
    )
    assert_eq(created.id, "dup")
    rt_expect_code(
      create_remote_task(
        dir,
        rt_request(Some("dup"), "w1", "echo", None),
        6000L,
      ),
      @shared.ErrorCode::Conflict,
    )
    // A newly created task survives reload and list order is stable.
    let fetched = rt_unwrap(get_remote_task(dir, "dup"))
    assert_eq(fetched.status, @shared.RemoteTaskStatus::Pending)
    rt_expect_code(get_remote_task(dir, "missing"), @shared.ErrorCode::NotFound)
  })
}

///|
async test "claim remote task lifecycle and errors" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(rt_unwrap(register_worker(dir, rt_short_lived_worker("w2"), 5000L)))
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("a-late"), "w1", "echo", None),
          7000L,
        ),
      ),
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("b-first"), "w1", "echo", None),
          6000L,
        ),
      ),
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("other"), "w2", "echo", None),
          5000L,
        ),
      ),
    )
    // Only the worker's oldest pending task is claimed.
    let claimed = rt_unwrap(claim_remote_task(dir, "w1", 7500L))
    assert_eq(claimed.id, "b-first")
    assert_eq(claimed.status, @shared.RemoteTaskStatus::Running)
    assert_eq(claimed.attempts, 1)
    assert_eq(claimed.updated_at, 7500L)
    let next = rt_unwrap(claim_remote_task(dir, "w1", 7600L))
    assert_eq(next.id, "a-late")
    assert_eq(next.attempts, 1)
    rt_expect_code(
      claim_remote_task(dir, "w1", 7700L),
      @shared.ErrorCode::NotFound,
    )
    rt_expect_code(
      claim_remote_task(dir, "ghost", 7700L),
      @shared.ErrorCode::NotFound,
    )
    // After the heartbeat window w2 is offline and cannot claim.
    rt_expect_code(
      claim_remote_task(dir, "w2", 7001L),
      @shared.ErrorCode::Conflict,
    )
    let fetched = rt_unwrap(get_remote_task(dir, "b-first"))
    assert_eq(fetched.status, @shared.RemoteTaskStatus::Running)
    assert_eq(fetched.attempts, 1)
  })
}

///|
async test "complete and fail remote task state machine" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    rt_register_worker(dir, "w2", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("t1"), "w1", "echo", Some("hi")),
          6000L,
        ),
      ),
    )
    let completion = @shared.RemoteTaskCompletion::new("w1", "hi")
    let failure = @shared.RemoteTaskFailure::new("w1", "boom")
    // Pending tasks cannot be completed or failed.
    rt_expect_code(
      complete_remote_task(dir, "t1", completion, 6100L),
      @shared.ErrorCode::Conflict,
    )
    rt_expect_code(
      fail_remote_task(dir, "t1", failure, 6100L),
      @shared.ErrorCode::Conflict,
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 6200L)))
    // Another worker cannot complete or fail the task.
    rt_expect_code(
      complete_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskCompletion::new("w2", "hi"),
        6300L,
      ),
      @shared.ErrorCode::Conflict,
    )
    rt_expect_code(
      fail_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskFailure::new("w2", "boom"),
        6300L,
      ),
      @shared.ErrorCode::Conflict,
    )
    // Invalid completion/failure fields and unknown ids.
    rt_expect_code(
      complete_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskCompletion::new("../bad", "hi"),
        6300L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    rt_expect_code(
      complete_remote_task(dir, "ghost", completion, 6300L),
      @shared.ErrorCode::NotFound,
    )
    rt_expect_code(
      fail_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskFailure::new("w1", "   "),
        6300L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    rt_expect_code(
      fail_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskFailure::new("../bad", "boom"),
        6300L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    rt_expect_code(
      fail_remote_task(dir, "ghost", failure, 6300L),
      @shared.ErrorCode::NotFound,
    )
    // Happy path completion.
    let completed = rt_unwrap(
      complete_remote_task(dir, "t1", completion, 6400L),
    )
    assert_eq(completed.status, @shared.RemoteTaskStatus::Succeeded)
    assert_eq(completed.result, Some("hi"))
    assert_eq(completed.error, None)
    assert_eq(completed.updated_at, 6400L)
    // Terminal task cannot transition again.
    rt_expect_code(
      complete_remote_task(dir, "t1", completion, 6500L),
      @shared.ErrorCode::Conflict,
    )
    // Failure path on a second task.
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("t2"), "w1", "echo", None),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 6200L)))
    let failed = rt_unwrap(fail_remote_task(dir, "t2", failure, 6600L))
    assert_eq(failed.status, @shared.RemoteTaskStatus::Failed)
    assert_eq(failed.result, None)
    assert_eq(failed.error, Some("boom"))
    assert_eq(failed.updated_at, 6600L)
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 2)
    let listed = rt_unwrap(list_remote_tasks(dir))
    assert_eq(listed[0].status, @shared.RemoteTaskStatus::Succeeded)
  })
}

///|
async test "remote task store recovers corrupt file" {
  with_remote_task_dir(async fn(dir) {
    assert_eq(rt_unwrap(load_remote_tasks(dir)).length(), 0)
    let path = remote_task_file_path(dir)
    @fs.write_text(path, "{not-json")
    rt_expect_code(load_remote_tasks(dir), @shared.ErrorCode::InternalError)
    assert_true(@fs.exists("\{path}.corrupt"))
    assert_true(!@fs.exists(path))
    // A new valid snapshot can be written after the corrupt file was moved.
    let task = @shared.RemoteTask::new("ok", "w", "echo", "p", 1L)
    rt_unwrap(save_remote_tasks(dir, [task]))
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 1)
    assert_eq(loaded[0].id, "ok")
    // Schema mismatch and inconsistent state are treated as corrupt too.
    let bad_schema = @shared.RemoteTaskSnapshot::new([task])
    let raw = bad_schema
      .to_json()
      .stringify()
      .replace_all(
        old="\"schema_version\":\"1.0\"",
        new="\"schema_version\":\"9.9\"",
      )
    @fs.write_text(path, raw)
    rt_expect_code(load_remote_tasks(dir), @shared.ErrorCode::InternalError)
    let bad_state : @shared.RemoteTask = {
      ..task,
      status: @shared.RemoteTaskStatus::Succeeded,
    }
    @fs.write_text(
      path,
      @shared.RemoteTaskSnapshot::new([bad_state]).to_json().stringify(),
    )
    rt_expect_code(load_remote_tasks(dir), @shared.ErrorCode::ValidationError)
  })
}

///|
async test "remote task store rejects duplicate persisted ids" {
  with_remote_task_dir(async fn(dir) {
    let task = @shared.RemoteTask::new("dup", "w", "echo", "", 1L)
    let snapshot = @shared.RemoteTaskSnapshot::new([task, task])
    @fs.write_text(remote_task_file_path(dir), snapshot.to_json().stringify())
    rt_expect_code(load_remote_tasks(dir), @shared.ErrorCode::ValidationError)
  })
}

///|
async test "concurrent claim yields single winner" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request(Some("only"), "w1", "echo", None),
          6000L,
        ),
      ),
    )
    let results : Array[Result[@shared.RemoteTask, @shared.OpforgeError]] = []
    @async.with_task_group(group => {
      let first = group.spawn(async fn() { claim_remote_task(dir, "w1", 7000L) })
      let second = group.spawn(async fn() {
        claim_remote_task(dir, "w1", 7000L)
      })
      results.push(first.wait())
      results.push(second.wait())
    })
    let mut successes = 0
    let mut not_found = 0
    for result in results {
      match result {
        Ok(task) => {
          successes += 1
          assert_eq(task.id, "only")
          assert_eq(task.status, @shared.RemoteTaskStatus::Running)
        }
        Err(error) =>
          if error.code == @shared.ErrorCode::NotFound {
            not_found += 1
          } else {
            abort("unexpected claim error: \{error.message}")
          }
      }
    }
    assert_eq(successes, 1)
    assert_eq(not_found, 1)
    let stored = rt_unwrap(get_remote_task(dir, "only"))
    assert_eq(stored.attempts, 1)
  })
}

///|
async fn rt_expect_corrupt(
  dir : String,
  text : String,
  code : @shared.ErrorCode,
) -> Unit {
  @fs.write_text(remote_task_file_path(dir), text)
  rt_expect_code(load_remote_tasks(dir), code)
}

///|
async test "remote task store validates persisted snapshot invariants" {
  with_remote_task_dir(async fn(dir) {
    let base = @shared.RemoteTask::new("base", "w1", "echo", "p", 10L)
    let invalid_tasks : Array[@shared.RemoteTask] = [
      { ..base, schema_version: "9.9", },
      { ..base, id: "..", },
      { ..base, worker_id: "bad id", },
      { ..base, kind: "   ", },
      { ..base, attempts: -1, },
      { ..base, created_at: -1L, },
      { ..base, updated_at: -1L, },
      { ..base, result: Some("unexpected"), },
      { ..base, error: Some("unexpected"), },
      { ..base, status: @shared.RemoteTaskStatus::Succeeded, result: None, },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Succeeded,
        result: Some("ok"),
        error: Some("unexpected"),
      },
      { ..base, status: @shared.RemoteTaskStatus::Failed, error: None, },
      { ..base, status: @shared.RemoteTaskStatus::Failed, error: Some("  "), },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Failed,
        result: Some("unexpected"),
        error: Some("boom"),
      },
    ]
    for task in invalid_tasks {
      let text = @shared.RemoteTaskSnapshot::new([task]).to_json().stringify()
      rt_expect_corrupt(dir, text, @shared.ErrorCode::ValidationError)
    }
    let blank_schema : @shared.RemoteTaskSnapshot = {
      ..@shared.RemoteTaskSnapshot::new([base]),
      schema_version: "  ",
    }
    rt_expect_corrupt(
      dir,
      blank_schema.to_json().stringify(),
      @shared.ErrorCode::ValidationError,
    )
    // Syntactically valid JSON with an invalid task shape is rejected in
    // decode before validation.
    rt_expect_corrupt(
      dir,
      "{\"schema_version\":\"1.0\",\"tasks\":[{\"id\":123}]}",
      @shared.ErrorCode::InternalError,
    )
    // Valid persisted tasks still load after the corrupt-file cases.
    let valid = @shared.RemoteTask::new("ok", "w1", "echo", "p", 10L)
    rt_unwrap(save_remote_tasks(dir, [valid]))
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 1)
    assert_eq(loaded[0].id, "ok")
  })
}

///|
fn rt_request_config(
  id : String?,
  worker_id : String,
  kind : String,
  payload : String?,
  lease_ms : Int32?,
  max_attempts : Int32?,
) -> @shared.RemoteTaskRequest {
  { id, worker_id, kind, payload, lease_ms, max_attempts, }
}

///|
async test "create remote task persists lease configuration" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    let default_task = rt_unwrap(
      create_remote_task(dir, rt_request(None, "w1", "echo", None), 6000L),
    )
    assert_eq(default_task.lease_ms, Some(30000))
    assert_eq(default_task.max_attempts, Some(3))
    assert_eq(default_task.lease_expires_at, None)
    assert_eq(default_task.cancel_reason, None)
    let custom = rt_unwrap(
      create_remote_task(
        dir,
        rt_request_config(
          Some("custom"),
          "w1",
          "echo",
          None,
          Some(5000),
          Some(2),
        ),
        7000L,
      ),
    )
    assert_eq(custom.lease_ms, Some(5000))
    assert_eq(custom.max_attempts, Some(2))
    let bad_lease_zero = rt_request_config(
      Some("bad-lease-0"),
      "w1",
      "echo",
      None,
      Some(0),
      None,
    )
    rt_expect_code(
      create_remote_task(dir, bad_lease_zero, 7000L),
      @shared.ErrorCode::ValidationError,
    )
    let bad_lease_max = rt_request_config(
      Some("bad-lease-max"),
      "w1",
      "echo",
      None,
      Some(@shared.REMOTE_TASK_LEASE_MS_MAX + 1),
      None,
    )
    rt_expect_code(
      create_remote_task(dir, bad_lease_max, 7000L),
      @shared.ErrorCode::ValidationError,
    )
    let bad_attempts_zero = rt_request_config(
      Some("bad-att-0"),
      "w1",
      "echo",
      None,
      None,
      Some(0),
    )
    rt_expect_code(
      create_remote_task(dir, bad_attempts_zero, 7000L),
      @shared.ErrorCode::ValidationError,
    )
    let bad_attempts_max = rt_request_config(
      Some("bad-att-max"),
      "w1",
      "echo",
      None,
      None,
      Some(@shared.REMOTE_TASK_MAX_ATTEMPTS_MAX + 1),
    )
    rt_expect_code(
      create_remote_task(dir, bad_attempts_max, 7000L),
      @shared.ErrorCode::ValidationError,
    )
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 2)
    let fetched = rt_unwrap(get_remote_task(dir, "custom"))
    assert_eq(fetched, custom)
  })
}

///|
async test "claim and renew remote task leases" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("t1"), "w1", "echo", None, Some(5000), Some(3)),
          6000L,
        ),
      ),
    )
    let claimed = rt_unwrap(claim_remote_task(dir, "w1", 7000L))
    assert_eq(claimed.status, @shared.RemoteTaskStatus::Running)
    assert_eq(claimed.attempts, 1)
    assert_eq(claimed.lease_expires_at, Some(12000L))
    assert_eq(claimed.updated_at, 7000L)
    let renewal = @shared.RemoteTaskRenewal::new("w1")
    let renewed = rt_unwrap(renew_remote_task(dir, "t1", renewal, 9000L))
    assert_eq(renewed.status, @shared.RemoteTaskStatus::Running)
    assert_eq(renewed.attempts, 1)
    assert_eq(renewed.lease_expires_at, Some(14000L))
    assert_eq(renewed.updated_at, 9000L)
    let fetched = rt_unwrap(get_remote_task(dir, "t1"))
    assert_eq(fetched, renewed)
  })
}

///|
async test "renew rejects expired wrong worker and non-running tasks" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    rt_register_worker(dir, "w2", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("t1"), "w1", "echo", None, Some(1000), Some(3)),
          6000L,
        ),
      ),
    )
    let renewal = @shared.RemoteTaskRenewal::new("w1")
    rt_expect_code(
      renew_remote_task(dir, "t1", renewal, 6500L),
      @shared.ErrorCode::Conflict,
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    rt_expect_code(
      renew_remote_task(dir, "t1", @shared.RemoteTaskRenewal::new("w2"), 7500L),
      @shared.ErrorCode::Conflict,
    )
    rt_expect_code(
      renew_remote_task(dir, "ghost", renewal, 7500L),
      @shared.ErrorCode::NotFound,
    )
    rt_expect_code(
      renew_remote_task(
        dir,
        "t1",
        @shared.RemoteTaskRenewal::new("../bad"),
        7500L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    let boundary = rt_unwrap(renew_remote_task(dir, "t1", renewal, 8000L))
    assert_eq(boundary.lease_expires_at, Some(9000L))
    assert_eq(boundary.updated_at, 8000L)
    rt_expect_code(
      renew_remote_task(dir, "t1", renewal, 9001L),
      @shared.ErrorCode::Conflict,
    )
    let current = rt_unwrap(get_remote_task(dir, "t1"))
    let legacy : @shared.RemoteTask = {
      ..@shared.RemoteTask::new("legacy", "w1", "echo", "", 1000L),
      status: @shared.RemoteTaskStatus::Running,
      attempts: 1,
      lease_ms: None,
      max_attempts: None,
    }
    rt_unwrap(save_remote_tasks(dir, [current, legacy]))
    let renewed_legacy = rt_unwrap(
      renew_remote_task(dir, "legacy", renewal, 10000L),
    )
    assert_eq(renewed_legacy.status, @shared.RemoteTaskStatus::Running)
    assert_eq(renewed_legacy.attempts, 1)
    assert_eq(renewed_legacy.lease_expires_at, Some(40000L))
    assert_eq(renewed_legacy.updated_at, 10000L)
  })
}

///|
async test "complete and fail reject expired leases and clear lease fields" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("c1"), "w1", "echo", None, Some(1000), Some(3)),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    let completion = @shared.RemoteTaskCompletion::new("w1", "ok")
    rt_expect_code(
      complete_remote_task(dir, "c1", completion, 8001L),
      @shared.ErrorCode::Conflict,
    )
    let boundary = rt_unwrap(complete_remote_task(dir, "c1", completion, 8000L))
    assert_eq(boundary.status, @shared.RemoteTaskStatus::Succeeded)
    assert_eq(boundary.result, Some("ok"))
    assert_eq(boundary.lease_expires_at, None)
    assert_eq(boundary.updated_at, 8000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("f1"), "w1", "echo", None, Some(1000), Some(3)),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    let failure = @shared.RemoteTaskFailure::new("w1", "boom")
    rt_expect_code(
      fail_remote_task(dir, "f1", failure, 8001L),
      @shared.ErrorCode::Conflict,
    )
    let failed = rt_unwrap(fail_remote_task(dir, "f1", failure, 8000L))
    assert_eq(failed.status, @shared.RemoteTaskStatus::Failed)
    assert_eq(failed.error, Some("boom"))
    assert_eq(failed.lease_expires_at, None)
    assert_eq(failed.updated_at, 8000L)
  })
}

///|
async test "reclaim expired remote tasks requeues or fails" {
  with_remote_task_dir(async fn(dir) {
    let empty = rt_unwrap(reclaim_expired_remote_tasks(dir, 1000L))
    assert_eq(empty.reclaimed.length(), 0)
    assert_eq(empty.requeued, 0)
    assert_eq(empty.failed, 0)
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("r1"), "w1", "echo", None, Some(1000), Some(2)),
          6000L,
        ),
      ),
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(Some("r2"), "w1", "echo", None, Some(1000), Some(1)),
          6001L,
        ),
      ),
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("active"),
            "w1",
            "echo",
            None,
            Some(5000),
            Some(2),
          ),
          6002L,
        ),
      ),
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("pending-task"),
            "w1",
            "echo",
            None,
            Some(1000),
            Some(1),
          ),
          6003L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    let boundary = rt_unwrap(reclaim_expired_remote_tasks(dir, 8000L))
    assert_eq(boundary.reclaimed.length(), 0)
    assert_eq(
      rt_unwrap(get_remote_task(dir, "r1")).status,
      @shared.RemoteTaskStatus::Running,
    )
    let reclaimed = rt_unwrap(reclaim_expired_remote_tasks(dir, 8001L))
    assert_eq(reclaimed.reclaimed.length(), 2)
    assert_eq(reclaimed.requeued, 1)
    assert_eq(reclaimed.failed, 1)
    assert_eq(reclaimed.reclaimed[0].id, "r1")
    assert_eq(reclaimed.reclaimed[0].status, @shared.RemoteTaskStatus::Pending)
    assert_eq(reclaimed.reclaimed[0].lease_expires_at, None)
    assert_eq(reclaimed.reclaimed[0].updated_at, 8001L)
    assert_eq(reclaimed.reclaimed[1].id, "r2")
    assert_eq(reclaimed.reclaimed[1].status, @shared.RemoteTaskStatus::Failed)
    assert_eq(
      reclaimed.reclaimed[1].error,
      Some("remote task lease expired after 1 attempt(s)"),
    )
    assert_eq(reclaimed.reclaimed[1].lease_expires_at, None)
    let untouched = rt_unwrap(get_remote_task(dir, "active"))
    assert_eq(untouched.status, @shared.RemoteTaskStatus::Running)
    assert_eq(untouched.updated_at, 7000L)
    let pending = rt_unwrap(get_remote_task(dir, "pending-task"))
    assert_eq(pending.status, @shared.RemoteTaskStatus::Pending)
    let retried = rt_unwrap(claim_remote_task(dir, "w1", 8500L))
    assert_eq(retried.id, "r1")
    assert_eq(retried.attempts, 2)
    assert_eq(retried.lease_expires_at, Some(9500L))
  })
}

///|
async test "claim auto reclaims expired tasks" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("retry"),
            "w1",
            "echo",
            None,
            Some(1000),
            Some(2),
          ),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    let reclaimed_claim = rt_unwrap(claim_remote_task(dir, "w1", 8001L))
    assert_eq(reclaimed_claim.id, "retry")
    assert_eq(reclaimed_claim.attempts, 2)
    assert_eq(reclaimed_claim.lease_expires_at, Some(9001L))
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("exhaust"),
            "w1",
            "echo",
            None,
            Some(1000),
            Some(1),
          ),
          9200L,
        ),
      ),
    )
    let exhaust_claim = rt_unwrap(claim_remote_task(dir, "w1", 9300L))
    assert_eq(exhaust_claim.id, "exhaust")
    assert_eq(exhaust_claim.attempts, 1)
    rt_expect_code(
      claim_remote_task(dir, "w1", 10301L),
      @shared.ErrorCode::NotFound,
    )
    let retry = rt_unwrap(get_remote_task(dir, "retry"))
    assert_eq(retry.status, @shared.RemoteTaskStatus::Failed)
    assert_eq(retry.error, Some("remote task lease expired after 2 attempt(s)"))
    let exhaust = rt_unwrap(get_remote_task(dir, "exhaust"))
    assert_eq(exhaust.status, @shared.RemoteTaskStatus::Failed)
    assert_eq(
      exhaust.error,
      Some("remote task lease expired after 1 attempt(s)"),
    )
  })
}

///|
async test "cancel remote task transitions and validation" {
  with_remote_task_dir(async fn(dir) {
    rt_register_worker(dir, "w1", 5000L)
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("cancel-pending"),
            "w1",
            "echo",
            None,
            Some(5000),
            Some(3),
          ),
          6000L,
        ),
      ),
    )
    rt_expect_code(
      cancel_remote_task(
        dir,
        "cancel-pending",
        @shared.RemoteTaskCancelRequest::new(Some("   ")),
        6100L,
      ),
      @shared.ErrorCode::ValidationError,
    )
    let cancelled = rt_unwrap(
      cancel_remote_task(
        dir,
        "cancel-pending",
        @shared.RemoteTaskCancelRequest::new(Some("  no longer needed  ")),
        6500L,
      ),
    )
    assert_eq(cancelled.status, @shared.RemoteTaskStatus::Cancelled)
    assert_eq(cancelled.cancel_reason, Some("no longer needed"))
    assert_eq(cancelled.lease_expires_at, None)
    assert_eq(cancelled.result, None)
    assert_eq(cancelled.error, None)
    assert_eq(cancelled.updated_at, 6500L)
    rt_expect_code(
      cancel_remote_task(
        dir,
        "cancel-pending",
        @shared.RemoteTaskCancelRequest::new(None),
        6600L,
      ),
      @shared.ErrorCode::Conflict,
    )
    rt_expect_code(
      complete_remote_task(
        dir,
        "cancel-pending",
        @shared.RemoteTaskCompletion::new("w1", "late"),
        6600L,
      ),
      @shared.ErrorCode::Conflict,
    )
    rt_expect_code(
      fail_remote_task(
        dir,
        "cancel-pending",
        @shared.RemoteTaskFailure::new("w1", "late"),
        6600L,
      ),
      @shared.ErrorCode::Conflict,
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("cancel-running"),
            "w1",
            "echo",
            None,
            Some(5000),
            Some(3),
          ),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    let cancelled_running = rt_unwrap(
      cancel_remote_task(
        dir,
        "cancel-running",
        @shared.RemoteTaskCancelRequest::new(None),
        7500L,
      ),
    )
    assert_eq(cancelled_running.status, @shared.RemoteTaskStatus::Cancelled)
    assert_eq(cancelled_running.cancel_reason, None)
    assert_eq(cancelled_running.lease_expires_at, None)
    rt_expect_code(
      claim_remote_task(dir, "w1", 7600L),
      @shared.ErrorCode::NotFound,
    )
    rt_expect_code(
      cancel_remote_task(
        dir,
        "ghost",
        @shared.RemoteTaskCancelRequest::new(None),
        7600L,
      ),
      @shared.ErrorCode::NotFound,
    )
    ignore(
      rt_unwrap(
        create_remote_task(
          dir,
          rt_request_config(
            Some("done"),
            "w1",
            "echo",
            None,
            Some(5000),
            Some(3),
          ),
          6000L,
        ),
      ),
    )
    ignore(rt_unwrap(claim_remote_task(dir, "w1", 7000L)))
    ignore(
      rt_unwrap(
        complete_remote_task(
          dir,
          "done",
          @shared.RemoteTaskCompletion::new("w1", "ok"),
          7100L,
        ),
      ),
    )
    rt_expect_code(
      cancel_remote_task(
        dir,
        "done",
        @shared.RemoteTaskCancelRequest::new(None),
        7200L,
      ),
      @shared.ErrorCode::Conflict,
    )
  })
}

///|
async test "remote task store validates lease and cancel invariants" {
  with_remote_task_dir(async fn(dir) {
    let base = @shared.RemoteTask::new("base", "w1", "echo", "p", 10L)
    let invalid_tasks : Array[@shared.RemoteTask] = [
      { ..base, lease_ms: Some(0), },
      { ..base, lease_ms: Some(@shared.REMOTE_TASK_LEASE_MS_MAX + 1), },
      { ..base, max_attempts: Some(0), },
      { ..base, max_attempts: Some(@shared.REMOTE_TASK_MAX_ATTEMPTS_MAX + 1), },
      { ..base, lease_expires_at: Some(1L), },
      { ..base, cancel_reason: Some("unexpected"), },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Running,
        lease_expires_at: Some(0L),
      },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Running,
        cancel_reason: Some("unexpected"),
      },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Cancelled,
        cancel_reason: Some("  "),
      },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Cancelled,
        error: Some("unexpected"),
      },
      {
        ..base,
        status: @shared.RemoteTaskStatus::Succeeded,
        result: Some("ok"),
        lease_expires_at: Some(1L),
      },
    ]
    for task in invalid_tasks {
      let text = @shared.RemoteTaskSnapshot::new([task]).to_json().stringify()
      rt_expect_corrupt(dir, text, @shared.ErrorCode::ValidationError)
    }
    let cancelled : @shared.RemoteTask = {
      ..base,
      status: @shared.RemoteTaskStatus::Cancelled,
      cancel_reason: Some("done"),
    }
    rt_unwrap(save_remote_tasks(dir, [cancelled]))
    let loaded = rt_unwrap(load_remote_tasks(dir))
    assert_eq(loaded.length(), 1)
    assert_eq(loaded[0].status, @shared.RemoteTaskStatus::Cancelled)
  })
}
