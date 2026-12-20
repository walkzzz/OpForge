///|
/// Machine-readable error payload exposed by the HTTP API.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ApiError {
  code : String
  message : String
}

///|
pub extend ApiError with Eq::{not_equal, equal}

///|
pub extend ApiError with Debug::{to_repr}

///|
pub extend ApiError with ToJson::{to_json}

///|
pub extend ApiError with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Error response envelope: `{ "error": { "code": "...", "message": "..." } }`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ApiErrorEnvelope {
  error : ApiError
}

///|
pub extend ApiErrorEnvelope with Eq::{not_equal, equal}

///|
pub extend ApiErrorEnvelope with Debug::{to_repr}

///|
pub extend ApiErrorEnvelope with ToJson::{to_json}

///|
pub extend ApiErrorEnvelope with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ApiError::new(code : String, message : String) -> ApiError {
  { code, message, }
}

///|
pub fn ApiErrorEnvelope::new(error : ApiError) -> ApiErrorEnvelope {
  { error, }
}

///|
pub fn ApiErrorEnvelope::from_parts(
  code : String,
  message : String,
) -> ApiErrorEnvelope {
  { error: ApiError::new(code, message), }
}

///|
/// Canonical error codes for the opforge protocol.
#derive(Eq, Debug)
pub(all) enum ErrorCode {
  ValidationError
  InvalidJson
  NotFound
  MethodNotAllowed
  Conflict
  PayloadTooLarge
  UnsupportedMediaType
  UnprocessableEntity
  ExecutionFailed
  Timeout
  Cancelled
  InternalError
}

///|
pub extend ErrorCode with Eq::{not_equal, equal}

///|
pub extend ErrorCode with Debug::{to_repr}

///|
/// Canonical uppercase wire representation of an error code.
pub fn ErrorCode::as_code(self : ErrorCode) -> String {
  match self {
    ValidationError => "VALIDATION_ERROR"
    InvalidJson => "INVALID_JSON"
    NotFound => "NOT_FOUND"
    MethodNotAllowed => "METHOD_NOT_ALLOWED"
    Conflict => "CONFLICT"
    PayloadTooLarge => "PAYLOAD_TOO_LARGE"
    UnsupportedMediaType => "UNSUPPORTED_MEDIA_TYPE"
    UnprocessableEntity => "UNPROCESSABLE_ENTITY"
    ExecutionFailed => "EXECUTION_FAILED"
    Timeout => "TIMEOUT"
    Cancelled => "CANCELLED"
    InternalError => "INTERNAL_ERROR"
  }
}

///|
pub fn ErrorCode::from_code(text : String) -> ErrorCode? {
  match text {
    "VALIDATION_ERROR" => Some(ValidationError)
    "INVALID_JSON" => Some(InvalidJson)
    "NOT_FOUND" => Some(NotFound)
    "METHOD_NOT_ALLOWED" => Some(MethodNotAllowed)
    "CONFLICT" => Some(Conflict)
    "PAYLOAD_TOO_LARGE" => Some(PayloadTooLarge)
    "UNSUPPORTED_MEDIA_TYPE" => Some(UnsupportedMediaType)
    "UNPROCESSABLE_ENTITY" => Some(UnprocessableEntity)
    "EXECUTION_FAILED" => Some(ExecutionFailed)
    "TIMEOUT" => Some(Timeout)
    "CANCELLED" => Some(Cancelled)
    "INTERNAL_ERROR" => Some(InternalError)
    _ => None
  }
}

///|
pub impl ToJson for ErrorCode with fn to_json(self : ErrorCode) -> Json {
  Json::string(self.as_code())
}

///|
pub extend ErrorCode with ToJson::{to_json}

///|
pub impl @moonbitlang/core/json.FromJson for ErrorCode with fn from_json(
  json : Json,
  path : @moonbitlang/core/json.DecodeContext,
) -> ErrorCode raise @moonbitlang/core/json.JsonDecodeError {
  match json {
    String(text) =>
      match ErrorCode::from_code(text) {
        Some(code) => code
        None => raise path.error("unknown error code: \{text}")
      }
    _ => raise path.error("error code must be a JSON string")
  }
}

///|
/// Unified protocol error: canonical code plus human-readable message.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OpforgeError {
  code : ErrorCode
  message : String
}

///|
pub extend OpforgeError with Eq::{not_equal, equal}

///|
pub extend OpforgeError with Debug::{to_repr}

///|
pub extend OpforgeError with ToJson::{to_json}

///|
pub extend OpforgeError with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OpforgeError::new(code : ErrorCode, message : String) -> OpforgeError {
  { code, message, }
}

///|
pub fn OpforgeError::validation(message : String) -> OpforgeError {
  { code: ValidationError, message, }
}

///|
pub fn OpforgeError::invalid_json(message : String) -> OpforgeError {
  { code: InvalidJson, message, }
}

///|
pub fn OpforgeError::method_not_allowed(message : String) -> OpforgeError {
  { code: MethodNotAllowed, message, }
}

///|
pub fn OpforgeError::payload_too_large(message : String) -> OpforgeError {
  { code: PayloadTooLarge, message, }
}

///|
pub fn OpforgeError::unsupported_media_type(message : String) -> OpforgeError {
  { code: UnsupportedMediaType, message, }
}

///|
pub fn OpforgeError::unprocessable_entity(message : String) -> OpforgeError {
  { code: UnprocessableEntity, message, }
}

///|
pub fn OpforgeError::not_found(message : String) -> OpforgeError {
  { code: NotFound, message, }
}

///|
pub fn OpforgeError::conflict(message : String) -> OpforgeError {
  { code: Conflict, message, }
}

///|
pub fn OpforgeError::execution_failed(message : String) -> OpforgeError {
  { code: ExecutionFailed, message, }
}

///|
pub fn OpforgeError::timeout(message : String) -> OpforgeError {
  { code: Timeout, message, }
}

///|
pub fn OpforgeError::cancelled(message : String) -> OpforgeError {
  { code: Cancelled, message, }
}

///|
pub fn OpforgeError::internal(message : String) -> OpforgeError {
  { code: InternalError, message, }
}

///|
/// Unified API response wrapper. Optional `data` / `error` fields are omitted
/// from JSON when `None` by derived encoding.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ApiResponse[T] {
  ok : Bool
  data : T?
  error : OpforgeError?
}

///|
pub fn[T] ApiResponse::success(data : T) -> ApiResponse[T] {
  { ok: true, data: Some(data), error: None, }
}

///|
pub fn[T] ApiResponse::failure(error : OpforgeError) -> ApiResponse[T] {
  { ok: false, data: None, error: Some(error), }
}
