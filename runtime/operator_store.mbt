///|
const DEFAULT_DATA_DIR : String = "data"

///|
const DATA_FILE_NAME : String = "operators.json"

///|
/// Resolve the data directory from an optional environment value.
pub fn resolve_data_dir_from(value : String?) -> String {
  match value {
    Some(raw) if !raw.trim().is_empty() => raw.trim().to_owned()
    _ => DEFAULT_DATA_DIR
  }
}

///|
/// Resolve the data directory, honoring `OPFORGE_DATA_DIR`.
pub fn resolve_data_dir() -> String {
  resolve_data_dir_from(@env.get_env_var("OPFORGE_DATA_DIR"))
}

///|
/// Compose the operator snapshot file path for a data directory.
pub fn operator_file_path(data_dir : String) -> String {
  let trimmed = data_dir.trim()
  if trimmed.is_empty() {
    DATA_FILE_NAME
  } else if trimmed.has_suffix("/") || trimmed.has_suffix("\\") {
    "\{trimmed}\{DATA_FILE_NAME}"
  } else {
    "\{trimmed}/\{DATA_FILE_NAME}"
  }
}

///|
/// File-backed operator store. Writes are serialized with an async mutex and
/// persisted atomically through a temporary file plus rename.
pub struct FileOperatorStore {
  data_dir : String
  operators : Array[@shared.OperatorDescriptor]
  lock : @async.Mutex
}

///|
pub fn FileOperatorStore::empty(data_dir : String) -> FileOperatorStore {
  { data_dir, operators: [], lock: @async.Mutex(), }
}

///|
/// Acquire the store write lock.
pub async fn FileOperatorStore::lock(self : FileOperatorStore) -> Unit {
  self.lock.acquire()
}

///|
/// Release the store write lock.
pub fn FileOperatorStore::unlock(self : FileOperatorStore) -> Unit {
  self.lock.release()
}

///|
pub fn FileOperatorStore::data_dir(self : FileOperatorStore) -> String {
  self.data_dir
}

///|
pub fn FileOperatorStore::operator_count(self : FileOperatorStore) -> Int32 {
  self.operators.length()
}

///|
pub impl @core.OperatorStore for FileOperatorStore with fn list(
  self : FileOperatorStore,
) -> Array[@shared.OperatorDescriptor] {
  self.operators.copy()
}

///|
pub impl @core.OperatorStore for FileOperatorStore with fn get(
  self : FileOperatorStore,
  id : String,
  version : String,
) -> @shared.OperatorDescriptor? {
  for item in self.operators {
    if item.id == id && item.version == version {
      return Some(item)
    }
  }
  None
}

///|
pub impl @core.OperatorStore for FileOperatorStore with fn put(
  self : FileOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  for index = 0; index < self.operators.length(); index = index + 1 {
    let item = self.operators[index]
    if item.id == descriptor.id && item.version == descriptor.version {
      self.operators[index] = descriptor
      return
    }
  }
  self.operators.push(descriptor)
}

///|
pub impl @core.OperatorStore for FileOperatorStore with fn remove(
  self : FileOperatorStore,
  id : String,
  version : String,
) -> Unit {
  for index = 0; index < self.operators.length(); index = index + 1 {
    let item = self.operators[index]
    if item.id == id && item.version == version {
      ignore(self.operators.remove(index))
      return
    }
  }
}

///|
fn validate_snapshot(
  snapshot : @shared.OperatorSnapshot,
) -> Result[Unit, @shared.OpforgeError] {
  if snapshot.schema_version.trim().is_empty() {
    return Err(
      @shared.OpforgeError::validation("schema_version must not be empty"),
    )
  }
  if snapshot.schema_version != @shared.SCHEMA_VERSION {
    return Err(
      @shared.OpforgeError::internal(
        "operator data file has unsupported schema_version '\{snapshot.schema_version}' (expected '\{@shared.SCHEMA_VERSION}')",
      ),
    )
  }
  let seen : Array[String] = []
  for descriptor in snapshot.operators {
    match @core.validate_descriptor(descriptor) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    let key = "\{descriptor.id}@\{descriptor.version}"
    if seen.contains(key) {
      return Err(
        @shared.OpforgeError::validation(
          "duplicate operator entry \{descriptor.id}@\{descriptor.version}",
        ),
      )
    }
    seen.push(key)
  }
  Ok(())
}

///|
fn decode_snapshot(
  text : String,
  migrations : Array[SchemaMigration],
) -> Result[@shared.OperatorSnapshot, @shared.OpforgeError] {
  let json = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return Err(
        @shared.OpforgeError::internal(
          "operator data file is not a valid snapshot",
        ),
      )
    Ok(json) => json
  }
  let json = if migrations.length() > 0 {
    match json {
      { "schema_version": String(version), .. } =>
        if version != @shared.SCHEMA_VERSION {
          match
            apply_migrations(json, version, @shared.SCHEMA_VERSION, migrations) {
            Err(error) =>
              return Err(
                @shared.OpforgeError::internal(
                  "operator snapshot schema migration failed: \{error.message}",
                ),
              )
            Ok(migrated) => migrated
          }
        } else {
          json
        }
      _ => json
    }
  } else {
    json
  }
  let parsed : @shared.OperatorSnapshot? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(snapshot) => Ok(snapshot)
    None =>
      Err(
        @shared.OpforgeError::internal(
          "operator data file is not a valid snapshot",
        ),
      )
  }
}

///|
fn decode_descriptor(
  text : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  let json = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) =>
      return Err(
        @shared.OpforgeError::internal("seed data is not a valid operator"),
      )
    Ok(json) => json
  }
  let parsed : @shared.OperatorDescriptor? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(descriptor) => Ok(descriptor)
    None =>
      Err(@shared.OpforgeError::internal("seed data is not a valid operator"))
  }
}

///|
async fn backup_corrupt_file(path : String) -> String {
  let backup_path = "\{path}.corrupt"
  let renamed = @fs.rename(path, backup_path, replace=true) catch {
    error => {
      eprintln(
        "opforge runtime: failed to back up corrupt file \{path}: \{error}",
      )
      return ""
    }
  }
  ignore(renamed)
  backup_path
}

///|
/// Load the operator store from `{data_dir}/operators.json`. A missing file
/// yields an empty store. A corrupt file is backed up to `.corrupt`, an error
/// is logged, and a structured error is returned without crashing.
pub async fn load_operator_store(
  data_dir : String?,
  migrations~ : Array[SchemaMigration] = [],
) -> Result[FileOperatorStore, @shared.OpforgeError] {
  let dir = match data_dir {
    Some(raw) => resolve_data_dir_from(Some(raw))
    None => resolve_data_dir()
  }
  let path = operator_file_path(dir)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Ok(FileOperatorStore::empty(dir))
  }
  let text = @fs.read_text(path) catch {
    error => {
      eprintln(
        "opforge runtime: failed to read operator data \{path}: \{error}",
      )
      return Err(
        @shared.OpforgeError::internal("failed to read operator data file"),
      )
    }
  }
  let result = match decode_snapshot(text, migrations) {
    Err(error) => Err(error)
    Ok(snapshot) =>
      match validate_snapshot(snapshot) {
        Err(error) => Err(error)
        Ok(_) => Ok(snapshot)
      }
  }
  match result {
    Ok(snapshot) =>
      Ok({
        data_dir: dir,
        operators: snapshot.operators.copy(),
        lock: @async.Mutex(),
      })
    Err(error) => {
      let backup = backup_corrupt_file(path)
      if !backup.is_empty() {
        eprintln(
          "opforge runtime: corrupt operator data \{path} backed up to \{backup}: \{error.message}",
        )
      }
      Err(error)
    }
  }
}

///|
async fn ensure_data_dir(dir : String) -> String? {
  let mut failure : String? = None
  @fs.mkdir(dir, recursive=true, allow_existing=true) catch {
    error => failure = Some("failed to create data directory \{dir}: \{error}")
  }
  failure
}

///|
async fn write_temp_file(path : String, text : String) -> String? {
  let mut failure : String? = None
  @fs.write_text(path, text) catch {
    error => failure = Some("failed to write temp file \{path}: \{error}")
  }
  failure
}

///|
async fn replace_file(tmp_path : String, path : String) -> String? {
  let mut failure : String? = None
  @fs.rename(tmp_path, path, replace=true) catch {
    error => failure = Some("failed to replace \{path}: \{error}")
  }
  failure
}

///|
/// Persist the store snapshot atomically: write `operators.json.tmp`, then
/// rename it over `operators.json`. Serialized across processes by the
/// data-directory lock.
pub async fn save_operator_store(
  store : FileOperatorStore,
) -> Result[Unit, @shared.OpforgeError] {
  with_data_lock(store.data_dir, () => save_operator_store_unlocked(store))
}

///|
/// Unlocked persistence body; callers must already hold the data-directory
/// lock (see `save_operator_store`).
async fn save_operator_store_unlocked(
  store : FileOperatorStore,
) -> Result[Unit, @shared.OpforgeError] {
  let dir = store.data_dir
  let path = operator_file_path(dir)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let snapshot = @shared.OperatorSnapshot::new(store.operators.copy())
  let text = snapshot.to_json().stringify()
  match write_temp_file(tmp_path, text) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  match replace_file(tmp_path, path) {
    Some(message) => {
      @fs.remove(tmp_path, allow_missing=true) catch {
        _ => ()
      }
      Err(@shared.OpforgeError::internal(message))
    }
    None => Ok(())
  }
}

///|
fn seed_enabled() -> Bool {
  match @env.get_env_var("OPFORGE_NO_SEED") {
    Some(value) =>
      match value.trim() {
        "1" | "true" | "TRUE" | "True" => false
        _ => true
      }
    None => true
  }
}

///|
fn seed_operator_paths() -> Array[String] {
  ["examples/operators/text_length.json", "examples/operators/echo.json"]
}

///|
/// Load example seed operators into an empty store. Non-empty stores and runs
/// with `OPFORGE_NO_SEED=1` are left untouched.
pub async fn seed_example_operators(
  store : FileOperatorStore,
) -> Result[Int32, @shared.OpforgeError] {
  if !store.operators.is_empty() || !seed_enabled() {
    return Ok(0)
  }
  let seeds : Array[@shared.OperatorDescriptor] = []
  for path in seed_operator_paths() {
    let exists = @fs.exists(path) catch { _ => false }
    if !exists {
      eprintln("opforge runtime: seed file missing: \{path}")
      continue
    }
    let text = @fs.read_text(path) catch {
      error => {
        eprintln("opforge runtime: failed to read seed \{path}: \{error}")
        continue
      }
    }
    match decode_descriptor(text) {
      Err(error) =>
        eprintln("opforge runtime: invalid seed \{path}: \{error.message}")
      Ok(descriptor) => seeds.push(descriptor)
    }
  }
  let mut registered = 0
  for descriptor in seeds {
    match @core.register_operator(store, descriptor) {
      Err(error) =>
        eprintln(
          "opforge runtime: failed to seed \{descriptor.id}@\{descriptor.version}: \{error.message}",
        )
      Ok(_) => registered += 1
    }
  }
  if registered > 0 {
    match save_operator_store(store) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
  }
  Ok(registered)
}
