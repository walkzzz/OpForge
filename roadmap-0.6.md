# OpForge 0.6.x：Agent 智能体能力路线

基线：v0.5.0（`6cd0b2e7`）。目标是把 OpForge 从“算子与流水线平台”扩展为“可被外部 Agent 直接消费的工具与知识平台”，交付 MCP、Skills、RAG、Rules 与知识库。

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| 23 | 0.6.0 | Agent 知识与 RAG 底座 | 本地知识库/RAG（`shared/knowledge.mbt`、`runtime/knowledge_store.mbt`）；MCP 新增 `knowledge_ingest/search/list/get`；`skills/opforge/{SKILL.md,rules.md,mcp.json}`；`knowledge/*.md` | MCP 完成入库 → 检索 → 列表 → 读取闭环；旧 9 工具零回归 |
| 24 | 0.6.1 | MCP Resources & Prompts | 暴露知识文档为 resources、Skill/Rules 为 prompts；`resources/list|read`、`prompts/list|get` | 标准 MCP 客户端可发现 Skill 与知识资源 |
| 25 | 0.6.2 | Agent 工作流与网关对齐 | 目标 → 算子/组合挖掘/RAG 证据 → 流水线草案建议；知识库 REST/CLI 管理入口 | 一条 e2e 贯通建议 → 校验 → 运行；HTTP/MCP 行为一致 |
| 26 | 0.6.3 | 可选模型适配与混合检索 | Provider 无关 LLM 适配层（显式配置才启用）与 grounded answer；可选向量/Embedding 混合检索 | 无外部密钥时纯本地能力不变；外部适配器可拔插 |

## 0.6.0 范围

- In scope：知识文档模型、分块、本地词法检索、引用 snippet、持久化锁、MCP 四工具、Skill/Rules/知识库文档。
- Out of scope：向量数据库、外部 Embedding 服务、C FFI、MCP Resources/Prompts/Sampling、HTTP/SSE、REST/CLI 知识入口、LLM 调用。

## 0.6.3 范围

- In scope：`shared/model.mbt` grounded answer 与混合检索请求/响应模型、确定性 64 维本地 hashed embedding 与余弦相似度、抽取式回答与引用上下文；`shared/knowledge.mbt` 混合检索（词法分 + `alpha` 稠密分）；`runtime/knowledge_model.mbt` 显式环境配置的 OpenAI-compatible LLM 适配层与本地回退；REST `POST /api/v1/knowledge/answer`、`POST /api/v1/knowledge/hybrid-search`；MCP `knowledge_answer`、`knowledge_hybrid_search`（工具面 14 → 16）；CLI `knowledge answer|hybrid-search`；e2e grounded answer/hybrid 与 HTTP/MCP 一致性。
- Out of scope：外部 Embedding 服务/向量数据库/ANN 索引、LLM 流式/工具调用/重试与多 Provider SDK、知识删除/分页、鉴权/TLS、MCP 传输扩展。
- 退出标志：无外部密钥时纯本地能力不变（`provider=local-extractive`，词法检索与旧 API 行为不变）；外部适配器可通过环境变量显式配置并拔插。

## 0.6.2 范围

- In scope：`shared/workflow.mbt` 目标分词/活跃算子匹配/组合与 RAG 证据聚合/确定性草案生成；`runtime/workflow.mbt` 共用编排；`POST /api/v1/pipelines/suggest`、MCP `suggest_pipeline`、CLI `pipeline suggest`；知识库 REST（`GET/POST /api/v1/knowledge`、`POST /api/v1/knowledge/search`、`GET /api/v1/knowledge/{id}`）与 CLI `knowledge ingest|search|list|get`；e2e 建议→校验→运行及 HTTP/MCP 一致性。
- Out of scope：自动保存草案、LLM 调用/生成式回答、向量检索、知识删除/分页、鉴权/TLS、MCP 传输扩展。

## 0.6.1 范围

- In scope：MCP `resources/list|read`（持久化知识 + 随包 `knowledge/*.md`）、`prompts/list|get`（`opforge-skill`/`opforge-rules`）、`initialize` 三类能力声明、`OPFORGE_AGENT_ROOT`/cwd Agent 根解析、`mcp.json` 配置示例与交付文档同步。
- Out of scope：Resource 订阅/变更通知与分页 cursor、`resources/templates/list`、二进制 Blob、提示词参数化模板/生成式采样、Sampling/Elicitation、HTTP/SSE、知识库 REST/CLI 管理入口与 LLM 调用。

## 非目标与兼容

- 不改变 `SCHEMA_VERSION="1.0"`，不改变既有算子/流水线/运行 API 语义。
- 知识库持久化位于 `<data_dir>/knowledge/<id>.json`，与算子/流水线/运行数据隔离；旧数据目录可直接使用。
- 新增 MCP 工具为 additive；既有 9 个平台工具、4 个知识工具、`suggest_pipeline` 与协议握手保持兼容，0.6.3 工具面为 16 个。
- 0.6.2 建议器只读，不改变既有流水线校验/执行语义；知识 REST/CLI 与 MCP 共用同一运行时实现与存储。
- 0.6.3 外部 LLM 仅在显式配置 `OPFORGE_LLM_PROVIDER=openai-compatible` 时启用；未配置时不发起外部请求并返回本地抽取式回答。混合检索不替换既有 `knowledge_search`，由独立请求显式选择。