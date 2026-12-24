///|
test "data_lock_path joins data dir" {
  assert_eq(data_lock_path("data"), "data/.opforge.lock")
  assert_eq(DEFAULT_DATA_LOCK_TIMEOUT_MS, 10000)
}

///|
async test "acquire creates nested data directories recursively" {
  with_temp_data_dir(async fn(dir) {
    let nested = "\{dir}/a/b/c"
    let lock = match acquire_data_lock(nested, timeout_ms=500) {
      Ok(lock) => lock
      Err(error) => abort("nested acquire failed: \{error.message}")
    }
    assert_true(@fs.exists(data_lock_path(nested)))
    lock.release()
  })
}

///|
async test "acquire creates lock file and release allows re-acquire" {
  with_temp_data_dir(async fn(dir) {
    let lock = match acquire_data_lock(dir) {
      Ok(lock) => lock
      Err(error) => abort("acquire failed: \{error.message}")
    }
    assert_true(@fs.exists(data_lock_path(dir)))
    lock.release()
    let again = match acquire_data_lock(dir, timeout_ms=500) {
      Ok(lock) => lock
      Err(error) => abort("re-acquire failed: \{error.message}")
    }
    again.release()
  })
}

///|
async test "contended acquire times out and recovers after release" {
  with_temp_data_dir(async fn(dir) {
    let held = match acquire_data_lock(dir) {
      Ok(lock) => lock
      Err(error) => abort("acquire failed: \{error.message}")
    }
    // A second exclusive acquire on the same directory must time out while
    // the first handle holds the OS lock (per-handle semantics on Windows,
    // open-description semantics on POSIX — both observable in-process).
    match acquire_data_lock(dir, timeout_ms=120) {
      Ok(_) => abort("expected lock timeout while held")
      Err(error) => assert_eq(error.code, @shared.ErrorCode::Timeout)
    }
    held.release()
    let after = match acquire_data_lock(dir, timeout_ms=1000) {
      Ok(lock) => lock
      Err(error) => abort("post-release acquire failed: \{error.message}")
    }
    after.release()
  })
}

///|
async test "with_data_lock propagates result and releases" {
  with_temp_data_dir(async fn(dir) {
    let value = match with_data_lock(dir, fn() { Ok(42) }) {
      Ok(value) => value
      Err(error) => abort("guarded action failed: \{error.message}")
    }
    assert_eq(value, 42)
    // The helper released the lock: a fresh acquire succeeds immediately.
    let lock = match acquire_data_lock(dir, timeout_ms=200) {
      Ok(lock) => lock
      Err(error) => abort("lock not released: \{error.message}")
    }
    lock.release()
  })
}

///|
async test "with_data_lock propagates error and releases" {
  with_temp_data_dir(async fn(dir) {
    let result : Result[Int32, @shared.OpforgeError] = with_data_lock(dir, fn() {
      Err(@shared.OpforgeError::conflict("boom"))
    })
    match result {
      Ok(_) => abort("expected guarded error")
      Err(error) => assert_eq(error.code, @shared.ErrorCode::Conflict)
    }
    let lock = match acquire_data_lock(dir, timeout_ms=200) {
      Ok(lock) => lock
      Err(error) => abort("lock not released after error: \{error.message}")
    }
    lock.release()
  })
}

///|
async test "zero timeout still acquires an uncontended lock" {
  with_temp_data_dir(async fn(dir) {
    let lock = match acquire_data_lock(dir, timeout_ms=0) {
      Ok(lock) => lock
      Err(error) => abort("uncontended acquire failed: \{error.message}")
    }
    lock.release()
  })
}
