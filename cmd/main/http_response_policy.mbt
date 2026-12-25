///|
/// Strict verdict for a `PipelineValidate` response body.
///
/// `Ok(true)` means the decoded report has `valid=false` (CLI exits 1),
/// `Ok(false)` means the report is valid (exit 0). A body that cannot be
/// decoded as `ApiResponse<ValidationReport>` is reported as an explicit
/// `Err` and is never silently treated as a valid report.
pub fn pipeline_report_is_invalid(body : String) -> Result[Bool, String] {
  match decode_validation_report(body) {
    Some(report) => Ok(!report.valid)
    None =>
      Err(
        "validation response body does not decode as ApiResponse<ValidationReport>",
      )
  }
}

///|
/// Render a 2xx response body in the selected output mode with an exit code.
fn format_success_payload(
  operation : CliOperation,
  body : String,
  json_mode : Bool,
  exit_code : Int32,
) -> CliOutput {
  if json_mode {
    { stdout: body, stderr: "", exit_code, }
  } else {
    { stdout: format_success_human(operation, body), stderr: "", exit_code, }
  }
}

///|
/// Format an HTTP response (success or API error) into CLI output.
///
/// For `PipelineValidate` on 2xx, an undecodable body is an explicit
/// `INVALID_RESPONSE` error (exit 1) instead of a silent success.
pub fn format_http_response(
  operation : CliOperation,
  status : Int32,
  body : String,
  json_mode : Bool,
) -> CliOutput {
  if status >= 200 && status < 300 {
    match operation {
      PipelineValidate(_) =>
        match pipeline_report_is_invalid(body) {
          Ok(invalid) =>
            format_success_payload(
              operation,
              body,
              json_mode,
              if invalid {
                1
              } else {
                0
              },
            )
          Err(message) =>
            format_error_output("INVALID_RESPONSE", message, json_mode, 1)
        }
      _ => format_success_payload(operation, body, json_mode, 0)
    }
  } else {
    let exit_code = exit_code_for_status(status)
    if json_mode {
      { stdout: body, stderr: "", exit_code, }
    } else {
      let message = api_error_message(body)
      { stdout: "", stderr: "opforge: HTTP \{status}: \{message}", exit_code, }
    }
  }
}
