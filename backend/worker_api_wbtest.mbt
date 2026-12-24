///|
fn worker_api_descriptor(id : String) -> @shared.WorkerDescriptor {
  @shared.WorkerDescriptor::new(id, "Worker \{id}")
}

///|
fn parse_worker_payload(
  text : String,
) -> @shared.ApiResponse[@shared.WorkerDescriptor] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_worker_list_payload(
  text : String,
) -> @shared.ApiResponse[Array[@shared.WorkerDescriptor]] raise {
  @json.from_json(@json.parse(text))
}

///|
fn worker_api_error_code(text : String) -> @shared.ErrorCode raise {
  let response : @shared.ApiResponse[String] = @json.from_json(
    @json.parse(text),
  )
  match response.error {
    Some(error) => error.code
    None => abort("missing error payload")
  }
}

///|
async test "worker API full lifecycle" {
  let dir = @fs.tmpdir(prefix="opforge-worker-api-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  with_run_api_server(store, async fn(base) {
    // Register.
    let (reg_header, reg_body) = @http.post_text(
      "\{base}/api/v1/workers",
      worker_api_descriptor("local-1").to_json().stringify(),
    )
    assert_eq(reg_header.code, 201)
    let registered = parse_worker_payload(reg_body.text())
    assert_true(registered.ok)
    match registered.data {
      Some(worker) => {
        assert_eq(worker.id, "local-1")
        assert_eq(worker.status, @shared.WorkerStatus::Active)
        assert_true(worker.registered_at > 0L)
      }
      None => abort("missing worker data")
    }
    // Duplicate conflicts.
    let (dup_header, dup_body) = @http.post_text(
      "\{base}/api/v1/workers",
      worker_api_descriptor("local-1").to_json().stringify(),
    )
    assert_eq(dup_header.code, 409)
    assert_eq(
      worker_api_error_code(dup_body.text()),
      @shared.ErrorCode::Conflict,
    )
    // Invalid descriptor.
    let (bad_header, bad_body) = @http.post_text(
      "\{base}/api/v1/workers",
      { ..worker_api_descriptor("bad"), name: "", }.to_json().stringify(),
    )
    assert_eq(bad_header.code, 400)
    assert_eq(
      worker_api_error_code(bad_body.text()),
      @shared.ErrorCode::ValidationError,
    )
    // List and get.
    let (list_header, list_body) = @http.get("\{base}/api/v1/workers")
    assert_eq(list_header.code, 200)
    let listed = parse_worker_list_payload(list_body.text())
    match listed.data {
      Some(workers) => assert_eq(workers.length(), 1)
      None => abort("missing worker list")
    }
    let (get_header, _) = @http.get("\{base}/api/v1/workers/local-1")
    assert_eq(get_header.code, 200)
    let (ghost_header, ghost_body) = @http.get("\{base}/api/v1/workers/ghost")
    assert_eq(ghost_header.code, 404)
    assert_eq(
      worker_api_error_code(ghost_body.text()),
      @shared.ErrorCode::NotFound,
    )
    // Heartbeat.
    let (hb_header, _) = @http.post_text(
      "\{base}/api/v1/workers/local-1/heartbeat",
      "",
    )
    assert_eq(hb_header.code, 200)
    let (hb_ghost_header, _) = @http.post_text(
      "\{base}/api/v1/workers/ghost/heartbeat",
      "",
    )
    assert_eq(hb_ghost_header.code, 404)
    // Delete.
    let (del_header, _) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/workers/local-1",
      "",
    )
    assert_eq(del_header.code, 200)
    let (del_ghost_header, _) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/workers/local-1",
      "",
    )
    assert_eq(del_ghost_header.code, 404)
    let (after_header, _) = @http.get("\{base}/api/v1/workers/local-1")
    assert_eq(after_header.code, 404)
  })
}

///|
async test "run admission rejects unknown and offline workers, stamps active" {
  let dir = @fs.tmpdir(prefix="opforge-worker-admit-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  let store = run_api_store(dir)
  run_api_write_input(dir, "raw_text", "hello")
  let pipeline = run_api_count_pipeline("pipeline-worker-admit")
  with_run_api_server(store, async fn(base) {
    // Unknown worker -> 404.
    let unknown_req : @shared.RunRequest = {
      ..@shared.RunRequest::new(),
      pipeline: Some(pipeline),
      worker_id: Some("ghost"),
    }
    let (unknown_header, unknown_body) = @http.post_text(
      "\{base}/api/v1/runs",
      unknown_req.to_json().stringify(),
    )
    assert_eq(unknown_header.code, 404)
    assert_eq(
      worker_api_error_code(unknown_body.text()),
      @shared.ErrorCode::NotFound,
    )
    // Active worker -> success with stamped worker_id.
    let (reg_header, _) = @http.post_text(
      "\{base}/api/v1/workers",
      worker_api_descriptor("local-1").to_json().stringify(),
    )
    assert_eq(reg_header.code, 201)
    let active_req : @shared.RunRequest = {
      ..@shared.RunRequest::new(),
      pipeline: Some(pipeline),
      run_id: Some("run-admit-active"),
      worker_id: Some("local-1"),
    }
    let (active_header, active_body) = @http.post_text(
      "\{base}/api/v1/runs",
      active_req.to_json().stringify(),
    )
    assert_eq(active_header.code, 200)
    let record = run_payload_data(parse_run_payload(active_body.text()))
    assert_eq(record.status, @shared.RunStatus::Succeeded)
    assert_eq(record.worker_id, Some("local-1"))
    // Short-timeout worker goes offline -> 409.
    let short : @shared.WorkerDescriptor = {
      ..worker_api_descriptor("local-short"),
      heartbeat_timeout_ms: 1,
    }
    let (short_header, _) = @http.post_text(
      "\{base}/api/v1/workers",
      short.to_json().stringify(),
    )
    assert_eq(short_header.code, 201)
    @async.sleep(50)
    let offline_req : @shared.RunRequest = {
      ..@shared.RunRequest::new(),
      pipeline: Some(pipeline),
      worker_id: Some("local-short"),
    }
    let (offline_header, offline_body) = @http.post_text(
      "\{base}/api/v1/runs",
      offline_req.to_json().stringify(),
    )
    assert_eq(offline_header.code, 409)
    assert_eq(
      worker_api_error_code(offline_body.text()),
      @shared.ErrorCode::Conflict,
    )
  })
}
