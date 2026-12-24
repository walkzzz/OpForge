///|
async test "serial run stamps worker_id from options" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello")
    ignore(
      match
        register_worker(
          dir,
          @shared.WorkerDescriptor::new("local-1", "L1"),
          1000L,
        ) {
        Ok(worker) => worker
        Err(error) => abort("register worker failed: \{error.message}")
      },
    )
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-worker-serial",
      "Worker serial",
      [count_step("count", "raw_text", "stats")],
    )
    let plan = exec_plan(store, pipeline)
    let options : RunOptions = {
      ..RunOptions::new(),
      worker_id: Some("local-1"),
    }
    let record = match
      execute_pipeline_run(
        store, dir, pipeline, plan, "run-worker-serial", options,
      ) {
      Ok(record) => record
      Err(error) => abort("execute failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.worker_id, Some("local-1"))
    let reloaded = match load_run_record(dir, "run-worker-serial") {
      Ok(record) => record
      Err(error) => abort("reload failed: \{error.message}")
    }
    assert_eq(reloaded.worker_id, Some("local-1"))
  })
}

///|
async test "parallel run stamps worker_id from options" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-worker-par",
      "Worker parallel",
      [count_step("count", "raw_text", "stats")],
    )
    let plan = exec_plan(store, pipeline)
    let options : RunOptions = {
      ..RunOptions::new(),
      worker_id: Some("local-2"),
      max_parallel_steps: 2,
    }
    let record = match
      execute_pipeline_run(
        store, dir, pipeline, plan, "run-worker-par", options,
      ) {
      Ok(record) => record
      Err(error) => abort("execute failed: \{error.message}")
    }
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.worker_id, Some("local-2"))
  })
}

///|
async test "default run keeps worker_id unset" {
  with_exec_dir(async fn(dir) {
    let store = exec_store(dir)
    write_external_input(dir, "raw_text", "hello")
    let pipeline = @shared.PipelineDefinition::linear(
      "pipeline-worker-none",
      "Worker none",
      [count_step("count", "raw_text", "stats")],
    )
    let plan = exec_plan(store, pipeline)
    let record = match
      execute_pipeline_run(
        store,
        dir,
        pipeline,
        plan,
        "run-worker-none",
        RunOptions::new(),
      ) {
      Ok(record) => record
      Err(error) => abort("execute failed: \{error.message}")
    }
    assert_eq(record.worker_id, None)
  })
}
