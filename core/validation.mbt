///|
/// Options controlling pipeline validation behavior.
#derive(Eq, Debug)
pub(all) struct ValidationOptions {
  allow_isolated_steps : Bool
}

///|
pub fn ValidationOptions::new() -> ValidationOptions {
  { allow_isolated_steps: false, }
}

///|
fn error_issue(
  code : String,
  step_id : String?,
  field : String?,
  message : String,
) -> @shared.ValidationIssue {
  @shared.ValidationIssue::new(
    code,
    step_id,
    field,
    message,
    @shared.ValidationSeverity::Error,
  )
}

///|
fn warning_issue(
  code : String,
  step_id : String?,
  field : String?,
  message : String,
) -> @shared.ValidationIssue {
  @shared.ValidationIssue::new(
    code,
    step_id,
    field,
    message,
    @shared.ValidationSeverity::Warning,
  )
}

///|
priv struct ValidationContext {
  errors : Array[@shared.ValidationIssue]
  warnings : Array[@shared.ValidationIssue]
  step_params : Map[String, Map[String, @shared.ParamValue]]
  resolved : Map[String, @shared.OperatorDescriptor]
  data_bindings : Array[@shared.DataBinding]
}

///|
fn ValidationContext::new() -> ValidationContext {
  {
    errors: [],
    warnings: [],
    step_params: Map([]),
    resolved: Map([]),
    data_bindings: [],
  }
}

///|
priv struct PipelineGraph {
  adj : Map[String, Array[String]]
  rev : Map[String, Array[String]]
  indegree : Map[String, Int32]
  has_edge : Map[String, Bool]
}

///|
fn collect_step_nodes(
  pipeline : @shared.PipelineDefinition,
  ctx : ValidationContext,
) -> Array[String] {
  let nodes : Array[String] = []
  for index, step in pipeline.steps {
    if step.id.trim().is_empty() {
      ctx.errors.push(
        error_issue(
          "STEP_ID_EMPTY",
          None,
          Some("steps.\{index}.id"),
          "step id must not be empty",
        ),
      )
    } else if nodes.contains(step.id) {
      ctx.errors.push(
        error_issue(
          "STEP_ID_DUPLICATE",
          Some(step.id),
          Some("steps.\{index}.id"),
          "duplicate step id '\{step.id}'",
        ),
      )
    } else {
      nodes.push(step.id)
    }
  }
  nodes
}

///|
fn init_graph(nodes : Array[String]) -> PipelineGraph {
  let adj : Map[String, Array[String]] = Map([])
  let rev : Map[String, Array[String]] = Map([])
  let indegree : Map[String, Int32] = Map([])
  let has_edge : Map[String, Bool] = Map([])
  for id in nodes {
    adj.set(id, [])
    rev.set(id, [])
    indegree.set(id, 0)
    has_edge.set(id, false)
  }
  { adj, rev, indegree, has_edge, }
}

///|
fn build_graph(
  pipeline : @shared.PipelineDefinition,
  nodes : Array[String],
  ctx : ValidationContext,
) -> PipelineGraph {
  let graph = init_graph(nodes)
  let edge_keys : Array[String] = []
  for index, edge in pipeline.edges {
    let from_ok = nodes.contains(edge.from_step)
    let to_ok = nodes.contains(edge.to_step)
    if !from_ok {
      ctx.errors.push(
        error_issue(
          "EDGE_ENDPOINT_NOT_FOUND",
          None,
          Some("edges.\{index}.from_step"),
          "edge from_step '\{edge.from_step}' does not exist",
        ),
      )
    }
    if !to_ok {
      ctx.errors.push(
        error_issue(
          "EDGE_ENDPOINT_NOT_FOUND",
          None,
          Some("edges.\{index}.to_step"),
          "edge to_step '\{edge.to_step}' does not exist",
        ),
      )
    }
    if !from_ok || !to_ok {
      continue
    }
    if edge.from_step == edge.to_step {
      ctx.errors.push(
        error_issue(
          "EDGE_SELF_LOOP",
          Some(edge.from_step),
          Some("edges.\{index}"),
          "step '\{edge.from_step}' cannot depend on itself",
        ),
      )
      continue
    }
    let key = "\{edge.from_step}->\{edge.to_step}"
    if edge_keys.contains(key) {
      ctx.warnings.push(
        warning_issue(
          "EDGE_DUPLICATE",
          None,
          Some("edges.\{index}"),
          "duplicate edge \{edge.from_step} -> \{edge.to_step}",
        ),
      )
      continue
    }
    edge_keys.push(key)
    graph.adj[edge.from_step].push(edge.to_step)
    graph.rev[edge.to_step].push(edge.from_step)
    graph.indegree.set(edge.to_step, graph.indegree[edge.to_step] + 1)
    graph.has_edge.set(edge.from_step, true)
    graph.has_edge.set(edge.to_step, true)
  }
  graph
}

///|
fn find_ready_node(
  nodes : Array[String],
  done : Map[String, Bool],
  indegree : Map[String, Int32],
) -> String? {
  for id in nodes {
    if !done[id] && indegree[id] == 0 {
      return Some(id)
    }
  }
  None
}

///|
fn compute_topological_order(
  nodes : Array[String],
  graph : PipelineGraph,
) -> Array[String] {
  let done : Map[String, Bool] = Map([])
  for id in nodes {
    done.set(id, false)
  }
  let processed : Array[String] = []
  while processed.length() < nodes.length() {
    match find_ready_node(nodes, done, graph.indegree) {
      None => break
      Some(id) => {
        done.set(id, true)
        processed.push(id)
        for next in graph.adj[id] {
          graph.indegree.set(next, graph.indegree[next] - 1)
        }
      }
    }
  }
  processed
}

///|
fn first_unprocessed(nodes : Array[String], topo : Array[String]) -> String {
  for id in nodes {
    if !topo.contains(id) {
      return id
    }
  }
  ""
}

///|
fn report_graph_issues(
  nodes : Array[String],
  graph : PipelineGraph,
  topo : Array[String],
  options : ValidationOptions,
  ctx : ValidationContext,
) -> Unit {
  if topo.length() < nodes.length() {
    let first_remaining = first_unprocessed(nodes, topo)
    ctx.errors.push(
      error_issue(
        "DAG_CYCLE",
        Some(first_remaining),
        Some("edges"),
        "pipeline contains a cycle involving step '\{first_remaining}'",
      ),
    )
  }
  if nodes.length() > 1 && !options.allow_isolated_steps {
    for id in nodes {
      if !graph.has_edge[id] {
        ctx.errors.push(
          error_issue(
            "STEP_ISOLATED",
            Some(id),
            None,
            "step '\{id}' has no incoming or outgoing edges",
          ),
        )
      }
    }
  }
}

///|
fn has_operator_id(
  descriptors : Array[@shared.OperatorDescriptor],
  id : String,
) -> Bool {
  for item in descriptors {
    if item.id == id {
      return true
    }
  }
  false
}

///|
fn check_operator_status(
  descriptor : @shared.OperatorDescriptor,
  step_id : String,
  errors : Array[@shared.ValidationIssue],
  warnings : Array[@shared.ValidationIssue],
) -> Unit {
  match descriptor.status {
    @shared.OperatorStatus::Active => ()
    @shared.OperatorStatus::Deprecated =>
      warnings.push(
        warning_issue(
          "OPERATOR_DEPRECATED",
          Some(step_id),
          Some("operator_ref.version"),
          "operator '\{descriptor.id}' version '\{descriptor.version}' is deprecated",
        ),
      )
    @shared.OperatorStatus::Draft =>
      errors.push(
        error_issue(
          "OPERATOR_NOT_ACTIVE",
          Some(step_id),
          Some("operator_ref.version"),
          "operator '\{descriptor.id}' version '\{descriptor.version}' is not active",
        ),
      )
  }
}

///|
fn[T : OperatorStore] resolve_step_operator(
  store : T,
  step : @shared.StepSpec,
  errors : Array[@shared.ValidationIssue],
  warnings : Array[@shared.ValidationIssue],
) -> @shared.OperatorDescriptor? {
  let operator_ref = step.operator_ref
  if operator_ref.id.trim().is_empty() {
    errors.push(
      error_issue(
        "OPERATOR_NOT_FOUND",
        Some(step.id),
        Some("operator_ref.id"),
        "operator id must not be empty",
      ),
    )
    return None
  }
  match operator_ref.version {
    Some(version) =>
      match store.get(operator_ref.id, version) {
        Some(descriptor) => {
          check_operator_status(descriptor, step.id, errors, warnings)
          Some(descriptor)
        }
        None => {
          if has_operator_id(store.list(), operator_ref.id) {
            errors.push(
              error_issue(
                "OPERATOR_VERSION_NOT_FOUND",
                Some(step.id),
                Some("operator_ref.version"),
                "operator '\{operator_ref.id}' version '\{version}' not found",
              ),
            )
          } else {
            errors.push(
              error_issue(
                "OPERATOR_NOT_FOUND",
                Some(step.id),
                Some("operator_ref.id"),
                "operator '\{operator_ref.id}' not found",
              ),
            )
          }
          None
        }
      }
    None => {
      let descriptors = store.list()
      match latest_active_descriptor(descriptors, operator_ref.id) {
        Some(descriptor) => Some(descriptor)
        None => {
          if has_operator_id(descriptors, operator_ref.id) {
            errors.push(
              error_issue(
                "OPERATOR_NO_ACTIVE_VERSION",
                Some(step.id),
                Some("operator_ref.id"),
                "operator '\{operator_ref.id}' has no active version",
              ),
            )
          } else {
            errors.push(
              error_issue(
                "OPERATOR_NOT_FOUND",
                Some(step.id),
                Some("operator_ref.id"),
                "operator '\{operator_ref.id}' not found",
              ),
            )
          }
          None
        }
      }
    }
  }
}

///|
fn param_error_code(kind : @shared.ParamErrorKind) -> String {
  match kind {
    @shared.ParamErrorKind::MissingRequired => "PARAM_MISSING_REQUIRED"
    @shared.ParamErrorKind::UnknownParameter => "PARAM_UNKNOWN"
    @shared.ParamErrorKind::TypeMismatch => "PARAM_TYPE_MISMATCH"
    @shared.ParamErrorKind::EnumOutOfRange => "PARAM_ENUM_OUT_OF_RANGE"
    @shared.ParamErrorKind::RangeViolation => "PARAM_RANGE_VIOLATION"
    @shared.ParamErrorKind::PathInvalid => "PARAM_PATH_INVALID"
  }
}

///|
fn validate_step_params(
  step : @shared.StepSpec,
  descriptor : @shared.OperatorDescriptor,
  errors : Array[@shared.ValidationIssue],
) -> Unit {
  let param_errors = @shared.validate_params(descriptor.params, step.params)
  for error in param_errors {
    errors.push(
      error_issue(
        param_error_code(error.kind),
        Some(step.id),
        Some("params.\{error.param_name}"),
        error.message,
      ),
    )
  }
}

///|
fn fill_step_params(
  specs : Array[@shared.ParamSpec],
  provided : Map[String, @shared.ParamValue],
) -> Map[String, @shared.ParamValue] {
  let filled = provided.copy()
  for spec in specs {
    match spec.default_value {
      Some(default) =>
        if !filled.contains(spec.name) {
          filled.set(spec.name, default)
        }
      None => ()
    }
  }
  filled
}

///|
fn check_step_capabilities(
  step : @shared.StepSpec,
  descriptor : @shared.OperatorDescriptor,
  errors : Array[@shared.ValidationIssue],
) -> Unit {
  match step.required_capabilities {
    None => ()
    Some(required) => {
      if required.cpu && !descriptor.capabilities.cpu {
        errors.push(
          error_issue(
            "CAPABILITY_CPU_UNSUPPORTED",
            Some(step.id),
            Some("required_capabilities.cpu"),
            "step '\{step.id}' requires CPU support but operator '\{descriptor.id}' does not support cpu",
          ),
        )
      }
      if required.gpu && !descriptor.capabilities.gpu {
        errors.push(
          error_issue(
            "CAPABILITY_GPU_UNSUPPORTED",
            Some(step.id),
            Some("required_capabilities.gpu"),
            "step '\{step.id}' requires GPU support but operator '\{descriptor.id}' does not support gpu",
          ),
        )
      }
    }
  }
}

///|
fn[T : OperatorStore] validate_steps(
  store : T,
  pipeline : @shared.PipelineDefinition,
  ctx : ValidationContext,
) -> Unit {
  for step in pipeline.steps {
    match resolve_step_operator(store, step, ctx.errors, ctx.warnings) {
      Some(descriptor) => {
        if !ctx.resolved.contains(step.id) {
          ctx.resolved.set(step.id, descriptor)
        }
        check_step_capabilities(step, descriptor, ctx.errors)
        validate_step_params(step, descriptor, ctx.errors)
        if !ctx.step_params.contains(step.id) {
          ctx.step_params.set(
            step.id,
            fill_step_params(descriptor.params, step.params),
          )
        }
      }
      None =>
        if !ctx.step_params.contains(step.id) && !step.id.trim().is_empty() {
          ctx.step_params.set(step.id, step.params.copy())
        }
    }
  }
}

///|
fn collect_output_producers(
  pipeline : @shared.PipelineDefinition,
  nodes : Array[String],
  ctx : ValidationContext,
) -> Map[String, Array[(String, @shared.DataRef)]] {
  let producers : Map[String, Array[(String, @shared.DataRef)]] = Map([])
  for step in pipeline.steps {
    if !nodes.contains(step.id) {
      continue
    }
    for output_index, output in step.outputs {
      if output.name.trim().is_empty() {
        ctx.errors.push(
          error_issue(
            "DATA_REF_EMPTY",
            Some(step.id),
            Some("outputs.\{output_index}.name"),
            "output data name must not be empty",
          ),
        )
        continue
      }
      match producers.get(output.name) {
        Some(_) =>
          ctx.errors.push(
            error_issue(
              "DATA_OUTPUT_DUPLICATE",
              Some(step.id),
              Some("outputs.\{output.name}"),
              "duplicate output data name '\{output.name}' in step '\{step.id}'",
            ),
          )
        None => producers.set(output.name, [(step.id, output)])
      }
    }
  }
  producers
}

///|
fn check_media_type(
  step_id : String,
  input : @shared.DataRef,
  producer_ref : @shared.DataRef,
  warnings : Array[@shared.ValidationIssue],
) -> Unit {
  match (input.media_type, producer_ref.media_type) {
    (Some(input_type), Some(output_type)) =>
      if input_type != output_type {
        warnings.push(
          warning_issue(
            "DATA_MEDIA_TYPE_MISMATCH",
            Some(step_id),
            Some("inputs.\{input.name}"),
            "input '\{input.name}' expects media type '\{input_type}' but upstream output declares '\{output_type}'",
          ),
        )
      }
    _ => ()
  }
}

///|
fn validate_step_inputs(
  step : @shared.StepSpec,
  producers : Map[String, Array[(String, @shared.DataRef)]],
  rev_adj : Map[String, Array[String]],
  ctx : ValidationContext,
) -> Unit {
  let ancestors = collect_ancestors(step.id, rev_adj)
  for input_index, input in step.inputs {
    if input.name.trim().is_empty() {
      ctx.errors.push(
        error_issue(
          "DATA_REF_EMPTY",
          Some(step.id),
          Some("inputs.\{input_index}.name"),
          "input data name must not be empty",
        ),
      )
      continue
    }
    match producers.get(input.name) {
      None =>
        ctx.data_bindings.push(
          @shared.DataBinding::new(step.id, input.name, None),
        )
      Some(candidates) => {
        let mut matched_step : String? = None
        let mut matched_ref : @shared.DataRef? = None
        for entry in candidates {
          let (producer_step, producer_ref) = entry
          if matched_step is None && ancestors.contains(producer_step) {
            matched_step = Some(producer_step)
            matched_ref = Some(producer_ref)
          }
        }
        match matched_step {
          Some(producer_step) => {
            ctx.data_bindings.push(
              @shared.DataBinding::new(step.id, input.name, Some(producer_step)),
            )
            match matched_ref {
              Some(producer_ref) =>
                check_media_type(step.id, input, producer_ref, ctx.warnings)
              None => ()
            }
          }
          None => {
            ctx.errors.push(
              error_issue(
                "DATA_INPUT_NOT_UPSTREAM",
                Some(step.id),
                Some("inputs.\{input.name}"),
                "input '\{input.name}' is not produced by an upstream step",
              ),
            )
            ctx.data_bindings.push(
              @shared.DataBinding::new(step.id, input.name, None),
            )
          }
        }
      }
    }
  }
}

///|
fn collect_ancestors(
  start : String,
  rev_adj : Map[String, Array[String]],
) -> Array[String] {
  let ancestors : Array[String] = []
  let queue : Array[String] = []
  match rev_adj.get(start) {
    Some(list) =>
      for parent in list {
        if !ancestors.contains(parent) {
          ancestors.push(parent)
          queue.push(parent)
        }
      }
    None => ()
  }
  let mut cursor = 0
  while cursor < queue.length() {
    let current = queue[cursor]
    cursor += 1
    match rev_adj.get(current) {
      Some(list) =>
        for parent in list {
          if !ancestors.contains(parent) {
            ancestors.push(parent)
            queue.push(parent)
          }
        }
      None => ()
    }
  }
  ancestors
}

///|
fn validate_data_contracts(
  pipeline : @shared.PipelineDefinition,
  nodes : Array[String],
  graph : PipelineGraph,
  ctx : ValidationContext,
) -> Unit {
  let producers = collect_output_producers(pipeline, nodes, ctx)
  for step in pipeline.steps {
    if nodes.contains(step.id) {
      validate_step_inputs(step, producers, graph.rev, ctx)
    }
  }
}

///|
fn build_plan_from_context(
  pipeline : @shared.PipelineDefinition,
  nodes : Array[String],
  topo : Array[String],
  ctx : ValidationContext,
) -> @shared.ExecutionPlan? {
  let ordered_steps : Array[@shared.PlannedStep] = []
  for step_id in topo {
    match ctx.resolved.get(step_id) {
      Some(descriptor) =>
        ordered_steps.push(
          @shared.PlannedStep::new(
            step_id,
            descriptor.id,
            descriptor.version,
            descriptor.runtime_kind,
          ),
        )
      None => return None
    }
  }
  let step_params : Map[String, Map[String, @shared.ParamValue]] = Map([])
  for id in nodes {
    match ctx.step_params.get(id) {
      Some(params) => step_params.set(id, params)
      None => step_params.set(id, Map([]))
    }
  }
  Some(
    @shared.ExecutionPlan::new(
      pipeline.id,
      ordered_steps,
      step_params,
      ctx.data_bindings,
    ),
  )
}

///|
fn[T : OperatorStore] analyze_pipeline(
  store : T,
  pipeline : @shared.PipelineDefinition,
  options : ValidationOptions,
) -> (@shared.ValidationReport, @shared.ExecutionPlan?) {
  let ctx = ValidationContext::new()
  if pipeline.steps.is_empty() {
    ctx.errors.push(
      error_issue(
        "PIPELINE_EMPTY",
        None,
        Some("steps"),
        "pipeline must contain at least one step",
      ),
    )
  }
  let nodes = collect_step_nodes(pipeline, ctx)
  let graph = build_graph(pipeline, nodes, ctx)
  let topo = compute_topological_order(nodes, graph)
  report_graph_issues(nodes, graph, topo, options, ctx)
  validate_steps(store, pipeline, ctx)
  validate_data_contracts(pipeline, nodes, graph, ctx)
  let report = @shared.ValidationReport::new(ctx.errors, ctx.warnings)
  if report.valid {
    let plan = match build_plan_from_context(pipeline, nodes, topo, ctx) {
      Some(plan) =>
        Some({
          ..plan,
          parallel_groups: compute_parallel_groups(topo, graph.rev),
        })
      None => None
    }
    (report, plan)
  } else {
    (report, None)
  }
}

///|
/// Validate a pipeline using default options.
pub fn[T : OperatorStore] validate_pipeline(
  store : T,
  pipeline : @shared.PipelineDefinition,
) -> @shared.ValidationReport {
  validate_pipeline_with_options(store, pipeline, ValidationOptions::new())
}

///|
/// Validate a pipeline with explicit options.
pub fn[T : OperatorStore] validate_pipeline_with_options(
  store : T,
  pipeline : @shared.PipelineDefinition,
  options : ValidationOptions,
) -> @shared.ValidationReport {
  let (report, _) = analyze_pipeline(store, pipeline, options)
  report
}

///|
/// Build a deterministic execution plan, or return the validation report when
/// the pipeline has errors.
pub fn[T : OperatorStore] build_execution_plan(
  store : T,
  pipeline : @shared.PipelineDefinition,
) -> Result[@shared.ExecutionPlan, @shared.ValidationReport] {
  build_execution_plan_with_options(store, pipeline, ValidationOptions::new())
}

///|
/// Build an execution plan with explicit validation options.
pub fn[T : OperatorStore] build_execution_plan_with_options(
  store : T,
  pipeline : @shared.PipelineDefinition,
  options : ValidationOptions,
) -> Result[@shared.ExecutionPlan, @shared.ValidationReport] {
  let (report, plan) = analyze_pipeline(store, pipeline, options)
  if !report.valid {
    return Err(report)
  }
  match plan {
    Some(plan) => Ok(plan)
    None => Err(report)
  }
}
