///|
/// Default minimum number of distinct pipelines containing a composition.
pub const COMPOSITION_MIN_SUPPORT_DEFAULT : Int32 = 1

///|
/// Upper bound accepted for `CompositionQuery.min_support`.
pub const COMPOSITION_MIN_SUPPORT_MAX : Int32 = 1000

///|
/// Default maximum operator sequence length mined from pipeline DAGs.
pub const COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT : Int32 = 3

///|
/// Lower bound accepted for `CompositionQuery.max_pattern_length`.
pub const COMPOSITION_MAX_PATTERN_LENGTH_MIN : Int32 = 2

///|
/// Upper bound accepted for `CompositionQuery.max_pattern_length`.
pub const COMPOSITION_MAX_PATTERN_LENGTH_MAX : Int32 = 4

///|
/// Default maximum number of recommendations returned in a report.
pub const COMPOSITION_MAX_RESULTS_DEFAULT : Int32 = 20

///|
/// Upper bound accepted for `CompositionQuery.max_results`.
pub const COMPOSITION_MAX_RESULTS_MAX : Int32 = 200

///|
/// Query options for read-only composition mining over saved pipelines.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CompositionQuery {
  min_support : Int32
  max_pattern_length : Int32
  max_results : Int32
}

///|
pub extend CompositionQuery with Eq::{not_equal, equal}

///|
pub extend CompositionQuery with Debug::{to_repr}

///|
pub extend CompositionQuery with ToJson::{to_json}

///|
pub extend CompositionQuery with @moonbitlang/core/json.FromJson::{from_json}

///|
pub fn CompositionQuery::new(
  min_support : Int32,
  max_pattern_length : Int32,
  max_results : Int32,
) -> CompositionQuery {
  { min_support, max_pattern_length, max_results, }
}

///|
pub fn CompositionQuery::default() -> CompositionQuery {
  CompositionQuery::new(
    COMPOSITION_MIN_SUPPORT_DEFAULT,
    COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT,
    COMPOSITION_MAX_RESULTS_DEFAULT,
  )
}

///|
/// One frequent operator composition recommendation.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CompositionRecommendation {
  operators : Array[String]
  support : Int32
  occurrences : Int32
  pipeline_ids : Array[String]
}

///|
pub extend CompositionRecommendation with Eq::{not_equal, equal}

///|
pub extend CompositionRecommendation with Debug::{to_repr}

///|
pub extend CompositionRecommendation with ToJson::{to_json}

///|
pub extend CompositionRecommendation with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Deterministic composition mining report over saved pipeline definitions.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CompositionReport {
  pipelines_analyzed : Int32
  total_patterns : Int32
  truncated : Bool
  min_support : Int32
  max_pattern_length : Int32
  max_results : Int32
  recommendations : Array[CompositionRecommendation]
}

///|
pub extend CompositionReport with Eq::{not_equal, equal}

///|
pub extend CompositionReport with Debug::{to_repr}

///|
pub extend CompositionReport with ToJson::{to_json}

///|
pub extend CompositionReport with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Validate composition query bounds.
pub fn validate_composition_query(
  query : CompositionQuery,
) -> Result[Unit, OpforgeError] {
  if query.min_support < COMPOSITION_MIN_SUPPORT_DEFAULT ||
    query.min_support > COMPOSITION_MIN_SUPPORT_MAX {
    return Err(
      OpforgeError::validation(
        "min_support must be between \{COMPOSITION_MIN_SUPPORT_DEFAULT} and \{COMPOSITION_MIN_SUPPORT_MAX}",
      ),
    )
  }
  if query.max_pattern_length < COMPOSITION_MAX_PATTERN_LENGTH_MIN ||
    query.max_pattern_length > COMPOSITION_MAX_PATTERN_LENGTH_MAX {
    return Err(
      OpforgeError::validation(
        "max_pattern_length must be between \{COMPOSITION_MAX_PATTERN_LENGTH_MIN} and \{COMPOSITION_MAX_PATTERN_LENGTH_MAX}",
      ),
    )
  }
  if query.max_results < 1 || query.max_results > COMPOSITION_MAX_RESULTS_MAX {
    return Err(
      OpforgeError::validation(
        "max_results must be between 1 and \{COMPOSITION_MAX_RESULTS_MAX}",
      ),
    )
  }
  Ok(())
}

///|
/// Per-pattern accumulator while scanning pipelines.
priv struct PatternAcc {
  operators : Array[String]
  support : Int32
  occurrences : Int32
  pipeline_ids : Array[String]
}

///|
/// Lexicographic comparison for ASCII ids and operator names.
fn lex_compare_strings(a : String, b : String) -> Int32 {
  let limit = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < limit; i = i + 1 {
    if a[i] != b[i] {
      return if a[i] < b[i] { -1 } else { 1 }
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
/// Lexicographic comparison for operator id sequences.
fn compare_operator_sequences(a : Array[String], b : Array[String]) -> Int32 {
  let limit = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < limit; i = i + 1 {
    let cmp = lex_compare_strings(a[i], b[i])
    if cmp != 0 {
      return cmp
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
fn composition_pattern_key(operators : Array[String]) -> String {
  operators.join("\u{1F}")
}

///|
fn unique_sorted_strings(values : Array[String]) -> Array[String] {
  let ordered = values.copy()
  ordered.sort_by((a, b) => lex_compare_strings(a, b))
  let unique : Array[String] = []
  for value in ordered {
    if unique.length() == 0 || unique[unique.length() - 1] != value {
      unique.push(value)
    }
  }
  unique
}

///|
fn build_step_ops(pipeline : PipelineDefinition) -> Map[String, String] {
  let step_ops : Map[String, String] = Map([])
  for step in pipeline.steps {
    step_ops.set(step.id, step.operator_ref.id)
  }
  step_ops
}

///|
fn build_adjacency(
  pipeline : PipelineDefinition,
  step_ops : Map[String, String],
) -> Map[String, Array[String]] {
  let raw : Map[String, Array[String]] = Map([])
  for edge in pipeline.edges {
    if step_ops.contains(edge.from_step) && step_ops.contains(edge.to_step) {
      match raw.get(edge.from_step) {
        Some(list) => list.push(edge.to_step)
        None => raw.set(edge.from_step, [edge.to_step])
      }
    }
  }
  let adjacency : Map[String, Array[String]] = Map([])
  for entry in raw.to_array() {
    let (from, targets) = entry
    adjacency.set(from, unique_sorted_strings(targets))
  }
  adjacency
}

///|
/// Depth-first enumeration of directed simple paths (visited set breaks cycles)
/// up to `max_len` steps; every prefix of length >= 2 is emitted once.
fn collect_path_patterns(
  adjacency : Map[String, Array[String]],
  step_ops : Map[String, String],
  node : String,
  max_len : Int32,
  visited : Map[String, Bool],
  path : Array[String],
  patterns : Array[Array[String]],
) -> Unit {
  match adjacency.get(node) {
    None => ()
    Some(targets) =>
      for next in targets {
        let already = match visited.get(next) {
          Some(flag) => flag
          None => false
        }
        if path.length() < max_len && !already {
          match step_ops.get(next) {
            None => ()
            Some(op) => {
              visited.set(next, true)
              path.push(op)
              if path.length() >= 2 {
                patterns.push(path.copy())
              }
              if path.length() < max_len {
                collect_path_patterns(
                  adjacency, step_ops, next, max_len, visited, path, patterns,
                )
              }
              ignore(path.pop())
              visited.set(next, false)
            }
          }
        }
      }
  }
}

///|
fn record_pattern(
  acc : Map[String, PatternAcc],
  operators : Array[String],
  pipeline_id : String,
) -> Unit {
  let key = composition_pattern_key(operators)
  match acc.get(key) {
    None =>
      acc.set(key, {
        operators: operators.copy(),
        support: 1,
        occurrences: 1,
        pipeline_ids: [pipeline_id],
      })
    Some(existing) => {
      let seen = existing.pipeline_ids.contains(pipeline_id)
      let pipeline_ids = existing.pipeline_ids.copy()
      if !seen {
        pipeline_ids.push(pipeline_id)
      }
      acc.set(key, {
        operators: existing.operators,
        support: if seen {
          existing.support
        } else {
          existing.support + 1
        },
        occurrences: existing.occurrences + 1,
        pipeline_ids,
      })
    }
  }
}

///|
fn count_pipeline_patterns(
  pipeline : PipelineDefinition,
  max_len : Int32,
  acc : Map[String, PatternAcc],
) -> Unit {
  let step_ops = build_step_ops(pipeline)
  let adjacency = build_adjacency(pipeline, step_ops)
  let step_ids : Array[String] = []
  for entry in step_ops.to_array() {
    let (id, _) = entry
    step_ids.push(id)
  }
  step_ids.sort_by((a, b) => lex_compare_strings(a, b))
  for start in step_ids {
    match step_ops.get(start) {
      None => ()
      Some(op) => {
        let visited : Map[String, Bool] = Map([(start, true)])
        let path : Array[String] = [op]
        let patterns : Array[Array[String]] = []
        collect_path_patterns(
          adjacency, step_ops, start, max_len, visited, path, patterns,
        )
        for pattern in patterns {
          record_pattern(acc, pattern, pipeline.id)
        }
      }
    }
  }
}

///|
fn compare_recommendations(
  a : CompositionRecommendation,
  b : CompositionRecommendation,
) -> Int32 {
  if a.support != b.support {
    return if a.support > b.support { -1 } else { 1 }
  }
  if a.occurrences != b.occurrences {
    return if a.occurrences > b.occurrences { -1 } else { 1 }
  }
  let a_len = a.operators.length()
  let b_len = b.operators.length()
  if a_len != b_len {
    return if a_len > b_len { -1 } else { 1 }
  }
  compare_operator_sequences(a.operators, b.operators)
}

///|
fn rank_recommendations(
  acc : Map[String, PatternAcc],
  min_support : Int32,
  max_results : Int32,
) -> (Int32, Array[CompositionRecommendation]) {
  let matched : Array[CompositionRecommendation] = []
  for entry in acc.to_array() {
    let (_, value) = entry
    if value.support >= min_support {
      matched.push({
        operators: value.operators.copy(),
        support: value.support,
        occurrences: value.occurrences,
        pipeline_ids: value.pipeline_ids.copy(),
      })
    }
  }
  let total = matched.length()
  matched.sort_by((a, b) => compare_recommendations(a, b))
  let limit = if total < max_results { total } else { max_results }
  let truncated : Array[CompositionRecommendation] = []
  for i = 0; i < limit; i = i + 1 {
    truncated.push(matched[i])
  }
  (total, truncated)
}

///|
/// Mine frequent operator compositions from saved pipeline definitions.
/// Pure and read-only: identical inputs always produce an identical report.
pub fn mine_compositions(
  pipelines : Array[PipelineDefinition],
  query : CompositionQuery,
) -> Result[CompositionReport, OpforgeError] {
  match validate_composition_query(query) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let ordered = pipelines.copy()
  ordered.sort_by((a, b) => lex_compare_strings(a.id, b.id))
  let acc : Map[String, PatternAcc] = Map([])
  for pipeline in ordered {
    count_pipeline_patterns(pipeline, query.max_pattern_length, acc)
  }
  let (total_patterns, recommendations) = rank_recommendations(
    acc,
    query.min_support,
    query.max_results,
  )
  Ok({
    pipelines_analyzed: pipelines.length(),
    total_patterns,
    truncated: total_patterns > recommendations.length(),
    min_support: query.min_support,
    max_pattern_length: query.max_pattern_length,
    max_results: query.max_results,
    recommendations,
  })
}
