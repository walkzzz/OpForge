///|
fn request_health(emit : @cmd.Emit[Msg]) -> @cmd.Cmd {
  @rhttp.get("/api/v1/health").expect_json(result => {
    emit(
      HealthResult(
        match result {
          Ok(health) => Ok(health)
          Err(err) => Err("request failed: \{err}")
        },
      ),
    )
  })
}

///|
fn view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let content = match model {
    Loading => @html.p(status_message(model))
    Loaded(_) =>
      @html.div([
        @html.p(status_message(model), class="status"),
        @html.button(on_click=emit(CheckHealth), "Refresh"),
      ])
    Failed(_) =>
      @html.div([
        @html.p(status_message(model), class="error"),
        @html.button(on_click=emit(CheckHealth), "Retry"),
      ])
  }
  @html.div(class="app", [@html.h1("opforge"), content])
}

///|
fn main {
  @rabbita.new(() => {
    let (model, emit) = @rabbita.create_state_with_init(
      init=emit => (Loading, request_health(emit)),
      update=(model, msg, emit) => {
        let next = reduce(model, msg)
        let cmd = match msg {
          CheckHealth => request_health(emit)
          HealthResult(_) => @cmd.none
        }
        (next, cmd)
      },
    )
    model.view(model => view(model, emit))
  }).mount("app")
}
