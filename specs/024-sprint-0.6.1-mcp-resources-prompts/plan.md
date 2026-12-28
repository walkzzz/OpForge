# Sprint 24（v0.6.1）计划：MCP Resources & Prompts

## 结构

- `mcp/protocol.mbt`：新增 `RPC_RESOURCE_NOT_FOUND`；`initialize_result` capabilities/instructions 增补 resources/prompts。
- `mcp/resources.mbt`（新增）：
  - `resolve_agent_root()`：`OPFORGE_AGENT_ROOT` 优先，否则 `@env.current_dir()`。
  - `resource_definitions(data_dir, agent_root)`：持久化知识 + `knowledge/*.md` 随包知识生成 MCP Resource 列表。
  - `read_resource(data_dir, agent_root, uri)`：解析两类 URI、校验文件名/id、原子读取内容，返回 `contents`。
  - `prompt_definitions()`、`get_prompt(agent_root, name, arguments)`：Skill/Rules 提示词定义与消息组装。
  - 安全辅助：`is_safe_markdown_name`、`markdown_title`、URI 前缀常量。
- `mcp/server.mbt`：`dispatch_method` 接入四个新方法；错误码使用 `-32002`/`-32602`/`-32603`。
- `mcp/mcp_wbtest.mbt`：新增测试夹具 `with_agent_root` 与 4 个测试（capabilities/list/read/prompts/root 解析）；保持既有 20 个测试通过。
- `scripts/e2e.sh`：在既有 MCP 知识段后追加 resources/prompts 场景（使用仓库根作为 agent root）。
- 交付/文档：`skills/opforge/{mcp.json,SKILL.md,rules.md}`、`knowledge/{mcp-tools,agent-rules}.md`、`docs/{agent,mcp,known-issues,architecture,sdd,design-process-overview,quality/sprint-0.6.1}.md`、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.6.md`、`sprints-0.6/sprint-0.6.1.md`、`specs/024/...`。

## 任务顺序（TDD）

1. T01 规格/计划/任务卡。
2. T02 写失败测试：capabilities、resources/list、resources/read、prompts/list/get、agent root（RED，真实运行看到失败）。
3. T03 实现协议/资源/提示词最小代码（GREEN）。
4. T04 更新 e2e、交付包与文档/版本（保持测试绿）。
5. T05 全量门禁 + 覆盖率 + 复杂度 + cΔ + e2e。
6. T06 定向变异（新增逻辑至少 4 项）+ 恢复源文件与复绿。
7. T07 CSIV 问题台账/设计过程/复盘/度量/成熟度。
8. T08 提交、tag `v0.6.1`、GitHub 外发、`moon publish`、发布后回写与状态收口。

## 测试清单（先写测试，后实现）

- 白盒：
  - initialize 结果 capabilities 含 `tools`/`resources`/`prompts`，instructions 含 resources/prompts 关键词；协议版本仍可协商。
  - resources/list：空 data_dir + 临时 agent root（`knowledge/a.md`、`knowledge/b.md`）→ 仅两个随包资源且按文件名排序；ingest `kb-res` 后出现 `opforge://knowledge/kb-res` 与 `knowledge/file/a.md`，顺序持久化先、随包后；字段非空、MIME 正确、title 取 Markdown 首标题；缺失 `knowledge/` 目录时随包为空且不报错；非法 params（字符串/数字）返回 -32602。
  - resources/read：读取持久化资源文本与随包资源文本；缺失 uri→-32602；非对象 params→-32602；未知 scheme→-32002；路径穿越 `opforge://knowledge/file/../SKILL.md`→-32002；不安全 id `opforge://knowledge/..%2F..` 或 `opforge://knowledge/bad/id`→-32002；不存在的 id/文件→-32002。
  - prompts/list：固定两个名称/顺序/字段；非法 params→-32602。
  - prompts/get：`opforge-skill` 与 `opforge-rules` 返回 fixture 原文于 `messages[0].content.text`，`role=user`、`type=text`；`arguments={}` 接受；未知名称→-32602；空名称/缺参数/非对象→-32602；非空 arguments 或非对象 arguments→-32602；agent root 缺文件→-32603。
  - resolve_agent_root：设置 `OPFORGE_AGENT_ROOT`（含首尾空格）返回 trim 值；取消后返回 current_dir。
- e2e（真实 MCP 子进程，仓库根 cwd）：
  - `resources/list` 包含 `opforge://knowledge/kb-e2e` 与 `opforge://knowledge/file/mcp-tools.md`；
  - `resources/read` 持久化返回 “Second chunk explains”，随包返回 “OpForge MCP 工具参考”/“knowledge_ingest”；
  - `prompts/list` 含 `opforge-skill` 与 `opforge-rules`；
  - `prompts/get` `opforge-rules` 返回 “R1 工具真实优先”；
  - `resources/read` 不存在资源返回 `-32002`；`prompts/get` 未知 prompt 返回 `-32602`。

## 风险与回滚

- 风险：文件路径读取穿越；通过严格 URI 白名单（两类前缀、安全文件名/id、只拼固定子目录）控制，并写负向测试。
- 风险：agent root 不确定；用 `OPFORGE_AGENT_ROOT` 显式配置 + cwd 回退，`mcp.json` 提供示例，文档说明。
- 风险：既有客户端只认 tools 能力；capabilities 新增字段为 additive，既有 13 工具与协议握手保持不变。
- 回滚：撤销新增方法/能力声明与 `mcp/resources.mbt`、e2e 新增段、交付与文档更新，降回 0.6.0；知识数据目录与 schema 不变，无需迁移。

## 验收与证据

- AC1–AC7 见 `spec.md`；验证记录写 `verification.md`，质量报告写 `docs/quality/sprint-0.6.1.md`。
- 门禁按既有脚本口径：`moon info/fmt/check --deny-warn --target all`、`moon test --deny-warn --target all`、`scripts/coverage-gate.sh`、`tools/quality complexity`、`scripts/diff-coverage-gate.py`、`scripts/e2e.sh`、定向变异脚本。