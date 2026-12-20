///|
test "OperatorListResult JSON roundtrip" {
  let descriptor = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
  )
  let result = @shared.OperatorListResult::new([descriptor], 1, 1, 20)
  let parsed : @shared.OperatorListResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(parsed, result)
}

///|
test "OperatorDescriptor::new provides safe defaults" {
  let descriptor = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
  )
  assert_eq(descriptor.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(descriptor.category, "general")
  assert_eq(descriptor.modalities.length(), 0)
  assert_eq(descriptor.description, "")
  assert_eq(descriptor.tags.length(), 0)
  assert_eq(descriptor.runtime_kind, @shared.RuntimeKind::Builtin)
  assert_eq(descriptor.params.length(), 0)
  assert_eq(descriptor.capabilities, @shared.Capabilities::new(true, false))
  assert_eq(descriptor.status, @shared.OperatorStatus::Draft)
  assert_eq(descriptor.created_at, 0L)
  assert_eq(descriptor.updated_at, 0L)
}

///|
test "OperatorDescriptor JSON roundtrip" {
  let descriptor : @shared.OperatorDescriptor = {
    ..@shared.OperatorDescriptor::new("text.length", "Text Length", "1.0.0"),
    category: "text",
    modalities: ["text"],
    description: "Count characters in text",
    tags: ["text", "basic"],
    runtime_kind: @shared.RuntimeKind::Builtin,
    params: [
      @shared.ParamSpec::new(
        "text",
        @shared.ParamType::String,
        true,
        "Input text",
      ),
      {
        ..@shared.ParamSpec::new(
          "max_chars",
          @shared.ParamType::Int,
          false,
          "Maximum chars",
        ),
        default_value: Some(@shared.ParamValue::IntValue(1000)),
        min_value: Some(1.0),
        max_value: Some(100000.0),
      },
    ],
    capabilities: @shared.Capabilities::new(true, false),
    status: @shared.OperatorStatus::Active,
    created_at: 1700000000000L,
    updated_at: 1700000001000L,
  }
  let parsed : @shared.OperatorDescriptor = @json.from_json(
    @json.parse(descriptor.to_json().stringify()),
  )
  assert_eq(parsed, descriptor)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
}

///|
test "OperatorDescriptor rejects missing fields and invalid enum" {
  let missing : @shared.OperatorDescriptor? = Some(
    @json.from_json(@json.parse("{\"id\":\"x\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
  let full = @shared.OperatorDescriptor::new("x", "X", "1.0.0").to_json()
  let bad_enum : Json = @json.parse(
    full.stringify().replace_all(old="\"Builtin\"", new="\"Unknown\""),
  )
  let parsed_bad : @shared.OperatorDescriptor? = Some(@json.from_json(bad_enum)) catch {
    _ => None
  }
  assert_eq(parsed_bad, None)
}

///|
test "OperatorSnapshot JSON roundtrip" {
  let descriptor = @shared.OperatorDescriptor::new("echo", "Echo", "1.0.0")
  let snapshot = @shared.OperatorSnapshot::new([descriptor])
  let json = snapshot.to_json()
  let parsed : @shared.OperatorSnapshot = @json.from_json(
    @json.parse(json.stringify()),
  )
  assert_eq(parsed, snapshot)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
  let bad : @shared.OperatorSnapshot? = Some(
    @json.from_json(@json.parse("{\"schema_version\":\"1.0\"}")),
  ) catch {
    _ => None
  }
  assert_eq(bad, None)
}
