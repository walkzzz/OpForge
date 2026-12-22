///|
/// Error raised while resolving or validating a process worker command.
pub struct ProcessIssue {
  code : String
  message : String
}

///|
fn ProcessIssue::new(code : String, message : String) -> ProcessIssue {
  { code, message, }
}

///|
/// Resolved process invocation: direct program plus argv array (never a shell).
pub(all) struct ResolvedProcessCommand {
  program : String
  args : Array[String]
}

///|
pub fn ResolvedProcessCommand::new(
  program : String,
  args : Array[String],
) -> ResolvedProcessCommand {
  { program, args, }
}

///|
/// Extract the base name of a program path on POSIX or Windows separators.
pub fn process_program_base_name(program : String) -> String {
  let mut last_sep = -1
  for index = 0; index < program.length(); index = index + 1 {
    let code = program[index]
    if code == '/' || code == '\\' {
      last_sep = index
    }
  }
  if last_sep >= 0 {
    program[last_sep + 1:].to_owned()
  } else {
    program
  }
}

///|
/// Reject shells: process operators must be spawned as direct argv without a
/// shell interpreter.
pub fn is_forbidden_shell_program(program : String) -> Bool {
  let name = process_program_base_name(program.trim().to_owned())
  let blocked = [
    "sh", "bash", "zsh", "dash", "cmd", "cmd.exe", "powershell", "powershell.exe",
    "pwsh", "pwsh.exe",
  ]
  for candidate in blocked {
    if name.equal_ignore_ascii_case(candidate) {
      return true
    }
  }
  false
}

///|
fn is_absolute_fs_path(path : String) -> Bool {
  path.length() > 0 && (path[0] == '/' || path[0] == '\\')
}

///|
fn split_fs_path_parts(path : String) -> Array[String] {
  let parts : Array[String] = []
  let mut start = 0
  for index = 0; index < path.length(); index = index + 1 {
    let code = path[index]
    if code == '/' || code == '\\' {
      if index > start {
        parts.push(path[start:index].to_owned())
      }
      start = index + 1
    }
  }
  if start < path.length() {
    parts.push(path[start:].to_owned())
  }
  parts
}

///|
fn fs_drive_prefix(parts : Array[String]) -> (String, Int32) {
  if parts.length() > 0 && parts[0].length() == 2 && parts[0][1] == ':' {
    (parts[0], 1)
  } else {
    ("", 0)
  }
}

///|
fn normalize_fs_parts(
  parts : Array[String],
  start_index : Int32,
  absolute : Bool,
  drive : String,
) -> Array[String] {
  let stack : Array[String] = []
  for index = start_index; index < parts.length(); index = index + 1 {
    let part = parts[index]
    if part.is_empty() || part == "." {
      continue
    }
    if part == ".." {
      if !stack.is_empty() && stack[stack.length() - 1] != ".." {
        ignore(stack.pop())
      } else if !absolute && drive.is_empty() {
        stack.push("..")
      }
    } else {
      stack.push(part)
    }
  }
  stack
}

///|
fn join_fs_parts(
  drive : String,
  absolute : Bool,
  parts : Array[String],
) -> String {
  let builder = StringBuilder()
  if !drive.is_empty() {
    builder.write_string(drive)
    builder.write_string("/")
  } else if absolute {
    builder.write_string("/")
  }
  let mut first = true
  for part in parts {
    if !first {
      builder.write_string("/")
    }
    first = false
    builder.write_string(part)
  }
  builder.to_string()
}

///|
/// Lexically normalize a filesystem path: collapse `.`, `..` and duplicate
/// separators, preserving absolute/drive prefixes. Keeps comparisons safe
/// against `..` traversal without touching the filesystem.
pub fn normalize_fs_path(path : String) -> String {
  let absolute = is_absolute_fs_path(path)
  let raw = split_fs_path_parts(path)
  let (drive, raw_start) = fs_drive_prefix(raw)
  let stack = normalize_fs_parts(raw, raw_start, absolute, drive)
  join_fs_parts(drive, absolute, stack)
}

///|
/// Whether a working directory is inside the configured data directory after
/// lexical normalization.
pub fn validate_process_cwd(cwd : String, data_dir : String) -> Bool {
  if cwd.trim().is_empty() || data_dir.trim().is_empty() {
    return false
  }
  let normalized_dir = normalize_fs_path(data_dir)
  let normalized_cwd = normalize_fs_path(cwd)
  if normalized_dir.is_empty() || normalized_cwd.is_empty() {
    return false
  }
  if normalized_cwd == normalized_dir {
    return true
  }
  if normalized_dir == "/" {
    return normalized_cwd.has_prefix("/")
  }
  normalized_cwd.has_prefix("\{normalized_dir}/")
}

///|
fn contains_nul(text : String) -> Bool {
  for index = 0; index < text.length(); index = index + 1 {
    if text[index] == 0 {
      return true
    }
  }
  false
}

///|
fn has_parent_component(path : String) -> Bool {
  let mut start = 0
  for index = 0; index <= path.length(); index = index + 1 {
    let boundary = index == path.length() ||
      path[index] == '/' ||
      path[index] == '\\'
    if boundary {
      if index > start && path[start:index] == ".." {
        return true
      }
      start = index + 1
    }
  }
  false
}

///|
fn program_policy_issue(program : String) -> ProcessIssue? {
  let trimmed = program.trim().to_owned()
  if trimmed.is_empty() {
    Some(
      ProcessIssue::new(
        "PROCESS_COMMAND_INVALID", "process program must not be empty",
      ),
    )
  } else if is_forbidden_shell_program(trimmed) {
    Some(
      ProcessIssue::new(
        "PROCESS_SHELL_FORBIDDEN",
        "shell program '\{program}' is not allowed; use direct argv",
      ),
    )
  } else if contains_nul(trimmed) || has_parent_component(trimmed) {
    Some(
      ProcessIssue::new(
        "PROCESS_COMMAND_INVALID",
        "process program '\{program}' contains an invalid path",
      ),
    )
  } else {
    None
  }
}

///|
/// Parse `OPFORGE_ALLOWED_PROGRAMS` (comma-separated base names). Empty or
/// missing means no extra allowlist restriction.
pub fn resolve_program_allowlist_from(value : String?) -> Array[String] {
  let allowed : Array[String] = []
  match value {
    None => ()
    Some(raw) =>
      for part in raw.split(",") {
        let name = part.trim().to_owned()
        if !name.is_empty() {
          allowed.push(name)
        }
      }
  }
  allowed
}

///|
/// Enforce the optional executable allowlist against a program's base name
/// (case-insensitive).
pub fn validate_program_allowlist(
  program : String,
  allowed : Array[String],
) -> Result[Unit, ProcessIssue] {
  if allowed.is_empty() {
    return Ok(())
  }
  let base = process_program_base_name(program.trim().to_owned())
  for entry in allowed {
    let matched = base.equal_ignore_ascii_case(entry) ||
      (
        base.has_suffix(".exe") &&
        base[:base.length() - 4].equal_ignore_ascii_case(entry)
      ) ||
      (
        entry.has_suffix(".exe") &&
        entry[:entry.length() - 4].equal_ignore_ascii_case(base)
      )
    if matched {
      return Ok(())
    }
  }
  Err(
    ProcessIssue::new(
      "PROCESS_PROGRAM_FORBIDDEN",
      "process program '\{program}' is not allowed by OPFORGE_ALLOWED_PROGRAMS",
    ),
  )
}

///|
fn param_value_to_arg(value : @shared.ParamValue) -> String {
  match value {
    @shared.ParamValue::StringValue(text) => text
    @shared.ParamValue::IntValue(number) => "\{number}"
    @shared.ParamValue::FloatValue(number) => "\{number}"
    @shared.ParamValue::BoolValue(flag) => if flag { "true" } else { "false" }
    @shared.ParamValue::EnumValue(text) => text
    @shared.ParamValue::PathValue(path) => path
    @shared.ParamValue::JsonValue(json) => json.stringify()
  }
}

///|
fn resolve_placeholder(
  key : String,
  params : Map[String, @shared.ParamValue],
  data_dir : String,
  input_dir : String,
  output_dir : String,
  run_id : String,
  step_id : String,
) -> Result[String, ProcessIssue] {
  if key == "data_dir" {
    Ok(data_dir)
  } else if key == "input_dir" {
    Ok(input_dir)
  } else if key == "output_dir" {
    Ok(output_dir)
  } else if key == "run_id" {
    Ok(run_id)
  } else if key == "step_id" {
    Ok(step_id)
  } else if key.has_prefix("param.") {
    let name = key[6:].to_owned()
    match params.get(name) {
      Some(value) => Ok(param_value_to_arg(value))
      None =>
        Err(
          ProcessIssue::new(
            "PROCESS_TEMPLATE_ERROR",
            "unknown parameter placeholder 'param.\{name}'",
          ),
        )
    }
  } else {
    Err(
      ProcessIssue::new(
        "PROCESS_TEMPLATE_ERROR",
        "unknown placeholder '\{key}'",
      ),
    )
  }
}

///|
fn substitute_argument(
  template : String,
  params : Map[String, @shared.ParamValue],
  data_dir : String,
  input_dir : String,
  output_dir : String,
  run_id : String,
  step_id : String,
) -> Result[String, ProcessIssue] {
  let builder = StringBuilder()
  let mut rest = template
  for ;; {
    match rest.find("{") {
      None => {
        builder.write_string(rest)
        break
      }
      Some(start) => {
        builder.write_string(rest[:start].to_owned())
        let after = rest[start + 1:]
        match after.find("}") {
          None =>
            return Err(
              ProcessIssue::new(
                "PROCESS_TEMPLATE_ERROR",
                "unterminated placeholder in argument '\{template}'",
              ),
            )
          Some(end) => {
            let key = after[:end].to_owned()
            match
              resolve_placeholder(
                key, params, data_dir, input_dir, output_dir, run_id, step_id,
              ) {
              Err(issue) => return Err(issue)
              Ok(value) => {
                builder.write_string(value)
                rest = after[end + 1:].to_owned()
              }
            }
          }
        }
      }
    }
  }
  Ok(builder.to_string())
}

///|
/// Resolve a process command template into a direct program and argv array.
/// Placeholders: `{data_dir}`, `{input_dir}`, `{output_dir}`, `{run_id}`,
/// `{step_id}`, `{param.<name>}`. Shell programs are rejected.
pub fn resolve_process_command(
  command : @shared.ProcessCommand,
  params : Map[String, @shared.ParamValue],
  data_dir : String,
  input_dir : String,
  output_dir : String,
  run_id : String,
  step_id : String,
) -> Result[ResolvedProcessCommand, ProcessIssue] {
  let program = command.program.trim().to_owned()
  match program_policy_issue(program) {
    Some(issue) => return Err(issue)
    None => ()
  }
  let args : Array[String] = []
  for template in command.args {
    match
      substitute_argument(
        template, params, data_dir, input_dir, output_dir, run_id, step_id,
      ) {
      Err(issue) => return Err(issue)
      Ok(value) =>
        if contains_nul(value) {
          return Err(
            ProcessIssue::new(
              "PROCESS_COMMAND_INVALID", "process argument contains a NUL character",
            ),
          )
        } else {
          args.push(value)
        }
    }
  }
  Ok(ResolvedProcessCommand::new(program, args))
}

///|
/// Validate a resolved process command before spawning.
pub fn validate_process_invocation(
  command : ResolvedProcessCommand,
  cwd : String,
  data_dir : String,
) -> Result[Unit, ProcessIssue] {
  match program_policy_issue(command.program) {
    Some(issue) => return Err(issue)
    None => ()
  }
  for arg in command.args {
    if contains_nul(arg) {
      return Err(
        ProcessIssue::new(
          "PROCESS_COMMAND_INVALID", "process argument contains a NUL character",
        ),
      )
    }
  }
  if !validate_process_cwd(cwd, data_dir) {
    return Err(
      ProcessIssue::new(
        "PROCESS_CWD_FORBIDDEN",
        "working directory '\{cwd}' is outside the data directory",
      ),
    )
  }
  Ok(())
}
