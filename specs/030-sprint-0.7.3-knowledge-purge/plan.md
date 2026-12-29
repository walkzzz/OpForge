# Sprint 30 Plan (v0.7.3)

1. Add `KnowledgePurgeRequest`, `KnowledgePurgeOptions`, `KnowledgePurgeResult`
   and `validate_knowledge_purge_request` to `shared/knowledge.mbt`; add tests
   in `shared/knowledge_test.mbt`.
2. Add `purge_knowledge_documents` to `runtime/knowledge_store.mbt` with
   dry-run scan, corrupt-file accounting, tagged/all selection and locked
   deletion; cover validation, preview, tag/all purge, corrupt skip and empty
   store in `runtime/knowledge_store_wbtest.mbt`.
3. Add `PurgeKnowledge` route and handler in `backend/router.mbt`,
   `backend/app.mbt`, `backend/workflow_api.mbt`; reserve `purge`; cover
   decode/validation/405 and roundtrip in `backend/router_wbtest.mbt`,
   `backend/workflow_api_wbtest.mbt`.
4. Extend MCP: add `knowledge_purge` definition and handler, tools 21→22,
   schema whitelist/type checks and roundtrip in `mcp/protocol.mbt`,
   `mcp/tools.mbt`, `mcp/mcp_wbtest.mbt`.
5. Extend CLI: `knowledge purge [--tag] [--dry-run] [--confirm]`, local
   validation, request building, human formatting and tests in
   `cmd/main/cli.mbt`, `cmd/main/cli_wbtest.mbt`.
6. Extend `scripts/e2e.sh`: preview, unconfirmed rejection, tag purge, purge
   all, stats/list/search/MCP resources consistency and MCP ids for tools
   22.
7. Bump version to 0.7.3, update roadmap/docs/specs/reports, run all gates,
   targeted mutation, commit/tag/push/publish.
