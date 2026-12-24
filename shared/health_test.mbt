///|
test "HealthResponse JSON roundtrip" {
  let health = @shared.HealthResponse::ok()
  let json = health.to_json()
  assert_eq(
    json.stringify(),
    "{\"status\":\"ok\",\"service\":\"opforge\",\"version\":\"0.1.10\"}",
  )
  let parsed : @shared.HealthResponse = @json.from_json(
    @json.parse(json.stringify()),
  )
  assert_eq(parsed, health)
}

///|
test "HealthResponse missing required field fails" {
  let parsed : @shared.HealthResponse? = Some(
    @json.from_json(@json.parse("{\"status\":\"ok\",\"service\":\"opforge\"}")),
  ) catch {
    _ => None
  }
  assert_eq(parsed, None)
}

///|
test "HealthResponse wrong field type fails" {
  let parsed : @shared.HealthResponse? = Some(
    @json.from_json(
      @json.parse(
        "{\"status\":1,\"service\":\"opforge\",\"version\":\"0.1.1\"}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_eq(parsed, None)
}
