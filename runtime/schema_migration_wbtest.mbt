///|
fn marker_migration(
  from : String,
  to : String,
  marker : String,
) -> SchemaMigration {
  {
    from_version: from,
    to_version: to,
    migrate: json => {
      match json {
        Object(map) => {
          map.set("schema_version", @json.Json::string(to))
          map.set(marker, @json.Json::boolean(true))
          Ok(@json.Json::object(map))
        }
        _ => Err(@shared.OpforgeError::internal("expected object"))
      }
    },
  }
}

///|
fn sample_schema_json(version : String) -> @json.Json {
  @json.parse("{\"schema_version\":\"\{version}\",\"payload\":\"data\"}") catch {
    _ => abort("sample json parse failed")
  }
}

///|
fn mig_unwrap(result : Result[@json.Json, @shared.OpforgeError]) -> @json.Json {
  match result {
    Ok(json) => json
    Err(error) => abort("unexpected migration error: \{error.message}")
  }
}

///|
fn mig_expect_err(
  result : Result[@json.Json, @shared.OpforgeError],
  needle : String,
) -> Unit {
  match result {
    Ok(_) => abort("expected migration error")
    Err(error) =>
      if !error.message.contains(needle) {
        abort("error message lacks '\{needle}': \{error.message}")
      }
  }
}

///|
fn downgrade_schema(text : String, version : String) -> String {
  let json = @json.parse(text) catch { _ => abort("downgrade parse failed") }
  match json {
    Object(map) => {
      map.set("schema_version", @json.Json::string(version))
      @json.Json::object(map).stringify()
    }
    _ => abort("downgrade: expected object")
  }
}

///|
test "identity migration returns input unchanged" {
  let input = sample_schema_json("1.0")
  let result = mig_unwrap(apply_migrations(input, "1.0", "1.0", []))
  assert_eq(result.stringify(), input.stringify())
}

///|
test "single hop applies marker and bumps schema_version" {
  let migrations = [marker_migration("0.9", "1.0", "m09")]
  let result = mig_unwrap(
    apply_migrations(sample_schema_json("0.9"), "0.9", "1.0", migrations),
  )
  match result {
    { "schema_version": String(version), "m09": True, .. } =>
      assert_eq(version, "1.0")
    _ => abort("unexpected single-hop result: \{result.stringify()}")
  }
}

///|
test "multi-hop chain walks registered steps in order" {
  let migrations = [
    marker_migration("0.8", "0.9", "m08"),
    marker_migration("0.9", "1.0", "m09"),
  ]
  let result = mig_unwrap(
    apply_migrations(sample_schema_json("0.8"), "0.8", "1.0", migrations),
  )
  match result {
    { "schema_version": String(version), "m08": True, "m09": True, .. } =>
      assert_eq(version, "1.0")
    _ => abort("unexpected multi-hop result: \{result.stringify()}")
  }
}

///|
test "no migration path is an explicit error" {
  let migrations = [marker_migration("0.8", "0.9", "m08")]
  mig_expect_err(
    apply_migrations(sample_schema_json("0.7"), "0.7", "1.0", migrations),
    "no migration path",
  )
}

///|
test "cyclic registrations terminate without a path" {
  let migrations = [
    marker_migration("a", "b", "ab"),
    marker_migration("b", "a", "ba"),
  ]
  mig_expect_err(
    apply_migrations(sample_schema_json("a"), "a", "c", migrations),
    "no migration path",
  )
}

///|
test "failing step propagates an explicit error" {
  let failing : SchemaMigration = {
    from_version: "0.9",
    to_version: "1.0",
    migrate: _ => Err(@shared.OpforgeError::internal("step exploded")),
  }
  mig_expect_err(
    apply_migrations(sample_schema_json("0.9"), "0.9", "1.0", [failing]),
    "failed",
  )
}

///|
test "chain must produce the target schema_version" {
  let wrong_terminal : SchemaMigration = {
    from_version: "0.9",
    to_version: "1.0",
    migrate: json => {
      match json {
        Object(map) => {
          map.set("schema_version", @json.Json::string("0.95"))
          Ok(@json.Json::object(map))
        }
        _ => Err(@shared.OpforgeError::internal("expected object"))
      }
    },
  }
  mig_expect_err(
    apply_migrations(sample_schema_json("0.9"), "0.9", "1.0", [wrong_terminal]),
    "produced schema_version",
  )
}

///|
test "BFS prefers the shortest path in registration order" {
  let migrations = [
    marker_migration("a", "b", "via_b"),
    marker_migration("b", "c", "bc"),
    marker_migration("a", "c", "direct"),
  ]
  let result = mig_unwrap(
    apply_migrations(sample_schema_json("a"), "a", "c", migrations),
  )
  match result {
    Object(map) => {
      assert_true(map.get("direct") is Some(True))
      assert_true(map.get("via_b") is None)
    }
    _ => abort("expected object result")
  }
}

///|
fn failing_migration(from : String, to : String) -> SchemaMigration {
  {
    from_version: from,
    to_version: to,
    migrate: _ => Err(@shared.OpforgeError::internal("step exploded")),
  }
}

///|
test "chain result without schema_version is rejected" {
  let strip : SchemaMigration = {
    from_version: "0.9",
    to_version: "1.0",
    migrate: json => {
      match json {
        Object(map) => {
          map.remove("schema_version")
          Ok(@json.Json::object(map))
        }
        _ => Err(@shared.OpforgeError::internal("expected object"))
      }
    },
  }
  mig_expect_err(
    apply_migrations(sample_schema_json("0.9"), "0.9", "1.0", [strip]),
    "no schema_version",
  )
}

///|
async test "failing migration rejected at all four load paths" {
  let failing = [failing_migration("0.9", @shared.SCHEMA_VERSION)]
  with_temp_data_dir(async fn(dir) {
    let snapshot : @shared.OperatorSnapshot = {
      schema_version: "0.9",
      operators: [
        sample_operator("text.length", "1.0.0", @shared.OperatorStatus::Active),
      ],
    }
    @fs.mkdir(dir, recursive=true, allow_existing=true)
    @fs.write_text(operator_file_path(dir), snapshot.to_json().stringify())
    match load_operator_store(Some(dir), migrations=failing) {
      Ok(_) => abort("expected operator migration failure rejection")
      Err(error) => assert_true(error.message.contains("migration"))
    }
  })
  with_worker_dir(async fn(dir) {
    let snapshot : @shared.WorkerSnapshot = {
      schema_version: "0.9",
      workers: [wk_sample("w-fail")],
    }
    @fs.write_text(worker_file_path(dir), snapshot.to_json().stringify())
    match load_workers(dir, migrations=failing) {
      Ok(_) => abort("expected worker migration failure rejection")
      Err(error) => assert_true(error.message.contains("migration"))
    }
  })
  with_run_temp_dir(async fn(dir) {
    let record = @shared.RunRecord::new("run-fail-mig", "pipeline-a", 100L)
    mig_unwrap_result(save_run_record(dir, record))
    let path = run_record_path(dir, "run-fail-mig")
    let text = @fs.read_text(path) catch { _ => abort("read run record") }
    @fs.write_text(path, downgrade_schema(text, "0.9"))
    match load_run_record(dir, "run-fail-mig", migrations=failing) {
      Ok(_) => abort("expected run migration failure rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
  })
  with_run_temp_dir(async fn(dir) {
    let pipeline = @shared.PipelineDefinition::linear(
      "fail-mig-pipeline",
      "FailMig",
      [@shared.StepSpec::new("s", @shared.OperatorRef::new("text.length"))],
    )
    mig_unwrap_result(save_pipeline(dir, pipeline))
    let path = pipeline_file_path(dir, "fail-mig-pipeline")
    let text = @fs.read_text(path) catch { _ => abort("read pipeline") }
    @fs.write_text(path, downgrade_schema(text, "0.9"))
    match load_pipeline_by_id(dir, "fail-mig-pipeline", migrations=failing) {
      Ok(_) => abort("expected pipeline migration failure rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
  })
}

///|
async test "operator store loads old schema via registered migration" {
  with_temp_data_dir(async fn(dir) {
    let snapshot : @shared.OperatorSnapshot = {
      schema_version: "0.9",
      operators: [
        sample_operator("text.length", "1.0.0", @shared.OperatorStatus::Active),
      ],
    }
    @fs.mkdir(dir, recursive=true, allow_existing=true)
    @fs.write_text(operator_file_path(dir), snapshot.to_json().stringify())
    // Without migrations the old version is rejected and backed up.
    match load_operator_store(Some(dir)) {
      Ok(_) => abort("expected unsupported schema rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
    assert_true(@fs.exists("\{operator_file_path(dir)}.corrupt"))
    // Restore the old file and load through the migration chain.
    @fs.write_text(operator_file_path(dir), snapshot.to_json().stringify())
    let migrations = [marker_migration("0.9", @shared.SCHEMA_VERSION, "m09")]
    let store = match load_operator_store(Some(dir), migrations~) {
      Ok(store) => store
      Err(error) => abort("migrated load failed: \{error.message}")
    }
    assert_eq(store.operator_count(), 1)
  })
}

///|
async test "worker registry loads old schema via registered migration" {
  with_worker_dir(async fn(dir) {
    let snapshot : @shared.WorkerSnapshot = {
      schema_version: "0.9",
      workers: [wk_sample("w-mig")],
    }
    @fs.write_text(worker_file_path(dir), snapshot.to_json().stringify())
    match load_workers(dir) {
      Ok(_) => abort("expected unsupported schema rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
    @fs.write_text(worker_file_path(dir), snapshot.to_json().stringify())
    let migrations = [marker_migration("0.9", @shared.SCHEMA_VERSION, "m09")]
    let workers = match load_workers(dir, migrations~) {
      Ok(workers) => workers
      Err(error) => abort("migrated worker load failed: \{error.message}")
    }
    assert_eq(workers.length(), 1)
    assert_eq(workers[0].id, "w-mig")
  })
}

///|
async test "run record loads old schema via registered migration" {
  with_run_temp_dir(async fn(dir) {
    let record = @shared.RunRecord::new("run-mig", "pipeline-a", 100L)
    mig_unwrap_result(save_run_record(dir, record))
    let path = run_record_path(dir, "run-mig")
    let text = @fs.read_text(path) catch { _ => abort("read run record") }
    @fs.write_text(path, downgrade_schema(text, "0.9"))
    match load_run_record(dir, "run-mig") {
      Ok(_) => abort("expected unsupported schema rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
    let migrations = [marker_migration("0.9", @shared.SCHEMA_VERSION, "m09")]
    let loaded = match load_run_record(dir, "run-mig", migrations~) {
      Ok(record) => record
      Err(error) => abort("migrated run load failed: \{error.message}")
    }
    assert_eq(loaded.id, "run-mig")
  })
}

///|
fn mig_unwrap_result(result : Result[Unit, @shared.OpforgeError]) -> Unit {
  match result {
    Ok(_) => ()
    Err(error) => abort("unexpected error: \{error.message}")
  }
}

///|
async test "pipeline loads old schema via registered migration" {
  with_run_temp_dir(async fn(dir) {
    let pipeline = @shared.PipelineDefinition::linear("mig-pipeline", "Mig", [
      @shared.StepSpec::new("s", @shared.OperatorRef::new("text.length")),
    ])
    mig_unwrap_result(save_pipeline(dir, pipeline))
    let path = pipeline_file_path(dir, "mig-pipeline")
    let text = @fs.read_text(path) catch { _ => abort("read pipeline") }
    @fs.write_text(path, downgrade_schema(text, "0.9"))
    match load_pipeline_by_id(dir, "mig-pipeline") {
      Ok(_) => abort("expected unsupported schema rejection")
      Err(error) => assert_true(error.message.contains("schema_version"))
    }
    let migrations = [marker_migration("0.9", @shared.SCHEMA_VERSION, "m09")]
    let loaded = match load_pipeline_by_id(dir, "mig-pipeline", migrations~) {
      Ok(pipeline) => pipeline
      Err(error) => abort("migrated pipeline load failed: \{error.message}")
    }
    assert_eq(loaded.id, "mig-pipeline")
  })
}
