/**
 * OpForge Sprint 26 (v0.6.3) — Optional model adapter and hybrid retrieval.
 *
 * Scope:
 * - provider-agnostic grounded answer models, deterministic local hashed embedding,
 *   vector similarity, extractive answer and citation-bound context
 * - explicit env-configured OpenAI-compatible LLM adapter with local fallback
 *   when unconfigured; fetch errors are surfaced, never silently masked
 * - optional hybrid lexical + local embedding retrieval via shared/knowledge
 * - REST `/api/v1/knowledge/answer` and `/api/v1/knowledge/hybrid-search`
 * - MCP `knowledge_answer` and `knowledge_hybrid_search` tools
 * - CLI `knowledge answer` and `knowledge hybrid-search`
 *
 * Out of scope:
 * - external embedding services, vector databases or ANN indexes
 * - streaming, tool calling, retry policies or multi-provider SDKs
 * - changing legacy lexical `knowledge_search` semantics
 */