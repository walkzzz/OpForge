///|
extern "js" fn set_global_api_base(base : String) -> Unit =
  #|(base) => {
  #|  globalThis.OPFORGE_API_BASE = base;
  #|}

///|
extern "js" fn clear_global_api_base() -> Unit =
  #|() => {
  #|  delete globalThis.OPFORGE_API_BASE;
  #|}

///|
test "frontend view label helpers cover all variants" {
  let empty : Array[String] = []
  assert_eq(join_text(empty, ", "), "")
  assert_eq(join_text(["a", "b", "c"], ", "), "a, b, c")
  assert_eq(runtime_kind_label(@shared.RuntimeKind::Builtin), "builtin")
  assert_eq(runtime_kind_label(@shared.RuntimeKind::Process), "process")
  assert_eq(param_type_label(@shared.ParamType::String), "String")
  assert_eq(param_type_label(@shared.ParamType::Int), "Int")
  assert_eq(param_type_label(@shared.ParamType::Float), "Float")
  assert_eq(param_type_label(@shared.ParamType::Bool), "Bool")
  assert_eq(param_type_label(@shared.ParamType::Enum(["a", "b"])), "Enum[a, b]")
  assert_eq(param_type_label(@shared.ParamType::Json), "Json")
  assert_eq(param_type_label(@shared.ParamType::Path), "Path")
  assert_eq(
    param_value_label(@shared.ParamValue::StringValue("hello")),
    "hello",
  )
  assert_eq(param_value_label(@shared.ParamValue::IntValue(7)), "7")
  assert_eq(param_value_label(@shared.ParamValue::FloatValue(1.5)), "1.5")
  assert_eq(param_value_label(@shared.ParamValue::BoolValue(true)), "true")
  assert_eq(param_value_label(@shared.ParamValue::BoolValue(false)), "false")
  assert_eq(param_value_label(@shared.ParamValue::EnumValue("fast")), "fast")
  assert_eq(param_value_label(@shared.ParamValue::PathValue("a/b")), "a/b")
  assert_eq(range_label(None, None), "-")
  assert_eq(range_label(Some(1.0), None), ">= 1")
  assert_eq(range_label(None, Some(9.0)), "<= 9")
  assert_eq(range_label(Some(1.0), Some(9.0)), "1 .. 9")
}

///|
test "frontend api base resolution and result wrapping" {
  clear_global_api_base()
  assert_eq(api_url("/api/v1/health"), "/api/v1/health")
  set_global_api_base("http://127.0.0.1:9000///")
  assert_eq(api_url("/api/v1/health"), "http://127.0.0.1:9000/api/v1/health")
  assert_eq(api_url("api/v1/health"), "http://127.0.0.1:9000/api/v1/health")
  clear_global_api_base()
  assert_eq(wrap_result(Ok("ok")), Ok("ok"))
  let failure : Result[String, Error] = Err(Failure::Failure("boom"))
  assert_eq(wrap_result(failure), Err("request failed: Failure: boom"))
  let _ = scroll_for_message(
    @console.Msg::RunDetail(@console.RunDetailMsg::Refresh),
  )
  let _ = scroll_for_message(@console.Msg::Health(@console.HealthMsg::Check))
}
