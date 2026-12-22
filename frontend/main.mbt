///|
fn main {
  @rabbita.new(() => {
    let (model, emit) = @rabbita.create_state_with_init(
      init=emit => {
        let init = @console.initial_update()
        (init.model, commands_for_effects(init.effects, emit))
      },
      update=(model, msg, emit) => {
        let step = @console.update(model, msg)
        let cmd = @rabbita.batch([
          commands_for_effects(step.effects, emit),
          scroll_for_message(msg),
        ])
        (step.model, cmd)
      },
    )
    model.view(model => view(model, emit))
  }).mount("app")
}
