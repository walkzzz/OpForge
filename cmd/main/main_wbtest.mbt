///|
test "version subcommand is parsed" {
  assert_true(parse_args(["version"]) is Version)
}

///|
test "help variants are parsed" {
  assert_true(parse_args(["help"]) is Help)
  assert_true(parse_args(["--help"]) is Help)
  assert_true(parse_args(["-h"]) is Help)
}

///|
test "unknown subcommand is reported" {
  assert_true(parse_args(["nope"]) is Unknown("nope"))
  assert_true(parse_args([]) is Unknown(""))
}

///|
test "version text matches shared constant" {
  assert_eq(version_text(), "opforge \{@shared.OPFORGE_VERSION}")
  assert_true(version_text().has_prefix("opforge 0.3."))
}

///|
test "usage lists version command" {
  assert_true(usage_text().contains("version"))
  assert_true(usage_text().contains("Usage: opforge"))
}

///|
test "run_cli reports version and help on stdout" {
  let version = run_cli(["version"])
  assert_eq(version.stdout, version_text())
  assert_eq(version.stderr, "")
  assert_eq(version.exit_code, 0)
  let help = run_cli(["--help"])
  assert_eq(help.stdout, usage_text())
  assert_eq(help.stderr, "")
  assert_eq(help.exit_code, 0)
}

///|
test "run_cli reports unknown and missing commands on stderr" {
  let unknown = run_cli(["nope"])
  assert_eq(unknown.stdout, "")
  assert_true(unknown.stderr.contains("unknown command 'nope'"))
  assert_true(unknown.stderr.contains("Usage: opforge"))
  assert_eq(unknown.exit_code, 2)

  let missing = run_cli([])
  assert_eq(missing.stdout, "")
  assert_true(missing.stderr.contains("missing command"))
  assert_eq(missing.exit_code, 2)
}
