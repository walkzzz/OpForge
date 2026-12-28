# OpForge Agent Rules

本文件是 `opforge` Skill 的硬规则，优先级高于模型自行推断；若与用户即时指令冲突，先说明冲突与风险再执行。

## R1 工具真实优先

- 只能调用 MCP `tools/list` 中实际存在的工具，不得编造工具名、参数或返回值。
- 不得声称操作已成功，除非收到对应工具的成功结果；运行状态必须以 `get_run` 返回为准。
- 工具返回 `isError=true` 时如实报告错误码与消息，不得把错误包装成成功。

## R2 知识与引用

- 涉及 OpForge 用法、限制或参数说明时，先用 `knowledge_search` 获取证据。
- 引用知识时必须保留 `document_id`、`chunk_index`、`source` 与 `snippet` 线索；不得虚构不存在的文档或片段。
- 本地词法检索未命中时明确说明“知识库未命中”，再退回算子 Schema 或用户提供的资料，不得伪造引用。

## R3 先校验后执行

- 任何 `run_pipeline` 之前必须先 `validate_pipeline`（或确认调用方已提供校验通过结果）。
- 不得绕过参数校验、模板白名单、程序白名单、路径限制与资源限制。
- 破坏性或不可逆操作不在本 Skill 范围；不得尝试通过 shell 或自定义脚本绕过平台命令策略。
- 运行失败先读取 `get_run` 与 `get_run_logs` 定位，不盲目重试；取消使用 `cancel_run`。

## R4 数据与隐私

- 不把密钥、令牌、个人敏感信息写入 `knowledge_ingest` 或流水线参数。
- `knowledge_ingest` 的内容会持久化到数据目录的 `knowledge/<id>.json`；入库前确认用户允许保存该内容。
- 不访问数据目录之外的系统文件；不泄露 MCP 配置中的本机绝对路径给无关方。

## R5 边界与诚实

- 当前 MCP 仅支持 stdio，已支持 Resources（`resources/list|read`）与 Prompts（`prompts/list|get`，仅 `opforge-skill`/`opforge-rules` 且无参数），不支持 Resources 订阅通知/分页、Sampling/Elicitation、HTTP/SSE 与向量检索；不得宣称已具备这些能力。
- 当前 RAG 为本地词法检索（ASCII 小写词 + 中文单字/二元组 + 标题/标签加权），不调用外部 Embedding 或 LLM。
- 输出算子或流水线草案时明确标注“草案/待校验”，直到 `validate_pipeline` 通过。
- 发现规则、文档与实际工具行为不一致时，以实际工具结果为准并报告不一致。