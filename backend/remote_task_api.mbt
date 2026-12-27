///|
fn decode_remote_task_request_from_text(
  text : String,
) -> Result[@shared.RemoteTaskRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.RemoteTaskRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid remote task request",
        ),
      )
  }
}

///|
fn decode_remote_task_completion_from_text(
  text : String,
) -> Result[@shared.RemoteTaskCompletion, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.RemoteTaskCompletion? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(completion) => Ok(completion)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid remote task completion",
        ),
      )
  }
}

///|
fn decode_remote_task_failure_from_text(
  text : String,
) -> Result[@shared.RemoteTaskFailure, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.RemoteTaskFailure? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(failure) => Ok(failure)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid remote task failure",
        ),
      )
  }
}

///|
fn decode_remote_task_renewal_from_text(
  text : String,
) -> Result[@shared.RemoteTaskRenewal, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.RemoteTaskRenewal? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(renewal) => Ok(renewal)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid remote task renewal",
        ),
      )
  }
}

///|
fn decode_remote_task_cancel_from_text(
  text : String,
) -> Result[@shared.RemoteTaskCancelRequest, @shared.OpforgeError] {
  let json = match parse_request_json(text) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let parsed : @shared.RemoteTaskCancelRequest? = Some(@json.from_json(json)) catch {
    _ => None
  }
  match parsed {
    Some(request) => Ok(request)
    None =>
      Err(
        @shared.OpforgeError::validation(
          "request body is not a valid remote task cancellation",
        ),
      )
  }
}

///|
async fn handle_create_remote_task(
  store : @runtime.FileOperatorStore,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_remote_task_request_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match @runtime.create_remote_task(store.data_dir(), request, @async.now()) {
    Err(error) => {
      backend_log(
        @shared.LogLevel::Warn,
        "remote task dispatch failed",
        None,
        None,
        Some(error.code.as_code()),
      )
      error_response(error)
    }
    Ok(task) => {
      backend_log(
        @shared.LogLevel::Info,
        "remote task '\{task.id}' dispatched to '\{task.worker_id}'",
        None,
        None,
        None,
      )
      success_response(201, "Created", task)
    }
  }
}

///|
async fn handle_list_remote_tasks(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.list_remote_tasks(store.data_dir()) {
    Err(error) => error_response(error)
    Ok(tasks) => success_response(200, "OK", tasks)
  }
}

///|
async fn handle_get_remote_task(
  store : @runtime.FileOperatorStore,
  id : String,
) -> HttpResponseSpec {
  match @runtime.get_remote_task(store.data_dir(), id) {
    Err(error) => error_response(error)
    Ok(task) => success_response(200, "OK", task)
  }
}

///|
async fn handle_claim_worker_task(
  store : @runtime.FileOperatorStore,
  worker_id : String,
) -> HttpResponseSpec {
  match @runtime.claim_remote_task(store.data_dir(), worker_id, @async.now()) {
    Err(error) => error_response(error)
    Ok(task) => {
      backend_log(
        @shared.LogLevel::Info,
        "remote task '\{task.id}' claimed by '\{worker_id}'",
        None,
        None,
        None,
      )
      success_response(200, "OK", task)
    }
  }
}

///|
async fn handle_complete_remote_task(
  store : @runtime.FileOperatorStore,
  id : String,
  body : String,
) -> HttpResponseSpec {
  let completion = match decode_remote_task_completion_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match
    @runtime.complete_remote_task(
      store.data_dir(),
      id,
      completion,
      @async.now(),
    ) {
    Err(error) => error_response(error)
    Ok(task) => success_response(200, "OK", task)
  }
}

///|
async fn handle_fail_remote_task(
  store : @runtime.FileOperatorStore,
  id : String,
  body : String,
) -> HttpResponseSpec {
  let failure = match decode_remote_task_failure_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match @runtime.fail_remote_task(store.data_dir(), id, failure, @async.now()) {
    Err(error) => error_response(error)
    Ok(task) => success_response(200, "OK", task)
  }
}

///|
async fn handle_reclaim_remote_tasks(
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match @runtime.reclaim_expired_remote_tasks(store.data_dir(), @async.now()) {
    Err(error) => error_response(error)
    Ok(result) => success_response(200, "OK", result)
  }
}

///|
async fn handle_renew_remote_task(
  store : @runtime.FileOperatorStore,
  id : String,
  body : String,
) -> HttpResponseSpec {
  let renewal = match decode_remote_task_renewal_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match
    @runtime.renew_remote_task(store.data_dir(), id, renewal, @async.now()) {
    Err(error) => error_response(error)
    Ok(task) => success_response(200, "OK", task)
  }
}

///|
async fn handle_cancel_remote_task(
  store : @runtime.FileOperatorStore,
  id : String,
  body : String,
) -> HttpResponseSpec {
  let request = match decode_remote_task_cancel_from_text(body) {
    Err(error) => return error_response(error)
    Ok(value) => value
  }
  match
    @runtime.cancel_remote_task(store.data_dir(), id, request, @async.now()) {
    Err(error) => error_response(error)
    Ok(task) => success_response(200, "OK", task)
  }
}

///|
async fn handle_remote_task_route(
  route : Route,
  conn : @http.ServerConnection,
  store : @runtime.FileOperatorStore,
) -> HttpResponseSpec {
  match route {
    CreateRemoteTask =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_create_remote_task(store, body)
      }
    ListRemoteTasks => handle_list_remote_tasks(store)
    GetRemoteTask(id) => handle_get_remote_task(store, id)
    ClaimWorkerTask(worker_id) => handle_claim_worker_task(store, worker_id)
    CompleteRemoteTask(id) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_complete_remote_task(store, id, body)
      }
    FailRemoteTask(id) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_fail_remote_task(store, id, body)
      }
    ReclaimRemoteTasks => handle_reclaim_remote_tasks(store)
    RenewRemoteTask(id) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_renew_remote_task(store, id, body)
      }
    CancelRemoteTask(id) =>
      match read_request_body(conn) {
        Err(error) => error_response(error)
        Ok(body) => handle_cancel_remote_task(store, id, body)
      }
    _ => internal_error_response()
  }
}
