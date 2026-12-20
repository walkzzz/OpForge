///|
test "initial state is loading" {
  let model : Model = Loading
  assert_eq(status_message(model), "Checking service health...")
}

///|
test "successful health result loads data" {
  let health = @shared.HealthResponse::ok()
  let next = reduce(Loading, HealthResult(Ok(health)))
  assert_true(next is Loaded(value) && value == health)
  assert_true(status_message(next).contains("Version: \{health.version}"))
}

///|
test "failed health result shows error" {
  let next = reduce(Loading, HealthResult(Err("offline")))
  assert_true(next is Failed(message) && message == "offline")
  assert_true(
    status_message(next).contains("Failed to check service health: offline"),
  )
}

///|
test "check health resets to loading" {
  let failed = Failed("boom")
  assert_true(reduce(failed, CheckHealth) is Loading)
}
