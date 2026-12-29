///|
async fn with_knowledge_temp_dir(run : async (String) -> Unit) -> Unit {
  let dir = @fs.tmpdir(prefix="opforge-knowledge-")
  defer (@fs.remove(dir, recursive=true, allow_missing=true) catch { _ => () })
  run(dir)
}

///|
async test "knowledge ingest load update list and search roundtrip" {
  with_knowledge_temp_dir(async fn(dir) {
    match list_knowledge_documents(dir) {
      Ok(documents) => assert_eq(documents.length(), 0)
      Err(error) => abort("empty list failed: \{error.message}")
    }
    let request : @shared.KnowledgeIngestRequest = {
      id: Some("kb-1"),
      title: "OpForge MCP",
      source: Some("knowledge/mcp.md"),
      tags: Some(["mcp", "agent"]),
      content: "MCP exposes tools.\n\nSearch knowledge with citations.",
    }
    let created = match ingest_knowledge_document(dir, request, 100L) {
      Ok(document) => document
      Err(error) => abort("ingest failed: \{error.message}")
    }
    assert_eq(created.id, "kb-1")
    assert_eq(created.chunk_count, 2)
    assert_eq(created.created_at_ms, 100L)
    assert_eq(created.updated_at_ms, 100L)
    assert_true(
      @fs.exists(knowledge_file_path(dir, "kb-1")) catch {
        _ => false
      },
    )
    let loaded = match load_knowledge_document(dir, "kb-1") {
      Ok(document) => document
      Err(error) => abort("load failed: \{error.message}")
    }
    assert_eq(loaded, created)

    let updated_request : @shared.KnowledgeIngestRequest = {
      ..request,
      title: "OpForge MCP Updated",
      content: "Changed body for knowledge search.",
    }
    let updated = match ingest_knowledge_document(dir, updated_request, 200L) {
      Ok(document) => document
      Err(error) => abort("update failed: \{error.message}")
    }
    assert_eq(updated.created_at_ms, 100L)
    assert_eq(updated.updated_at_ms, 200L)
    assert_eq(updated.title, "OpForge MCP Updated")

    let auto_request : @shared.KnowledgeIngestRequest = {
      id: None,
      title: "Auto Entry",
      source: None,
      tags: None,
      content: "Auto knowledge base entry.",
    }
    let auto_first = match ingest_knowledge_document(dir, auto_request, 300L) {
      Ok(document) => document
      Err(error) => abort("auto ingest failed: \{error.message}")
    }
    assert_eq(auto_first.id, "kb-300")
    let auto_second = match ingest_knowledge_document(dir, auto_request, 300L) {
      Ok(document) => document
      Err(error) => abort("auto collision ingest failed: \{error.message}")
    }
    assert_eq(auto_second.id, "kb-300-2")

    let listed = match list_knowledge_documents(dir) {
      Ok(documents) => documents
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(listed.length(), 3)
    assert_eq(listed[0].id, "kb-1")
    assert_eq(listed[1].id, "kb-300")
    assert_eq(listed[2].id, "kb-300-2")

    let result = match search_knowledge(dir, "knowledge search", 5) {
      Ok(result) => result
      Err(error) => abort("search failed: \{error.message}")
    }
    assert_eq(result.total_documents, 3)
    assert_true(result.hits.length() >= 1)
    assert_true(result.hits[0].document_id == "kb-1")
    assert_true(result.hits[0].snippet.contains("knowledge"))

    match search_knowledge(dir, "  ", 5) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected empty query validation")
    }
    match search_knowledge(dir, "knowledge", 0) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected limit validation")
    }
  })
}

///|
async test "knowledge corrupt documents are rejected and skipped in lists" {
  with_knowledge_temp_dir(async fn(dir) {
    @fs.mkdir(knowledge_dir_path(dir), recursive=true, allow_existing=true)
    @fs.write_text(knowledge_file_path(dir, "kb-bad"), "{not json")
    match load_knowledge_document(dir, "kb-bad") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected corrupt knowledge error")
    }
    let request : @shared.KnowledgeIngestRequest = {
      id: Some("kb-bad"),
      title: "Trying To Overwrite",
      source: None,
      tags: None,
      content: "Should not replace corrupt file.",
    }
    match ingest_knowledge_document(dir, request, 10L) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected corrupt overwrite rejection")
    }
    let listed = match list_knowledge_documents(dir) {
      Ok(documents) => documents
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(listed.length(), 0)
    match load_knowledge_document(dir, "missing") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected missing knowledge error")
    }
    match load_knowledge_document(dir, "../escape") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid id error")
    }
  })
}

///|
async test "knowledge store covers validation schema and io failures" {
  with_knowledge_temp_dir(async fn(dir) {
    let bad_request : @shared.KnowledgeIngestRequest = {
      id: Some("bad-title"),
      title: "   ",
      source: None,
      tags: None,
      content: "Body.",
    }
    match ingest_knowledge_document(dir, bad_request, 10L) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected empty title validation")
    }
    let long_query = StringBuilder()
    for index = 0; index < 1001; index = index + 1 {
      long_query.write_string("a")
    }
    match search_knowledge(dir, long_query.to_string(), 5) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected long query validation")
    }

    let base : @shared.KnowledgeIngestRequest = {
      id: Some("edge-save"),
      title: "Edge Save",
      source: None,
      tags: None,
      content: "Edge content.",
    }
    let document = match
      @shared.build_knowledge_document(base, "edge-save", 10L, 10L) {
      Ok(document) => document
      Err(error) => abort("build edge doc failed: \{error.message}")
    }
    match save_knowledge_document(dir, { ..document, schema_version: "2.0", }) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected save schema validation")
    }
    match save_knowledge_document(dir, document) {
      Ok(_) => ()
      Err(error) => abort("expected save success: \{error.message}")
    }
    match save_knowledge_document(dir, { ..document, id: "../escape", }) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected save invalid id validation")
    }

    @fs.write_text(
      knowledge_file_path(dir, "edge-schema"),
      { ..document, id: "edge-schema", schema_version: "2.0", }
      .to_json()
      .stringify(),
    )
    match load_knowledge_document(dir, "edge-schema") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected load schema mismatch")
    }
    @fs.mkdir(
      knowledge_file_path(dir, "edge-dir"),
      recursive=true,
      allow_existing=true,
    )
    match load_knowledge_document(dir, "edge-dir") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected load read error")
    }
  })
  with_knowledge_temp_dir(async fn(dir) {
    @fs.write_text(knowledge_dir_path(dir), "not a directory")
    match list_knowledge_documents(dir) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected list directory error")
    }
    match search_knowledge(dir, "edge", 5) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::InternalError)
      Ok(_) => abort("expected search list error")
    }
  })
}

///|
async test "knowledge paginated list and delete lifecycle" {
  with_knowledge_temp_dir(async fn(dir) {
    let request_a : @shared.KnowledgeIngestRequest = {
      id: Some("kb-a"),
      title: "Lifecycle",
      source: None,
      tags: Some(["agent"]),
      content: "alpha lifecycle content",
    }
    let request_b : @shared.KnowledgeIngestRequest = {
      id: Some("kb-b"),
      title: "Lifecycle",
      source: None,
      tags: Some(["ops"]),
      content: "beta lifecycle content",
    }
    let request_c : @shared.KnowledgeIngestRequest = {
      id: Some("kb-c"),
      title: "Lifecycle",
      source: None,
      tags: Some(["agent"]),
      content: "gamma lifecycle content",
    }
    for request in [request_a, request_b, request_c] {
      match ingest_knowledge_document(dir, request, 10L) {
        Ok(_) => ()
        Err(error) => abort("ingest failed: \{error.message}")
      }
    }

    let options_one = match
      @shared.validate_knowledge_list_options(Some(1), Some(2), None) {
      Ok(options) => options
      Err(error) => abort("options failed: \{error.message}")
    }
    let page_one = match list_knowledge_page(dir, options_one) {
      Ok(page) => page
      Err(error) => abort("page one failed: \{error.message}")
    }
    assert_eq(page_one.total, 3)
    assert_eq(page_one.page, 1)
    assert_eq(page_one.page_size, 2)
    assert_eq(page_one.has_more, true)
    assert_eq(page_one.documents.length(), 2)
    assert_eq(page_one.documents[0].id, "kb-a")
    assert_eq(page_one.documents[1].id, "kb-b")

    let agent_options = match
      @shared.validate_knowledge_list_options(Some(2), Some(1), Some("agent")) {
      Ok(options) => options
      Err(error) => abort("options failed: \{error.message}")
    }
    let agent_page = match list_knowledge_page(dir, agent_options) {
      Ok(page) => page
      Err(error) => abort("agent page failed: \{error.message}")
    }
    assert_eq(agent_page.total, 2)
    assert_eq(agent_page.documents.length(), 1)
    assert_eq(agent_page.documents[0].id, "kb-c")
    assert_eq(agent_page.has_more, false)

    let deleted = match delete_knowledge_document(dir, "kb-a") {
      Ok(document) => document
      Err(error) => abort("delete failed: \{error.message}")
    }
    assert_eq(deleted.id, "kb-a")
    let exists_after = @fs.exists(knowledge_file_path(dir, "kb-a")) catch {
      _ => true
    }
    assert_true(!exists_after)
    let listed = match list_knowledge_documents(dir) {
      Ok(documents) => documents
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(listed.length(), 2)
    let searched = match search_knowledge(dir, "alpha", 5) {
      Ok(result) => result
      Err(error) => abort("search failed: \{error.message}")
    }
    assert_eq(searched.total_documents, 2)
    assert_eq(searched.hits.length(), 0)
    match delete_knowledge_document(dir, "kb-a") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::NotFound)
      Ok(_) => abort("expected repeated delete not found")
    }
    match delete_knowledge_document(dir, "../escape") {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => abort("expected invalid delete id validation")
    }
  })
}

///|
async test "knowledge batch delete reports missing ids and stats stay consistent" {
  with_knowledge_temp_dir(async fn(dir) {
    let requests : Array[@shared.KnowledgeIngestRequest] = [
      {
        id: Some("kb-a"),
        title: "Alpha",
        source: None,
        tags: Some(["agent", "rag"]),
        content: "alpha batch content",
      },
      {
        id: Some("kb-b"),
        title: "Beta",
        source: None,
        tags: Some(["ops"]),
        content: "beta batch content",
      },
      {
        id: Some("kb-c"),
        title: "Gamma",
        source: None,
        tags: Some(["agent"]),
        content: "gamma batch content",
      },
    ]
    for request in requests {
      match ingest_knowledge_document(dir, request, 10L) {
        Ok(_) => ()
        Err(error) => abort("ingest failed: \{error.message}")
      }
    }
    let stats = match get_knowledge_stats(dir) {
      Ok(stats) => stats
      Err(error) => abort("stats failed: \{error.message}")
    }
    assert_eq(stats.document_count, 3)
    assert_eq(stats.chunk_count, 3)
    assert_eq(stats.tag_count, 3)
    assert_eq(stats.tags.length(), 3)
    assert_eq(stats.tags[0].tag, "agent")
    assert_eq(stats.tags[0].document_count, 2)
    assert_eq(stats.tags[1].tag, "ops")
    assert_eq(stats.tags[1].document_count, 1)
    assert_eq(stats.tags[2].tag, "rag")
    assert_eq(stats.tags[2].document_count, 1)

    let result = match
      batch_delete_knowledge_documents(dir, ["kb-b", "kb-missing", "kb-a"]) {
      Ok(result) => result
      Err(error) => abort("batch delete failed: \{error.message}")
    }
    assert_eq(result.deleted_count, 2)
    assert_eq(result.missing_count, 1)
    assert_eq(result.missing_ids, ["kb-missing"])
    assert_eq(result.deleted_documents.length(), 2)
    assert_eq(result.deleted_documents[0].id, "kb-b")
    assert_eq(result.deleted_documents[1].id, "kb-a")
    let listed = match list_knowledge_documents(dir) {
      Ok(documents) => documents
      Err(error) => abort("list failed: \{error.message}")
    }
    assert_eq(listed.length(), 1)
    assert_eq(listed[0].id, "kb-c")
    let after_stats = match get_knowledge_stats(dir) {
      Ok(stats) => stats
      Err(error) => abort("stats after failed: \{error.message}")
    }
    assert_eq(after_stats.document_count, 1)
    assert_eq(after_stats.chunk_count, 1)
    assert_eq(after_stats.tag_count, 1)
    assert_eq(after_stats.tags[0].tag, "agent")
    assert_eq(after_stats.tags[0].document_count, 1)
    let repeated = match batch_delete_knowledge_documents(dir, ["kb-a"]) {
      Ok(result) => result
      Err(error) => abort("repeated batch delete failed: \{error.message}")
    }
    assert_eq(repeated.deleted_count, 0)
    assert_eq(repeated.missing_count, 1)
    assert_eq(repeated.missing_ids, ["kb-a"])

    let invalid_batches : Array[Array[String]] = [
      [],
      ["kb-c", "kb-c"],
      ["../escape"],
    ]
    for ids in invalid_batches {
      match batch_delete_knowledge_documents(dir, ids) {
        Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
        Ok(_) => abort("expected batch delete validation error")
      }
    }
  })
}
