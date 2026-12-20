///|
/// Execution backend kind for an operator.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum RuntimeKind {
  Builtin
  Process
}

///|
pub extend RuntimeKind with Eq::{not_equal, equal}

///|
pub extend RuntimeKind with Debug::{to_repr}

///|
pub extend RuntimeKind with ToJson::{to_json}

///|
pub extend RuntimeKind with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Lifecycle state of an operator version.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum OperatorStatus {
  Draft
  Active
  Deprecated
}

///|
pub extend OperatorStatus with Eq::{not_equal, equal}

///|
pub extend OperatorStatus with Debug::{to_repr}

///|
pub extend OperatorStatus with ToJson::{to_json}

///|
pub extend OperatorStatus with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Hardware capability metadata declared by an operator.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Capabilities {
  cpu : Bool
  gpu : Bool
}

///|
pub extend Capabilities with Eq::{not_equal, equal}

///|
pub extend Capabilities with Debug::{to_repr}

///|
pub extend Capabilities with ToJson::{to_json}

///|
pub extend Capabilities with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn Capabilities::new(cpu : Bool, gpu : Bool) -> Capabilities {
  { cpu, gpu, }
}

///|
/// Command template for a process-based operator. Arguments are executed as an
/// argv array without a shell; placeholders are expanded by the runtime.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ProcessCommand {
  program : String
  args : Array[String]
}

///|
pub extend ProcessCommand with Eq::{not_equal, equal}

///|
pub extend ProcessCommand with Debug::{to_repr}

///|
pub extend ProcessCommand with ToJson::{to_json}

///|
pub extend ProcessCommand with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn ProcessCommand::new(
  program : String,
  args : Array[String],
) -> ProcessCommand {
  { program, args, }
}

///|
/// Complete operator descriptor shared by registry, planner, API and MCP.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorDescriptor {
  schema_version : String
  id : String
  name : String
  version : String
  category : String
  modalities : Array[String]
  description : String
  tags : Array[String]
  runtime_kind : RuntimeKind
  params : Array[ParamSpec]
  capabilities : Capabilities
  status : OperatorStatus
  created_at : Int64
  updated_at : Int64
  process_command : ProcessCommand?
}

///|
pub extend OperatorDescriptor with Eq::{not_equal, equal}

///|
pub extend OperatorDescriptor with Debug::{to_repr}

///|
pub extend OperatorDescriptor with ToJson::{to_json}

///|
pub extend OperatorDescriptor with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn OperatorDescriptor::new(
  id : String,
  name : String,
  version : String,
) -> OperatorDescriptor {
  {
    schema_version: SCHEMA_VERSION,
    id,
    name,
    version,
    category: "general",
    modalities: [],
    description: "",
    tags: [],
    runtime_kind: Builtin,
    params: [],
    capabilities: Capabilities::new(true, false),
    status: Draft,
    created_at: 0L,
    updated_at: 0L,
    process_command: None,
  }
}
