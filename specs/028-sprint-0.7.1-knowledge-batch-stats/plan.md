# Sprint 28 Plan (v0.7.1)

1. Add `MAX_KNOWLEDGE_BATCH_DELETE`, `KnowledgeBatchDeleteRequest`,
   `KnowledgeBatchDeleteResult`, `validate_knowledge_batch_delete_ids`,
   `KnowledgeTagSummary`, `KnowledgeStats` and
   `summarize_knowledge_documents` to `shared/knowledge.mbt`; add tests in
   `shared/knowledge_test.mbt`.
2. Add locked `batch_delete_knowledge_documents` and `get_knowledge_stats` to
   `runtime/knowledge_store.mbt`; cover partial missing, validation, ordering
   and stats in `runtime/knowledge_store_wbtest.mbt`.
3. Add `GetKnowledgeStats` / `BatchDeleteKnowledge` routes and handlers in
   `backend/router.mbt`, `backend/app.mbt`, `backend/workflow_api.mbt`; reserve
   `stats`/`batch-delete`; cover success, 400, 405 and regression in
   `backend/router_wbtest.mbt`, `backend/workflow_api_wbtest.mbt`.
4. Extend MCP: add `knowledge_batch_delete` and `knowledge_stats` definitions
   and handlers, tools 17→19, schema whitelist and tests in
   `mcp/protocol.mbt`, `mcp/tools.mbt`, `mcp/mcp_wbtest.mbt`.
5. Extend CLI: `knowledge stats` and `knowledge batch-delete --ids`, request
   building, human formatting and tests in `cmd/main/cli.mbt`,
   `cmd/main/cli_wbtest.mbt`.
6. Extend `scripts/e2e.sh`: REST/CLI stats, batch delete with missing id,
   invalid requests, post-delete list/search/resources cleanup and MCP parity
   plus MCP ids for tools 18/19.
7. Bump version to 0.7.1, update roadmap/docs/specs/reports, run all gates,
   targeted mutation, commit/tag/push/publish.