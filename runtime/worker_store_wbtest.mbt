///|
async fn with_worker_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-worker-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run(dir)
}

///|
fn wk_sample(id : String) -> @shared.WorkerDescriptor {
  {
    ..@shared.WorkerDescriptor::new(id, "Worker \{id}"),
    heartbeat_timeout_ms: 1000,
  }
}

///|
fn[T] wk_unwrap(result : Result[T, @shared.OpforgeError]) -> T {
  match result {
    Ok(value) => value
    Err(error) => abort("unexpected worker error: \{error.message}")
  }
}

///|
fn[T] wk_expect_code(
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
test "worker_file_path joins data dir" {
  assert_eq(worker_file_path("data"), "data/workers.json")
  assert_eq(worker_file_path("data/"), "data/workers.json")
  assert_eq(worker_file_path(""), "workers.json")
}

///|
async test "register stamps timestamps and persists across reload" {
  with_worker_dir(async fn(dir) {
    let registered = wk_unwrap(
      register_worker(dir, wk_sample("local-1"), 5000L),
    )
    assert_eq(registered.registered_at, 5000L)
    assert_eq(registered.last_heartbeat_at, 5000L)
    assert_eq(registered.status, @shared.WorkerStatus::Active)
    assert_true(@fs.exists(worker_file_path(dir)))
    assert_true(!@fs.exists("\{worker_file_path(dir)}.tmp"))
    let loaded = wk_unwrap(load_workers(dir))
    assert_eq(loaded.length(), 1)
    let fetched = wk_unwrap(get_worker(dir, "local-1", 5500L))
    assert_eq(fetched.id, "local-1")
    assert_eq(fetched.status, @shared.WorkerStatus::Active)
    let listed = wk_unwrap(list_workers(dir, 5500L))
    assert_eq(listed.length(), 1)
  })
}

///|
async test "duplicate registration conflicts and invalid descriptor rejected" {
  with_worker_dir(async fn(dir) {
    ignore(wk_unwrap(register_worker(dir, wk_sample("local-1"), 5000L)))
    wk_expect_code(
      register_worker(dir, wk_sample("local-1"), 6000L),
      @shared.ErrorCode::Conflict,
    )
    wk_expect_code(
      register_worker(dir, { ..wk_sample("bad"), name: "", }, 6000L),
      @shared.ErrorCode::ValidationError,
    )
    wk_expect_code(
      register_worker(dir, wk_sample("../escape"), 6000L),
      @shared.ErrorCode::ValidationError,
    )
  })
}

///|
async test "unknown worker lookups and removal report not found" {
  with_worker_dir(async fn(dir) {
    wk_expect_code(get_worker(dir, "ghost", 1000L), @shared.ErrorCode::NotFound)
    wk_expect_code(
      heartbeat_worker(dir, "ghost", 1000L),
      @shared.ErrorCode::NotFound,
    )
    wk_expect_code(remove_worker(dir, "ghost"), @shared.ErrorCode::NotFound)
    let empty = wk_unwrap(load_workers(dir))
    assert_eq(empty.length(), 0)
  })
}

///|
async test "heartbeat refreshes liveness and revives an offline worker" {
  with_worker_dir(async fn(dir) {
    ignore(wk_unwrap(register_worker(dir, wk_sample("local-1"), 5000L)))
    // 5000 + 1000 threshold: at 6001 the worker derives Offline.
    let stale = wk_unwrap(get_worker(dir, "local-1", 6001L))
    assert_eq(stale.status, @shared.WorkerStatus::Offline)
    let revived = wk_unwrap(heartbeat_worker(dir, "local-1", 6500L))
    assert_eq(revived.last_heartbeat_at, 6500L)
    assert_eq(revived.status, @shared.WorkerStatus::Active)
    let fetched = wk_unwrap(get_worker(dir, "local-1", 7000L))
    assert_eq(fetched.status, @shared.WorkerStatus::Active)
    let listed = wk_unwrap(list_workers(dir, 7501L))
    assert_eq(listed[0].status, @shared.WorkerStatus::Offline)
  })
}

///|
async test "remove deletes the worker record" {
  with_worker_dir(async fn(dir) {
    ignore(wk_unwrap(register_worker(dir, wk_sample("local-1"), 5000L)))
    wk_unwrap(remove_worker(dir, "local-1"))
    wk_expect_code(
      get_worker(dir, "local-1", 5100L),
      @shared.ErrorCode::NotFound,
    )
    let listed = wk_unwrap(list_workers(dir, 5100L))
    assert_eq(listed.length(), 0)
  })
}

///|
async test "admission accepts active, rejects unknown and offline workers" {
  with_worker_dir(async fn(dir) {
    wk_expect_code(
      admit_worker(dir, "ghost", 1000L),
      @shared.ErrorCode::NotFound,
    )
    ignore(wk_unwrap(register_worker(dir, wk_sample("local-1"), 5000L)))
    wk_unwrap(admit_worker(dir, "local-1", 6000L))
    wk_expect_code(
      admit_worker(dir, "local-1", 6001L),
      @shared.ErrorCode::Conflict,
    )
    ignore(wk_unwrap(heartbeat_worker(dir, "local-1", 6500L)))
    wk_unwrap(admit_worker(dir, "local-1", 7000L))
  })
}

///|
async test "corrupt worker snapshot is backed up and reported" {
  with_worker_dir(async fn(dir) {
    let path = worker_file_path(dir)
    let corrupt = "{ not valid json"
    @fs.write_text(path, corrupt)
    wk_expect_code(load_workers(dir), @shared.ErrorCode::InternalError)
    assert_true(@fs.exists("\{path}.corrupt"))
    assert_eq(@fs.read_text("\{path}.corrupt"), corrupt)
    assert_true(!@fs.exists(path))
    let recovered = wk_unwrap(load_workers(dir))
    assert_eq(recovered.length(), 0)
  })
}

///|
async test "unsupported worker snapshot schema is rejected and backed up" {
  with_worker_dir(async fn(dir) {
    let path = worker_file_path(dir)
    @fs.write_text(path, "{\"schema_version\":\"9.9\",\"workers\":[]}")
    match load_workers(dir) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("schema_version"))
      }
      Ok(_) => abort("expected schema rejection")
    }
    assert_true(@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "worker snapshot with invalid descriptor is backed up as corrupt" {
  with_worker_dir(async fn(dir) {
    let path = worker_file_path(dir)
    let bad = { ..wk_sample("bad-1"), name: "", }
    let snapshot = @shared.WorkerSnapshot::new([bad])
    @fs.write_text(path, snapshot.to_json().stringify())
    match load_workers(dir) {
      Ok(_) => abort("expected invalid worker descriptor to fail loading")
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("name"))
      }
    }
    assert_true(@fs.exists("\{path}.corrupt"))
    assert_true(!@fs.exists(path))
    let recovered = wk_unwrap(load_workers(dir))
    assert_eq(recovered.length(), 0)
  })
}

///|
async test "duplicate worker entries in snapshot are rejected and backed up" {
  with_worker_dir(async fn(dir) {
    let path = worker_file_path(dir)
    let w = wk_sample("dup-1")
    let snapshot = @shared.WorkerSnapshot::new([w, w])
    @fs.write_text(path, snapshot.to_json().stringify())
    match load_workers(dir) {
      Ok(_) => abort("expected duplicate worker rejection")
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("duplicate"))
      }
    }
    assert_true(@fs.exists("\{path}.corrupt"))
  })
}
