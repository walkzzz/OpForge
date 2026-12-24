///|
async fn with_temp_data_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-store-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  run(dir)
}

///|
async fn make_temp_store(
  dir : String,
) -> Result[FileOperatorStore, @shared.OpforgeError] {
  load_operator_store(Some(dir))
}

///|
fn sample_operator(
  id : String,
  version : String,
  status : @shared.OperatorStatus,
) -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new(id, "Sample \{id}", version),
    category: "text",
    modalities: ["text"],
    description: "sample operator",
    tags: ["sample"],
    status,
  }
}

///|
test "resolve_data_dir_from and operator_file_path" {
  assert_eq(resolve_data_dir_from(None), "data")
  assert_eq(resolve_data_dir_from(Some("  ")), "data")
  assert_eq(resolve_data_dir_from(Some(" custom ")), "custom")
  assert_eq(operator_file_path("data"), "data/operators.json")
  assert_eq(operator_file_path("data/"), "data/operators.json")
  assert_eq(operator_file_path("data\\"), "data\\operators.json")
  assert_eq(operator_file_path(""), "operators.json")
}

///|
test "resolve_data_dir honors OPFORGE_DATA_DIR" {
  let previous = @env.get_env_var("OPFORGE_DATA_DIR")
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_DATA_DIR", value)
    None => @env.unset_env_var("OPFORGE_DATA_DIR")
  })
  @env.set_env_var("OPFORGE_DATA_DIR", "custom-env-dir")
  assert_eq(resolve_data_dir(), "custom-env-dir")
  @env.set_env_var("OPFORGE_DATA_DIR", "  ")
  assert_eq(resolve_data_dir(), "data")
  @env.unset_env_var("OPFORGE_DATA_DIR")
  assert_eq(resolve_data_dir(), "data")
}

///|
async test "save and load roundtrip preserves operators" {
  with_temp_data_dir(async fn(dir) {
    let store = FileOperatorStore::empty(dir)
    let descriptor = sample_operator(
      "text.length",
      "1.0.0",
      @shared.OperatorStatus::Active,
    )
    match @core.register_operator(store, descriptor) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
    match save_operator_store(store) {
      Ok(_) => ()
      Err(error) => abort("save failed: \{error.message}")
    }
    assert_true(@fs.exists(operator_file_path(dir)))
    assert_true(!@fs.exists("\{operator_file_path(dir)}.tmp"))
    let loaded = match load_operator_store(Some(dir)) {
      Ok(store) => store
      Err(error) => abort("load failed: \{error.message}")
    }
    assert_eq(loaded.operator_count(), 1)
    let found = @core.OperatorStore::get(loaded, "text.length", "1.0.0")
    match found {
      Some(item) => {
        assert_eq(item.id, descriptor.id)
        assert_eq(item.status, @shared.OperatorStatus::Active)
      }
      None => abort("operator missing after reload")
    }
  })
}

///|
async test "load missing file returns empty store" {
  with_temp_data_dir(async fn(dir) {
    match make_temp_store(dir) {
      Ok(store) => assert_eq(store.operator_count(), 0)
      Err(error) => abort("expected empty store, got \{error.message}")
    }
  })
}

///|
async test "corrupt data file is backed up and reported" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    let corrupt = "{ this is not valid json"
    @fs.write_text(path, corrupt)
    match load_operator_store(Some(dir)) {
      Ok(_) => abort("expected corrupt file to fail loading")
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("snapshot"))
      }
    }
    let backup_path = "\{path}.corrupt"
    assert_true(@fs.exists(backup_path))
    assert_eq(@fs.read_text(backup_path), corrupt)
    assert_true(!@fs.exists(path))
    // Service can continue with an empty store.
    let recovered = FileOperatorStore::empty(dir)
    assert_eq(recovered.operator_count(), 0)
  })
}

///|
async test "invalid snapshot schema is treated as corrupt" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    let invalid = "{\"schema_version\":\"1.0\",\"operators\":[{\"id\":\"\"}]}"
    @fs.write_text(path, invalid)
    match load_operator_store(Some(dir)) {
      Ok(_) => abort("expected invalid snapshot to fail loading")
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
    }
    assert_true(@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "seed loads examples into empty store and respects switch" {
  with_temp_data_dir(async fn(dir) {
    let previous = @env.get_env_var("OPFORGE_NO_SEED")
    defer (match previous {
      Some(value) => @env.set_env_var("OPFORGE_NO_SEED", value)
      None => @env.unset_env_var("OPFORGE_NO_SEED")
    })
    @env.unset_env_var("OPFORGE_NO_SEED")
    let store = FileOperatorStore::empty(dir)
    let seeded = match seed_example_operators(store) {
      Ok(count) => count
      Err(error) => abort("seed failed: \{error.message}")
    }
    assert_eq(seeded, 2)
    assert_eq(store.operator_count(), 2)
    assert_true(
      @core.OperatorStore::get(store, "text.length", "1.0.0") is Some(_),
    )
    assert_true(@core.OperatorStore::get(store, "echo", "1.0.0") is Some(_))
    // Non-empty store is not seeded again.
    let second = match seed_example_operators(store) {
      Ok(count) => count
      Err(error) => abort("second seed failed: \{error.message}")
    }
    assert_eq(second, 0)
    // Persisted seeds survive reload.
    let loaded = match load_operator_store(Some(dir)) {
      Ok(store) => store
      Err(error) => abort("reload failed: \{error.message}")
    }
    assert_eq(loaded.operator_count(), 2)
    // Disabled seed flag.
    @env.set_env_var("OPFORGE_NO_SEED", "1")
    let disabled = FileOperatorStore::empty(dir)
    let disabled_count = match seed_example_operators(disabled) {
      Ok(count) => count
      Err(error) => abort("disabled seed failed: \{error.message}")
    }
    assert_eq(disabled_count, 0)
  })
}

///|
async test "unsupported snapshot schema version is rejected and backed up" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    @fs.write_text(path, "{\"schema_version\":\"9.9\",\"operators\":[]}")
    match load_operator_store(Some(dir)) {
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::InternalError)
        assert_true(error.message.contains("schema_version"))
      }
      Ok(_) => abort("expected schema version rejection")
    }
    assert_true(@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "deeply nested operator snapshot is rejected" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    let deep = "{\"schema_version\":\"1.0\",\"operators\":[],\"x\":" +
      "[".repeat(80) +
      "1" +
      "]".repeat(80) +
      "}"
    @fs.write_text(path, deep)
    match load_operator_store(Some(dir)) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected deep json rejection")
    }
    assert_true(@fs.exists("\{path}.corrupt"))
  })
}

///|
test "validate_snapshot rejects empty schema_version and duplicate entries" {
  let desc = sample_operator("dup.op", "1.0.0", @shared.OperatorStatus::Active)
  let empty_schema = {
    ..@shared.OperatorSnapshot::new([desc]),
    schema_version: "",
  }
  match validate_snapshot(empty_schema) {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected empty schema_version error")
  }
  let dup = @shared.OperatorSnapshot::new([desc, desc])
  match validate_snapshot(dup) {
    Err(e) => assert_eq(e.code, @shared.ErrorCode::ValidationError)
    Ok(_) => abort("expected duplicate entry error")
  }
}

///|
test "validate_snapshot rejects descriptor failing validation" {
  let bad = {
    ..sample_operator("bad.op", "1.0.0", @shared.OperatorStatus::Active),
    name: "",
  }
  let snapshot = @shared.OperatorSnapshot::new([bad])
  match validate_snapshot(snapshot) {
    Err(e) => {
      assert_eq(e.code, @shared.ErrorCode::ValidationError)
      assert_true(e.message.contains("name"))
    }
    Ok(_) => abort("expected invalid descriptor error")
  }
}

///|
async test "snapshot with invalid descriptor is backed up as corrupt" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    let bad = {
      ..sample_operator("bad.op", "1.0.0", @shared.OperatorStatus::Active),
      name: "",
    }
    let snapshot = @shared.OperatorSnapshot::new([bad])
    @fs.write_text(path, snapshot.to_json().stringify())
    match load_operator_store(Some(dir)) {
      Ok(_) => abort("expected invalid descriptor to fail loading")
      Err(error) => {
        assert_eq(error.code, @shared.ErrorCode::ValidationError)
        assert_true(error.message.contains("name"))
      }
    }
    assert_true(@fs.exists("\{path}.corrupt"))
    assert_true(!@fs.exists(path))
    let recovered = FileOperatorStore::empty(dir)
    assert_eq(recovered.operator_count(), 0)
  })
}
