///|
/// Default maximum number of operators in one suggested draft pipeline.
pub const DEFAULT_SUGGEST_MAX_OPERATORS : Int32 = 3

///|
/// Maximum supported number of operators in one suggested draft pipeline.
pub const MAX_SUGGEST_MAX_OPERATORS : Int32 = 4

///|
/// Default maximum number of evidence entries returned by a suggestion.
pub const DEFAULT_SUGGEST_MAX_EVIDENCE : Int32 = 5

///|
/// Maximum supported evidence entries returned by a suggestion.
pub const MAX_SUGGEST_MAX_EVIDENCE : Int32 = 20

///|
/// Maximum target description length in characters.
pub const MAX_SUGGEST_TARGET_CHARS : Int32 = 500

///|
/// Input request for target-driven pipeline draft suggestions.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PipelineSuggestionRequest {
  target : String
  pipeline_id : String?
  name : String?
  max_operators : Int32?
  max_evidence : Int32?
}

///|
pub extend PipelineSuggestionRequest with Eq::{not_equal, equal}

///|
pub extend PipelineSuggestionRequest with Debug::{to_repr}

///|
pub extend PipelineSuggestionRequest with ToJson::{to_json}

///|
pub extend PipelineSuggestionRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// One matched active operator with its deterministic relevance evidence.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct OperatorEvidence {
  operator_id : String
  version : String
  score : Double
  matched_terms : Array[String]
  runtime_kind : RuntimeKind
}

///|
pub extend OperatorEvidence with Eq::{not_equal, equal}

///|
pub extend OperatorEvidence with Debug::{to_repr}

///|
pub extend OperatorEvidence with ToJson::{to_json}

///|
pub extend OperatorEvidence with @moonbitlang/core/json.FromJson::{from_json}

///|
/// One composition evidence entry mined from saved pipelines.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CompositionEvidence {
  operators : Array[String]
  support : Int32
  occurrences : Int32
  pipeline_ids : Array[String]
  score : Double
  selected : Bool
}

///|
pub extend CompositionEvidence with Eq::{not_equal, equal}

///|
pub extend CompositionEvidence with Debug::{to_repr}

///|
pub extend CompositionEvidence with ToJson::{to_json}

///|
pub extend CompositionEvidence with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Deterministic suggestion result: draft pipeline plus the evidence trail.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PipelineSuggestion {
  target : String
  pipeline : PipelineDefinition
  selected_operators : Array[String]
  operator_evidence : Array[OperatorEvidence]
  composition_evidence : Array[CompositionEvidence]
  knowledge_evidence : Array[KnowledgeSearchHit]
  warnings : Array[String]
}

///|
pub extend PipelineSuggestion with Eq::{not_equal, equal}

///|
pub extend PipelineSuggestion with Debug::{to_repr}

///|
pub extend PipelineSuggestion with ToJson::{to_json}

///|
pub extend PipelineSuggestion with @moonbitlang/core/json.FromJson::{from_json}

///|
fn workflow_compare_strings(a : String, b : String) -> Int32 {
  let limit = if a.length() < b.length() { a.length() } else { b.length() }
  for index = 0; index < limit; index = index + 1 {
    if a[index] != b[index] {
      return if a[index] < b[index] { -1 } else { 1 }
    }
  }
  let a_len = a.length()
  let b_len = b.length()
  if a_len == b_len {
    0
  } else if a_len < b_len {
    -1
  } else {
    1
  }
}

///|
fn workflow_is_asicomponent_char(code : UInt16) -> Bool {
  (code >= 'a' && code <= 'z') ||
  (code >= 'A' && code <= 'Z') ||
  (code >= '0' && code <= '9') ||
  code == '.' ||
  code == '_' ||
  code == '-'
}

///|
pub fn is_valid_suggested_pipeline_id(value : String) -> Bool {
  let length = value.length()
  if length == 0 || length > 128 || value[0] == '.' || value.contains("..") {
    return false
  }
  if value == "validate" || value == "plan" || value == "suggest" {
    return false
  }
  for index = 0; index < length; index = index + 1 {
    if !workflow_is_asicomponent_char(value[index]) {
      return false
    }
  }
  true
}

///|
/// Validate request bounds and required fields without performing I/O.
pub fn validate_pipeline_suggestion_request(
  request : PipelineSuggestionRequest,
) -> Result[Unit, OpforgeError] {
  let target = request.target.trim()
  if target.is_empty() {
    return Err(OpforgeError::validation("suggestion target must not be empty"))
  }
  if target.length() > MAX_SUGGEST_TARGET_CHARS {
    return Err(
      OpforgeError::validation(
        "suggestion target must be at most \{MAX_SUGGEST_TARGET_CHARS} characters",
      ),
    )
  }
  let max_operators = match request.max_operators {
    Some(value) => value
    None => DEFAULT_SUGGEST_MAX_OPERATORS
  }
  if max_operators < 1 || max_operators > MAX_SUGGEST_MAX_OPERATORS {
    return Err(
      OpforgeError::validation(
        "max_operators must be between 1 and \{MAX_SUGGEST_MAX_OPERATORS}",
      ),
    )
  }
  let max_evidence = match request.max_evidence {
    Some(value) => value
    None => DEFAULT_SUGGEST_MAX_EVIDENCE
  }
  if max_evidence < 1 || max_evidence > MAX_SUGGEST_MAX_EVIDENCE {
    return Err(
      OpforgeError::validation(
        "max_evidence must be between 1 and \{MAX_SUGGEST_MAX_EVIDENCE}",
      ),
    )
  }
  match request.pipeline_id {
    Some(raw) => {
      let value = raw.trim().to_owned()
      if !is_valid_suggested_pipeline_id(value) {
        return Err(
          OpforgeError::validation(
            "invalid suggested pipeline id '\{raw}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
          ),
        )
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn is_workflow_stop_word(token : String) -> Bool {
  match token {
    "a"
    | "an"
    | "the"
    | "of"
    | "in"
    | "on"
    | "to"
    | "for"
    | "and"
    | "or"
    | "with"
    | "by"
    | "from"
    | "is"
    | "are"
    | "be"
    | "this"
    | "that"
    | "it"
    | "as"
    | "at"
    | "into"
    | "using" => true
    _ => false
  }
}

///|
fn workflow_unique_tokens(tokens : Array[String]) -> Array[String] {
  let unique : Array[String] = []
  for token in tokens {
    if !unique.contains(token) {
      unique.push(token)
    }
  }
  unique
}

///|
fn workflow_target_tokens(target : String) -> Array[String] {
  let raw = workflow_unique_tokens(tokenize_knowledge_text(target))
  let filtered : Array[String] = []
  for token in raw {
    if !is_workflow_stop_word(token) {
      filtered.push(token)
    }
  }
  if filtered.is_empty() {
    raw
  } else {
    filtered
  }
}

///|
fn workflow_numeric_range_ok(
  value : Double,
  min_value : Double?,
  max_value : Double?,
) -> Bool {
  let low_ok = match min_value {
    Some(min) => value >= min
    None => true
  }
  let high_ok = match max_value {
    Some(max) => value <= max
    None => true
  }
  low_ok && high_ok
}

///|
fn workflow_positive_min_int(min : Double) -> Int32 {
  let mut candidate = min.to_int()
  if candidate.to_double() < min {
    candidate = candidate + 1
  }
  candidate
}

///|
fn draft_int_value(spec : ParamSpec) -> ParamValue? {
  let mut value = 0
  match spec.min_value {
    Some(min) => if min > 0.0 { value = workflow_positive_min_int(min) }
    None => ()
  }
  match spec.max_value {
    Some(max) => if value.to_double() > max { value = max.to_int() }
    None => ()
  }
  if workflow_numeric_range_ok(
      value.to_double(),
      spec.min_value,
      spec.max_value,
    ) {
    Some(ParamValue::IntValue(value))
  } else {
    None
  }
}

///|
fn draft_float_value(spec : ParamSpec) -> ParamValue? {
  let mut value = 0.0
  match spec.min_value {
    Some(min) => if min > 0.0 { value = min }
    None => ()
  }
  match spec.max_value {
    Some(max) => if value > max { value = max }
    None => ()
  }
  if workflow_numeric_range_ok(value, spec.min_value, spec.max_value) {
    Some(ParamValue::FloatValue(value))
  } else {
    None
  }
}

///|
fn draft_enum_value(allowed : Array[String]) -> ParamValue? {
  if allowed.is_empty() {
    None
  } else {
    Some(ParamValue::EnumValue(allowed[0]))
  }
}

///|
/// Synthesize a valid value for one required parameter from the target text.
/// Returns None when no valid value can be constructed (for example an empty
/// enum), which makes the operator ineligible for a draft step.
fn draft_param_value(spec : ParamSpec, target : String) -> ParamValue? {
  match spec.param_type {
    ParamType::String => Some(ParamValue::StringValue(target))
    ParamType::Path => Some(ParamValue::PathValue(target))
    ParamType::Bool => Some(ParamValue::BoolValue(false))
    ParamType::Enum(allowed) => draft_enum_value(allowed)
    ParamType::Json => Some(ParamValue::JsonValue(Json::object(Map([]))))
    ParamType::Int => draft_int_value(spec)
    ParamType::Float => draft_float_value(spec)
  }
}

///|
fn draft_step_params(
  descriptor : OperatorDescriptor,
  target : String,
) -> Map[String, ParamValue]? {
  let params : Map[String, ParamValue] = Map([])
  for spec in descriptor.params {
    if spec.required {
      match spec.default_value {
        Some(_) => ()
        None =>
          match draft_param_value(spec, target) {
            Some(value) => params.set(spec.name, value)
            None => return None
          }
      }
    }
  }
  Some(params)
}

///|
priv struct ScoredOperator {
  descriptor : OperatorDescriptor
  score : Double
  matched_terms : Array[String]
  params : Map[String, ParamValue]
}

///|
fn score_operator(
  descriptor : OperatorDescriptor,
  target : String,
  target_tokens : Array[String],
) -> ScoredOperator? {
  let core_parts : Array[String] = [
    descriptor.id,
    descriptor.name,
    descriptor.category,
  ]
  for tag in descriptor.tags {
    core_parts.push(tag)
  }
  let core_tokens = tokenize_knowledge_text(core_parts.join(" "))
  let desc_tokens = tokenize_knowledge_text(descriptor.description)
  let matched : Array[String] = []
  let mut score = 0.0
  for token in target_tokens {
    let mut hit = false
    if core_tokens.contains(token) {
      score = score + 2.0
      hit = true
    }
    if desc_tokens.contains(token) {
      score = score + 1.0
      hit = true
    }
    if hit {
      matched.push(token)
    }
  }
  if score <= 0.0 {
    return None
  }
  let target_lower = target.to_lower()
  if descriptor.id.to_lower().contains(target_lower) ||
    descriptor.name.to_lower().contains(target_lower) {
    score = score + 2.0
  }
  match draft_step_params(descriptor, target) {
    None => None
    Some(params) => Some({ descriptor, score, matched_terms: matched, params, })
  }
}

///|
fn compare_scored_operators(a : ScoredOperator, b : ScoredOperator) -> Int32 {
  if a.score > b.score {
    return -1
  }
  if a.score < b.score {
    return 1
  }
  match (a.descriptor.runtime_kind, b.descriptor.runtime_kind) {
    (Builtin, Process) => return -1
    (Process, Builtin) => return 1
    _ => ()
  }
  workflow_compare_strings(a.descriptor.id, b.descriptor.id)
}

///|
priv struct ScoredComposition {
  recommendation : CompositionRecommendation
  score : Double
}

///|
fn compare_scored_compositions(
  a : ScoredComposition,
  b : ScoredComposition,
) -> Int32 {
  if a.score > b.score {
    return -1
  }
  if a.score < b.score {
    return 1
  }
  if a.recommendation.support > b.recommendation.support {
    return -1
  }
  if a.recommendation.support < b.recommendation.support {
    return 1
  }
  compare_operator_sequences(
    a.recommendation.operators,
    b.recommendation.operators,
  )
}

///|
fn find_scored_index(
  candidates : Array[ScoredOperator],
  operator_id : String,
) -> Int32? {
  for index, item in candidates {
    if item.descriptor.id == operator_id {
      return Some(index)
    }
  }
  None
}

///|
fn truncated_target_label(target : String) -> String {
  if target.length() <= 80 {
    target
  } else {
    "\{target[:80].to_owned()}..."
  }
}

///|
fn resolved_max_operators(request : PipelineSuggestionRequest) -> Int32 {
  match request.max_operators {
    Some(value) => value
    None => DEFAULT_SUGGEST_MAX_OPERATORS
  }
}

///|
fn resolved_max_evidence(request : PipelineSuggestionRequest) -> Int32 {
  match request.max_evidence {
    Some(value) => value
    None => DEFAULT_SUGGEST_MAX_EVIDENCE
  }
}

///|
fn collect_scored_candidates(
  operators : Array[OperatorDescriptor],
  target : String,
  target_tokens : Array[String],
) -> Array[ScoredOperator] {
  let candidates : Array[ScoredOperator] = []
  let seen_ids : Array[String] = []
  for descriptor in operators {
    if descriptor.status != OperatorStatus::Active {
      continue
    }
    if seen_ids.contains(descriptor.id) {
      continue
    }
    seen_ids.push(descriptor.id)
    match score_operator(descriptor, target, target_tokens) {
      Some(scored) => candidates.push(scored)
      None => ()
    }
  }
  candidates
}

///|
fn score_composition_candidate(
  recommendation : CompositionRecommendation,
  candidates : Array[ScoredOperator],
  max_operators : Int32,
) -> ScoredComposition? {
  if recommendation.operators.length() > max_operators {
    return None
  }
  let mut score = 0.0
  for operator_id in recommendation.operators {
    match find_scored_index(candidates, operator_id) {
      Some(index) => score = score + candidates[index].score
      None => return None
    }
  }
  Some({
    recommendation,
    score: score + recommendation.support.to_double() * 0.25,
  })
}

///|
fn collect_scored_compositions(
  candidates : Array[ScoredOperator],
  pipelines : Array[PipelineDefinition],
  max_operators : Int32,
  max_evidence : Int32,
) -> Result[Array[ScoredComposition], OpforgeError] {
  let result : Array[ScoredComposition] = []
  if max_operators < 2 {
    return Ok(result)
  }
  let query = CompositionQuery::new(1, max_operators, max_evidence)
  let report = match mine_compositions(pipelines, query) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  for recommendation in report.recommendations {
    match
      score_composition_candidate(recommendation, candidates, max_operators) {
      Some(scored) => result.push(scored)
      None => ()
    }
  }
  Ok(result)
}

///|
fn choose_selected_chain(
  compositions : Array[ScoredComposition],
  top_operator_id : String,
) -> Array[String] {
  if compositions.is_empty() {
    [top_operator_id]
  } else {
    compositions[0].recommendation.operators
  }
}

///|
fn resolve_draft_pipeline_id(request : PipelineSuggestionRequest) -> String {
  match request.pipeline_id {
    Some(raw) => raw.trim().to_owned()
    None => "suggested-pipeline"
  }
}

///|
fn resolve_draft_pipeline_name(
  request : PipelineSuggestionRequest,
  target : String,
) -> String {
  match request.name {
    Some(raw) => {
      let trimmed = raw.trim()
      if trimmed.is_empty() {
        "Suggested: \{truncated_target_label(target)}"
      } else {
        trimmed.to_owned()
      }
    }
    None => "Suggested: \{truncated_target_label(target)}"
  }
}

///|
fn draft_operator_step(
  index : Int32,
  operator_id : String,
  candidates : Array[ScoredOperator],
) -> Result[StepSpec, OpforgeError] {
  let candidate = match find_scored_index(candidates, operator_id) {
    Some(found) => candidates[found]
    None =>
      return Err(
        OpforgeError::validation(
          "suggested operator '\{operator_id}' cannot be drafted",
        ),
      )
  }
  let step_id = "step_\{index + 1}"
  let step = {
    ..StepSpec::new(
      step_id,
      OperatorRef::with_version(
        candidate.descriptor.id,
        candidate.descriptor.version,
      ),
    ),
    params: candidate.params.copy(),
    outputs: [DataRef::new("\{step_id}_output")],
  }
  Ok(step)
}

///|
fn draft_pipeline_steps(
  candidates : Array[ScoredOperator],
  selected_chain : Array[String],
) -> Result[Array[StepSpec], OpforgeError] {
  let steps : Array[StepSpec] = []
  for index, operator_id in selected_chain {
    match draft_operator_step(index, operator_id, candidates) {
      Err(error) => return Err(error)
      Ok(step) => steps.push(step)
    }
  }
  Ok(steps)
}

///|
fn build_draft_pipeline(
  pipeline_id : String,
  pipeline_name : String,
  target : String,
  steps : Array[StepSpec],
) -> PipelineDefinition {
  let base = PipelineDefinition::linear(pipeline_id, pipeline_name, steps)
  { ..base, description: "Draft suggestion for target: \{target}", }
}

///|
fn build_operator_evidence(
  candidates : Array[ScoredOperator],
  max_evidence : Int32,
) -> Array[OperatorEvidence] {
  let evidence : Array[OperatorEvidence] = []
  for index, candidate in candidates {
    if index >= max_evidence {
      break
    }
    evidence.push({
      operator_id: candidate.descriptor.id,
      version: candidate.descriptor.version,
      score: candidate.score,
      matched_terms: candidate.matched_terms,
      runtime_kind: candidate.descriptor.runtime_kind,
    })
  }
  evidence
}

///|
fn build_composition_evidence(
  compositions : Array[ScoredComposition],
  max_evidence : Int32,
) -> Array[CompositionEvidence] {
  let evidence : Array[CompositionEvidence] = []
  for index, scored in compositions {
    if index >= max_evidence {
      break
    }
    let rec = scored.recommendation
    evidence.push({
      operators: rec.operators,
      support: rec.support,
      occurrences: rec.occurrences,
      pipeline_ids: rec.pipeline_ids,
      score: scored.score,
      selected: index == 0,
    })
  }
  evidence
}

///|
fn build_knowledge_evidence(
  knowledge_hits : Array[KnowledgeSearchHit],
  max_evidence : Int32,
) -> Array[KnowledgeSearchHit] {
  let evidence : Array[KnowledgeSearchHit] = []
  for index, hit in knowledge_hits {
    if index >= max_evidence {
      break
    }
    evidence.push(hit)
  }
  evidence
}

///|
fn build_suggestion_warnings(
  composition_evidence : Array[CompositionEvidence],
  knowledge_evidence : Array[KnowledgeSearchHit],
) -> Array[String] {
  let warnings : Array[String] = []
  if composition_evidence.is_empty() {
    warnings.push(
      "no composition evidence matched target; using single operator",
    )
  }
  if knowledge_evidence.is_empty() {
    warnings.push("no RAG evidence matched target")
  }
  warnings
}

///|
fn selected_operator_ids(steps : Array[StepSpec]) -> Array[String] {
  let ids : Array[String] = []
  for step in steps {
    ids.push(step.operator_ref.id)
  }
  ids
}

///|
/// Deterministically suggest a draft pipeline for a natural-language target
/// from active operators, saved pipeline composition evidence and RAG hits.
pub fn suggest_pipeline(
  operators : Array[OperatorDescriptor],
  pipelines : Array[PipelineDefinition],
  knowledge_hits : Array[KnowledgeSearchHit],
  request : PipelineSuggestionRequest,
) -> Result[PipelineSuggestion, OpforgeError] {
  match validate_pipeline_suggestion_request(request) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let target = request.target.trim().to_owned()
  let target_tokens = workflow_target_tokens(target)
  let max_operators = resolved_max_operators(request)
  let max_evidence = resolved_max_evidence(request)
  let candidates = collect_scored_candidates(operators, target, target_tokens)
  if candidates.is_empty() {
    return Err(
      OpforgeError::validation(
        "no active operator matched suggestion target '\{target}'",
      ),
    )
  }
  candidates.sort_by(compare_scored_operators)
  let compositions = match
    collect_scored_compositions(
      candidates, pipelines, max_operators, max_evidence,
    ) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  compositions.sort_by(compare_scored_compositions)
  let selected_chain = choose_selected_chain(
    compositions,
    candidates[0].descriptor.id,
  )
  let steps = match draft_pipeline_steps(candidates, selected_chain) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let pipeline = build_draft_pipeline(
    resolve_draft_pipeline_id(request),
    resolve_draft_pipeline_name(request, target),
    target,
    steps,
  )
  let operator_evidence = build_operator_evidence(candidates, max_evidence)
  let composition_evidence = build_composition_evidence(
    compositions, max_evidence,
  )
  let knowledge_evidence = build_knowledge_evidence(
    knowledge_hits, max_evidence,
  )
  let warnings = build_suggestion_warnings(
    composition_evidence, knowledge_evidence,
  )
  Ok({
    target,
    pipeline,
    selected_operators: selected_operator_ids(steps),
    operator_evidence,
    composition_evidence,
    knowledge_evidence,
    warnings,
  })
}
