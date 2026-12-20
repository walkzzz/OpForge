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
  let server = @http.Server(addr) catch {
    err => {
      eprintln("opforge backend: failed to listen on \{addr_text}: \{err}")
      @env.exit(EXIT_FAILURE)
    }
  }
  println(listening_message(addr_text))
  server.run_forever((request, conn) => handle_request(request, conn))
}
