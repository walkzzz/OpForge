///|
/// Cross-process safe operator mutation. Holds the in-process store mutex and
/// the data-directory lock, refreshes the in-memory snapshot from disk, applies
/// `mutation`, then persists atomically. Because every mutation re-reads the
/// latest disk state inside the lock, concurrent mutations from different
/// processes never lose updates and never resurrect deleted operators.
/// A refresh or mutation failure returns `Err` without writing; a corrupt data
/// file is reported as-is (no backup, no silent reset) so a mutation never
/// destroys data. The mutation closure is synchronous (core registry verbs).
pub async fn[T] mutate_operator_store(
  store : FileOperatorStore,
  mutation : (FileOperatorStore) -> Result[T, @shared.OpforgeError],
  migrations~ : Array[SchemaMigration] = [],
) -> Result[T, @shared.OpforgeError] {
  store.lock()
  defer store.unlock()
  with_data_lock(store.data_dir, () => {
    mutate_operator_store_locked(store, mutation, migrations)
  })
}

///|
/// Locked mutation body; callers must already hold both the in-process store
/// mutex and the data-directory lock (see `mutate_operator_store`).
async fn[T] mutate_operator_store_locked(
  store : FileOperatorStore,
  mutation : (FileOperatorStore) -> Result[T, @shared.OpforgeError],
  migrations : Array[SchemaMigration],
) -> Result[T, @shared.OpforgeError] {
  let path = operator_file_path(store.data_dir)
  // A stat failure must not be guessed as "missing": silently treating an
  // unreadable directory entry as absent could overwrite live data. Propagate.
  let exists = @fs.exists(path) catch {
    error =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to stat operator data file \{path}: \{error}",
        ),
      )
  }
  if exists {
    let text = @fs.read_text(path) catch {
      error =>
        return Err(
          @shared.OpforgeError::internal(
            "failed to read operator data file \{path}: \{error}",
          ),
        )
    }
    let snapshot = match decode_snapshot(text, migrations) {
      Err(error) => return Err(error)
      Ok(snapshot) => snapshot
    }
    match validate_snapshot(snapshot) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    while store.operators.length() > 0 {
      ignore(store.operators.remove(0))
    }
    for descriptor in snapshot.operators {
      store.operators.push(descriptor)
    }
  } else {
    while store.operators.length() > 0 {
      ignore(store.operators.remove(0))
    }
  }
  let result = match mutation(store) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  match save_operator_store_unlocked(store) {
    Err(error) => Err(error)
    Ok(_) => Ok(result)
  }
}
