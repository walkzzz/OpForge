# Sprint 25（v0.6.2）：Agent 工作流与网关对齐

- 规格包：`specs/025-sprint-0.6.2-agent-workflow-gateway/`
- 档位：M（扩展 `shared` 建议模型、`runtime` 编排、HTTP REST 路由、MCP 工具与 CLI 命令；全部新增为 additive；不改既有算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.1（`506d70c16099d089a81e1d168be7a5e1a0f706d7`，tag `v0.6.1` → `84d5339`）
- 路线图：`roadmap-0.6.md`（Sprint 25；0.6.x Agent 能力主线）
- 收口日期：2026-12-28

## 交付

1. **建议器模型与纯算法**（`shared/workflow.mbt`，新增）：
   - `PipelineSuggestionRequest { target, pipeline_id?, name?, max_operators?, max_evidence? }`、`PipelineSuggestion { target, pipeline, selected_operators, operator_evidence, composition_evidence, knowledge_evidence, warnings }`、`OperatorEvidence`、`CompositionEvidence`，均带 Eq/Debug/ToJson/FromJson。
   - 边界：target trim 非空且 ≤500；`max_operators` 1..4（默认 3）、`max_evidence` 1..20（默认 5）；`pipeline_id` 允许 `[A-Za-z0-9._-]`、1..128、不以 `.` 开头、不含 `..`、排除保留名 `validate|plan|suggest`。
   - 目标分词复用 `tokenize_knowledge_text`，过滤常见英文停用词并保留中文单字/二元组，纯停用词时回退原词。
   - 活跃算子筛选：仅 `OperatorStatus::Active`、按 id 去重取首个版本；id/name/category/tags 命中 +2.0、description 命中 +1.0、目标子串命中 id/name +2.0；排序分数降序 → Builtin 优先 Process → id 字典序。
   - 参数合成：String/Path 用 target，Bool=false，Enum 取第一项（空枚举不可用），Json=`{}`，Int/Float 取范围内合法值；不可合成则不参与草案。
   - 组合挖掘：`max_operators>=2` 时调用 `CompositionQuery` 与 `mine_compositions`；仅保留全部成员均在候选中的有序组合，组合分=成员分之和+support×0.25；按组合分降序 → support 降序 → 算子序列字典序；首条 `selected:true`。无组合时回退到最高分单算子。
   - 草案：步骤 `step_1...`，算子 pin 当前版本，输出 `step_N_output`，复制合法参数；默认 id `suggested-pipeline`、name `Suggested: <target 前 80 字符...>`、description `Draft suggestion for target: ...`；草案不自动保存。
   - 证据与告警：算子/组合/知识证据均截断至 `max_evidence`；无组合与无 RAG 分别产生告警。
2. **运行时统一编排**（`runtime/workflow.mbt`，新增）：
   - `suggest_pipeline_from_store(store, request)` 先校验请求，分页（page_size=100）聚合全部 Active 算子、读取已保存流水线、执行本地 RAG 搜索，再调用 `shared.suggest_pipeline`；HTTP/MCP/CLI 共用。
3. **HTTP REST 网关**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - `POST /api/v1/pipelines/suggest` → 200 `PipelineSuggestion`（非法 JSON/模型/参数统一 400 错误体）。
   - `GET/POST /api/v1/knowledge`（列表/入库）、`POST /api/v1/knowledge/search`（默认 limit 走 `DEFAULT_KNOWLEDGE_SEARCH_LIMIT`，返回 `KnowledgeSearchResult`）、`GET /api/v1/knowledge/{id}`；`search` 保留不作文档 id；方法不符 405、缺失 404。
   - `shared/knowledge.mbt` 新增 `KnowledgeSearchRequest { query, limit? }`。
4. **MCP 工具**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 13 → 14，新增 `suggest_pipeline`（target 必填；pipeline_id/name/max_operators/max_evidence 可选），参数白名单与边界校验，错误使用统一 `VALIDATION_ERROR`；既有 9 平台工具 + 4 知识工具保持兼容。
5. **CLI**（`cmd/main/cli.mbt`）：
   - `pipeline suggest --target ... [--pipeline-id --name --max-operators --max-evidence]` 走 `POST /api/v1/pipelines/suggest`。
   - `knowledge ingest --file` / `knowledge search <query> [--limit]` / `knowledge list` / `knowledge get <id>` 走对应 REST；提供 JSON 与人类可读格式化输出。
6. **测试与 e2e**：
   - `shared/workflow_test.mbt` 7 个测试（请求边界、选算子与草案输出/参数、组合证据、非活跃/空枚举拒绝、全部参数类型合成与默认名/双告警、非法范围/保留 id/证据截断、max_operators=1/长目标标签/混合组合排除/非法 float 范围）。
   - `runtime/workflow_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`（真实 `with_api_server` HTTP 集成）、`mcp/mcp_wbtest.mbt`（工具数 14 与建议器正负向）、`cmd/main/cli_wbtest.mbt`（新命令解析/请求/格式/容错）。
   - `scripts/e2e.sh`：新增知识 REST/CLI 闭环与 `pipeline suggest` → `validate` → `save` → `run start/get` 贯通；MCP stdio 新增 `suggest_pipeline`、知识工具与空 target 负向，并逐字段比较 HTTP/MCP 建议结果一致。
7. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/025/`、`docs/quality/sprint-0.6.2.md`、`sprints-0.6/sprint-0.6.2.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.6.2`。

## 验证（详见 specs/025 verification.md）

- `moon check --deny-warn --target all` exit 0；native **443/443**（基线 428，+15）；wasm 162/162；wasm-gc 162/162；js 164/164
- 业务覆盖 **6934/7978 = 86.91%**（基线 6385/7353 = 86.84%，+0.07pp；floor 80% PASS）；全仓 7677/8724
- 复杂度 66 文件/966 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **87.43%**（459/525，10 个产品文件）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（`.csiv/s25-e2e.txt`：`suggestion ok: ['text.length'] suggested-e2e`、`http/mcp suggestion consistency ok: suggested-consistency`、`e2e completed successfully`）
- 定向变异：对新增建议器核心逻辑手工定向变异 **6/6 KILLED**（0 存活 / 0 invalid），恢复后 sha256 一致、全量测试全绿
- CSIV：`doctor.sh` DOCTOR PASS；`sync_publish --mode auto` 返回 `same-version-different-content`（已知限制，不重发、不自动升版）

## 发布

- 主提交 `3729b332b9c5c26673dc68dbab5cab1266b7d6f6`；本地 annotated tag `v0.6.2`（`7789fb78646eb010cea2d65c2651af59bdc87f6f` → `3729b33`）。
- GitHub Git Data API 外发：42 blobs、tree/commit 与本地一致，`main` `506d70c` → `3729b33`，tag `v0.6.2` 创建指向 `3729b33`，`origin/main` 同步；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/025-sprint-0.6.2-agent-workflow-gateway/verification.md` RELEASE）。

## 已知边界

- 建议器为确定性启发式匹配（词法/标签命中 + 已保存流水线组合挖掘 + 本地 RAG 证据），不调用 LLM/Embedding，不保证语义等价或最优；草案不自动保存，需要用户显式 validate/save/run。
- 草案 param 合成为保守默认值（String/Path 直接用整个 target，Enum 取第一项，Int/Float 取范围内值），可能需用户改写参数；缺少无默认必填参数的算子不可参与草案。
- 知识 REST 不提供更新/删除/分页/鉴权/TLS；`knowledge search` 与 MCP 知识工具共用本地词法 RAG，不做向量检索。
- 既有 9 个 MCP 工具、知识四工具、算子/流水线与运行语义、`SCHEMA_VERSION="1.0"` 保持不变；外部 LLM/Embedding 与混合检索留待 0.6.3。