# Sprint 26（v0.6.3）：可选模型适配与混合检索

- 规格包：`specs/026-sprint-0.6.3-model-adapter-hybrid-retrieval/`
- 档位：M（扩展 `shared` grounded answer/embedding/hybrid 模型、`runtime` 模型适配、HTTP REST 路由、MCP 工具与 CLI 命令；全部新增为 additive；不改既有词法检索、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.2 发布后回写提交 `1dcb5ff2f9075535230ed2fe8a49159b09564907`（tag `v0.6.2` → `3729b33`）
- 路线图：`roadmap-0.6.md`（Sprint 26；0.6.x Agent 能力主线）
- 收口日期：2026-12-28

## 交付

1. **grounded answer 与混合检索模型**（`shared/model.mbt`，新增）：
   - `KnowledgeAnswerRequest { question, limit? }`、`KnowledgeAnswer { question, answer, provider, model?, citations, warnings }`、`KnowledgeHybridSearchRequest { query, limit?, alpha? }`，均带 Eq/Debug/ToJson/FromJson。
   - 边界：问题/查询 trim 非空且 ≤1000 字符；answer limit 默认 5、1..20；hybrid limit 默认 5、1..20；alpha 默认 0.5、0..1；超界/空值返回统一 `VALIDATION_ERROR`。
   - 确定性 64 维本地 hashed embedding：词 token + ASCII 3-gram 特征哈希加权并归一化；`knowledge_vector_similarity` 余弦归一（空/无特征向量返回 0）；`build_extractive_answer` 最多取前 3 条并标注 `[1]...[3]`，无命中返回固定句；`build_grounded_context` 生成带 document/source/chunk 边界上下文。
2. **混合检索**（`shared/knowledge.mbt`）：
   - 新增 `score_hybrid_chunk` 与 `search_knowledge_documents_hybrid`，融合分 `lexical + alpha * 4.0 * dense`；`alpha<=0` 直接返回词法分；无 query token 且 `alpha<=0` 跳过；排序与 limit 规则与原有词法检索一致，旧 `search_knowledge_documents` 行为不变。
3. **模型适配层**（`runtime/knowledge_model.mbt`，新增；`runtime/moon.pkg` 引入 `moonbitlang/core/async/http`）：
   - `load_llm_config` 读取 `OPFORGE_LLM_PROVIDER/BASE_URL/MODEL/API_KEY`；仅 `OPFORGE_LLM_PROVIDER=openai-compatible` 时启用外部适配；空/`none`/`local`/`local-extractive` 返回 `Ok(None)` 走本地 `local-extractive` 抽取式回答并附 warnings。
   - 外部适配：校验 base URL 为 http(s)、model 非空，POST `<base_url>/chat/completions`，请求含 temperature 0 / max_tokens 512 与仅据上下文引用 `[1][2]` 的 system 指令；解析 `choices[0].message.content` trim 后返回 provider/model/citations；未知 provider/缺失配置返回 `VALIDATION_ERROR`；网络/非 JSON/空 content/非法响应结构返回 `INTERNAL_ERROR`，不静默回退本地回答。
   - 公开异步入口 `answer_knowledge_question`、`search_knowledge_hybrid`，HTTP/MCP/CLI 共用。
4. **HTTP REST**（`backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`）：
   - 新增 `POST /api/v1/knowledge/answer`（body `{question, limit?}`）、`POST /api/v1/knowledge/hybrid-search`（body `{query, limit?, alpha?}`）；`GET` 405；`GET /api/v1/knowledge/{id}` 排除 `search|answer|hybrid-search` 保留字；非法 JSON/模型/参数统一 400 错误体。
5. **MCP 工具**（`mcp/protocol.mbt`、`mcp/tools.mbt`）：
   - 工具面 14 → 16，新增 `knowledge_answer(question, limit?)`、`knowledge_hybrid_search(query, limit?, alpha?)`；参数白名单与边界校验，统一 `VALIDATION_ERROR`；既有 9 平台工具 + 6 知识工具 + `suggest_pipeline` 兼容。
6. **CLI**（`cmd/main/cli.mbt`）：
   - 新增 `knowledge answer <question> [--limit N]` 与 `knowledge hybrid-search <query> [--limit N] [--alpha A]`，走对应 REST；提供 JSON 与人类可读输出（provider/model/citations/warnings 与编号引用）。
7. **测试与 e2e**：
   - `shared/model_test.mbt` 5 个测试（请求边界、embedding 确定性/相似度、形态相关混合召回、limit/排序/负 alpha 回退、抽取式回答/引用上下文/JSON 往返）。
   - `runtime/knowledge_model_wbtest.mbt` 4 个测试（本地 grounded answer/citations/warnings/空问题/无命中/外部 payload/解析/不可达、hybrid runtime 校验与召回、配置加载全分支、响应解析全分支）。
   - `backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`（工具数 16 与两工具 roundtrip）、`cmd/main/cli_wbtest.mbt` 新用例。
   - `scripts/e2e.sh`：REST/CLI grounded answer 与 hybrid-search、alpha 越界拒绝；MCP 两工具成功与负向；同状态 CLI/MCP 结果逐字段一致性。
8. **文档与版本**：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/026/`、`docs/quality/sprint-0.6.3.md`、`sprints-0.6/sprint-0.6.3.md` 同步；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.6.3`。

## 验证（详见 specs/026 verification.md）

- `moon check --deny-warn --target all` exit 0；native **453/453**（基线 443，+10）；wasm **167/167**；wasm-gc **167/167**；js **169/169**
- 业务覆盖 **7296/8391 = 86.95%**（基线 6934/7978 = 86.91%，+0.04pp；floor 80% PASS）
- 复杂度 68 文件/1006 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **87.65%**（298/340，10 个产品文件）PASS
- e2e exit 0（`.csiv/s26-e2e-final.txt`：`local grounded answer ok: local-extractive 2`、`hybrid search ok: 2`、`http/mcp knowledge_answer consistency ok`、`http/mcp knowledge_hybrid_search consistency ok`、`e2e completed successfully`）
- 定向变异：对新增 grounded answer/embedding/hybrid 核心逻辑手工定向变异 **6/6 KILLED**（0 存活 / 0 INVALID），恢复后 sha256 一致

## 发布

- 主提交 `560a28818bd9621d9b55ceedb2c37558c844fb5b`；本地 annotated tag `v0.6.3`（`980b5c6316bae8788d25f534fba3d67b68ab8d61` → `560a288`）。
- GitHub Git Data API 外发：43 blobs、tree `6cce3caafd912146e96442c6b37e6fa432367705` 与本地 tree/commit 一致，`main` `1dcb5ff` → `560a288`，tag `v0.6.3` 创建指向 `560a288`；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/026-sprint-0.6.3-model-adapter-hybrid-retrieval/verification.md` RELEASE）。

## 已知边界

- 本地 embedding 是确定性 hashed 特征（词 token + ASCII 3-gram），不是语义模型；不提供外部 Embedding 服务、向量数据库或 ANN 索引。
- LLM 适配仅支持显式配置的 OpenAI-compatible `/chat/completions` HTTP 端点；无流式、工具调用、重试与多 Provider SDK；外部适配失败返回结构化 `INTERNAL_ERROR`，不静默降级。
- 未配置外部 LLM 时始终返回确定性本地抽取式回答（最多 3 条引用），不生成语义摘要。
- 既有词法 `knowledge_search` 行为不变；知识删除/更新/分页/鉴权/TLS 与 MCP 传输扩展仍未实现。