///|
test "lexer skips comments and keeps string tokens" {
  let tokens = tokenize(
    "fn f() { // if ==\n let s = \"if &&\"\n let b = a == b }",
  )
  let mut has_eq = false
  let mut has_if_in_string = false
  for tok in tokens {
    match tok.kind {
      Sym("==") => has_eq = true
      Str(text) => if text == "\"if &&\"" { has_if_in_string = true }
      _ => ()
    }
  }
  assert_true(has_eq)
  assert_true(has_if_in_string)
}

///|
test "complexity counts decisions and ignores comments/strings" {
  let source =
    #|// if if if
    #|fn f(x : Int32) -> Int32 {
    #|  // for while
    #|  let s = "if && match"
    #|  if x > 0 && x < 10 {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
  let metric = analyze_source("x.mbt", source)
  assert_eq(metric.functions.length(), 1)
  assert_eq(metric.functions[0].name, "f")
  // base 1 + if 1 + && 1
  assert_eq(metric.functions[0].complexity, 3)
}

///|
test "complexity counts match arms and loops" {
  let source =
    #|fn g(x : Int32) -> Int32 {
    #|  match x {
    #|    0 => 1
    #|    1 => 2
    #|    _ => 3
    #|  }
    #|}
    #|fn h() -> Unit {
    #|  for i in 0..<3 {
    #|    while false {
    #|      ()
    #|    }
    #|  }
    #|}
  let metric = analyze_source("x.mbt", source)
  assert_eq(metric.functions.length(), 2)
  assert_eq(metric.functions[0].complexity, 3) // 1 + (3 arms - 1)
  assert_eq(metric.functions[1].complexity, 3) // 1 + for + while
}

///|
test "mutation candidates cover operators, booleans, numbers and strings" {
  let source =
    #|// == in comment should be ignored
    #|fn f(x : Int32) -> Bool {
    #|  if x == 1 && true {
    #|    let s = "hello"
    #|    x >= 0
    #|  } else {
    #|    false
    #|  }
    #|}
  let mutants = collect_mutants("x.mbt", source)
  let mut saw_eq = false
  let mut saw_and = false
  let mut saw_true = false
  let mut saw_false = false
  let mut saw_one = false
  let mut saw_string = false
  let mut saw_ge = false
  for mutant in mutants {
    if mutant.old_text == "==" && mutant.new_text == "!=" {
      saw_eq = true
    }
    if mutant.old_text == "&&" && mutant.new_text == "||" {
      saw_and = true
    }
    if mutant.old_text == "true" && mutant.new_text == "false" {
      saw_true = true
    }
    if mutant.old_text == "false" && mutant.new_text == "true" {
      saw_false = true
    }
    if mutant.old_text == "1" && mutant.new_text == "2" {
      saw_one = true
    }
    if mutant.old_text == "\"hello\"" && mutant.new_text == "\"mutated\"" {
      saw_string = true
    }
    if mutant.old_text == ">=" && mutant.new_text == "<" {
      saw_ge = true
    }
  }
  assert_true(saw_eq)
  assert_true(saw_and)
  assert_true(saw_true)
  assert_true(saw_false)
  assert_true(saw_one)
  assert_true(saw_string)
  assert_true(saw_ge)
}

///|
test "apply_mutant splices replacement at token span" {
  let source = "fn f() -> Bool { true }"
  let mutants = collect_mutants("x.mbt", source)
  guard mutants is [mutant, ..] else { fail("expected at least one mutant") }
  let mutated = apply_mutant(source, mutant)
  assert_true(mutated.contains("false"))
  assert_true(!mutated.contains("true"))
}

///|
test "quality CLI parses complexity options" {
  let default = parse_complexity_args([])
  assert_eq(default.max_allowed, 15)
  assert_eq(default.paths.length(), 0)
  assert_true(!default.show_help)
  let parsed = parse_complexity_args(["--max", "20", "shared", "backend"])
  assert_eq(parsed.max_allowed, 20)
  assert_eq(parsed.paths, ["shared", "backend"])
  let help = parse_complexity_args(["--help"])
  assert_true(help.show_help)
}

///|
test "quality CLI parses mutation options" {
  let default = parse_mutation_args([])
  assert_eq(default.max_mutants, 40)
  assert_eq(default.min_score, 0)
  assert_true(!default.list_only)
  let parsed = parse_mutation_args([
    "--list", "--max-mutants", "12", "--min-score", "80", "shared",
  ])
  assert_true(parsed.list_only)
  assert_eq(parsed.max_mutants, 12)
  assert_eq(parsed.min_score, 80)
  assert_eq(parsed.paths, ["shared"])
}

///|
test "quality CLI rejects invalid options" {
  let bad_option = try {
    ignore(parse_complexity_args(["--nope"]))
    false
  } catch {
    _ => true
  }
  assert_true(bad_option)
  let missing_value = try {
    ignore(parse_mutation_args(["--max-mutants"]))
    false
  } catch {
    _ => true
  }
  assert_true(missing_value)
  let bad_int = try {
    ignore(parse_mutation_args(["--min-score", "abc"]))
    false
  } catch {
    _ => true
  }
  assert_true(bad_int)
  assert_true(usage_text().contains("complexity"))
  assert_true(usage_text().contains("mutation"))
}

///|
test "lexer handles block comments, char literals and multiline strings" {
  let source =
    #|fn f() -> Int32 {
    #|  /* if while && */
    #|  let c = '\''
    #|  let s =
    #|    #|if for while
    #|  1
    #|}
  let metric = analyze_source("x.mbt", source)
  assert_eq(metric.functions.length(), 1)
  assert_eq(metric.functions[0].complexity, 1)
}

///|
test "mutation skips decimals and selects bounded subset" {
  let source = "fn f() -> Int32 { let x = 1.5\n let y = 2\n y }"
  let mutants = collect_mutants("x.mbt", source)
  assert_true(mutants.any(m => m.old_text == "2" && m.new_text == "3"))
  assert_true(!mutants.any(m => m.old_text == "1.5"))
  let selected = select_mutants(mutants, 1)
  assert_eq(selected.length(), 1)
  assert_eq(select_mutants(mutants, 100).length(), mutants.length())
}
