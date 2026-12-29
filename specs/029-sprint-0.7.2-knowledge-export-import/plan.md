# Sprint 29 Plan (v0.7.2)

1. Add `KNOWLEDGE_BUNDLE_VERSION`, `MAX_KNOWLEDGE_IMPORT_DOCUMENTS`,
   `KnowledgeExportBundle`, `KnowledgeImportRequest`, `KnowledgeImportResult`,
   `normalize_knowledge_tag_filter`, `build_knowledge_export_bundle` and
   `validate_knowledge_import_bundle` to `shared/knowledge.mbt`; add tests in
   `shared/knowledge_test.mbt`.
2. Add `export_knowledge_bundle` and locked `import_knowledge_bundle` to
   `runtime/knowledge_store.mbt`; cover tag filter, skip/overwrite, corrupt
   replacement, invalid bundle atomicity and order in
   `runtime/knowledge_store_wbtest.mbt`.
3. Add `ExportKnowledge` / `ImportKnowledge` routes and handlers in
   `backend/router.mbt`, `backend/app.mbt`, `backend/workflow_api.mbt`; reserve
   `export`/`import`; cover query/body decode, 200/400/405 and regression in
   `backend/router_wbtest.mbt`, `backend/workflow_api_wbtest.mbt`.
4. Extend MCP: add `knowledge_export` and `knowledge_import` definitions and
   handlers, tools 19→21, schema whitelist and tests in `mcp/protocol.mbt`,
   `mcp/tools.mbt`, `mcp/mcp_wbtest.mbt`.
5. Extend CLI: `knowledge export [--tag]` and `knowledge import --file
   [--overwrite]`, bundle parsing, request building, human formatting and tests
   in `cmd/main/cli.mbt`, `cmd/main/cli_wbtest.mbt`.
6. Extend `scripts/e2e.sh`: REST/CLI export/import, tag-filtered export, skip
   and overwrite semantics, invalid file/bundle rejection, stats/list/search
   visibility and MCP parity plus MCP ids for tools 20/21.
7. Bump version to 0.7.2, update roadmap/docs/specs/reports, run all gates,
   targeted mutation, commit/tag/push/publish.