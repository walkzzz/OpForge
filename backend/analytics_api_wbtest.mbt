///|
fn analytics_pipeline(
  id : String,
  ops : Array[String],
) -> @shared.PipelineDefinition {
  let steps : Array[@shared.StepSpec] = []
  for index, op in ops {
    steps.push(@shared.StepSpec::new("s\{index}", @shared.OperatorRef::new(op)))
  }
  @shared.PipelineDefinition::linear(id, id, steps)
}

///|
async fn analytics_save_pipeline(
  dir : String,
  pipeline : @shared.PipelineDefinition,
) -> Unit {
  match @runtime.save_pipeline(dir, pipeline) {
    Ok(_) => ()
    Err(error) => abort("save_pipeline failed: \{error.message}")
  }
}

///|
async fn analytics_snapshot(dir : String) -> Array[String] {
  let root = "\{dir}/pipelines"
  let exists = @fs.exists(root) catch { _ => false }
  if !exists {
    return []
  }
  let names = @fs.readdir(root, sort=true) catch {
    _ => abort("readdir failed")
  }
  let out : Array[String] = []
  for name in names {
    let text = @fs.read_text("\{root}/\{name}") catch {
      _ => abort("read failed")
    }
    out.push("\{name}:\{text}")
  }
  out
}

///|
fn analytics_decode_report(
  text : String,
) -> @shared.ApiResponse[@shared.CompositionReport] {
  let parsed : @shared.ApiResponse[@shared.CompositionReport]? = Some(
    @json.from_json(@json.parse(text)),
  ) catch {
    _ => None
  }
  match parsed {
    Some(response) => response
    None => abort("invalid composition report payload: \{text}")
  }
}

///|
fn analytics_report_data(
  response : @shared.ApiResponse[@shared.CompositionReport],
) -> @shared.CompositionReport {
  match response.data {
    Some(report) => report
    None => abort("missing composition report data")
  }
}

///|
async test "analytics compositions endpoint returns deterministic report and stays read-only" {
  let dir = @fs.tmpdir(prefix="opforge-analytics-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  analytics_save_pipeline(dir, analytics_pipeline("p1", ["a", "b", "c"]))
  analytics_save_pipeline(dir, analytics_pipeline("p2", ["a", "b"]))
  analytics_save_pipeline(dir, analytics_pipeline("p3", ["b", "c"]))
  let before = analytics_snapshot(dir)
  with_api_server(store, async fn(base) {
    let (default_header, default_body) = @http.get(
      "\{base}/api/v1/analytics/compositions",
    )
    assert_eq(default_header.code, 200)
    let default_text = default_body.text()
    let default_response = analytics_decode_report(default_text)
    assert_true(default_response.ok)
    let default_report = analytics_report_data(default_response)
    assert_eq(default_report.pipelines_analyzed, 3)
    assert_eq(default_report.total_patterns, 3)
    assert_eq(default_report.truncated, false)
    assert_eq(default_report.min_support, 1)
    assert_eq(default_report.max_pattern_length, 3)
    assert_eq(default_report.max_results, 20)
    assert_eq(default_report.recommendations.length(), 3)
    assert_eq(default_report.recommendations[0].operators, ["a", "b"])
    assert_eq(default_report.recommendations[0].pipeline_ids, ["p1", "p2"])
    // Repeat call yields byte-identical payload (reproducible).
    let (_, repeat_body) = @http.get("\{base}/api/v1/analytics/compositions")
    assert_eq(repeat_body.text(), default_text)
    // Explicit min_support filters lower-support patterns.
    let (filtered_header, filtered_body) = @http.get(
      "\{base}/api/v1/analytics/compositions?min_support=2",
    )
    assert_eq(filtered_header.code, 200)
    let filtered = analytics_report_data(
      analytics_decode_report(filtered_body.text()),
    )
    assert_eq(filtered.total_patterns, 2)
    assert_eq(filtered.truncated, false)
    assert_eq(filtered.min_support, 2)
    assert_eq(filtered.recommendations.length(), 2)
    assert_eq(filtered.recommendations[1].operators, ["b", "c"])
    // Explicit max_pattern_length and max_results truncate deterministically.
    let (trunc_header, trunc_body) = @http.get(
      "\{base}/api/v1/analytics/compositions?min_support=1&max_pattern_length=2&max_results=1",
    )
    assert_eq(trunc_header.code, 200)
    let trunc = analytics_report_data(
      analytics_decode_report(trunc_body.text()),
    )
    assert_eq(trunc.total_patterns, 2)
    assert_eq(trunc.truncated, true)
    assert_eq(trunc.max_pattern_length, 2)
    assert_eq(trunc.max_results, 1)
    assert_eq(trunc.recommendations.length(), 1)
    assert_eq(trunc.recommendations[0].operators, ["a", "b"])
    // Blank query values fall back to defaults.
    let (blank_header, blank_body) = @http.get(
      "\{base}/api/v1/analytics/compositions?min_support=&max_results=",
    )
    assert_eq(blank_header.code, 200)
    let blank = analytics_report_data(
      analytics_decode_report(blank_body.text()),
    )
    assert_eq(blank.min_support, 1)
    assert_eq(blank.max_results, 20)
  })
  let after = analytics_snapshot(dir)
  assert_eq(after, before)
}

///|
async test "analytics compositions rejects invalid query values" {
  let dir = @fs.tmpdir(prefix="opforge-analytics-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  analytics_save_pipeline(dir, analytics_pipeline("p1", ["a", "b"]))
  with_api_server(store, async fn(base) {
    let cases : Array[String] = [
      "min_support=0", "min_support=1001", "min_support=abc", "max_pattern_length=1",
      "max_pattern_length=5", "max_pattern_length=two", "max_results=0", "max_results=201",
      "max_results=1.5",
    ]
    for query in cases {
      let (header, body) = @http.get(
        "\{base}/api/v1/analytics/compositions?\{query}",
      )
      assert_eq(header.code, 400)
      assert_error_payload(body.text(), @shared.ErrorCode::ValidationError)
    }
    let (range_header, range_body) = @http.get(
      "\{base}/api/v1/analytics/compositions?max_results=201",
    )
    assert_eq(range_header.code, 400)
    assert_true(range_body.text().contains("max_results"))
  })
}

///|
async test "analytics compositions rejects non GET methods and unknown paths" {
  let dir = @fs.tmpdir(prefix="opforge-analytics-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    let (empty_header, empty_body) = @http.get(
      "\{base}/api/v1/analytics/compositions",
    )
    assert_eq(empty_header.code, 200)
    let empty = analytics_report_data(
      analytics_decode_report(empty_body.text()),
    )
    assert_eq(empty.pipelines_analyzed, 0)
    assert_eq(empty.total_patterns, 0)
    assert_eq(empty.truncated, false)
    assert_eq(empty.recommendations.length(), 0)
    let (post_header, post_body) = @http.post_text(
      "\{base}/api/v1/analytics/compositions",
      "{}",
    )
    assert_eq(post_header.code, 405)
    assert_error_payload(post_body.text(), @shared.ErrorCode::MethodNotAllowed)
    let (delete_header, delete_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/analytics/compositions",
      "",
    )
    assert_eq(delete_header.code, 405)
    assert_error_payload(
      delete_body.text(),
      @shared.ErrorCode::MethodNotAllowed,
    )
    let (unknown_header, unknown_body) = @http.get(
      "\{base}/api/v1/analytics/unknown",
    )
    assert_eq(unknown_header.code, 404)
    assert_true(unknown_body.text().contains("NOT_FOUND"))
  })
}
