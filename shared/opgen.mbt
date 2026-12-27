///|
/// Declarative override for one template parameter slot. Only the fields
/// that are set override the template slot defaults; the parameter type
/// always comes from the slot catalog.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OpGenParamDecl {
  name : String
  default_value : ParamValue?
  min_value : Double?
  max_value : Double?
  description : String?
}

///|
pub extend OpGenParamDecl with Eq::{not_equal, equal}

///|
pub extend OpGenParamDecl with Debug::{to_repr}

///|
pub extend OpGenParamDecl with ToJson::{to_json}

///|
pub extend OpGenParamDecl with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OpGenParamDecl::new(name : String) -> OpGenParamDecl {
  {
    name,
    default_value: None,
    min_value: None,
    max_value: None,
    description: None,
  }
}

///|
/// Request for template-driven operator generation.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OpGenRequest {
  template : String
  id : String
  name : String
  version : String
  category : String?
  modalities : Array[String]?
  description : String?
  tags : Array[String]?
  status : OperatorStatus?
  script_name : String?
  output_name : String?
  program : String?
  params : Array[OpGenParamDecl]
  timestamp_ms : Int64?
  auto_register : Bool?
}

///|
pub extend OpGenRequest with Eq::{not_equal, equal}

///|
pub extend OpGenRequest with Debug::{to_repr}

///|
pub extend OpGenRequest with ToJson::{to_json}

///|
pub extend OpGenRequest with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OpGenRequest::new(
  template : String,
  id : String,
  name : String,
  version : String,
) -> OpGenRequest {
  {
    template,
    id,
    name,
    version,
    category: None,
    modalities: None,
    description: None,
    tags: None,
    status: None,
    script_name: None,
    output_name: None,
    program: None,
    params: [],
    timestamp_ms: None,
    auto_register: None,
  }
}

///|
/// Decode an `OpGenRequest` from JSON. A missing `params` array means "no
/// parameter declarations" and is filled in before decoding.
pub fn opgen_request_from_json(json : Json) -> OpGenRequest? {
  let normalized = match json {
    Object(map) =>
      if map.contains("params") {
        json
      } else {
        let copy = map.copy()
        copy.set("params", Json::array([]))
        Json::object(copy)
      }
    _ => json
  }
  Some(@json.from_json(normalized)) catch {
    _ => None
  }
}

///|
/// Result of template-driven generation: descriptor + rendered Python script.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GeneratedOperator {
  descriptor : OperatorDescriptor
  template : String
  script_name : String
  output_name : String
  script : String
  script_path : String
}

///|
pub extend GeneratedOperator with Eq::{not_equal, equal}

///|
pub extend GeneratedOperator with Debug::{to_repr}

///|
pub extend GeneratedOperator with ToJson::{to_json}

///|
pub extend GeneratedOperator with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Internal template catalog entry: metadata + parameter slots + Python body.
priv struct GenTemplate {
  name : String
  category : String
  modalities : Array[String]
  tags : Array[String]
  description : String
  slots : Array[ParamSpec]
  result_lines : Array[String]
}

///|
fn gen_slot(
  name : String,
  param_type : ParamType,
  default_value : ParamValue?,
  min_value : Double?,
  max_value : Double?,
  description : String,
) -> ParamSpec {
  let required = match default_value {
    None => true
    Some(_) => false
  }
  {
    name,
    param_type,
    required,
    default_value,
    min_value,
    max_value,
    description,
  }
}

///|
/// Look up one template definition by name.
fn gen_template(template : String) -> GenTemplate? {
  if template == "text.affix" {
    Some({
      name: "text.affix",
      category: "text",
      modalities: ["text"],
      tags: ["text", "generated"],
      description: "Generated text operator from template text.affix",
      slots: [
        gen_slot(
          "prefix",
          ParamType::String,
          Some(ParamValue::StringValue("")),
          None,
          None,
          "Text prepended to the input",
        ),
        gen_slot(
          "suffix",
          ParamType::String,
          Some(ParamValue::StringValue("")),
          None,
          None,
          "Text appended to the input",
        ),
      ],
      result_lines: ["result = args.prefix + text + args.suffix"],
    })
  } else if template == "text.case" {
    Some({
      name: "text.case",
      category: "text",
      modalities: ["text"],
      tags: ["text", "generated"],
      description: "Generated text operator from template text.case",
      slots: [
        gen_slot(
          "mode",
          ParamType::Enum(["upper", "lower", "title"]),
          Some(ParamValue::EnumValue("upper")),
          None,
          None,
          "Case conversion mode",
        ),
      ],
      result_lines: [
        "if args.mode == 'upper':", "    result = text.upper()", "elif args.mode == 'title':",
        "    result = text.title()", "else:", "    result = text.lower()",
      ],
    })
  } else if template == "text.repeat" {
    Some({
      name: "text.repeat",
      category: "text",
      modalities: ["text"],
      tags: ["text", "generated"],
      description: "Generated text operator from template text.repeat",
      slots: [
        gen_slot(
          "times",
          ParamType::Int,
          None,
          Some(1.0),
          Some(100.0),
          "Number of repetitions",
        ),
        gen_slot(
          "separator",
          ParamType::String,
          Some(ParamValue::StringValue("\n")),
          None,
          None,
          "Separator between repetitions",
        ),
      ],
      result_lines: ["result = args.separator.join([text] * args.times)"],
    })
  } else if template == "text.replace" {
    Some({
      name: "text.replace",
      category: "text",
      modalities: ["text"],
      tags: ["text", "generated"],
      description: "Generated text operator from template text.replace",
      slots: [
        gen_slot(
          "search",
          ParamType::String,
          None,
          None,
          None,
          "Text to search for",
        ),
        gen_slot(
          "replacement",
          ParamType::String,
          Some(ParamValue::StringValue("")),
          None,
          None,
          "Replacement text",
        ),
      ],
      result_lines: ["result = text.replace(args.search, args.replacement)"],
    })
  } else {
    None
  }
}

///|
/// Sorted list of supported template names.
pub fn opgen_template_names() -> Array[String] {
  ["text.affix", "text.case", "text.repeat", "text.replace"]
}

///|
fn unknown_template_error(template : String) -> OpforgeError {
  OpforgeError::validation(
    "unknown template '\{template}'; available templates: \{opgen_template_names().join(", ")}",
  )
}

///|
fn has_slot(slots : Array[ParamSpec], name : String) -> Bool {
  for slot in slots {
    if slot.name == name {
      return true
    }
  }
  false
}

///|
fn find_decl(
  declarations : Array[OpGenParamDecl],
  name : String,
) -> OpGenParamDecl? {
  for decl in declarations {
    if decl.name == name {
      return Some(decl)
    }
  }
  None
}

///|
fn merge_slot_with_decl(slot : ParamSpec, decl : OpGenParamDecl?) -> ParamSpec {
  match decl {
    None => slot
    Some(d) => {
      let mut default_value = slot.default_value
      match d.default_value {
        Some(value) => default_value = Some(value)
        None => ()
      }
      let mut min_value = slot.min_value
      match d.min_value {
        Some(value) => min_value = Some(value)
        None => ()
      }
      let mut max_value = slot.max_value
      match d.max_value {
        Some(value) => max_value = Some(value)
        None => ()
      }
      let mut description = slot.description
      match d.description {
        Some(text) => if !text.trim().is_empty() { description = text }
        None => ()
      }
      let required = match default_value {
        None => true
        Some(_) => false
      }
      {
        name: slot.name,
        param_type: slot.param_type,
        required,
        default_value,
        min_value,
        max_value,
        description,
      }
    }
  }
}

///|
fn check_merged_slot(spec : ParamSpec) -> Result[Unit, OpforgeError] {
  match (spec.min_value, spec.max_value) {
    (Some(min_value), Some(max_value)) =>
      if min_value > max_value {
        return Err(
          OpforgeError::validation(
            "parameter '\{spec.name}': min_value \{min_value} must not exceed max_value \{max_value}",
          ),
        )
      }
    _ => ()
  }
  match spec.default_value {
    Some(value) =>
      match validate_param_value(spec, value) {
        Some(error) =>
          return Err(
            OpforgeError::validation(
              "parameter '\{spec.name}': \{error.message}",
            ),
          )
        None => ()
      }
    None => ()
  }
  Ok(())
}

///|
/// Derive the full parameter schema of a template, applying declarations
/// (defaults, tighter ranges, descriptions) on top of the template slots.
/// Slot type always comes from the template; `required` is derived from
/// whether a default value remains.
pub fn derive_param_specs(
  template : String,
  declarations : Array[OpGenParamDecl],
) -> Result[Array[ParamSpec], OpforgeError] {
  let tmpl = match gen_template(template) {
    Some(value) => value
    None => return Err(unknown_template_error(template))
  }
  let seen : Array[String] = []
  for decl in declarations {
    if !has_slot(tmpl.slots, decl.name) {
      return Err(
        OpforgeError::validation(
          "parameter '\{decl.name}' is not a slot of template '\{template}'",
        ),
      )
    }
    if seen.contains(decl.name) {
      return Err(
        OpforgeError::validation(
          "duplicate parameter declaration '\{decl.name}'",
        ),
      )
    }
    seen.push(decl.name)
  }
  let specs : Array[ParamSpec] = []
  for slot in tmpl.slots {
    let merged = merge_slot_with_decl(slot, find_decl(declarations, slot.name))
    match check_merged_slot(merged) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    specs.push(merged)
  }
  Ok(specs)
}

///|
fn is_id_char(code : UInt16) -> Bool {
  (code >= 'a' && code <= 'z') ||
  (code >= 'A' && code <= 'Z') ||
  (code >= '0' && code <= '9') ||
  code == '.' ||
  code == '_' ||
  code == '-'
}

///|
fn is_valid_id(id : String) -> Bool {
  let text = id.trim()
  if text.is_empty() || text != id || text.contains("..") {
    return false
  }
  for index = 0; index < text.length(); index = index + 1 {
    if !is_id_char(text[index]) {
      return false
    }
  }
  true
}

///|
fn is_valid_script_name(name : String) -> Bool {
  if name.is_empty() || name.contains("..") || !name.has_suffix(".py") {
    return false
  }
  for index = 0; index < name.length(); index = index + 1 {
    if !is_id_char(name[index]) {
      return false
    }
  }
  name.length() > 3
}

///|
/// Derive the default Python script file name from an operator id: every
/// character outside `[A-Za-z0-9]` becomes `_`, then `.py` is appended.
pub fn default_script_name(id : String) -> String {
  let text = id.trim()
  let builder = StringBuilder()
  for index = 0; index < text.length(); index = index + 1 {
    let code = text[index]
    let keep = (code >= 'a' && code <= 'z') ||
      (code >= 'A' && code <= 'Z') ||
      (code >= '0' && code <= '9')
    if keep {
      builder.write_string(text[index:index + 1].to_owned())
    } else {
      builder.write_string("_")
    }
  }
  builder.write_string(".py")
  builder.to_string()
}

///|
fn normalize_script_dir(raw : String) -> Result[String, OpforgeError] {
  let trimmed = raw.trim()
  if trimmed.is_empty() {
    return Err(OpforgeError::validation("script_dir must not be empty"))
  }
  if trimmed.contains("..") {
    return Err(OpforgeError::validation("script_dir must not contain '..'"))
  }
  if trimmed.contains("{") || trimmed.contains("}") {
    return Err(
      OpforgeError::validation(
        "script_dir must not contain placeholder braces '{' or '}'",
      ),
    )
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
  Ok(normalized[:end].to_owned())
}

///|
fn validate_program(raw : String) -> Result[String, OpforgeError] {
  let trimmed = raw.trim()
  if trimmed.is_empty() {
    return Err(OpforgeError::validation("program must not be empty"))
  }
  if trimmed.contains("{") || trimmed.contains("}") {
    return Err(
      OpforgeError::validation(
        "program must not contain placeholder braces '{' or '}'",
      ),
    )
  }
  Ok(trimmed.to_owned())
}

///|
fn invalid_output_name_error() -> OpforgeError {
  OpforgeError::validation(
    "invalid output_name: allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
  )
}

///|
fn is_valid_output_name_char(code : UInt16) -> Bool {
  // ASCII: [A-Za-z0-9._-]
  (code >= 97 && code <= 122) ||
  (code >= 65 && code <= 90) ||
  (code >= 48 && code <= 57) ||
  code == 46 ||
  code == 95 ||
  code == 45
}

///|
fn is_valid_output_name(value : String) -> Bool {
  let length = value.length()
  if length == 0 || length > 128 {
    return false
  }
  if value[0] == '.' || value.contains("..") {
    return false
  }
  for index = 0; index < length; index = index + 1 {
    if !is_valid_output_name_char(value[index]) {
      return false
    }
  }
  true
}

///|
/// Resolve the generated script's output file name. A missing value keeps the
/// historical `output.txt` default; explicit names must be a single safe file
/// name (no path separators, no leading dot, no `..`, at most 128 chars).
fn resolve_output_name(raw : String?) -> Result[String, OpforgeError] {
  match raw {
    None => Ok("output.txt")
    Some(value) =>
      if is_valid_output_name(value) {
        Ok(value)
      } else {
        Err(invalid_output_name_error())
      }
  }
}

///|
fn control_escape(code : UInt16) -> String {
  let digits = "0123456789abcdef"
  let hi = ((code >> 4) & 0xF).to_int()
  let lo = (code & 0xF).to_int()
  "\\x" + digits[hi:hi + 1].to_owned() + digits[lo:lo + 1].to_owned()
}

///|
/// Render a Python single-quoted string literal.
fn py_quote(text : String) -> String {
  let builder = StringBuilder()
  builder.write_string("'")
  let mut chunk_start = 0
  for index = 0; index < text.length(); index = index + 1 {
    let code = text[index]
    let escape : String? = if code == '\\' {
      Some("\\\\")
    } else if code == '\'' {
      Some("\\'")
    } else if code == '\n' {
      Some("\\n")
    } else if code == '\r' {
      Some("\\r")
    } else if code == '\t' {
      Some("\\t")
    } else if code < 0x20 {
      Some(control_escape(code))
    } else {
      None
    }
    match escape {
      Some(seq) => {
        if index > chunk_start {
          builder.write_string(text[chunk_start:index].to_owned())
        }
        builder.write_string(seq)
        chunk_start = index + 1
      }
      None => ()
    }
  }
  if text.length() > chunk_start {
    builder.write_string(text[chunk_start:].to_owned())
  }
  builder.write_string("'")
  builder.to_string()
}

///|
/// Render a parameter value as a Python literal (used for argparse defaults).
fn py_literal(value : ParamValue) -> String {
  match value {
    StringValue(text) => py_quote(text)
    EnumValue(text) => py_quote(text)
    PathValue(path) => py_quote(path)
    IntValue(number) => "\{number}"
    FloatValue(number) => "\{number}"
    BoolValue(flag) => if flag { "True" } else { "False" }
    JsonValue(json) => py_quote(json.stringify())
  }
}

///|
/// Render one `parser.add_argument(...)` line for a derived parameter spec.
fn python_add_argument(spec : ParamSpec) -> String {
  let builder = StringBuilder()
  builder.write_string("parser.add_argument('--")
  builder.write_string(spec.name)
  builder.write_string("'")
  match spec.param_type {
    Int => builder.write_string(", type=int")
    Float => builder.write_string(", type=float")
    Enum(options) => {
      builder.write_string(", choices=[")
      for index, option in options {
        if index > 0 {
          builder.write_string(", ")
        }
        builder.write_string(py_quote(option))
      }
      builder.write_string("]")
    }
    _ => ()
  }
  match spec.default_value {
    Some(value) => {
      builder.write_string(", default=")
      builder.write_string(py_literal(value))
    }
    None => builder.write_string(", required=True")
  }
  builder.write_string(")")
  builder.to_string()
}

///|
/// Render the complete Python 3 script (standard library only) for a
/// generated operator. The script follows the opforge external adapter
/// protocol: read the first regular file in OPFORGE_INPUT_DIR, write the
/// transformed text to output.txt in OPFORGE_OUTPUT_DIR, exit 0 on success.
fn render_script(
  id : String,
  version : String,
  template : String,
  description : String,
  output_name : String,
  params : Array[ParamSpec],
  result_lines : Array[String],
) -> String {
  let b = StringBuilder()
  b.write_string("#!/usr/bin/env python3\n")
  b.write_string("\"\"\"")
  b.write_string(id)
  b.write_string("@")
  b.write_string(version)
  b.write_string(" generated by opforge operator generate.\n\nTemplate: ")
  b.write_string(template)
  b.write_string(
    "\nReads the first regular file in OPFORGE_INPUT_DIR (sorted by name),\ntransforms the text and writes ",
  )
  b.write_string(output_name)
  b.write_string(" in OPFORGE_OUTPUT_DIR.\n\"\"\"\n")
  b.write_string("import argparse\nimport os\nimport sys\n\n\n")
  b.write_string("def build_parser():\n")
  b.write_string("    parser = argparse.ArgumentParser(description=")
  b.write_string(py_quote(description))
  b.write_string(")\n")
  for spec in params {
    b.write_string("    ")
    b.write_string(python_add_argument(spec))
    b.write_string("\n")
  }
  b.write_string("    return parser\n\n\n")
  b.write_string("def read_input(input_dir):\n")
  b.write_string("    for name in sorted(os.listdir(input_dir)):\n")
  b.write_string("        path = os.path.join(input_dir, name)\n")
  b.write_string("        if os.path.isfile(path):\n")
  b.write_string(
    "            with open(path, 'r', encoding='utf-8') as handle:\n",
  )
  b.write_string("                return handle.read()\n")
  b.write_string("    return ''\n\n\n")
  b.write_string("def transform(text, args):\n")
  for line in result_lines {
    b.write_string("    ")
    b.write_string(line)
    b.write_string("\n")
  }
  b.write_string("    return result\n\n\n")
  b.write_string("def main():\n")
  b.write_string("    args = build_parser().parse_args()\n")
  b.write_string("    input_dir = os.environ.get('OPFORGE_INPUT_DIR', '')\n")
  b.write_string("    output_dir = os.environ.get('OPFORGE_OUTPUT_DIR', '')\n")
  b.write_string("    if not input_dir or not output_dir:\n")
  b.write_string(
    "        print('missing OPFORGE_INPUT_DIR/OPFORGE_OUTPUT_DIR', file=sys.stderr)\n",
  )
  b.write_string("        return 2\n")
  b.write_string("    output = transform(read_input(input_dir), args)\n")
  b.write_string("    os.makedirs(output_dir, exist_ok=True)\n")
  b.write_string("    with open(os.path.join(output_dir, ")
  b.write_string(py_quote(output_name))
  b.write_string("), 'w', encoding='utf-8') as handle:\n")
  b.write_string("        handle.write(output)\n")
  b.write_string("    return 0\n\n\n")
  b.write_string("if __name__ == '__main__':\n")
  b.write_string("    sys.exit(main())\n")
  b.to_string()
}

///|
fn join_script_path(dir : String, script_name : String) -> String {
  if dir == "/" {
    "/" + script_name
  } else {
    dir + "/" + script_name
  }
}

///|
fn[T] or_else(value : T?, fallback : T) -> T {
  match value {
    Some(inner) => inner
    None => fallback
  }
}

///|
/// Generate an operator from a template request: derive the parameter schema,
/// build the `Process` descriptor and render the Python script. Pure and
/// deterministic: identical requests produce identical results.
pub fn generate_operator(
  request : OpGenRequest,
  script_dir : String,
) -> Result[GeneratedOperator, OpforgeError] {
  let params = match derive_param_specs(request.template, request.params) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let tmpl = match gen_template(request.template) {
    Some(value) => value
    None => return Err(unknown_template_error(request.template))
  }
  if !is_valid_id(request.id) {
    return Err(
      OpforgeError::validation(
        "invalid operator id '\{request.id}': allowed characters are [A-Za-z0-9._-] and '..' is not allowed",
      ),
    )
  }
  let op_name = request.name.trim().to_owned()
  if op_name.is_empty() {
    return Err(OpforgeError::validation("operator name must not be empty"))
  }
  let version = request.version.trim().to_owned()
  if version.is_empty() {
    return Err(OpforgeError::validation("operator version must not be empty"))
  }
  let script_name = match request.script_name {
    Some(value) => value
    None => default_script_name(request.id)
  }
  if !is_valid_script_name(script_name) {
    return Err(
      OpforgeError::validation(
        "invalid script_name '\{script_name}': allowed characters are [A-Za-z0-9._-], must end with '.py' and must not contain '..'",
      ),
    )
  }
  let output_name = match resolve_output_name(request.output_name) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let normalized_dir = match normalize_script_dir(script_dir) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let program = match validate_program(or_else(request.program, "python")) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let status = or_else(request.status, OperatorStatus::Active)
  if status == OperatorStatus::Deprecated {
    return Err(
      OpforgeError::validation(
        "status 'Deprecated' is not allowed for generated operators",
      ),
    )
  }
  let timestamp = or_else(request.timestamp_ms, 0L)
  let script_path = join_script_path(normalized_dir, script_name)
  let category = or_else(request.category, tmpl.category)
  let modalities = match request.modalities {
    Some(value) => value
    None => tmpl.modalities
  }
  let description = or_else(request.description, tmpl.description)
  let tags = match request.tags {
    Some(value) => value
    None => tmpl.tags
  }
  let command_args : Array[String] = [script_path]
  for spec in params {
    command_args.push("--" + spec.name)
    command_args.push("{param." + spec.name + "}")
  }
  let descriptor : OperatorDescriptor = {
    ..OperatorDescriptor::new(request.id, op_name, version),
    category,
    modalities,
    description,
    tags,
    runtime_kind: RuntimeKind::Process,
    params,
    capabilities: Capabilities::new(true, false),
    status,
    created_at: timestamp,
    updated_at: timestamp,
    process_command: Some({ program, args: command_args, }),
  }
  let script = render_script(
    request.id,
    version,
    tmpl.name,
    description,
    output_name,
    params,
    tmpl.result_lines,
  )
  Ok({
    descriptor,
    template: tmpl.name,
    script_name,
    output_name,
    script,
    script_path,
  })
}
