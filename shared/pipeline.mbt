///|
/// Reference to an operator by id and optional version (None means latest active).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorRef {
  id : String
  version : String?
}

///|
pub extend OperatorRef with Eq::{not_equal, equal}

///|
pub extend OperatorRef with Debug::{to_repr}

///|
pub extend OperatorRef with ToJson::{to_json}

///|
pub extend OperatorRef with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OperatorRef::new(id : String) -> OperatorRef {
  { id, version: None, }
}

///|
pub fn OperatorRef::with_version(id : String, version : String) -> OperatorRef {
  { id, version: Some(version), }
}

///|
/// Reference to a named data artifact flowing between pipeline steps.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DataRef {
  name : String
  media_type : String?
}

///|
pub extend DataRef with Eq::{not_equal, equal}

///|
pub extend DataRef with Debug::{to_repr}

///|
pub extend DataRef with ToJson::{to_json}

///|
pub extend DataRef with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn DataRef::new(name : String) -> DataRef {
  { name, media_type: None, }
}

///|
/// One step in a pipeline definition.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct StepSpec {
  id : String
  operator_ref : OperatorRef
  params : Map[String, ParamValue]
  inputs : Array[DataRef]
  outputs : Array[DataRef]
  required_capabilities : Capabilities?
}

///|
pub extend StepSpec with Eq::{not_equal, equal}

///|
pub extend StepSpec with Debug::{to_repr}

///|
pub extend StepSpec with ToJson::{to_json}

///|
pub extend StepSpec with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn StepSpec::new(id : String, operator_ref : OperatorRef) -> StepSpec {
  {
    id,
    operator_ref,
    params: Map([]),
    inputs: [],
    outputs: [],
    required_capabilities: None,
  }
}

///|
/// Directed edge between two steps in a DAG pipeline.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct StepEdge {
  from_step : String
  to_step : String
}

///|
pub extend StepEdge with Eq::{not_equal, equal}

///|
pub extend StepEdge with Debug::{to_repr}

///|
pub extend StepEdge with ToJson::{to_json}

///|
pub extend StepEdge with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn StepEdge::new(from_step : String, to_step : String) -> StepEdge {
  { from_step, to_step, }
}

///|
/// Pipeline definition: steps plus either a linear chain or explicit DAG edges.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PipelineDefinition {
  schema_version : String
  id : String
  name : String
  description : String
  steps : Array[StepSpec]
  edges : Array[StepEdge]
}

///|
pub extend PipelineDefinition with Eq::{not_equal, equal}

///|
pub extend PipelineDefinition with Debug::{to_repr}

///|
pub extend PipelineDefinition with ToJson::{to_json}

///|
pub extend PipelineDefinition with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn PipelineDefinition::new(
  id : String,
  name : String,
) -> PipelineDefinition {
  {
    schema_version: SCHEMA_VERSION,
    id,
    name,
    description: "",
    steps: [],
    edges: [],
  }
}

///|
fn linear_edges(steps : Array[StepSpec]) -> Array[StepEdge] {
  let edges : Array[StepEdge] = []
  for index = 0; index + 1 < steps.length(); index = index + 1 {
    edges.push(StepEdge::new(steps[index].id, steps[index + 1].id))
  }
  edges
}

///|
/// Build a linear pipeline whose edges connect consecutive steps.
pub fn PipelineDefinition::linear(
  id : String,
  name : String,
  steps : Array[StepSpec],
) -> PipelineDefinition {
  let pipeline = PipelineDefinition::new(id, name)
  { ..pipeline, steps, edges: linear_edges(steps), }
}
