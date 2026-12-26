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
  { id, worker_id, kind, payload, }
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
