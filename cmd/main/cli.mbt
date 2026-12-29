///|
/// Options for `opforge run start`.
#derive(Eq, Debug)
pub(all) struct RunStartOptions {
  file : String?
  pipeline_id : String?
  run_id : String?
  timeout_ms : Int32?
  run_timeout_ms : Int32?
  max_retries : Int32?
  max_parallel_steps : Int32?
  worker_id : String?
}

///|
/// Options for `opforge run list`.
#derive(Eq, Debug)
pub(all) struct RunListOptions {
  status : String?
  pipeline_id : String?
  page : Int32?
  page_size : Int32?
}

///|
/// Options for `opforge run logs`.
#derive(Eq, Debug)
pub(all) struct RunLogsOptions {
  id : String
  offset : Int32?
  step : String?
}

///|
/// Options for `opforge operator generate`.
#derive(Eq, Debug)
pub(all) struct OperatorGenerateOptions {
  file : String
  register : Bool
}

///|
/// Options for `opforge analytics compositions`.
#derive(Eq, Debug)
pub(all) struct CompositionOptions {
  min_support : Int32?
  max_pattern_length : Int32?
  max_results : Int32?
}

///|
/// High-level CLI operation selected by argument parsing.
#derive(Eq, Debug)
pub enum CliOperation {
  PrintVersion
  OperatorList(Array[(String, String)])
  OperatorGet(String)
  OperatorGetVersion(String, String)
  OperatorRegister(String)
  OperatorGenerate(OperatorGenerateOptions)
  OperatorRegisterBatch(String)
  OperatorActivate(String, String)
  OperatorDeprecate(String, String)
  PipelineValidate(String)
  PipelineSave(String)
  PipelineSuggest(@shared.PipelineSuggestionRequest)
  PipelineList
  PipelineGet(String)
  PipelineDelete(String)
  RunStart(RunStartOptions)
  RunList(RunListOptions)
  RunGet(String)
  RunLogs(RunLogsOptions)
  RunCancel(String)
  WorkerRegister(String)
  WorkerList
  WorkerGet(String)
  WorkerHeartbeat(String)
  WorkerRemove(String)
  AnalyticsCompositions(CompositionOptions)
  KnowledgeIngest(String)
  KnowledgeSearch(@shared.KnowledgeSearchRequest)
  KnowledgeAnswer(@shared.KnowledgeAnswerRequest)
  KnowledgeHybridSearch(@shared.KnowledgeHybridSearchRequest)
  KnowledgeList
  KnowledgeListPage(@shared.KnowledgeListOptions)
  KnowledgeGet(String)
  KnowledgeDelete(String)
  KnowledgeBatchDelete(@shared.KnowledgeBatchDeleteRequest)
  KnowledgeStats
  KnowledgeExport(String?)
  KnowledgeImport(String, Bool)
  KnowledgePurge(@shared.KnowledgePurgeRequest)
}

///|
/// Fully parsed CLI invocation.
#derive(Eq, Debug)
pub(all) struct CliParsed {
  server : String
  json : Bool
  operation : CliOperation
}

///|
/// Parsed CLI outcome: runnable invocation, help/version text, or error text.
#derive(Eq, Debug)
pub enum CliParseOutcome {
  CliParsed(CliParsed)
  CliHelp(String)
  CliVersion(String)
  CliFailed(String)
}

///|
/// HTTP request description produced by the CLI request builder.
#derive(Eq, Debug)
pub(all) struct CliHttpRequest {
  http_method : String
  path : String
  body : String
}

///|
fn CliHttpRequest::new(
  http_method : String,
  path : String,
  body : String,
) -> CliHttpRequest {
  { http_method, path, body, }
}

///|
/// Default backend URL used by the CLI.
pub const DEFAULT_SERVER_URL : String = "http://127.0.0.1:8080"

///|
/// Resolve the server URL from the `--server` option, env var, or default.
pub fn resolve_server_url_from(
  cli_value : String?,
  env_value : String?,
) -> String {
  match trim_non_empty(cli_value) {
    Some(value) => strip_trailing_slashes(value)
    None =>
      match trim_non_empty(env_value) {
        Some(value) => strip_trailing_slashes(value)
        None => DEFAULT_SERVER_URL
      }
  }
}

///|
fn trim_non_empty(value : String?) -> String? {
  match value {
    Some(raw) => {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() {
        None
      } else {
        Some(trimmed)
      }
    }
    None => None
  }
}

///|
fn strip_trailing_slashes(url : String) -> String {
  let mut end = url.length()
  while end > 0 && url[end - 1] == '/' {
    end -= 1
  }
  if end == 0 {
    url
  } else {
    url[:end].to_owned()
  }
}

///|
/// Join the configured server URL with an API path.
pub fn build_url(server : String, path : String) -> String {
  let base = strip_trailing_slashes(server)
  if path.is_empty() {
    base
  } else if path.has_prefix("/") {
    "\{base}\{path}"
  } else {
    "\{base}/\{path}"
  }
}

///|
fn cli_option(
  name : String,
  long : String,
  about : String,
) -> @argparse.OptionArg {
  @argparse.OptionArg(name, long~, about~)
}

///|
fn cli_positional(name : String, about : String) -> @argparse.PositionArg {
  @argparse.PositionArg(name, about~)
}

///|
fn operator_command() -> @argparse.Command {
  @argparse.Command("operator", about="Manage operator descriptors", subcommands=[
    @argparse.Command("list", about="List operators", options=[
      cli_option("status", "status", "Filter by status"),
      cli_option("category", "category", "Filter by category"),
      cli_option("modality", "modality", "Filter by modality"),
      cli_option("tag", "tag", "Filter by tag"),
      cli_option("keyword", "keyword", "Search text"),
      cli_option("page", "page", "Page number"),
      cli_option("page_size", "page-size", "Page size"),
    ]),
    @argparse.Command(
      "get",
      about="Get the active version of an operator",
      positionals=[cli_positional("id", "Operator id")],
      options=[cli_option("version", "version", "Specific operator version")],
    ),
    @argparse.Command(
      "register",
      about="Register an operator from a JSON file",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Operator descriptor JSON file",
          required=true,
        ),
      ],
    ),
    @argparse.Command(
      "generate",
      about="Generate an operator from a template spec file",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Generation spec JSON file",
          required=true,
        ),
      ],
      flags=[
        @argparse.FlagArg(
          "register",
          long="register",
          about="Register the generated operator immediately",
        ),
      ],
    ),
    @argparse.Command(
      "register-batch",
      about="Register a batch of operator descriptors atomically",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Batch JSON file ({\"operators\": [...]})",
          required=true,
        ),
      ],
    ),
    @argparse.Command("activate", about="Activate an operator version", positionals=[
      cli_positional("id", "Operator id"),
      cli_positional("version", "Operator version"),
    ]),
    @argparse.Command("deprecate", about="Deprecate an operator version", positionals=[
      cli_positional("id", "Operator id"),
      cli_positional("version", "Operator version"),
    ]),
  ])
}

///|
fn pipeline_command() -> @argparse.Command {
  @argparse.Command("pipeline", about="Validate and manage pipelines", subcommands=[
    @argparse.Command("validate", about="Validate a pipeline definition file", options=[
      @argparse.OptionArg(
        "file",
        long="file",
        about="Pipeline definition JSON file",
        required=true,
      ),
    ]),
    @argparse.Command(
      "save",
      about="Save a pipeline definition (creates or updates)",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Pipeline definition JSON file",
          required=true,
        ),
      ],
    ),
    @argparse.Command("list", about="List saved pipelines"),
    @argparse.Command("get", about="Get a saved pipeline", positionals=[
      cli_positional("id", "Pipeline id"),
    ]),
    @argparse.Command("delete", about="Delete a saved pipeline", positionals=[
      cli_positional("id", "Pipeline id"),
    ]),
    @argparse.Command(
      "suggest",
      about="Suggest a draft pipeline from operator, composition and RAG evidence",
      options=[
        @argparse.OptionArg(
          "target",
          long="target",
          about="Natural-language goal for the draft pipeline",
          required=true,
        ),
        cli_option("pipeline_id", "pipeline-id", "Optional draft pipeline id"),
        cli_option("name", "name", "Optional draft pipeline name"),
        cli_option("max_operators", "max-operators", "Maximum operators (1..4)"),
        cli_option(
          "max_evidence", "max-evidence", "Maximum evidence entries (1..20)",
        ),
      ],
    ),
  ])
}

///|
fn knowledge_command() -> @argparse.Command {
  @argparse.Command("knowledge", about="Manage the local knowledge base", subcommands=[
    @argparse.Command(
      "ingest",
      about="Ingest or update a knowledge document from a JSON file",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Knowledge ingest request JSON file",
          required=true,
        ),
      ],
    ),
    @argparse.Command(
      "search",
      about="Search stored knowledge documents",
      positionals=[cli_positional("query", "Knowledge search query")],
      options=[cli_option("limit", "limit", "Maximum ranked chunks (1..20)")],
    ),
    @argparse.Command(
      "answer",
      about="Answer a question grounded in local knowledge",
      positionals=[cli_positional("question", "Knowledge question to answer")],
      options=[
        cli_option("limit", "limit", "Maximum cited evidence chunks (1..20)"),
      ],
    ),
    @argparse.Command(
      "hybrid-search",
      about="Search knowledge combining lexical and local embedding scores",
      positionals=[cli_positional("query", "Knowledge search query")],
      options=[
        cli_option("limit", "limit", "Maximum ranked chunks (1..20)"),
        cli_option(
          "alpha", "alpha", "Dense similarity weight between 0 and 1 (default 0.5)",
        ),
      ],
    ),
    @argparse.Command("list", about="List stored knowledge documents", options=[
      cli_option("page", "page", "Page number starting at 1"),
      cli_option("page_size", "page-size", "Documents per page (1..100)"),
      cli_option("tag", "tag", "Exact tag filter"),
    ]),
    @argparse.Command("get", about="Get one stored knowledge document", positionals=[
      cli_positional("id", "Knowledge document id"),
    ]),
    @argparse.Command("delete", about="Delete one stored knowledge document", positionals=[
      cli_positional("id", "Knowledge document id"),
    ]),
    @argparse.Command(
      "batch-delete",
      about="Delete multiple stored knowledge documents",
      options=[
        cli_option(
          "ids", "ids", "Comma-separated unique knowledge document ids (1..100)",
        ),
      ],
    ),
    @argparse.Command("stats", about="Show knowledge base statistics"),
    @argparse.Command(
      "export",
      about="Export stored knowledge documents as a portable bundle",
      options=[cli_option("tag", "tag", "Exact tag filter (1..64 characters)")],
    ),
    @argparse.Command(
      "import",
      about="Validate and import a portable knowledge export bundle",
      options=[
        @argparse.OptionArg(
          "file",
          long="file",
          about="Knowledge export bundle JSON file",
        ),
      ],
      flags=[
        @argparse.FlagArg(
          "overwrite",
          long="overwrite",
          about="Replace existing documents with the same id",
        ),
      ],
    ),
    @argparse.Command(
      "purge",
      about="Preview or delete knowledge documents by exact tag or all documents",
      options=[cli_option("tag", "tag", "Exact tag filter (1..64 characters)")],
      flags=[
        @argparse.FlagArg(
          "dry_run",
          long="dry-run",
          about="Preview matching ids without deleting any document",
        ),
        @argparse.FlagArg(
          "confirm",
          long="confirm",
          about="Confirm actual deletion (required unless --dry-run)",
        ),
      ],
    ),
  ])
}

///|
fn run_command() -> @argparse.Command {
  @argparse.Command("run", about="Submit and inspect pipeline runs", subcommands=[
    @argparse.Command("start", about="Start a pipeline run", options=[
      cli_option("file", "file", "Inline pipeline definition file"),
      cli_option("pipeline_id", "pipeline-id", "Saved pipeline id"),
      cli_option("run_id", "run-id", "Explicit run id"),
      cli_option("timeout_ms", "timeout-ms", "Per-step timeout in ms"),
      cli_option("run_timeout_ms", "run-timeout-ms", "Total run timeout in ms"),
      cli_option("max_retries", "max-retries", "Maximum step retries"),
      cli_option(
        "max_parallel_steps", "max-parallel-steps", "Maximum concurrent independent steps (default 1)",
      ),
      cli_option(
        "worker_id", "worker-id", "Registered worker id to route the run to",
      ),
    ]),
    @argparse.Command("list", about="List runs", options=[
      cli_option("status", "status", "Filter by run status"),
      cli_option("pipeline_id", "pipeline-id", "Filter by pipeline id"),
      cli_option("page", "page", "Page number"),
      cli_option("page_size", "page-size", "Page size"),
    ]),
    @argparse.Command("get", about="Get a run record", positionals=[
      cli_positional("id", "Run id"),
    ]),
    @argparse.Command(
      "logs",
      about="Read run or step logs",
      positionals=[cli_positional("id", "Run id")],
      options=[
        cli_option("offset", "offset", "Byte offset"),
        cli_option("step", "step", "Step id for per-step logs"),
      ],
    ),
    @argparse.Command("cancel", about="Request cancellation of a run", positionals=[
      cli_positional("id", "Run id"),
    ]),
  ])
}

///|
fn worker_command() -> @argparse.Command {
  @argparse.Command("worker", about="Register and manage execution workers", subcommands=[
    @argparse.Command("register", about="Register a worker", options=[
      cli_option("file", "file", "Worker descriptor file"),
    ]),
    @argparse.Command("list", about="List workers"),
    @argparse.Command("get", about="Get a worker", positionals=[
      cli_positional("id", "Worker id"),
    ]),
    @argparse.Command("heartbeat", about="Send a worker heartbeat", positionals=[
      cli_positional("id", "Worker id"),
    ]),
    @argparse.Command("remove", about="Remove a worker", positionals=[
      cli_positional("id", "Worker id"),
    ]),
  ])
}

///|
fn analytics_command() -> @argparse.Command {
  @argparse.Command(
    "analytics",
    about="Read-only analytics over saved definitions",
    subcommands=[
      @argparse.Command(
        "compositions",
        about="Mine frequent operator compositions from saved pipelines",
        options=[
          cli_option(
            "min_support", "min-support", "Minimum distinct pipelines containing a composition",
          ),
          cli_option(
            "max_pattern_length", "max-pattern-length", "Maximum operator sequence length (2..4)",
          ),
          cli_option(
            "max_results", "max-results", "Maximum recommendations returned (1..200)",
          ),
        ],
      ),
    ],
  )
}

///|
/// Build the root `opforge` argparse command.
pub fn cli_command() -> @argparse.Command {
  @argparse.Command(
    "opforge",
    about="opforge command line interface",
    flags=[
      @argparse.FlagArg(
        "json",
        long="json",
        about="Emit raw JSON API responses",
        global=true,
      ),
    ],
    options=[
      @argparse.OptionArg(
        "server",
        long="server",
        about="Backend server URL",
        global=true,
      ),
    ],
    subcommands=[
      @argparse.Command("version", about="Print version"),
      operator_command(),
      pipeline_command(),
      run_command(),
      worker_command(),
      analytics_command(),
      knowledge_command(),
    ],
  )
}

///|
fn value_of(m : @argparse.Matches, key : String) -> String? {
  match m.values.get(key) {
    Some(values) => if values.length() > 0 { Some(values[0]) } else { None }
    None => None
  }
}

///|
fn flag_of(m : @argparse.Matches, key : String) -> Bool {
  match m.flags.get(key) {
    Some(value) => value
    None => false
  }
}

///|
fn matches_chain(root : @argparse.Matches) -> Array[@argparse.Matches] {
  let chain : Array[@argparse.Matches] = [root]
  let mut current = root
  for ;; {
    match current.subcommand {
      Some((_, next)) => {
        chain.push(next)
        current = next
      }
      None => break
    }
  }
  chain
}

///|
fn subcommand_names(root : @argparse.Matches) -> Array[String] {
  let names : Array[String] = []
  let mut current = root
  for ;; {
    match current.subcommand {
      Some((name, next)) => {
        names.push(name)
        current = next
      }
      None => break
    }
  }
  names
}

///|
fn chain_flag(chain : Array[@argparse.Matches], key : String) -> Bool {
  for item in chain {
    if flag_of(item, key) {
      return true
    }
  }
  false
}

///|
fn chain_value(chain : Array[@argparse.Matches], key : String) -> String? {
  let mut result : String? = None
  for item in chain {
    match value_of(item, key) {
      Some(value) => result = Some(value)
      None => ()
    }
  }
  result
}

///|
fn parse_optional_int(
  leaf : @argparse.Matches,
  key : String,
  label : String,
) -> Result[Int32?, String] {
  match value_of(leaf, key) {
    None => Ok(None)
    Some(raw) => {
      let parsed : Int32? = Some(@string.parse_int(raw.trim())) catch {
        _ => None
      }
      match parsed {
        Some(value) => Ok(Some(value))
        None => Err("\{label} must be an integer")
      }
    }
  }
}

///|
fn parse_optional_double(
  leaf : @argparse.Matches,
  key : String,
  label : String,
) -> Result[Double?, String] {
  match value_of(leaf, key) {
    None => Ok(None)
    Some(raw) => {
      let parsed : Double? = Some(@string.parse_double(raw.trim())) catch {
        _ => None
      }
      match parsed {
        Some(value) => Ok(Some(value))
        None => Err("\{label} must be a number")
      }
    }
  }
}

///|
fn require_positional(
  leaf : @argparse.Matches,
  key : String,
) -> Result[String, String] {
  match trim_non_empty(value_of(leaf, key)) {
    Some(value) => Ok(value)
    None => Err("missing argument '\{key}'")
  }
}

///|
fn require_option(
  leaf : @argparse.Matches,
  key : String,
  label : String,
) -> Result[String, String] {
  match trim_non_empty(value_of(leaf, key)) {
    Some(value) => Ok(value)
    None => Err("missing required option \{label}")
  }
}

///|
fn parse_operator_list(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let query : Array[(String, String)] = []
  for key in ["status", "category", "modality", "tag", "keyword"] {
    match trim_non_empty(value_of(leaf, key)) {
      Some(value) => query.push((key, value))
      None => ()
    }
  }
  let page = match parse_optional_int(leaf, "page", "page") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let page_size = match parse_optional_int(leaf, "page_size", "page-size") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  match page {
    Some(value) => query.push(("page", "\{value}"))
    None => ()
  }
  match page_size {
    Some(value) => query.push(("page_size", "\{value}"))
    None => ()
  }
  Ok(OperatorList(query))
}

///|
fn parse_positional_pair(
  leaf : @argparse.Matches,
) -> Result[(String, String), String] {
  let id = match require_positional(leaf, "id") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let version = match require_positional(leaf, "version") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok((id, version))
}

///|
fn parse_run_start(leaf : @argparse.Matches) -> Result[CliOperation, String] {
  let file = trim_non_empty(value_of(leaf, "file"))
  let pipeline_id = trim_non_empty(value_of(leaf, "pipeline_id"))
  match (file, pipeline_id) {
    (None, None) => return Err("run start requires --file or --pipeline-id")
    (Some(_), Some(_)) =>
      return Err("run start accepts either --file or --pipeline-id, not both")
    _ => ()
  }
  let timeout_ms = match parse_optional_int(leaf, "timeout_ms", "timeout-ms") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let run_timeout_ms = match
    parse_optional_int(leaf, "run_timeout_ms", "run-timeout-ms") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let max_retries = match
    parse_optional_int(leaf, "max_retries", "max-retries") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let max_parallel_steps = match
    parse_optional_int(leaf, "max_parallel_steps", "max-parallel-steps") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  match max_parallel_steps {
    Some(value) if value <= 0 =>
      return Err("--max-parallel-steps must be a positive integer")
    _ => ()
  }
  Ok(
    RunStart({
      file,
      pipeline_id,
      run_id: trim_non_empty(value_of(leaf, "run_id")),
      timeout_ms,
      run_timeout_ms,
      max_retries,
      max_parallel_steps,
      worker_id: trim_non_empty(value_of(leaf, "worker_id")),
    }),
  )
}

///|
fn parse_run_list(leaf : @argparse.Matches) -> Result[CliOperation, String] {
  let page = match parse_optional_int(leaf, "page", "page") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let page_size = match parse_optional_int(leaf, "page_size", "page-size") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok(
    RunList({
      status: trim_non_empty(value_of(leaf, "status")),
      pipeline_id: trim_non_empty(value_of(leaf, "pipeline_id")),
      page,
      page_size,
    }),
  )
}

///|
fn parse_run_logs(leaf : @argparse.Matches) -> Result[CliOperation, String] {
  let id = match require_positional(leaf, "id") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let offset = match parse_optional_int(leaf, "offset", "offset") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok(RunLogs({ id, offset, step: trim_non_empty(value_of(leaf, "step")), }))
}

///|
fn parse_single_id(leaf : @argparse.Matches) -> Result[String, String] {
  require_positional(leaf, "id")
}

///|
fn parse_operator_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "list" => parse_operator_list(leaf)
    "get" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) =>
          match trim_non_empty(value_of(leaf, "version")) {
            Some(version) => Ok(OperatorGetVersion(id, version))
            None => Ok(OperatorGet(id))
          }
      }
    "register" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) => Ok(OperatorRegister(file))
      }
    "generate" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) =>
          Ok(OperatorGenerate({ file, register: flag_of(leaf, "register"), }))
      }
    "register-batch" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) => Ok(OperatorRegisterBatch(file))
      }
    "activate" =>
      match parse_positional_pair(leaf) {
        Err(message) => Err(message)
        Ok((id, version)) => Ok(OperatorActivate(id, version))
      }
    "deprecate" =>
      match parse_positional_pair(leaf) {
        Err(message) => Err(message)
        Ok((id, version)) => Ok(OperatorDeprecate(id, version))
      }
    _ => Err("unknown operator command: \{subcommand}")
  }
}

///|
fn parse_pipeline_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "validate" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) => Ok(PipelineValidate(file))
      }
    "save" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) => Ok(PipelineSave(file))
      }
    "list" => Ok(PipelineList)
    "get" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(PipelineGet(id))
      }
    "delete" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(PipelineDelete(id))
      }
    "suggest" => {
      let target = match require_option(leaf, "target", "--target") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      let max_operators = match
        parse_optional_int(leaf, "max_operators", "max-operators") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      let max_evidence = match
        parse_optional_int(leaf, "max_evidence", "max-evidence") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      Ok(
        PipelineSuggest({
          target,
          pipeline_id: trim_non_empty(value_of(leaf, "pipeline_id")),
          name: trim_non_empty(value_of(leaf, "name")),
          max_operators,
          max_evidence,
        }),
      )
    }
    _ => Err("unknown pipeline command: \{subcommand}")
  }
}

///|
fn parse_run_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "start" => parse_run_start(leaf)
    "list" => parse_run_list(leaf)
    "get" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(RunGet(id))
      }
    "logs" => parse_run_logs(leaf)
    "cancel" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(RunCancel(id))
      }
    _ => Err("unknown run command: \{subcommand}")
  }
}

///|
fn parse_worker_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "register" =>
      match require_option(leaf, "file", "--file") {
        Err(message) => Err(message)
        Ok(file) => Ok(WorkerRegister(file))
      }
    "list" => Ok(WorkerList)
    "get" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(WorkerGet(id))
      }
    "heartbeat" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(WorkerHeartbeat(id))
      }
    "remove" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(WorkerRemove(id))
      }
    _ => Err("unknown worker command: \{subcommand}")
  }
}

///|
fn parse_analytics_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "compositions" => {
      let min_support = match
        parse_optional_int(leaf, "min_support", "min-support") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      let max_pattern_length = match
        parse_optional_int(leaf, "max_pattern_length", "max-pattern-length") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      let max_results = match
        parse_optional_int(leaf, "max_results", "max-results") {
        Err(message) => return Err(message)
        Ok(value) => value
      }
      Ok(
        AnalyticsCompositions({ min_support, max_pattern_length, max_results, }),
      )
    }
    _ => Err("unknown analytics command: \{subcommand}")
  }
}

///|
fn parse_knowledge_search(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let query = match require_positional(leaf, "query") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let limit = match parse_optional_int(leaf, "limit", "limit") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok(KnowledgeSearch({ query, limit, }))
}

///|
fn parse_knowledge_answer(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let question = match require_positional(leaf, "question") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let limit = match parse_optional_int(leaf, "limit", "limit") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok(KnowledgeAnswer({ question, limit, }))
}

///|
fn parse_knowledge_hybrid_search(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let query = match require_positional(leaf, "query") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let limit = match parse_optional_int(leaf, "limit", "limit") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let alpha = match parse_optional_double(leaf, "alpha", "alpha") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  Ok(KnowledgeHybridSearch({ query, limit, alpha, }))
}

///|
fn parse_knowledge_list(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let page = match parse_optional_int(leaf, "page", "page") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let page_size = match parse_optional_int(leaf, "page_size", "page-size") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let tag = match value_of(leaf, "tag") {
    None => None
    Some(raw) =>
      match trim_non_empty(Some(raw)) {
        Some(value) => Some(value)
        None => return Err("tag must not be empty")
      }
  }
  if page is None && page_size is None && tag is None {
    return Ok(KnowledgeList)
  }
  match @shared.validate_knowledge_list_options(page, page_size, tag) {
    Err(error) => Err(error.message)
    Ok(options) => Ok(KnowledgeListPage(options))
  }
}

///|
fn parse_knowledge_batch_delete(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let raw = match require_option(leaf, "ids", "--ids") {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  let parts : Array[String] = raw
    .split(",")
    .map(fn(part) { part.to_owned() })
    .collect()
  let ids : Array[String] = []
  for part in parts {
    let trimmed = part.trim().to_owned()
    if trimmed.is_empty() {
      return Err("--ids must contain non-empty knowledge ids")
    }
    ids.push(trimmed)
  }
  match @shared.validate_knowledge_batch_delete_ids(ids) {
    Err(error) => Err(error.message)
    Ok(value) => Ok(KnowledgeBatchDelete({ ids: value, }))
  }
}

///|
fn parse_knowledge_export(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let raw = value_of(leaf, "tag")
  match @shared.normalize_knowledge_tag_filter(raw) {
    Err(error) => Err(error.message)
    Ok(tag) => Ok(KnowledgeExport(tag))
  }
}

///|
fn parse_knowledge_import(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match require_option(leaf, "file", "--file") {
    Err(message) => Err(message)
    Ok(file) => Ok(KnowledgeImport(file, flag_of(leaf, "overwrite")))
  }
}

///|
fn parse_knowledge_ingest(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match require_option(leaf, "file", "--file") {
    Err(message) => Err(message)
    Ok(file) => Ok(KnowledgeIngest(file))
  }
}

///|
fn parse_knowledge_purge(
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  let request : @shared.KnowledgePurgeRequest = {
    tag: value_of(leaf, "tag"),
    dry_run: Some(flag_of(leaf, "dry_run")),
    confirm: Some(flag_of(leaf, "confirm")),
  }
  match @shared.validate_knowledge_purge_request(request) {
    Err(error) => Err(error.message)
    Ok(options) =>
      Ok(
        KnowledgePurge({
          tag: options.tag,
          dry_run: Some(options.dry_run),
          confirm: Some(flag_of(leaf, "confirm")),
        }),
      )
  }
}

///|
fn parse_knowledge_operation(
  subcommand : String,
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match subcommand {
    "ingest" => parse_knowledge_ingest(leaf)
    "search" => parse_knowledge_search(leaf)
    "answer" => parse_knowledge_answer(leaf)
    "hybrid-search" => parse_knowledge_hybrid_search(leaf)
    "list" => parse_knowledge_list(leaf)
    "get" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(KnowledgeGet(id))
      }
    "delete" =>
      match parse_single_id(leaf) {
        Err(message) => Err(message)
        Ok(id) => Ok(KnowledgeDelete(id))
      }
    "batch-delete" => parse_knowledge_batch_delete(leaf)
    "stats" => Ok(KnowledgeStats)
    "export" => parse_knowledge_export(leaf)
    "import" => parse_knowledge_import(leaf)
    "purge" => parse_knowledge_purge(leaf)
    _ => Err("unknown knowledge command: \{subcommand}")
  }
}

///|
fn parse_operation(
  names : Array[String],
  leaf : @argparse.Matches,
) -> Result[CliOperation, String] {
  match names {
    ["version"] => Ok(PrintVersion)
    ["operator", subcommand] => parse_operator_operation(subcommand, leaf)
    ["pipeline", subcommand] => parse_pipeline_operation(subcommand, leaf)
    ["run", subcommand] => parse_run_operation(subcommand, leaf)
    ["worker", subcommand] => parse_worker_operation(subcommand, leaf)
    ["analytics", subcommand] => parse_analytics_operation(subcommand, leaf)
    ["knowledge", subcommand] => parse_knowledge_operation(subcommand, leaf)
    _ => Err("unknown command: \{names.join(" ")}")
  }
}

///|
fn parse_matches(
  matches : @argparse.Matches,
  env_server : String?,
) -> CliParseOutcome {
  let chain = matches_chain(matches)
  let leaf = chain[chain.length() - 1]
  let server = resolve_server_url_from(chain_value(chain, "server"), env_server)
  let json = chain_flag(chain, "json")
  let names = subcommand_names(matches)
  if names.is_empty() {
    return CliFailed("missing command")
  }
  match parse_operation(names, leaf) {
    Err(message) => CliFailed(message)
    Ok(operation) => CliParsed({ server, json, operation, })
  }
}

///|
/// Parse CLI arguments into a pure invocation/outcome.
pub fn parse_cli(args : Array[String], env_server : String?) -> CliParseOutcome {
  let outcome = cli_command().parse_outcome(argv=args)
  match outcome {
    @argparse.ParseOutcome::Parsed(matches) =>
      parse_matches(matches, env_server)
    @argparse.ParseOutcome::Help(text) => CliHelp(text)
    @argparse.ParseOutcome::Version(text) => CliVersion(text)
    @argparse.ParseOutcome::Failed(error) => CliFailed(error.to_string())
  }
}

///|
fn operation_file_path(operation : CliOperation) -> String? {
  match operation {
    OperatorRegister(file) => Some(file)
    OperatorGenerate(options) => Some(options.file)
    OperatorRegisterBatch(file) => Some(file)
    PipelineValidate(file) => Some(file)
    PipelineSave(file) => Some(file)
    KnowledgeIngest(file) => Some(file)
    KnowledgeImport(file, _) => Some(file)
    RunStart(options) => options.file
    WorkerRegister(file) => Some(file)
    _ => None
  }
}

///|
fn query_path(base : String, query : Array[(String, String)]) -> String {
  if query.is_empty() {
    return base
  }
  let builder = StringBuilder()
  builder.write_string(base)
  builder.write_string("?")
  let mut first = true
  for pair in query {
    if !first {
      builder.write_string("&")
    }
    first = false
    builder.write_string(pair.0)
    builder.write_string("=")
    builder.write_string(pair.1)
  }
  builder.to_string()
}

///|
fn build_run_list_query(options : RunListOptions) -> Array[(String, String)] {
  let query : Array[(String, String)] = []
  match trim_non_empty(options.status) {
    Some(value) => query.push(("status", value))
    None => ()
  }
  match trim_non_empty(options.pipeline_id) {
    Some(value) => query.push(("pipeline_id", value))
    None => ()
  }
  match options.page {
    Some(value) => query.push(("page", "\{value}"))
    None => ()
  }
  match options.page_size {
    Some(value) => query.push(("page_size", "\{value}"))
    None => ()
  }
  query
}

///|
fn build_run_logs_query(options : RunLogsOptions) -> Array[(String, String)] {
  let query : Array[(String, String)] = []
  match options.offset {
    Some(value) => query.push(("offset", "\{value}"))
    None => ()
  }
  query
}

///|
fn build_run_start_body(
  options : RunStartOptions,
  file_body : String?,
) -> Result[String, String] {
  let base = @shared.RunRequest::new()
  let mut request : @shared.RunRequest = {
    ..base,
    run_id: options.run_id,
    pipeline_id: options.pipeline_id,
    timeout_ms: options.timeout_ms,
    run_timeout_ms: options.run_timeout_ms,
    max_retries: options.max_retries,
    max_parallel_steps: options.max_parallel_steps,
    worker_id: options.worker_id,
  }
  match options.file {
    Some(_) => {
      let text = match file_body {
        Some(value) => value
        None => return Err("missing pipeline file content")
      }
      let pipeline : @shared.PipelineDefinition? = Some(
        @json.from_json(@json.parse(text)),
      ) catch {
        _ => None
      }
      match pipeline {
        Some(value) => request = { ..request, pipeline: Some(value), }
        None =>
          return Err("run --file must contain a valid pipeline definition JSON")
      }
    }
    None => ()
  }
  Ok(request.to_json().stringify())
}

///|
fn require_file_content(
  operation : String,
  file_body : String?,
) -> Result[String, String] {
  match file_body {
    Some(value) => Ok(value)
    None => Err("missing file content for \{operation}")
  }
}

///|
fn build_operator_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    OperatorList(query) =>
      Ok(CliHttpRequest::new("GET", query_path("/api/v1/operators", query), ""))
    OperatorGet(id) =>
      Ok(CliHttpRequest::new("GET", "/api/v1/operators/\{id}", ""))
    OperatorGetVersion(id, version) =>
      Ok(
        CliHttpRequest::new(
          "GET",
          "/api/v1/operators/\{id}/versions/\{version}",
          "",
        ),
      )
    OperatorRegister(_) =>
      match require_file_content("operator register", file_body) {
        Err(message) => Err(message)
        Ok(body) => Ok(CliHttpRequest::new("POST", "/api/v1/operators", body))
      }
    OperatorGenerate(options) =>
      match require_file_content("operator generate", file_body) {
        Err(message) => Err(message)
        Ok(body) => {
          let json_opt : Json? = Some(@json.parse(body)) catch { _ => None }
          match json_opt {
            None =>
              Err(
                "generate spec must be a valid operator generation request JSON",
              )
            Some(json) =>
              match @shared.opgen_request_from_json(json) {
                None =>
                  Err(
                    "generate spec must be a valid operator generation request JSON",
                  )
                Some(request) => {
                  let payload : @shared.OpGenRequest = {
                    ..request,
                    auto_register: Some(options.register),
                  }
                  Ok(
                    CliHttpRequest::new(
                      "POST",
                      "/api/v1/operators/generate",
                      payload.to_json().stringify(),
                    ),
                  )
                }
              }
          }
        }
      }
    OperatorRegisterBatch(_) =>
      match require_file_content("operator register-batch", file_body) {
        Err(message) => Err(message)
        Ok(body) =>
          Ok(CliHttpRequest::new("POST", "/api/v1/operators/batch", body))
      }
    OperatorActivate(id, version) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/operators/\{id}/versions/\{version}/activate",
          "",
        ),
      )
    OperatorDeprecate(id, version) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/operators/\{id}/versions/\{version}/deprecate",
          "",
        ),
      )
    _ => Err("not an operator operation")
  }
}

///|
fn build_pipeline_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    PipelineValidate(_) =>
      match require_file_content("pipeline validate", file_body) {
        Err(message) => Err(message)
        Ok(body) =>
          Ok(CliHttpRequest::new("POST", "/api/v1/pipelines/validate", body))
      }
    PipelineSave(_) =>
      match require_file_content("pipeline save", file_body) {
        Err(message) => Err(message)
        Ok(body) => Ok(CliHttpRequest::new("POST", "/api/v1/pipelines", body))
      }
    PipelineList => Ok(CliHttpRequest::new("GET", "/api/v1/pipelines", ""))
    PipelineGet(id) =>
      Ok(CliHttpRequest::new("GET", "/api/v1/pipelines/\{id}", ""))
    PipelineDelete(id) =>
      Ok(CliHttpRequest::new("DELETE", "/api/v1/pipelines/\{id}", ""))
    PipelineSuggest(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/pipelines/suggest",
          request.to_json().stringify(),
        ),
      )
    _ => Err("not a pipeline operation")
  }
}

///|
fn build_knowledge_export_request(tag : String?) -> CliHttpRequest {
  let query : Array[(String, String)] = []
  match tag {
    Some(value) => query.push(("tag", value))
    None => ()
  }
  CliHttpRequest::new("GET", query_path("/api/v1/knowledge/export", query), "")
}

///|
fn build_knowledge_import_request(
  overwrite : Bool,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  let raw = match require_file_content("knowledge import", file_body) {
    Err(message) => return Err(message)
    Ok(value) => value
  }
  match parse_knowledge_export_bundle(raw) {
    Err(message) => Err(message)
    Ok(bundle) => {
      let request : @shared.KnowledgeImportRequest = {
        bundle,
        overwrite: Some(overwrite),
      }
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/import",
          request.to_json().stringify(),
        ),
      )
    }
  }
}

///|
fn build_knowledge_page_request(
  options : @shared.KnowledgeListOptions,
) -> CliHttpRequest {
  let query : Array[(String, String)] = [
    ("page", "\{options.page}"),
    ("page_size", "\{options.page_size}"),
  ]
  match options.tag {
    Some(tag) => query.push(("tag", tag))
    None => ()
  }
  CliHttpRequest::new("GET", query_path("/api/v1/knowledge/page", query), "")
}

///|
fn build_knowledge_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    KnowledgeIngest(_) =>
      match require_file_content("knowledge ingest", file_body) {
        Err(message) => Err(message)
        Ok(body) => Ok(CliHttpRequest::new("POST", "/api/v1/knowledge", body))
      }
    KnowledgeSearch(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/search",
          request.to_json().stringify(),
        ),
      )
    KnowledgeAnswer(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/answer",
          request.to_json().stringify(),
        ),
      )
    KnowledgeHybridSearch(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/hybrid-search",
          request.to_json().stringify(),
        ),
      )
    KnowledgeList => Ok(CliHttpRequest::new("GET", "/api/v1/knowledge", ""))
    KnowledgeListPage(options) => Ok(build_knowledge_page_request(options))
    KnowledgeGet(id) =>
      Ok(CliHttpRequest::new("GET", "/api/v1/knowledge/\{id}", ""))
    KnowledgeDelete(id) =>
      Ok(CliHttpRequest::new("DELETE", "/api/v1/knowledge/\{id}", ""))
    KnowledgeBatchDelete(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/batch-delete",
          request.to_json().stringify(),
        ),
      )
    KnowledgeStats =>
      Ok(CliHttpRequest::new("GET", "/api/v1/knowledge/stats", ""))
    KnowledgeExport(tag) => Ok(build_knowledge_export_request(tag))
    KnowledgeImport(_, overwrite) =>
      build_knowledge_import_request(overwrite, file_body)
    KnowledgePurge(request) =>
      Ok(
        CliHttpRequest::new(
          "POST",
          "/api/v1/knowledge/purge",
          request.to_json().stringify(),
        ),
      )
    _ => Err("not a knowledge operation")
  }
}

///|
fn build_run_logs_path(options : RunLogsOptions) -> String {
  match options.step {
    Some(step) => "/api/v1/runs/\{options.id}/steps/\{step}/logs"
    None => "/api/v1/runs/\{options.id}/logs"
  }
}

///|
fn build_run_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    RunStart(options) =>
      match build_run_start_body(options, file_body) {
        Err(message) => Err(message)
        Ok(body) => Ok(CliHttpRequest::new("POST", "/api/v1/runs", body))
      }
    RunList(options) =>
      Ok(
        CliHttpRequest::new(
          "GET",
          query_path("/api/v1/runs", build_run_list_query(options)),
          "",
        ),
      )
    RunGet(id) => Ok(CliHttpRequest::new("GET", "/api/v1/runs/\{id}", ""))
    RunLogs(options) =>
      Ok(
        CliHttpRequest::new(
          "GET",
          query_path(
            build_run_logs_path(options),
            build_run_logs_query(options),
          ),
          "",
        ),
      )
    RunCancel(id) =>
      Ok(CliHttpRequest::new("POST", "/api/v1/runs/\{id}/cancel", ""))
    _ => Err("not a run operation")
  }
}

///|
fn build_worker_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    WorkerRegister(_) =>
      match require_file_content("worker register", file_body) {
        Err(message) => Err(message)
        Ok(body) => Ok(CliHttpRequest::new("POST", "/api/v1/workers", body))
      }
    WorkerList => Ok(CliHttpRequest::new("GET", "/api/v1/workers", ""))
    WorkerGet(id) => Ok(CliHttpRequest::new("GET", "/api/v1/workers/\{id}", ""))
    WorkerHeartbeat(id) =>
      Ok(CliHttpRequest::new("POST", "/api/v1/workers/\{id}/heartbeat", ""))
    WorkerRemove(id) =>
      Ok(CliHttpRequest::new("DELETE", "/api/v1/workers/\{id}", ""))
    _ => Err("not a worker operation")
  }
}

///|
fn build_analytics_http_request(
  operation : CliOperation,
) -> Result[CliHttpRequest, String] {
  match operation {
    AnalyticsCompositions(options) => {
      let query : Array[(String, String)] = []
      match options.min_support {
        Some(value) => query.push(("min_support", "\{value}"))
        None => ()
      }
      match options.max_pattern_length {
        Some(value) => query.push(("max_pattern_length", "\{value}"))
        None => ()
      }
      match options.max_results {
        Some(value) => query.push(("max_results", "\{value}"))
        None => ()
      }
      Ok(
        CliHttpRequest::new(
          "GET",
          query_path("/api/v1/analytics/compositions", query),
          "",
        ),
      )
    }
    _ => Err("not an analytics operation")
  }
}

///|
/// Build an HTTP request for a CLI operation, using the loaded file body.
pub fn build_http_request(
  operation : CliOperation,
  file_body : String?,
) -> Result[CliHttpRequest, String] {
  match operation {
    PrintVersion => Err("version does not call the API")
    OperatorList(_)
    | OperatorGet(_)
    | OperatorGetVersion(_, _)
    | OperatorRegister(_)
    | OperatorGenerate(_)
    | OperatorRegisterBatch(_)
    | OperatorActivate(_, _)
    | OperatorDeprecate(_, _) =>
      build_operator_http_request(operation, file_body)
    PipelineValidate(_)
    | PipelineSave(_)
    | PipelineSuggest(_)
    | PipelineList
    | PipelineGet(_)
    | PipelineDelete(_) => build_pipeline_http_request(operation, file_body)
    RunStart(_) | RunList(_) | RunGet(_) | RunLogs(_) | RunCancel(_) =>
      build_run_http_request(operation, file_body)
    WorkerRegister(_)
    | WorkerList
    | WorkerGet(_)
    | WorkerHeartbeat(_)
    | WorkerRemove(_) => build_worker_http_request(operation, file_body)
    AnalyticsCompositions(_) => build_analytics_http_request(operation)
    KnowledgeIngest(_)
    | KnowledgeSearch(_)
    | KnowledgeAnswer(_)
    | KnowledgeHybridSearch(_)
    | KnowledgeList
    | KnowledgeListPage(_)
    | KnowledgeGet(_)
    | KnowledgeDelete(_)
    | KnowledgeBatchDelete(_)
    | KnowledgeStats
    | KnowledgeExport(_)
    | KnowledgeImport(_, _)
    | KnowledgePurge(_) => build_knowledge_http_request(operation, file_body)
  }
}

///|
/// Extract the pipeline id from a pipeline definition JSON document.
pub fn extract_pipeline_id(body : String) -> Result[String, String] {
  let parsed : @shared.PipelineDefinition? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match parsed {
    Some(pipeline) => Ok(pipeline.id)
    None => Err("pipeline file must contain a valid pipeline definition JSON")
  }
}

///|
/// Build the update request used when `pipeline save` hits an existing id.
pub fn build_pipeline_put_request(
  pipeline_id : String,
  body : String,
) -> CliHttpRequest {
  CliHttpRequest::new("PUT", "/api/v1/pipelines/\{pipeline_id}", body)
}

///|
/// Map an HTTP status code to the CLI exit code contract.
pub fn exit_code_for_status(status : Int32) -> Int32 {
  if status >= 200 && status < 300 {
    0
  } else if status >= 500 {
    3
  } else {
    1
  }
}

///|
/// Format a local/connection/argument error according to the output mode.
pub fn format_error_output(
  code : String,
  message : String,
  json_mode : Bool,
  exit_code : Int32,
) -> CliOutput {
  if json_mode {
    let payload : Json = {
      "ok": false,
      "error": { "code": code, "message": message },
    }
    { stdout: payload.stringify(), stderr: "", exit_code, }
  } else {
    { stdout: "", stderr: "opforge: \{message}", exit_code, }
  }
}

///|
/// Format a connection failure with the server already included in message.
pub fn format_connection_error(message : String, json_mode : Bool) -> CliOutput {
  format_error_output("CONNECTION_ERROR", message, json_mode, 3)
}

///|
/// Format version output for human and JSON modes.
pub fn format_version_output(json_mode : Bool) -> CliOutput {
  if json_mode {
    let payload : Json = { "version": @shared.OPFORGE_VERSION }
    { stdout: payload.stringify(), stderr: "", exit_code: 0, }
  } else {
    { stdout: version_text(), stderr: "", exit_code: 0, }
  }
}

///|
fn operator_status_text(status : @shared.OperatorStatus) -> String {
  match status {
    Draft => "draft"
    Active => "active"
    Deprecated => "deprecated"
  }
}

///|
fn run_status_text(status : @shared.RunStatus) -> String {
  match status {
    Pending => "pending"
    Running => "running"
    Succeeded => "succeeded"
    Failed => "failed"
    Cancelled => "cancelled"
  }
}

///|
fn operator_line(descriptor : @shared.OperatorDescriptor) -> String {
  "\{descriptor.id}@\{descriptor.version} \{operator_status_text(descriptor.status)} \{descriptor.name}"
}

///|
fn format_operator_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.OperatorDescriptor]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(descriptor) => operator_line(descriptor)
        None => body
      }
    None => body
  }
}

///|
fn format_generated_operator_body(registered : Bool, body : String) -> String {
  let response : @shared.ApiResponse[@shared.GeneratedOperator]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(generated) => {
          let descriptor = generated.descriptor
          let suffix = if registered { " registered" } else { "" }
          "generated operator \{descriptor.id}@\{descriptor.version} template=\{generated.template} script=\{generated.script_path}\{suffix}"
        }
        None => body
      }
    None => body
  }
}

///|
fn format_registered_batch_body(body : String) -> String {
  let response : @shared.ApiResponse[Array[@shared.OperatorDescriptor]]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(descriptors) => {
          let builder = StringBuilder()
          builder.write_string("total: \{descriptors.length()} registered")
          for descriptor in descriptors {
            builder.write_string("\noperator ")
            builder.write_string(operator_line(descriptor))
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_operator_list_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.OperatorListResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "total: \{result.total} (page \{result.page}, page_size \{result.page_size})",
          )
          for item in result.items {
            builder.write_string("\n")
            builder.write_string(operator_line(item))
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn validation_issue_line(
  label : String,
  issue : @shared.ValidationIssue,
) -> String {
  let step_text = match issue.step_id {
    Some(step_id) => " [\{step_id}]"
    None => ""
  }
  "\{label}: \{issue.code}\{step_text}: \{issue.message}"
}

///|
fn decode_validation_report(body : String) -> @shared.ValidationReport? {
  let response : @shared.ApiResponse[@shared.ValidationReport]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) => value.data
    None => None
  }
}

///|
fn format_validation_body(body : String) -> String {
  match decode_validation_report(body) {
    None => body
    Some(report) => {
      let builder = StringBuilder()
      if report.valid {
        builder.write_string("pipeline valid")
      } else {
        builder.write_string(
          "pipeline invalid: \{report.errors.length()} error(s), \{report.warnings.length()} warning(s)",
        )
      }
      for issue in report.errors {
        builder.write_string("\n")
        builder.write_string(validation_issue_line("error", issue))
      }
      for issue in report.warnings {
        builder.write_string("\n")
        builder.write_string(validation_issue_line("warning", issue))
      }
      builder.to_string()
    }
  }
}

///|
fn format_pipeline_named_body(label : String, body : String) -> String {
  let response : @shared.ApiResponse[@shared.PipelineDefinition]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(pipeline) =>
          "\{label} \{pipeline.id}: \{pipeline.name} (\{pipeline.steps.length()} steps)"
        None => body
      }
    None => body
  }
}

///|
fn format_pipeline_list_body(body : String) -> String {
  let response : @shared.ApiResponse[Array[@shared.PipelineDefinition]]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(pipelines) =>
          if pipelines.is_empty() {
            "no pipelines"
          } else {
            let builder = StringBuilder()
            for index, pipeline in pipelines {
              if index > 0 {
                builder.write_string("\n")
              }
              builder.write_string(
                "\{pipeline.id}: \{pipeline.name} (\{pipeline.steps.length()} steps)",
              )
            }
            builder.to_string()
          }
        None => body
      }
    None => body
  }
}

///|
fn run_summary_line(record : @shared.RunRecord) -> String {
  "run \{record.id} status=\{run_status_text(record.status)} pipeline=\{record.pipeline_id}"
}

///|
fn format_run_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.RunRecord]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(record) => {
          let builder = StringBuilder()
          builder.write_string(run_summary_line(record))
          for step in record.steps {
            builder.write_string(
              "\n  step \{step.step_id} status=\{run_status_text(step.status)} attempts=\{step.attempts}",
            )
            match step.error {
              Some(error) =>
                builder.write_string(" error=\{error.code}: \{error.message}")
              None => ()
            }
          }
          match record.error {
            Some(error) =>
              builder.write_string("\n  error: \{error.code}: \{error.message}")
            None => ()
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_run_list_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.RunListResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "total: \{result.total} (page \{result.page}, page_size \{result.page_size})",
          )
          for record in result.items {
            builder.write_string("\n")
            builder.write_string(run_summary_line(record))
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_log_chunk_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.LogChunk]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(chunk) => chunk.content
        None => body
      }
    None => body
  }
}

///|
fn worker_kind_text(kind : @shared.WorkerKind) -> String {
  match kind {
    @shared.WorkerKind::LocalProcess => "local-process"
  }
}

///|
fn worker_status_text(status : @shared.WorkerStatus) -> String {
  match status {
    @shared.WorkerStatus::Active => "active"
    @shared.WorkerStatus::Offline => "offline"
  }
}

///|
fn worker_line(descriptor : @shared.WorkerDescriptor) -> String {
  "worker \{descriptor.id} name=\{descriptor.name} kind=\{worker_kind_text(descriptor.kind)} status=\{worker_status_text(descriptor.status)} max_parallel_steps=\{descriptor.max_parallel_steps} timeout_ms=\{descriptor.heartbeat_timeout_ms}"
}

///|
fn format_worker_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.WorkerDescriptor]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(descriptor) => worker_line(descriptor)
        None => body
      }
    None => body
  }
}

///|
fn format_worker_list_body(body : String) -> String {
  let response : @shared.ApiResponse[Array[@shared.WorkerDescriptor]]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(workers) => {
          let builder = StringBuilder()
          builder.write_string("total: \{workers.length()}")
          for descriptor in workers {
            builder.write_string("\n")
            builder.write_string(worker_line(descriptor))
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_worker_removed_body(body : String) -> String {
  let response : @shared.ApiResponse[@json.Json]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(@json.Json::Object(map)) =>
          match map.get("id") {
            Some(@json.Json::String(id)) => "removed worker \{id}"
            _ => body
          }
        _ => body
      }
    None => body
  }
}

///|
fn format_operator_success_human(
  operation : CliOperation,
  body : String,
) -> String {
  match operation {
    OperatorList(_) => format_operator_list_body(body)
    OperatorGet(_)
    | OperatorGetVersion(_, _)
    | OperatorRegister(_)
    | OperatorActivate(_, _)
    | OperatorDeprecate(_, _) => format_operator_body(body)
    OperatorGenerate(options) =>
      format_generated_operator_body(options.register, body)
    OperatorRegisterBatch(_) => format_registered_batch_body(body)
    _ => body
  }
}

///|
fn format_composition_report_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.CompositionReport]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(report) => {
          let builder = StringBuilder()
          builder.write_string(
            "pipelines: \{report.pipelines_analyzed} analyzed, total patterns: \{report.total_patterns}, shown: \{report.recommendations.length()}, truncated: \{report.truncated}",
          )
          let mut index = 1
          for recommendation in report.recommendations {
            builder.write_string(
              "\n\{index}. \{recommendation.operators.join(" -> ")} [support=\{recommendation.support} occurrences=\{recommendation.occurrences} pipelines=\{recommendation.pipeline_ids.join(",")}]",
            )
            index += 1
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_pipeline_suggestion_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.PipelineSuggestion]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(suggestion) => {
          let builder = StringBuilder()
          builder.write_string(
            "target: \{suggestion.target}\nselected: \{suggestion.selected_operators.join(" -> ")}\n",
          )
          builder.write_string(
            "evidence: operators=\{suggestion.operator_evidence.length()} compositions=\{suggestion.composition_evidence.length()} knowledge=\{suggestion.knowledge_evidence.length()}\n",
          )
          builder.write_string(
            "draft pipeline: \{suggestion.pipeline.id} (\{suggestion.pipeline.steps.length()} step(s))",
          )
          for warning in suggestion.warnings {
            builder.write_string("\nwarning: \{warning}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_document_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeDocument]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(document) =>
          "knowledge \{document.id}: \{document.title} (chunks=\{document.chunk_count}, updated_at_ms=\{document.updated_at_ms})"
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_list_body(body : String) -> String {
  let response : @shared.ApiResponse[Array[@shared.KnowledgeDocument]]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(documents) => {
          let builder = StringBuilder()
          builder.write_string("total: \{documents.length()}")
          for document in documents {
            builder.write_string(
              "\n\{document.id} \{document.title} chunks=\{document.chunk_count}",
            )
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_page_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeListPage]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(page) => {
          let builder = StringBuilder()
          builder.write_string(
            "total: \{page.total} page: \{page.page} page_size: \{page.page_size} has_more: \{page.has_more}",
          )
          for document in page.documents {
            builder.write_string(
              "\n\{document.id} \{document.title} chunks=\{document.chunk_count}",
            )
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_batch_delete_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeBatchDeleteResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "deleted: \{result.deleted_count} missing: \{result.missing_count}",
          )
          for document in result.deleted_documents {
            builder.write_string("\ndeleted: \{document.id} \{document.title}")
          }
          for id in result.missing_ids {
            builder.write_string("\nmissing: \{id}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
/// Parse a local knowledge export bundle JSON file used by `knowledge import`.
pub fn parse_knowledge_export_bundle(
  body : String,
) -> Result[@shared.KnowledgeExportBundle, String] {
  let invalid = "knowledge import file must contain a valid knowledge export bundle JSON"
  let raw : @json.Json? = Some(@json.parse(body)) catch { _ => None }
  match raw {
    None => Err(invalid)
    Some(json) => {
      let parsed : @shared.KnowledgeExportBundle? = Some(@json.from_json(json)) catch {
        _ => None
      }
      match parsed {
        Some(bundle) => Ok(bundle)
        None => {
          let response : @shared.ApiResponse[@shared.KnowledgeExportBundle]? = Some(
            @json.from_json(json),
          ) catch {
            _ => None
          }
          match response {
            Some(envelope) =>
              match envelope.data {
                Some(bundle) => Ok(bundle)
                None => Err(invalid)
              }
            None => Err(invalid)
          }
        }
      }
    }
  }
}

///|
fn format_knowledge_export_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeExportBundle]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(bundle) => {
          let builder = StringBuilder()
          builder.write_string(
            "knowledge export: documents=\{bundle.document_count} bundle_version=\{bundle.bundle_version}",
          )
          for document in bundle.documents {
            builder.write_string("\ndocument: \{document.id} \{document.title}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_import_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeImportResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "imported: \{result.imported_count} skipped: \{result.skipped_count}",
          )
          for document in result.imported_documents {
            builder.write_string("\nimported: \{document.id} \{document.title}")
          }
          for id in result.skipped_existing_ids {
            builder.write_string("\nskipped: \{id}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_purge_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgePurgeResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "knowledge purge: dry_run=\{result.dry_run} matched=\{result.matched_ids.length()} deleted=\{result.deleted_count} skipped_corrupt=\{result.skipped_corrupt_count}",
          )
          for id in result.matched_ids {
            builder.write_string("\ntarget: \{id}")
          }
          for id in result.deleted_ids {
            builder.write_string("\ndeleted: \{id}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_stats_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeStats]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(stats) => {
          let builder = StringBuilder()
          builder.write_string(
            "documents: \{stats.document_count} chunks: \{stats.chunk_count} tags: \{stats.tag_count}",
          )
          for tag in stats.tags {
            builder.write_string("\n\{tag.tag}: \{tag.document_count}")
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_search_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeSearchResult]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(result) => {
          let builder = StringBuilder()
          builder.write_string(
            "hits: \{result.hits.length()} total_documents: \{result.total_documents} total_chunks: \{result.total_chunks}",
          )
          for hit in result.hits {
            builder.write_string(
              "\n\{hit.document_id}#\{hit.chunk_index} score=\{hit.score} \{hit.title}: \{hit.snippet}",
            )
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_knowledge_answer_body(body : String) -> String {
  let response : @shared.ApiResponse[@shared.KnowledgeAnswer]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.data {
        Some(answer) => {
          let builder = StringBuilder()
          let model = match answer.model {
            Some(name) => name
            None => "-"
          }
          let warnings = if answer.warnings.is_empty() {
            "-"
          } else {
            answer.warnings.join("; ")
          }
          builder.write_string(
            "provider: \{answer.provider} model: \{model} citations: \{answer.citations.length()} warnings: \{warnings}\n",
          )
          builder.write_string("answer: \{answer.answer}")
          let mut index = 1
          for citation in answer.citations {
            builder.write_string(
              "\n[\{index}] \{citation.document_id}#\{citation.chunk_index} score=\{citation.score} \{citation.title}: \{citation.snippet}",
            )
            index += 1
          }
          builder.to_string()
        }
        None => body
      }
    None => body
  }
}

///|
fn format_workflow_human(operation : CliOperation, body : String) -> String? {
  match operation {
    PipelineSuggest(_) => Some(format_pipeline_suggestion_body(body))
    KnowledgeIngest(_) | KnowledgeGet(_) | KnowledgeDelete(_) =>
      Some(format_knowledge_document_body(body))
    KnowledgeList => Some(format_knowledge_list_body(body))
    KnowledgeListPage(_) => Some(format_knowledge_page_body(body))
    KnowledgeSearch(_) | KnowledgeHybridSearch(_) =>
      Some(format_knowledge_search_body(body))
    KnowledgeAnswer(_) => Some(format_knowledge_answer_body(body))
    KnowledgeBatchDelete(_) => Some(format_knowledge_batch_delete_body(body))
    KnowledgeStats => Some(format_knowledge_stats_body(body))
    KnowledgeExport(_) => Some(format_knowledge_export_body(body))
    KnowledgeImport(_, _) => Some(format_knowledge_import_body(body))
    KnowledgePurge(_) => Some(format_knowledge_purge_body(body))
    _ => None
  }
}

///|
/// Render a successful API response for humans, decoding shared models.
pub fn format_success_human(operation : CliOperation, body : String) -> String {
  match format_workflow_human(operation, body) {
    Some(text) => return text
    None => ()
  }
  match operation {
    PrintVersion => version_text()
    AnalyticsCompositions(_) => format_composition_report_body(body)
    PipelineValidate(_) => format_validation_body(body)
    PipelineSave(_) => format_pipeline_named_body("saved pipeline", body)
    PipelineGet(_) => format_pipeline_named_body("pipeline", body)
    PipelineDelete(_) => format_pipeline_named_body("deleted pipeline", body)
    PipelineList => format_pipeline_list_body(body)
    RunStart(_) | RunGet(_) | RunCancel(_) => format_run_body(body)
    RunList(_) => format_run_list_body(body)
    RunLogs(_) => format_log_chunk_body(body)
    WorkerRegister(_) | WorkerGet(_) | WorkerHeartbeat(_) =>
      format_worker_body(body)
    WorkerList => format_worker_list_body(body)
    WorkerRemove(_) => format_worker_removed_body(body)
    _ => format_operator_success_human(operation, body)
  }
}

///|
/// Extract a human error summary from an API error response body.
pub fn api_error_message(body : String) -> String {
  let response : @shared.ApiResponse[String]? = Some(
    @json.from_json(@json.parse(body)),
  ) catch {
    _ => None
  }
  match response {
    Some(value) =>
      match value.error {
        Some(error) => "\{error.code.as_code()}: \{error.message}"
        None => body
      }
    None => {
      let envelope : @shared.ApiErrorEnvelope? = Some(
        @json.from_json(@json.parse(body)),
      ) catch {
        _ => None
      }
      match envelope {
        Some(value) => "\{value.error.code}: \{value.error.message}"
        None => body
      }
    }
  }
}

///|
async fn send_http(
  server : String,
  request : CliHttpRequest,
) -> Result[(Int32, String), String] {
  let url = build_url(server, request.path)
  let failure = "failed to connect to server \{server}"
  if request.http_method == "GET" {
    let pair = @http.get(url) catch { _ => return Err(failure) }
    Ok((pair.0.code, pair.1.text()))
  } else if request.http_method == "POST" {
    let pair = @http.post_text(url, request.body, headers={
      "Content-Type": "application/json",
    }) catch {
      _ => return Err(failure)
    }
    Ok((pair.0.code, pair.1.text()))
  } else if request.http_method == "PUT" {
    let pair = @http.put_text(url, request.body, headers={
      "Content-Type": "application/json",
    }) catch {
      _ => return Err(failure)
    }
    Ok((pair.0.code, pair.1.text()))
  } else if request.http_method == "DELETE" {
    let pair = @http.request_text(@http.RequestMethod::Delete, url, "") catch {
      _ => return Err(failure)
    }
    Ok((pair.0.code, pair.1.text()))
  } else {
    Err("unsupported HTTP method \{request.http_method}")
  }
}

///|
async fn execute_save_with_fallback(
  parsed : CliParsed,
  request : CliHttpRequest,
  file_body : String?,
) -> Result[(Int32, String), CliOutput] {
  let first = match send_http(parsed.server, request) {
    Err(message) => return Err(format_connection_error(message, parsed.json))
    Ok(response) => response
  }
  if first.0 != 409 {
    return Ok(first)
  }
  let body = match file_body {
    Some(value) => value
    None => return Ok(first)
  }
  let pipeline_id = match extract_pipeline_id(body) {
    Err(message) =>
      return Err(format_error_output("LOCAL_ERROR", message, parsed.json, 1))
    Ok(id) => id
  }
  let put_request = build_pipeline_put_request(pipeline_id, body)
  match send_http(parsed.server, put_request) {
    Err(message) => Err(format_connection_error(message, parsed.json))
    Ok(response) => Ok(response)
  }
}

///|
async fn execute_operation(parsed : CliParsed) -> CliOutput {
  match parsed.operation {
    PrintVersion => return format_version_output(parsed.json)
    _ => ()
  }
  let file_body = match operation_file_path(parsed.operation) {
    Some(path) => {
      let text = @fs.read_text(path) catch {
        _ =>
          return format_error_output(
            "LOCAL_FILE_ERROR",
            "failed to read file '\{path}'",
            parsed.json,
            1,
          )
      }
      Some(text)
    }
    None => None
  }
  let request = match build_http_request(parsed.operation, file_body) {
    Err(message) =>
      return format_error_output("LOCAL_ERROR", message, parsed.json, 1)
    Ok(request) => request
  }
  let response = if parsed.operation is PipelineSave(_) {
    match execute_save_with_fallback(parsed, request, file_body) {
      Err(output) => return output
      Ok(response) => response
    }
  } else {
    match send_http(parsed.server, request) {
      Err(message) => return format_connection_error(message, parsed.json)
      Ok(response) => response
    }
  }
  format_http_response(parsed.operation, response.0, response.1, parsed.json)
}

///|
/// Execute a parsed CLI invocation (HTTP/local operations).
pub async fn execute_cli(parsed : CliParsed) -> CliOutput {
  execute_operation(parsed)
}

///|
/// Whether raw arguments request JSON output (used for early parse errors).
pub fn args_include_json(args : Array[String]) -> Bool {
  for arg in args {
    if arg == "--json" {
      return true
    }
  }
  false
}
