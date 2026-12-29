///|
fn backend_workflow_operator() -> @shared.OperatorDescriptor {
  let base = @shared.OperatorDescriptor::new(
    "text.length", "Text Length", "1.0.0",
  )
  let text_param = @shared.ParamSpec::new(
    "text",
    @shared.ParamType::String,
    true,
    "Input text",
  )
  {
    ..base,
    category: "text",
    description: "Count characters in text",
    tags: ["text", "basic"],
    params: [text_param],
    status: @shared.OperatorStatus::Active,
  }
}

///|
async test "workflow and knowledge REST gateway end to end" {
  let dir = @fs.tmpdir(prefix="opforge-workflow-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  match @core.register_operator(store, backend_workflow_operator()) {
    Ok(_) => ()
    Err(error) => abort("register failed: \{error.message}")
  }
  with_api_server(store, async fn(base) {
    let (ingest_header, ingest_body) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-api\",\"title\":\"API Docs\",\"content\":\"character length counts characters\",\"tags\":[\"text\"]}",
    )
    assert_eq(ingest_header.code, 200)
    assert_true(ingest_body.text().contains("\"id\":\"kb-api\""))
    let (ingest_two_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-api-2\",\"title\":\"Agent Notes\",\"content\":\"agent lifecycle alpha\",\"tags\":[\"text\",\"agent\"]}",
    )
    assert_eq(ingest_two_header.code, 200)
    let (ingest_three_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-api-3\",\"title\":\"Delete Me\",\"content\":\"deleted lifecycle marker\",\"tags\":[\"agent\"]}",
    )
    assert_eq(ingest_three_header.code, 200)
    let (list_header, list_body) = @http.get("\{base}/api/v1/knowledge")
    assert_eq(list_header.code, 200)
    assert_true(list_body.text().contains("kb-api"))
    let (get_header, get_body) = @http.get("\{base}/api/v1/knowledge/kb-api")
    assert_eq(get_header.code, 200)
    assert_true(get_body.text().contains("API Docs"))
    let (missing_header, missing_body) = @http.get(
      "\{base}/api/v1/knowledge/missing",
    )
    assert_eq(missing_header.code, 404)
    assert_true(missing_body.text().contains("NOT_FOUND"))
    let (search_header, search_body) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"character length\",\"limit\":2}",
    )
    assert_eq(search_header.code, 200)
    assert_true(search_body.text().contains("\"document_id\":\"kb-api\""))
    let (default_search_header, default_search_body) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"character length\"}",
    )
    assert_eq(default_search_header.code, 200)
    assert_true(default_search_body.text().contains("kb-api"))
    let (bad_json_header, _) = @http.post_text("\{base}/api/v1/knowledge", "{")
    assert_eq(bad_json_header.code, 400)
    let (bad_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{}",
    )
    assert_eq(bad_model_header.code, 400)
    let (bad_search_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"\"}",
    )
    assert_eq(bad_search_header.code, 400)
    let (bad_search_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{}",
    )
    assert_eq(bad_search_model_header.code, 400)
    let (answer_header, answer_body) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{\"question\":\"character length\",\"limit\":2}",
    )
    assert_eq(answer_header.code, 200)
    assert_true(answer_body.text().contains("\"provider\":"))
    assert_true(answer_body.text().contains("\"citations\":["))
    let (bad_answer_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{\"question\":\"   \"}",
    )
    assert_eq(bad_answer_header.code, 400)
    let (bad_answer_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/answer",
      "{}",
    )
    assert_eq(bad_answer_model_header.code, 400)
    let (hybrid_header, hybrid_body) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{\"query\":\"character length\",\"limit\":2,\"alpha\":0.3}",
    )
    assert_eq(hybrid_header.code, 200)
    assert_true(hybrid_body.text().contains("\"hits\":["))
    let (bad_hybrid_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{\"query\":\"character length\",\"alpha\":2.0}",
    )
    assert_eq(bad_hybrid_header.code, 400)
    let (bad_hybrid_model_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/hybrid-search",
      "{}",
    )
    assert_eq(bad_hybrid_model_header.code, 400)
    let (suggest_header, suggest_body) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"character length\",\"pipeline_id\":\"draft-api\",\"max_operators\":2,\"max_evidence\":3}",
    )
    assert_eq(suggest_header.code, 200)
    let parsed_suggest : @shared.ApiResponse[@shared.PipelineSuggestion] = @json.from_json(
      @json.parse(suggest_body.text()),
    )
    assert_eq(parsed_suggest.ok, true)
    match parsed_suggest.data {
      Some(suggestion) => {
        assert_eq(suggestion.pipeline.id, "draft-api")
        assert_eq(suggestion.selected_operators, ["text.length"])
        assert_true(suggestion.knowledge_evidence.length() >= 1)
      }
      None => abort("suggestion data missing")
    }
    let (bad_suggest_json_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{",
    )
    assert_eq(bad_suggest_json_header.code, 400)
    let (bad_suggest_model_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{}",
    )
    assert_eq(bad_suggest_model_header.code, 400)
    let (blank_target_header, _) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"   \"}",
    )
    assert_eq(blank_target_header.code, 400)
    let (unmatched_header, unmatched_body) = @http.post_text(
      "\{base}/api/v1/pipelines/suggest",
      "{\"target\":\"xyzzyquux\"}",
    )
    assert_eq(unmatched_header.code, 400)
    assert_true(unmatched_body.text().contains("no active operator"))
    let (suggest_get_header, _) = @http.get("\{base}/api/v1/pipelines/suggest")
    assert_eq(suggest_get_header.code, 405)
    let (search_get_header, _) = @http.get("\{base}/api/v1/knowledge/search")
    assert_eq(search_get_header.code, 405)
    let (answer_get_header, _) = @http.get("\{base}/api/v1/knowledge/answer")
    assert_eq(answer_get_header.code, 405)
    let (hybrid_get_header, _) = @http.get(
      "\{base}/api/v1/knowledge/hybrid-search",
    )
    assert_eq(hybrid_get_header.code, 405)
    let (page_header, page_body) = @http.get(
      "\{base}/api/v1/knowledge/page?page=1&page_size=2",
    )
    assert_eq(page_header.code, 200)
    let parsed_page : @shared.ApiResponse[@shared.KnowledgeListPage] = @json.from_json(
      @json.parse(page_body.text()),
    )
    match parsed_page.data {
      Some(page) => {
        assert_eq(page.total, 3)
        assert_eq(page.page, 1)
        assert_eq(page.page_size, 2)
        assert_eq(page.has_more, true)
        assert_eq(page.documents.length(), 2)
        assert_eq(page.documents[0].id, "kb-api")
        assert_eq(page.documents[1].id, "kb-api-2")
      }
      None => abort("expected knowledge page")
    }
    let (tag_header, tag_body) = @http.get(
      "\{base}/api/v1/knowledge/page?page=1&page_size=1&tag=agent",
    )
    assert_eq(tag_header.code, 200)
    let parsed_tag : @shared.ApiResponse[@shared.KnowledgeListPage] = @json.from_json(
      @json.parse(tag_body.text()),
    )
    match parsed_tag.data {
      Some(page) => {
        assert_eq(page.total, 2)
        assert_eq(page.has_more, true)
        assert_eq(page.documents.length(), 1)
        assert_eq(page.documents[0].id, "kb-api-2")
      }
      None => abort("expected tagged knowledge page")
    }
    let (bad_page_header, bad_page_body) = @http.get(
      "\{base}/api/v1/knowledge/page?page=0",
    )
    assert_eq(bad_page_header.code, 400)
    assert_true(bad_page_body.text().contains("VALIDATION_ERROR"))
    let (bad_page_size_header, _) = @http.get(
      "\{base}/api/v1/knowledge/page?page_size=101",
    )
    assert_eq(bad_page_size_header.code, 400)
    let (bad_page_int_header, _) = @http.get(
      "\{base}/api/v1/knowledge/page?page=abc",
    )
    assert_eq(bad_page_int_header.code, 400)
    let long_tag = "x".repeat(65)
    let long_url = "\{base}/api/v1/knowledge/page?tag=\{long_tag}"
    let (bad_tag_header, _) = @http.get(long_url)
    assert_eq(bad_tag_header.code, 400)
    let (page_post_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/page",
      "{}",
    )
    assert_eq(page_post_header.code, 405)
    let delete_url = "\{base}/api/v1/knowledge/kb-api-3"
    let (delete_header, delete_body) = @http.request_text(
      @http.RequestMethod::Delete,
      delete_url,
      "",
    )
    assert_eq(delete_header.code, 200)
    assert_true(delete_body.text().contains("\"id\":\"kb-api-3\""))
    let (get_deleted_header, _) = @http.get(delete_url)
    assert_eq(get_deleted_header.code, 404)
    let (delete_again_header, delete_again_body) = @http.request_text(
      @http.RequestMethod::Delete,
      delete_url,
      "",
    )
    assert_eq(delete_again_header.code, 404)
    assert_true(delete_again_body.text().contains("NOT_FOUND"))
    let (deleted_search_header, deleted_search_body) = @http.post_text(
      "\{base}/api/v1/knowledge/search",
      "{\"query\":\"deleted lifecycle marker\"}",
    )
    assert_eq(deleted_search_header.code, 200)
    assert_true(!deleted_search_body.text().contains("kb-api-3"))
    let (after_delete_page_header, after_delete_page_body) = @http.get(
      "\{base}/api/v1/knowledge/page?page=1&page_size=10",
    )
    assert_eq(after_delete_page_header.code, 200)
    assert_true(!after_delete_page_body.text().contains("kb-api-3"))
    let (stats_header, stats_body) = @http.get("\{base}/api/v1/knowledge/stats")
    assert_eq(stats_header.code, 200)
    let parsed_stats : @shared.ApiResponse[@shared.KnowledgeStats] = @json.from_json(
      @json.parse(stats_body.text()),
    )
    match parsed_stats.data {
      Some(stats) => {
        assert_eq(stats.document_count, 2)
        assert_eq(stats.chunk_count, 2)
        assert_eq(stats.tag_count, 2)
        assert_eq(stats.tags.length(), 2)
        assert_eq(stats.tags[0].tag, "agent")
        assert_eq(stats.tags[0].document_count, 1)
        assert_eq(stats.tags[1].tag, "text")
        assert_eq(stats.tags[1].document_count, 2)
      }
      None => abort("expected knowledge stats")
    }
    let (stats_post_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/stats",
      "{}",
    )
    assert_eq(stats_post_header.code, 405)
    let (batch_bad_json_header, batch_bad_json_body) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{",
    )
    assert_eq(batch_bad_json_header.code, 400)
    assert_true(batch_bad_json_body.text().contains("INVALID_JSON"))
    let (batch_bad_shape_header, batch_bad_shape_body) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{\"ids\":\"kb-api\"}",
    )
    assert_eq(batch_bad_shape_header.code, 400)
    assert_true(batch_bad_shape_body.text().contains("VALIDATION_ERROR"))
    let (batch_empty_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{\"ids\":[]}",
    )
    assert_eq(batch_empty_header.code, 400)
    let (batch_dup_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{\"ids\":[\"kb-api\",\"kb-api\"]}",
    )
    assert_eq(batch_dup_header.code, 400)
    let (batch_bad_id_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{\"ids\":[\" bad\"]}",
    )
    assert_eq(batch_bad_id_header.code, 400)
    let (batch_get_header, _) = @http.get(
      "\{base}/api/v1/knowledge/batch-delete",
    )
    assert_eq(batch_get_header.code, 405)
    let (batch_header, batch_body) = @http.post_text(
      "\{base}/api/v1/knowledge/batch-delete",
      "{\"ids\":[\"kb-api-2\",\"kb-missing\",\"kb-api\"]}",
    )
    assert_eq(batch_header.code, 200)
    let parsed_batch : @shared.ApiResponse[@shared.KnowledgeBatchDeleteResult] = @json.from_json(
      @json.parse(batch_body.text()),
    )
    match parsed_batch.data {
      Some(result) => {
        assert_eq(result.deleted_count, 2)
        assert_eq(result.missing_count, 1)
        assert_eq(result.deleted_documents.length(), 2)
        assert_eq(result.deleted_documents[0].id, "kb-api-2")
        assert_eq(result.deleted_documents[1].id, "kb-api")
        assert_eq(result.missing_ids, ["kb-missing"])
      }
      None => abort("expected knowledge batch delete result")
    }
    let (after_batch_stats_header, after_batch_stats_body) = @http.get(
      "\{base}/api/v1/knowledge/stats",
    )
    assert_eq(after_batch_stats_header.code, 200)
    let parsed_empty_stats : @shared.ApiResponse[@shared.KnowledgeStats] = @json.from_json(
      @json.parse(after_batch_stats_body.text()),
    )
    match parsed_empty_stats.data {
      Some(stats) => {
        assert_eq(stats.document_count, 0)
        assert_eq(stats.chunk_count, 0)
        assert_eq(stats.tag_count, 0)
        assert_eq(stats.tags.length(), 0)
      }
      None => abort("expected empty knowledge stats")
    }
    let (after_batch_get_header, _) = @http.get(
      "\{base}/api/v1/knowledge/kb-api",
    )
    assert_eq(after_batch_get_header.code, 404)
  })
}

///|
async test "knowledge export and import REST gateway roundtrip" {
  let dir = @fs.tmpdir(prefix="opforge-knowledge-export-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    let (ingest_one_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-export-1\",\"title\":\"Export One\",\"content\":\"portable export alpha\",\"tags\":[\"agent\",\"text\"]}",
    )
    assert_eq(ingest_one_header.code, 200)
    let (ingest_two_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-export-2\",\"title\":\"Export Two\",\"content\":\"portable export beta\",\"tags\":[\"text\"]}",
    )
    assert_eq(ingest_two_header.code, 200)
    let (export_header, export_body) = @http.get(
      "\{base}/api/v1/knowledge/export",
    )
    assert_eq(export_header.code, 200)
    let parsed_export : @shared.ApiResponse[@shared.KnowledgeExportBundle] = @json.from_json(
      @json.parse(export_body.text()),
    )
    let bundle = match parsed_export.data {
      Some(value) => value
      None => abort("expected knowledge export bundle")
    }
    assert_eq(bundle.bundle_version, @shared.KNOWLEDGE_BUNDLE_VERSION)
    assert_eq(bundle.document_count, 2)
    assert_eq(bundle.documents[0].id, "kb-export-1")
    assert_eq(bundle.documents[1].id, "kb-export-2")
    let (tag_header, tag_body) = @http.get(
      "\{base}/api/v1/knowledge/export?tag=agent",
    )
    assert_eq(tag_header.code, 200)
    let parsed_tag : @shared.ApiResponse[@shared.KnowledgeExportBundle] = @json.from_json(
      @json.parse(tag_body.text()),
    )
    match parsed_tag.data {
      Some(filtered) => {
        assert_eq(filtered.document_count, 1)
        assert_eq(filtered.documents[0].id, "kb-export-1")
      }
      None => abort("expected filtered export bundle")
    }
    let long_tag = "x".repeat(65)
    let long_url = "\{base}/api/v1/knowledge/export?tag=\{long_tag}"
    let (bad_tag_header, bad_tag_body) = @http.get(long_url)
    assert_eq(bad_tag_header.code, 400)
    assert_true(bad_tag_body.text().contains("VALIDATION_ERROR"))
    let (blank_tag_header, blank_tag_body) = @http.get(
      "\{base}/api/v1/knowledge/export?tag=",
    )
    assert_eq(blank_tag_header.code, 400)
    assert_true(blank_tag_body.text().contains("VALIDATION_ERROR"))
    let (export_post_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge/export",
      "{}",
    )
    assert_eq(export_post_header.code, 405)
    let (import_get_header, _) = @http.get("\{base}/api/v1/knowledge/import")
    assert_eq(import_get_header.code, 405)
    let (bad_json_header, bad_json_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      "{",
    )
    assert_eq(bad_json_header.code, 400)
    assert_true(bad_json_body.text().contains("INVALID_JSON"))
    let (bad_shape_header, bad_shape_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      "{}",
    )
    assert_eq(bad_shape_header.code, 400)
    assert_true(bad_shape_body.text().contains("VALIDATION_ERROR"))
    let wrong_version : @shared.KnowledgeExportBundle = {
      ..bundle,
      bundle_version: "2.0",
    }
    let wrong_request : @shared.KnowledgeImportRequest = {
      bundle: wrong_version,
      overwrite: None,
    }
    let (wrong_version_header, wrong_version_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      wrong_request.to_json().stringify(),
    )
    assert_eq(wrong_version_header.code, 400)
    assert_true(wrong_version_body.text().contains("VALIDATION_ERROR"))
    let repeat_request : @shared.KnowledgeImportRequest = {
      bundle,
      overwrite: None,
    }
    let (repeat_header, repeat_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      repeat_request.to_json().stringify(),
    )
    assert_eq(repeat_header.code, 200)
    let parsed_repeat : @shared.ApiResponse[@shared.KnowledgeImportResult] = @json.from_json(
      @json.parse(repeat_body.text()),
    )
    match parsed_repeat.data {
      Some(result) => {
        assert_eq(result.imported_count, 0)
        assert_eq(result.skipped_count, 2)
        assert_eq(result.skipped_existing_ids, ["kb-export-1", "kb-export-2"])
      }
      None => abort("expected repeat import result")
    }
    let (delete_header, _) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/knowledge/kb-export-1",
      "",
    )
    assert_eq(delete_header.code, 200)
    let (changed_header, _) = @http.post_text(
      "\{base}/api/v1/knowledge",
      "{\"id\":\"kb-export-2\",\"title\":\"Changed Export\",\"content\":\"changed content\",\"tags\":[\"changed\"]}",
    )
    assert_eq(changed_header.code, 200)
    let (skip_header, skip_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      repeat_request.to_json().stringify(),
    )
    assert_eq(skip_header.code, 200)
    let parsed_skip : @shared.ApiResponse[@shared.KnowledgeImportResult] = @json.from_json(
      @json.parse(skip_body.text()),
    )
    match parsed_skip.data {
      Some(result) => {
        assert_eq(result.imported_count, 1)
        assert_eq(result.skipped_count, 1)
        assert_eq(result.imported_documents[0].id, "kb-export-1")
        assert_eq(result.skipped_existing_ids, ["kb-export-2"])
      }
      None => abort("expected skip import result")
    }
    let (still_changed_header, still_changed_body) = @http.get(
      "\{base}/api/v1/knowledge/kb-export-2",
    )
    assert_eq(still_changed_header.code, 200)
    assert_true(still_changed_body.text().contains("Changed Export"))
    let overwrite_request : @shared.KnowledgeImportRequest = {
      bundle,
      overwrite: Some(true),
    }
    let (overwrite_header, overwrite_body) = @http.post_text(
      "\{base}/api/v1/knowledge/import",
      overwrite_request.to_json().stringify(),
    )
    assert_eq(overwrite_header.code, 200)
    let parsed_overwrite : @shared.ApiResponse[@shared.KnowledgeImportResult] = @json.from_json(
      @json.parse(overwrite_body.text()),
    )
    match parsed_overwrite.data {
      Some(result) => {
        assert_eq(result.imported_count, 2)
        assert_eq(result.skipped_count, 0)
        assert_eq(result.imported_documents[0].id, "kb-export-1")
        assert_eq(result.imported_documents[1].id, "kb-export-2")
      }
      None => abort("expected overwrite import result")
    }
    let (restored_header, restored_body) = @http.get(
      "\{base}/api/v1/knowledge/kb-export-2",
    )
    assert_eq(restored_header.code, 200)
    assert_true(restored_body.text().contains("Export Two"))
    let (stats_header, stats_body) = @http.get("\{base}/api/v1/knowledge/stats")
    assert_eq(stats_header.code, 200)
    let parsed_stats : @shared.ApiResponse[@shared.KnowledgeStats] = @json.from_json(
      @json.parse(stats_body.text()),
    )
    match parsed_stats.data {
      Some(stats) => {
        assert_eq(stats.document_count, 2)
        assert_eq(stats.chunk_count, 2)
        assert_eq(stats.tags.length(), 2)
        assert_eq(stats.tags[0].tag, "agent")
        assert_eq(stats.tags[0].document_count, 1)
        assert_eq(stats.tags[1].tag, "text")
        assert_eq(stats.tags[1].document_count, 2)
      }
      None => abort("expected stats after import")
    }
    let (deleted_get_header, _) = @http.get(
      "\{base}/api/v1/knowledge/kb-export-1",
    )
    assert_eq(deleted_get_header.code, 200)
  })
}

///|
async test "knowledge purge REST gateway previews and confirms deletion" {
  let dir = @fs.tmpdir(prefix="opforge-knowledge-purge-api-")
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  let store = @runtime.FileOperatorStore::empty(dir)
  with_api_server(store, async fn(base) {
    for
      payload in [
        "{\"id\":\"kb-p1\",\"title\":\"Purge One\",\"content\":\"purge alpha\",\"tags\":[\"ops\",\"keep\"]}",
        "{\"id\":\"kb-p2\",\"title\":\"Purge Two\",\"content\":\"purge beta\",\"tags\":[\"keep\"]}",
        "{\"id\":\"kb-p3\",\"title\":\"Purge Three\",\"content\":\"purge gamma\",\"tags\":[\"ops\"]}",
      ] {
      let (header, _) = @http.post_text("\{base}/api/v1/knowledge", payload)
      assert_eq(header.code, 200)
    }
    let preview_request : @shared.KnowledgePurgeRequest = {
      tag: Some(" ops "),
      dry_run: Some(true),
      confirm: None,
    }
    let (preview_header, preview_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      preview_request.to_json().stringify(),
    )
    assert_eq(preview_header.code, 200)
    let parsed_preview : @shared.ApiResponse[@shared.KnowledgePurgeResult] = @json.from_json(
      @json.parse(preview_body.text()),
    )
    match parsed_preview.data {
      Some(result) => {
        assert_eq(result.dry_run, true)
        assert_eq(result.tag, Some("ops"))
        assert_eq(result.matched_ids, ["kb-p1", "kb-p3"])
        assert_eq(result.deleted_ids.length(), 0)
        assert_eq(result.deleted_count, 0)
        assert_eq(result.skipped_corrupt_count, 0)
      }
      None => abort("expected purge preview result")
    }
    let (still_header, still_body) = @http.get("\{base}/api/v1/knowledge/kb-p1")
    assert_eq(still_header.code, 200)
    assert_true(still_body.text().contains("Purge One"))

    let unconfirmed_request : @shared.KnowledgePurgeRequest = {
      tag: Some("ops"),
      dry_run: None,
      confirm: None,
    }
    let (unconfirmed_header, unconfirmed_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      unconfirmed_request.to_json().stringify(),
    )
    assert_eq(unconfirmed_header.code, 400)
    assert_true(unconfirmed_body.text().contains("VALIDATION_ERROR"))
    let (false_confirm_header, false_confirm_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{\"tag\":\"ops\",\"confirm\":false}",
    )
    assert_eq(false_confirm_header.code, 400)
    assert_true(false_confirm_body.text().contains("VALIDATION_ERROR"))
    let (blank_header, blank_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{\"tag\":\" \",\"dry_run\":true}",
    )
    assert_eq(blank_header.code, 400)
    assert_true(blank_body.text().contains("VALIDATION_ERROR"))
    let (bad_shape_header, bad_shape_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{\"tag\":1,\"dry_run\":true}",
    )
    assert_eq(bad_shape_header.code, 400)
    assert_true(bad_shape_body.text().contains("VALIDATION_ERROR"))
    let (bad_json_header, bad_json_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{",
    )
    assert_eq(bad_json_header.code, 400)
    assert_true(bad_json_body.text().contains("INVALID_JSON"))
    let (get_header, _) = @http.get("\{base}/api/v1/knowledge/purge")
    assert_eq(get_header.code, 405)
    let (delete_header, _) = @http.request_text(
      @http.RequestMethod::Delete,
      "\{base}/api/v1/knowledge/purge",
      "",
    )
    assert_eq(delete_header.code, 405)
    let (still_after_reject_header, _) = @http.get(
      "\{base}/api/v1/knowledge/kb-p1",
    )
    assert_eq(still_after_reject_header.code, 200)

    let confirmed_request : @shared.KnowledgePurgeRequest = {
      tag: Some("ops"),
      dry_run: None,
      confirm: Some(true),
    }
    let (purge_header, purge_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      confirmed_request.to_json().stringify(),
    )
    assert_eq(purge_header.code, 200)
    let parsed_purge : @shared.ApiResponse[@shared.KnowledgePurgeResult] = @json.from_json(
      @json.parse(purge_body.text()),
    )
    match parsed_purge.data {
      Some(result) => {
        assert_eq(result.dry_run, false)
        assert_eq(result.tag, Some("ops"))
        assert_eq(result.matched_ids, ["kb-p1", "kb-p3"])
        assert_eq(result.deleted_ids, ["kb-p1", "kb-p3"])
        assert_eq(result.deleted_count, 2)
      }
      None => abort("expected purge result")
    }
    let (removed_header, _) = @http.get("\{base}/api/v1/knowledge/kb-p1")
    assert_eq(removed_header.code, 404)
    let (list_header, list_body) = @http.get("\{base}/api/v1/knowledge")
    assert_eq(list_header.code, 200)
    assert_true(list_body.text().contains("kb-p2"))
    assert_true(!list_body.text().contains("kb-p1"))
    let (stats_header, stats_body) = @http.get("\{base}/api/v1/knowledge/stats")
    assert_eq(stats_header.code, 200)
    assert_true(stats_body.text().contains("\"document_count\":1"))

    let (all_preview_header, all_preview_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{\"dry_run\":true}",
    )
    assert_eq(all_preview_header.code, 200)
    let parsed_all_preview : @shared.ApiResponse[@shared.KnowledgePurgeResult] = @json.from_json(
      @json.parse(all_preview_body.text()),
    )
    match parsed_all_preview.data {
      Some(result) => {
        assert_eq(result.dry_run, true)
        assert_eq(result.tag, None)
        assert_eq(result.matched_ids, ["kb-p2"])
        assert_eq(result.deleted_count, 0)
      }
      None => abort("expected all purge preview result")
    }
    let (all_purge_header, all_purge_body) = @http.post_text(
      "\{base}/api/v1/knowledge/purge",
      "{\"confirm\":true}",
    )
    assert_eq(all_purge_header.code, 200)
    assert_true(all_purge_body.text().contains("\"deleted_count\":1"))
    let (empty_header, empty_body) = @http.get("\{base}/api/v1/knowledge")
    assert_eq(empty_header.code, 200)
    assert_eq(empty_body.text(), "{\"ok\":true,\"data\":[]}")
  })
}
