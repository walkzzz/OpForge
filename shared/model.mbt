///|
/// Default number of citations/hits returned for a grounded answer.
pub const DEFAULT_KNOWLEDGE_ANSWER_LIMIT : Int32 = 5

///|
/// Maximum configurable hits returned for a grounded answer.
pub const MAX_KNOWLEDGE_ANSWER_LIMIT : Int32 = 20

///|
/// Maximum accepted grounded question length in characters.
pub const MAX_KNOWLEDGE_QUESTION_CHARS : Int32 = 1000

///|
/// Default dense-vector weight for hybrid knowledge retrieval.
pub const DEFAULT_KNOWLEDGE_HYBRID_ALPHA : Double = 0.5

///|
/// Request payload for grounded answering over the local knowledge base.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeAnswerRequest {
  question : String
  limit : Int32?
}

///|
pub extend KnowledgeAnswerRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeAnswerRequest with Debug::{to_repr}

///|
pub extend KnowledgeAnswerRequest with ToJson::{to_json}

///|
pub extend KnowledgeAnswerRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Grounded answer plus citation-ready retrieval evidence.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeAnswer {
  question : String
  answer : String
  provider : String
  model : String?
  citations : Array[KnowledgeSearchHit]
  warnings : Array[String]
}

///|
pub extend KnowledgeAnswer with Eq::{not_equal, equal}

///|
pub extend KnowledgeAnswer with Debug::{to_repr}

///|
pub extend KnowledgeAnswer with ToJson::{to_json}

///|
pub extend KnowledgeAnswer with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Request payload for optional dense-vector hybrid retrieval.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeHybridSearchRequest {
  query : String
  limit : Int32?
  alpha : Double?
}

///|
pub extend KnowledgeHybridSearchRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeHybridSearchRequest with Debug::{to_repr}

///|
pub extend KnowledgeHybridSearchRequest with ToJson::{to_json}

///|
pub extend KnowledgeHybridSearchRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Validate a grounded answer request and return the effective question/limit.
pub fn validate_knowledge_answer_request(
  request : KnowledgeAnswerRequest,
) -> Result[(String, Int32), OpforgeError] {
  let question = request.question.trim().to_owned()
  if question.is_empty() {
    return Err(
      OpforgeError::validation("knowledge answer question must not be empty"),
    )
  }
  if question.length() > MAX_KNOWLEDGE_QUESTION_CHARS {
    return Err(
      OpforgeError::validation(
        "knowledge answer question must be at most \{MAX_KNOWLEDGE_QUESTION_CHARS} characters",
      ),
    )
  }
  let limit = match request.limit {
    Some(value) => value
    None => DEFAULT_KNOWLEDGE_ANSWER_LIMIT
  }
  if limit <= 0 || limit > MAX_KNOWLEDGE_ANSWER_LIMIT {
    return Err(
      OpforgeError::validation(
        "knowledge answer limit must be 1..\{MAX_KNOWLEDGE_ANSWER_LIMIT}",
      ),
    )
  }
  Ok((question, limit))
}

///|
/// Validate a hybrid search request, returning query/limit/alpha.
pub fn validate_knowledge_hybrid_request(
  request : KnowledgeHybridSearchRequest,
) -> Result[(String, Int32, Double), OpforgeError] {
  let query = request.query.trim().to_owned()
  if query.is_empty() {
    return Err(
      OpforgeError::validation(
        "knowledge hybrid search query must not be empty",
      ),
    )
  }
  if query.length() > 1000 {
    return Err(
      OpforgeError::validation(
        "knowledge hybrid search query must be at most 1000 characters",
      ),
    )
  }
  let limit = match request.limit {
    Some(value) => value
    None => DEFAULT_KNOWLEDGE_SEARCH_LIMIT
  }
  if limit <= 0 || limit > MAX_KNOWLEDGE_SEARCH_LIMIT {
    return Err(
      OpforgeError::validation(
        "knowledge hybrid search limit must be 1..\{MAX_KNOWLEDGE_SEARCH_LIMIT}",
      ),
    )
  }
  let alpha = match request.alpha {
    Some(value) => value
    None => DEFAULT_KNOWLEDGE_HYBRID_ALPHA
  }
  if alpha < 0.0 || alpha > 1.0 {
    return Err(
      OpforgeError::validation(
        "knowledge hybrid search alpha must be between 0.0 and 1.0",
      ),
    )
  }
  Ok((query, limit, alpha))
}

///|
fn knowledge_embedding_hash(token : String) -> Int32 {
  let mut value = 0
  for index = 0; index < token.length(); index = index + 1 {
    value = (value * 31 + token[index].to_int()) % 4093
  }
  value
}

///|
fn add_embedding_feature(
  vector : Array[Double],
  feature : String,
  weight : Double,
) -> Unit {
  let index = knowledge_embedding_hash(feature)
  let length = vector.length()
  if length > 0 {
    let bucket = index % length
    vector[bucket] = vector[bucket] + weight
  }
}

///|
fn add_ascii_trigrams(vector : Array[Double], token : String) -> Unit {
  let length = token.length()
  if length < 4 {
    return
  }
  for index = 0; index + 3 <= length; index = index + 1 {
    let gram = token[index:index + 3].to_owned()
    add_embedding_feature(vector, gram, 0.5)
  }
}

///|
/// Deterministic 64-dimension hashed text embedding used for local hybrid
/// retrieval. Features combine lexical tokens and ASCII character trigrams so
/// near-miss morphology can still contribute to dense similarity.
pub fn embed_knowledge_text(text : String) -> Array[Double] {
  let vector : Array[Double] = []
  for index = 0; index < 64; index = index + 1 {
    vector.push(0.0)
  }
  for token in tokenize_knowledge_text(text) {
    add_embedding_feature(vector, token, 1.0)
    add_ascii_trigrams(vector, token)
  }
  vector
}

///|
fn vector_dot(a : Array[Double], b : Array[Double]) -> Double {
  let length = if a.length() < b.length() { a.length() } else { b.length() }
  let mut total = 0.0
  for index = 0; index < length; index = index + 1 {
    total = total + a[index] * b[index]
  }
  total
}

///|
fn vector_norm_squared(vector : Array[Double]) -> Double {
  let mut total = 0.0
  for value in vector {
    total = total + value * value
  }
  total
}

///|
/// Bounded dense similarity (2*dot / (||a||^2 + ||b||^2), in [0, 1] for
/// non-negative hashed count vectors). Returns 0 when either vector is empty.
pub fn knowledge_vector_similarity(
  a : Array[Double],
  b : Array[Double],
) -> Double {
  let dot = vector_dot(a, b)
  if dot <= 0.0 {
    return 0.0
  }
  let denom = vector_norm_squared(a) + vector_norm_squared(b)
  if denom <= 0.0 {
    return 0.0
  }
  2.0 * dot / denom
}

///|
/// Build a deterministic extractive answer grounded in retrieved snippets.
/// This is the no-key fallback and never invents content beyond citations.
pub fn build_extractive_answer(hits : Array[KnowledgeSearchHit]) -> String {
  if hits.is_empty() {
    return "No relevant knowledge found in the local knowledge base."
  }
  let builder = StringBuilder()
  builder.write_string("Based on the local knowledge base:\n")
  let mut index = 0
  let max_snippets = if hits.length() < 3 { hits.length() } else { 3 }
  while index < max_snippets {
    let hit = hits[index]
    if index > 0 {
      builder.write_string("\n\n")
    }
    builder.write_string("[\{index + 1}] \{hit.title}: \{hit.snippet}")
    index = index + 1
  }
  builder.to_string()
}

///|
/// Build the grounded prompt context numbered to match citation indices.
pub fn build_grounded_context(hits : Array[KnowledgeSearchHit]) -> String {
  let builder = StringBuilder()
  for index, hit in hits {
    if index > 0 {
      builder.write_string("\n\n")
    }
    builder.write_string(
      "[\{index + 1}] \{hit.title} (document=\{hit.document_id}, chunk=\{hit.chunk_index}, source=\{hit.source})\n\{hit.snippet}",
    )
  }
  builder.to_string()
}
