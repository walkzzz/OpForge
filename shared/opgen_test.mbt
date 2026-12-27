///|
test "opgen template catalog is deterministic" {
  assert_eq(@shared.opgen_template_names(), [
    "text.affix", "text.case", "text.repeat", "text.replace",
  ])
}

///|
test "derive_param_specs derives slots and required from defaults" {
  let affix = match @shared.derive_param_specs("text.affix", []) {
    Ok(specs) => specs
    Err(_) => abort("text.affix derive failed")
  }
  assert_eq(affix.length(), 2)
  assert_eq(affix[0].name, "prefix")
  assert_eq(affix[0].param_type, @shared.ParamType::String)
  assert_eq(affix[0].required, false)
  assert_eq(affix[0].default_value, Some(@shared.ParamValue::StringValue("")))
  assert_eq(affix[0].description, "Text prepended to the input")
  assert_eq(affix[1].name, "suffix")
  assert_eq(affix[1].default_value, Some(@shared.ParamValue::StringValue("")))
  assert_eq(affix[1].description, "Text appended to the input")
  let replace = match @shared.derive_param_specs("text.replace", []) {
    Ok(specs) => specs
    Err(_) => abort("text.replace derive failed")
  }
  assert_eq(replace[0].name, "search")
  assert_eq(replace[0].required, true)
  assert_eq(replace[0].default_value, None)
  assert_eq(replace[1].name, "replacement")
  assert_eq(replace[1].required, false)
  let repeat = match @shared.derive_param_specs("text.repeat", []) {
    Ok(specs) => specs
    Err(_) => abort("text.repeat derive failed")
  }
  assert_eq(repeat[0].name, "times")
  assert_eq(repeat[0].param_type, @shared.ParamType::Int)
  assert_eq(repeat[0].required, true)
  assert_eq(repeat[0].min_value, Some(1.0))
  assert_eq(repeat[0].max_value, Some(100.0))
  assert_eq(repeat[1].name, "separator")
  assert_eq(
    repeat[1].default_value,
    Some(@shared.ParamValue::StringValue("\n")),
  )
  let case_specs = match @shared.derive_param_specs("text.case", []) {
    Ok(specs) => specs
    Err(_) => abort("text.case derive failed")
  }
  assert_eq(case_specs.length(), 1)
  assert_eq(case_specs[0].name, "mode")
  assert_eq(
    case_specs[0].param_type,
    @shared.ParamType::Enum(["upper", "lower", "title"]),
  )
  assert_eq(
    case_specs[0].default_value,
    Some(@shared.ParamValue::EnumValue("upper")),
  )
  assert_eq(case_specs[0].required, false)
}

///|
test "derive_param_specs applies declaration overrides" {
  let decls : Array[@shared.OpGenParamDecl] = [
    {
      ..@shared.OpGenParamDecl::new("prefix"),
      default_value: Some(@shared.ParamValue::StringValue("[")),
      description: Some("Open bracket"),
    },
    { ..@shared.OpGenParamDecl::new("suffix"), description: Some("   "), },
  ]
  let affix = match @shared.derive_param_specs("text.affix", decls) {
    Ok(specs) => specs
    Err(_) => abort("text.affix derive failed")
  }
  assert_eq(affix[0].default_value, Some(@shared.ParamValue::StringValue("[")))
  assert_eq(affix[0].required, false)
  assert_eq(affix[0].description, "Open bracket")
  assert_eq(affix[1].description, "Text appended to the input")
  // An explicit default flips a template-required slot to optional.
  let replace = match
    @shared.derive_param_specs("text.replace", [
      {
        ..@shared.OpGenParamDecl::new("search"),
        default_value: Some(@shared.ParamValue::StringValue("foo")),
      },
    ]) {
    Ok(specs) => specs
    Err(_) => abort("text.replace derive failed")
  }
  assert_eq(replace[0].required, false)
  assert_eq(
    replace[0].default_value,
    Some(@shared.ParamValue::StringValue("foo")),
  )
  // Numeric overrides: explicit default and tighter range.
  let repeat = match
    @shared.derive_param_specs("text.repeat", [
      {
        ..@shared.OpGenParamDecl::new("times"),
        default_value: Some(@shared.ParamValue::IntValue(3)),
        min_value: Some(2.0),
        max_value: Some(5.0),
      },
    ]) {
    Ok(specs) => specs
    Err(_) => abort("text.repeat derive failed")
  }
  assert_eq(repeat[0].required, false)
  assert_eq(repeat[0].default_value, Some(@shared.ParamValue::IntValue(3)))
  assert_eq(repeat[0].min_value, Some(2.0))
  assert_eq(repeat[0].max_value, Some(5.0))
  // Declaration order does not affect slot order.
  let reversed = match
    @shared.derive_param_specs("text.affix", [
      {
        ..@shared.OpGenParamDecl::new("suffix"),
        default_value: Some(@shared.ParamValue::StringValue("]")),
      },
      {
        ..@shared.OpGenParamDecl::new("prefix"),
        default_value: Some(@shared.ParamValue::StringValue("[")),
      },
    ]) {
    Ok(specs) => specs
    Err(_) => abort("text.affix derive failed")
  }
  assert_eq(reversed[0].name, "prefix")
  assert_eq(reversed[1].name, "suffix")
}

///|
fn expect_opgen_err(
  result : Result[Array[@shared.ParamSpec], @shared.OpforgeError],
) -> @shared.OpforgeError {
  match result {
    Err(error) => error
    Ok(_) => abort("expected derive_param_specs to fail")
  }
}

///|
test "derive_param_specs rejects invalid declarations" {
  let unknown = expect_opgen_err(@shared.derive_param_specs("text.nope", []))
  assert_eq(unknown.code, @shared.ErrorCode::ValidationError)
  assert_true(unknown.message.contains("unknown template"))
  assert_true(unknown.message.contains("text.affix"))
  let stray = expect_opgen_err(
    @shared.derive_param_specs("text.affix", [
      @shared.OpGenParamDecl::new("bogus"),
    ]),
  )
  assert_true(stray.message.contains("not a slot"))
  let dup = expect_opgen_err(
    @shared.derive_param_specs("text.affix", [
      @shared.OpGenParamDecl::new("prefix"),
      @shared.OpGenParamDecl::new("prefix"),
    ]),
  )
  assert_true(dup.message.contains("duplicate parameter declaration"))
  let wrong_type = expect_opgen_err(
    @shared.derive_param_specs("text.affix", [
      {
        ..@shared.OpGenParamDecl::new("prefix"),
        default_value: Some(@shared.ParamValue::IntValue(1)),
      },
    ]),
  )
  assert_true(wrong_type.message.contains("prefix"))
  let out_of_range = expect_opgen_err(
    @shared.derive_param_specs("text.repeat", [
      {
        ..@shared.OpGenParamDecl::new("times"),
        default_value: Some(@shared.ParamValue::IntValue(200)),
      },
    ]),
  )
  assert_true(out_of_range.message.contains("times"))
  let bad_range = expect_opgen_err(
    @shared.derive_param_specs("text.repeat", [
      {
        ..@shared.OpGenParamDecl::new("times"),
        min_value: Some(10.0),
        max_value: Some(1.0),
      },
    ]),
  )
  assert_true(bad_range.message.contains("min_value"))
  let bad_enum = expect_opgen_err(
    @shared.derive_param_specs("text.case", [
      {
        ..@shared.OpGenParamDecl::new("mode"),
        default_value: Some(@shared.ParamValue::EnumValue("camel")),
      },
    ]),
  )
  assert_true(bad_enum.message.contains("mode"))
}

///|
fn affix_demo_request() -> @shared.OpGenRequest {
  {
    ..@shared.OpGenRequest::new(
      "text.affix", "gen.affix_demo", "Generated Affix Demo", "1.0.0",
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
  }
}

///|
test "generate_operator builds descriptor script and process command" {
  let generated = match
    @shared.generate_operator(affix_demo_request(), "/tmp/scripts") {
    Ok(value) => value
    Err(error) => abort("generate failed: \{error.message}")
  }
  assert_eq(generated.template, "text.affix")
  assert_eq(generated.output_name, "output.txt")
  assert_eq(generated.script_name, "gen_affix_demo.py")
  assert_eq(generated.script_path, "/tmp/scripts/gen_affix_demo.py")
  let descriptor = generated.descriptor
  assert_eq(descriptor.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(descriptor.id, "gen.affix_demo")
  assert_eq(descriptor.name, "Generated Affix Demo")
  assert_eq(descriptor.version, "1.0.0")
  assert_eq(descriptor.category, "text")
  assert_eq(descriptor.modalities, ["text"])
  assert_eq(descriptor.tags, ["text", "generated"])
  assert_eq(
    descriptor.description,
    "Generated text operator from template text.affix",
  )
  assert_eq(descriptor.runtime_kind, @shared.RuntimeKind::Process)
  assert_eq(descriptor.status, @shared.OperatorStatus::Active)
  assert_eq(descriptor.capabilities, @shared.Capabilities::new(true, false))
  assert_eq(descriptor.created_at, 1700000000000L)
  assert_eq(descriptor.updated_at, 1700000000000L)
  assert_eq(descriptor.params.length(), 2)
  assert_eq(
    descriptor.params[0].default_value,
    Some(@shared.ParamValue::StringValue("[")),
  )
  assert_eq(
    descriptor.params[1].default_value,
    Some(@shared.ParamValue::StringValue("]")),
  )
  match descriptor.process_command {
    Some(command) => {
      assert_eq(command.program, "python")
      assert_eq(command.args, [
        "/tmp/scripts/gen_affix_demo.py", "--prefix", "{param.prefix}", "--suffix",
        "{param.suffix}",
      ])
    }
    None => abort("missing process_command")
  }
  let script = generated.script
  assert_true(script.contains("parser.add_argument('--prefix', default='[')"))
  assert_true(script.contains("parser.add_argument('--suffix', default=']')"))
  assert_true(script.contains("result = args.prefix + text + args.suffix"))
  assert_true(script.contains("OPFORGE_INPUT_DIR"))
  assert_true(
    script.contains(
      "with open(os.path.join(output_dir, 'output.txt'), 'w', encoding='utf-8') as handle:",
    ),
  )
  assert_true(script.contains("gen.affix_demo@1.0.0"))
}

///|
test "generate operator honors explicit output name deterministically" {
  let request : @shared.OpGenRequest = {
    ..affix_demo_request(),
    output_name: Some("affix.txt"),
  }
  let first = match @shared.generate_operator(request, "/tmp/gen") {
    Ok(value) => value
    Err(error) => abort("explicit output generate failed: \{error.message}")
  }
  let second = match @shared.generate_operator(request, "/tmp/gen") {
    Ok(value) => value
    Err(_) => abort("second explicit output generate failed")
  }
  assert_eq(first, second)
  assert_eq(first.output_name, "affix.txt")
  assert_true(
    first.script.contains(
      "with open(os.path.join(output_dir, 'affix.txt'), 'w', encoding='utf-8') as handle:",
    ),
  )
  assert_true(first.script.contains("writes affix.txt in OPFORGE_OUTPUT_DIR"))
  assert_true(
    !first.script.contains("open(os.path.join(output_dir, 'output.txt')"),
  )
  assert_true(!first.script.contains("writes output.txt"))
  let parsed : @shared.GeneratedOperator = @json.from_json(
    @json.parse(first.to_json().stringify()),
  )
  assert_eq(parsed.output_name, "affix.txt")
  assert_eq(parsed, first)
  let parsed_request : @shared.OpGenRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed_request.output_name, Some("affix.txt"))
  assert_eq(parsed_request, request)
}

///|
test "generate operator rejects invalid output names" {
  let base = affix_demo_request()
  let invalid : Array[String] = [
    "", "   ", ".hidden", "a/b.txt", "a\\b.txt", "a..b.txt", "bad name.txt", "bad{name}.txt",
    "tab\tname.txt", "..", ".",
  ]
  for name in invalid {
    let result = @shared.generate_operator(
      { ..base, output_name: Some(name), },
      "/tmp/gen",
    )
    let error = match result {
      Err(error) => error
      Ok(_) => abort("expected invalid output_name rejection: \{name}")
    }
    assert_true(error.message.contains("output_name"))
  }
  let long = StringBuilder()
  for i = 0; i < 130; i = i + 1 {
    long.write_string("a")
  }
  let too_long = long.to_string() + ".txt"
  let error = match
    @shared.generate_operator(
      { ..base, output_name: Some(too_long), },
      "/tmp/gen",
    ) {
    Err(error) => error
    Ok(_) => abort("expected too-long output_name rejection")
  }
  assert_true(error.message.contains("output_name"))
}

///|
test "opgen_request_from_json accepts optional output_name" {
  let plain = @json.parse(
    "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Affix\",\"version\":\"1.0.0\"}",
  )
  let parsed_plain = match @shared.opgen_request_from_json(plain) {
    Some(value) => value
    None => abort("plain spec decode failed")
  }
  assert_eq(parsed_plain.output_name, None)
  let named = @json.parse(
    "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Affix\",\"version\":\"1.0.0\",\"output_name\":\"affix.txt\"}",
  )
  let parsed_named = match @shared.opgen_request_from_json(named) {
    Some(value) => value
    None => abort("named spec decode failed")
  }
  assert_eq(parsed_named.output_name, Some("affix.txt"))
}

///|
test "generate_operator is deterministic and honors explicit options" {
  let request = affix_demo_request()
  let first = match @shared.generate_operator(request, "/tmp/scripts") {
    Ok(value) => value
    Err(_) => abort("generate failed")
  }
  let second = match @shared.generate_operator(request, "/tmp/scripts") {
    Ok(value) => value
    Err(_) => abort("generate failed")
  }
  assert_eq(first, second)
  let custom = match
    @shared.generate_operator(
      {
        ..request,
        script_name: Some("custom_op.py"),
        program: Some("python3"),
        status: Some(@shared.OperatorStatus::Draft),
        category: Some("custom"),
        modalities: Some(["text", "json"]),
        description: Some("Custom description"),
        tags: Some(["custom"]),
        timestamp_ms: Some(42L),
      },
      "D:\\ops\\gen\\",
    ) {
    Ok(value) => value
    Err(error) => abort("generate failed: \{error.message}")
  }
  assert_eq(custom.script_name, "custom_op.py")
  assert_eq(custom.script_path, "D:/ops/gen/custom_op.py")
  assert_eq(custom.descriptor.category, "custom")
  assert_eq(custom.descriptor.modalities, ["text", "json"])
  assert_eq(custom.descriptor.description, "Custom description")
  assert_eq(custom.descriptor.tags, ["custom"])
  assert_eq(custom.descriptor.status, @shared.OperatorStatus::Draft)
  assert_eq(custom.descriptor.created_at, 42L)
  assert_eq(custom.descriptor.updated_at, 42L)
  match custom.descriptor.process_command {
    Some(command) => {
      assert_eq(command.program, "python3")
      assert_eq(command.args[0], "D:/ops/gen/custom_op.py")
    }
    None => abort("missing process_command")
  }
}

///|
test "generate_operator renders each template" {
  let case_gen = match
    @shared.generate_operator(
      @shared.OpGenRequest::new(
        "text.case", "gen.case_demo", "Case Demo", "1.0.0",
      ),
      "/tmp/gen",
    ) {
    Ok(value) => value
    Err(error) => abort("case generate failed: \{error.message}")
  }
  let case_script = case_gen.script
  assert_true(
    case_script.contains(
      "parser.add_argument('--mode', choices=['upper', 'lower', 'title'], default='upper')",
    ),
  )
  assert_true(case_script.contains("result = text.upper()"))
  assert_true(case_script.contains("result = text.title()"))
  assert_eq(
    case_gen.descriptor.process_command.map(fn(c) { c.args }),
    Some(["/tmp/gen/gen_case_demo.py", "--mode", "{param.mode}"]),
  )
  let replace_gen = match
    @shared.generate_operator(
      @shared.OpGenRequest::new(
        "text.replace", "gen.replace_demo", "Replace Demo", "1.0.0",
      ),
      "/tmp/gen",
    ) {
    Ok(value) => value
    Err(error) => abort("replace generate failed: \{error.message}")
  }
  assert_true(
    replace_gen.script.contains(
      "parser.add_argument('--search', required=True)",
    ),
  )
  assert_true(
    replace_gen.script.contains(
      "parser.add_argument('--replacement', default='')",
    ),
  )
  assert_true(
    replace_gen.script.contains("text.replace(args.search, args.replacement)"),
  )
  let repeat_gen = match
    @shared.generate_operator(
      @shared.OpGenRequest::new(
        "text.repeat", "gen.repeat_demo", "Repeat Demo", "1.0.0",
      ),
      "/tmp/gen",
    ) {
    Ok(value) => value
    Err(error) => abort("repeat generate failed: \{error.message}")
  }
  assert_true(
    repeat_gen.script.contains(
      "parser.add_argument('--times', type=int, required=True)",
    ),
  )
  assert_true(
    repeat_gen.script.contains(
      "parser.add_argument('--separator', default='\\n')",
    ),
  )
  assert_true(
    repeat_gen.script.contains("args.separator.join([text] * args.times)"),
  )
  assert_eq(
    repeat_gen.descriptor.process_command.map(fn(c) { c.args }),
    Some([
      "/tmp/gen/gen_repeat_demo.py", "--times", "{param.times}", "--separator", "{param.separator}",
    ]),
  )
}

///|
fn expect_generate_err(
  result : Result[@shared.GeneratedOperator, @shared.OpforgeError],
) -> @shared.OpforgeError {
  match result {
    Err(error) => error
    Ok(_) => abort("expected generate_operator to fail")
  }
}

///|
test "generate_operator rejects invalid requests" {
  let base = @shared.OpGenRequest::new(
    "text.affix", "gen.ok", "Ok Name", "1.0.0",
  )
  let unknown = expect_generate_err(
    @shared.generate_operator({ ..base, template: "text.nope", }, "/tmp/gen"),
  )
  assert_true(unknown.message.contains("unknown template"))
  let bad_id = expect_generate_err(
    @shared.generate_operator({ ..base, id: "bad id", }, "/tmp/gen"),
  )
  assert_true(bad_id.message.contains("operator id"))
  let dotdot_id = expect_generate_err(
    @shared.generate_operator({ ..base, id: "a..b", }, "/tmp/gen"),
  )
  assert_true(dotdot_id.message.contains("operator id"))
  let empty_name = expect_generate_err(
    @shared.generate_operator({ ..base, name: "   ", }, "/tmp/gen"),
  )
  assert_true(empty_name.message.contains("name"))
  let empty_version = expect_generate_err(
    @shared.generate_operator({ ..base, version: "", }, "/tmp/gen"),
  )
  assert_true(empty_version.message.contains("version"))
  let slash_script = expect_generate_err(
    @shared.generate_operator(
      { ..base, script_name: Some("sub/dir.py"), },
      "/tmp/gen",
    ),
  )
  assert_true(slash_script.message.contains("script_name"))
  let non_py = expect_generate_err(
    @shared.generate_operator(
      { ..base, script_name: Some("op.txt"), },
      "/tmp/gen",
    ),
  )
  assert_true(non_py.message.contains("script_name"))
  let dotdot_script = expect_generate_err(
    @shared.generate_operator(
      { ..base, script_name: Some("a..b.py"), },
      "/tmp/gen",
    ),
  )
  assert_true(dotdot_script.message.contains("script_name"))
  let empty_dir = expect_generate_err(@shared.generate_operator(base, "  "))
  assert_true(empty_dir.message.contains("script_dir"))
  let brace_dir = expect_generate_err(
    @shared.generate_operator(base, "D:/x/{y}"),
  )
  assert_true(brace_dir.message.contains("script_dir"))
  let dotdot_dir = expect_generate_err(
    @shared.generate_operator(base, "D:/x/../y"),
  )
  assert_true(dotdot_dir.message.contains("script_dir"))
  let blank_program = expect_generate_err(
    @shared.generate_operator({ ..base, program: Some("  "), }, "/tmp/gen"),
  )
  assert_true(blank_program.message.contains("program"))
  let brace_program = expect_generate_err(
    @shared.generate_operator(
      { ..base, program: Some("py{thon}"), },
      "/tmp/gen",
    ),
  )
  assert_true(brace_program.message.contains("program"))
  let deprecated = expect_generate_err(
    @shared.generate_operator(
      { ..base, status: Some(@shared.OperatorStatus::Deprecated), },
      "/tmp/gen",
    ),
  )
  assert_true(deprecated.message.contains("status"))
}

///|
test "generate_operator default script name derivation and JSON roundtrip" {
  assert_eq(@shared.default_script_name("gen.affix-demo"), "gen_affix_demo.py")
  let generated = match
    @shared.generate_operator(
      @shared.OpGenRequest::new("text.case", "my-op.v1", "My Op", "2.0.0"),
      "/tmp/gen",
    ) {
    Ok(value) => value
    Err(_) => abort("generate failed")
  }
  assert_eq(generated.script_name, "my_op_v1.py")
  let parsed : @shared.GeneratedOperator = @json.from_json(
    @json.parse(generated.to_json().stringify()),
  )
  assert_eq(parsed, generated)
  let request = affix_demo_request()
  let parsed_request : @shared.OpGenRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed_request, request)
} ///|

///|
test "opgen_request_from_json fills missing params and rejects invalid JSON" {
  let minimal = @json.parse(
    "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Affix\",\"version\":\"1.0.0\"}",
  )
  let parsed = match @shared.opgen_request_from_json(minimal) {
    Some(value) => value
    None => abort("minimal spec decode failed")
  }
  assert_eq(parsed.template, "text.affix")
  assert_eq(parsed.id, "gen.affix")
  assert_eq(parsed.params.length(), 0)
  let with_params = @json.parse(
    "{\"template\":\"text.affix\",\"id\":\"gen.affix\",\"name\":\"Affix\",\"version\":\"1.0.0\",\"params\":[{\"name\":\"prefix\"}]}",
  )
  let parsed_with = match @shared.opgen_request_from_json(with_params) {
    Some(value) => value
    None => abort("spec with params decode failed")
  }
  assert_eq(parsed_with.params.length(), 1)
  assert_eq(parsed_with.params[0].name, "prefix")
  assert_true(
    @shared.opgen_request_from_json(@json.parse("{\"template\":123}")) is None,
  )
  assert_true(@shared.opgen_request_from_json(@json.parse("[1,2]")) is None)
}
