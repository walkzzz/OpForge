///|
fn require_parsed(args : Array[String], env : String?) -> CliParsed {
  match parse_cli(args, env) {
    CliParsed(parsed) => parsed
    CliHelp(text) => abort("unexpected help: \{text[:80]}")
    CliVersion(text) => abort("unexpected version: \{text}")
    CliFailed(message) => abort("unexpected parse failure: \{message}")
  }
}

///|
fn require_operation(args : Array[String]) -> CliOperation {
  require_parsed(args, None).operation
}

///|
fn require_build(
  operation : CliOperation,
  file_body : String?,
) -> CliHttpRequest {
  match build_http_request(operation, file_body) {
    Ok(request) => request
    Err(message) => abort("unexpected request build error: \{message}")
  }
}

///|
fn expect_cli_failure(args : Array[String]) -> String {
  match parse_cli(args, None) {
    CliFailed(message) => message
    _ => abort("expected CLI failure")
  }
}

///|
test "cli parse and request builders cover error and format branches" {
  assert_true(require_operation(["version"]) is PrintVersion)
  assert_eq(operation_file_path(PrintVersion), None)
  assert_eq(operation_file_path(OperatorRegister("a.json")), Some("a.json"))

  assert_eq(
    expect_cli_failure(["operator", "list", "--page", "abc"]),
    "page must be an integer",
  )
  assert_eq(
    expect_cli_failure(["operator", "list", "--page-size", "abc"]),
    "page-size must be an integer",
  )
  assert_eq(
    expect_cli_failure([
      "run", "start", "--pipeline-id", "p1", "--timeout-ms", "abc",
    ]),
    "timeout-ms must be an integer",
  )
  assert_eq(
    expect_cli_failure([
      "run", "start", "--pipeline-id", "p1", "--run-timeout-ms", "abc",
    ]),
    "run-timeout-ms must be an integer",
  )
  assert_eq(
    expect_cli_failure(["run", "list", "--page", "abc"]),
    "page must be an integer",
  )
  assert_eq(
    expect_cli_failure(["run", "list", "--page-size", "abc"]),
    "page-size must be an integer",
  )
  assert_eq(
    expect_cli_failure(["run", "logs", "r1", "--offset", "abc"]),
    "offset must be an integer",
  )

  let empty_run_list : RunListOptions = {
    status: None,
    pipeline_id: None,
    page: None,
    page_size: None,
  }
  assert_eq(build_run_list_query(empty_run_list), [])
  let start_without_body : RunStartOptions = {
    file: Some("a.json"),
    pipeline_id: None,
    run_id: None,
    timeout_ms: None,
    run_timeout_ms: None,
    max_retries: None,
    max_parallel_steps: None,
    worker_id: None,
  }
  assert_eq(
    build_run_start_body(start_without_body, None),
    Err("missing pipeline file content"),
  )

  assert_eq(
    require_build(OperatorGet("text.length"), None).path,
    "/api/v1/operators/text.length",
  )
  assert_eq(require_build(RunGet("r1"), None).path, "/api/v1/runs/r1")
  for
    operation in [
      OperatorRegister("a.json"),
      PipelineValidate("a.json"),
      PipelineSave("a.json"),
    ] {
    match build_http_request(operation, None) {
      Err(message) => assert_true(message.contains("missing file content"))
      Ok(_) => abort("expected missing file content error")
    }
  }
  assert_eq(
    build_http_request(PrintVersion, None),
    Err("version does not call the API"),
  )

  assert_eq(
    operator_status_text(@shared.OperatorStatus::Deprecated),
    "deprecated",
  )
  assert_eq(run_status_text(@shared.RunStatus::Cancelled), "cancelled")
  let descriptor_failure : @shared.ApiResponse[@shared.OperatorDescriptor] = @shared.ApiResponse::failure(
    @shared.OpforgeError::not_found("missing"),
  )
  let empty_descriptor_response = @json.ToJson::to_json(descriptor_failure).stringify()
  assert_eq(
    format_operator_body(empty_descriptor_response),
    empty_descriptor_response,
  )
  let list_failure : @shared.ApiResponse[@shared.OperatorListResult] = @shared.ApiResponse::failure(
    @shared.OpforgeError::not_found("missing"),
  )
  let empty_list_response = @json.ToJson::to_json(list_failure).stringify()
  assert_eq(format_operator_list_body(empty_list_response), empty_list_response)
}

///|
test "server url resolution honors flag env and default" {
  assert_eq(
    resolve_server_url_from(Some("http://cli:9000/"), Some("http://env:8000")),
    "http://cli:9000",
  )
  assert_eq(
    resolve_server_url_from(None, Some("http://env:8000/")),
    "http://env:8000",
  )
  assert_eq(resolve_server_url_from(Some("  "), Some("")), DEFAULT_SERVER_URL)
  assert_eq(resolve_server_url_from(None, None), "http://127.0.0.1:8080")
  assert_eq(
    build_url("http://127.0.0.1:8080/", "/api/v1/health"),
    "http://127.0.0.1:8080/api/v1/health",
  )
  assert_eq(
    build_url("http://127.0.0.1:8080", "api/v1/health"),
    "http://127.0.0.1:8080/api/v1/health",
  )
  assert_eq(build_url("http://x", ""), "http://x")
}

///|
test "global flags work before and after subcommands" {
  let before = require_parsed(
    ["--json", "--server", "http://cli:9000", "operator", "list"],
    Some("http://env:8000"),
  )
  assert_true(before.json)
  assert_eq(before.server, "http://cli:9000")
  assert_true(before.operation is OperatorList([]))
  let after = require_parsed(
    ["operator", "list", "--json", "--server", "http://cli:9000"],
    None,
  )
  assert_true(after.json)
  assert_eq(after.server, "http://cli:9000")
  let from_env = require_parsed(["operator", "list"], Some("http://env:8000"))
  assert_true(!from_env.json)
  assert_eq(from_env.server, "http://env:8000")
}

///|
test "help version and parse failures" {
  let help = match parse_cli(["--help"], None) {
    CliHelp(text) => text
    _ => abort("expected help")
  }
  assert_true(help.contains("Usage"))
  assert_true(help.contains("operator"))
  let sub_help = match parse_cli(["run", "start", "--help"], None) {
    CliHelp(text) => text
    _ => abort("expected subcommand help")
  }
  assert_true(sub_help.contains("pipeline-id"))
  assert_true(parse_cli([], None) is CliFailed("missing command"))
  match parse_cli(["nope"], None) {
    CliFailed(message) => assert_true(message.contains("nope"))
    _ => abort("expected unknown command failure")
  }
  match parse_cli(["operator", "register"], None) {
    CliFailed(message) => assert_true(message.contains("--file"))
    _ => abort("expected missing --file failure")
  }
  match
    parse_cli(
      ["run", "start", "--pipeline-id", "p", "--max-retries", "x"],
      None,
    ) {
    CliFailed(message) => assert_true(message.contains("max-retries"))
    _ => abort("expected invalid integer failure")
  }
}

///|
test "operator commands parse options and positionals" {
  let listed = require_operation([
    "operator", "list", "--status", "active", "--category", "text", "--modality",
    "text", "--tag", "demo", "--keyword", "len", "--page", "2", "--page-size", "5",
  ])
  assert_eq(
    listed,
    OperatorList([
      ("status", "active"),
      ("category", "text"),
      ("modality", "text"),
      ("tag", "demo"),
      ("keyword", "len"),
      ("page", "2"),
      ("page_size", "5"),
    ]),
  )
  assert_eq(
    require_operation(["operator", "get", "text.length"]),
    OperatorGet("text.length"),
  )
  assert_eq(
    require_operation(["operator", "get", "text.length", "--version", "1.0.0"]),
    OperatorGetVersion("text.length", "1.0.0"),
  )
  assert_eq(
    require_operation(["operator", "register", "--file", "op.json"]),
    OperatorRegister("op.json"),
  )
  assert_eq(
    require_operation(["operator", "activate", "text.length", "1.0.0"]),
    OperatorActivate("text.length", "1.0.0"),
  )
  assert_eq(
    require_operation(["operator", "deprecate", "text.length", "1.0.0"]),
    OperatorDeprecate("text.length", "1.0.0"),
  )
}

///|
test "pipeline commands parse files and ids" {
  assert_eq(
    require_operation(["pipeline", "validate", "--file", "p.json"]),
    PipelineValidate("p.json"),
  )
  assert_eq(
    require_operation(["pipeline", "save", "--file", "p.json"]),
    PipelineSave("p.json"),
  )
  assert_eq(require_operation(["pipeline", "list"]), PipelineList)
  assert_eq(require_operation(["pipeline", "get", "p1"]), PipelineGet("p1"))
  assert_eq(
    require_operation(["pipeline", "delete", "p1"]),
    PipelineDelete("p1"),
  )
}

///|
test "run commands parse start options logs and list filters" {
  let started = require_operation([
    "run", "start", "--file", "pipeline.json", "--run-id", "run-1", "--timeout-ms",
    "150", "--run-timeout-ms", "900", "--max-retries", "2", "--max-parallel-steps",
    "3", "--worker-id", "w1",
  ])
  assert_eq(
    started,
    RunStart({
      file: Some("pipeline.json"),
      pipeline_id: None,
      run_id: Some("run-1"),
      timeout_ms: Some(150),
      run_timeout_ms: Some(900),
      max_retries: Some(2),
      max_parallel_steps: Some(3),
      worker_id: Some("w1"),
    }),
  )
  assert_eq(
    require_operation(["run", "start", "--pipeline-id", "p1"]),
    RunStart({
      file: None,
      pipeline_id: Some("p1"),
      run_id: None,
      timeout_ms: None,
      run_timeout_ms: None,
      max_retries: None,
      max_parallel_steps: None,
      worker_id: None,
    }),
  )
  match
    parse_cli(
      ["run", "start", "--file", "a.json", "--max-parallel-steps", "0"],
      None,
    ) {
    CliFailed(message) => assert_true(message.contains("max-parallel-steps"))
    _ => abort("expected non-positive max-parallel-steps failure")
  }
  assert_eq(
    require_operation([
      "run", "list", "--status", "failed", "--pipeline-id", "p1", "--page", "3",
      "--page-size", "10",
    ]),
    RunList({
      status: Some("failed"),
      pipeline_id: Some("p1"),
      page: Some(3),
      page_size: Some(10),
    }),
  )
  assert_eq(require_operation(["run", "get", "run-1"]), RunGet("run-1"))
  assert_eq(
    require_operation([
      "run", "logs", "run-1", "--offset", "5", "--step", "step1",
    ]),
    RunLogs({ id: "run-1", offset: Some(5), step: Some("step1"), }),
  )
  assert_eq(require_operation(["run", "cancel", "run-1"]), RunCancel("run-1"))
  match parse_cli(["run", "start"], None) {
    CliFailed(message) =>
      assert_true(message.contains("--file or --pipeline-id"))
    _ => abort("expected run start missing source failure")
  }
  match
    parse_cli(["run", "start", "--file", "a.json", "--pipeline-id", "p1"], None) {
    CliFailed(message) => assert_true(message.contains("not both"))
    _ => abort("expected run start both sources failure")
  }
}

///|
test "request builder maps operations to methods paths and bodies" {
  let pipeline_json = @shared.PipelineDefinition::new("p1", "P")
    .to_json()
    .stringify()
  let register = require_build(
    OperatorRegister("op.json"),
    Some("{\"id\":\"x\"}"),
  )
  assert_eq(register.http_method, "POST")
  assert_eq(register.path, "/api/v1/operators")
  assert_eq(register.body, "{\"id\":\"x\"}")
  let validate = require_build(PipelineValidate("p.json"), Some(pipeline_json))
  assert_eq(validate.http_method, "POST")
  assert_eq(validate.path, "/api/v1/pipelines/validate")
  assert_eq(validate.body, pipeline_json)
  let save = require_build(PipelineSave("p.json"), Some(pipeline_json))
  assert_eq(save.path, "/api/v1/pipelines")
  let put = build_pipeline_put_request("p1", pipeline_json)
  assert_eq(put.http_method, "PUT")
  assert_eq(put.path, "/api/v1/pipelines/p1")
  assert_eq(put.body, pipeline_json)
  let list = require_build(
    OperatorList([("status", "active"), ("page", "2")]),
    None,
  )
  assert_eq(list.http_method, "GET")
  assert_eq(list.path, "/api/v1/operators?status=active&page=2")
  let pipeline_list = require_build(PipelineList, None)
  assert_eq(pipeline_list.path, "/api/v1/pipelines")
  let get = require_build(PipelineGet("p1"), None)
  assert_eq(get.path, "/api/v1/pipelines/p1")
  let op_version = require_build(
    OperatorGetVersion("text.length", "1.0.0"),
    None,
  )
  assert_eq(op_version.path, "/api/v1/operators/text.length/versions/1.0.0")
  let delete = require_build(PipelineDelete("p1"), None)
  assert_eq(delete.http_method, "DELETE")
  assert_eq(delete.path, "/api/v1/pipelines/p1")
  let runs = require_build(
    RunList({
      status: Some("failed"),
      pipeline_id: Some("p1"),
      page: Some(2),
      page_size: Some(5),
    }),
    None,
  )
  assert_eq(
    runs.path,
    "/api/v1/runs?status=failed&pipeline_id=p1&page=2&page_size=5",
  )
  let logs = require_build(
    RunLogs({ id: "run-1", offset: Some(4), step: Some("step1"), }),
    None,
  )
  assert_eq(logs.path, "/api/v1/runs/run-1/steps/step1/logs?offset=4")
  let run_logs = require_build(
    RunLogs({ id: "run-1", offset: None, step: None, }),
    None,
  )
  assert_eq(run_logs.path, "/api/v1/runs/run-1/logs")
  let cancel = require_build(RunCancel("run-1"), None)
  assert_eq(cancel.http_method, "POST")
  assert_eq(cancel.path, "/api/v1/runs/run-1/cancel")
  let activate = require_build(OperatorActivate("text.length", "1.0.0"), None)
  assert_eq(
    activate.path,
    "/api/v1/operators/text.length/versions/1.0.0/activate",
  )
  let deprecate = require_build(OperatorDeprecate("text.length", "1.0.0"), None)
  assert_eq(
    deprecate.path,
    "/api/v1/operators/text.length/versions/1.0.0/deprecate",
  )
}

///|
test "request builder handles run start bodies and errors" {
  let pipeline_json = @shared.PipelineDefinition::new("p1", "P")
    .to_json()
    .stringify()
  let start = require_build(
    RunStart({
      file: None,
      pipeline_id: Some("p1"),
      run_id: Some("run-1"),
      timeout_ms: Some(150),
      run_timeout_ms: Some(900),
      max_retries: Some(1),
      max_parallel_steps: Some(2),
      worker_id: Some("w1"),
    }),
    None,
  )
  assert_eq(start.http_method, "POST")
  assert_eq(start.path, "/api/v1/runs")
  let decoded : @shared.RunRequest = @json.from_json(@json.parse(start.body))
  assert_eq(decoded.pipeline_id, Some("p1"))
  assert_eq(decoded.run_id, Some("run-1"))
  assert_eq(decoded.timeout_ms, Some(150))
  assert_eq(decoded.run_timeout_ms, Some(900))
  assert_eq(decoded.max_retries, Some(1))
  assert_eq(decoded.max_parallel_steps, Some(2))
  assert_eq(decoded.worker_id, Some("w1"))
  assert_eq(decoded.pipeline, None)
  let from_file = require_build(
    RunStart({
      file: Some("p.json"),
      pipeline_id: None,
      run_id: None,
      timeout_ms: None,
      run_timeout_ms: None,
      max_retries: None,
      max_parallel_steps: None,
      worker_id: None,
    }),
    Some(pipeline_json),
  )
  let decoded_file : @shared.RunRequest = @json.from_json(
    @json.parse(from_file.body),
  )
  match decoded_file.pipeline {
    Some(pipeline) => assert_eq(pipeline.id, "p1")
    None => abort("missing inline pipeline in run request")
  }
  match
    build_http_request(
      RunStart({
        file: Some("p.json"),
        pipeline_id: None,
        run_id: None,
        timeout_ms: None,
        run_timeout_ms: None,
        max_retries: None,
        max_parallel_steps: None,
        worker_id: None,
      }),
      Some("not json"),
    ) {
    Err(message) => assert_true(message.contains("valid pipeline"))
    Ok(_) => abort("expected invalid run start file error")
  }
  match build_http_request(PrintVersion, None) {
    Err(message) => assert_true(message.contains("version"))
    Ok(_) => abort("expected version build error")
  }
  assert_eq(extract_pipeline_id(pipeline_json), Ok("p1"))
  match extract_pipeline_id("bad") {
    Err(message) => assert_true(message.contains("valid pipeline"))
    Ok(_) => abort("expected invalid pipeline id error")
  }
}

///|
test "status codes map to cli exit codes" {
  assert_eq(exit_code_for_status(200), 0)
  assert_eq(exit_code_for_status(201), 0)
  assert_eq(exit_code_for_status(204), 0)
  assert_eq(exit_code_for_status(400), 1)
  assert_eq(exit_code_for_status(404), 1)
  assert_eq(exit_code_for_status(409), 1)
  assert_eq(exit_code_for_status(500), 3)
  assert_eq(exit_code_for_status(503), 3)
  assert_eq(exit_code_for_status(302), 1)
}

///|
test "version and error outputs format for both modes" {
  let human = format_version_output(false)
  assert_eq(human.stdout, version_text())
  assert_eq(human.exit_code, 0)
  let json = format_version_output(true)
  let parsed : Json = @json.parse(json.stdout)
  match parsed {
    { "version": String(version), .. } =>
      assert_eq(version, @shared.OPFORGE_VERSION)
    _ => abort("missing version json")
  }
  let local_out = format_error_output(
    "LOCAL_FILE_ERROR", "missing file", false, 1,
  )
  assert_eq(local_out.stdout, "")
  assert_eq(local_out.stderr, "opforge: missing file")
  assert_eq(local_out.exit_code, 1)
  let connection = format_connection_error(
    "failed to connect to server http://x", true,
  )
  assert_eq(connection.exit_code, 3)
  match @json.parse(connection.stdout) {
    {
      "ok": False,
      "error": { "code": String(code), "message": String(msg), .. },
      ..
    } => {
      assert_eq(code, "CONNECTION_ERROR")
      assert_true(msg.contains("http://x"))
    }
    _ => abort("missing connection error json")
  }
}

///|
test "human formatters decode shared models" {
  let descriptor = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
  )
  let op_envelope : @shared.ApiResponse[@shared.OperatorDescriptor] = @shared.ApiResponse::success(
    descriptor,
  )
  let op_body = @json.ToJson::to_json(op_envelope).stringify()
  let op_text = format_success_human(OperatorGet("text.length"), op_body)
  assert_true(op_text.contains("text.length@1.0.0"))
  assert_true(op_text.contains("draft"))
  let list_envelope : @shared.ApiResponse[@shared.OperatorListResult] = @shared.ApiResponse::success(
    @shared.OperatorListResult::new([descriptor], 1, 1, 20),
  )
  let list_text = format_success_human(
    OperatorList([]),
    @json.ToJson::to_json(list_envelope).stringify(),
  )
  assert_true(list_text.contains("total: 1 (page 1, page_size 20)"))
  assert_true(list_text.contains("Text Length"))
  let pipeline = @shared.PipelineDefinition::new("p1", "Pipeline One")
  let pipeline_envelope : @shared.ApiResponse[@shared.PipelineDefinition] = @shared.ApiResponse::success(
    pipeline,
  )
  let pipeline_text = format_success_human(
    PipelineSave("p.json"),
    @json.ToJson::to_json(pipeline_envelope).stringify(),
  )
  assert_true(pipeline_text.contains("saved pipeline p1: Pipeline One"))
  let pipeline_list_envelope : @shared.ApiResponse[
    Array[@shared.PipelineDefinition],
  ] = @shared.ApiResponse::success([pipeline])
  let pipeline_list_text = format_success_human(
    PipelineList,
    @json.ToJson::to_json(pipeline_list_envelope).stringify(),
  )
  assert_true(pipeline_list_text.contains("p1: Pipeline One"))
  let empty_list_envelope : @shared.ApiResponse[
    Array[@shared.PipelineDefinition],
  ] = @shared.ApiResponse::success([])
  assert_eq(
    format_success_human(
      PipelineList,
      @json.ToJson::to_json(empty_list_envelope).stringify(),
    ),
    "no pipelines",
  )
  let issue = @shared.ValidationIssue::new(
    "OPERATOR_NOT_FOUND",
    Some("step1"),
    None,
    "missing operator",
    @shared.ValidationSeverity::Error,
  )
  let invalid_report = @shared.ValidationReport::new([issue], [])
  let report_envelope : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    invalid_report,
  )
  let report_body = @json.ToJson::to_json(report_envelope).stringify()
  let report_text = format_success_human(
    PipelineValidate("p.json"),
    report_body,
  )
  assert_true(report_text.contains("pipeline invalid"))
  assert_true(report_text.contains("error: OPERATOR_NOT_FOUND [step1]"))
  match pipeline_report_is_invalid(report_body) {
    Ok(invalid) => assert_true(invalid)
    Err(message) => abort("expected decodable invalid report: \{message}")
  }
  let valid_envelope : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    @shared.ValidationReport::new([], []),
  )
  let valid_body = @json.ToJson::to_json(valid_envelope).stringify()
  match pipeline_report_is_invalid(valid_body) {
    Ok(invalid) => assert_true(!invalid)
    Err(message) => abort("expected decodable valid report: \{message}")
  }
  assert_eq(
    format_success_human(PipelineValidate("p.json"), valid_body),
    "pipeline valid",
  )
  let step = {
    ..@shared.StepRun::new("step1"),
    status: @shared.RunStatus::Succeeded,
    attempts: 2,
  }
  let record = {
    ..@shared.RunRecord::new("run-1", "pipeline-a", 100L),
    status: @shared.RunStatus::Succeeded,
    steps: [step],
  }
  let run_envelope : @shared.ApiResponse[@shared.RunRecord] = @shared.ApiResponse::success(
    record,
  )
  let run_text = format_success_human(
    RunGet("run-1"),
    @json.ToJson::to_json(run_envelope).stringify(),
  )
  assert_true(
    run_text.contains("run run-1 status=succeeded pipeline=pipeline-a"),
  )
  assert_true(run_text.contains("step step1 status=succeeded attempts=2"))
  let run_list_envelope : @shared.ApiResponse[@shared.RunListResult] = @shared.ApiResponse::success(
    @shared.RunListResult::new([record], 1, 1, 20),
  )
  let run_list_text = format_success_human(
    RunList({ status: None, pipeline_id: None, page: None, page_size: None, }),
    @json.ToJson::to_json(run_list_envelope).stringify(),
  )
  assert_true(run_list_text.contains("total: 1 (page 1, page_size 20)"))
  let chunk = @shared.LogChunk::new("run-1", 0, 5, "hello", true)
  let chunk_envelope : @shared.ApiResponse[@shared.LogChunk] = @shared.ApiResponse::success(
    chunk,
  )
  assert_eq(
    format_success_human(
      RunLogs({ id: "run-1", offset: None, step: None, }),
      @json.ToJson::to_json(chunk_envelope).stringify(),
    ),
    "hello",
  )
  assert_eq(format_success_human(OperatorGet("x"), "not json"), "not json")
}

///|
test "http response formatting covers success and error paths" {
  let ok = format_http_response(OperatorGet("x"), 200, "{\"ok\":true}", true)
  assert_eq(ok.stdout, "{\"ok\":true}")
  assert_eq(ok.exit_code, 0)
  let invalid_report = @shared.ValidationReport::new(
    [
      @shared.ValidationIssue::new(
        "E",
        None,
        None,
        "bad",
        @shared.ValidationSeverity::Error,
      ),
    ],
    [],
  )
  let envelope : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    invalid_report,
  )
  let report_body = @json.ToJson::to_json(envelope).stringify()
  let invalid = format_http_response(
    PipelineValidate("p.json"),
    200,
    report_body,
    false,
  )
  assert_eq(invalid.exit_code, 1)
  assert_true(invalid.stdout.contains("pipeline invalid"))
  let failure : @shared.ApiResponse[String] = @shared.ApiResponse::failure(
    @shared.OpforgeError::validation("bad input"),
  )
  let failure_body = @json.ToJson::to_json(failure).stringify()
  let human_error = format_http_response(
    OperatorGet("x"),
    400,
    failure_body,
    false,
  )
  assert_eq(human_error.stdout, "")
  assert_eq(human_error.exit_code, 1)
  assert_true(human_error.stderr.contains("HTTP 400"))
  assert_true(human_error.stderr.contains("VALIDATION_ERROR: bad input"))
  let server_error = format_http_response(
    OperatorGet("x"),
    500,
    failure_body,
    true,
  )
  assert_eq(server_error.stdout, failure_body)
  assert_eq(server_error.stderr, "")
  assert_eq(server_error.exit_code, 3)
  let envelope_error = @shared.ApiErrorEnvelope::from_parts(
    "NOT_FOUND", "route not found: /api/v1/unknown",
  )
  let envelope_body = envelope_error.to_json().stringify()
  assert_eq(
    api_error_message(envelope_body),
    "NOT_FOUND: route not found: /api/v1/unknown",
  )
  assert_eq(api_error_message("plain"), "plain")
  assert_eq(api_error_message(failure_body), "VALIDATION_ERROR: bad input")
}

///|
test "validate response that does not decode is an explicit INVALID_RESPONSE" {
  let bad = "not-json-body"
  let human = format_http_response(PipelineValidate("p.json"), 200, bad, false)
  assert_eq(human.exit_code, 1)
  assert_eq(human.stdout, "")
  assert_true(human.stderr.has_prefix("opforge: "))
  assert_true(human.stderr.contains("does not decode"))
  let json_out = format_http_response(
    PipelineValidate("p.json"),
    200,
    bad,
    true,
  )
  assert_eq(json_out.exit_code, 1)
  assert_eq(json_out.stderr, "")
  match @json.parse(json_out.stdout) {
    {
      "ok": False,
      "error": { "code": String(code), "message": String(msg), .. },
      ..
    } => {
      assert_eq(code, "INVALID_RESPONSE")
      assert_true(msg.contains("does not decode"))
    }
    _ => abort("expected INVALID_RESPONSE envelope, got: \{json_out.stdout}")
  }
  // Control: decodable bodies keep their exit codes (valid=0, invalid=1).
  let valid_envelope : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    @shared.ValidationReport::new([], []),
  )
  let valid_body = @json.ToJson::to_json(valid_envelope).stringify()
  let valid_out = format_http_response(
    PipelineValidate("p.json"),
    200,
    valid_body,
    false,
  )
  assert_eq(valid_out.exit_code, 0)
  assert_eq(valid_out.stdout, "pipeline valid")
  let invalid_envelope : @shared.ApiResponse[@shared.ValidationReport] = @shared.ApiResponse::success(
    @shared.ValidationReport::new(
      [
        @shared.ValidationIssue::new(
          "E",
          None,
          None,
          "bad",
          @shared.ValidationSeverity::Error,
        ),
      ],
      [],
    ),
  )
  let invalid_out = format_http_response(
    PipelineValidate("p.json"),
    200,
    @json.ToJson::to_json(invalid_envelope).stringify(),
    false,
  )
  assert_eq(invalid_out.exit_code, 1)
  assert_true(invalid_out.stdout.contains("pipeline invalid"))
  // Error statuses are untouched by the strict validation verdict.
  let not_found = format_http_response(
    PipelineValidate("p.json"),
    404,
    bad,
    false,
  )
  assert_eq(not_found.exit_code, 1)
  assert_true(not_found.stderr.contains("HTTP 404"))
  // Boundary and stderr contracts of the shared success/error branches.
  assert_eq(valid_out.stderr, "")
  let json_ok = format_http_response(
    OperatorGet("x"),
    200,
    "{\"ok\":true}",
    true,
  )
  assert_eq(json_ok.exit_code, 0)
  assert_eq(json_ok.stderr, "")
  assert_eq(json_ok.stdout, "{\"ok\":true}")
  let human_ok = format_http_response(
    OperatorGet("x"),
    200,
    "{\"ok\":true}",
    false,
  )
  assert_eq(human_ok.exit_code, 0)
  assert_eq(human_ok.stderr, "")
  // 3xx is not a success bucket: exit 1, stdout stays empty in human mode.
  let redirect = format_http_response(
    OperatorGet("x"),
    300,
    "{\"ok\":true}",
    false,
  )
  assert_eq(redirect.exit_code, 1)
  assert_eq(redirect.stdout, "")
  assert_true(redirect.stderr.contains("HTTP 300"))
}

///|
test "json flag detection works on raw arguments" {
  assert_true(args_include_json(["--json", "operator", "list"]))
  assert_true(args_include_json(["operator", "list", "--json"]))
  assert_true(!args_include_json(["operator", "list"]))
  assert_true(!args_include_json([]))
}

///|
test "format_error_output honors json and human modes and exit code" {
  let json_out = format_error_output("CONNECTION_ERROR", "boom", true, 3)
  assert_eq(json_out.exit_code, 3)
  assert_eq(json_out.stderr, "")
  assert_true(json_out.stdout.contains("CONNECTION_ERROR"))
  assert_true(json_out.stdout.contains("boom"))
  let human_out = format_error_output("X", "boom", false, 7)
  assert_eq(human_out.exit_code, 7)
  assert_eq(human_out.stdout, "")
  assert_eq(human_out.stderr, "opforge: boom")
}

///|
test "format_connection_error always uses exit code 3" {
  let human_out = format_connection_error("conn failed", false)
  assert_eq(human_out.exit_code, 3)
  assert_eq(human_out.stderr, "opforge: conn failed")
  let json_out = format_connection_error("conn failed", true)
  assert_eq(json_out.exit_code, 3)
  assert_true(json_out.stdout.contains("CONNECTION_ERROR"))
}

///|
test "format_version_output both modes" {
  let json_out = format_version_output(true)
  assert_eq(json_out.exit_code, 0)
  assert_true(json_out.stdout.contains(@shared.OPFORGE_VERSION))
  let human_out = format_version_output(false)
  assert_eq(human_out.exit_code, 0)
  assert_true(human_out.stdout.length() > 0)
}

///|
test "exit_code_for_status maps status buckets" {
  assert_eq(exit_code_for_status(200), 0)
  assert_eq(exit_code_for_status(299), 0)
  assert_eq(exit_code_for_status(300), 1)
  assert_eq(exit_code_for_status(404), 1)
  assert_eq(exit_code_for_status(500), 3)
  assert_eq(exit_code_for_status(503), 3)
}

///|
test "build_pipeline_put_request builds PUT to pipeline id" {
  let request = build_pipeline_put_request("abc", "{\"id\":\"abc\"}")
  assert_eq(request.http_method, "PUT")
  assert_eq(request.path, "/api/v1/pipelines/abc")
  assert_eq(request.body, "{\"id\":\"abc\"}")
}

///|
test "strip_trailing_slashes edge cases" {
  assert_eq(strip_trailing_slashes(""), "")
  assert_eq(strip_trailing_slashes("http://x/"), "http://x")
  assert_eq(strip_trailing_slashes("http://x///"), "http://x")
  assert_eq(strip_trailing_slashes("http://x"), "http://x")
}

///|
test "extract_pipeline_id returns Err on invalid body" {
  match extract_pipeline_id("not a pipeline definition") {
    Ok(_) => abort("expected Err for invalid pipeline body")
    Err(message) => assert_true(message.length() > 0)
  }
}

///|
test "cli format helpers fall back to raw body and status text maps variants" {
  let bad = "not-json-body"
  assert_eq(format_operator_list_body(bad), bad)
  assert_eq(format_validation_body(bad), bad)
  assert_eq(format_pipeline_named_body("get", bad), bad)
  assert_eq(format_pipeline_list_body(bad), bad)
  assert_eq(format_run_body(bad), bad)
  assert_eq(format_run_list_body(bad), bad)
  assert_eq(format_log_chunk_body(bad), bad)
  match pipeline_report_is_invalid(bad) {
    Err(_) => ()
    Ok(_) => abort("expected explicit Err for undecodable validation body")
  }
  assert_eq(operator_status_text(@shared.OperatorStatus::Active), "active")
  assert_eq(operator_status_text(@shared.OperatorStatus::Draft), "draft")
  assert_eq(run_status_text(@shared.RunStatus::Pending), "pending")
  assert_eq(run_status_text(@shared.RunStatus::Failed), "failed")
  assert_eq(run_status_text(@shared.RunStatus::Running), "running")
  match require_file_content("op", None) {
    Err(_) => ()
    Ok(_) => abort("expected missing file content error")
  }
  assert_eq(operation_file_path(PipelineList), None)
  assert_true(format_success_human(PrintVersion, "").length() > 0)
}

///|
test "worker commands parse register list get heartbeat remove" {
  assert_eq(
    require_operation(["worker", "register", "--file", "w.json"]),
    WorkerRegister("w.json"),
  )
  assert_eq(require_operation(["worker", "list"]), WorkerList)
  assert_eq(require_operation(["worker", "get", "w1"]), WorkerGet("w1"))
  assert_eq(
    require_operation(["worker", "heartbeat", "w1"]),
    WorkerHeartbeat("w1"),
  )
  assert_eq(require_operation(["worker", "remove", "w1"]), WorkerRemove("w1"))
  assert_eq(operation_file_path(WorkerRegister("w.json")), Some("w.json"))
  assert_eq(operation_file_path(WorkerList), None)
  assert_eq(expect_cli_failure(["worker", "get"]), "missing argument 'id'")
  assert_eq(
    expect_cli_failure(["worker", "register"]),
    "missing required option --file",
  )
  assert_true(expect_cli_failure(["worker", "bogus"]).length() > 0)
}

///|
test "worker request builders map methods paths and bodies" {
  let register = require_build(
    WorkerRegister("w.json"),
    Some("{\"id\":\"w1\"}"),
  )
  assert_eq(register.http_method, "POST")
  assert_eq(register.path, "/api/v1/workers")
  assert_eq(register.body, "{\"id\":\"w1\"}")
  let list = require_build(WorkerList, None)
  assert_eq(list.http_method, "GET")
  assert_eq(list.path, "/api/v1/workers")
  let get = require_build(WorkerGet("w1"), None)
  assert_eq(get.http_method, "GET")
  assert_eq(get.path, "/api/v1/workers/w1")
  let heartbeat = require_build(WorkerHeartbeat("w1"), None)
  assert_eq(heartbeat.http_method, "POST")
  assert_eq(heartbeat.path, "/api/v1/workers/w1/heartbeat")
  let remove = require_build(WorkerRemove("w1"), None)
  assert_eq(remove.http_method, "DELETE")
  assert_eq(remove.path, "/api/v1/workers/w1")
  match build_http_request(WorkerRegister("w.json"), None) {
    Err(message) => assert_true(message.contains("worker register"))
    Ok(_) => abort("expected missing worker register file error")
  }
}

///|
test "worker response formatters render descriptors lists and removal" {
  let descriptor = @shared.WorkerDescriptor::new("w1", "Local Worker")
  let single = @json.ToJson::to_json(@shared.ApiResponse::success(descriptor)).stringify()
  let rendered = format_worker_body(single)
  assert_true(rendered.contains("worker w1"))
  assert_true(rendered.contains("status=active"))
  assert_eq(format_worker_body("not-json"), "not-json")
  let list_body = @json.ToJson::to_json(
    @shared.ApiResponse::success([descriptor]),
  ).stringify()
  let list_rendered = format_worker_list_body(list_body)
  assert_true(list_rendered.contains("total: 1"))
  assert_true(list_rendered.contains("worker w1"))
  assert_eq(format_worker_list_body("not-json"), "not-json")
  let removed = "{\"ok\":true,\"data\":{\"id\":\"w1\"}}"
  assert_eq(format_worker_removed_body(removed), "removed worker w1")
  assert_eq(format_worker_removed_body("not-json"), "not-json")
  assert_eq(worker_kind_text(@shared.WorkerKind::LocalProcess), "local-process")
  assert_eq(worker_status_text(@shared.WorkerStatus::Offline), "offline")
  let via_human = format_success_human(WorkerGet("w1"), single)
  assert_true(via_human.contains("worker w1"))
}

///|
test "cli operator generate and register-batch parse build and format" {
  // Parse: generate without and with --register.
  let gen_op = require_operation(["operator", "generate", "--file", "spec.json"])
  assert_eq(gen_op, OperatorGenerate({ file: "spec.json", register: false, }))
  assert_eq(operation_file_path(gen_op), Some("spec.json"))
  let gen_reg = require_operation([
    "operator", "generate", "--file", "spec.json", "--register",
  ])
  assert_eq(gen_reg, OperatorGenerate({ file: "spec.json", register: true, }))
  // Build: spec JSON is decoded and auto_register is overridden by --register.
  let spec = "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Generated Affix\",\"version\":\"1.0.0\"}"
  let req_off = require_build(gen_op, Some(spec))
  assert_eq(req_off.http_method, "POST")
  assert_eq(req_off.path, "/api/v1/operators/generate")
  let parsed_off : @shared.OpGenRequest = @json.from_json(
    @json.parse(req_off.body),
  )
  assert_eq(parsed_off.id, "gen.affix")
  assert_eq(parsed_off.auto_register, Some(false))
  let spec_inline_flag = "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Generated Affix\",\"version\":\"1.0.0\",\"auto_register\":false}"
  let req_on = require_build(gen_reg, Some(spec_inline_flag))
  let parsed_on : @shared.OpGenRequest = @json.from_json(
    @json.parse(req_on.body),
  )
  assert_eq(parsed_on.auto_register, Some(true))
  // Build errors: missing file content and undecodable spec.
  let missing_body = match build_http_request(gen_op, None) {
    Err(message) => message
    Ok(_) => abort("expected missing body error")
  }
  assert_true(missing_body.contains("missing file content"))
  let bad_spec = match build_http_request(gen_op, Some("{not json")) {
    Err(message) => message
    Ok(_) => abort("expected invalid spec error")
  }
  assert_eq(
    bad_spec, "generate spec must be a valid operator generation request JSON",
  )
  // register-batch forwards the file body verbatim.
  let batch_op = require_operation([
    "operator", "register-batch", "--file", "batch.json",
  ])
  assert_eq(batch_op, OperatorRegisterBatch("batch.json"))
  assert_eq(operation_file_path(batch_op), Some("batch.json"))
  let batch_req = require_build(batch_op, Some("{\"operators\":[]}"))
  assert_eq(batch_req.http_method, "POST")
  assert_eq(batch_req.path, "/api/v1/operators/batch")
  assert_eq(batch_req.body, "{\"operators\":[]}")
  // Human output: preview, registered preview, and batch summary.
  let generated = match
    @shared.generate_operator(
      @shared.OpGenRequest::new(
        "text.affix", "gen.affix", "Generated Affix", "1.0.0",
      ),
      "/data/generated",
    ) {
    Ok(value) => value
    Err(error) => abort("generate failed: \{error.message}")
  }
  let gen_envelope : @shared.ApiResponse[@shared.GeneratedOperator] = @shared.ApiResponse::success(
    generated,
  )
  let gen_body = @json.ToJson::to_json(gen_envelope).stringify()
  let off_text = format_success_human(gen_op, gen_body)
  assert_eq(
    off_text, "generated operator gen.affix@1.0.0 template=text.affix script=/data/generated/gen_affix.py",
  )
  let on_text = format_success_human(gen_reg, gen_body)
  assert_eq(on_text, "\{off_text} registered")
  assert_eq(format_success_human(gen_op, "not-json"), "not-json")
  let descriptor = {
    ..@shared.OperatorDescriptor::new("gen.a", "Gen A", "1.0.0"),
    status: @shared.OperatorStatus::Active,
  }
  let batch_envelope : @shared.ApiResponse[Array[@shared.OperatorDescriptor]] = @shared.ApiResponse::success([
      descriptor,
    ],
  )
  let batch_body = @json.ToJson::to_json(batch_envelope).stringify()
  let batch_text = format_success_human(batch_op, batch_body)
  assert_eq(
    batch_text, "total: 1 registered\noperator gen.a@1.0.0 active Gen A",
  )
  assert_eq(format_success_human(batch_op, "not-json"), "not-json")
}

///|
test "cli analytics compositions parses builds and formats" {
  let default_op = require_operation(["analytics", "compositions"])
  assert_eq(
    default_op,
    AnalyticsCompositions({
      min_support: None,
      max_pattern_length: None,
      max_results: None,
    }),
  )
  assert_eq(operation_file_path(default_op), None)
  let explicit_op = require_operation([
    "analytics", "compositions", "--min-support", "2", "--max-pattern-length", "4",
    "--max-results", "5",
  ])
  assert_eq(
    explicit_op,
    AnalyticsCompositions({
      min_support: Some(2),
      max_pattern_length: Some(4),
      max_results: Some(5),
    }),
  )
  assert_eq(
    expect_cli_failure(["analytics", "compositions", "--min-support", "abc"]),
    "min-support must be an integer",
  )
  assert_eq(
    expect_cli_failure([
      "analytics", "compositions", "--max-pattern-length", "x",
    ]),
    "max-pattern-length must be an integer",
  )
  assert_eq(
    expect_cli_failure(["analytics", "compositions", "--max-results", "1.5"]),
    "max-results must be an integer",
  )
  assert_true(expect_cli_failure(["analytics", "unknown"]).length() > 0)
  let default_req = require_build(default_op, None)
  assert_eq(default_req.http_method, "GET")
  assert_eq(default_req.path, "/api/v1/analytics/compositions")
  assert_eq(default_req.body, "")
  let explicit_req = require_build(explicit_op, None)
  assert_eq(explicit_req.http_method, "GET")
  assert_eq(
    explicit_req.path,
    "/api/v1/analytics/compositions?min_support=2&max_pattern_length=4&max_results=5",
  )
  let partial_op = require_operation([
    "analytics", "compositions", "--max-results", "7",
  ])
  let partial_req = require_build(partial_op, None)
  assert_eq(partial_req.path, "/api/v1/analytics/compositions?max_results=7")
  // Human formatter renders summary line plus deterministic recommendation lines.
  let p1 = @shared.PipelineDefinition::linear("p1", "P1", [
    @shared.StepSpec::new("s0", @shared.OperatorRef::new("a")),
    @shared.StepSpec::new("s1", @shared.OperatorRef::new("b")),
    @shared.StepSpec::new("s2", @shared.OperatorRef::new("c")),
  ])
  let p2 = @shared.PipelineDefinition::linear("p2", "P2", [
    @shared.StepSpec::new("s0", @shared.OperatorRef::new("a")),
    @shared.StepSpec::new("s1", @shared.OperatorRef::new("b")),
  ])
  let report = match
    @shared.mine_compositions([p1, p2], @shared.CompositionQuery::default()) {
    Ok(report) => report
    Err(error) => abort("mine failed: \{error.message}")
  }
  let envelope : @shared.ApiResponse[@shared.CompositionReport] = @shared.ApiResponse::success(
    report,
  )
  let body = @json.ToJson::to_json(envelope).stringify()
  assert_eq(
    format_success_human(default_op, body),
    "pipelines: 2 analyzed, total patterns: 3, shown: 3, truncated: false\n1. a -> b [support=2 occurrences=2 pipelines=p1,p2]\n2. a -> b -> c [support=1 occurrences=1 pipelines=p1]\n3. b -> c [support=1 occurrences=1 pipelines=p1]",
  )
  let trunc_report = match
    @shared.mine_compositions([p1, p2], @shared.CompositionQuery::new(1, 3, 1)) {
    Ok(report) => report
    Err(error) => abort("mine failed: \{error.message}")
  }
  let trunc_envelope : @shared.ApiResponse[@shared.CompositionReport] = @shared.ApiResponse::success(
    trunc_report,
  )
  let trunc_body = @json.ToJson::to_json(trunc_envelope).stringify()
  assert_eq(
    format_success_human(default_op, trunc_body),
    "pipelines: 2 analyzed, total patterns: 3, shown: 1, truncated: true\n1. a -> b [support=2 occurrences=2 pipelines=p1,p2]",
  )
  assert_eq(format_success_human(default_op, "not-json"), "not-json")
}

///|
test "cli pipeline suggest parses builds and formats" {
  let op = require_operation([
    "pipeline", "suggest", "--target", "character length", "--pipeline-id", "draft-1",
    "--name", "Draft One", "--max-operators", "2", "--max-evidence", "3",
  ])
  assert_eq(
    op,
    PipelineSuggest({
      target: "character length",
      pipeline_id: Some("draft-1"),
      name: Some("Draft One"),
      max_operators: Some(2),
      max_evidence: Some(3),
    }),
  )
  assert_eq(operation_file_path(op), None)
  assert_eq(
    expect_cli_failure([
      "pipeline", "suggest", "--target", "x", "--max-operators", "abc",
    ]),
    "max-operators must be an integer",
  )
  assert_eq(
    expect_cli_failure([
      "pipeline", "suggest", "--target", "x", "--max-evidence", "abc",
    ]),
    "max-evidence must be an integer",
  )
  assert_true(expect_cli_failure(["pipeline", "suggest"]).length() > 0)
  let req = require_build(op, None)
  assert_eq(req.http_method, "POST")
  assert_eq(req.path, "/api/v1/pipelines/suggest")
  assert_true(req.body.contains("\"target\":\"character length\""))
  let pipeline = @shared.PipelineDefinition::linear("draft-1", "Draft One", [
    @shared.StepSpec::new(
      "step_1",
      @shared.OperatorRef::with_version("text.length", "1.0.0"),
    ),
  ])
  let suggestion : @shared.PipelineSuggestion = {
    target: "character length",
    pipeline,
    selected_operators: ["text.length"],
    operator_evidence: [],
    composition_evidence: [],
    knowledge_evidence: [],
    warnings: ["no RAG evidence matched target"],
  }
  let body = @json.ToJson::to_json(@shared.ApiResponse::success(suggestion)).stringify()
  let text = format_success_human(op, body)
  assert_true(text.contains("target: character length"))
  assert_true(text.contains("selected: text.length"))
  assert_true(text.contains("draft pipeline: draft-1 (1 step(s))"))
  assert_true(text.contains("warning: no RAG evidence matched target"))
  assert_eq(format_success_human(op, "bad-json"), "bad-json")
}

///|
test "cli knowledge commands parse build and format" {
  let ingest_op = require_operation(["knowledge", "ingest", "--file", "kb.json"])
  assert_eq(ingest_op, KnowledgeIngest("kb.json"))
  assert_eq(operation_file_path(ingest_op), Some("kb.json"))
  let ingest_req = require_build(
    ingest_op,
    Some("{\"title\":\"T\",\"content\":\"B\"}"),
  )
  assert_eq(ingest_req.http_method, "POST")
  assert_eq(ingest_req.path, "/api/v1/knowledge")
  assert_eq(ingest_req.body, "{\"title\":\"T\",\"content\":\"B\"}")
  match build_http_request(ingest_op, None) {
    Err(message) => assert_true(message.contains("missing file content"))
    Ok(_) => abort("expected missing knowledge file content")
  }
  let search_op = require_operation([
    "knowledge", "search", "character length", "--limit", "2",
  ])
  assert_eq(
    search_op,
    KnowledgeSearch({ query: "character length", limit: Some(2), }),
  )
  let search_req = require_build(search_op, None)
  assert_eq(search_req.http_method, "POST")
  assert_eq(search_req.path, "/api/v1/knowledge/search")
  assert_true(search_req.body.contains("\"query\":\"character length\""))
  assert_eq(
    expect_cli_failure(["knowledge", "search", "x", "--limit", "abc"]),
    "limit must be an integer",
  )
  assert_eq(require_build(KnowledgeList, None).path, "/api/v1/knowledge")
  let list_page_op = require_operation([
    "knowledge", "list", "--page", "2", "--page-size", "1", "--tag", "agent",
  ])
  assert_eq(
    list_page_op,
    KnowledgeListPage({ page: 2, page_size: 1, tag: Some("agent"), }),
  )
  let list_page_req = require_build(list_page_op, None)
  assert_eq(list_page_req.http_method, "GET")
  assert_eq(
    list_page_req.path,
    "/api/v1/knowledge/page?page=2&page_size=1&tag=agent",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "list", "--page", "0"]),
    "knowledge list page must be 1..100000",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "list", "--page-size", "many"]),
    "page-size must be an integer",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "list", "--tag", " "]),
    "tag must not be empty",
  )
  let get_req = require_build(KnowledgeGet("kb-1"), None)
  assert_eq(get_req.http_method, "GET")
  assert_eq(get_req.path, "/api/v1/knowledge/kb-1")
  let delete_op = require_operation(["knowledge", "delete", "kb-1"])
  assert_eq(delete_op, KnowledgeDelete("kb-1"))
  let delete_req = require_build(delete_op, None)
  assert_eq(delete_req.http_method, "DELETE")
  assert_eq(delete_req.path, "/api/v1/knowledge/kb-1")
  assert_eq(delete_req.body, "")
  let doc : @shared.KnowledgeDocument = {
    schema_version: "1.0",
    id: "kb-1",
    title: "Doc One",
    source: "docs/one.md",
    tags: ["text"],
    content: "Body",
    chunk_count: 1,
    created_at_ms: 1L,
    updated_at_ms: 2L,
  }
  let doc_body = @json.ToJson::to_json(@shared.ApiResponse::success(doc)).stringify()
  assert_eq(
    format_success_human(KnowledgeGet("kb-1"), doc_body),
    "knowledge kb-1: Doc One (chunks=1, updated_at_ms=2)",
  )
  let list_body = @json.ToJson::to_json(@shared.ApiResponse::success([doc])).stringify()
  assert_true(
    format_success_human(KnowledgeList, list_body).contains("total: 1"),
  )
  let page_model : @shared.KnowledgeListPage = {
    documents: [doc],
    total: 3,
    page: 2,
    page_size: 1,
    has_more: true,
  }
  let page_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(page_model),
  ).stringify()
  let page_text = format_success_human(
    KnowledgeListPage({ page: 2, page_size: 1, tag: Some("agent"), }),
    page_body,
  )
  assert_true(
    page_text.contains("total: 3 page: 2 page_size: 1 has_more: true"),
  )
  assert_true(page_text.contains("kb-1 Doc One chunks=1"))
  assert_eq(
    format_success_human(KnowledgeDelete("kb-1"), doc_body),
    "knowledge kb-1: Doc One (chunks=1, updated_at_ms=2)",
  )
  let result : @shared.KnowledgeSearchResult = {
    query: "text",
    hits: [
      {
        document_id: "kb-1",
        title: "Doc One",
        source: "docs/one.md",
        chunk_index: 0,
        score: 2.0,
        snippet: "Body",
      },
    ],
    total_documents: 1,
    total_chunks: 1,
  }
  let result_body = @json.ToJson::to_json(@shared.ApiResponse::success(result)).stringify()
  let search_text = format_success_human(search_op, result_body)
  assert_true(search_text.contains("kb-1#0"))
  let answer_op = require_operation([
    "knowledge", "answer", "what is text length", "--limit", "3",
  ])
  assert_eq(
    answer_op,
    KnowledgeAnswer({ question: "what is text length", limit: Some(3), }),
  )
  let answer_req = require_build(answer_op, None)
  assert_eq(answer_req.http_method, "POST")
  assert_eq(answer_req.path, "/api/v1/knowledge/answer")
  assert_true(answer_req.body.contains("\"question\":\"what is text length\""))
  assert_eq(
    expect_cli_failure(["knowledge", "answer", "x", "--limit", "abc"]),
    "limit must be an integer",
  )
  let hybrid_op = require_operation([
    "knowledge", "hybrid-search", "text length", "--limit", "4", "--alpha", "0.25",
  ])
  assert_eq(
    hybrid_op,
    KnowledgeHybridSearch({
      query: "text length",
      limit: Some(4),
      alpha: Some(0.25),
    }),
  )
  let hybrid_req = require_build(hybrid_op, None)
  assert_eq(hybrid_req.http_method, "POST")
  assert_eq(hybrid_req.path, "/api/v1/knowledge/hybrid-search")
  assert_true(hybrid_req.body.contains("\"alpha\":0.25"))
  assert_eq(
    expect_cli_failure(["knowledge", "hybrid-search", "x", "--alpha", "wide"]),
    "alpha must be a number",
  )
  let answer : @shared.KnowledgeAnswer = {
    question: "text",
    answer: "[1] Doc One: Body",
    provider: "local-extractive",
    model: None,
    citations: [result.hits[0]],
    warnings: ["no external LLM configured; using local extractive answer"],
  }
  let answer_body = @json.ToJson::to_json(@shared.ApiResponse::success(answer)).stringify()
  let answer_text = format_success_human(answer_op, answer_body)
  assert_true(answer_text.contains("provider: local-extractive model: -"))
  assert_true(answer_text.contains("answer: [1] Doc One: Body"))
  assert_true(answer_text.contains("[1] kb-1#0"))
  let hybrid_text = format_success_human(hybrid_op, result_body)
  assert_true(hybrid_text.contains("kb-1#0"))
  let batch_op = require_operation([
    "knowledge", "batch-delete", "--ids", " kb-2 , kb-1 ",
  ])
  assert_eq(batch_op, KnowledgeBatchDelete({ ids: ["kb-2", "kb-1"], }))
  let batch_req = require_build(batch_op, None)
  assert_eq(batch_req.http_method, "POST")
  assert_eq(batch_req.path, "/api/v1/knowledge/batch-delete")
  assert_eq(batch_req.body, "{\"ids\":[\"kb-2\",\"kb-1\"]}")
  assert_eq(
    expect_cli_failure(["knowledge", "batch-delete"]),
    "missing required option --ids",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "batch-delete", "--ids", "kb-1,"]),
    "--ids must contain non-empty knowledge ids",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "batch-delete", "--ids", "kb-1,kb-1"]),
    "knowledge batch delete ids must be unique",
  )
  assert_true(
    expect_cli_failure(["knowledge", "batch-delete", "--ids", "bad/id"]).contains(
      "invalid knowledge id 'bad/id'",
    ),
  )
  let too_many_builder = StringBuilder()
  for index in 0..<101 {
    if index > 0 {
      too_many_builder.write_string(",")
    }
    too_many_builder.write_string("kb-\{index}")
  }
  assert_eq(
    expect_cli_failure([
      "knowledge",
      "batch-delete",
      "--ids",
      too_many_builder.to_string(),
    ]),
    "knowledge batch delete requires 1..100 ids",
  )
  let stats_op = require_operation(["knowledge", "stats"])
  assert_eq(stats_op, KnowledgeStats)
  let stats_req = require_build(stats_op, None)
  assert_eq(stats_req.http_method, "GET")
  assert_eq(stats_req.path, "/api/v1/knowledge/stats")
  assert_eq(stats_req.body, "")
  assert_true(!expect_cli_failure(["knowledge", "stats", "extra"]).is_empty())
  let batch_result : @shared.KnowledgeBatchDeleteResult = {
    deleted_documents: [doc],
    missing_ids: ["kb-missing"],
    deleted_count: 1,
    missing_count: 1,
  }
  let batch_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(batch_result),
  ).stringify()
  assert_eq(
    format_success_human(batch_op, batch_body),
    "deleted: 1 missing: 1\ndeleted: kb-1 Doc One\nmissing: kb-missing",
  )
  let stats_result : @shared.KnowledgeStats = {
    document_count: 2,
    chunk_count: 5,
    tag_count: 2,
    tags: [
      { tag: "agent", document_count: 1, },
      { tag: "text", document_count: 2, },
    ],
  }
  let stats_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(stats_result),
  ).stringify()
  assert_eq(
    format_success_human(stats_op, stats_body),
    "documents: 2 chunks: 5 tags: 2\nagent: 1\ntext: 2",
  )
  assert_eq(format_success_human(KnowledgeList, "bad-json"), "bad-json")
}

///|
test "cli workflow formatters tolerate invalid and empty responses" {
  let empty_suggestion : @shared.ApiResponse[@shared.PipelineSuggestion] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_doc : @shared.ApiResponse[@shared.KnowledgeDocument] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_list : @shared.ApiResponse[Array[@shared.KnowledgeDocument]] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_search : @shared.ApiResponse[@shared.KnowledgeSearchResult] = {
    ok: true,
    data: None,
    error: None,
  }
  let bad_suggestion = "{"
  let bad_doc = "{"
  let bad_list = "{"
  let bad_search = "{"
  let suggestion_payload = @json.ToJson::to_json(empty_suggestion).stringify()
  let doc_payload = @json.ToJson::to_json(empty_doc).stringify()
  let list_payload = @json.ToJson::to_json(empty_list).stringify()
  let search_payload = @json.ToJson::to_json(empty_search).stringify()
  assert_eq(format_pipeline_suggestion_body(bad_suggestion), bad_suggestion)
  assert_eq(
    format_pipeline_suggestion_body(suggestion_payload),
    suggestion_payload,
  )
  assert_eq(format_knowledge_document_body(bad_doc), bad_doc)
  assert_eq(format_knowledge_document_body(doc_payload), doc_payload)
  assert_eq(format_knowledge_list_body(bad_list), bad_list)
  assert_eq(format_knowledge_list_body(list_payload), list_payload)
  assert_eq(format_knowledge_search_body(bad_search), bad_search)
  assert_eq(format_knowledge_search_body(search_payload), search_payload)
  let empty_answer : @shared.ApiResponse[@shared.KnowledgeAnswer] = {
    ok: true,
    data: None,
    error: None,
  }
  let answer_payload = @json.ToJson::to_json(empty_answer).stringify()
  assert_eq(format_knowledge_answer_body(bad_search), bad_search)
  assert_eq(format_knowledge_answer_body(answer_payload), answer_payload)
  let empty_batch : @shared.ApiResponse[@shared.KnowledgeBatchDeleteResult] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_stats : @shared.ApiResponse[@shared.KnowledgeStats] = {
    ok: true,
    data: None,
    error: None,
  }
  let batch_payload = @json.ToJson::to_json(empty_batch).stringify()
  let stats_payload = @json.ToJson::to_json(empty_stats).stringify()
  assert_eq(format_knowledge_batch_delete_body(bad_search), bad_search)
  assert_eq(format_knowledge_batch_delete_body(batch_payload), batch_payload)
  assert_eq(format_knowledge_stats_body(bad_search), bad_search)
  assert_eq(format_knowledge_stats_body(stats_payload), stats_payload)
}

///|
test "cli knowledge export and import command contracts" {
  let export_all = require_operation(["knowledge", "export"])
  assert_eq(export_all, KnowledgeExport(None))
  let export_all_req = require_build(export_all, None)
  assert_eq(export_all_req.http_method, "GET")
  assert_eq(export_all_req.path, "/api/v1/knowledge/export")
  assert_eq(export_all_req.body, "")
  let export_tag = require_operation(["knowledge", "export", "--tag", " agent "])
  assert_eq(export_tag, KnowledgeExport(Some("agent")))
  assert_eq(
    require_build(export_tag, None).path,
    "/api/v1/knowledge/export?tag=agent",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "export", "--tag", " "]),
    "knowledge tag filter must be 1..64 non-empty characters",
  )
  let long_tag_builder = StringBuilder()
  for _ in 0..<65 {
    long_tag_builder.write_string("a")
  }
  assert_eq(
    expect_cli_failure([
      "knowledge",
      "export",
      "--tag",
      long_tag_builder.to_string(),
    ]),
    "knowledge tag filter must be 1..64 non-empty characters",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "import"]),
    "missing required option --file",
  )
  let import_op = require_operation([
    "knowledge", "import", "--file", "bundle.json",
  ])
  assert_eq(import_op, KnowledgeImport("bundle.json", false))
  assert_eq(
    require_operation([
      "knowledge", "import", "--file", "bundle.json", "--overwrite",
    ]),
    KnowledgeImport("bundle.json", true),
  )
  assert_eq(
    build_http_request(import_op, None),
    Err("missing file content for knowledge import"),
  )
  assert_eq(
    build_http_request(import_op, Some("{")),
    Err(
      "knowledge import file must contain a valid knowledge export bundle JSON",
    ),
  )
  let doc : @shared.KnowledgeDocument = {
    schema_version: "1.0",
    id: "kb-1",
    title: "Doc One",
    source: "docs/one.md",
    tags: ["text"],
    content: "Body",
    chunk_count: 1,
    created_at_ms: 1L,
    updated_at_ms: 2L,
  }
  let bundle : @shared.KnowledgeExportBundle = {
    bundle_version: "1.0",
    document_count: 1,
    documents: [doc],
  }
  let file_body = @json.ToJson::to_json(bundle).stringify()
  let export_envelope_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(bundle),
  ).stringify()
  assert_eq(parse_knowledge_export_bundle(export_envelope_body), Ok(bundle))
  assert_eq(
    parse_knowledge_export_bundle("{\"ok\":true,\"data\":null}"),
    Err(
      "knowledge import file must contain a valid knowledge export bundle JSON",
    ),
  )
  let import_req = require_build(import_op, Some(file_body))
  assert_eq(import_req.http_method, "POST")
  assert_eq(import_req.path, "/api/v1/knowledge/import")
  assert_true(import_req.body.contains("\"bundle\":"))
  assert_true(import_req.body.contains("\"overwrite\":false"))
  let overwrite_req = require_build(
    KnowledgeImport("bundle.json", true),
    Some(file_body),
  )
  assert_true(overwrite_req.body.contains("\"overwrite\":true"))
  let export_body = @json.ToJson::to_json(@shared.ApiResponse::success(bundle)).stringify()
  assert_eq(
    format_success_human(export_tag, export_body),
    "knowledge export: documents=1 bundle_version=1.0\ndocument: kb-1 Doc One",
  )
  let import_result : @shared.KnowledgeImportResult = {
    imported_documents: [doc],
    skipped_existing_ids: ["kb-2"],
    imported_count: 1,
    skipped_count: 1,
  }
  let import_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(import_result),
  ).stringify()
  assert_eq(
    format_success_human(import_op, import_body),
    "imported: 1 skipped: 1\nimported: kb-1 Doc One\nskipped: kb-2",
  )
  assert_eq(format_success_human(export_all, "bad"), "bad")
  assert_eq(format_success_human(import_op, "bad"), "bad")
  let empty_import : @shared.ApiResponse[@shared.KnowledgeImportResult] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_import_body = @json.ToJson::to_json(empty_import).stringify()
  assert_eq(
    format_success_human(import_op, empty_import_body),
    empty_import_body,
  )
  let empty_export : @shared.ApiResponse[@shared.KnowledgeExportBundle] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_export_body = @json.ToJson::to_json(empty_export).stringify()
  assert_eq(
    format_success_human(export_all, empty_export_body),
    empty_export_body,
  )
}

///|
test "cli knowledge purge command contracts" {
  let preview = require_operation([
    "knowledge", "purge", "--tag", " ops ", "--dry-run",
  ])
  let expected_preview : @shared.KnowledgePurgeRequest = {
    tag: Some("ops"),
    dry_run: Some(true),
    confirm: Some(false),
  }
  assert_eq(preview, KnowledgePurge(expected_preview))
  let preview_req = require_build(preview, None)
  assert_eq(preview_req.http_method, "POST")
  assert_eq(preview_req.path, "/api/v1/knowledge/purge")
  assert_true(preview_req.body.contains("\"tag\":\"ops\""))
  assert_true(preview_req.body.contains("\"dry_run\":true"))

  let confirmed = require_operation(["knowledge", "purge", "--confirm"])
  let expected_confirmed : @shared.KnowledgePurgeRequest = {
    tag: None,
    dry_run: Some(false),
    confirm: Some(true),
  }
  assert_eq(confirmed, KnowledgePurge(expected_confirmed))
  let confirmed_req = require_build(confirmed, None)
  assert_true(confirmed_req.body.contains("\"dry_run\":false"))
  assert_true(confirmed_req.body.contains("\"confirm\":true"))

  assert_eq(
    expect_cli_failure(["knowledge", "purge"]),
    "knowledge purge requires confirm=true unless dry_run=true",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "purge", "--tag", "ops"]),
    "knowledge purge requires confirm=true unless dry_run=true",
  )
  assert_eq(
    expect_cli_failure(["knowledge", "purge", "--tag", " ", "--dry-run"]),
    "knowledge tag filter must be 1..64 non-empty characters",
  )
  let long_tag_builder = StringBuilder()
  for _ in 0..<65 {
    long_tag_builder.write_string("a")
  }
  assert_eq(
    expect_cli_failure([
      "knowledge",
      "purge",
      "--tag",
      long_tag_builder.to_string(),
      "--confirm",
    ]),
    "knowledge tag filter must be 1..64 non-empty characters",
  )

  let preview_result : @shared.KnowledgePurgeResult = {
    dry_run: true,
    tag: Some("ops"),
    matched_ids: ["kb-1", "kb-2"],
    deleted_ids: [],
    deleted_count: 0,
    skipped_corrupt_count: 1,
  }
  let preview_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(preview_result),
  ).stringify()
  assert_eq(
    format_success_human(preview, preview_body),
    "knowledge purge: dry_run=true matched=2 deleted=0 skipped_corrupt=1\ntarget: kb-1\ntarget: kb-2",
  )
  let purge_result : @shared.KnowledgePurgeResult = {
    dry_run: false,
    tag: Some("ops"),
    matched_ids: ["kb-1"],
    deleted_ids: ["kb-1"],
    deleted_count: 1,
    skipped_corrupt_count: 0,
  }
  let purge_body = @json.ToJson::to_json(
    @shared.ApiResponse::success(purge_result),
  ).stringify()
  assert_eq(
    format_success_human(confirmed, purge_body),
    "knowledge purge: dry_run=false matched=1 deleted=1 skipped_corrupt=0\ntarget: kb-1\ndeleted: kb-1",
  )
  assert_eq(format_success_human(preview, "bad"), "bad")
  let empty_purge : @shared.ApiResponse[@shared.KnowledgePurgeResult] = {
    ok: true,
    data: None,
    error: None,
  }
  let empty_body = @json.ToJson::to_json(empty_purge).stringify()
  assert_eq(format_success_human(preview, empty_body), empty_body)
}
