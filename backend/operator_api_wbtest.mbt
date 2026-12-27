///|
fn api_descriptor(
  id : String,
  version : String,
  category : String,
  status : @shared.OperatorStatus,
) -> @shared.OperatorDescriptor {
  {
    ..@shared.OperatorDescriptor::new(id, "Operator \{id}", version),
    category,
    modalities: ["text"],
    description: "desc for \{id}",
    tags: [category],
    status,
  }
}

///|
fn descriptor_body(descriptor : @shared.OperatorDescriptor) -> String {
  descriptor.to_json().stringify()
}

///|
async fn with_api_server(
  store : @runtime.FileOperatorStore,
  run : async (String) -> Unit,
) -> Unit {
  let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port
  @async.with_task_group <| group => {
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever((request, conn) => handle_request(request, conn, store))
    }
    run("http://127.0.0.1:\{port}")
  }
}

///|
fn parse_descriptor_payload(
  text : String,
) -> @shared.ApiResponse[@shared.OperatorDescriptor] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_list_payload(
  text : String,
) -> @shared.ApiResponse[@shared.OperatorListResult] raise {
  @json.from_json(@json.parse(text))
}

///|
fn assert_error_payload(
  text : String,
  expected : @shared.ErrorCode,
) -> Unit raise {
  let parsed : @shared.ApiResponse[String] = @json.from_json(@json.parse(text))
  assert_true(!parsed.ok)
  match parsed.error {
    Some(error) => assert_eq(error.code, expected)
    None => abort("missing error payload")
  }
}

///|
fn descriptor_data(
  response : @shared.ApiResponse[@shared.OperatorDescriptor],
) -> @shared.OperatorDescriptor {
  match response.data {
    Some(value) => value
    None => abort("missing response data")
  }
}

///|
async test "operator API lifecycle persists across restart" {
  let dir = @fs.tmpdir(prefix="opforge-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  let draft = api_descriptor(
    "text.upper",
    "1.0.0",
    "text",
    @shared.OperatorStatus::Draft,
  )
  with_api_server(store, async fn(base) {
    // Register.
    let (register_header, register_body) = @http.post_text(
      "\{base}/api/v1/operators",
      descriptor_body(draft),
    )
    assert_eq(register_header.code, 201)
    let created = parse_descriptor_payload(register_body.text())
    assert_true(created.ok)
    assert_eq(descriptor_data(created).id, "text.upper")
    // Duplicate registration conflicts.
    let (dup_header, dup_body) = @http.post_text(
      "\{base}/api/v1/operators",
      descriptor_body(draft),
    )
    assert_eq(dup_header.code, 409)
    assert_error_payload(dup_body.text(), @shared.ErrorCode::Conflict)
    // List includes the draft.
    let (list_header, list_body) = @http.get("\{base}/api/v1/operators")
    assert_eq(list_header.code, 200)
    let listed = parse_list_payload(list_body.text())
    assert_true(listed.ok)
    match listed.data {
      Some(result) => assert_eq(result.total, 1)
      None => abort("missing list data")
    }
    // No active version yet.
    let (no_active_header, no_active_body) = @http.get(
      "\{base}/api/v1/operators/text.upper",
    )
    assert_eq(no_active_header.code, 404)
    assert_error_payload(no_active_body.text(), @shared.ErrorCode::NotFound)
    // Version detail.
    let (version_header, version_body) = @http.get(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0",
    )
    assert_eq(version_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(version_body.text())).version,
      "1.0.0",
    )
    // Update draft.
    let updated = { ..draft, description: "updated description", }
    let (update_header, update_body) = @http.put_text(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0",
      descriptor_body(updated),
    )
    assert_eq(update_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(update_body.text())).description,
      "updated description",
    )
    // Activate.
    let (activate_header, activate_body) = @http.post_text(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0/activate",
      "",
    )
    assert_eq(activate_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(activate_body.text())).status,
      @shared.OperatorStatus::Active,
    )
    // Latest active lookup works.
    let (active_header, active_body) = @http.get(
      "\{base}/api/v1/operators/text.upper",
    )
    assert_eq(active_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(active_body.text())).status,
      @shared.OperatorStatus::Active,
    )
    // Deprecate, then illegal re-activate returns 409.
    let (deprecate_header, deprecate_body) = @http.post_text(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0/deprecate",
      "",
    )
    assert_eq(deprecate_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(deprecate_body.text())).status,
      @shared.OperatorStatus::Deprecated,
    )
    let (reactivate_header, reactivate_body) = @http.post_text(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0/activate",
      "",
    )
    assert_eq(reactivate_header.code, 409)
    assert_error_payload(reactivate_body.text(), @shared.ErrorCode::Conflict)
    // Delete draft succeeds; deleting active conflicts.
    let trim = api_descriptor(
      "text.trim",
      "1.0.0",
      "text",
      @shared.OperatorStatus::Draft,
    )
    let (trim_header, _) = @http.post_text(
      "\{base}/api/v1/operators",
      descriptor_body(trim),
    )
    assert_eq(trim_header.code, 201)
    let (delete_header, delete_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/operators/text.trim/versions/1.0.0",
      "",
    )
    assert_eq(delete_header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(delete_body.text())).id,
      "text.trim",
    )
    let (active_delete_header, active_delete_body) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/operators/text.upper/versions/1.0.0",
      "",
    )
    assert_eq(active_delete_header.code, 409)
    assert_error_payload(active_delete_body.text(), @shared.ErrorCode::Conflict)
  })
  // Restart: load from disk and serve the persisted state again.
  let reloaded = match @runtime.load_operator_store(Some(dir)) {
    Ok(value) => value
    Err(error) => abort("reload failed: \{error.message}")
  }
  assert_eq(reloaded.operator_count(), 1)
  with_api_server(reloaded, async fn(base) {
    let (header, body) = @http.get(
      "\{base}/api/v1/operators/text.upper/versions/1.0.0",
    )
    assert_eq(header.code, 200)
    assert_eq(
      descriptor_data(parse_descriptor_payload(body.text())).status,
      @shared.OperatorStatus::Deprecated,
    )
  })
}

///|
async test "operator API filters, sorts and reports errors" {
  let dir = @fs.tmpdir(prefix="opforge-api-filter-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  let alpha = api_descriptor(
    "alpha.text",
    "1.0.0",
    "text",
    @shared.OperatorStatus::Active,
  )
  let beta : @shared.OperatorDescriptor = {
    ..api_descriptor(
      "beta.image",
      "1.0.0",
      "image",
      @shared.OperatorStatus::Active,
    ),
    modalities: ["image"],
    tags: ["image-tag"],
  }
  let gamma = api_descriptor(
    "gamma.text",
    "1.0.0",
    "text",
    @shared.OperatorStatus::Draft,
  )
  for descriptor in [alpha, beta, gamma] {
    match @core.register_operator(store, descriptor) {
      Ok(_) => ()
      Err(error) => abort("register failed: \{error.message}")
    }
  }
  with_api_server(store, async fn(base) {
    let (category_header, category_body) = @http.get(
      "\{base}/api/v1/operators?category=text",
    )
    assert_eq(category_header.code, 200)
    match parse_list_payload(category_body.text()).data {
      Some(result) => assert_eq(result.total, 2)
      None => abort("missing category data")
    }
    let (_, modality_body) = @http.get(
      "\{base}/api/v1/operators?modality=image",
    )
    match parse_list_payload(modality_body.text()).data {
      Some(result) => assert_eq(result.total, 1)
      None => abort("missing modality data")
    }
    let (_, tag_body) = @http.get("\{base}/api/v1/operators?tag=image-tag")
    match parse_list_payload(tag_body.text()).data {
      Some(result) => assert_eq(result.total, 1)
      None => abort("missing tag data")
    }
    let (_, status_body) = @http.get("\{base}/api/v1/operators?status=active")
    match parse_list_payload(status_body.text()).data {
      Some(result) => assert_eq(result.total, 2)
      None => abort("missing status data")
    }
    let (_, keyword_body) = @http.get("\{base}/api/v1/operators?keyword=alpha")
    match parse_list_payload(keyword_body.text()).data {
      Some(result) => {
        assert_eq(result.total, 1)
        assert_eq(result.items[0].id, "alpha.text")
      }
      None => abort("missing keyword data")
    }
    // Stable ordering and pagination.
    let (_, page1_body) = @http.get(
      "\{base}/api/v1/operators?page=1&page_size=2",
    )
    match parse_list_payload(page1_body.text()).data {
      Some(result) => {
        assert_eq(result.total, 3)
        assert_eq(result.items.length(), 2)
        assert_eq(result.items[0].id, "alpha.text")
        assert_eq(result.items[1].id, "beta.image")
      }
      None => abort("missing page1 data")
    }
    let (_, page2_body) = @http.get(
      "\{base}/api/v1/operators?page=2&page_size=2",
    )
    match parse_list_payload(page2_body.text()).data {
      Some(result) => {
        assert_eq(result.items.length(), 1)
        assert_eq(result.items[0].id, "gamma.text")
      }
      None => abort("missing page2 data")
    }
    // Invalid pagination and status filters.
    let (bad_page_header, bad_page_body) = @http.get(
      "\{base}/api/v1/operators?page=0",
    )
    assert_eq(bad_page_header.code, 400)
    assert_error_payload(
      bad_page_body.text(),
      @shared.ErrorCode::ValidationError,
    )
    let (bad_status_header, bad_status_body) = @http.get(
      "\{base}/api/v1/operators?status=bogus",
    )
    assert_eq(bad_status_header.code, 400)
    assert_error_payload(
      bad_status_body.text(),
      @shared.ErrorCode::ValidationError,
    )
    // Invalid JSON body.
    let (bad_json_header, bad_json_body) = @http.post_text(
      "\{base}/api/v1/operators",
      "not json",
    )
    assert_eq(bad_json_header.code, 400)
    assert_error_payload(bad_json_body.text(), @shared.ErrorCode::InvalidJson)
    // Missing operator.
    let (missing_header, missing_body) = @http.get(
      "\{base}/api/v1/operators/missing",
    )
    assert_eq(missing_header.code, 404)
    assert_error_payload(missing_body.text(), @shared.ErrorCode::NotFound)
  })
}

///|
async test "seeded store serves example operators over API" {
  let dir = @fs.tmpdir(prefix="opforge-api-seed-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let previous = @env.get_env_var("OPFORGE_NO_SEED")
  defer (match previous {
    Some(value) => @env.set_env_var("OPFORGE_NO_SEED", value)
    None => @env.unset_env_var("OPFORGE_NO_SEED")
  })
  @env.unset_env_var("OPFORGE_NO_SEED")
  let store = @runtime.FileOperatorStore::empty(dir)
  let seeded = match @runtime.seed_example_operators(store) {
    Ok(count) => count
    Err(error) => abort("seed failed: \{error.message}")
  }
  assert_eq(seeded, 2)
  with_api_server(store, async fn(base) {
    let (list_header, list_body) = @http.get("\{base}/api/v1/operators")
    assert_eq(list_header.code, 200)
    match parse_list_payload(list_body.text()).data {
      Some(result) => assert_eq(result.total, 2)
      None => abort("missing seeded list")
    }
    let (echo_header, echo_body) = @http.get("\{base}/api/v1/operators/echo")
    assert_eq(echo_header.code, 200)
    let echo = descriptor_data(parse_descriptor_payload(echo_body.text()))
    assert_eq(echo.runtime_kind, @shared.RuntimeKind::Process)
    assert_eq(echo.status, @shared.OperatorStatus::Active)
  })
}

///|
fn parse_generated_payload(
  text : String,
) -> @shared.ApiResponse[@shared.GeneratedOperator] raise {
  @json.from_json(@json.parse(text))
}

///|
fn parse_batch_payload(
  text : String,
) -> @shared.ApiResponse[Array[@shared.OperatorDescriptor]] raise {
  @json.from_json(@json.parse(text))
}

///|
fn generated_data(
  response : @shared.ApiResponse[@shared.GeneratedOperator],
) -> @shared.GeneratedOperator {
  match response.data {
    Some(value) => value
    None => abort("missing generated operator data")
  }
}

///|
fn generated_affix_spec(auto_register : Bool) -> String {
  let request : @shared.OpGenRequest = {
    ..@shared.OpGenRequest::new(
      "text.affix", "gen.affix", "Generated Affix", "1.0.0",
    ),
    params: [
      {
        ..@shared.OpGenParamDecl::new("prefix"),
        default_value: Some(@shared.ParamValue::StringValue("[")),
      },
      {
        ..@shared.OpGenParamDecl::new("suffix"),
        default_value: Some(@shared.ParamValue::StringValue("]")),
      },
    ],
    timestamp_ms: Some(1700000000000L),
    auto_register: Some(auto_register),
  }
  request.to_json().stringify()
}

///|
async test "operator generate API previews persists script and auto-registers" {
  let dir = @fs.tmpdir(prefix="opforge-gen-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    // Preview: script persisted, operator NOT registered.
    let (preview_header, preview_body) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      generated_affix_spec(false),
    )
    assert_eq(preview_header.code, 200)
    let preview = parse_generated_payload(preview_body.text())
    assert_true(preview.ok)
    let generated = generated_data(preview)
    assert_eq(generated.template, "text.affix")
    assert_eq(generated.output_name, "output.txt")
    assert_eq(generated.script_name, "gen_affix.py")
    assert_eq(generated.descriptor.id, "gen.affix")
    assert_eq(generated.descriptor.version, "1.0.0")
    assert_eq(generated.descriptor.status, @shared.OperatorStatus::Active)
    assert_eq(generated.descriptor.created_at, 1700000000000L)
    assert_true(
      generated.script.contains("result = args.prefix + text + args.suffix"),
    )
    let expected_script_path = @runtime.generated_script_path(
      dir, "gen_affix.py",
    )
    assert_eq(generated.script_path, expected_script_path)
    assert_true(@fs.exists(expected_script_path))
    assert_eq(@fs.read_text(expected_script_path), generated.script)
    let (missing_header, _) = @http.get("\{base}/api/v1/operators/gen.affix")
    assert_eq(missing_header.code, 404)
    // Auto register: 201 and visible via GET.
    let (reg_header, reg_body) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      generated_affix_spec(true),
    )
    assert_eq(reg_header.code, 201)
    let registered = parse_generated_payload(reg_body.text())
    assert_true(registered.ok)
    assert_eq(generated_data(registered).descriptor.id, "gen.affix")
    // Identical script re-saved idempotently on the second request.
    assert_eq(@fs.read_text(expected_script_path), generated.script)
    let (got_header, got_body) = @http.get("\{base}/api/v1/operators/gen.affix")
    assert_eq(got_header.code, 200)
    let got = descriptor_data(parse_descriptor_payload(got_body.text()))
    assert_eq(got.id, "gen.affix")
    assert_eq(got.runtime_kind, @shared.RuntimeKind::Process)
    match got.process_command {
      Some(command) => {
        assert_eq(command.program, "python")
        assert_eq(command.args, [
          expected_script_path, "--prefix", "{param.prefix}", "--suffix", "{param.suffix}",
        ])
      }
      None => abort("missing process_command")
    }
    // Repeating an auto-register request conflicts with the existing version.
    let (dup_header, dup_body) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      generated_affix_spec(true),
    )
    assert_eq(dup_header.code, 409)
    assert_error_payload(dup_body.text(), @shared.ErrorCode::Conflict)
  })
}

///|
async test "operator generate API rejects invalid specs without writing scripts" {
  let dir = @fs.tmpdir(prefix="opforge-gen-bad-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    // Unknown template -> 400 VALIDATION_ERROR.
    let bad_template : Json = {
      "template": "text.nope",
      "id": "gen.bad",
      "name": "Bad",
      "version": "1.0.0",
    }
    let (h1, b1) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      bad_template.stringify(),
    )
    assert_eq(h1.code, 400)
    assert_error_payload(b1.text(), @shared.ErrorCode::ValidationError)
    // Malformed JSON -> 400 INVALID_JSON.
    let (h2, b2) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      "{not json",
    )
    assert_eq(h2.code, 400)
    assert_error_payload(b2.text(), @shared.ErrorCode::InvalidJson)
    // Well-formed JSON that is not a generation request -> 400 VALIDATION_ERROR.
    let (h3, b3) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      "{\"template\": 1}",
    )
    assert_eq(h3.code, 400)
    assert_error_payload(b3.text(), @shared.ErrorCode::ValidationError)
    // Invalid operator id -> 400 and nothing written.
    let bad_id : Json = {
      "template": "text.case",
      "id": "bad id",
      "name": "Bad",
      "version": "1.0.0",
      "auto_register": true,
    }
    let (h4, b4) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      bad_id.stringify(),
    )
    assert_eq(h4.code, 400)
    assert_error_payload(b4.text(), @shared.ErrorCode::ValidationError)
    assert_true(!@fs.exists(@runtime.generated_scripts_dir(dir)))
    // Reserved endpoints reject GET with 405.
    let (h5, b5) = @http.get("\{base}/api/v1/operators/generate")
    assert_eq(h5.code, 405)
    assert_error_payload(b5.text(), @shared.ErrorCode::MethodNotAllowed)
  })
}

///|
async test "operator generate API supports configurable output name" {
  let dir = @fs.tmpdir(prefix="opforge-gen-named-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    let spec : Json = {
      "template": "text.case",
      "id": "gen.named",
      "name": "Generated Named",
      "version": "1.0.0",
      "output_name": "named.txt",
      "auto_register": false,
    }
    let (header, body) = @http.post_text(
      "\{base}/api/v1/operators/generate",
      spec.stringify(),
    )
    assert_eq(header.code, 200)
    let response = parse_generated_payload(body.text())
    assert_true(response.ok)
    let generated = generated_data(response)
    assert_eq(generated.output_name, "named.txt")
    assert_eq(generated.template, "text.case")
    assert_true(
      generated.script.contains(
        "with open(os.path.join(output_dir, 'named.txt'), 'w', encoding='utf-8') as handle:",
      ),
    )
    let script_path = @runtime.generated_script_path(dir, "gen_named.py")
    assert_eq(generated.script_path, script_path)
    assert_true(@fs.exists(script_path))
    assert_eq(@fs.read_text(script_path), generated.script)
  })
}

///|
async test "operator generate API rejects invalid output name without writing script" {
  let dir = @fs.tmpdir(prefix="opforge-gen-badname-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    for bad_name in ["../escape.txt", "sub/out.txt", ".hidden"] {
      let spec : Json = {
        "template": "text.case",
        "id": "gen.badname",
        "name": "Generated Bad Name",
        "version": "1.0.0",
        "output_name": bad_name,
        "auto_register": true,
      }
      let (header, body) = @http.post_text(
        "\{base}/api/v1/operators/generate",
        spec.stringify(),
      )
      assert_eq(header.code, 400)
      assert_error_payload(body.text(), @shared.ErrorCode::ValidationError)
    }
    assert_true(!@fs.exists(@runtime.generated_scripts_dir(dir)))
  })
}

///|
async test "operator batch API registers atomically" {
  let dir = @fs.tmpdir(prefix="opforge-batch-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    let a = api_descriptor(
      "gen.a",
      "1.0.0",
      "text",
      @shared.OperatorStatus::Active,
    )
    let b = api_descriptor(
      "gen.b",
      "1.0.0",
      "text",
      @shared.OperatorStatus::Active,
    )
    // Empty batch -> 400.
    let (h0, b0) = @http.post_text(
      "\{base}/api/v1/operators/batch",
      "{\"operators\": []}",
    )
    assert_eq(h0.code, 400)
    assert_error_payload(b0.text(), @shared.ErrorCode::ValidationError)
    // Invalid descriptor in batch -> 400 and zero writes.
    let invalid = { ..b, name: "", }
    let invalid_body : Json = { "operators": [a.to_json(), invalid.to_json()] }
    let (h1, b1) = @http.post_text(
      "\{base}/api/v1/operators/batch",
      invalid_body.stringify(),
    )
    assert_eq(h1.code, 400)
    assert_error_payload(b1.text(), @shared.ErrorCode::ValidationError)
    let (l1, lb1) = @http.get("\{base}/api/v1/operators")
    assert_eq(l1.code, 200)
    match parse_list_payload(lb1.text()).data {
      Some(result) => assert_eq(result.total, 0)
      None => abort("missing list data")
    }
    // Successful batch -> 201 with the store's final state.
    let ok_body : Json = { "operators": [a.to_json(), b.to_json()] }
    let (h2, b2) = @http.post_text(
      "\{base}/api/v1/operators/batch",
      ok_body.stringify(),
    )
    assert_eq(h2.code, 201)
    let batch = parse_batch_payload(b2.text())
    assert_true(batch.ok)
    match batch.data {
      Some(list) => {
        assert_eq(list.length(), 2)
        assert_eq(list[0].id, "gen.a")
        assert_eq(list[1].id, "gen.b")
      }
      None => abort("missing batch data")
    }
    // Conflict with an existing id@version -> 409 and zero writes.
    let c = api_descriptor(
      "gen.c",
      "1.0.0",
      "text",
      @shared.OperatorStatus::Active,
    )
    let conflict_body : Json = { "operators": [c.to_json(), a.to_json()] }
    let (h3, b3) = @http.post_text(
      "\{base}/api/v1/operators/batch",
      conflict_body.stringify(),
    )
    assert_eq(h3.code, 409)
    assert_error_payload(b3.text(), @shared.ErrorCode::Conflict)
    let (l2, lb2) = @http.get("\{base}/api/v1/operators")
    assert_eq(l2.code, 200)
    match parse_list_payload(lb2.text()).data {
      Some(result) => assert_eq(result.total, 2)
      None => abort("missing list data")
    }
    let (h4, b4) = @http.get("\{base}/api/v1/operators/batch")
    assert_eq(h4.code, 405)
    assert_error_payload(b4.text(), @shared.ErrorCode::MethodNotAllowed)
  })
}
