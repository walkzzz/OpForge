///|
/// UI state for the health check page.
#derive(Eq, Debug)
pub enum Model {
  Loading
  Loaded(@shared.HealthResponse)
  Failed(String)
}

///|
/// Messages handled by the page state.
pub enum Msg {
  CheckHealth
  HealthResult(Result[@shared.HealthResponse, String])
}

///|
/// Pure state transition for the page.
pub fn reduce(_model : Model, msg : Msg) -> Model {
  match msg {
    CheckHealth => Loading
    HealthResult(Ok(health)) => Loaded(health)
    HealthResult(Err(message)) => Failed(message)
  }
}

///|
/// Human-readable label for the current state (used in view and tests).
pub fn status_message(model : Model) -> String {
  match model {
    Loading => "Checking service health..."
    Loaded(health) =>
      "Status: \{health.status} | Service: \{health.service} | Version: \{health.version}"
    Failed(message) => "Failed to check service health: \{message}"
  }
}
