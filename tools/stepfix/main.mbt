///|
/// Test fixture process for parallel execution tests. Not a product operator.
/// Usage: stepfix <start_marker> <out_file> [options]
///   --peer <path>       wait until the peer marker file exists
///   --wait-ms <n>       peer wait budget in ms (default 8000; exit 3 on timeout)
///   --sleep-ms <n>      sleep before writing the output
///   --exit <n>          final exit code (default 0)
///   --fail-once <path>  if path is missing: create it and exit 1; else continue
///   --end <path>        write the end timestamp marker on completion
priv struct FixOptions {
  start_marker : String
  out_file : String
  mut peer : String?
  mut wait_ms : Int32
  mut sleep_ms : Int32
  mut exit_code : Int32
  mut fail_once : String?
  mut end_marker : String?
}

///|
fn default_options(start_marker : String, out_file : String) -> FixOptions {
  {
    start_marker,
    out_file,
    peer: None,
    wait_ms: 8000,
    sleep_ms: 0,
    exit_code: 0,
    fail_once: None,
    end_marker: None,
  }
}

///|
fn parse_int_arg(value : String) -> Int32 {
  @string.parse_int(value) catch {
    _ => 0
  }
}

///|
fn apply_option(options : FixOptions, flag : String, value : String) -> Unit {
  match flag {
    "--peer" => options.peer = Some(value)
    "--wait-ms" => options.wait_ms = parse_int_arg(value)
    "--sleep-ms" => options.sleep_ms = parse_int_arg(value)
    "--exit" => options.exit_code = parse_int_arg(value)
    "--fail-once" => options.fail_once = Some(value)
    "--end" => options.end_marker = Some(value)
    _ => ()
  }
}

///|
fn parse_options(args : Array[String]) -> FixOptions? {
  if args.length() < 3 {
    return None
  }
  let options = default_options(args[1], args[2])
  let mut index = 3
  while index + 1 < args.length() {
    apply_option(options, args[index], args[index + 1])
    index += 2
  }
  Some(options)
}

///|
async fn write_marker(path : String, content : String) -> Unit {
  @fs.write_text(path, content) catch {
    _ => ()
  }
}

///|
async fn wait_for_peer(peer : String, wait_ms : Int32) -> Bool {
  let started = @async.now()
  while true {
    let exists = @fs.exists(peer) catch { _ => false }
    if exists {
      return true
    }
    if @async.now() - started >= wait_ms.to_int64() {
      return false
    }
    @async.sleep(20)
  }
  false
}

///|
async fn fail_once_requested(path : String) -> Bool {
  let exists = @fs.exists(path) catch { _ => false }
  if exists {
    false
  } else {
    write_marker(path, "failed-once\n")
    true
  }
}

///|
async fn run_fixture(options : FixOptions) -> Int32 {
  write_marker(options.start_marker, "\{@async.now()}\n")
  match options.fail_once {
    Some(path) => if fail_once_requested(path) { return 1 }
    None => ()
  }
  match options.peer {
    Some(peer) => if !wait_for_peer(peer, options.wait_ms) { return 3 }
    None => ()
  }
  if options.sleep_ms > 0 {
    @async.sleep(options.sleep_ms)
  }
  write_marker(options.out_file, "ok\n")
  match options.end_marker {
    Some(path) => write_marker(path, "\{@async.now()}\n")
    None => ()
  }
  options.exit_code
}

///|
async fn main {
  let options = match parse_options(@env.args()) {
    Some(options) => options
    None => @env.exit(2)
  }
  let code = run_fixture(options)
  if code != 0 {
    @env.exit(code)
  }
}
