///|
/// Name of the advisory lock file inside a data directory.
const DATA_LOCK_FILE_NAME : String = ".opforge.lock"

///|
/// Default lock acquisition timeout in milliseconds.
pub const DEFAULT_DATA_LOCK_TIMEOUT_MS : Int32 = 10000

///|
/// Compose the data-directory lock file path.
pub fn data_lock_path(data_dir : String) -> String {
  join_path(data_dir, DATA_LOCK_FILE_NAME)
}

///|
/// An acquired exclusive data-directory lock. Holds the open lock file; the
/// OS releases the lock automatically if the process dies, so there are no
/// stale locks to recover. Release explicitly with `DataLock::release`.
pub struct DataLock {
  file : @fs.File
}

///|
/// Acquire the exclusive data-directory lock, retrying with backoff until
/// `timeout_ms` (default 10000). Returns `Timeout` when the directory stays
/// busy. Writers serialize on this lock; readers stay lock-free because all
/// persistence uses atomic temp-file + rename.
pub async fn acquire_data_lock(
  data_dir : String,
  timeout_ms~ : Int32 = DEFAULT_DATA_LOCK_TIMEOUT_MS,
) -> Result[DataLock, @shared.OpforgeError] {
  @fs.mkdir(data_dir, recursive=true, allow_existing=true) catch {
    error =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to create data directory for lock \{data_dir}: \{error}",
        ),
      )
  }
  let path = data_lock_path(data_dir)
  let file = @fs.open(
    path,
    mode=@fs.Mode::ReadWrite,
    create_mode=@fs.CreateMode::OpenOrCreate,
  ) catch {
    error =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to open data lock \{path}: \{error}",
        ),
      )
  }
  let started = @async.now()
  let mut acquired : DataLock? = None
  let mut timed_out = false
  let mut delay = 10
  while acquired is None && !timed_out {
    let locked = file.try_lock(@fs.Lock::Exclusive) catch { _ => false }
    if locked {
      acquired = Some({ file, })
    } else if @async.now() - started >= timeout_ms.to_int64() {
      timed_out = true
    } else {
      @async.sleep(delay)
      delay = if delay * 2 > 50 { 50 } else { delay * 2 }
    }
  }
  match acquired {
    Some(lock) => Ok(lock)
    None => {
      file.close()
      Err(
        @shared.OpforgeError::timeout(
          "data directory lock busy: \{path} (timeout \{timeout_ms}ms)",
        ),
      )
    }
  }
}

///|
/// Release the lock and close the lock file. Safe to call once; unlock
/// failures are ignored so release never masks the guarded operation's
/// result.
pub fn DataLock::release(self : DataLock) -> Unit {
  self.file.unlock()
  self.file.close()
}

///|
/// Run `action` while holding the exclusive data-directory lock. The lock is
/// released on both success and error. Do not nest guarded operations: inner
/// persistence helpers must be the unlocked variants.
pub async fn[T] with_data_lock(
  data_dir : String,
  action : async () -> Result[T, @shared.OpforgeError],
  timeout_ms~ : Int32 = DEFAULT_DATA_LOCK_TIMEOUT_MS,
) -> Result[T, @shared.OpforgeError] {
  let lock = match acquire_data_lock(data_dir, timeout_ms~) {
    Err(error) => return Err(error)
    Ok(lock) => lock
  }
  defer lock.release()
  action()
}
