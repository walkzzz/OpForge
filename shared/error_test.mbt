///|
test "ApiErrorEnvelope JSON shape" {
  let envelope = @shared.ApiErrorEnvelope::from_parts(
    "NOT_FOUND", "route not found: /api/v1/unknown",
  )
  assert_eq(
    envelope.to_json().stringify(),
    "{\"error\":{\"code\":\"NOT_FOUND\",\"message\":\"route not found: /api/v1/unknown\"}}",
  )
}

///|
test "ApiErrorEnvelope JSON roundtrip" {
  let envelope = @shared.ApiErrorEnvelope::new(
    @shared.ApiError::new("FRONTEND_NOT_BUILT", "frontend bundle missing"),
  )
  let parsed : @shared.ApiErrorEnvelope = @json.from_json(
    @json.parse(envelope.to_json().stringify()),
  )
  assert_eq(parsed, envelope)
  assert_eq(parsed.error.code, "FRONTEND_NOT_BUILT")
  assert_eq(parsed.error.message, "frontend bundle missing")
}
