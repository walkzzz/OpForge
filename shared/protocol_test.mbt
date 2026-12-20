///|
test "ErrorCode canonical strings and JSON roundtrip" {
  let codes : Array[(@shared.ErrorCode, String)] = [
    (@shared.ErrorCode::ValidationError, "VALIDATION_ERROR"),
    (@shared.ErrorCode::InvalidJson, "INVALID_JSON"),
    (@shared.ErrorCode::NotFound, "NOT_FOUND"),
    (@shared.ErrorCode::MethodNotAllowed, "METHOD_NOT_ALLOWED"),
    (@shared.ErrorCode::Conflict, "CONFLICT"),
    (@shared.ErrorCode::PayloadTooLarge, "PAYLOAD_TOO_LARGE"),
    (@shared.ErrorCode::UnsupportedMediaType, "UNSUPPORTED_MEDIA_TYPE"),
    (@shared.ErrorCode::UnprocessableEntity, "UNPROCESSABLE_ENTITY"),
    (@shared.ErrorCode::ExecutionFailed, "EXECUTION_FAILED"),
    (@shared.ErrorCode::Timeout, "TIMEOUT"),
    (@shared.ErrorCode::Cancelled, "CANCELLED"),
    (@shared.ErrorCode::InternalError, "INTERNAL_ERROR"),
  ]
  for entry in codes {
    let (code, text) = entry
    assert_eq(code.as_code(), text)
    assert_eq(@shared.ErrorCode::from_code(text), Some(code))
    let json = code.to_json()
    assert_eq(json.stringify(), "\"\{text}\"")
    let parsed : @shared.ErrorCode = @json.from_json(json)
    assert_eq(parsed, code)
  }
  assert_eq(@shared.ErrorCode::from_code("UNKNOWN"), None)
  let bad : @shared.ErrorCode? = Some(
    @json.from_json(@json.parse("\"UNKNOWN\"")),
  ) catch {
    _ => None
  }
  assert_eq(bad, None)
  let bad_message = try {
    let _ : @shared.ErrorCode = @json.from_json(@json.parse("\"UNKNOWN\""))
    ""
  } catch {
    err => err.to_string()
  }
  assert_true(bad_message.contains("unknown error code"))
  let wrong_type : @shared.ErrorCode? = Some(
    @json.from_json(@json.parse("123")),
  ) catch {
    _ => None
  }
  assert_eq(wrong_type, None)
  let wrong_type_message = try {
    let _ : @shared.ErrorCode = @json.from_json(@json.parse("123"))
    ""
  } catch {
    err => err.to_string()
  }
  assert_true(wrong_type_message.contains("error code must be a JSON string"))
}

///|
test "OpforgeError constructors and JSON shape" {
  assert_eq(
    @shared.OpforgeError::new(@shared.ErrorCode::NotFound, "missing"),
    @shared.OpforgeError::not_found("missing"),
  )
  let error = @shared.OpforgeError::not_found("operator not found")
  assert_eq(error.code, @shared.ErrorCode::NotFound)
  assert_eq(
    error.to_json().stringify(),
    "{\"code\":\"NOT_FOUND\",\"message\":\"operator not found\"}",
  )
  let parsed : @shared.OpforgeError = @json.from_json(
    @json.parse(error.to_json().stringify()),
  )
  assert_eq(parsed, error)
  assert_eq(
    @shared.OpforgeError::validation("bad input").code,
    @shared.ErrorCode::ValidationError,
  )
  assert_eq(
    @shared.OpforgeError::conflict("already exists").code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    @shared.OpforgeError::execution_failed("failed").code,
    @shared.ErrorCode::ExecutionFailed,
  )
  assert_eq(
    @shared.OpforgeError::timeout("timed out").code,
    @shared.ErrorCode::Timeout,
  )
  assert_eq(
    @shared.OpforgeError::cancelled("cancelled").code,
    @shared.ErrorCode::Cancelled,
  )
  assert_eq(
    @shared.OpforgeError::internal("internal").code,
    @shared.ErrorCode::InternalError,
  )
}

///|
test "ApiResponse success and failure JSON shapes" {
  let success : @shared.ApiResponse[String] = @shared.ApiResponse::success(
    "hello",
  )
  let success_json = ToJson::to_json(success)
  assert_eq(success_json.stringify(), "{\"ok\":true,\"data\":\"hello\"}")
  let parsed_success : @shared.ApiResponse[String] = @json.from_json(
    success_json,
  )
  assert_eq(parsed_success, success)

  let failure : @shared.ApiResponse[String] = @shared.ApiResponse::failure(
    @shared.OpforgeError::validation("bad input"),
  )
  let failure_json = ToJson::to_json(failure)
  assert_eq(
    failure_json.stringify(),
    "{\"ok\":false,\"error\":{\"code\":\"VALIDATION_ERROR\",\"message\":\"bad input\"}}",
  )
  let parsed_failure : @shared.ApiResponse[String] = @json.from_json(
    failure_json,
  )
  assert_eq(parsed_failure, failure)
}

///|
test "ApiResponse rejects malformed payloads" {
  let missing : @shared.ApiResponse[Int32]? = Some(
    @json.from_json(@json.parse("{\"data\":1}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
  let bad_code : @shared.ApiResponse[Int32]? = Some(
    @json.from_json(
      @json.parse(
        "{\"ok\":false,\"error\":{\"code\":\"BOGUS\",\"message\":\"x\"}}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_eq(bad_code, None)
}
