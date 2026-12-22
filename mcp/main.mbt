///|
async fn main {
  let action = parse_mcp_args(@env.args()[1:].to_owned())
  match action {
    McpServe(data_dir_arg) => {
      let data_dir = match data_dir_arg {
        Some(dir) => dir
        None => @runtime.resolve_data_dir()
      }
      let store = match @runtime.load_operator_store(Some(data_dir)) {
        Ok(store) => store
        Err(error) => {
          eprintln(
            "opforge mcp: operator store unavailable (\{error.message}); starting with empty store",
          )
          @runtime.FileOperatorStore::empty(data_dir)
        }
      }
      match @runtime.seed_example_operators(store) {
        Err(error) => eprintln("opforge mcp: seed failed: \{error.message}")
        Ok(count) =>
          if count > 0 {
            eprintln("opforge mcp: seeded \{count} example operator(s)")
          }
      }
      serve_stdio(store)
    }
    McpHelp => println(mcp_help_text())
    McpVersion => println(mcp_version_text())
    McpFail(message) => {
      eprintln("opforge mcp: \{message}")
      eprintln(mcp_help_text())
      @env.exit(1)
    }
  }
}
