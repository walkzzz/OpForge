///|
fn usage_text() -> String {
  "Usage: moon run tools/quality --target native -- <command> [options] [paths...]\n\nCommands:\n  complexity [--max N] [paths...]        Check cyclomatic complexity (default max 15)\n  mutation [--list] [--max-mutants N] [--min-score N] [paths...]\n                                         Run mutation testing on production sources\n  help                                   Show this help"
}

///|
async fn collect_files_for(paths : Array[String]) -> Array[String] {
  let files : Array[String] = []
  for path in paths {
    collect_source_files(path, files)
  }
  files
}

///|
struct ComplexityOptions {
  max_allowed : Int32
  paths : Array[String]
  show_help : Bool
}

///|
fn parse_complexity_args(args : Array[String]) -> ComplexityOptions raise {
  let mut max_allowed = 15
  let paths : Array[String] = []
  let mut i = 0
  let mut show_help = false
  while i < args.length() {
    let arg = args[i]
    if arg == "--help" || arg == "-h" {
      show_help = true
      break
    } else if arg == "--max" {
      i += 1
      guard i < args.length() else { fail("--max requires a value") }
      match parse_positive_int(args[i]) {
        Some(value) => max_allowed = value
        None => fail("--max must be a non-negative integer")
      }
    } else if arg.has_prefix("--") {
      fail("unknown option: \{arg}")
    } else {
      paths.push(arg)
    }
    i += 1
  }
  { max_allowed, paths, show_help, }
}

///|
async fn report_complexity(files : Array[String], max_allowed : Int32) -> Unit {
  let mut function_count = 0
  let mut max_complexity = 0
  let mut max_location = ""
  let violations : Array[String] = []
  for file in files {
    let source = @fs.read_text(file) catch { _ => continue }
    let metric = analyze_source(file, source)
    for func in metric.functions {
      function_count += 1
      println(
        "\{file}:\{func.line}  \{func.name}  complexity=\{func.complexity}",
      )
      if func.complexity > max_complexity {
        max_complexity = func.complexity
        max_location = "\{file}:\{func.line} \{func.name}"
      }
      if func.complexity > max_allowed {
        violations.push(
          "\{file}:\{func.line} \{func.name} complexity=\{func.complexity} > \{max_allowed}",
        )
      }
    }
  }
  println(
    "Summary: files=\{files.length()} functions=\{function_count} max=\{max_complexity} (\{max_location}) threshold=\{max_allowed} violations=\{violations.length()}",
  )
  if violations.length() > 0 {
    eprintln("Cyclomatic complexity violations:")
    for violation in violations {
      eprintln("  \{violation}")
    }
    @env.exit(1)
  }
}

///|
async fn run_complexity(args : Array[String]) -> Unit {
  let options = parse_complexity_args(args)
  if options.show_help {
    println(usage_text())
    return
  }
  let paths = if options.paths.is_empty() {
    default_source_paths()
  } else {
    options.paths
  }
  let files = collect_files_for(paths)
  report_complexity(files, options.max_allowed)
}

///|
struct MutationOptions {
  list_only : Bool
  max_mutants : Int32
  min_score : Int32
  paths : Array[String]
  show_help : Bool
}

///|
fn require_int_arg(
  args : Array[String],
  index : Int32,
  option_name : String,
) -> Int32 raise {
  guard index < args.length() else { fail("\{option_name} requires a value") }
  match parse_positive_int(args[index]) {
    Some(value) => value
    None => fail("\{option_name} must be a non-negative integer")
  }
}

///|
fn parse_mutation_args(args : Array[String]) -> MutationOptions raise {
  let mut list_only = false
  let mut max_mutants = 40
  let mut min_score = 0
  let paths : Array[String] = []
  let mut i = 0
  let mut show_help = false
  while i < args.length() {
    let arg = args[i]
    if arg == "--help" || arg == "-h" {
      show_help = true
      break
    } else if arg == "--list" {
      list_only = true
    } else if arg == "--max-mutants" {
      i += 1
      max_mutants = require_int_arg(args, i, "--max-mutants")
    } else if arg == "--min-score" {
      i += 1
      min_score = require_int_arg(args, i, "--min-score")
    } else if arg.has_prefix("--") {
      fail("unknown option: \{arg}")
    } else {
      paths.push(arg)
    }
    i += 1
  }
  { list_only, max_mutants, min_score, paths, show_help, }
}

///|
async fn collect_all_mutants(files : Array[String]) -> Array[Mutant] {
  let all : Array[Mutant] = []
  for file in files {
    let source = @fs.read_text(file) catch { _ => continue }
    for mutant in collect_mutants(file, source) {
      all.push(mutant)
    }
  }
  all
}

///|
fn select_mutants(all : Array[Mutant], max_mutants : Int32) -> Array[Mutant] {
  if all.length() > max_mutants {
    all[:max_mutants].to_owned()
  } else {
    all
  }
}

///|
fn print_mutant_list(total_found : Int32, selected : Array[Mutant]) -> Unit {
  for index, mutant in selected {
    println(
      "\{index + 1}. \{mutant.file}:\{mutant.line} [\{mutant.operator}] \{mutant.old_text} -> \{mutant.new_text}",
    )
  }
  println(
    "Mutants: total=\{total_found} selected=\{selected.length()} (list only)",
  )
}

///|
async fn run_one_mutant(mutant : Mutant) -> Int32 {
  let original = @fs.read_text(mutant.file) catch { _ => "" }
  if original.is_empty() {
    eprintln("mutation: cannot read \{mutant.file}")
    return -1
  }
  let mutated = apply_mutant(original, mutant)
  @fs.write_text(mutant.file, mutated)
  let outcome = try {
    let result = @process.run(
      "moon",
      ["test", "--deny-warn", "--target", "native"],
      stdin=Inherit,
      stdout=Discard,
      stderr=Discard,
    )
    if result.exit_code != 0 {
      1 // killed
    } else {
      0 // survived
    }
  } catch {
    _ => -1
  }
  @fs.write_text(mutant.file, original)
  outcome
}

///|
async fn execute_mutants(
  selected : Array[Mutant],
) -> (Int32, Array[Mutant], Int32) {
  let mut killed = 0
  let survived : Array[Mutant] = []
  let mut errors = 0
  let n = selected.length()
  for index = 0; index < n; index = index + 1 {
    let mutant = selected[index]
    let outcome = run_one_mutant(mutant)
    let label = match outcome {
      1 => {
        killed += 1
        "KILLED"
      }
      0 => {
        survived.push(mutant)
        "SURVIVED"
      }
      _ => {
        errors += 1
        "ERROR"
      }
    }
    println(
      "[\{index + 1}/\{n}] \{label} \{mutant.file}:\{mutant.line} \{mutant.old_text} -> \{mutant.new_text}",
    )
  }
  (killed, survived, errors)
}

///|
fn report_mutation_result(
  total_found : Int32,
  selected_count : Int32,
  killed : Int32,
  survived : Array[Mutant],
  errors : Int32,
  min_score : Int32,
) -> Unit {
  if selected_count == 0 {
    println("No mutants found in selected paths.")
    return
  }
  let score = killed * 100 / selected_count
  println(
    "Mutation summary: total_found=\{total_found} selected=\{selected_count} killed=\{killed} survived=\{survived.length()} errors=\{errors} score=\{score}%",
  )
  for mutant in survived {
    println(
      "  survived: \{mutant.file}:\{mutant.line} [\{mutant.operator}] \{mutant.old_text} -> \{mutant.new_text}",
    )
  }
  if errors > 0 {
    eprintln("mutation: \{errors} mutant(s) could not be evaluated")
    @env.exit(2)
  }
  if min_score > 0 && score < min_score {
    eprintln("mutation: score \{score}% is below required \{min_score}%")
    @env.exit(1)
  }
}

///|
async fn run_mutation(args : Array[String]) -> Unit {
  let options = parse_mutation_args(args)
  if options.show_help {
    println(usage_text())
    return
  }
  let paths = if options.paths.is_empty() {
    ["shared", "core", "runtime", "backend", "cmd/main", "mcp"]
  } else {
    options.paths
  }
  let files = collect_files_for(paths)
  let all_mutants = collect_all_mutants(files)
  let total_found = all_mutants.length()
  let selected = select_mutants(all_mutants, options.max_mutants)
  if options.list_only {
    print_mutant_list(total_found, selected)
    return
  }
  let baseline = @process.run(
    "moon",
    ["test", "--deny-warn", "--target", "native"],
    stdin=Inherit,
    stdout=Discard,
    stderr=Discard,
  )
  if baseline.exit_code != 0 {
    eprintln("mutation: baseline native tests failed; aborting")
    @env.exit(2)
  }
  let (killed, survived, errors) = execute_mutants(selected)
  report_mutation_result(
    total_found,
    selected.length(),
    killed,
    survived,
    errors,
    options.min_score,
  )
}

///|
async fn main {
  let args = @env.args()
  match args[1:].to_owned() {
    [command, .. rest] => {
      let rest = rest.to_owned()
      match command {
        "complexity" => run_complexity(rest)
        "mutation" => run_mutation(rest)
        "help" | "--help" | "-h" => println(usage_text())
        _ => {
          eprintln("opforge quality: unknown command '\{command}'")
          eprintln(usage_text())
          @env.exit(2)
        }
      }
    }
    [] => {
      eprintln(usage_text())
      @env.exit(2)
    }
  }
}
