///|
/// Default maximum JSON document size (UTF-16 code units / characters).
pub const DEFAULT_JSON_MAX_CHARS : Int32 = 1048576

///|
/// Default maximum JSON nesting depth.
pub const DEFAULT_JSON_MAX_DEPTH : Int32 = 64

///|
fn check_json_size(text : String, max_chars : Int32) -> Result[Unit, String] {
  if max_chars > 0 && text.length() > max_chars {
    Err("JSON document exceeds size limit of \{max_chars} characters")
  } else {
    Ok(())
  }
}

///|
fn advance_json_string_state(
  code : UInt16,
  escaped : Bool,
  in_string : Bool,
) -> (Bool, Bool) {
  if !in_string {
    (code == '"', false)
  } else if escaped {
    (true, false)
  } else if code == '\\' {
    (true, true)
  } else if code == '"' {
    (false, false)
  } else {
    (true, false)
  }
}

///|
fn update_json_depth(
  code : UInt16,
  depth : Int32,
  max_depth : Int32,
) -> Result[Int32, String] {
  if code == '{' || code == '[' {
    let next = depth + 1
    if max_depth > 0 && next > max_depth {
      Err("JSON nesting depth exceeds limit of \{max_depth}")
    } else {
      Ok(next)
    }
  } else if code == '}' || code == ']' {
    if depth <= 0 {
      Err("invalid JSON structure")
    } else {
      Ok(depth - 1)
    }
  } else {
    Ok(depth)
  }
}

///|
fn scan_json_structure(
  text : String,
  max_depth : Int32,
) -> Result[Unit, String] {
  let mut depth = 0
  let mut in_string = false
  let mut escaped = false
  for index = 0; index < text.length(); index = index + 1 {
    let code = text[index]
    if in_string || code == '"' {
      let (next_in_string, next_escaped) = advance_json_string_state(
        code, escaped, in_string,
      )
      in_string = next_in_string
      escaped = next_escaped
    } else {
      match update_json_depth(code, depth, max_depth) {
        Err(message) => return Err(message)
        Ok(next) => depth = next
      }
    }
  }
  if in_string {
    Err("invalid JSON string")
  } else {
    Ok(())
  }
}

///|
/// Validate JSON structural limits before parsing: document size and nesting
/// depth, ignoring brackets inside string literals and escaped characters.
pub fn validate_json_limits(
  text : String,
  max_chars : Int32,
  max_depth : Int32,
) -> Result[Unit, String] {
  match check_json_size(text, max_chars) {
    Err(message) => Err(message)
    Ok(_) => scan_json_structure(text, max_depth)
  }
}

///|
/// Parse JSON after enforcing size and nesting-depth limits. Returns a safe
/// error string rather than leaking parser internals.
pub fn parse_json_limited(
  text : String,
  max_chars : Int32,
  max_depth : Int32,
) -> Result[Json, String] {
  match validate_json_limits(text, max_chars, max_depth) {
    Err(message) => Err(message)
    Ok(_) => {
      let parsed = @json.parse(text) catch { _ => return Err("invalid JSON") }
      Ok(parsed)
    }
  }
}
