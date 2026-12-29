///|
/// Directory containing persisted knowledge documents.
pub fn knowledge_dir_path(data_dir : String) -> String {
  join_path(data_dir, "knowledge")
}

///|
/// File path of one knowledge document.
pub fn knowledge_file_path(data_dir : String, id : String) -> String {
  join_path(knowledge_dir_path(data_dir), "\{id}.json")
}

///|
/// Validate and load a knowledge document from `knowledge/<id>.json`.
pub async fn load_knowledge_document(
  data_dir : String,
  id : String,
) -> Result[@shared.KnowledgeDocument, @shared.OpforgeError] {
  if !@shared.is_valid_knowledge_id(id) {
    return Err(
      @shared.OpforgeError::validation(
        "invalid knowledge id '\{id}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
      ),
    )
  }
  let path = knowledge_file_path(data_dir, id)
  let exists = @fs.exists(path) catch { _ => false }
  if !exists {
    return Err(
      @shared.OpforgeError::not_found("knowledge document '\{id}' not found"),
    )
  }
  let text = @fs.read_text(path) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to read knowledge document '\{id}'",
        ),
      )
  }
  let parsed : @shared.KnowledgeDocument? = match
    @shared.parse_json_limited(
      text,
      @shared.DEFAULT_JSON_MAX_CHARS,
      @shared.DEFAULT_JSON_MAX_DEPTH,
    ) {
    Err(_) => None
    Ok(json) => Some(@json.from_json(json)) catch { _ => None }
  }
  match parsed {
    Some(document) =>
      if document.schema_version != @shared.SCHEMA_VERSION {
        Err(
          @shared.OpforgeError::internal(
            "knowledge document '\{id}' has unsupported schema_version '\{document.schema_version}'",
          ),
        )
      } else {
        Ok(document)
      }
    None =>
      Err(
        @shared.OpforgeError::internal("knowledge document '\{id}' is corrupt"),
      )
  }
}

///|
fn compare_knowledge_document_ids(a : String, b : String) -> Int32 {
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
/// List all persisted knowledge documents sorted by id. Corrupt entries are
/// skipped with a diagnostic on stderr.
pub async fn list_knowledge_documents(
  data_dir : String,
) -> Result[Array[@shared.KnowledgeDocument], @shared.OpforgeError] {
  let root = knowledge_dir_path(data_dir)
  let exists = @fs.exists(root) catch { _ => false }
  if !exists {
    return Ok([])
  }
  let names = @fs.readdir(root, sort=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to list knowledge directory"),
      )
  }
  let documents : Array[@shared.KnowledgeDocument] = []
  for name in names {
    if name.has_suffix(".json") {
      let id = name[:name.length() - 5].to_owned()
      match load_knowledge_document(data_dir, id) {
        Ok(document) => documents.push(document)
        Err(error) =>
          eprintln(
            "opforge runtime: skipping knowledge '\{id}': \{error.message}",
          )
      }
    }
  }
  documents.sort_by((a, b) => compare_knowledge_document_ids(a.id, b.id))
  Ok(documents)
}

///|
async fn save_knowledge_document_unlocked(
  data_dir : String,
  document : @shared.KnowledgeDocument,
) -> Result[Unit, @shared.OpforgeError] {
  if !@shared.is_valid_knowledge_id(document.id) {
    return Err(
      @shared.OpforgeError::validation("invalid knowledge id '\{document.id}'"),
    )
  }
  let dir = knowledge_dir_path(data_dir)
  let path = knowledge_file_path(data_dir, document.id)
  let tmp_path = "\{path}.tmp"
  match ensure_data_dir(dir) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  let text = document.to_json().stringify()
  match write_temp_file(tmp_path, text) {
    Some(message) => return Err(@shared.OpforgeError::internal(message))
    None => ()
  }
  match replace_file(tmp_path, path) {
    Some(message) => {
      @fs.remove(tmp_path, allow_missing=true) catch {
        _ => ()
      }
      Err(@shared.OpforgeError::internal(message))
    }
    None => Ok(())
  }
}

///|
/// Persist one knowledge document atomically under the data-directory lock.
pub async fn save_knowledge_document(
  data_dir : String,
  document : @shared.KnowledgeDocument,
) -> Result[Unit, @shared.OpforgeError] {
  if document.schema_version != @shared.SCHEMA_VERSION {
    return Err(
      @shared.OpforgeError::internal(
        "unsupported knowledge schema_version '\{document.schema_version}'",
      ),
    )
  }
  with_data_lock(data_dir, () => {
    save_knowledge_document_unlocked(data_dir, document)
  })
}

///|
async fn next_knowledge_id(data_dir : String, now_ms : Int64) -> String {
  let base = "kb-\{now_ms}"
  let mut candidate = base
  let mut suffix = 1
  let mut exists = @fs.exists(knowledge_file_path(data_dir, candidate)) catch {
    _ => false
  }
  while exists {
    suffix = suffix + 1
    candidate = "\{base}-\{suffix}"
    exists = @fs.exists(knowledge_file_path(data_dir, candidate)) catch {
      _ => false
    }
  }
  candidate
}

///|
async fn ingest_knowledge_document_unlocked(
  data_dir : String,
  request : @shared.KnowledgeIngestRequest,
  now_ms : Int64,
) -> Result[@shared.KnowledgeDocument, @shared.OpforgeError] {
  let id = match request.id {
    Some(raw) => {
      let trimmed = raw.trim().to_owned()
      if !@shared.is_valid_knowledge_id(trimmed) {
        return Err(
          @shared.OpforgeError::validation(
            "invalid knowledge id '\{raw}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
          ),
        )
      }
      trimmed
    }
    None => next_knowledge_id(data_dir, now_ms)
  }
  let path = knowledge_file_path(data_dir, id)
  let exists = @fs.exists(path) catch { _ => false }
  let created_at_ms = if exists {
    match load_knowledge_document(data_dir, id) {
      Ok(existing) => existing.created_at_ms
      Err(error) => return Err(error)
    }
  } else {
    now_ms
  }
  let document = match
    @shared.build_knowledge_document(request, id, created_at_ms, now_ms) {
    Ok(document) => document
    Err(error) => return Err(error)
  }
  match save_knowledge_document_unlocked(data_dir, document) {
    Ok(_) => Ok(document)
    Err(error) => Err(error)
  }
}

///|
/// Ingest a knowledge document. Missing ids are generated as `kb-<now_ms>`
/// with a numeric suffix on collision; re-ingesting an existing id preserves
/// `created_at_ms` and updates the document atomically.
pub async fn ingest_knowledge_document(
  data_dir : String,
  request : @shared.KnowledgeIngestRequest,
  now_ms : Int64,
) -> Result[@shared.KnowledgeDocument, @shared.OpforgeError] {
  with_data_lock(data_dir, () => {
    ingest_knowledge_document_unlocked(data_dir, request, now_ms)
  })
}

///|
/// List one filtered/paginated slice of persisted knowledge documents.
pub async fn list_knowledge_page(
  data_dir : String,
  options : @shared.KnowledgeListOptions,
) -> Result[@shared.KnowledgeListPage, @shared.OpforgeError] {
  let documents = match list_knowledge_documents(data_dir) {
    Ok(documents) => documents
    Err(error) => return Err(error)
  }
  Ok(@shared.paginate_knowledge_documents(documents, options))
}

///|
async fn delete_knowledge_document_unlocked(
  data_dir : String,
  id : String,
) -> Result[@shared.KnowledgeDocument, @shared.OpforgeError] {
  let document = match load_knowledge_document(data_dir, id) {
    Ok(document) => document
    Err(error) => return Err(error)
  }
  let path = knowledge_file_path(data_dir, id)
  @fs.remove(path, allow_missing=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal(
          "failed to delete knowledge document '\{id}'",
        ),
      )
  }
  Ok(document)
}

///|
/// Delete one persisted knowledge document under the data-directory lock and
/// return the removed document. Missing or invalid ids return structured errors.
pub async fn delete_knowledge_document(
  data_dir : String,
  id : String,
) -> Result[@shared.KnowledgeDocument, @shared.OpforgeError] {
  if !@shared.is_valid_knowledge_id(id) {
    return Err(
      @shared.OpforgeError::validation(
        "invalid knowledge id '\{id}': allowed characters are [A-Za-z0-9._-], must not start with '.' or contain '..', and must be 1..128 characters",
      ),
    )
  }
  with_data_lock(data_dir, () => {
    delete_knowledge_document_unlocked(data_dir, id)
  })
}

///|
/// Delete multiple persisted knowledge documents in one lock acquisition.
/// Existing documents are removed in request order and returned; missing ids
/// are reported in `missing_ids` without failing the whole batch.
pub async fn batch_delete_knowledge_documents(
  data_dir : String,
  ids : Array[String],
) -> Result[@shared.KnowledgeBatchDeleteResult, @shared.OpforgeError] {
  let validated = match @shared.validate_knowledge_batch_delete_ids(ids) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  with_data_lock(data_dir, () => {
    let deleted : Array[@shared.KnowledgeDocument] = []
    let missing : Array[String] = []
    for id in validated {
      match load_knowledge_document(data_dir, id) {
        Err(error) =>
          if error.code == @shared.ErrorCode::NotFound {
            missing.push(id)
          } else {
            return Err(error)
          }
        Ok(document) => {
          let path = knowledge_file_path(data_dir, id)
          @fs.remove(path, allow_missing=true) catch {
            _ =>
              return Err(
                @shared.OpforgeError::internal(
                  "failed to delete knowledge document '\{id}'",
                ),
              )
          }
          deleted.push(document)
        }
      }
    }
    Ok({
      deleted_documents: deleted,
      missing_ids: missing,
      deleted_count: deleted.length(),
      missing_count: missing.length(),
    })
  })
}

///|
/// Aggregate statistics over all readable persisted knowledge documents.
pub async fn get_knowledge_stats(
  data_dir : String,
) -> Result[@shared.KnowledgeStats, @shared.OpforgeError] {
  let documents = match list_knowledge_documents(data_dir) {
    Err(error) => return Err(error)
    Ok(documents) => documents
  }
  Ok(@shared.summarize_knowledge_documents(documents))
}

///|
/// Export persisted knowledge documents as a portable bundle, optionally
/// filtered by an exact tag. Input documents are ordered by id.
pub async fn export_knowledge_bundle(
  data_dir : String,
  tag : String?,
) -> Result[@shared.KnowledgeExportBundle, @shared.OpforgeError] {
  let normalized_tag = match @shared.normalize_knowledge_tag_filter(tag) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let documents = match list_knowledge_documents(data_dir) {
    Err(error) => return Err(error)
    Ok(documents) => documents
  }
  @shared.build_knowledge_export_bundle(documents, normalized_tag)
}

///|
/// Import a validated portable bundle under one data-directory lock. Existing
/// ids are skipped by default or atomically replaced when `overwrite=true`.
pub async fn import_knowledge_bundle(
  data_dir : String,
  request : @shared.KnowledgeImportRequest,
) -> Result[@shared.KnowledgeImportResult, @shared.OpforgeError] {
  let documents = match
    @shared.validate_knowledge_import_bundle(request.bundle) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  let overwrite = match request.overwrite {
    Some(value) => value
    None => false
  }
  with_data_lock(data_dir, () => {
    let imported : Array[@shared.KnowledgeDocument] = []
    let skipped : Array[String] = []
    for document in documents {
      let path = knowledge_file_path(data_dir, document.id)
      let exists = @fs.exists(path) catch { _ => false }
      if exists && !overwrite {
        skipped.push(document.id)
        continue
      }
      match save_knowledge_document_unlocked(data_dir, document) {
        Ok(_) => imported.push(document)
        Err(error) => return Err(error)
      }
    }
    Ok({
      imported_documents: imported,
      skipped_existing_ids: skipped,
      imported_count: imported.length(),
      skipped_count: skipped.length(),
    })
  })
}

///|
/// Search persisted knowledge documents through the local lexical RAG scorer.
pub async fn search_knowledge(
  data_dir : String,
  query : String,
  limit : Int32,
) -> Result[@shared.KnowledgeSearchResult, @shared.OpforgeError] {
  let trimmed = query.trim()
  if trimmed.is_empty() {
    return Err(
      @shared.OpforgeError::validation(
        "knowledge search query must not be empty",
      ),
    )
  }
  if trimmed.length() > 1000 {
    return Err(
      @shared.OpforgeError::validation(
        "knowledge search query must be at most 1000 characters",
      ),
    )
  }
  if limit <= 0 || limit > @shared.MAX_KNOWLEDGE_SEARCH_LIMIT {
    return Err(
      @shared.OpforgeError::validation(
        "knowledge search limit must be 1..\{@shared.MAX_KNOWLEDGE_SEARCH_LIMIT}",
      ),
    )
  }
  let documents = match list_knowledge_documents(data_dir) {
    Ok(documents) => documents
    Err(error) => return Err(error)
  }
  Ok(@shared.search_knowledge_documents(documents, query, limit))
}

///|
priv struct KnowledgeScan {
  documents : Array[@shared.KnowledgeDocument]
  corrupt_count : Int32
}

///|
async fn scan_knowledge_documents_for_purge(
  data_dir : String,
) -> Result[KnowledgeScan, @shared.OpforgeError] {
  let root = knowledge_dir_path(data_dir)
  let exists = @fs.exists(root) catch { _ => false }
  if !exists {
    return Ok({ documents: [], corrupt_count: 0, })
  }
  let names = @fs.readdir(root, sort=true) catch {
    _ =>
      return Err(
        @shared.OpforgeError::internal("failed to list knowledge directory"),
      )
  }
  let documents : Array[@shared.KnowledgeDocument] = []
  let mut corrupt_count = 0
  for name in names {
    if name.has_suffix(".json") {
      let id = name[:name.length() - 5].to_owned()
      match load_knowledge_document(data_dir, id) {
        Ok(document) => documents.push(document)
        Err(_) => corrupt_count = corrupt_count + 1
      }
    }
  }
  documents.sort_by((a, b) => compare_knowledge_document_ids(a.id, b.id))
  Ok({ documents, corrupt_count, })
}

///|
fn knowledge_purge_match_ids(
  documents : Array[@shared.KnowledgeDocument],
  tag : String?,
) -> Array[String] {
  let ids : Array[String] = []
  for document in documents {
    let matches = match tag {
      Some(value) => document.tags.contains(value)
      None => true
    }
    if matches {
      ids.push(document.id)
    }
  }
  ids
}

///|
/// Preview or delete knowledge documents matching an optional exact tag.
/// Preview performs no lock or filesystem writes; actual deletion requires
/// `confirm=true` and runs under one data-directory lock. Corrupt files are
/// counted and left untouched.
pub async fn purge_knowledge_documents(
  data_dir : String,
  request : @shared.KnowledgePurgeRequest,
) -> Result[@shared.KnowledgePurgeResult, @shared.OpforgeError] {
  let options = match @shared.validate_knowledge_purge_request(request) {
    Err(error) => return Err(error)
    Ok(value) => value
  }
  if options.dry_run {
    let scan = match scan_knowledge_documents_for_purge(data_dir) {
      Err(error) => return Err(error)
      Ok(value) => value
    }
    let matched_ids = knowledge_purge_match_ids(scan.documents, options.tag)
    return Ok({
      dry_run: true,
      tag: options.tag,
      matched_ids,
      deleted_ids: [],
      deleted_count: 0,
      skipped_corrupt_count: scan.corrupt_count,
    })
  }
  with_data_lock(data_dir, () => {
    let scan = match scan_knowledge_documents_for_purge(data_dir) {
      Err(error) => return Err(error)
      Ok(value) => value
    }
    let matched_ids = knowledge_purge_match_ids(scan.documents, options.tag)
    let deleted_ids : Array[String] = []
    for id in matched_ids {
      let path = knowledge_file_path(data_dir, id)
      @fs.remove(path, allow_missing=true) catch {
        _ =>
          return Err(
            @shared.OpforgeError::internal(
              "failed to delete knowledge document '\{id}'",
            ),
          )
      }
      deleted_ids.push(id)
    }
    Ok({
      dry_run: false,
      tag: options.tag,
      matched_ids,
      deleted_ids,
      deleted_count: deleted_ids.length(),
      skipped_corrupt_count: scan.corrupt_count,
    })
  })
}
