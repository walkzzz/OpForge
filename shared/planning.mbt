///|
/// Severity level for a pipeline validation issue.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum ValidationSeverity {
  Error
  Warning
}

///|
pub extend ValidationSeverity with Eq::{not_equal, equal}

///|
pub extend ValidationSeverity with Debug::{to_repr}

///|
pub extend ValidationSeverity with ToJson::{to_json}

///|
pub extend ValidationSeverity with @moonbitlang/core/json.FromJson::{from_json}

///|
/// One structured pipeline validation issue.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ValidationIssue {
  code : String
  step_id : String?
  field : String?
  message : String
  severity : ValidationSeverity
}

///|
pub extend ValidationIssue with Eq::{not_equal, equal}

///|
pub extend ValidationIssue with Debug::{to_repr}

///|
pub extend ValidationIssue with ToJson::{to_json}

///|
pub extend ValidationIssue with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ValidationIssue::new(
  code : String,
  step_id : String?,
  field : String?,
  message : String,
  severity : ValidationSeverity,
) -> ValidationIssue {
  { code, step_id, field, message, severity, }
}

///|
/// Complete pipeline validation report. `valid` is true when `errors` is empty.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ValidationReport {
  valid : Bool
  errors : Array[ValidationIssue]
  warnings : Array[ValidationIssue]
}

///|
pub extend ValidationReport with Eq::{not_equal, equal}

///|
pub extend ValidationReport with Debug::{to_repr}

///|
pub extend ValidationReport with ToJson::{to_json}

///|
pub extend ValidationReport with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ValidationReport::new(
  errors : Array[ValidationIssue],
  warnings : Array[ValidationIssue],
) -> ValidationReport {
  { valid: errors.is_empty(), errors, warnings, }
}

///|
/// One step in an execution plan with its resolved operator version.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PlannedStep {
  step_id : String
  operator_id : String
  operator_version : String
  runtime_kind : RuntimeKind
}

///|
pub extend PlannedStep with Eq::{not_equal, equal}

///|
pub extend PlannedStep with Debug::{to_repr}

///|
pub extend PlannedStep with ToJson::{to_json}

///|
pub extend PlannedStep with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn PlannedStep::new(
  step_id : String,
  operator_id : String,
  operator_version : String,
  runtime_kind : RuntimeKind,
) -> PlannedStep {
  { step_id, operator_id, operator_version, runtime_kind, }
}

///|
/// Data binding for one step input. `source_step=None` means external input.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DataBinding {
  step_id : String
  input_name : String
  source_step : String?
}

///|
pub extend DataBinding with Eq::{not_equal, equal}

///|
pub extend DataBinding with Debug::{to_repr}

///|
pub extend DataBinding with ToJson::{to_json}

///|
pub extend DataBinding with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn DataBinding::new(
  step_id : String,
  input_name : String,
  source_step : String?,
) -> DataBinding {
  { step_id, input_name, source_step, }
}

///|
/// Deterministic execution plan produced from a valid pipeline definition.
/// `parallel_groups` lists topological levels: steps within one group have no
/// dependencies on each other and may run concurrently; groups must run in
/// order. Groups are disjoint and cover every step in `ordered_steps`.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ExecutionPlan {
  schema_version : String
  pipeline_id : String
  ordered_steps : Array[PlannedStep]
  step_params : Map[String, Map[String, ParamValue]]
  data_bindings : Array[DataBinding]
  parallel_groups : Array[Array[String]]
}

///|
pub extend ExecutionPlan with Eq::{not_equal, equal}

///|
pub extend ExecutionPlan with Debug::{to_repr}

///|
pub extend ExecutionPlan with ToJson::{to_json}

///|
pub extend ExecutionPlan with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Create a plan with a conservative sequential grouping (one step per
/// group, in `ordered_steps` order). Plan builders override
/// `parallel_groups` with the real topological levels.
pub fn ExecutionPlan::new(
  pipeline_id : String,
  ordered_steps : Array[PlannedStep],
  step_params : Map[String, Map[String, ParamValue]],
  data_bindings : Array[DataBinding],
) -> ExecutionPlan {
  let parallel_groups : Array[Array[String]] = []
  for step in ordered_steps {
    parallel_groups.push([step.step_id])
  }
  {
    schema_version: SCHEMA_VERSION,
    pipeline_id,
    ordered_steps,
    step_params,
    data_bindings,
    parallel_groups,
  }
}
