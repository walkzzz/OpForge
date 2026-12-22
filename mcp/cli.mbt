///|
/// Parsed MCP CLI invocation.
pub(all) enum McpCliAction {
  McpServe(String?)
  McpHelp
  McpVersion
  McpFail(String)
}

///|
pub fn mcp_help_text() -> String {
  (
    #|Usage: opforge-mcp [options]
    #|
    #|Run the opforge MCP server over JSON-RPC 2.0 stdio.
    #|
    #|Options:
    #|  --data-dir <dir>  Data directory (defaults to OPFORGE_DATA_DIR or data)
    #|  --version         Print version
    #|  --help, -h        Show this help
  )
}

///|
pub fn mcp_version_text() -> String {
  "opforge-mcp \{@shared.OPFORGE_VERSION}"
}

///|
pub fn parse_mcp_args(args : Array[String]) -> McpCliAction {
  let mut data_dir : String? = None
  let mut index = 0
  while index < args.length() {
    let arg = args[index]
    if arg == "--help" || arg == "-h" {
      return McpHelp
    } else if arg == "--version" {
      return McpVersion
    } else if arg == "--data-dir" {
      if index + 1 >= args.length() {
        return McpFail("option '--data-dir' requires a value")
      }
      let value = args[index + 1].trim()
      if value.is_empty() {
        return McpFail("option '--data-dir' requires a non-empty value")
      }
      data_dir = Some(value.to_owned())
      index += 2
      continue
    } else if arg.has_prefix("--data-dir=") {
      let value = arg[11:].trim()
      if value.is_empty() {
        return McpFail("option '--data-dir' requires a non-empty value")
      }
      data_dir = Some(value.to_owned())
    } else {
      return McpFail("unknown argument '\{arg}'")
    }
    index += 1
  }
  McpServe(data_dir)
}
