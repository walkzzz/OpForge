///|
/// Default maximum characters per knowledge chunk.
pub const DEFAULT_KNOWLEDGE_MAX_CHUNK_CHARS : Int32 = 480

///|
/// Default number of RAG search hits returned.
pub const DEFAULT_KNOWLEDGE_SEARCH_LIMIT : Int32 = 5

///|
/// Maximum configurable RAG search hits.
pub const MAX_KNOWLEDGE_SEARCH_LIMIT : Int32 = 20

///|
/// Maximum accepted knowledge document content length.
pub const MAX_KNOWLEDGE_CONTENT_CHARS : Int32 = 200000

///|
/// Maximum accepted knowledge document title length.
pub const MAX_KNOWLEDGE_TITLE_CHARS : Int32 = 200

///|
/// A stored knowledge document used by the local RAG retriever.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeDocument {
  schema_version : String
  id : String
  title : String
  source : String
  tags : Array[String]
  content : String
  chunk_count : Int32
  created_at_ms : Int64
  updated_at_ms : Int64
}

///|
pub extend KnowledgeDocument with Eq::{not_equal, equal}

///|
pub extend KnowledgeDocument with Debug::{to_repr}

///|
pub extend KnowledgeDocument with ToJson::{to_json}

///|
pub extend KnowledgeDocument with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Input payload for ingesting a knowledge document.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeIngestRequest {
  id : String?
  title : String
  source : String?
  tags : Array[String]?
  content : String
}

///|
pub extend KnowledgeIngestRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeIngestRequest with Debug::{to_repr}

///|
pub extend KnowledgeIngestRequest with ToJson::{to_json}

///|
pub extend KnowledgeIngestRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Request payload for knowledge search over HTTP/MCP/CLI entry points.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeSearchRequest {
  query : String
  limit : Int32?
}

///|
pub extend KnowledgeSearchRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeSearchRequest with Debug::{to_repr}

///|
pub extend KnowledgeSearchRequest with ToJson::{to_json}

///|
pub extend KnowledgeSearchRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// One retrieval hit pointing to a document chunk with a citation-ready snippet.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeSearchHit {
  document_id : String
  title : String
  source : String
  chunk_index : Int32
  score : Double
  snippet : String
}

///|
pub extend KnowledgeSearchHit with Eq::{not_equal, equal}

///|
pub extend KnowledgeSearchHit with Debug::{to_repr}

///|
pub extend KnowledgeSearchHit with ToJson::{to_json}

///|
pub extend KnowledgeSearchHit with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Search result envelope for the local knowledge retriever.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeSearchResult {
  query : String
  hits : Array[KnowledgeSearchHit]
  total_documents : Int32
  total_chunks : Int32
}

///|
pub extend KnowledgeSearchResult with Eq::{not_equal, equal}

///|
pub extend KnowledgeSearchResult with Debug::{to_repr}

///|
pub extend KnowledgeSearchResult with ToJson::{to_json}

///|
pub extend KnowledgeSearchResult with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Default number of knowledge documents returned per page.
pub const DEFAULT_KNOWLEDGE_PAGE_SIZE : Int32 = 20

///|
/// Maximum configurable knowledge list page size.
pub const MAX_KNOWLEDGE_PAGE_SIZE : Int32 = 100

///|
/// Maximum configurable knowledge list page number.
pub const MAX_KNOWLEDGE_PAGE : Int32 = 100000

///|
/// Normalized options for paginated knowledge listing.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeListOptions {
  page : Int32
  page_size : Int32
  tag : String?
}

///|
pub extend KnowledgeListOptions with Eq::{not_equal, equal}

///|
pub extend KnowledgeListOptions with Debug::{to_repr}

///|
pub extend KnowledgeListOptions with ToJson::{to_json}

///|
pub extend KnowledgeListOptions with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// One page of stored knowledge documents plus filtered total metadata.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeListPage {
  documents : Array[KnowledgeDocument]
  total : Int32
  page : Int32
  page_size : Int32
  has_more : Bool
}

///|
pub extend KnowledgeListPage with Eq::{not_equal, equal}

///|
pub extend KnowledgeListPage with Debug::{to_repr}

///|
pub extend KnowledgeListPage with ToJson::{to_json}

///|
pub extend KnowledgeListPage with @moonbitlang/core/json.FromJson::{from_json}

///|
fn is_knowledge_id_char(code : UInt16) -> Bool {
  (code >= 'a' && code <= 'z') ||
  (code >= 'A' && code <= 'Z') ||
  (code >= '0' && code <= '9') ||
  code == '.' ||
  code == '_' ||
  code == '-'
}

///|
/// Validate a flat knowledge document id: 1..128 chars of `[A-Za-z0-9._-]`,
/// must not start with `.` and must not contain `..`.
pub fn is_valid_knowledge_id(value : String) -> Bool {
  let length = value.length()
  if length == 0 || length > 128 || value[0] == '.' || value.contains("..") {
    return false
  }
  for index = 0; index < length; index = index + 1 {
    if !is_knowledge_id_char(value[index]) {
      return false
    }
  }
  true
}

///|
/// Validate and normalize knowledge list paging/tag options.
pub fn validate_knowledge_list_options(
  page : Int32?,
  page_size : Int32?,
  tag : String?,
) -> Result[KnowledgeListOptions, OpforgeError] {
  let resolved_page = match page {
    Some(value) => value
    None => 1
  }
  if resolved_page < 1 || resolved_page > MAX_KNOWLEDGE_PAGE {
    return Err(
      OpforgeError::validation(
        "knowledge list page must be 1..\{MAX_KNOWLEDGE_PAGE}",
      ),
    )
  }
  let resolved_page_size = match page_size {
    Some(value) => value
    None => DEFAULT_KNOWLEDGE_PAGE_SIZE
  }
  if resolved_page_size < 1 || resolved_page_size > MAX_KNOWLEDGE_PAGE_SIZE {
    return Err(
      OpforgeError::validation(
        "knowledge list page_size must be 1..\{MAX_KNOWLEDGE_PAGE_SIZE}",
      ),
    )
  }
  let resolved_tag = match tag {
    None => None
    Some(raw) => {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() || trimmed.length() > 64 {
        return Err(
          OpforgeError::validation(
            "knowledge list tag must be 1..64 non-empty characters",
          ),
        )
      }
      Some(trimmed)
    }
  }
  Ok({ page: resolved_page, page_size: resolved_page_size, tag: resolved_tag, })
}

///|
/// Filter documents by optional exact tag and slice one deterministic page.
/// Input order is preserved; `total` counts all matching documents.
pub fn paginate_knowledge_documents(
  documents : Array[KnowledgeDocument],
  options : KnowledgeListOptions,
) -> KnowledgeListPage {
  let matched : Array[KnowledgeDocument] = []
  for document in documents {
    let tag_matches = match options.tag {
      Some(tag) => document.tags.contains(tag)
      None => true
    }
    if tag_matches {
      matched.push(document)
    }
  }
  let total = matched.length()
  let start = (options.page - 1) * options.page_size
  let page_documents : Array[KnowledgeDocument] = []
  let mut index = start
  while index < total && page_documents.length() < options.page_size {
    page_documents.push(matched[index])
    index = index + 1
  }
  {
    documents: page_documents,
    total,
    page: options.page,
    page_size: options.page_size,
    has_more: index < total,
  }
}

///|
/// Maximum number of ids accepted by one batch delete request.
pub const MAX_KNOWLEDGE_BATCH_DELETE : Int32 = 100

///|
/// Request payload for deleting multiple knowledge documents at once.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeBatchDeleteRequest {
  ids : Array[String]
}

///|
pub extend KnowledgeBatchDeleteRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeBatchDeleteRequest with Debug::{to_repr}

///|
pub extend KnowledgeBatchDeleteRequest with ToJson::{to_json}

///|
pub extend KnowledgeBatchDeleteRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Result of a batch delete request: removed documents in request order plus
/// missing ids in request order.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeBatchDeleteResult {
  deleted_documents : Array[KnowledgeDocument]
  missing_ids : Array[String]
  deleted_count : Int32
  missing_count : Int32
}

///|
pub extend KnowledgeBatchDeleteResult with Eq::{not_equal, equal}

///|
pub extend KnowledgeBatchDeleteResult with Debug::{to_repr}

///|
pub extend KnowledgeBatchDeleteResult with ToJson::{to_json}

///|
pub extend KnowledgeBatchDeleteResult with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Validate batch delete ids: 1..100 unique valid knowledge ids.
pub fn validate_knowledge_batch_delete_ids(
  ids : Array[String],
) -> Result[Array[String], OpforgeError] {
  let count = ids.length()
  if count < 1 || count > MAX_KNOWLEDGE_BATCH_DELETE {
    return Err(
      OpforgeError::validation(
        "knowledge batch delete requires 1..\{MAX_KNOWLEDGE_BATCH_DELETE} ids",
      ),
    )
  }
  let normalized : Array[String] = []
  for id in ids {
    if !is_valid_knowledge_id(id) {
      return Err(
        OpforgeError::validation(
          "invalid knowledge id '\{id}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
        ),
      )
    }
    for existing in normalized {
      if existing == id {
        return Err(
          OpforgeError::validation("knowledge batch delete ids must be unique"),
        )
      }
    }
    normalized.push(id)
  }
  Ok(normalized)
}

///|
/// Per-tag document count for knowledge statistics.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeTagSummary {
  tag : String
  document_count : Int32
}

///|
pub extend KnowledgeTagSummary with Eq::{not_equal, equal}

///|
pub extend KnowledgeTagSummary with Debug::{to_repr}

///|
pub extend KnowledgeTagSummary with ToJson::{to_json}

///|
pub extend KnowledgeTagSummary with @moonbitlang/core/json.FromJson::{from_json}

///|
/// Aggregate knowledge base statistics over readable documents.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeStats {
  document_count : Int32
  chunk_count : Int32
  tag_count : Int32
  tags : Array[KnowledgeTagSummary]
}

///|
pub extend KnowledgeStats with Eq::{not_equal, equal}

///|
pub extend KnowledgeStats with Debug::{to_repr}

///|
pub extend KnowledgeStats with ToJson::{to_json}

///|
pub extend KnowledgeStats with @moonbitlang/core/json.FromJson::{from_json}

///|
fn compare_knowledge_tag_summaries(
  a : KnowledgeTagSummary,
  b : KnowledgeTagSummary,
) -> Int32 {
  compare_knowledge_strings(a.tag, b.tag)
}

///|
/// Summarize documents into counts by tag (deduplicated within one document)
/// sorted by tag. Chunk counts are summed across all documents.
pub fn summarize_knowledge_documents(
  documents : Array[KnowledgeDocument],
) -> KnowledgeStats {
  let summaries : Array[KnowledgeTagSummary] = []
  let mut chunk_count = 0
  for document in documents {
    chunk_count = chunk_count + document.chunk_count
    for index, tag in document.tags {
      let mut duplicate_in_document = false
      for prior = 0; prior < index; prior = prior + 1 {
        if document.tags[prior] == tag {
          duplicate_in_document = true
        }
      }
      if duplicate_in_document {
        continue
      }
      let mut found = false
      for summary_index, summary in summaries {
        if summary.tag == tag {
          summaries[summary_index] = {
            tag: summary.tag,
            document_count: summary.document_count + 1,
          }
          found = true
        }
      }
      if !found {
        summaries.push({ tag, document_count: 1, })
      }
    }
  }
  summaries.sort_by(compare_knowledge_tag_summaries)
  {
    document_count: documents.length(),
    chunk_count,
    tag_count: summaries.length(),
    tags: summaries,
  }
}

///|
fn validate_knowledge_tags(
  raw_tags : Array[String],
) -> Result[Array[String], OpforgeError] {
  if raw_tags.length() > 20 {
    return Err(
      OpforgeError::validation("knowledge tags must contain at most 20 entries"),
    )
  }
  let tags : Array[String] = []
  for raw in raw_tags {
    let tag = raw.trim().to_owned()
    if tag.is_empty() || tag.length() > 64 {
      return Err(
        OpforgeError::validation(
          "each knowledge tag must be 1..64 non-empty characters",
        ),
      )
    }
    tags.push(tag)
  }
  Ok(tags)
}

///|
/// Build and validate a knowledge document from an ingest request. The caller
/// chooses the final id and timestamps (runtime preserves `created_at_ms` on
/// update).
pub fn build_knowledge_document(
  request : KnowledgeIngestRequest,
  id : String,
  created_at_ms : Int64,
  updated_at_ms : Int64,
) -> Result[KnowledgeDocument, OpforgeError] {
  let trimmed_id = id.trim().to_owned()
  if !is_valid_knowledge_id(trimmed_id) {
    return Err(
      OpforgeError::validation(
        "invalid knowledge id '\{id}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
      ),
    )
  }
  let title = request.title.trim().to_owned()
  if title.is_empty() || title.length() > MAX_KNOWLEDGE_TITLE_CHARS {
    return Err(
      OpforgeError::validation(
        "knowledge title must be 1..\{MAX_KNOWLEDGE_TITLE_CHARS} non-empty characters",
      ),
    )
  }
  let source = match request.source {
    Some(value) => value.trim().to_owned()
    None => ""
  }
  if source.length() > 500 {
    return Err(
      OpforgeError::validation(
        "knowledge source must be at most 500 characters",
      ),
    )
  }
  let content = request.content.trim().to_owned()
  if content.is_empty() || content.length() > MAX_KNOWLEDGE_CONTENT_CHARS {
    return Err(
      OpforgeError::validation(
        "knowledge content must be 1..\{MAX_KNOWLEDGE_CONTENT_CHARS} non-empty characters",
      ),
    )
  }
  let raw_tags : Array[String] = match request.tags {
    Some(values) => values
    None => []
  }
  let tags = match validate_knowledge_tags(raw_tags) {
    Ok(values) => values
    Err(error) => return Err(error)
  }
  let chunk_count = split_knowledge_chunks(content).length()
  Ok({
    schema_version: SCHEMA_VERSION,
    id: trimmed_id,
    title,
    source,
    tags,
    content,
    chunk_count,
    created_at_ms,
    updated_at_ms,
  })
}

///|
fn push_split_knowledge_line(
  chunks : Array[String],
  line : String,
  max_chars : Int32,
) -> Unit {
  let length = line.length()
  let mut start = 0
  while start < length {
    let mut end = start + max_chars
    if end > length {
      end = length
    }
    chunks.push(line[start:end].to_owned())
    start = end
  }
}

///|
fn flush_knowledge_chunk(
  chunks : Array[String],
  buffer : StringBuilder,
  buffer_len : Int32,
) -> Unit {
  if buffer_len > 0 {
    chunks.push(buffer.to_string())
  }
}

///|
/// Split knowledge content into paragraph-aware chunks of at most `max_chars`
/// UTF-16 code units. Oversized lines are hard-sliced.
pub fn split_knowledge_chunks(
  content : String,
  max_chars~ : Int32 = DEFAULT_KNOWLEDGE_MAX_CHUNK_CHARS,
) -> Array[String] {
  let limit = if max_chars <= 0 {
    DEFAULT_KNOWLEDGE_MAX_CHUNK_CHARS
  } else {
    max_chars
  }
  let chunks : Array[String] = []
  let mut buffer = StringBuilder()
  let mut buffer_len = 0
  for raw_line in content.split("\n") {
    let line = raw_line.trim().to_owned()
    if line.is_empty() {
      flush_knowledge_chunk(chunks, buffer, buffer_len)
      buffer = StringBuilder()
      buffer_len = 0
      continue
    }
    if line.length() > limit {
      flush_knowledge_chunk(chunks, buffer, buffer_len)
      buffer = StringBuilder()
      buffer_len = 0
      push_split_knowledge_line(chunks, line, limit)
      continue
    }
    let separator_len = if buffer_len > 0 { 1 } else { 0 }
    if buffer_len > 0 && buffer_len + separator_len + line.length() > limit {
      flush_knowledge_chunk(chunks, buffer, buffer_len)
      buffer = StringBuilder()
      buffer_len = 0
    }
    if buffer_len > 0 {
      buffer.write_string("\n")
      buffer_len = buffer_len + 1
    }
    buffer.write_string(line)
    buffer_len = buffer_len + line.length()
  }
  flush_knowledge_chunk(chunks, buffer, buffer_len)
  chunks
}

///|
fn is_knowledge_ascii_token_char(code : UInt16) -> Bool {
  (code >= 'a' && code <= 'z') ||
  (code >= 'A' && code <= 'Z') ||
  (code >= '0' && code <= '9')
}

///|
fn is_knowledge_cjk_code(code : UInt16) -> Bool {
  code >= 0x4E00 && code <= 0x9FFF
}

///|
/// Tokenize search text: lowercase ASCII alphanumeric words, plus CJK
/// unigrams and adjacent bigrams for Chinese recall.
pub fn tokenize_knowledge_text(text : String) -> Array[String] {
  let lower = text.to_lower()
  let length = lower.length()
  let tokens : Array[String] = []
  let mut word_start = 0
  let mut in_word = false
  for index = 0; index < length; index = index + 1 {
    let code = lower[index]
    if is_knowledge_cjk_code(code) {
      if in_word {
        tokens.push(lower[word_start:index].to_owned())
        in_word = false
      }
      tokens.push(lower[index:index + 1].to_owned())
      if index > 0 && is_knowledge_cjk_code(lower[index - 1]) {
        tokens.push(lower[index - 1:index + 1].to_owned())
      }
    } else if is_knowledge_ascii_token_char(code) {
      if !in_word {
        word_start = index
        in_word = true
      }
    } else if in_word {
      tokens.push(lower[word_start:index].to_owned())
      in_word = false
    }
  }
  if in_word {
    tokens.push(lower[word_start:length].to_owned())
  }
  tokens
}

///|
fn unique_knowledge_tokens(tokens : Array[String]) -> Array[String] {
  let unique : Array[String] = []
  for token in tokens {
    if !unique.contains(token) {
      unique.push(token)
    }
  }
  unique
}

///|
fn count_knowledge_token(tokens : Array[String], target : String) -> Int32 {
  let mut count = 0
  for token in tokens {
    if token == target {
      count = count + 1
    }
  }
  count
}

///|
fn knowledge_tag_tokens(tags : Array[String]) -> Array[String] {
  let tokens : Array[String] = []
  for tag in tags {
    for token in tokenize_knowledge_text(tag) {
      tokens.push(token)
    }
  }
  tokens
}

///|
fn score_knowledge_chunk(
  query_tokens : Array[String],
  chunk_tokens : Array[String],
  title_tokens : Array[String],
  tag_tokens : Array[String],
) -> Double {
  let mut score = 0.0
  for query_token in query_tokens {
    let chunk_hits = count_knowledge_token(chunk_tokens, query_token)
    let title_hits = count_knowledge_token(title_tokens, query_token)
    let tag_hits = count_knowledge_token(tag_tokens, query_token)
    if chunk_hits > 0 {
      score = score + 1.0 + (chunk_hits - 1).to_double() * 0.25
    }
    if title_hits > 0 {
      score = score + 2.0 + (title_hits - 1).to_double() * 0.5
    }
    if tag_hits > 0 {
      score = score + 1.5 + (tag_hits - 1).to_double() * 0.25
    }
  }
  score
}

///|
fn make_knowledge_snippet(text : String) -> String {
  if text.length() <= 240 {
    text
  } else {
    "\{text[:240].to_owned()}..."
  }
}

///|
fn compare_knowledge_strings(a : String, b : String) -> Int32 {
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
fn compare_knowledge_hits(
  a : KnowledgeSearchHit,
  b : KnowledgeSearchHit,
) -> Int32 {
  if a.score > b.score {
    -1
  } else if a.score < b.score {
    1
  } else {
    let id_cmp = compare_knowledge_strings(a.document_id, b.document_id)
    if id_cmp != 0 {
      id_cmp
    } else if a.chunk_index == b.chunk_index {
      0
    } else if a.chunk_index < b.chunk_index {
      -1
    } else {
      1
    }
  }
}

///|
/// Deterministically rank document chunks against a query using local lexical
/// scoring (body tokens + title/tag boosts). Empty queries return no hits.
pub fn search_knowledge_documents(
  documents : Array[KnowledgeDocument],
  query : String,
  limit : Int32,
) -> KnowledgeSearchResult {
  let query_text = query.trim().to_owned()
  let query_tokens = unique_knowledge_tokens(
    tokenize_knowledge_text(query_text),
  )
  let hits : Array[KnowledgeSearchHit] = []
  let mut total_chunks = 0
  for document in documents {
    let chunks = split_knowledge_chunks(document.content)
    total_chunks = total_chunks + chunks.length()
    if query_tokens.is_empty() {
      continue
    }
    let title_tokens = tokenize_knowledge_text(document.title)
    let tag_tokens = knowledge_tag_tokens(document.tags)
    for index, chunk in chunks {
      let chunk_tokens = tokenize_knowledge_text(chunk)
      let score = score_knowledge_chunk(
        query_tokens, chunk_tokens, title_tokens, tag_tokens,
      )
      if score > 0.0 {
        hits.push({
          document_id: document.id,
          title: document.title,
          source: document.source,
          chunk_index: index,
          score,
          snippet: make_knowledge_snippet(chunk),
        })
      }
    }
  }
  hits.sort_by(compare_knowledge_hits)
  let max_hits = if limit <= 0 {
    DEFAULT_KNOWLEDGE_SEARCH_LIMIT
  } else if limit > MAX_KNOWLEDGE_SEARCH_LIMIT {
    MAX_KNOWLEDGE_SEARCH_LIMIT
  } else {
    limit
  }
  let limited : Array[KnowledgeSearchHit] = []
  let mut index = 0
  while index < hits.length() && index < max_hits {
    limited.push(hits[index])
    index = index + 1
  }
  {
    query: query_text,
    hits: limited,
    total_documents: documents.length(),
    total_chunks,
  }
}

///|
fn score_hybrid_chunk(
  query_tokens : Array[String],
  query_embedding : Array[Double],
  chunk : String,
  chunk_tokens : Array[String],
  title_tokens : Array[String],
  tag_tokens : Array[String],
  alpha : Double,
) -> Double {
  let lexical = score_knowledge_chunk(
    query_tokens, chunk_tokens, title_tokens, tag_tokens,
  )
  if alpha <= 0.0 {
    return lexical
  }
  let dense = knowledge_vector_similarity(
    query_embedding,
    embed_knowledge_text(chunk),
  )
  lexical + alpha * 4.0 * dense
}

///|
/// Hybrid retrieval blending lexical scoring with the deterministic local
/// hashed embedding. `alpha` in [0, 1] controls dense weight (0 = lexical).
pub fn search_knowledge_documents_hybrid(
  documents : Array[KnowledgeDocument],
  query : String,
  limit : Int32,
  alpha : Double,
) -> KnowledgeSearchResult {
  let query_text = query.trim().to_owned()
  let query_tokens = unique_knowledge_tokens(
    tokenize_knowledge_text(query_text),
  )
  let query_embedding = embed_knowledge_text(query_text)
  let hits : Array[KnowledgeSearchHit] = []
  let mut total_chunks = 0
  for document in documents {
    let chunks = split_knowledge_chunks(document.content)
    total_chunks = total_chunks + chunks.length()
    if query_tokens.is_empty() && alpha <= 0.0 {
      continue
    }
    let title_tokens = tokenize_knowledge_text(document.title)
    let tag_tokens = knowledge_tag_tokens(document.tags)
    for index, chunk in chunks {
      let chunk_tokens = tokenize_knowledge_text(chunk)
      let score = score_hybrid_chunk(
        query_tokens, query_embedding, chunk, chunk_tokens, title_tokens, tag_tokens,
        alpha,
      )
      if score > 0.0 {
        hits.push({
          document_id: document.id,
          title: document.title,
          source: document.source,
          chunk_index: index,
          score,
          snippet: make_knowledge_snippet(chunk),
        })
      }
    }
  }
  hits.sort_by(compare_knowledge_hits)
  let max_hits = if limit <= 0 {
    DEFAULT_KNOWLEDGE_SEARCH_LIMIT
  } else if limit > MAX_KNOWLEDGE_SEARCH_LIMIT {
    MAX_KNOWLEDGE_SEARCH_LIMIT
  } else {
    limit
  }
  let limited : Array[KnowledgeSearchHit] = []
  let mut index = 0
  while index < hits.length() && index < max_hits {
    limited.push(hits[index])
    index = index + 1
  }
  {
    query: query_text,
    hits: limited,
    total_documents: documents.length(),
    total_chunks,
  }
}

///|
/// Portable knowledge bundle format version.
pub const KNOWLEDGE_BUNDLE_VERSION : String = "1.0"

///|
/// Maximum number of documents accepted by one knowledge import bundle.
pub const MAX_KNOWLEDGE_IMPORT_DOCUMENTS : Int32 = 100

///|
/// Portable bundle containing stored knowledge documents for backup/migration.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeExportBundle {
  bundle_version : String
  document_count : Int32
  documents : Array[KnowledgeDocument]
}

///|
pub extend KnowledgeExportBundle with Eq::{not_equal, equal}

///|
pub extend KnowledgeExportBundle with Debug::{to_repr}

///|
pub extend KnowledgeExportBundle with ToJson::{to_json}

///|
pub extend KnowledgeExportBundle with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Request payload for importing one portable knowledge bundle.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeImportRequest {
  bundle : KnowledgeExportBundle
  overwrite : Bool?
}

///|
pub extend KnowledgeImportRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgeImportRequest with Debug::{to_repr}

///|
pub extend KnowledgeImportRequest with ToJson::{to_json}

///|
pub extend KnowledgeImportRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Result of importing one portable knowledge bundle in request order.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgeImportResult {
  imported_documents : Array[KnowledgeDocument]
  skipped_existing_ids : Array[String]
  imported_count : Int32
  skipped_count : Int32
}

///|
pub extend KnowledgeImportResult with Eq::{not_equal, equal}

///|
pub extend KnowledgeImportResult with Debug::{to_repr}

///|
pub extend KnowledgeImportResult with ToJson::{to_json}

///|
pub extend KnowledgeImportResult with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Validate and normalize an optional exact tag filter.
pub fn normalize_knowledge_tag_filter(
  tag : String?,
) -> Result[String?, OpforgeError] {
  match tag {
    None => Ok(None)
    Some(raw) => {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() || trimmed.length() > 64 {
        return Err(
          OpforgeError::validation(
            "knowledge tag filter must be 1..64 non-empty characters",
          ),
        )
      }
      Ok(Some(trimmed))
    }
  }
}

///|
/// Build a portable bundle from documents, optionally keeping only documents
/// carrying an exact tag. Input order is preserved.
pub fn build_knowledge_export_bundle(
  documents : Array[KnowledgeDocument],
  tag : String?,
) -> Result[KnowledgeExportBundle, OpforgeError] {
  let normalized_tag = match normalize_knowledge_tag_filter(tag) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let selected : Array[KnowledgeDocument] = []
  for document in documents {
    let matches = match normalized_tag {
      Some(value) => document.tags.contains(value)
      None => true
    }
    if matches {
      selected.push(document)
    }
  }
  Ok({
    bundle_version: KNOWLEDGE_BUNDLE_VERSION,
    document_count: selected.length(),
    documents: selected,
  })
}

///|
/// Validate a portable import bundle as a whole and return canonical documents
/// in bundle order. Any invalid document rejects the entire bundle.
pub fn validate_knowledge_import_bundle(
  bundle : KnowledgeExportBundle,
) -> Result[Array[KnowledgeDocument], OpforgeError] {
  if bundle.bundle_version != KNOWLEDGE_BUNDLE_VERSION {
    return Err(
      OpforgeError::validation(
        "unsupported knowledge bundle_version '\{bundle.bundle_version}'",
      ),
    )
  }
  let count = bundle.documents.length()
  if bundle.document_count != count {
    return Err(
      OpforgeError::validation(
        "knowledge bundle document_count must match documents length",
      ),
    )
  }
  if count < 1 || count > MAX_KNOWLEDGE_IMPORT_DOCUMENTS {
    return Err(
      OpforgeError::validation(
        "knowledge import bundle must contain 1..\{MAX_KNOWLEDGE_IMPORT_DOCUMENTS} documents",
      ),
    )
  }
  let seen : Array[String] = []
  let normalized : Array[KnowledgeDocument] = []
  for document in bundle.documents {
    if document.schema_version != SCHEMA_VERSION {
      return Err(
        OpforgeError::validation(
          "knowledge import document '\{document.id}' has unsupported schema_version '\{document.schema_version}'",
        ),
      )
    }
    if !is_valid_knowledge_id(document.id) {
      return Err(
        OpforgeError::validation(
          "invalid knowledge id '\{document.id}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
        ),
      )
    }
    if document.created_at_ms < 0L ||
      document.updated_at_ms < document.created_at_ms {
      return Err(
        OpforgeError::validation(
          "knowledge import document '\{document.id}' has invalid timestamps",
        ),
      )
    }
    if seen.contains(document.id) {
      return Err(
        OpforgeError::validation(
          "duplicate knowledge id '\{document.id}' in import bundle",
        ),
      )
    }
    seen.push(document.id)
    let rebuilt = match
      build_knowledge_document(
        {
          id: Some(document.id),
          title: document.title,
          source: Some(document.source),
          tags: Some(document.tags),
          content: document.content,
        },
        document.id,
        document.created_at_ms,
        document.updated_at_ms,
      ) {
      Err(error) => return Err(error)
      Ok(value) => value
    }
    if document.chunk_count != rebuilt.chunk_count {
      return Err(
        OpforgeError::validation(
          "knowledge import document '\{document.id}' has inconsistent chunk_count",
        ),
      )
    }
    normalized.push(rebuilt)
  }
  Ok(normalized)
}

///|
/// Request payload for previewing or purging knowledge documents by tag.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgePurgeRequest {
  tag : String?
  dry_run : Bool?
  confirm : Bool?
}

///|
pub extend KnowledgePurgeRequest with Eq::{not_equal, equal}

///|
pub extend KnowledgePurgeRequest with Debug::{to_repr}

///|
pub extend KnowledgePurgeRequest with ToJson::{to_json}

///|
pub extend KnowledgePurgeRequest with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Normalized purge options after request validation.
#derive(Eq, Debug)
pub(all) struct KnowledgePurgeOptions {
  tag : String?
  dry_run : Bool
}

///|
pub extend KnowledgePurgeOptions with Eq::{not_equal, equal}

///|
pub extend KnowledgePurgeOptions with Debug::{to_repr}

///|
/// Result of previewing or executing a knowledge purge.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct KnowledgePurgeResult {
  dry_run : Bool
  tag : String?
  matched_ids : Array[String]
  deleted_ids : Array[String]
  deleted_count : Int32
  skipped_corrupt_count : Int32
}

///|
pub extend KnowledgePurgeResult with Eq::{not_equal, equal}

///|
pub extend KnowledgePurgeResult with Debug::{to_repr}

///|
pub extend KnowledgePurgeResult with ToJson::{to_json}

///|
pub extend KnowledgePurgeResult with @moonbitlang/core/json.FromJson::{
  from_json,
}

///|
/// Validate and normalize a purge request. Actual deletion requires
/// `confirm=true`; dry-run previews are allowed without confirmation.
pub fn validate_knowledge_purge_request(
  request : KnowledgePurgeRequest,
) -> Result[KnowledgePurgeOptions, OpforgeError] {
  let normalized_tag = match normalize_knowledge_tag_filter(request.tag) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let dry_run = match request.dry_run {
    Some(value) => value
    None => false
  }
  let confirm = match request.confirm {
    Some(value) => value
    None => false
  }
  if !dry_run && !confirm {
    return Err(
      OpforgeError::validation(
        "knowledge purge requires confirm=true unless dry_run=true",
      ),
    )
  }
  Ok({ tag: normalized_tag, dry_run, })
}
