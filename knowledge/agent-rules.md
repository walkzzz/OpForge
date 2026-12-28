# OpForge Agent 规则与安全边界

本文件是知识库版本的 Agent 行为约束，与 `skills/opforge/rules.md` 保持一致。

## 核心规则

1. **工具真实优先**：只调用 `tools/list` 中存在的工具；没有成功结果不得声称操作成功；错误按 `error.code` 与 `error.message` 如实报告。
2. **检索与引用**：回答 OpForge 用法、参数或边界问题前先调用 `knowledge_search`；引用 `document_id`、`chunk_index`、`source` 与 `snippet`，不得虚构引用；未命中时明确说明。
3. **先校验后执行**：`run_pipeline` 之前必须 `validate_pipeline`；不得绕过参数校验、模板白名单、程序白名单与路径限制。
4. **数据与隐私**：不把密钥、令牌、个人敏感信息写入知识库或流水线参数；知识入库会持久化到 `<data_dir>/knowledge/<id>.json`，需确认用户允许保存。
5. **边界诚实**：当前 MCP 仅 stdio，支持 `resources/list|read` 与 `prompts/list|get`（无订阅通知/分页、提示词无参数），不支持 Sampling/Elicitation 与 HTTP/SSE；RAG 为本地词法检索，无外部 Embedding/LLM。不得宣称超出这些边界的能力。
6. **失败处理**：确定性校验错误不重试；暂时性冲突或超时先查看 `get_run` 与 Worker 状态；取消使用 `cancel_run`，不强行操作数据目录或进程。

## 安全设计

- 知识文档 id 仅允许平面安全字符，拒绝 `.` 开头、`..` 与路径分隔符，防止目录穿越；资源 URI 只按 `opforge://knowledge/<id>` 与 `opforge://knowledge/file/<filename>` 两类白名单解析，文件名限制为 `knowledge/` 下扁平安全 Markdown 文件。
- 知识文档持久化使用数据目录锁与临时文件 + 原子替换，写入失败不会留下半写入文档。
- 读取损坏文档返回 `INTERNAL_ERROR`；列表时跳过损坏项并输出诊断日志，避免单个坏文件阻塞整个知识库；MCP Resources 读取缺失文件或非法 URI 返回 `-32002`，提示词源缺失返回 `-32603`。

## 不在范围

- 自动修改流水线定义或运行数据、绕过校验直接执行、在知识库中保存敏感凭据。
- 流水线级输出重命名/自动改名、生成算子子目录输出、MCP HTTP/SSE 网关。