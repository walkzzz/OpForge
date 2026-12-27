# Sprint 23 Plan

## 架构

```text
knowledge/*.md / Agent 输入
        │
        ▼
MCP knowledge_ingest ──► runtime/knowledge_store.mbt ──► <data_dir>/knowledge/<id>.json
        │                         │
        ▼                         ▼
MCP knowledge_search ◄── shared/knowledge.mbt（分块 / 分词 / 排序 / snippet）
        │
        ▼
Agent / Skill（skills/opforge/SKILL.md + rules.md）
```

## 实现步骤

1. `shared/knowledge.mbt`：模型（derive Eq/Debug/ToJson/FromJson）、常量、ID/请求校验、`build_knowledge_document`、`split_knowledge_chunks`、`tokenize_knowledge_text`、`search_knowledge_documents`。
2. `runtime/knowledge_store.mbt`：路径、`load/list/save/ingest/search_knowledge`，沿用 `with_data_lock`、临时文件+重命名、schema_version 检查。
3. `mcp/protocol.mbt`：四个工具定义与 `is_known_tool`；`initialize` instructions 更新。
4. `mcp/tools.mbt`：参数解析、`knowledge_ingest/search/list/get` 工具实现并接入 `call_tool`。
5. 测试：`shared/knowledge_test.mbt`、`runtime/knowledge_store_wbtest.mbt`、`mcp/mcp_wbtest.mbt` 新增用例；先 RED 再 GREEN。
6. 交付包：`skills/opforge/{SKILL.md,rules.md,mcp.json}`、`knowledge/*.md`、`docs/agent.md`。
7. 版本文档：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`cmd/main/main_wbtest.mbt`、`shared/pkg.generated.mbti`、README/CHANGELOG/known-issues/design-process-overview/mcp/architecture/sdd。
8. 门禁与收口：`moon info && moon fmt`、全 target 测试、覆盖率、复杂度、cΔ、定向变异、e2e；CSIV 设计过程台账/问题/复盘/度量/发布。

## 风险与回退

- 新增包内文件与 MCP 工具均为 additive；若检索质量或持久化异常，可回退 `shared/knowledge.mbt`、`runtime/knowledge_store.mbt` 与 MCP 工具注册，既有算子与运行数据不受影响。
- 本地词法检索不引入外部服务，离线可测；中文按单字+相邻二元组切分，英文数字按小写词切分。