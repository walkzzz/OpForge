# Sprint 27 Plan (v0.7.0)

1. Add `KnowledgeListOptions` / `KnowledgeListPage`, constants, validation and
   pure pagination/tag filtering to `shared/knowledge.mbt`; add tests in
   `shared/knowledge_test.mbt`.
2. Add `list_knowledge_page` and locked `delete_knowledge_document` to
   `runtime/knowledge_store.mbt`; cover pagination, deletion, missing/invalid,
   and lock-safe behavior in `runtime/knowledge_store_wbtest.mbt`.
3. Add `ListKnowledgePage`/`DeleteKnowledge(String)` routes and handlers in
   `backend/router.mbt`, `backend/app.mbt`, `backend/workflow_api.mbt`;
   cover query validation, reserved `page`, DELETE/405/404 in whitebox tests.
4. Extend MCP `knowledge_list` optional pagination/tag params and add
   `knowledge_delete` (tools 16→17) with schema, whitelist and tests.
5. Add CLI `knowledge list --page --page-size --tag` and `knowledge delete <id>`
   with legacy-compatible default path/format and tests.
6. Extend `scripts/e2e.sh` for paginated list, tag filtering, deletion and
   post-delete absence from search/answer/resources plus HTTP/MCP parity.
7. Bump version to 0.7.0, update docs/specs/reports, run all gates, targeted
   mutation, commit/tag/push/publish.