# Sprint 26（v0.6.3）质量报告：可选模型适配与混合检索

- 日期：2026-12-28
- 档位：M（扩展 `shared` grounded answer/embedding/hybrid 模型、`runtime` 模型适配、HTTP REST 路由、MCP 工具与 CLI 命令；全部新增为 additive；不改既有词法检索、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.2 发布后回写提交 `1dcb5ff2f9075535230ed2fe8a49159b09564907`（tag `v0.6.2` → `3729b33`）
- 证据：`.csiv/s26-check.txt`、`.csiv/s26-test-native.txt`、`.csiv/s26-test-wasm.txt`、`.csiv/s26-test-wasm-gc.txt`、`.csiv/s26-test-js.txt`、`.csiv/s26-coverage.txt`、`.csiv/s26-complexity.txt`、`.csiv/s26-diffcov-self.txt`、`.csiv/s26-diffcov.txt`、`.csiv/s26-e2e-final.txt`、`.csiv/s26-manual-mutation.txt`、`.csiv/s26-mut-*.txt`、`.csiv/s26-test-shared-post.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.6.md` Sprint 26：在 S23–S25 的知识库、MCP 工具、Resources/Prompts 与工作流建议之上，新增 provider 无关的 grounded answer 与本地 hashed embedding 混合检索；外部 LLM 仅在显式环境变量配置时启用，无配置时完全本地运行。

- `shared/model.mbt`（新增）：`KnowledgeAnswerRequest` / `KnowledgeAnswer` / `KnowledgeHybridSearchRequest` 模型（Eq/Debug/ToJson/FromJson）、请求校验、64 维确定性 hashed embedding、余弦归一相似度、抽取式回答（最多 3 条引用）与 grounded context。
- `shared/knowledge.mbt`：新增 `score_hybrid_chunk` / `search_knowledge_documents_hybrid`，融合分 `lexical + alpha * 4.0 * dense`；`alpha<=0` 退化为纯词法；旧 `search_knowledge_documents` 不变。
- `runtime/knowledge_model.mbt`（新增）：环境变量配置加载、OpenAI-compatible `/chat/completions` POST 与响应解析、本地 `local-extractive` 回退、公开 `answer_knowledge_question` / `search_knowledge_hybrid`。
- HTTP/REST：`POST /api/v1/knowledge/answer`、`POST /api/v1/knowledge/hybrid-search`；`backend/app.mbt` 分派接入。
- MCP：工具数 14 → 16，新增 `knowledge_answer`、`knowledge_hybrid_search`；知识检索工具与既有 9 平台工具、`suggest_pipeline` 兼容。
- CLI：`knowledge answer <question> [--limit]`、`knowledge hybrid-search <query> [--limit] [--alpha]`，JSON 与人类可读输出。
- 交付与文档：`docs/api.md`、`docs/mcp.md`、`docs/agent.md`、`docs/known-issues.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/026/`、`sprints-0.6/sprint-0.6.3.md` 同步；版本升至 `0.6.3`。

**过程纠偏（7 项）**：

- `moon.mod` 被 PowerShell `Set-Content -Encoding UTF8` 写入 BOM 导致 lexing error；改用 .NET `UTF8Encoding(false)` 无 BOM 重写。
- 新 REST 路由首轮返回 500：`backend/app.mbt` 分派漏接 `AnswerKnowledge`/`HybridSearchKnowledge`，补分派后 REST 测试通过。
- e2e 断言/时序修正：`grep -F` 匹配字面 `[1]` 方式、MCP 转义 JSON 文本断言改关键字、hybrid 一致性对照改在 MCP 同状态末重新 CLI 取样、避免与覆盖率/复杂度并发执行。
- 复杂度首轮 `parse_knowledge_operation` 16>15；拆出 `parse_optional_double`、`parse_knowledge_search`、`parse_knowledge_answer`、`parse_knowledge_hybrid_search` 等 helper，最终 0 违规。
- 初版业务覆盖率 86.63% 低于 S25 基线 86.91%；拆分 `load_llm_config_from`、`parse_chat_completion_body` 纯函数并补 2 个单测，最终 86.95%。
- 定向变异首轮 2 个 SURVIVED：补 answer limit=0 拒绝断言与 alpha=-1.0 词法回退断言后复跑 6/6 KILLED。
- 此前遗留后台任务（`moon coverage analyze`、`moon test --target all`）锁住 `_build` 可执行文件导致 LNK1104；停止旧任务后恢复。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.6.2） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **453/453**；wasm **167/167**；wasm-gc **167/167**；js **169/169**（均 100%） | native 443；wasm/wasm-gc 162；js 164 | 100% | 达标（native +10；wasm/wasm-gc/js 各 +5） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 7296/8391 = **86.95%** | 6934/7978 = 86.91% | ≥86.91%（不降基线）且 ≥80% floor | 达标（**+0.04pp**） | `sh scripts/coverage-gate.sh` |
| 复杂度 | 68 文件/1006 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 66/966，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **87.65%**（298/340；changed_files=10）PASS | 87.43%（459/525；10） | ≥80% | 达标 | `python scripts/diff-coverage-gate.py --base origin/main --head WORKTREE --threshold 80` |
| 定向变异 | 新增 grounded answer/embedding/hybrid 核心逻辑手工定向 **6/6 KILLED**，0 存活/0 INVALID | 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（grounded answer、hybrid-search、alpha 越界拒绝、MCP 两工具 roundtrip 与 HTTP/MCP 逐字段一致性；`e2e completed successfully`） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池约数分钟；single package 与定向变异单点秒级～十余秒 | 本地 fast ≤2 分钟 | 本地 fast ≤2 分钟 | 可接受（全量收口电池；单包与失败定位秒级） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`backend/app.mbt` 1/1 ok、`backend/router.mbt` 3/3 ok、`backend/workflow_api.mbt` 32/36 ok、`cmd/main/cli.mbt` 57/64 ok、`mcp/protocol.mbt` 12/12 ok、`mcp/tools.mbt` 27/33 ok、`runtime/knowledge_model.mbt` 80/97 ok、`shared/knowledge.mbt` 23/26 ok、`shared/model.mbt` 63/68 ok、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的 grounded answer / 请求校验 / 本地 embedding / 混合检索核心逻辑（`shared/model.mbt`、`shared/knowledge.mbt`）。采用**手工定向变异**：单点替换 → 按包运行 `moon test --deny-warn --target native -p shared` → `finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才算 KILLED，编译失败或进程崩溃无测试统计记 INVALID。脚本 `.csiv/s26-manual-mutation.py`，最终轮 `MUT_RC=0`，证据 `.csiv/s26-manual-mutation.txt` 与 `.csiv/s26-mut-*.txt`。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `model_answer_empty_question` | `if question.is_empty()` → `if false` | **KILLED** | `knowledge model validates answer and hybrid requests` 失败（空问题未被拒；shared 105/106） |
| `model_answer_limit_lower_bound` | answer limit 下界 `<=0` → `<0` | **KILLED** | 同一测试失败（limit=0 未被拒；shared 105/106） |
| `model_hybrid_alpha_upper_bound` | hybrid alpha 上界 `>1.0` → `>2.0` | **KILLED** | 同一测试失败（alpha=1.5 未被拒；shared 105/106） |
| `model_embedding_trigram_weight` | `if length < 4` → `if true`（禁用 ASCII 3-gram） | **KILLED** | `hybrid retrieval recovers morphologically related chunks` 失败（形态相关召回丢失；shared 105/106） |
| `model_similarity_normalization` | `2.0 * dot / denom` → `dot / denom` | **KILLED** | `local embedding is deterministic and normalizes feature weights` 失败（自相似度不再接近 1；shared 105/106） |
| `knowledge_hybrid_alpha_zero_shortcut` | `if alpha <= 0.0 {` → `if false {` | **KILLED** | `hybrid retrieval respects limit and ordering deterministically` 失败（alpha=-1 结果不等于 alpha=0 词法结果；shared 105/106） |

- 首轮 2 个 SURVIVED（`model_answer_limit_lower_bound`、`knowledge_hybrid_alpha_zero_shortcut`）经补充真实边界断言后复跑，**6/6 KILLED = 100%**；未改生产语义、未删既有断言。
- 恢复后源文件 sha256 与原始一致；最终全量 `moon test --deny-warn --target all` 全绿。
- 边界声明：本轮为针对新增 grounded answer / embedding / hybrid 逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。分支约束另由 shared 5 个新测试、runtime 4 个测试、REST/MCP/CLI 测试、e2e 一致性断言与 cΔ WORKTREE 87.65% 共同约束。

## 4. 变更清单

- `shared/model.mbt`（新增）：answer/hybrid 请求与结果模型、校验、确定性 64 维 hashed embedding、余弦相似度、抽取式回答、grounded context。
- `shared/knowledge.mbt`：新增 `score_hybrid_chunk`、`search_knowledge_documents_hybrid`；旧词法检索不变。
- `runtime/knowledge_model.mbt`（新增）：环境配置加载（`load_llm_config_from`/`load_llm_config`）、OpenAI-compatible payload/POST/响应解析（`parse_chat_completion_body`）、本地回退与公开异步入口。
- `runtime/moon.pkg`：引入 `moonbitlang/core/async/http`。
- `backend/router.mbt`、`backend/app.mbt`、`backend/workflow_api.mbt`：新增 answer/hybrid-search 路由、分派、请求解码与 handler。
- `mcp/protocol.mbt`、`mcp/tools.mbt`：新增两工具定义、参数校验与 runtime 调用；工具面 16。
- `cmd/main/cli.mbt`：新增 `knowledge answer`/`knowledge hybrid-search` 解析、REST 请求与 JSON/人类格式化。
- 测试：`shared/model_test.mbt`、`runtime/knowledge_model_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/workflow_api_wbtest.mbt`、`mcp/mcp_wbtest.mbt`、`cmd/main/cli_wbtest.mbt`。
- `scripts/e2e.sh`：grounded answer/hybrid REST/CLI/MCP 与 HTTP/MCP 逐字段一致性。
- 文档：`docs/{api,mcp,agent,known-issues,architecture,sdd,design-process-overview}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`skills/opforge/SKILL.md`、`knowledge/{mcp-tools,opforge-overview}.md`、`specs/026/`、`docs/quality/sprint-0.6.3.md`、`sprints-0.6/sprint-0.6.3.md`。
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.6.3`。

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| `moon.mod` BOM 导致 lexing error | 无 BOM UTF8 重写；后续编辑避免 PowerShell BOM | closed（resolved） |
| 新路由首轮 REST 500（app 漏分派） | `backend/app.mbt` 补 `AnswerKnowledge`/`HybridSearchKnowledge` 分派 | closed（resolved） |
| e2e 断言/时序：字面 `[1]` grep、MCP 转义 JSON、hybrid 同状态对照、并发干扰 | 修正断言方式与取样时点，串行重跑 e2e exit 0 | closed（resolved） |
| 复杂度首轮 `parse_knowledge_operation` 16>15 | 拆出解析 helper；最终 68 文件/1006 函数 max=15 violations=0 | closed（resolved） |
| 初版业务覆盖面 86.63% 低于基线 | 拆纯函数并补 2 个 runtime 单测；最终 86.95% | closed（resolved） |
| 定向变异首轮 2 SURVIVED | 补 limit=0 拒绝与负 alpha 词法回退断言；复跑 6/6 KILLED | closed（resolved） |
| 旧后台任务锁 `_build` 二进制（LNK1104） | 停止遗留 coverage analyze/moon test 任务后恢复 | closed（resolved） |