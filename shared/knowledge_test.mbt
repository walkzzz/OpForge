///|
test "knowledge chunking respects paragraphs and hard-slices long lines" {
  assert_eq(@shared.split_knowledge_chunks(""), [])
  assert_eq(
    @shared.split_knowledge_chunks("alpha\n\nbeta\ngamma", max_chars=20),
    ["alpha", "beta\ngamma"],
  )
  assert_eq(@shared.split_knowledge_chunks("abcdefghij", max_chars=4), [
    "abcd", "efgh", "ij",
  ])
  let long = "one two three four five six seven eight"
  let chunks = @shared.split_knowledge_chunks(long, max_chars=12)
  for chunk in chunks {
    assert_true(chunk.length() <= 12)
  }
  assert_true(chunks.length() >= 3)
}

///|
test "knowledge tokenization handles ascii words and cjk ngrams" {
  assert_eq(@shared.tokenize_knowledge_text("Hello, WORLD! 42"), [
    "hello", "world", "42",
  ])
  let tokens = @shared.tokenize_knowledge_text("知识库")
  assert_true(tokens.contains("知"))
  assert_true(tokens.contains("识"))
  assert_true(tokens.contains("知识"))
  assert_true(tokens.contains("识库"))
}

///|
test "knowledge document validation and chunk count" {
  let request : @shared.KnowledgeIngestRequest = {
    id: None,
    title: "  OpForge Guide  ",
    source: Some(" docs/agent.md "),
    tags: Some(["mcp", " RAG "]),
    content: "First paragraph.\n\nSecond paragraph.",
  }
  let document = match
    @shared.build_knowledge_document(request, "guide-1", 100L, 200L) {
    Ok(document) => document
    Err(error) => abort("expected valid document: \{error.message}")
  }
  assert_eq(document.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(document.id, "guide-1")
  assert_eq(document.title, "OpForge Guide")
  assert_eq(document.source, "docs/agent.md")
  assert_eq(document.tags, ["mcp", "RAG"])
  assert_eq(document.chunk_count, 2)
  assert_eq(document.created_at_ms, 100L)
  assert_eq(document.updated_at_ms, 200L)

  let invalid_ids = ["", ".hidden", "a..b", "bad id", "bad/id"]
  for id in invalid_ids {
    let result = @shared.build_knowledge_document(request, id, 0L, 0L)
    assert_true(result is Err(_))
  }
  let bad_title : @shared.KnowledgeIngestRequest = { ..request, title: "   ", }
  assert_true(
    @shared.build_knowledge_document(bad_title, "guide-1", 0L, 0L) is Err(_),
  )
  let bad_content : @shared.KnowledgeIngestRequest = {
    ..request,
    content: "  ",
  }
  assert_true(
    @shared.build_knowledge_document(bad_content, "guide-1", 0L, 0L) is Err(_),
  )
  let too_many_tags : Array[String] = []
  for index = 0; index < 21; index = index + 1 {
    too_many_tags.push("tag-\{index}")
  }
  let bad_tags : @shared.KnowledgeIngestRequest = {
    ..request,
    tags: Some(too_many_tags),
  }
  assert_true(
    @shared.build_knowledge_document(bad_tags, "guide-1", 0L, 0L) is Err(_),
  )
  let empty_tag : @shared.KnowledgeIngestRequest = {
    ..request,
    tags: Some(["ok", "  "]),
  }
  assert_true(
    @shared.build_knowledge_document(empty_tag, "guide-1", 0L, 0L) is Err(_),
  )
}

///|
test "knowledge ingest request decodes missing optional fields" {
  let parsed : @shared.KnowledgeIngestRequest = @json.from_json(
    @json.parse("{\"title\":\"Guide\",\"content\":\"Body text\"}"),
  )
  assert_eq(parsed.id, None)
  assert_eq(parsed.source, None)
  assert_eq(parsed.tags, None)
  let document = match
    @shared.build_knowledge_document(parsed, "guide-2", 0L, 0L) {
    Ok(document) => document
    Err(error) => abort("decode build failed: \{error.message}")
  }
  assert_eq(document.schema_version, "1.0")
  let roundtrip : @shared.KnowledgeDocument = @json.from_json(
    @json.parse(document.to_json().stringify()),
  )
  assert_eq(roundtrip, document)
}

///|
test "knowledge search ranks title boost and returns citation snippets" {
  let make = fn(
    id : String,
    title : String,
    tags : Array[String],
    content : String,
  ) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        {
          id: None,
          title,
          source: Some("knowledge/test.md"),
          tags: Some(tags),
          content,
        },
        id,
        0L,
        0L,
      ) {
      Ok(document) => document
      Err(error) => abort("build failed: \{error.message}")
    }
  }
  let documents = [
    make(
      "doc-body",
      "Other",
      [],
      "Knowledge retrieval uses local lexical scoring with citations.",
    ),
    make(
      "doc-title",
      "Knowledge",
      [],
      "General overview without the body keyword.",
    ),
    make("doc-tag", "Tagged", ["knowledge"], "Tag-only match explains boosts."),
  ]
  let result = @shared.search_knowledge_documents(documents, "knowledge", 5)
  assert_eq(result.total_documents, 3)
  assert_true(result.hits.length() >= 3)
  assert_eq(result.hits[0].document_id, "doc-title")
  assert_eq(result.hits[0].title, "Knowledge")
  assert_eq(result.hits[0].source, "knowledge/test.md")
  assert_true(result.hits[0].snippet.contains("General overview"))
  assert_eq(result.total_chunks, 3)
  let limited = @shared.search_knowledge_documents(documents, "knowledge", 1)
  assert_eq(limited.hits.length(), 1)
  let empty = @shared.search_knowledge_documents(documents, "   ", 5)
  assert_eq(empty.hits.length(), 0)
  assert_eq(empty.total_documents, 3)
}

///|
test "knowledge search supports chinese queries and deterministic ordering" {
  let documents = [
    match
      @shared.build_knowledge_document(
        {
          id: None,
          title: "知识库说明",
          source: None,
          tags: Some(["rag"]),
          content: "OpForge 提供本地知识库与 RAG 检索能力。",
        },
        "doc-zh",
        0L,
        0L,
      ) {
      Ok(document) => document
      Err(error) => abort("build failed: \{error.message}")
    },
  ]
  let result = @shared.search_knowledge_documents(
    documents, "知识库检索", 5,
  )
  assert_eq(result.hits.length(), 1)
  assert_eq(result.hits[0].document_id, "doc-zh")
  assert_true(result.hits[0].snippet.contains("知识库"))
  let again = @shared.search_knowledge_documents(
    documents, "知识库检索", 5,
  )
  assert_eq(result, again)
}

///|
test "knowledge validation chunking snippet and limit boundaries" {
  let long_source = StringBuilder()
  for index = 0; index < 501; index = index + 1 {
    long_source.write_string("a")
  }
  let base : @shared.KnowledgeIngestRequest = {
    id: Some("edge-doc"),
    title: "Edge",
    source: Some(long_source.to_string()),
    tags: None,
    content: "body",
  }
  assert_true(
    @shared.build_knowledge_document(base, "edge-doc", 0L, 0L) is Err(_),
  )
  let long_title = StringBuilder()
  for index = 0; index < 201; index = index + 1 {
    long_title.write_string("t")
  }
  let title_request : @shared.KnowledgeIngestRequest = {
    ..base,
    title: long_title.to_string(),
    source: None,
  }
  assert_true(
    @shared.build_knowledge_document(title_request, "edge-doc", 0L, 0L)
    is Err(_),
  )
  let huge_content = StringBuilder()
  for index = 0; index < 200001; index = index + 1 {
    huge_content.write_string("x")
  }
  let huge_request : @shared.KnowledgeIngestRequest = {
    ..base,
    source: None,
    content: huge_content.to_string(),
  }
  assert_true(
    @shared.build_knowledge_document(huge_request, "edge-doc", 0L, 0L) is Err(_),
  )
  let long_content = StringBuilder()
  for index = 0; index < 30; index = index + 1 {
    long_content.write_string("knowledge ")
  }
  let long_request : @shared.KnowledgeIngestRequest = {
    ..base,
    source: None,
    content: long_content.to_string(),
  }
  let document = match
    @shared.build_knowledge_document(long_request, "edge-doc", 0L, 0L) {
    Ok(document) => document
    Err(error) => abort("expected long content document: \{error.message}")
  }
  assert_eq(@shared.split_knowledge_chunks("abc", max_chars=0), ["abc"])
  assert_eq(@shared.split_knowledge_chunks("aaaa\nbbbb", max_chars=6), [
    "aaaa", "bbbb",
  ])
  assert_eq(@shared.tokenize_knowledge_text("abc知识"), [
    "abc", "知", "识", "知识",
  ])
  let docs = [document]
  let default_limited = @shared.search_knowledge_documents(docs, "knowledge", 0)
  assert_eq(default_limited.hits.length(), 1)
  assert_true(default_limited.hits[0].snippet.has_suffix("..."))
  assert_true(default_limited.hits[0].snippet.length() <= 243)
  let clamped = @shared.search_knowledge_documents(docs, "knowledge", 999)
  assert_eq(clamped.hits.length(), 1)
  let over_limit = @shared.search_knowledge_documents(docs, "knowledge", 1)
  assert_eq(over_limit.hits.length(), 1)
}

///|
test "knowledge ordering covers identical and prefix id tie breaks" {
  let make = fn(id : String, content : String) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        { id: None, title: "Tie", source: None, tags: None, content, },
        id,
        0L,
        0L,
      ) {
      Ok(document) => document
      Err(error) => abort("build tie doc failed: \{error.message}")
    }
  }
  let documents = [
    make("doc-a", "needle one"),
    make("doc-b", "needle two"),
    make("doc", "needle base"),
    make("doc", "needle duplicate"),
    make("chunked", "needle first\n\nneedle second"),
  ]
  let result = @shared.search_knowledge_documents(documents, "needle", 20)
  assert_eq(result.hits.length(), 6)
  assert_eq(result.hits[0].document_id, "chunked")
  assert_eq(result.hits[0].chunk_index, 0)
  assert_eq(result.hits[1].document_id, "chunked")
  assert_eq(result.hits[1].chunk_index, 1)
  assert_eq(result.hits[2].document_id, "doc")
  assert_eq(result.hits[3].document_id, "doc")
  assert_eq(result.hits[4].document_id, "doc-a")
  assert_eq(result.hits[5].document_id, "doc-b")
}

///|
test "knowledge list options validate pagination and tag" {
  match @shared.validate_knowledge_list_options(None, None, None) {
    Ok(options) => {
      assert_eq(options.page, 1)
      assert_eq(options.page_size, @shared.DEFAULT_KNOWLEDGE_PAGE_SIZE)
      assert_eq(options.tag, None)
    }
    Err(_) => assert_true(false)
  }
  match
    @shared.validate_knowledge_list_options(Some(3), Some(7), Some(" agent ")) {
    Ok(options) => {
      assert_eq(options.page, 3)
      assert_eq(options.page_size, 7)
      assert_eq(options.tag, Some("agent"))
    }
    Err(_) => assert_true(false)
  }
  let bad_inputs : Array[(Int32?, Int32?, String?)] = [
    (Some(0), None, None),
    (Some(100001), None, None),
    (None, Some(0), None),
    (None, Some(101), None),
    (None, None, Some("   ")),
    (None, None, Some("x".repeat(65))),
  ]
  for input in bad_inputs {
    match @shared.validate_knowledge_list_options(input.0, input.1, input.2) {
      Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
      Ok(_) => assert_true(false)
    }
  }
}

///|
test "knowledge pagination filters tags and slices deterministically" {
  let make = fn(
    id : String,
    tags : Array[String],
  ) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        {
          id: None,
          title: "Page",
          source: None,
          tags: Some(tags),
          content: "page content",
        },
        id,
        0L,
        0L,
      ) {
      Ok(document) => document
      Err(error) => abort("build page doc failed: \{error.message}")
    }
  }
  let documents = [
    make("kb-1", ["agent", "rag"]),
    make("kb-2", ["ops"]),
    make("kb-3", ["agent"]),
    make("kb-4", ["agent"]),
    make("kb-5", ["ops"]),
  ]
  let filtered = match
    @shared.validate_knowledge_list_options(Some(2), Some(2), Some("agent")) {
    Ok(options) => options
    Err(_) => abort("expected valid options")
  }
  let page = @shared.paginate_knowledge_documents(documents, filtered)
  assert_eq(page.total, 3)
  assert_eq(page.page, 2)
  assert_eq(page.page_size, 2)
  assert_eq(page.has_more, false)
  assert_eq(page.documents.length(), 1)
  assert_eq(page.documents[0].id, "kb-4")
  let all = match @shared.validate_knowledge_list_options(Some(1), None, None) {
    Ok(options) => options
    Err(_) => abort("expected default page")
  }
  let first = @shared.paginate_knowledge_documents(documents, all)
  assert_eq(first.total, 5)
  assert_eq(first.documents.length(), 5)
  assert_eq(first.has_more, false)
  let beyond = match
    @shared.validate_knowledge_list_options(Some(9), Some(2), Some("agent")) {
    Ok(options) => options
    Err(_) => abort("expected valid options")
  }
  let empty = @shared.paginate_knowledge_documents(documents, beyond)
  assert_eq(empty.total, 3)
  assert_eq(empty.documents.length(), 0)
  assert_eq(empty.has_more, false)
  let roundtrip : @shared.KnowledgeListPage = @json.from_json(
    @json.parse(page.to_json().stringify()),
  )
  assert_eq(roundtrip, page)
}

///|
test "knowledge pagination handles 25 tagged documents across pages" {
  let documents : Array[@shared.KnowledgeDocument] = []
  for index in 1..<=25 {
    let id = "kb-\{index}"
    let tags = if index % 2 == 1 { ["agent"] } else { ["ops"] }
    match
      @shared.build_knowledge_document(
        {
          id: None,
          title: "Tagged",
          source: None,
          tags: Some(tags),
          content: "tagged page content",
        },
        id,
        0L,
        0L,
      ) {
      Ok(document) => documents.push(document)
      Err(error) => abort("build 25 doc failed: \{error.message}")
    }
  }
  let page1_options = match
    @shared.validate_knowledge_list_options(Some(1), Some(10), Some("agent")) {
    Ok(options) => options
    Err(_) => abort("expected valid page1 options")
  }
  let page1 = @shared.paginate_knowledge_documents(documents, page1_options)
  assert_eq(page1.total, 13)
  assert_eq(page1.page, 1)
  assert_eq(page1.page_size, 10)
  assert_eq(page1.has_more, true)
  assert_eq(page1.documents.length(), 10)
  assert_eq(page1.documents[0].id, "kb-1")
  assert_eq(page1.documents[9].id, "kb-19")
  let page2_options = match
    @shared.validate_knowledge_list_options(Some(2), Some(10), Some("agent")) {
    Ok(options) => options
    Err(_) => abort("expected valid page2 options")
  }
  let page2 = @shared.paginate_knowledge_documents(documents, page2_options)
  assert_eq(page2.total, 13)
  assert_eq(page2.page, 2)
  assert_eq(page2.page_size, 10)
  assert_eq(page2.has_more, false)
  assert_eq(page2.documents.length(), 3)
  assert_eq(page2.documents[0].id, "kb-21")
  assert_eq(page2.documents[1].id, "kb-23")
  assert_eq(page2.documents[2].id, "kb-25")
}

///|
test "knowledge batch delete validates ids and roundtrips" {
  let valid = match
    @shared.validate_knowledge_batch_delete_ids(["kb-1", "kb-2"]) {
    Ok(ids) => ids
    Err(_) => abort("expected valid batch ids")
  }
  assert_eq(valid, ["kb-1", "kb-2"])
  let too_many : Array[String] = []
  let mut index = 0
  while index <= 100 {
    too_many.push("kb-\{index}")
    index = index + 1
  }
  assert_true(@shared.validate_knowledge_batch_delete_ids([]) is Err(_))
  assert_true(@shared.validate_knowledge_batch_delete_ids(too_many) is Err(_))
  assert_true(
    @shared.validate_knowledge_batch_delete_ids(["kb-1", "kb-1"]) is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_batch_delete_ids(["../escape"]) is Err(_),
  )
  assert_true(@shared.validate_knowledge_batch_delete_ids([" kb-1 "]) is Err(_))
  let request : @shared.KnowledgeBatchDeleteRequest = { ids: ["kb-1"], }
  let request_roundtrip : @shared.KnowledgeBatchDeleteRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(request_roundtrip, request)
  let result : @shared.KnowledgeBatchDeleteResult = {
    deleted_documents: [],
    missing_ids: ["kb-2"],
    deleted_count: 0,
    missing_count: 1,
  }
  let result_roundtrip : @shared.KnowledgeBatchDeleteResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(result_roundtrip, result)
}

///|
test "knowledge stats summarize documents tags and chunks" {
  let build = fn(
    id : String,
    tags : Array[String],
    content : String,
  ) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        { id: None, title: "Stats", source: None, tags: Some(tags), content, },
        id,
        0L,
        0L,
      ) {
      Ok(document) => document
      Err(error) => abort("build stats doc failed: \{error.message}")
    }
  }
  let documents = [
    build("kb-1", ["rag", "agent", "rag"], "statistics content"),
    build("kb-2", ["agent", "ops"], "statistics content"),
    build("kb-3", ["agent"], "first chunk\n\nsecond chunk"),
  ]
  let stats = @shared.summarize_knowledge_documents(documents)
  assert_eq(stats.document_count, 3)
  assert_eq(
    stats.chunk_count,
    documents[0].chunk_count +
    documents[1].chunk_count +
    documents[2].chunk_count,
  )
  assert_eq(stats.tag_count, 3)
  assert_eq(stats.tags.length(), 3)
  assert_eq(stats.tags[0].tag, "agent")
  assert_eq(stats.tags[0].document_count, 3)
  assert_eq(stats.tags[1].tag, "ops")
  assert_eq(stats.tags[1].document_count, 1)
  assert_eq(stats.tags[2].tag, "rag")
  assert_eq(stats.tags[2].document_count, 1)
  let roundtrip : @shared.KnowledgeStats = @json.from_json(
    @json.parse(stats.to_json().stringify()),
  )
  assert_eq(roundtrip, stats)
  let empty = @shared.summarize_knowledge_documents([])
  assert_eq(empty.document_count, 0)
  assert_eq(empty.chunk_count, 0)
  assert_eq(empty.tag_count, 0)
  assert_eq(empty.tags.length(), 0)
}

///|
test "knowledge export bundle filters tags and validates options" {
  let make = fn(
    id : String,
    tags : Array[String],
  ) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        {
          id: None,
          title: "Export",
          source: Some("docs/export.md"),
          tags: Some(tags),
          content: "export bundle content",
        },
        id,
        10L,
        20L,
      ) {
      Ok(document) => document
      Err(error) => abort("build export doc failed: \{error.message}")
    }
  }
  let documents = [
    make("kb-1", ["agent", "ops"]),
    make("kb-2", ["ops"]),
    make("kb-3", ["agent"]),
  ]
  let all = match @shared.build_knowledge_export_bundle(documents, None) {
    Ok(bundle) => bundle
    Err(error) => abort("export all failed: \{error.message}")
  }
  assert_eq(all.bundle_version, @shared.KNOWLEDGE_BUNDLE_VERSION)
  assert_eq(all.document_count, 3)
  assert_eq(all.documents.length(), 3)
  assert_eq(all.documents[0].id, "kb-1")
  assert_eq(all.documents[2].id, "kb-3")
  let filtered = match
    @shared.build_knowledge_export_bundle(documents, Some(" agent ")) {
    Ok(bundle) => bundle
    Err(error) => abort("export tag failed: \{error.message}")
  }
  assert_eq(filtered.document_count, 2)
  assert_eq(filtered.documents[0].id, "kb-1")
  assert_eq(filtered.documents[1].id, "kb-3")
  let empty = match
    @shared.build_knowledge_export_bundle(documents, Some("missing")) {
    Ok(bundle) => bundle
    Err(error) => abort("export empty tag failed: \{error.message}")
  }
  assert_eq(empty.document_count, 0)
  assert_eq(empty.documents.length(), 0)
  let long_tag = "x".repeat(65)
  assert_true(
    @shared.build_knowledge_export_bundle(documents, Some(" ")) is Err(_),
  )
  assert_true(
    @shared.build_knowledge_export_bundle(documents, Some(long_tag)) is Err(_),
  )
  assert_eq(@shared.normalize_knowledge_tag_filter(None), Ok(None))
  let roundtrip : @shared.KnowledgeExportBundle = @json.from_json(
    @json.parse(all.to_json().stringify()),
  )
  assert_eq(roundtrip, all)
}

///|
test "knowledge import bundle validates documents and roundtrips" {
  let base = fn(id : String, content : String) -> @shared.KnowledgeDocument {
    match
      @shared.build_knowledge_document(
        {
          id: Some(id),
          title: "Import",
          source: Some("memory"),
          tags: Some(["agent", "rag"]),
          content,
        },
        id,
        10L,
        20L,
      ) {
      Ok(document) => document
      Err(error) => abort("build import doc failed: \{error.message}")
    }
  }
  let first = base("kb-a", "first import content")
  let second = base("kb-b", "first chunk\n\nsecond chunk")
  let good : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 2,
    documents: [first, second],
  }
  let normalized = match @shared.validate_knowledge_import_bundle(good) {
    Ok(documents) => documents
    Err(error) => abort("valid import bundle failed: \{error.message}")
  }
  assert_eq(normalized.length(), 2)
  assert_eq(normalized[0], first)
  assert_eq(normalized[1], second)
  let wrong_version : @shared.KnowledgeExportBundle = {
    ..good,
    bundle_version: "2.0",
  }
  assert_true(@shared.validate_knowledge_import_bundle(wrong_version) is Err(_))
  let wrong_count : @shared.KnowledgeExportBundle = {
    ..good,
    document_count: 3,
  }
  assert_true(@shared.validate_knowledge_import_bundle(wrong_count) is Err(_))
  let empty : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 0,
    documents: [],
  }
  assert_true(@shared.validate_knowledge_import_bundle(empty) is Err(_))
  let duplicated : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 2,
    documents: [first, first],
  }
  assert_true(@shared.validate_knowledge_import_bundle(duplicated) is Err(_))
  let too_many_docs : Array[@shared.KnowledgeDocument] = []
  let mut index = 0
  while index <= 100 {
    too_many_docs.push(base("kb-\{index}", "import limit content"))
    index = index + 1
  }
  let too_many : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: too_many_docs.length(),
    documents: too_many_docs,
  }
  assert_true(@shared.validate_knowledge_import_bundle(too_many) is Err(_))
  let bad_schema : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, schema_version: "2.0", }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_schema) is Err(_))
  let bad_id : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, id: "../escape", }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_id) is Err(_))
  let bad_title : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, title: "   ", }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_title) is Err(_))
  let bad_tags : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, tags: [" "], }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_tags) is Err(_))
  let bad_chunks : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..second, chunk_count: 1, }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_chunks) is Err(_))
  let bad_created : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, created_at_ms: -1L, }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_created) is Err(_))
  let bad_updated : @shared.KnowledgeExportBundle = {
    bundle_version: @shared.KNOWLEDGE_BUNDLE_VERSION,
    document_count: 1,
    documents: [{ ..first, updated_at_ms: 5L, }],
  }
  assert_true(@shared.validate_knowledge_import_bundle(bad_updated) is Err(_))
  let request : @shared.KnowledgeImportRequest = {
    bundle: good,
    overwrite: Some(true),
  }
  let request_roundtrip : @shared.KnowledgeImportRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(request_roundtrip, request)
  let result : @shared.KnowledgeImportResult = {
    imported_documents: [first],
    skipped_existing_ids: ["kb-b"],
    imported_count: 1,
    skipped_count: 1,
  }
  let result_roundtrip : @shared.KnowledgeImportResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(result_roundtrip, result)
}

///|
test "knowledge purge request validates tag and confirmation" {
  let preview : @shared.KnowledgePurgeRequest = {
    tag: Some(" ops "),
    dry_run: Some(true),
    confirm: None,
  }
  let options = match @shared.validate_knowledge_purge_request(preview) {
    Ok(value) => value
    Err(_) => {
      assert_true(false)
      { tag: None, dry_run: false, }
    }
  }
  assert_eq(options.tag, Some("ops"))
  assert_eq(options.dry_run, true)
  let confirmed : @shared.KnowledgePurgeRequest = {
    tag: None,
    dry_run: Some(false),
    confirm: Some(true),
  }
  let confirmed_options = match
    @shared.validate_knowledge_purge_request(confirmed) {
    Ok(value) => value
    Err(_) => {
      assert_true(false)
      { tag: None, dry_run: false, }
    }
  }
  assert_eq(confirmed_options.tag, None)
  assert_eq(confirmed_options.dry_run, false)
  let default_request : @shared.KnowledgePurgeRequest = {
    tag: None,
    dry_run: None,
    confirm: None,
  }
  match @shared.validate_knowledge_purge_request(default_request) {
    Ok(_) => abort("unconfirmed purge must fail")
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
  }
  let rejected : @shared.KnowledgePurgeRequest = {
    tag: None,
    dry_run: Some(false),
    confirm: Some(false),
  }
  match @shared.validate_knowledge_purge_request(rejected) {
    Ok(_) => abort("confirm=false purge must fail")
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
  }
  let empty_tag : @shared.KnowledgePurgeRequest = {
    tag: Some("   "),
    dry_run: Some(true),
    confirm: None,
  }
  match @shared.validate_knowledge_purge_request(empty_tag) {
    Ok(_) => abort("blank purge tag must fail")
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
  }
  let long_tag : @shared.KnowledgePurgeRequest = {
    tag: Some("a".repeat(65)),
    dry_run: Some(true),
    confirm: None,
  }
  match @shared.validate_knowledge_purge_request(long_tag) {
    Ok(_) => abort("overlong purge tag must fail")
    Err(error) => assert_eq(error.code, @shared.ErrorCode::ValidationError)
  }
  let preview_roundtrip : @shared.KnowledgePurgeRequest = @json.from_json(
    @json.parse(preview.to_json().stringify()),
  )
  assert_eq(preview_roundtrip, preview)
  let result : @shared.KnowledgePurgeResult = {
    dry_run: false,
    tag: Some("ops"),
    matched_ids: ["kb-a", "kb-b"],
    deleted_ids: ["kb-a", "kb-b"],
    deleted_count: 2,
    skipped_corrupt_count: 1,
  }
  let result_roundtrip : @shared.KnowledgePurgeResult = @json.from_json(
    @json.parse(result.to_json().stringify()),
  )
  assert_eq(result_roundtrip, result)
}
