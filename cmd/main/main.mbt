///|
/// Minimal CLI command model for Sprint 1.
#derive(Eq, Debug)
pub enum CliCommand {
  Version
  Help
  Unknown(String)
}

///|
/// Result of executing the CLI without side effects, for testability.
#derive(Eq, Debug)
pub struct CliOutput {
  stdout : String
  stderr : String
  exit_code : Int32
}

///|
pub fn parse_args(args : Array[String]) -> CliCommand {
  match args {
    ["version"] => Version
    ["help"] | ["--help"] | ["-h"] => Help
    [] => Unknown("")
    [other, ..] => Unknown(other)
  }
}

///|
fn usage_text() -> String {
  "Usage: opforge <command>\n\nCommands:\n  version   Print version\n  help      Show this help"
}

///|
fn version_text() -> String {
  "opforge \{@shared.OPFORGE_VERSION}"
}

///|
pub fn run_cli(args : Array[String]) -> CliOutput {
  match parse_args(args) {
    Version => { stdout: version_text(), stderr: "", exit_code: 0, }
    Help => { stdout: usage_text(), stderr: "", exit_code: 0, }
    Unknown(other) => {
      let message = if other.is_empty() {
        "opforge: missing command"
      } else {
        "opforge: unknown command '\{other}'"
      }
      { stdout: "", stderr: "\{message}\n\{usage_text()}", exit_code: 2, }
    }
  }
}

///|
async fn main {
  let args = @env.args()
  let cli_args = args[1:].to_owned()
  let env_server = @env.get_env_var("OPFORGE_SERVER")
  let output : CliOutput = match parse_cli(cli_args, env_server) {
    CliParsed(parsed) => execute_cli(parsed)
    CliHelp(text) => { stdout: text, stderr: "", exit_code: 0, }
    CliVersion(text) => { stdout: text, stderr: "", exit_code: 0, }
    CliFailed(message) =>
      format_error_output(
        "ARGUMENT_ERROR",
        message,
        args_include_json(cli_args),
        2,
      )
  }
  if !output.stdout.is_empty() {
    println(output.stdout)
  }
  if !output.stderr.is_empty() {
    eprintln(output.stderr)
  }
  if output.exit_code != 0 {
    @env.exit(output.exit_code)
  }
}
