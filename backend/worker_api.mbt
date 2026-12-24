///|
fn decode_worker_descriptor_from_text(
  text : String,
) -> Result[@shared.WorkerDescriptor, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.WorkerDescriptor? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(descriptor) => Ok(descriptor)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid worker descriptor",
        ),
      )
  }
}

///|
async fn handle_register_worker(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let descriptor = match decode_worker_descriptor_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match @runtime.register_worker(store.data_dir(), descriptor, @async.now()) {
    Err(error) => {
      backend_log(
        @shared.LogLevel::Warn,
        "worker register failed",
        None,
        None,
        Some(error.code.as_code()),
      )
      error_response(error)
    }
    Ok(worker) => {
      backend_log(
        @shared.LogLevel::Info,
        "worker registered '\{worker.id}'",
        None,
        None,
        None,
      )
      success_response(201, "Created", worker)
    }
  }
}

///|
async fn handle_list_workers(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.list_workers(store.data_dir(), @async.now()) {
    Err(error) => error_response(error)
    Ok(workers) => success_response(200, "OK", workers)
  }
}

///|
async fn handle_get_worker(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.get_worker(store.data_dir(), id, @async.now()) {
    Err(error) => error_response(error)
    Ok(worker) => success_response(200, "OK", worker)
  }
}

///|
async fn handle_heartbeat_worker(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.heartbeat_worker(store.data_dir(), id, @async.now()) {
    Err(error) => error_response(error)
    Ok(worker) => success_response(200, "OK", worker)
  }
}

///|
async fn handle_delete_worker(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.remove_worker(store.data_dir(), id) {
    Err(error) => error_response(error)
    Ok(_) => {
      backend_log(
        @shared.LogLevel::Info,
        "worker removed '\{id}'",
        None,
        None,
        None,
      )
      success_response(200, "OK", { "id": id })
    }
  }
}

///|
async fn handle_worker_route(
  route : Route,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    RegisterWorker =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_register_worker(store, body)
      }
    ListWorkers => handle_list_workers(store)
    GetWorker(id) => handle_get_worker(store, id)
    HeartbeatWorker(id) => handle_heartbeat_worker(store, id)
    DeleteWorker(id) => handle_delete_worker(store, id)
    _ => internal_error_response()
  }
}
