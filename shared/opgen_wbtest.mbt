///|
test "opgen py_quote escapes quotes backslashes and control characters" {
  assert_eq(py_quote("it's\\path"), "'it\\'s\\\\path'")
  assert_eq(py_quote("a\nb\tc\rd"), "'a\\nb\\tc\\rd'")
  assert_eq(py_quote("\u{1}"), "'\\x01'")
  assert_eq(py_quote(""), "''")
}

///|
test "opgen py_literal renders every parameter value kind" {
  assert_eq(py_literal(ParamValue::StringValue("x")), "'x'")
  assert_eq(py_literal(ParamValue::EnumValue("upper")), "'upper'")
  assert_eq(py_literal(ParamValue::PathValue("a/b")), "'a/b'")
  assert_eq(py_literal(ParamValue::IntValue(7)), "7")
  assert_eq(py_literal(ParamValue::FloatValue(1.5)), "1.5")
  assert_eq(py_literal(ParamValue::BoolValue(true)), "True")
  assert_eq(py_literal(ParamValue::BoolValue(false)), "False")
  assert_eq(
    py_literal(ParamValue::JsonValue(@json.parse("{\"k\":1}"))),
    "'{\"k\":1}'",
  )
}

///|
test "opgen python_add_argument covers typed defaults and required" {
  let float_spec = {
    ..ParamSpec::new("ratio", ParamType::Float, false, ""),
    default_value: Some(ParamValue::FloatValue(0.5)),
  }
  assert_eq(
    python_add_argument(float_spec),
    "parser.add_argument('--ratio', type=float, default=0.5)",
  )
  let int_required = ParamSpec::new("times", ParamType::Int, true, "")
  assert_eq(
    python_add_argument(int_required),
    "parser.add_argument('--times', type=int, required=True)",
  )
  let enum_spec = {
    ..ParamSpec::new("mode", ParamType::Enum(["a", "b"]), false, ""),
    default_value: Some(ParamValue::EnumValue("a")),
  }
  assert_eq(
    python_add_argument(enum_spec),
    "parser.add_argument('--mode', choices=['a', 'b'], default='a')",
  )
  let bool_spec = {
    ..ParamSpec::new("flag", ParamType::Bool, false, ""),
    default_value: Some(ParamValue::BoolValue(true)),
  }
  assert_eq(
    python_add_argument(bool_spec),
    "parser.add_argument('--flag', default=True)",
  )
  let json_spec = ParamSpec::new("payload", ParamType::Json, true, "")
  assert_eq(
    python_add_argument(json_spec),
    "parser.add_argument('--payload', required=True)",
  )
  let path_spec = {
    ..ParamSpec::new("target", ParamType::Path, false, ""),
    default_value: Some(ParamValue::PathValue("out/x")),
  }
  assert_eq(
    python_add_argument(path_spec),
    "parser.add_argument('--target', default='out/x')",
  )
}

///|
test "opgen gen_template returns none for unknown names" {
  assert_true(gen_template("text.nope") is None)
  assert_true(gen_template("text.affix") is Some(_))
}
