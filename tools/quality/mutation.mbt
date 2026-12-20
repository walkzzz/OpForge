///|
/// A single mutation candidate: replace [start, end) in `file` with `new_text`.
#derive(Eq, Debug)
pub struct Mutant {
  file : String
  line : Int32
  start : Int32
  end : Int32
  old_text : String
  new_text : String
  operator : String
}

///|
fn parse_positive_int(text : String) -> Int32? {
  let value : Int32 = @string.from_str(text) catch { _ => return None }
  if value >= 0 {
    Some(value)
  } else {
    None
  }
}

///|
fn mutate_number(text : String) -> String? {
  if text.contains(".") {
    return None
  }
  match parse_positive_int(text) {
    Some(value) => Some((value + 1).to_string())
    None => None
  }
}

///|
fn symbol_replacement(op : String) -> (String, String)? {
  match op {
    "==" => Some(("!=", "relational"))
    "!=" => Some(("==", "relational"))
    "<" => Some((">=", "relational"))
    "<=" => Some((">", "relational"))
    ">" => Some(("<=", "relational"))
    ">=" => Some(("<", "relational"))
    "&&" => Some(("||", "logical"))
    "||" => Some(("&&", "logical"))
    "+" => Some(("-", "arithmetic"))
    "-" => Some(("+", "arithmetic"))
    _ => None
  }
}

///|
fn mutation_for_token(tok : Token) -> (String, String)? {
  match tok.kind {
    Sym(op) => symbol_replacement(op)
    Ident("true") => Some(("false", "boolean"))
    Ident("false") => Some(("true", "boolean"))
    Number(text) =>
      match mutate_number(text) {
        Some(next) => Some((next, "number"))
        None => None
      }
    Str(_) => Some(("\"mutated\"", "string"))
    Ident(_) => None
  }
}

///|
/// Generate mutation candidates for a MoonBit source file.
/// Supports comparison/logical/arithmetic operator swaps, boolean flips,
/// integer increment and string literal replacement.
pub fn collect_mutants(file : String, source : String) -> Array[Mutant] {
  let tokens = tokenize(source)
  let mutants : Array[Mutant] = []
  for tok in tokens {
    let old_text = source[tok.start:tok.end].to_owned()
    match mutation_for_token(tok) {
      Some((new_text, operator)) =>
        if new_text != old_text {
          mutants.push({
            file,
            line: tok.line,
            start: tok.start,
            end: tok.end,
            old_text,
            new_text,
            operator,
          })
        }
      None => ()
    }
  }
  mutants
}

///|
pub fn apply_mutant(source : String, mutant : Mutant) -> String {
  source[:mutant.start].to_owned() +
  mutant.new_text +
  source[mutant.end:].to_owned()
}
