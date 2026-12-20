///|
async fn main {
  let addr_text = resolve_addr_text()
  let addr = match parse_listen_addr(addr_text) {
    Some(addr) => addr
    None => {
      eprintln(invalid_addr_message(addr_text))
      @env.exit(EXIT_FAILURE)
    }
  }
  let store = match @runtime.load_operator_store(None) {
    Ok(store) => store
    Err(error) => {
      eprintln(
        "opforge backend: operator store unavailable (\{error.message}); starting with empty store",
      )
      @runtime.FileOperatorStore::empty(@runtime.resolve_data_dir())
    }
  }
  match @runtime.seed_example_operators(store) {
    Err(error) => eprintln("opforge backend: seed failed: \{error.message}")
    Ok(count) =>
      if count > 0 {
        println("opforge backend: seeded \{count} example operator(s)")
      }
  }
  let server = @http.Server(addr) catch {
    err => {
      eprintln("opforge backend: failed to listen on \{addr_text}: \{err}")
      @env.exit(EXIT_FAILURE)
    }
  }
  println(listening_message(addr_text))
  server.run_forever((request, conn) => handle_request(request, conn, store))
}
