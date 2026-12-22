///|
/// Convert a ParamValue into its natural JSON Schema default/value shape.
pub fn param_value_to_schema_json(value : @shared.ParamValue) -> Json {
  match value {
    @shared.ParamValue::StringValue(text) => Json::string(text)
    @shared.ParamValue::IntValue(number) => {
      let text = "\{number}"
      Json::number(number.to_double(), repr=text)
    }
    @shared.ParamValue::FloatValue(number) => Json::number(number)
    @shared.ParamValue::BoolValue(flag) => Json::boolean(flag)
    @shared.ParamValue::EnumValue(text) => Json::string(text)
    @shared.ParamValue::PathValue(path) => Json::string(path)
    @shared.ParamValue::JsonValue(json) => json
  }
}

///|
/// Derive a JSON Schema object for a single operator parameter from its
/// ParamSpec.
pub fn param_spec_to_json_schema(spec : @shared.ParamSpec) -> Json {
  let schema : Map[String, Json] = Map([])
  match spec.param_type {
    @shared.ParamType::String => schema.set("type", Json::string("string"))
    @shared.ParamType::Int => schema.set("type", Json::string("integer"))
    @shared.ParamType::Float => schema.set("type", Json::string("number"))
    @shared.ParamType::Bool => schema.set("type", Json::string("boolean"))
    @shared.ParamType::Enum(values) => {
      schema.set("type", Json::string("string"))
      schema.set("enum", Json::array(values.map(value => Json::string(value))))
    }
    @shared.ParamType::Json => ()
    @shared.ParamType::Path => {
      schema.set("type", Json::string("string"))
      schema.set("format", Json::string("path"))
    }
  }
  if !spec.description.is_empty() {
    schema.set("description", Json::string(spec.description))
  }
  match spec.default_value {
    Some(value) => schema.set("default", param_value_to_schema_json(value))
    None => ()
  }
  match spec.min_value {
    Some(value) => schema.set("minimum", Json::number(value))
    None => ()
  }
  match spec.max_value {
    Some(value) => schema.set("maximum", Json::number(value))
    None => ()
  }
  Json::object(schema)
}

///|
/// Derive a JSON Schema object for an operator's parameter list, suitable for
/// agents constructing pipeline step params.
pub fn operator_params_schema(params : Array[@shared.ParamSpec]) -> Json {
  let properties : Map[String, Json] = Map([])
  let required : Array[Json] = []
  for param in params {
    properties.set(param.name, param_spec_to_json_schema(param))
    if param.required {
      required.push(Json::string(param.name))
    }
  }
  let schema : Map[String, Json] = Map([
    ("type", Json::string("object")),
    ("properties", Json::object(properties)),
    ("required", Json::array(required)),
    ("additionalProperties", Json::boolean(false)),
  ])
  Json::object(schema)
}
