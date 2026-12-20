///|
/// Health check response shared by backend, frontend and CLI.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct HealthResponse {
  status : String
  service : String
  version : String
}

///|
pub extend HealthResponse with Eq::{not_equal, equal}

///|
pub extend HealthResponse with Debug::{to_repr}

///|
pub extend HealthResponse with ToJson::{to_json}

///|
pub extend HealthResponse with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Canonical healthy response for the current version.
pub fn HealthResponse::ok() -> HealthResponse {
  { status: "ok", service: "opforge", version: OPFORGE_VERSION, }
}
