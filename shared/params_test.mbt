///|
fn has_param_error(
  errors : Array[@shared.ParamValidationError],
  param_name : String,
  kind : @shared.ParamErrorKind,
) -> Bool {
  for error in errors {
    if error.param_name == param_name && error.kind == kind {
      return true
    }
  }
  false
}

///|
test "ParamSpec and ParamValue JSON roundtrip" {
  let spec : @shared.ParamSpec = {
    ..@shared.ParamSpec::new(
      "max_chars",
      @shared.ParamType::Int,
      false,
      "maximum characters",
    ),
    default_value: Some(@shared.ParamValue::IntValue(100)),
    min_value: Some(1.0),
    max_value: Some(1000.0),
  }
  let parsed_spec : @shared.ParamSpec = @json.from_json(
    @json.parse(spec.to_json().stringify()),
  )
  assert_eq(parsed_spec, spec)
  let values : Array[@shared.ParamValue] = [
    @shared.ParamValue::StringValue("hello"),
    @shared.ParamValue::IntValue(42),
    @shared.ParamValue::FloatValue(1.5),
    @shared.ParamValue::BoolValue(true),
    @shared.ParamValue::EnumValue("fast"),
    @shared.ParamValue::JsonValue(Json::object({ "k": 1 })),
    @shared.ParamValue::PathValue("data/input.txt"),
  ]
  for value in values {
    let parsed : @shared.ParamValue = @json.from_json(
      @json.parse(value.to_json().stringify()),
    )
    assert_eq(parsed, value)
  }
}

///|
test "ParamSpec missing fields and malformed json fail" {
  let missing : @shared.ParamSpec? = Some(
    @json.from_json(
      @json.parse(
        "{\"name\":\"x\",\"param_type\":\"String\",\"required\":true}",
      ),
    ),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
  let malformed = try {
    let _ : @shared.ParamSpec = @json.from_json(@json.parse("{broken"))
    false
  } catch {
    _ => true
  }
  assert_true(malformed)
}

///|
test "validate_params reports required, type, enum, range and unknown errors" {
  let specs : Array[@shared.ParamSpec] = [
    @shared.ParamSpec::new(
      "text",
      @shared.ParamType::String,
      true,
      "input text",
    ),
    @shared.ParamSpec::new(
      "mode",
      @shared.ParamType::Enum(["fast", "slow"]),
      false,
      "mode",
    ),
    {
      ..@shared.ParamSpec::new(
        "limit",
        @shared.ParamType::Int,
        true,
        "row limit",
      ),
      min_value: Some(1.0),
      max_value: Some(10.0),
    },
    {
      ..@shared.ParamSpec::new(
        "ratio",
        @shared.ParamType::Float,
        false,
        "ratio",
      ),
      min_value: Some(0.0),
      max_value: Some(1.0),
    },
    @shared.ParamSpec::new("enabled", @shared.ParamType::Bool, false, "flag"),
    @shared.ParamSpec::new("meta", @shared.ParamType::Json, false, "metadata"),
    @shared.ParamSpec::new(
      "input_path",
      @shared.ParamType::Path,
      false,
      "input path",
    ),
    {
      ..@shared.ParamSpec::new(
        "with_default",
        @shared.ParamType::String,
        false,
        "defaulted",
      ),
      default_value: Some(@shared.ParamValue::StringValue("default")),
    },
  ]
  // Missing required: text and limit.
  let empty = @shared.validate_params(specs, Map([]))
  assert_eq(empty.length(), 2)
  assert_true(
    has_param_error(empty, "text", @shared.ParamErrorKind::MissingRequired),
  )
  assert_true(
    has_param_error(empty, "limit", @shared.ParamErrorKind::MissingRequired),
  )
  // Valid full map, default parameter omitted is allowed.
  let valid : Map[String, @shared.ParamValue] = Map([
    ("text", @shared.ParamValue::StringValue("hello")),
    ("mode", @shared.ParamValue::EnumValue("fast")),
    ("limit", @shared.ParamValue::IntValue(5)),
    ("ratio", @shared.ParamValue::FloatValue(0.5)),
    ("enabled", @shared.ParamValue::BoolValue(true)),
    ("meta", @shared.ParamValue::JsonValue(Json::null())),
    ("input_path", @shared.ParamValue::PathValue("data/input.txt")),
  ])
  assert_eq(@shared.validate_params(specs, valid).length(), 0)
  // Type mismatch.
  let mismatched : Map[String, @shared.ParamValue] = Map([
    ("text", @shared.ParamValue::IntValue(1)),
    ("limit", @shared.ParamValue::StringValue("5")),
  ])
  let type_errors = @shared.validate_params(specs, mismatched)
  assert_true(
    has_param_error(type_errors, "text", @shared.ParamErrorKind::TypeMismatch),
  )
  assert_true(
    has_param_error(type_errors, "limit", @shared.ParamErrorKind::TypeMismatch),
  )
  // Enum out of range.
  let enum_error = @shared.validate_params(
    specs,
    Map([
      ("text", @shared.ParamValue::StringValue("x")),
      ("limit", @shared.ParamValue::IntValue(2)),
      ("mode", @shared.ParamValue::EnumValue("weird")),
    ]),
  )
  assert_true(
    has_param_error(enum_error, "mode", @shared.ParamErrorKind::EnumOutOfRange),
  )
  // Numeric range low/high.
  let low = @shared.validate_params(
    specs,
    Map([
      ("text", @shared.ParamValue::StringValue("x")),
      ("limit", @shared.ParamValue::IntValue(0)),
    ]),
  )
  assert_true(
    has_param_error(low, "limit", @shared.ParamErrorKind::RangeViolation),
  )
  let high = @shared.validate_params(
    specs,
    Map([
      ("text", @shared.ParamValue::StringValue("x")),
      ("limit", @shared.ParamValue::IntValue(11)),
      ("ratio", @shared.ParamValue::FloatValue(1.5)),
    ]),
  )
  assert_true(
    has_param_error(high, "limit", @shared.ParamErrorKind::RangeViolation),
  )
  assert_true(
    has_param_error(high, "ratio", @shared.ParamErrorKind::RangeViolation),
  )
  // Unknown parameter.
  let unknown = @shared.validate_params(
    specs,
    Map([
      ("text", @shared.ParamValue::StringValue("x")),
      ("limit", @shared.ParamValue::IntValue(2)),
      ("extra", @shared.ParamValue::BoolValue(true)),
    ]),
  )
  assert_true(
    has_param_error(unknown, "extra", @shared.ParamErrorKind::UnknownParameter),
  )
  // Invalid empty path.
  let bad_path = @shared.validate_params(
    specs,
    Map([
      ("text", @shared.ParamValue::StringValue("x")),
      ("limit", @shared.ParamValue::IntValue(2)),
      ("input_path", @shared.ParamValue::PathValue("   ")),
    ]),
  )
  assert_true(
    has_param_error(bad_path, "input_path", @shared.ParamErrorKind::PathInvalid),
  )
}

///|
test "unbounded numeric params pass and invalid defaults are reported" {
  let unbounded = @shared.ParamSpec::new(
    "offset",
    @shared.ParamType::Int,
    false,
    "no range",
  )
  let ok = @shared.validate_params(
    [unbounded],
    Map([("offset", @shared.ParamValue::IntValue(-5))]),
  )
  assert_eq(ok.length(), 0)
  let invalid_default = {
    ..@shared.ParamSpec::new(
      "count",
      @shared.ParamType::Int,
      false,
      "default out of range",
    ),
    default_value: Some(@shared.ParamValue::IntValue(99)),
    min_value: Some(0.0),
    max_value: Some(10.0),
  }
  let errors = @shared.validate_params([invalid_default], Map([]))
  assert_true(
    has_param_error(errors, "count", @shared.ParamErrorKind::RangeViolation),
  )
}
