///|
/// Supported parameter types for an operator parameter schema.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ParamType {
  String
  Int
  Float
  Bool
  Enum(Array[String])
  Json
  Path
}

///|
pub extend ParamType with Eq::{not_equal, equal}

///|
pub extend ParamType with Debug::{to_repr}

///|
pub extend ParamType with ToJson::{to_json}

///|
pub extend ParamType with @moonbitlang/core/json.FromJson::{from_json}

///|
/// A typed parameter value passed to an operator or pipeline step.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ParamValue {
  StringValue(String)
  IntValue(Int32)
  FloatValue(Double)
  BoolValue(Bool)
  EnumValue(String)
  JsonValue(Json)
  PathValue(String)
}

///|
pub extend ParamValue with Eq::{not_equal, equal}

///|
pub extend ParamValue with Debug::{to_repr}

///|
pub extend ParamValue with ToJson::{to_json}

///|
pub extend ParamValue with @moonbitlang/core/json.FromJson::{from_json}

///|
/// A parameter declaration in an operator descriptor.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ParamSpec {
  name : String
  param_type : ParamType
  required : Bool
  default_value : ParamValue?
  min_value : Double?
  max_value : Double?
  description : String
}

///|
pub extend ParamSpec with Eq::{not_equal, equal}

///|
pub extend ParamSpec with Debug::{to_repr}

///|
pub extend ParamSpec with ToJson::{to_json}

///|
pub extend ParamSpec with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ParamSpec::new(
  name : String,
  param_type : ParamType,
  required : Bool,
  description : String,
) -> ParamSpec {
  {
    name,
    param_type,
    required,
    default_value: None,
    min_value: None,
    max_value: None,
    description,
  }
}

///|
/// Structured parameter validation error categories.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ParamErrorKind {
  MissingRequired
  UnknownParameter
  TypeMismatch
  EnumOutOfRange
  RangeViolation
  PathInvalid
}

///|
pub extend ParamErrorKind with Eq::{not_equal, equal}

///|
pub extend ParamErrorKind with Debug::{to_repr}

///|
pub extend ParamErrorKind with ToJson::{to_json}

///|
pub extend ParamErrorKind with @moonbitlang/core/json.FromJson::{from_json}

///|
/// One parameter validation issue with the offending parameter name and reason.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ParamValidationError {
  param_name : String
  kind : ParamErrorKind
  message : String
}

///|
pub extend ParamValidationError with Eq::{not_equal, equal}

///|
pub extend ParamValidationError with Debug::{to_repr}

///|
pub extend ParamValidationError with ToJson::{to_json}

///|
pub extend ParamValidationError with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
pub fn ParamValidationError::new(
  param_name : String,
  kind : ParamErrorKind,
  message : String,
) -> ParamValidationError {
  { param_name, kind, message, }
}

///|
fn check_numeric_range(
  spec : ParamSpec,
  value : Double,
) -> ParamValidationError? {
  match spec.min_value {
    Some(min) =>
      if value < min {
        return Some(
          ParamValidationError::new(
            spec.name,
            RangeViolation,
            "value \{value} is below minimum \{min}",
          ),
        )
      }
    None => ()
  }
  match spec.max_value {
    Some(max) =>
      if value > max {
        return Some(
          ParamValidationError::new(
            spec.name,
            RangeViolation,
            "value \{value} is above maximum \{max}",
          ),
        )
      }
    None => ()
  }
  None
}

///|
fn type_mismatch(spec : ParamSpec) -> ParamValidationError? {
  Some(
    ParamValidationError::new(
      spec.name,
      TypeMismatch,
      "value does not match declared type for parameter '\{spec.name}'",
    ),
  )
}

///|
/// Validate one parameter value against its declaration.
pub fn validate_param_value(
  spec : ParamSpec,
  value : ParamValue,
) -> ParamValidationError? {
  match (spec.param_type, value) {
    (ParamType::String, ParamValue::StringValue(_)) => None
    (ParamType::Int, ParamValue::IntValue(number)) =>
      check_numeric_range(spec, number.to_double())
    (ParamType::Float, ParamValue::FloatValue(number)) =>
      check_numeric_range(spec, number)
    (ParamType::Bool, ParamValue::BoolValue(_)) => None
    (ParamType::Enum(allowed), ParamValue::EnumValue(text)) =>
      if allowed.contains(text) {
        None
      } else {
        Some(
          ParamValidationError::new(
            spec.name,
            EnumOutOfRange,
            "value '\{text}' is not an allowed enum value",
          ),
        )
      }
    (ParamType::Json, ParamValue::JsonValue(_)) => None
    (ParamType::Path, ParamValue::PathValue(path)) =>
      if path.trim().is_empty() {
        Some(
          ParamValidationError::new(
            spec.name,
            PathInvalid,
            "path parameter '\{spec.name}' must not be empty",
          ),
        )
      } else {
        None
      }
    _ => type_mismatch(spec)
  }
}

///|
/// Validate a full parameter map against operator parameter specs.
/// Checks missing required params, type mismatches, enum range, numeric range,
/// invalid paths and unknown parameter names.
pub fn validate_params(
  specs : Array[ParamSpec],
  provided : Map[String, ParamValue],
) -> Array[ParamValidationError] {
  let errors : Array[ParamValidationError] = []
  let spec_names : Array[String] = []
  for spec in specs {
    spec_names.push(spec.name)
    match provided.get(spec.name) {
      Some(value) =>
        match validate_param_value(spec, value) {
          Some(error) => errors.push(error)
          None => ()
        }
      None =>
        match spec.default_value {
          Some(default) =>
            match validate_param_value(spec, default) {
              Some(error) => errors.push(error)
              None => ()
            }
          None =>
            if spec.required {
              errors.push(
                ParamValidationError::new(
                  spec.name,
                  MissingRequired,
                  "missing required parameter '\{spec.name}'",
                ),
              )
            }
        }
    }
  }
  for entry in provided.to_array() {
    let (name, _) = entry
    if !spec_names.contains(name) {
      errors.push(
        ParamValidationError::new(
          name,
          UnknownParameter,
          "unknown parameter '\{name}'",
        ),
      )
    }
  }
  errors
}
