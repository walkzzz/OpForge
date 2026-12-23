///|
test "process program helpers reject shells and validate cwd" {
  assert_eq(process_program_base_name("/bin/git"), "git")
  assert_eq(
    process_program_base_name("C:\\Program Files\\Git\\git.exe"),
    "git.exe",
  )
  assert_eq(process_program_base_name("git"), "git")
  assert_true(is_forbidden_shell_program("sh"))
  assert_true(is_forbidden_shell_program("/bin/bash"))
  assert_true(is_forbidden_shell_program("C:\\Windows\\System32\\cmd.exe"))
  assert_true(is_forbidden_shell_program("powershell.exe"))
  assert_true(!is_forbidden_shell_program("git"))
  assert_true(!is_forbidden_shell_program("/usr/bin/python3"))
  assert_true(validate_process_cwd("/tmp/data/runs/r1", "/tmp/data"))
  assert_true(validate_process_cwd("/tmp/data", "/tmp/data/"))
  assert_true(!validate_process_cwd("/tmp/data2/runs", "/tmp/data"))
  assert_true(!validate_process_cwd("/etc", "/tmp/data"))
  assert_true(!validate_process_cwd("", "/tmp/data"))
  assert_true(!validate_process_cwd("/tmp/data", ""))
}

///|
test "process command template expands placeholders as direct argv" {
  let command = @shared.ProcessCommand::new("git", [
    "--output={output_dir}/out file.txt", "{input_dir}/a b.txt", "{run_id}:{step_id}",
    "{data_dir}/shared", "{param.message}", "{param.count}", "{param.flag}", "{param.json}",
  ])
  let params : Map[String, @shared.ParamValue] = Map([
    (
      "message",
      @shared.ParamValue::StringValue("hello \"world\" $HOME; echo pwn"),
    ),
    ("count", @shared.ParamValue::IntValue(42)),
    ("flag", @shared.ParamValue::BoolValue(true)),
    ("json", @shared.ParamValue::JsonValue({ "a": 1 })),
  ])
  let resolved = match
    resolve_process_command(
      command, params, "/tmp/data", "/tmp/in", "/tmp/out", "run-1", "step 1",
    ) {
    Ok(value) => value
    Err(issue) => abort("resolve failed: \{issue.code}: \{issue.message}")
  }
  assert_eq(resolved.program, "git")
  assert_eq(resolved.args.length(), 8)
  assert_eq(resolved.args[0], "--output=/tmp/out/out file.txt")
  assert_eq(resolved.args[1], "/tmp/in/a b.txt")
  assert_eq(resolved.args[2], "run-1:step 1")
  assert_eq(resolved.args[3], "/tmp/data/shared")
  assert_eq(resolved.args[4], "hello \"world\" $HOME; echo pwn")
  assert_eq(resolved.args[5], "42")
  assert_eq(resolved.args[6], "true")
  assert_eq(resolved.args[7], "{\"a\":1}")
  // Special characters remain a single argv element (no shell splitting).
  assert_eq(resolved.args.length(), 8)
}

///|
test "process command validation errors" {
  let empty = @shared.ProcessCommand::new("sh", ["-c", "echo hi"])
  match
    resolve_process_command(
      empty,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_SHELL_FORBIDDEN")
    Ok(_) => abort("expected shell rejection")
  }
  let blank = @shared.ProcessCommand::new("   ", ["--version"])
  match
    resolve_process_command(
      blank,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
    Ok(_) => abort("expected empty program rejection")
  }
  let missing_param = @shared.ProcessCommand::new("git", ["{param.missing}"])
  match
    resolve_process_command(
      missing_param,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_TEMPLATE_ERROR")
    Ok(_) => abort("expected missing param error")
  }
  let unknown_placeholder = @shared.ProcessCommand::new("git", ["{unknown}"])
  match
    resolve_process_command(
      unknown_placeholder,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_TEMPLATE_ERROR")
    Ok(_) => abort("expected unknown placeholder error")
  }
  let unterminated = @shared.ProcessCommand::new("git", ["{input_dir"])
  match
    resolve_process_command(
      unterminated,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_TEMPLATE_ERROR")
    Ok(_) => abort("expected unterminated placeholder error")
  }
}

///|
test "process invocation validates program and working directory" {
  let command = ResolvedProcessCommand::new("git", ["--version"])
  assert_true(
    validate_process_invocation(command, "/tmp/data/runs/r1", "/tmp/data")
    is Ok(_),
  )
  match validate_process_invocation(command, "/etc", "/tmp/data") {
    Err(issue) => assert_eq(issue.code, "PROCESS_CWD_FORBIDDEN")
    Ok(_) => abort("expected cwd rejection")
  }
  let shell_command = ResolvedProcessCommand::new("bash", ["-c", "true"])
  match
    validate_process_invocation(shell_command, "/tmp/data/runs/r1", "/tmp/data") {
    Err(issue) => assert_eq(issue.code, "PROCESS_SHELL_FORBIDDEN")
    Ok(_) => abort("expected shell rejection")
  }
  let blank = ResolvedProcessCommand::new("  ", [])
  match validate_process_invocation(blank, "/tmp/data", "/tmp/data") {
    Err(issue) => assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
    Ok(_) => abort("expected blank program rejection")
  }
}

///|
test "process cwd normalization and program allowlist" {
  assert_eq(
    normalize_fs_path("/tmp/data/./runs/../runs/r1"),
    "/tmp/data/runs/r1",
  )
  assert_eq(normalize_fs_path("C:\\data\\runs\\..\\..\\etc"), "C:/etc")
  assert_eq(normalize_fs_path("/tmp/data/"), "/tmp/data")
  assert_true(validate_process_cwd("/tmp/data/./runs/r1", "/tmp/data"))
  assert_true(validate_process_cwd("/tmp/data/runs/../runs/r1", "/tmp/data"))
  assert_true(!validate_process_cwd("/tmp/data/../etc", "/tmp/data"))
  assert_true(!validate_process_cwd("/tmp/data/runs/../../etc", "/tmp/data"))
  assert_true(validate_process_cwd("C:\\data\\runs\\r1", "C:\\data"))
  assert_true(!validate_process_cwd("C:\\data\\..\\Windows", "C:\\data"))
  assert_true(!validate_process_cwd("C:\\data2\\runs", "C:\\data"))
  let allowed = resolve_program_allowlist_from(
    Some(" git, /usr/bin/ping.exe , "),
  )
  assert_eq(allowed.length(), 2)
  assert_true(allowed.contains("git"))
  assert_true(allowed.contains("/usr/bin/ping.exe"))
  assert_eq(resolve_program_allowlist_from(None).length(), 0)
  assert_true(validate_program_allowlist("git", ["git"]) is Ok(_))
  assert_true(validate_program_allowlist("C:\\Git\\git.exe", ["GIT"]) is Ok(_))
  assert_true(validate_program_allowlist("python", []) is Ok(_))
  match validate_program_allowlist("python", ["git"]) {
    Err(issue) => assert_eq(issue.code, "PROCESS_PROGRAM_FORBIDDEN")
    Ok(_) => abort("expected allowlist rejection")
  }
  let traversal = ResolvedProcessCommand::new("../bin/echo", ["x"])
  match validate_process_invocation(traversal, "/tmp/data", "/tmp/data") {
    Err(issue) => assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
    Ok(_) => abort("expected traversal rejection")
  }
  match
    resolve_process_command(
      @shared.ProcessCommand::new("../bin/echo", []),
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
    Ok(_) => abort("expected program path rejection")
  }
}

///|
test "path normalization preserves leading parent segments and root cwd" {
  assert_eq(normalize_fs_path("../a"), "../a")
  assert_eq(normalize_fs_path("../../x"), "../../x")
  assert_true(validate_process_cwd("/tmp/x", "/"))
  assert_true(!validate_process_cwd("/tmp/x", "."))
}

///|
test "process command rejects NUL bytes in program and args" {
  let nul_program = @shared.ProcessCommand::new("gi\u{0}t", ["--version"])
  match
    resolve_process_command(
      nul_program,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => {
      assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
      assert_true(issue.message.contains("invalid path"))
    }
    Ok(_) => abort("expected NUL program rejection")
  }
  let nul_arg = @shared.ProcessCommand::new("git", ["--out\u{0}put"])
  match
    resolve_process_command(
      nul_arg,
      Map([]),
      "/tmp/data",
      "/in",
      "/out",
      "r",
      "s",
    ) {
    Err(issue) => {
      assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
      assert_true(issue.message.contains("NUL"))
    }
    Ok(_) => abort("expected NUL arg rejection")
  }
  let bad = ResolvedProcessCommand::new("git", ["ok", "bad\u{0}arg"])
  match validate_process_invocation(bad, "/tmp/data/runs/r1", "/tmp/data") {
    Err(issue) => {
      assert_eq(issue.code, "PROCESS_COMMAND_INVALID")
      assert_true(issue.message.contains("NUL"))
    }
    Ok(_) => abort("expected NUL invocation arg rejection")
  }
}

///|
test "process template formats float enum and path param values" {
  let command = @shared.ProcessCommand::new("git", [
    "{param.ratio}", "{param.mode}", "{param.p}",
  ])
  let params : Map[String, @shared.ParamValue] = Map([
    ("ratio", @shared.ParamValue::FloatValue(1.5)),
    ("mode", @shared.ParamValue::EnumValue("fast")),
    ("p", @shared.ParamValue::PathValue("a/b")),
  ])
  let resolved = match
    resolve_process_command(
      command, params, "/tmp/data", "/tmp/in", "/tmp/out", "run-1", "step-1",
    ) {
    Ok(value) => value
    Err(issue) => abort("resolve failed: \{issue.code}: \{issue.message}")
  }
  assert_eq(resolved.args[0], "1.5")
  assert_eq(resolved.args[1], "fast")
  assert_eq(resolved.args[2], "a/b")
}

///|
test "program allowlist matches .exe-suffixed entries" {
  assert_true(validate_program_allowlist("git", ["git.exe"]) is Ok(_))
  assert_true(validate_program_allowlist("GIT.exe", ["git"]) is Ok(_))
}
