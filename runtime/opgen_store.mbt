///|
/// Directory holding generated operator scripts under a data directory.
/// Non-schema artifact directory: safe to rebuild, not part of migrations.
/// Backslashes are normalized to `/` and trailing separators are stripped so
/// the result matches `@shared.generate_operator`'s normalized script paths.
pub fn generated_scripts_dir(data_dir : String) -> String {
  let trimmed = data_dir.trim()
  if trimmed.is_empty() {
    return "generated"
  }
  let builder = StringBuilder()
  for index = 0; index < trimmed.length(); index = index + 1 {
    let code = trimmed[index]
    if code == '\\' {
      builder.write_string("/")
    } else {
      builder.write_string(trimmed[index:index + 1].to_owned())
    }
  }
  let normalized = builder.to_string()
  let mut end = normalized.length()
  while end > 1 && normalized[end - 1] == '/' {
    end -= 1
  }
  let base = normalized[:end].to_owned()
  if base == "/" {
    "/generated"
  } else {
    "\{base}/generated"
  }
}

///|
/// Compose the on-disk path for a generated operator script.
pub fn generated_script_path(data_dir : String, script_name : String) -> String {
  "\{generated_scripts_dir(data_dir)}/\{script_name}"
}

///|
/// Persist a generated operator script under `<data_dir>/generated/`.
/// Idempotent for identical content; a different script already present under
/// the same name is rejected with CONFLICT rather than silently overwritten.
pub async fn save_generated_script(
  data_dir : String,
  script_name : String,
  script : String,
) -> Result[String, @shared.OpforgeError] {
  let dir = generated_scripts_dir(data_dir)
  let path = generated_script_path(data_dir, script_name)
  let mut mkdir_failure : String? = None
  @fs.mkdir(dir, recursive=true, allow_existing=true) catch {
    error =>
      mkdir_failure = Some(
        "failed to create generated scripts directory \{dir}: \{error}",
      )
  }
  match mkdir_failure {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let exists = @fs.exists(path) catch { _ => false }
  if exists {
    let mut read_failure : String? = None
    let existing = @fs.read_text(path) catch {
      error => {
        read_failure = Some("failed to read generated script \{path}: \{error}")
        ""
      }
    }
    match read_failure {
      Some(message) => return Err(@shared.OpforgeError::internal(message))
      None => ()
    }
    if existing == script {
      return Ok(path)
    }
    return Err(
      @shared.OpforgeError::conflict(
        "generated script '\{script_name}' already exists with different content",
      ),
    )
  }
  let mut write_failure : String? = None
  @fs.write_text(path, script) catch {
    error =>
      write_failure = Some("failed to write generated script \{path}: \{error}")
  }
  match write_failure {
    Some(message) => Err(@shared.OpforgeError::internal(message))
    None => Ok(path)
  }
}
