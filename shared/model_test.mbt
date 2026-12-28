///|
test "knowledge model validates answer and hybrid requests" {
  let ok = @shared.validate_knowledge_answer_request({
    question: "  what is OpForge?  ",
    limit: None,
  })
  match ok {
    Ok((question, limit)) => {
      assert_eq(question, "what is OpForge?")
      assert_eq(limit, @shared.DEFAULT_KNOWLEDGE_ANSWER_LIMIT)
    }
    Err(_) => assert_true(false)
  }
  assert_true(
    @shared.validate_knowledge_answer_request({ question: "   ", limit: None, })
    is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_answer_request({
      question: "x".repeat(1001),
      limit: None,
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_answer_request({ question: "q", limit: Some(0), })
    is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_answer_request({
      question: "q",
      limit: Some(21),
    })
    is Err(_),
  )
  match
    @shared.validate_knowledge_hybrid_request({
      query: "  workflow  ",
      limit: Some(3),
      alpha: Some(0.25),
    }) {
    Ok((query, limit, alpha)) => {
      assert_eq(query, "workflow")
      assert_eq(limit, 3)
      assert_eq(alpha, 0.25)
    }
    Err(_) => assert_true(false)
  }
  assert_true(
    @shared.validate_knowledge_hybrid_request({
      query: "",
      limit: None,
      alpha: None,
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_hybrid_request({
      query: "q",
      limit: Some(0),
      alpha: None,
    })
    is Err(_),
  )
  assert_true(
    @shared.validate_knowledge_hybrid_request({
      query: "q",
      limit: None,
      alpha: Some(1.5),
    })
    is Err(_),
  )
}

///|
test "local embedding is deterministic and normalizes feature weights" {
  let a = @shared.embed_knowledge_text("configuration workflow")
  let b = @shared.embed_knowledge_text("configuration workflow")
  assert_eq(a, b)
  assert_eq(a.length(), 64)
  let similarity = @shared.knowledge_vector_similarity(a, b)
  assert_true(similarity > 0.99 && similarity <= 1.0001)
  assert_eq(
    @shared.knowledge_vector_similarity(a, @shared.embed_knowledge_text("?!")),
    0.0,
  )
  assert_eq(
    @shared.knowledge_vector_similarity(a, @shared.embed_knowledge_text("")),
    0.0,
  )
}

///|
test "hybrid retrieval recovers morphologically related chunks" {
  let documents : Array[@shared.KnowledgeDocument] = [
    {
      schema_version: @shared.SCHEMA_VERSION,
      id: "kb-config",
      title: "Deployment",
      source: "deploy.md",
      tags: [],
      content: "configure services before starting the gateway",
      chunk_count: 1,
      created_at_ms: 1L,
      updated_at_ms: 1L,
    },
    {
      schema_version: @shared.SCHEMA_VERSION,
      id: "kb-other",
      title: "Cooking",
      source: "cook.md",
      tags: [],
      content: "boil water and add noodles",
      chunk_count: 1,
      created_at_ms: 1L,
      updated_at_ms: 1L,
    },
  ]
  let lexical = @shared.search_knowledge_documents(
    documents, "configuration", 5,
  )
  assert_eq(lexical.hits.length(), 0)
  let hybrid = @shared.search_knowledge_documents_hybrid(
    documents, "configuration", 5, 0.5,
  )
  assert_true(hybrid.hits.length() >= 1)
  assert_eq(hybrid.hits[0].document_id, "kb-config")
  let lexical_only = @shared.search_knowledge_documents_hybrid(
    documents, "configuration", 5, 0.0,
  )
  assert_eq(lexical_only.hits.length(), 0)
}

///|
test "hybrid retrieval respects limit and ordering deterministically" {
  let documents : Array[@shared.KnowledgeDocument] = [
    {
      schema_version: @shared.SCHEMA_VERSION,
      id: "kb-a",
      title: "A",
      source: "",
      tags: [],
      content: "workflow gateway\n\nworkflow runner\n\nunrelated",
      chunk_count: 3,
      created_at_ms: 1L,
      updated_at_ms: 1L,
    },
    {
      schema_version: @shared.SCHEMA_VERSION,
      id: "kb-b",
      title: "B",
      source: "",
      tags: [],
      content: "workflow only once",
      chunk_count: 1,
      created_at_ms: 1L,
      updated_at_ms: 1L,
    },
  ]
  let first = @shared.search_knowledge_documents_hybrid(
    documents, "workflow", 2, 0.5,
  )
  let second = @shared.search_knowledge_documents_hybrid(
    documents, "workflow", 2, 0.5,
  )
  assert_eq(first, second)
  assert_eq(first.hits.length(), 2)
  assert_eq(first.total_documents, 2)
  assert_eq(first.total_chunks, 4)
  assert_true(first.hits[0].score >= first.hits[1].score)
  let lexical_only = @shared.search_knowledge_documents_hybrid(
    documents, "workflow", 2, 0.0,
  )
  let negative_alpha = @shared.search_knowledge_documents_hybrid(
    documents, "workflow", 2, -1.0,
  )
  assert_eq(negative_alpha, lexical_only)
}

///|
test "extractive answer and grounded context stay citation bound" {
  let hits : Array[@shared.KnowledgeSearchHit] = [
    {
      document_id: "kb-1",
      title: "Workflow",
      source: "workflow.md",
      chunk_index: 0,
      score: 3.0,
      snippet: "Suggest pipelines from targets.",
    },
    {
      document_id: "kb-2",
      title: "Gateway",
      source: "api.md",
      chunk_index: 1,
      score: 2.0,
      snippet: "Knowledge REST mirrors MCP tools.",
    },
    {
      document_id: "kb-3",
      title: "Extra",
      source: "extra.md",
      chunk_index: 0,
      score: 1.0,
      snippet: "Third hit is included in extractive answer.",
    },
    {
      document_id: "kb-4",
      title: "Fourth",
      source: "fourth.md",
      chunk_index: 0,
      score: 0.5,
      snippet: "Fourth hit is omitted from extractive answer.",
    },
  ]
  let answer = @shared.build_extractive_answer(hits)
  assert_true(answer.contains("[1] Workflow: Suggest pipelines"))
  assert_true(answer.contains("[2] Gateway:"))
  assert_true(answer.contains("[3] Extra:"))
  assert_true(!answer.contains("[4]"))
  let context = @shared.build_grounded_context(hits)
  assert_true(context.contains("document=kb-1"))
  assert_true(context.contains("source=api.md"))
  assert_true(context.contains("chunk=1"))
  assert_eq(
    @shared.build_extractive_answer([]),
    "No relevant knowledge found in the local knowledge base.",
  )
  let request : @shared.KnowledgeAnswerRequest = {
    question: "How?",
    limit: Some(2),
  }
  let parsed : @shared.KnowledgeAnswerRequest = @json.from_json(
    @json.parse(request.to_json().stringify()),
  )
  assert_eq(parsed, request)
}
