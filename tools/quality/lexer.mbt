///|
/// Token kinds produced by the lightweight MoonBit source lexer.
#derive(Eq, Debug)
pub enum TokenKind {
  Ident(String)
  Number(String)
  Str(String)
  Sym(String)
}

///|
/// A token with its source span and start line (1-based).
#derive(Eq, Debug)
pub struct Token {
  kind : TokenKind
  start : Int32
  end : Int32
  line : Int32
}

///|
fn is_ident_start(c : UInt16) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_continue(c : UInt16) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn is_digit(c : UInt16) -> Bool {
  c >= '0' && c <= '9'
}

///|
struct Lexer {
  src : String
  n : Int32
  tokens : Array[Token]
  mut i : Int32
  mut line : Int32
}

///|
fn Lexer::push(
  self : Lexer,
  kind : TokenKind,
  start : Int32,
  end : Int32,
  line : Int32,
) -> Unit {
  self.tokens.push({ kind, start, end, line, })
}

///|
fn Lexer::consume_whitespace(self : Lexer) -> Bool {
  let c = self.src[self.i]
  if c == '\n' {
    self.line += 1
    self.i += 1
    true
  } else if c == ' ' || c == '\t' || c == '\r' {
    self.i += 1
    true
  } else {
    false
  }
}

///|
fn Lexer::cursor(self : Lexer) -> UInt16 {
  self.src[self.i]
}

///|
fn Lexer::has_next(self : Lexer) -> Bool {
  self.i + 1 < self.n
}

///|
fn Lexer::skip_line_comment(self : Lexer) -> Bool {
  if !(self.cursor() == '/' && self.has_next() && self.src[self.i + 1] == '/') {
    return false
  }
  self.i += 2
  while self.i < self.n && self.src[self.i] != '\n' {
    self.i += 1
  }
  true
}

///|
fn Lexer::skip_block_comment(self : Lexer) -> Bool {
  if !(self.cursor() == '/' && self.has_next() && self.src[self.i + 1] == '*') {
    return false
  }
  self.i += 2
  while self.i + 1 < self.n &&
        !(self.src[self.i] == '*' && self.src[self.i + 1] == '/') {
    if self.src[self.i] == '\n' {
      self.line += 1
    }
    self.i += 1
  }
  self.i = if self.i + 1 < self.n { self.i + 2 } else { self.n }
  true
}

///|
fn Lexer::skip_multiline_string(self : Lexer) -> Bool {
  let c = self.cursor()
  if !((c == '#' || c == '$') && self.has_next() && self.src[self.i + 1] == '|') {
    return false
  }
  self.i += 2
  while self.i < self.n && self.src[self.i] != '\n' {
    self.i += 1
  }
  true
}

///|
fn Lexer::skip_until(
  self : Lexer,
  quote : UInt16,
  count_newline : Bool,
) -> Unit {
  while self.i < self.n {
    let d = self.src[self.i]
    if d == '\\' {
      self.i += 2
      continue
    }
    if d == quote {
      self.i += 1
      break
    }
    if count_newline && d == '\n' {
      self.line += 1
    }
    self.i += 1
  }
}

///|
fn Lexer::scan_string(self : Lexer) -> Unit {
  let start = self.i
  let start_line = self.line
  self.i += 1
  self.skip_until('"', true)
  let end = if self.i > self.n { self.n } else { self.i }
  self.push(Str(self.src[start:end].to_owned()), start, end, start_line)
}

///|
fn Lexer::scan_char(self : Lexer) -> Unit {
  self.i += 1
  self.skip_until('\'', false)
}

///|
fn Lexer::scan_ident(self : Lexer) -> Unit {
  let start = self.i
  self.i += 1
  while self.i < self.n && is_ident_continue(self.src[self.i]) {
    self.i += 1
  }
  let end = self.i
  self.push(Ident(self.src[start:end].to_owned()), start, end, self.line)
}

///|
fn Lexer::scan_number(self : Lexer) -> Unit {
  let start = self.i
  self.i += 1
  while self.i < self.n && is_digit(self.src[self.i]) {
    self.i += 1
  }
  let has_fraction = self.i + 1 < self.n &&
    self.src[self.i] == '.' &&
    is_digit(self.src[self.i + 1])
  if has_fraction {
    self.i += 2
    while self.i < self.n && is_digit(self.src[self.i]) {
      self.i += 1
    }
  }
  let end = self.i
  self.push(Number(self.src[start:end].to_owned()), start, end, self.line)
}

///|
fn is_two_char_symbol(pair : String) -> Bool {
  match pair {
    "=="
    | "!="
    | "<="
    | ">="
    | "&&"
    | "||"
    | "=>"
    | "->"
    | "+="
    | "-="
    | "*="
    | "/="
    | "::"
    | ".."
    | "?." => true
    _ => false
  }
}

///|
fn Lexer::scan_symbol(self : Lexer) -> Unit {
  let start = self.i
  let mut sym_len = 1
  if self.has_next() {
    let pair = self.src[self.i:self.i + 2].to_owned()
    if is_two_char_symbol(pair) {
      sym_len = 2
    }
  }
  let end = start + sym_len
  self.push(Sym(self.src[start:end].to_owned()), start, end, self.line)
  self.i = end
}

///|
fn Lexer::run(self : Lexer) -> Unit {
  while self.i < self.n {
    if self.consume_whitespace() {
      continue
    }
    if self.skip_line_comment() {
      continue
    }
    if self.skip_block_comment() {
      continue
    }
    if self.skip_multiline_string() {
      continue
    }
    let c = self.cursor()
    if c == '"' {
      self.scan_string()
      continue
    }
    if c == '\'' {
      self.scan_char()
      continue
    }
    if is_ident_start(c) {
      self.scan_ident()
      continue
    }
    if is_digit(c) {
      self.scan_number()
      continue
    }
    self.scan_symbol()
  }
}

///|
/// Tokenize MoonBit source, skipping comments and character literals while
/// keeping string literal tokens (mutation testing mutates them).
pub fn tokenize(src : String) -> Array[Token] {
  let lex = Lexer::{ src, n: src.length(), tokens: [], i: 0, line: 1, }
  lex.run()
  lex.tokens
}
