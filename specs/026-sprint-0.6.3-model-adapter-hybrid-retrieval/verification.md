# Sprint 26 (v0.6.3) 独立验证记录

- 日期：2026-12-28
- 环境：Windows + Git Bash；MoonBit 工具链；Python 3
- 基线：`1dcb5ff2f9075535230ed2fe8a49159b09564907`（S25 v0.6.2 发布后回写提交；tag `v0.6.2` → `3729b33`）
- 证据：`.csiv/s26-check.txt`、`.csiv/s26-test-native.txt`、`.csiv/s26-test-wasm.txt`、`.csiv/s26-test-wasm-gc.txt`、`.csiv/s26-test-js.txt`、`.csiv/s26-coverage.txt`、`.csiv/s26-complexity.txt`、`.csiv/s26-diffcov-self.txt`、`.csiv/s26-diffcov.txt`、`.csiv/s26-e2e-final.txt`、`.csiv/s26-manual-mutation.txt`、`.csiv/s26-mut-*.txt`、`.csiv/s26-test-shared-post.txt`（均在 gitignored `.csiv/`）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 grounded answer / hybrid 模型与请求校验 | ✅ | `shared/model.mbt` 新增 `KnowledgeAnswerRequest`、`KnowledgeAnswer`、`KnowledgeHybridSearchRequest`（Eq/Debug/ToJson/FromJson）与校验函数；`knowledge model validates answer and hybrid requests` 覆盖空问题、1001 字符问题、answer limit=0/21 拒绝、query 空、hybrid limit=0、alpha=1.5 拒绝及成功 trim/默认值。 |
| AC2 确定性本地 embedding / 相似度 / 抽取式回答与引用上下文 | ✅ | `embed_knowledge_text` 为 64 维确定性 hashed embedding（token + ASCII 3-gram 特征权重归一化）；`local embedding is deterministic...` 校验同文本向量相等、长度 64、相似度 0.99..1.0001、空/无 token 相似度 0.0；`extractive answer and grounded context stay citation bound` 校验最多 3 条 `[1]..[3]`、第 4 条省略、无命中固定句、context 字段与 JSON 往返。 |
| AC3 混合检索不改旧词法语义 | ✅ | `shared/knowledge.mbt` 新增 `score_hybrid_chunk` / `search_knowledge_documents_hybrid`（`lexical + alpha * 4.0 * dense`，`alpha<=0` 返回 lexical），旧 `search_knowledge_documents` 未改；测试覆盖形态相关召回（纯词法 0 命中、hybrid 召回 `kb-config`）、alpha=0 词法退化为 0 命中、limit/排序确定性、非正 alpha 词法回退。 |
| AC4 显式环境配置 LLM 适配层与本地回退 | ✅ | `runtime/knowledge_model.mbt` 通过 `load_llm_config_from`/`load_llm_config` 读取 `OPFORGE_LLM_PROVIDER/BASE_URL/MODEL/API_KEY`；空/none/local/local-extractive 返回本地 `local-extractive` 抽取式回答与 warnings；`openai-compatible` 校验 base URL http(s) 与 model，POST `<base_url>/chat/completions`，解析 `choices[0].message.content`；非法配置返回 `VALIDATION_ERROR`，外部请求/响应错误返回 `INTERNAL_ERROR` 不静默回退；`runtime/knowledge_model_wbtest.mbt` 覆盖配置全分支、响应解析全分支、本地回答、无命中回退、外部 payload/解析/不可达错误、hybrid runtime 校验与召回。 |
| AC5 HTTP REST 新增路由 | ✅ | `backend/router.mbt` 新增 `POST /api/v1/knowledge/answer`、`POST /api/v1/knowledge/hybrid-search`，`GET /knowledge/{id}` 保留排除 `search|answer|hybrid-search`；`backend/app.mbt` 分派接入；`backend/workflow_api.mbt` 新增解码、handler 与错误映射；router/REST 白盒测试覆盖成功 payload、校验失败、GET 405 与既有知识路由回归。 |
| AC6 MCP 工具面 14→16 | ✅ | `mcp/protocol.mbt` 新增 `knowledge_answer`、`knowledge_hybrid_search` 工具定义与已知工具列表；`mcp/tools.mbt` 参数白名单、`opt_double_field`、统一错误；`mcp/mcp_wbtest.mbt` 工具数/工具名断言更新为 16，新增 `mcp knowledge answer and hybrid search roundtrip` 覆盖 ingest→answer→空 question 拒绝→hybrid→alpha 越界/类型错误/未知参数拒绝。 |
| AC7 CLI 与人类输出 | ✅ | `cmd/main/cli.mbt` 新增 `knowledge answer <question> [--limit]`、`knowledge hybrid-search <query> [--limit] [--alpha]`，JSON/人类格式化含 provider/model/citations/warnings；`cmd/main/cli_wbtest.mbt` 覆盖解析、REST 请求、limit/alpha 错误、格式化和坏/空响应容错。 |
| AC8 e2e 与 HTTP/MCP 一致性 | ✅ | `scripts/e2e.sh` exit 0（`.csiv/s26-e2e-final.txt`）：REST 段 grounded answer `local-extractive 2`、hybrid search 2 命中、alpha=2.0 `VALIDATION_ERROR`；MCP 段 `knowledge_answer`/`knowledge_hybrid_search` 成功、空 question 与 alpha=2.0 拒绝；同状态 CLI 与 MCP 结果逐字段一致（`http/mcp knowledge_answer consistency ok`、`http/mcp knowledge_hybrid_search consistency ok`），末行 `e2e completed successfully`。 |
| AC9 质量门禁与文档收口 | ✅ | 全量 check/tests/coverage/complexity/diff coverage/定向变异见下；版本 0.6.3 四处一致；文档同步且本规格包 tasks 全部勾选。 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 请求边界校验与模型序列化 | shared | `knowledge model validates answer and hybrid requests`、`extractive answer and grounded context stay citation bound` |
| T-02 | 确定性本地 embedding/相似度/抽取式回答 | shared | `local embedding is deterministic and normalizes feature weights`、`extractive answer and grounded context stay citation bound` |
| T-03 | 混合检索召回/排序/alpha 退化 | shared | `hybrid retrieval recovers morphologically related chunks`、`hybrid retrieval respects limit and ordering deterministically` |
| T-04 | 本地回退、外部适配配置/响应解析与错误 | runtime | `local grounded answer uses citations without external config`、`hybrid search runtime validates and blends dense similarity`、`llm config loader validates explicit provider settings`、`chat completion response parser validates shape and content` |
| T-05 | HTTP 路由解析/保留字/405/404 | backend | `knowledge routes resolve collection search and item methods` 及新增 answer/hybrid 断言 |
| T-06 | REST 网关端到端 | backend | `workflow and knowledge REST gateway end to end` 新增 answer/hybrid 成功/校验/405/空模型断言 |
| T-07 | MCP 工具面 16 与两工具 roundtrip | mcp | `mcp knowledge answer and hybrid search roundtrip`（并更新工具数/工具名断言） |
| T-08 | CLI 新命令解析/格式/容错 | cmd | `cli knowledge commands parse build and format` 扩展 answer/hybrid 分支 |
| T-09 | e2e grounded answer/hybrid 与 HTTP/MCP 一致性 | e2e | `scripts/e2e.sh` 全流程（`.csiv/s26-e2e-final.txt`） |
| T-10 | 质量门禁/变异/文档/版本 | qsys/docs | 见下 AC9 门禁明细、质量报告 §3 与 RELEASE |

任务清单 `tasks.md` T1–T8 全部勾选。

## 受控纠偏（未改目标、未删既有断言、未放宽阈值）

1. **`moon.mod` BOM 导致 lexing error**：PowerShell `Set-Content -Encoding UTF8` 写入 BOM；改用 .NET `UTF8Encoding(false)` 无 BOM 重写，`moon check` 恢复。后续文本编辑统一避免 BOM。
2. **新路由首轮 REST 500**：`backend/app.mbt` 分派漏接 `AnswerKnowledge`/`HybridSearchKnowledge`；补分派后 REST 测试通过。
3. **e2e 断言/时序修正**：`grep -F '\[1\]'` 无法匹配字面 `[1]` 改字面模式；MCP `content[0].text` 为转义 JSON 字符串，断言改为不依赖转义形式的 `hits` 关键字段；hybrid 一致性对照改在 MCP 状态末重新用 CLI 取同状态 JSON 比较；并发跑 e2e 与覆盖率/复杂度引起外部 Python adapter 偶发失败，串行复跑通过。
4. **复杂度首轮 `parse_knowledge_operation` 16>15**：拆出 `parse_optional_double`、`parse_knowledge_search`、`parse_knowledge_answer`、`parse_knowledge_hybrid_search`；最终 68 文件/1006 函数 max=15 violations=0。
5. **runtime 覆盖率补强**：初版业务覆盖 86.63% 略低于 S25 基线 86.91%；将配置加载与响应解析拆为纯函数 `load_llm_config_from`、`parse_chat_completion_body` 并补 2 个同步单测，最终 86.95%（+0.04pp）。
6. **定向变异首轮 2 个 SURVIVED**：`model_answer_limit_lower_bound` 缺少 answer limit=0 拒绝断言；`knowledge_hybrid_alpha_zero_shortcut` 对 alpha=0 数学等价、缺少负 alpha 词法回退断言。分别补 `limit: Some(0)` 拒绝断言与 `alpha=-1.0` 结果等于 `alpha=0.0` 断言，复跑 6/6 KILLED。
7. **旧后台任务锁可执行文件**：此前遗留的 `moon coverage analyze` 与 `moon test --target all` 进程占用 `_build` 二进制导致 LNK1104；停止旧任务后测试恢复。

## AC9 门禁明细（最终代码与测试状态）

- `moon info`、`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0（`.csiv/s26-check.txt`）
- `moon test --deny-warn --target native --enable-coverage` exit 0（`.csiv/s26-test-native.txt`）：native **453/453**；wasm **167/167**；wasm-gc **167/167**；js **169/169**
- 业务覆盖 **7296/8391 = 86.95%**（floor 80% PASS；基线 6934/7978 = 86.91%，+0.04pp；`.csiv/s26-coverage.txt`）
- 复杂度 `68 文件 / 1006 函数 max=15 (shared/opgen.mbt:787 generate_operator) threshold=15 violations=0`（`.csiv/s26-complexity.txt`）
- diff coverage self-test exit 0（`.csiv/s26-diffcov-self.txt`）；WORKTREE **87.65%**（298/340；changed_files=10）PASS（`.csiv/s26-diffcov.txt`）
- e2e exit 0（`.csiv/s26-e2e-final.txt`：`e2e completed successfully`）
- 定向变异 **6/6 KILLED**（`.csiv/s26-manual-mutation.txt`、`.csiv/s26-mut-*.txt`），恢复后源文件 sha256 一致
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 均为 `0.6.3`

## 定向变异（新增 grounded answer / hybrid 核心逻辑）

命令/脚本：`.csiv/s26-manual-mutation.py`（备份→单点替换→按包运行 `moon test --deny-warn --target native -p shared`→`finally` 恢复并校验 sha256；仅出现 `Total tests:` 且失败才计 KILLED，编译失败或进程崩溃无测试统计记 INVALID）。证据 `.csiv/s26-manual-mutation.txt` 与 `.csiv/s26-mut-*.txt`，最终轮 `MUT_RC=0`。

| 变异体 | 文件 | 改动 | 结果 | 点名失败信息 |
| --- | --- | --- | --- | --- |
| `model_answer_empty_question` | `shared/model.mbt` | 空问题判断 `is_empty()` → `false` | **KILLED** | `knowledge model validates answer and hybrid requests` 失败（shared 105/106） |
| `model_answer_limit_lower_bound` | `shared/model.mbt` | answer limit 下界 `<=0` → `<0` | **KILLED** | 同一测试失败（shared 105/106） |
| `model_hybrid_alpha_upper_bound` | `shared/model.mbt` | hybrid alpha 上界 `>1.0` → `>2.0` | **KILLED** | 同一测试失败（shared 105/106） |
| `model_embedding_trigram_weight` | `shared/model.mbt` | 长度 <4 才用 unigram，改为恒 unigram | **KILLED** | `hybrid retrieval recovers morphologically related chunks` 失败（shared 105/106） |
| `model_similarity_normalization` | `shared/model.mbt` | 余弦归一 `2*dot/denom` → `dot/denom` | **KILLED** | `local embedding is deterministic and normalizes feature weights` 失败（shared 105/106） |
| `knowledge_hybrid_alpha_zero_shortcut` | `shared/knowledge.mbt` | `if alpha <= 0.0 {` → `if false {` | **KILLED** | `hybrid retrieval respects limit and ordering deterministically` 失败（负 alpha 结果不等于 alpha=0；shared 105/106） |

- 首轮 2 个 SURVIVED 已按受控纠偏 6 补断言后复跑，最终无存活、无 INVALID。
- 边界声明：本轮为针对新增 grounded answer / embedding / hybrid 逻辑的定向手工变异，不构成对新文件全部算符/分支的穷尽变异；未运行整仓工具变异。

## RELEASE

- 主提交：`560a28818bd9621d9b55ceedb2c37558c844fb5b`（`Sprint 26 (v0.6.3): optional model adapter and hybrid retrieval`，父提交 `1dcb5ff2f9075535230ed2fe8a49159b09564907`）。
- 本地 annotated tag：`v0.6.3`（tag 对象 `980b5c6316bae8788d25f534fba3d67b68ab8d61` → 提交 `560a28818bd9621d9b55ceedb2c37558c844fb5b`）。
- GitHub 远端同步（Git Data API，`.csiv/s26-push.sh` / `.csiv/github-push-api-s26.py`）：初始发布上传 43 个 blob，tree `6cce3caafd912146e96442c6b37e6fa432367705` 与本地一致，commit 与本地一致，`main` `1dcb5ff` → `560a288`，远端 tag `v0.6.3` 创建指向 `560a288`；发布后回写 followup 上传 2 个 blob，tree `6662066040a0b022bf07a74b5ebd9240a91c1873` 与 commit `0671fda7e641f52e686ce7b5ea3e78c7d6f4945c` 一致，`main` → `0671fda`，tag `v0.6.3` 已存在指向 `560a288`（`.csiv/s26-push-followup-out.txt`）。
- `moon publish`（`.csiv/s26-publish.sh` / `.csiv/s26-publish-out.txt`）：exit 0；`walkzzz-opforge-0.6.3.zip` 打包与解包校验 `Check passed`；`Server status: 200 OK`。