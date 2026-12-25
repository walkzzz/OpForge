///|
/// Sprint 16 (v0.3.1): cross-process operator registry RMW regression.
/// Two FileOperatorStore instances sharing one data dir simulate two
/// processes; the OS data-directory lock serializes their mutations just
/// as it does across real processes (proven by S14 contention tests).

///|
async fn rmw_load(dir : String) -> FileOperatorStore {
  match load_operator_store(Some(dir)) {
    Ok(store) => store
    Err(error) => abort("rmw load failed: \{error.message}")
  }
}

///|
async fn rmw_register(
  store : FileOperatorStore,
  id : String,
  status : @shared.OperatorStatus,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  let descriptor = sample_operator(id, "1.0.0", status)
  mutate_operator_store(store, s => @core.register_operator(s, descriptor))
}

///|
async fn rmw_seed_initial(dir : String, id : String) -> Unit {
  let store = FileOperatorStore::empty(dir)
  match
    @core.register_operator(
      store,
      sample_operator(id, "1.0.0", @shared.OperatorStatus::Active),
    ) {
    Ok(_) => ()
    Err(error) => abort("initial register failed: \{error.message}")
  }
  match save_operator_store(store) {
    Ok(_) => ()
    Err(error) => abort("initial save failed: \{error.message}")
  }
}

///|
async test "rmw concurrent registrations preserve both updates" {
  with_temp_data_dir(async fn(dir) {
    rmw_seed_initial(dir, "op.zero")
    let a = rmw_load(dir)
    let b = rmw_load(dir)
    match rmw_register(a, "op.one", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("A register failed: \{error.message}")
    }
    // B still holds the stale snapshot (only op.zero) taken before A's write.
    match rmw_register(b, "op.two", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("B register failed: \{error.message}")
    }
    let fresh = rmw_load(dir)
    assert_eq(fresh.operator_count(), 3)
    assert_true(@core.OperatorStore::get(fresh, "op.zero", "1.0.0") is Some(_))
    assert_true(@core.OperatorStore::get(fresh, "op.one", "1.0.0") is Some(_))
    assert_true(@core.OperatorStore::get(fresh, "op.two", "1.0.0") is Some(_))
  })
}

///|
async test "rmw delete is not resurrected by a stale peer" {
  with_temp_data_dir(async fn(dir) {
    let initial = FileOperatorStore::empty(dir)
    let draft = sample_operator(
      "op.draft",
      "1.0.0",
      @shared.OperatorStatus::Draft,
    )
    let active = sample_operator(
      "op.keep",
      "1.0.0",
      @shared.OperatorStatus::Active,
    )
    ignore(@core.register_operator(initial, draft))
    ignore(@core.register_operator(initial, active))
    match save_operator_store(initial) {
      Ok(_) => ()
      Err(error) => abort("initial save failed: \{error.message}")
    }
    let a = rmw_load(dir)
    let b = rmw_load(dir)
    let deleted = mutate_operator_store(a, s => {
      @core.delete_operator(s, "op.draft", "1.0.0")
    })
    match deleted {
      Ok(_) => ()
      Err(error) => abort("A delete failed: \{error.message}")
    }
    // B's stale snapshot still contains op.draft; its mutation must not
    // bring the deleted operator back.
    match rmw_register(b, "op.new", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("B register failed: \{error.message}")
    }
    let fresh = rmw_load(dir)
    assert_true(@core.OperatorStore::get(fresh, "op.draft", "1.0.0") is None)
    assert_true(@core.OperatorStore::get(fresh, "op.keep", "1.0.0") is Some(_))
    assert_true(@core.OperatorStore::get(fresh, "op.new", "1.0.0") is Some(_))
    assert_eq(fresh.operator_count(), 2)
  })
}

///|
async test "rmw duplicate registration yields exactly one success" {
  with_temp_data_dir(async fn(dir) {
    let a = rmw_load(dir)
    let b = rmw_load(dir)
    let first = rmw_register(a, "op.same", @shared.OperatorStatus::Active)
    let second = rmw_register(b, "op.same", @shared.OperatorStatus::Active)
    assert_true(first is Ok(_))
    match second {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::Conflict)
      Ok(_) => abort("expected duplicate registration conflict")
    }
    let fresh = rmw_load(dir)
    assert_eq(fresh.operator_count(), 1)
  })
}

///|
async test "rmw mutation failure leaves disk bytes unchanged" {
  with_temp_data_dir(async fn(dir) {
    rmw_seed_initial(dir, "op.zero")
    let path = operator_file_path(dir)
    let before = @fs.read_text(path)
    let store = rmw_load(dir)
    let failed : Result[@shared.OperatorDescriptor, @shared.OpforgeError] = mutate_operator_store(
      store,
      _ => Err(@shared.OpforgeError::validation("mutation rejected")),
    )
    match failed {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected mutation failure")
    }
    assert_eq(@fs.read_text(path), before)
    // Memory was refreshed to disk state, not left divergent.
    assert_eq(store.operator_count(), 1)
  })
}

///|
async test "rmw corrupt disk fails without backup or silent reset" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    let corrupt = "{ not valid json"
    @fs.write_text(path, corrupt)
    let store = FileOperatorStore::empty(dir)
    let result = rmw_register(store, "op.any", @shared.OperatorStatus::Active)
    match result {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected corrupt disk rejection")
    }
    // Mutation path must not destroy or back up the file behind the caller.
    assert_eq(@fs.read_text(path), corrupt)
    assert_true(!@fs.exists("\{path}.corrupt"))
  })
}

///|
async test "rmw missing file creates the store" {
  with_temp_data_dir(async fn(dir) {
    let store = FileOperatorStore::empty(dir)
    match rmw_register(store, "op.first", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("register on missing file failed: \{error.message}")
    }
    assert_true(@fs.exists(operator_file_path(dir)))
    let fresh = rmw_load(dir)
    assert_eq(fresh.operator_count(), 1)
  })
}

///|
async test "rmw applies migrations before mutating" {
  with_temp_data_dir(async fn(dir) {
    let path = operator_file_path(dir)
    @fs.write_text(path, "{\"schema_version\":\"0.9\",\"operators\":[]}")
    let upgrade : SchemaMigration = {
      from_version: "0.9",
      to_version: "1.0",
      migrate: json => {
        match json {
          Object(map) => {
            map.set("schema_version", @json.Json::string("1.0"))
            Ok(@json.Json::object(map))
          }
          _ => Err(@shared.OpforgeError::internal("expected object"))
        }
      },
    }
    let store = FileOperatorStore::empty(dir)
    let descriptor = sample_operator(
      "op.migrated",
      "1.0.0",
      @shared.OperatorStatus::Active,
    )
    let result = mutate_operator_store(
      store,
      s => @core.register_operator(s, descriptor),
      migrations=[upgrade],
    )
    match result {
      Ok(_) => ()
      Err(error) => abort("migrated mutation failed: \{error.message}")
    }
    // Persisted file is now current-schema; plain load succeeds.
    let fresh = rmw_load(dir)
    assert_eq(fresh.operator_count(), 1)
    assert_true(
      @core.OperatorStore::get(fresh, "op.migrated", "1.0.0") is Some(_),
    )
  })
}

///|
async test "rmw missing file clears stale in-memory operators" {
  with_temp_data_dir(async fn(dir) {
    let store = FileOperatorStore::empty(dir)
    // In-memory only (never saved): a stale operator that must not leak into
    // the persisted snapshot when the data file is missing. Observes the
    // else-branch clear loop (mutation :56/:57 closure).
    ignore(
      @core.register_operator(
        store,
        sample_operator("op.stale", "1.0.0", @shared.OperatorStatus::Active),
      ),
    )
    assert_eq(store.operator_count(), 1)
    match rmw_register(store, "op.fresh", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("register on missing file failed: \{error.message}")
    }
    let fresh = rmw_load(dir)
    assert_eq(fresh.operator_count(), 1)
    assert_true(@core.OperatorStore::get(fresh, "op.stale", "1.0.0") is None)
    assert_true(@core.OperatorStore::get(fresh, "op.fresh", "1.0.0") is Some(_))
  })
}

///|
async test "legacy whole-snapshot save loses updates (falsification control)" {
  with_temp_data_dir(async fn(dir) {
    rmw_seed_initial(dir, "op.zero")
    let a = rmw_load(dir)
    let b = rmw_load(dir)
    // Old pattern: in-memory mutation + whole-snapshot save (no re-read).
    ignore(
      @core.register_operator(
        a,
        sample_operator("op.one", "1.0.0", @shared.OperatorStatus::Active),
      ),
    )
    match save_operator_store(a) {
      Ok(_) => ()
      Err(error) => abort("A save failed: \{error.message}")
    }
    ignore(
      @core.register_operator(
        b,
        sample_operator("op.two", "1.0.0", @shared.OperatorStatus::Active),
      ),
    )
    match save_operator_store(b) {
      Ok(_) => ()
      Err(error) => abort("B save failed: \{error.message}")
    }
    let fresh = rmw_load(dir)
    // Defect demonstrated: B's stale whole-snapshot write dropped op.one.
    assert_true(@core.OperatorStore::get(fresh, "op.one", "1.0.0") is None)
    assert_true(@core.OperatorStore::get(fresh, "op.two", "1.0.0") is Some(_))
    // The RMW path prevents exactly this loss going forward (see the
    // concurrent-registrations test): B's next mutation re-reads disk and
    // preserves op.two while adding op.three. The already-lost op.one stays
    // lost — RMW prevents future losses, it cannot undo a legacy overwrite.
    match rmw_register(b, "op.three", @shared.OperatorStatus::Active) {
      Ok(_) => ()
      Err(error) => abort("B rmw failed: \{error.message}")
    }
    let repaired = rmw_load(dir)
    assert_true(
      @core.OperatorStore::get(repaired, "op.three", "1.0.0") is Some(_),
    )
    assert_true(
      @core.OperatorStore::get(repaired, "op.two", "1.0.0") is Some(_),
    )
  })
}
