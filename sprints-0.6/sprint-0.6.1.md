# Sprint 24（v0.6.1）：MCP Resources & Prompts

- 规格包：`specs/024-sprint-0.6.1-mcp-resources-prompts/`
- 档位：M（扩展 `mcp` 协议/服务、交付配置与文档；新增 MCP 方法为 additive；不改既有 13 工具、算子/流水线/运行语义与 `SCHEMA_VERSION="1.0"`）
- 基线：v0.6.0（`e0e1205fa2f8d11e1699b277440d4ca0aa1e13dd`，tag `v0.6.0` → `4f39e16`）
- 路线图：`roadmap-0.6.md`（Sprint 24；0.6.x Agent 能力主线）
- 收口日期：2026-12-28

## 交付

1. **能力协商与协议方法**（`mcp/protocol.mbt`、`mcp/server.mbt`）：
   - `initialize.capabilities` 新增 `resources { "subscribe": false, "listChanged": false }`、`prompts { "listChanged": false }`，保留 `tools`；instructions 提及 resources/prompts。
   - `dispatch_method` 新增 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`；新增 JSON-RPC 错误码 `RPC_RESOURCE_NOT_FOUND = -32002`。
2. **Resources**（`mcp/resources.mbt`，新增）：
   - 两类白名单 URI：`opforge://knowledge/<id>`（持久化知识，`text/plain`，`name="knowledge:<id>"`、title/description 取文档）；`opforge://knowledge/file/<filename>`（随包 `knowledge/*.md`，`text/markdown`、title 取首个 `# ` 标题、扁平安全文件名规则 `^[A-Za-z0-9._-]+\.md$`、非 `.` 开头、不含 `..` 且过 `is_safe_component`）。
   - `resources/list` 先持久化（id 升序）后随包（文件名升序）；缺失 `knowledge/` 返回空随包部分；`resources/read` 返回标准 `contents` 原文；未知/不安全/缺失/路径穿越返回 -32002，参数非法返回 -32602，内部读取失败返回 -32603。
   - Agent 根目录：`OPFORGE_AGENT_ROOT`（trim 后非空）否则 `@env.current_dir()`；`mcp/moon.pkg` 主程序引入 `moonbitlang/core/async/fs`。
3. **Prompts**（`mcp/resources.mbt`）：
   - `prompts/list` 固定顺序 `opforge-skill`、`opforge-rules`；`prompts/get` 直接读取 `<agent_root>/skills/opforge/{SKILL.md,rules.md}` 原文，返回 `messages: [{role:"user", content:{type:"text", text}}]`，不复制为第二源码。
   - `arguments` 仅接受省略/null/空对象；非对象、非空对象与未知 prompt 返回 -32602；缺失提示词文件返回 -32603。
4. **交付包与文档**：
   - `skills/opforge/mcp.json` 增加 `cwd` 与 `env.OPFORGE_AGENT_ROOT` 占位示例；`skills/opforge/SKILL.md`、`rules.md` 与 `knowledge/{mcp-tools,opforge-overview,agent-rules}.md` 同步 Resources/Prompts；`docs/agent.md`、`docs/mcp.md` 增加 URI、提示词、错误码与接入步骤；`docs/known-issues.md` 登记边界；`README.mbt.md`、`CHANGELOG.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`、`roadmap-0.6.md` 同步。
5. **测试与 e2e**：
   - `mcp/mcp_wbtest.mbt` 新增 2 个测试（capabilities 独立测试；Agent 根资源/提示词 6 组场景由单个 async test 顺序执行以避免进程级 `OPFORGE_AGENT_ROOT` 并发串用），mcp 22/22；既有 20 个测试全保留。
   - `scripts/e2e.sh` MCP stdio 段 initialize 检查 resources/prompts，新增 id18–25（resources/list、read 持久化与随包、prompts/list、prompts/get rules、缺失资源 -32002、未知 prompt -32602、路径穿越 -32002）。
   - `backend/remote_task_api_wbtest.mbt` 仅提高测试租约时序容忍度（非过期语义用例 60000→300000ms，保留短租约过期用例）。
6. **文档与版本**：新增 `specs/024/`、`docs/quality/sprint-0.6.1.md`、`sprints-0.6/sprint-0.6.1.md`；版本 `moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` 升至 `0.6.1`，`cmd/main/main_wbtest.mbt` 前缀为 `opforge 0.6.`；`moon info && moon fmt` 完成，`.mbti` 仅新增 `RPC_RESOURCE_NOT_FOUND` 与版本字符串变更。

## 验证（详见 specs/024 verification.md）

- `moon check --deny-warn --target all` exit 0；native **428/428**（基线 426，+2）；wasm 155/155；wasm-gc 155/155；js 157/157
- 业务覆盖 **6385/7353 = 86.84%**（基线 6202/7161 = 86.61%，+0.23pp；floor 80% PASS）；全仓 7122/8090
- 复杂度 63 文件/902 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**
- cΔ：self-test PASS；WORKTREE **94.40%**（118/125，4 个产品文件：`mcp/protocol.mbt`、`mcp/resources.mbt` 114/121、`mcp/server.mbt` 4/4、`shared/version.mbt`）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（含 id18–25 Resources/Prompts 正负向断言，`e2e completed successfully`）
- 定向变异：对新增 Resources/Prompts 逻辑手工定向变异 **6/6 KILLED**（-32002 错误码、忽略随包列表、`..` 文件名校验、prompts 空参数校验、agent root trim、随包读取 MIME），恢复后 sha256 一致、全量测试全绿；首轮 1 存活 3 INVALID 的断言补强记录在质量报告 §3，未做全文件穷尽变异
- CSIV：`doctor.sh` DOCTOR PASS；成熟度 M1/gate_fit 有效；`sync_publish --mode auto` 返回 `same-version-different-content`（本地/远端 1.50.1，已知限制，不重发不升版）；设计过程台账、复盘、度量与 6 条问题关闭见 `docs/quality/sprint-0.6.1.md` 与 `specs/024/verification.md`

## 发布

- 主提交 `84d5339fb2379ffb588d6199e7e42dea799ca585`，本地 annotated tag `v0.6.1`（`4e485a38971e16bf30ac285d7bcc2c8a61e19cab` → `84d5339`）；GitHub Git Data API 外发（33 blobs，tree/commit 与本地一致，`main` → `84d5339`，tag `v0.6.1` 创建指向 `84d5339`）并经 `origin/main` 同步；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/024-sprint-0.6.1-mcp-resources-prompts/verification.md`）。

## 已知边界

- Resources 仅列出/读取两类白名单 URI，不支持 `resources/subscribe`、变更通知、分页 cursor、`resources/templates/list`、二进制资源/Blob 与 HTTP/SSE 传输。
- Prompts 固定 `opforge-skill`、`opforge-rules` 两项且不接受参数；不提供参数化提示词模板或采样。
- Agent 根目录由 `OPFORGE_AGENT_ROOT` 或当前工作目录决定，部署到独立安装目录时需显式配置；否则随包知识/提示词返回空或缺失错误。
- 既有 13 个 MCP 工具、知识 schema、算子/流水线/运行行为与 `SCHEMA_VERSION="1.0"` 保持不变；知识库 REST/CLI 管理入口与外部 Embedding/LLM 不在本 Sprint。