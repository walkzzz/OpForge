# Sprint 26 Plan (v0.6.3)

1. Add pure `shared/model.mbt` grounded-answer and hybrid-retrieval models,
   validation, deterministic 64-dimensional hashed embeddings, cosine-normalized
   similarity, extractive answers and citation context; cover with `shared/model_test.mbt`.
2. Extend `shared/knowledge.mbt` with `search_knowledge_documents_hybrid`
   (lexical score + `alpha * 4.0 * dense`); keep legacy lexical search unchanged.
3. Add `runtime/knowledge_model.mbt` with env-gated OpenAI-compatible adapter,
   local `local-extractive` fallback, explicit error surfacing, and public
   `answer_knowledge_question` / `search_knowledge_hybrid`; add whitebox tests.
4. Expose REST `POST /api/v1/knowledge/answer` and
   `POST /api/v1/knowledge/hybrid-search` through router/app/workflow_api.
5. Add MCP tools `knowledge_answer` and `knowledge_hybrid_search` (tools 16),
   CLI `knowledge answer` and `knowledge hybrid-search`, and tests.
6. Extend `scripts/e2e.sh` with grounded-answer/hybrid-search HTTP/MCP parity.
7. Bump version to 0.6.3, update docs/specs/reports, run all gates and targeted mutation.