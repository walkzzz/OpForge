///|
/// Cyclomatic complexity metric for one function.
#derive(Eq, Debug)
pub struct FunctionMetric {
  name : String
  line : Int32
  complexity : Int32
}

///|
/// Complexity metrics for one source file.
#derive(Eq, Debug)
pub struct FileMetric {
  file : String
  functions : Array[FunctionMetric]
}

///|
struct MatchContext {
  body_depth : Int32
  paren_depth : Int32
  mut arms : Int32
}

///|
fn is_fn_token(tok : Token) -> Bool {
  match tok.kind {
    Ident("fn") => true
    _ => false
  }
}

///|
fn collect_fn_name(tokens : Array[Token], start : Int32) -> (String, Int32) {
  let parts : Array[String] = []
  let mut j = start
  while j < tokens.length() {
    let tok = tokens[j]
    if tok.kind is Sym("(") {
      break
    }
    if tok.kind is Sym("{") {
      break
    }
    if tok.kind is Ident(part) {
      parts.push(part)
    }
    if tok.kind is Sym("::") {
      parts.push("::")
    }
    j += 1
  }
  (parts.join(""), j)
}

///|
fn find_body_start(tokens : Array[Token], start : Int32) -> Int32? {
  let mut k = start
  while k < tokens.length() {
    let tok = tokens[k]
    if tok.kind is Sym("{") {
      return Some(k)
    }
    if tok.kind is Sym("=") {
      return None
    }
    if tok.kind is Ident("fn") {
      return None
    }
    k += 1
  }
  None
}

///|
fn token_extra(tok : Token) -> Int32 {
  match tok.kind {
    Ident("if")
    | Ident("for")
    | Ident("while")
    | Ident("guard")
    | Ident("catch") => 1
    Sym("&&") | Sym("||") => 1
    _ => 0
  }
}

///|
fn finalize_matches(match_stack : Array[MatchContext], depth : Int32) -> Int32 {
  let mut extra = 0
  while match_stack.length() > 0 {
    let last = match_stack.length() - 1
    if match_stack[last].body_depth != depth {
      break
    }
    let ctx = match_stack.remove(last)
    if ctx.arms > 1 {
      extra += ctx.arms - 1
    }
  }
  extra
}

///|
fn update_match_arms(
  match_stack : Array[MatchContext],
  depth : Int32,
  paren_depth : Int32,
) -> Unit {
  if match_stack.length() > 0 {
    let last = match_stack.length() - 1
    let ctx = match_stack[last]
    if ctx.body_depth == depth && ctx.paren_depth == paren_depth {
      ctx.arms += 1
    }
  }
}

///|
fn scan_function_body(
  tokens : Array[Token],
  body_index : Int32,
) -> (Int32, Int32) {
  let mut depth = 1
  let mut paren_depth = 0
  let mut extra = 0
  let mut pending_match = false
  let match_stack : Array[MatchContext] = []
  let mut m = body_index + 1
  let count = tokens.length()
  while m < count && depth > 0 {
    let tok = tokens[m]
    extra += token_extra(tok)
    if tok.kind is Ident("match") {
      pending_match = true
    } else if tok.kind is Sym("(") {
      paren_depth += 1
    } else if tok.kind is Sym(")") {
      if paren_depth > 0 {
        paren_depth -= 1
      }
    } else if tok.kind is Sym("{") {
      depth += 1
      if pending_match {
        match_stack.push({ body_depth: depth, paren_depth, arms: 0, })
        pending_match = false
      }
    } else if tok.kind is Sym("}") {
      extra += finalize_matches(match_stack, depth)
      depth -= 1
    } else if tok.kind is Sym("=>") {
      update_match_arms(match_stack, depth, paren_depth)
    }
    m += 1
  }
  for index = 0; index < match_stack.length(); index = index + 1 {
    let ctx = match_stack[index]
    if ctx.arms > 1 {
      extra += ctx.arms - 1
    }
  }
  (extra, m)
}

///|
fn scan_function(
  tokens : Array[Token],
  fn_index : Int32,
) -> (FunctionMetric, Int32)? {
  let (name, after_name) = collect_fn_name(tokens, fn_index + 1)
  match find_body_start(tokens, after_name) {
    Some(body_index) => {
      let (extra, next) = scan_function_body(tokens, body_index)
      Some(
        ({ name, line: tokens[fn_index].line, complexity: 1 + extra, }, next),
      )
    }
    None => None
  }
}

///|
/// Heuristic cyclomatic complexity for MoonBit functions:
/// complexity = 1 + if/for/while/guard/catch + &&/|| + (match arms - 1).
/// Comments and string literals are ignored by the lexer.
pub fn analyze_source(file : String, source : String) -> FileMetric {
  let tokens = tokenize(source)
  let functions : Array[FunctionMetric] = []
  let mut i = 0
  let mut top_brace_depth = 0
  while i < tokens.length() {
    let tok = tokens[i]
    if tok.kind is Sym("{") {
      top_brace_depth += 1
      i += 1
      continue
    }
    if tok.kind is Sym("}") {
      if top_brace_depth > 0 {
        top_brace_depth -= 1
      }
      i += 1
      continue
    }
    if top_brace_depth == 0 && is_fn_token(tok) {
      match scan_function(tokens, i) {
        Some((metric, next)) => {
          functions.push(metric)
          i = next
        }
        None => i += 1
      }
    } else {
      i += 1
    }
  }
  { file, functions, }
}

///|
/// Recursively collect production MoonBit source files under a path.
pub async fn collect_source_files(path : String, out : Array[String]) -> Unit {
  let kind = @fs.kind(path, follow_symlink=false) catch { _ => return }
  match kind {
    Directory => {
      let names = @fs.readdir(path, sort=true) catch { _ => [] }
      for name in names {
        if name is ("_build" | ".git" | ".mooncakes" | ".openseek") {
          continue
        }
        let child = if path == "." { name } else { "\{path}/\{name}" }
        collect_source_files(child, out)
      }
    }
    Regular =>
      if path.has_suffix(".mbt") &&
        !path.has_suffix("_test.mbt") &&
        !path.has_suffix("_wbtest.mbt") {
        out.push(path)
      }
    _ => ()
  }
}

///|
/// Default source roots analyzed by the quality tools.
pub fn default_source_paths() -> Array[String] {
  [
    "shared", "core", "runtime", "backend", "frontend", "console", "cmd/main", "mcp",
    "tools/quality", "tools/perf",
  ]
}
