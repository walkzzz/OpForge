# Sprint 25 Plan (v0.6.2)

1. Add pure `shared/workflow.mbt` suggestion request/response models, target
   tokenization, active operator matching, composition evidence filtering,
   knowledge evidence pass-through, deterministic draft pipeline construction
   with required-parameter synthesis, and request validation.
2. Add `runtime/workflow.mbt` orchestration: load all active operators via
   `@core.list_operators`, load saved pipelines, run local RAG search, call
   shared suggestion.
3. Expose HTTP `POST /api/v1/pipelines/suggest` and knowledge routes
   `GET/POST /api/v1/knowledge`, `POST /api/v1/knowledge/search`,
   `GET /api/v1/knowledge/{id}`; keep unified error/status semantics.
4. Add MCP tool `suggest_pipeline` and CLI `pipeline suggest`, plus CLI
   `knowledge ingest|search|list|get` routed through the REST endpoints.
5. Add shared/runtime/CLI/MCP tests, e2e scenario suggestion -> validate -> run,
   REST/MCP consistency checks, documentation and version bump to 0.6.2.