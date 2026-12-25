///|
/// Paginated result of listing operators from the registry.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorListResult {
  items : Array[OperatorDescriptor]
  total : Int32
  page : Int32
  page_size : Int32
}

///|
pub extend OperatorListResult with Eq::{not_equal, equal}

///|
pub extend OperatorListResult with Debug::{to_repr}

///|
pub extend OperatorListResult with ToJson::{to_json}

///|
pub extend OperatorListResult with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OperatorListResult::new(
  items : Array[OperatorDescriptor],
  total : Int32,
  page : Int32,
  page_size : Int32,
) -> OperatorListResult {
  { items, total, page, page_size, }
}

///|
/// Persisted snapshot of the operator registry.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorSnapshot {
  schema_version : String
  operators : Array[OperatorDescriptor]
}

///|
pub extend OperatorSnapshot with Eq::{not_equal, equal}

///|
pub extend OperatorSnapshot with Debug::{to_repr}

///|
pub extend OperatorSnapshot with ToJson::{to_json}

///|
pub extend OperatorSnapshot with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OperatorSnapshot::new(
  operators : Array[OperatorDescriptor],
) -> OperatorSnapshot {
  { schema_version: SCHEMA_VERSION, operators, }
}

///|
/// Request body for `POST /api/v1/operators/batch`: register several operator
/// descriptors atomically.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorBatchRequest {
  operators : Array[OperatorDescriptor]
}

///|
pub extend OperatorBatchRequest with Eq::{not_equal, equal}

///|
pub extend OperatorBatchRequest with Debug::{to_repr}

///|
pub extend OperatorBatchRequest with ToJson::{to_json}

///|
pub extend OperatorBatchRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
pub fn OperatorBatchRequest::new(
  operators : Array[OperatorDescriptor],
) -> OperatorBatchRequest {
  { operators, }
}
