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
/// Whether a working directory is inside the configured data directory.
pub fn validate_process_cwd(cwd : String, data_dir : String) -> Bool {
  let normalized_dir = if data_dir.has_suffix("/") || data_dir.has_suffix("\\") {
    data_dir[:data_dir.length() - 1].to_owned()
  } else {
    data_dir
  }
  if normalized_dir.is_empty() || cwd.is_empty() {
    return false
  }
  if cwd == normalized_dir {
    return true
  }
  cwd.has_prefix("\{normalized_dir}/") || cwd.has_prefix("\{normalized_dir}\\")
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
  if program.is_empty() {
    return Err(
      ProcessIssue::new(
        "PROCESS_COMMAND_INVALID", "process program must not be empty",
      ),
    )
  }
  if is_forbidden_shell_program(program) {
    return Err(
      ProcessIssue::new(
        "PROCESS_SHELL_FORBIDDEN",
        "shell program '\{program}' is not allowed; use direct argv",
      ),
    )
  }
  let args : Array[String] = []
  for template in command.args {
    match
      substitute_argument(
        template, params, data_dir, input_dir, output_dir, run_id, step_id,
      ) {
      Err(issue) => return Err(issue)
      Ok(value) => args.push(value)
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
  if command.program.trim().is_empty() {
    return Err(
      ProcessIssue::new(
        "PROCESS_COMMAND_INVALID", "process program must not be empty",
      ),
    )
  }
  if is_forbidden_shell_program(command.program) {
    return Err(
      ProcessIssue::new(
        "PROCESS_SHELL_FORBIDDEN",
        "shell program '\{command.program}' is not allowed; use direct argv",
      ),
    )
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
