///|
const KNOWLEDGE_RESOURCE_PREFIX : String = "opforge://knowledge/"

///|
const KNOWLEDGE_FILE_RESOURCE_PREFIX : String = "opforge://knowledge/file/"

///|
const LOCAL_KNOWLEDGE_DESCRIPTION : String = "OpForge local knowledge document"

///|
const SHIPPED_KNOWLEDGE_DESCRIPTION : String = "Shipped OpForge knowledge document"

///|
const OPFORGE_SKILL_PROMPT : String = "opforge-skill"

///|
const OPFORGE_RULES_PROMPT : String = "opforge-rules"

///|
const OPFORGE_SKILL_DESCRIPTION : String = "OpForge Agent Skill: use OpForge MCP tools for operators, pipelines, logs and citation-grounded local knowledge retrieval."

///|
const OPFORGE_RULES_DESCRIPTION : String = "OpForge Agent Rules (R1-R5): tool truthfulness, citation, validation-first execution, privacy and capability boundaries."

///|
/// Resolve the root that holds `skills/opforge/` and `knowledge/`. The
/// `OPFORGE_AGENT_ROOT` environment variable wins; otherwise the current
/// working directory is used.
fn resolve_agent_root() -> String {
  match @env.get_env_var("OPFORGE_AGENT_ROOT") {
    Some(value) => {
      let trimmed = value.trim()
      if trimmed.is_empty() {
        current_agent_root_fallback()
      } else {
        trimmed.to_owned()
      }
    }
    None => current_agent_root_fallback()
  }
}

///|
fn current_agent_root_fallback() -> String {
  match @env.current_dir() {
    Some(value) => value
    None => "."
  }
}

///|
fn agent_join(base : String, child : String) -> String {
  if base.is_empty() {
    child
  } else if base.has_suffix("/") || base.has_suffix("\\") {
    "\{base}\{child}"
  } else {
    "\{base}/\{child}"
  }
}

///|
async fn read_agent_text(path : String) -> String? {
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return None
  }
  let text : String? = Some(@fs.read_text(path)) catch { _ => None }
  text
}

///|
/// Whether a file name is a flat safe Markdown name under `knowledge/`.
fn is_safe_markdown_name(name : String) -> Bool {
  name.has_suffix(".md") &&
  name.length() > 3 &&
  !name.has_prefix(".") &&
  !name.contains("..") &&
  @runtime.is_safe_component(name)
}

///|
fn markdown_title(content : String, fallback : String) -> String {
  for raw_line in content.split("\n") {
    let line = raw_line.trim()
    if line.has_prefix("# ") {
      let title = line[2:].trim()
      if !title.is_empty() {
        return title.to_owned()
      }
    }
  }
  fallback
}

///|
fn resource_entry(
  uri : String,
  name : String,
  title : String,
  description : String,
  mime_type : String,
) -> Json {
  {
    "uri": uri,
    "name": name,
    "title": title,
    "description": description,
    "mimeType": mime_type,
  }
}

///|
fn resource_content(uri : String, mime_type : String, text : String) -> Json {
  { "uri": uri, "mimeType": mime_type, "text": text }
}

///|
fn resource_contents_payload(
  uri : String,
  mime_type : String,
  text : String,
) -> Json {
  { "contents": Json::array([resource_content(uri, mime_type, text)]) }
}

///|
async fn shipped_knowledge_entries(agent_root : String) -> Array[Json] {
  let dir = agent_join(agent_root, "knowledge")
  let names : Array[String] = @fs.readdir(dir, sort=true) catch { _ => [] }
  let items : Array[Json] = []
  for name in names {
    if is_safe_markdown_name(name) {
      let path = agent_join(dir, name)
      match read_agent_text(path) {
        Some(text) =>
          items.push(
            resource_entry(
              KNOWLEDGE_FILE_RESOURCE_PREFIX + name,
              "knowledge-file:" + name,
              markdown_title(text, name),
              SHIPPED_KNOWLEDGE_DESCRIPTION,
              "text/markdown",
            ),
          )
        None => ()
      }
    }
  }
  items
}

///|
async fn list_agent_resources(
  store : @runtime.FileOperatorStore,
) -> Result[Json, RpcFailure] {
  let docs = match @runtime.list_knowledge_documents(store.data_dir()) {
    Ok(value) => value
    Err(error) =>
      return Err({
        code: RPC_INTERNAL_ERROR,
        message: "failed to list knowledge resources: \{error.message}",
      })
  }
  let items : Array[Json] = []
  for doc in docs {
    let description = if !doc.source.trim().is_empty() {
      doc.source.trim().to_owned()
    } else {
      LOCAL_KNOWLEDGE_DESCRIPTION
    }
    items.push(
      resource_entry(
        KNOWLEDGE_RESOURCE_PREFIX + doc.id,
        "knowledge:" + doc.id,
        doc.title,
        description,
        "text/plain",
      ),
    )
  }
  let shipped = shipped_knowledge_entries(resolve_agent_root())
  for item in shipped {
    items.push(item)
  }
  Ok({ "resources": Json::array(items) })
}

///|
fn resource_not_found(uri : String) -> RpcFailure {
  { code: RPC_RESOURCE_NOT_FOUND, message: "Resource not found: \{uri}", }
}

///|
async fn read_stored_resource(
  store : @runtime.FileOperatorStore,
  uri : String,
  id : String,
) -> Result[Json, RpcFailure] {
  if !@shared.is_valid_knowledge_id(id) {
    return Err(resource_not_found(uri))
  }
  match @runtime.load_knowledge_document(store.data_dir(), id) {
    Ok(doc) => Ok(resource_contents_payload(uri, "text/plain", doc.content))
    Err(error) =>
      match error.code {
        @shared.ErrorCode::NotFound | @shared.ErrorCode::ValidationError =>
          Err(resource_not_found(uri))
        _ =>
          Err({
            code: RPC_INTERNAL_ERROR,
            message: "failed to read knowledge resource '\{id}'",
          })
      }
  }
}

///|
async fn read_shipped_resource(
  agent_root : String,
  uri : String,
  filename : String,
) -> Result[Json, RpcFailure] {
  if !is_safe_markdown_name(filename) {
    return Err(resource_not_found(uri))
  }
  let path = agent_join(agent_join(agent_root, "knowledge"), filename)
  match read_agent_text(path) {
    Some(text) => Ok(resource_contents_payload(uri, "text/markdown", text))
    None => Err(resource_not_found(uri))
  }
}

///|
async fn read_agent_resource(
  store : @runtime.FileOperatorStore,
  uri : String,
) -> Result[Json, RpcFailure] {
  if uri.has_prefix(KNOWLEDGE_FILE_RESOURCE_PREFIX) {
    let filename = uri[KNOWLEDGE_FILE_RESOURCE_PREFIX.length():].to_owned()
    read_shipped_resource(resolve_agent_root(), uri, filename)
  } else if uri.has_prefix(KNOWLEDGE_RESOURCE_PREFIX) {
    let id = uri[KNOWLEDGE_RESOURCE_PREFIX.length():].to_owned()
    read_stored_resource(store, uri, id)
  } else {
    Err(resource_not_found(uri))
  }
}

///|
fn optional_params_ok(
  params : Json?,
  method_name : String,
) -> Result[Unit, RpcFailure] {
  match params {
    None | Some(Null) | Some(Object(_)) => Ok(())
    _ =>
      Err({
        code: RPC_INVALID_PARAMS,
        message: "\{method_name} params must be an object",
      })
  }
}

///|
fn required_object_params(
  params : Json?,
  method_name : String,
) -> Result[Map[String, Json], RpcFailure] {
  match params {
    Some(Object(map)) => Ok(map)
    None =>
      Err({
        code: RPC_INVALID_PARAMS,
        message: "\{method_name} requires params",
      })
    _ =>
      Err({
        code: RPC_INVALID_PARAMS,
        message: "\{method_name} params must be an object",
      })
  }
}

///|
async fn handle_resources_list(
  store : @runtime.FileOperatorStore,
  params : Json?,
) -> Result[Json, RpcFailure] {
  match optional_params_ok(params, "resources/list") {
    Err(error) => Err(error)
    Ok(_) => list_agent_resources(store)
  }
}

///|
async fn handle_resources_read(
  store : @runtime.FileOperatorStore,
  params : Json?,
) -> Result[Json, RpcFailure] {
  let obj = match required_object_params(params, "resources/read") {
    Err(error) => return Err(error)
    Ok(map) => map
  }
  let uri = match obj.get("uri") {
    Some(String(value)) if !value.trim().is_empty() => value.trim().to_owned()
    _ =>
      return Err({
        code: RPC_INVALID_PARAMS,
        message: "resources/read requires a non-empty uri",
      })
  }
  read_agent_resource(store, uri)
}

///|
fn prompt_definitions() -> Array[Json] {
  [
    {
      "name": OPFORGE_SKILL_PROMPT,
      "title": "OpForge Agent Skill",
      "description": OPFORGE_SKILL_DESCRIPTION,
    },
    {
      "name": OPFORGE_RULES_PROMPT,
      "title": "OpForge Agent Rules",
      "description": OPFORGE_RULES_DESCRIPTION,
    },
  ]
}

///|
fn handle_prompts_list(params : Json?) -> Result[Json, RpcFailure] {
  match optional_params_ok(params, "prompts/list") {
    Err(error) => Err(error)
    Ok(_) => Ok({ "prompts": Json::array(prompt_definitions()) })
  }
}

///|
fn prompt_arguments_ok(arguments : Json?) -> Result[Unit, RpcFailure] {
  match arguments {
    None | Some(Null) => Ok(())
    Some(Object(map)) =>
      if map.is_empty() {
        Ok(())
      } else {
        Err({
          code: RPC_INVALID_PARAMS,
          message: "prompts/get prompt does not accept arguments",
        })
      }
    Some(_) =>
      Err({
        code: RPC_INVALID_PARAMS,
        message: "prompts/get arguments must be an object",
      })
  }
}

///|
fn prompt_source(name : String) -> Result[(String, String), RpcFailure] {
  match name {
    "opforge-skill" =>
      Ok(("skills/opforge/SKILL.md", OPFORGE_SKILL_DESCRIPTION))
    "opforge-rules" =>
      Ok(("skills/opforge/rules.md", OPFORGE_RULES_DESCRIPTION))
    _ => Err({ code: RPC_INVALID_PARAMS, message: "Unknown prompt: \{name}", })
  }
}

///|
async fn handle_prompts_get(params : Json?) -> Result[Json, RpcFailure] {
  let obj = match required_object_params(params, "prompts/get") {
    Err(error) => return Err(error)
    Ok(map) => map
  }
  let name = match obj.get("name") {
    Some(String(value)) if !value.trim().is_empty() => value.trim().to_owned()
    _ =>
      return Err({
        code: RPC_INVALID_PARAMS,
        message: "prompts/get requires a non-empty prompt name",
      })
  }
  match prompt_arguments_ok(obj.get("arguments")) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let (relative_path, description) = match prompt_source(name) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let path = agent_join(resolve_agent_root(), relative_path)
  let text = match read_agent_text(path) {
    Some(value) => value
    None =>
      return Err({
        code: RPC_INTERNAL_ERROR,
        message: "prompt source unavailable: \{name}",
      })
  }
  let content : Json = { "type": "text", "text": text }
  let message : Json = { "role": "user", "content": content }
  Ok({ "description": description, "messages": Json::array([message]) })
}
