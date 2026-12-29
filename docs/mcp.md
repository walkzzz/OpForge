# MCP 服务端接入文档（v0.1.8 起，v0.2.2 增补 Worker 工具，v0.6.0 增补知识库/RAG 工具，v0.6.1 增补 Resources/Prompts，v0.6.2 增补工作流建议，v0.6.3 增补 grounded answer/混合检索，v0.7.0 增补知识库分页/标签过滤与删除，v0.7.1 增补知识库批量删除与统计，v0.7.2 增补知识库导出与导入，v0.7.3 增补知识库按标签清理与清空）

opforge 提供标准 MCP（Model Context Protocol）服务端，通过 **JSON-RPC 2.0 over stdio** 暴露算子查询、流水线校验、异步运行、状态/日志查询、取消、Worker 状态、本地知识库/RAG/grounded answer/混合检索工具，以及知识 Resources 与 Skill/Rules Prompts，供大模型/Agent 与标准 MCP 客户端调用。

协议契约见 [specs/008-sprint-0.1.8-mcp-server/contracts/mcp.md](../specs/008-sprint-0.1.8-mcp-server/contracts/mcp.md)。

## 1. 构建与启动

```bash
moon build mcp --target native
# 产物：_build/native/debug/build/mcp/mcp.exe（Windows）/ mcp（Linux/macOS）
./_build/native/debug/build/mcp/mcp.exe --help
./_build/native/debug/build/mcp/mcp.exe --version
```

数据目录：

```bash
./_build/native/debug/build/mcp/mcp.exe --data-dir data
# 或：OPFORGE_DATA_DIR=data ./_build/native/debug/build/mcp/mcp.exe
# 缺省 data；与 HTTP 后端/CLI 共用同一数据目录
```

启动时加载 `operators.json`，空库默认写入示例算子（设置 `OPFORGE_NO_SEED=1` 关闭）。stdout 仅输出 JSON-RPC 协议行；启动/种子/诊断与结构化工具调用日志全部写 stderr（`OPFORGE_LOG_LEVEL` 可配置 `debug/info/warn|warning/error`，默认 `info`）。协议行同样受 JSON 大小/深度限制（默认 1 MiB / 64 层），超限返回 `-32700` Parse error（id null）并继续处理后续行。非法/不兼容 `schema_version` 的算子快照会备份为 `operators.json.corrupt` 后以空库继续。

## 2. 标准 MCP 客户端配置

```json
{
  "mcpServers": {
    "opforge": {
      "command": "/absolute/path/to/opforge/_build/native/debug/build/mcp/mcp.exe",
      "args": ["--data-dir", "/absolute/path/to/opforge/data"],
      "cwd": "/absolute/path/to/opforge",
      "env": {
        "OPFORGE_AGENT_ROOT": "/absolute/path/to/opforge"
      }
    }
  }
}
```

Windows 路径请使用 `mcp.exe` 绝对路径；无 `--data-dir` 参数时使用 `OPFORGE_DATA_DIR` 环境变量或默认 `data`。`cwd` 与 `OPFORGE_AGENT_ROOT` 用于定位随包 `knowledge/*.md` 与 `skills/opforge/{SKILL.md,rules.md}`（`OPFORGE_AGENT_ROOT` 优先，否则当前工作目录；指向 OpForge 仓库根）。若客户端不支持 `cwd`，只设置 `env.OPFORGE_AGENT_ROOT` 即可。建议同一时间只有一个写入进程操作同一数据目录（跨进程写入后重启服务以刷新算子快照）。

## 3. 协议方法

| 方法 | 说明 |
| --- | --- |
| `initialize` | 返回协商后的 `protocolVersion`（支持 `2025-06-18`/`2025-03-26`/`2024-11-05`，未知回落 `2025-06-18`）、`capabilities.{tools,resources,prompts}`、`serverInfo {name:"opforge", version}`、`instructions` |
| `notifications/initialized` | 通知，无响应 |
| `ping` | 返回 `{}` |
| `tools/list` | 返回 22 个工具定义与输入 JSON Schema（`additionalProperties:false`） |
| `tools/call` | 调用工具，返回 `{content:[{type:"text", text}], isError}` |
| `resources/list` | 返回持久化知识资源与随包 `knowledge/*.md` 资源（见 §5） |
| `resources/read` | 按 URI 读取知识资源原文并返回 `{contents:[{uri,mimeType,text}]}`（见 §5） |
| `prompts/list` | 返回 `opforge-skill` 与 `opforge-rules` 提示词定义（见 §5） |
| `prompts/get` | 返回指定提示词的 MCP 消息（原文为 Skill/Rules 文件内容，见 §5） |

错误映射：

- 非法 JSON → JSON-RPC error `-32700`（id null）；非对象/缺 `jsonrpc:"2.0"`/缺 `method`/非法 id → `-32600`；
- 未知方法 → `-32601`；`tools/call` 缺名称/未知工具/params 非对象、`resources/read` 缺 `uri`、`prompts/get` 参数非法或未知提示词 → `-32602`；内部异常 → `-32603`；
- 资源不存在/无法识别/非法文件名或路径穿越 → `-32002`（`RPC_RESOURCE_NOT_FOUND`）；
- 工具参数/业务错误 → `result.isError=true`，`content[0].text` 为 `{"error":{"code","message"}}` JSON 字符串（code 为规范错误码如 `VALIDATION_ERROR`/`NOT_FOUND`/`CONFLICT`）。

## 4. 工具说明

### 4.1 `list_operators`

按条件列出算子（与 `GET /api/v1/operators` 同语义）。

参数（均可选）：`category`、`modality`、`status`（`draft|active|deprecated`）、`tag`、`keyword`、`page`（默认1，≥1）、`page_size`（默认20，1..100）。

返回 `OperatorListResult` JSON：

```json
{"items":[{"id":"text.length","version":"1.0.0","name":"Text Length","status":"Active","category":"text","modalities":["text"],"...":"..."}],"total":1,"page":1,"page_size":20}
```

### 4.2 `get_operator`

参数：`id`（必填）、`version`（可选，缺省取 active 版本）。

返回 `{operator, params_schema}`：`operator` 为完整 `OperatorDescriptor`；`params_schema` 由 `ParamSpec` 派生的 JSON Schema：

```json
{
  "operator": {"id": "text.length", "version": "1.0.0", "...": "..."},
  "params_schema": {
    "type": "object",
    "properties": {
      "text": {"type": "string", "description": "Input text"},
      "max_chars": {"type": "integer", "description": "Maximum chars", "default": 1000, "minimum": 1, "maximum": 100000}
    },
    "required": ["text"],
    "additionalProperties": false
  }
}
```

ParamSpec 类型映射：String→`string`、Int→`integer`、Float→`number`、Bool→`boolean`、Enum→`string`+`enum`、Path→`string`+`format:"path"`、Json→无 type 限制；附加 description/default/minimum/maximum。

### 4.3 `validate_pipeline`

参数：`pipeline`（内联流水线定义对象）与 `pipeline_id`（已保存流水线）二选一且仅一个。

返回 `ValidationReport`：`{valid, errors:[{code,step_id?,field?,message,severity}], warnings:[...]}`。无效流水线仍为成功工具结果，`valid:false`；`pipeline_id` 不存在为 `isError` `NOT_FOUND`。

### 4.4 `run_pipeline`

参数：`pipeline`/`pipeline_id` 二选一；可选 `run_id`（缺省自动生成）、`timeout_ms`（步骤超时，>0）、`run_timeout_ms`（整运行超时，>0）、`max_retries`（≥0，默认0）、`max_parallel_steps`（≥1，默认1=串行；同一并行分组内最多并发执行的独立步骤数，0.2.1 增补）、`worker_id`（字符串，可选；将运行归属到已注册 Worker，0.2.2 增补）。

行为：校验参数与流水线、构建执行计划、提交并持久化 Pending 运行记录，随后后台异步执行；立即返回：

```json
{"run_id":"run-...","pipeline_id":"pipeline-...","status":"pending"}
```

随后使用 `get_run` 轮询；重复 `run_id` 返回 `isError` `CONFLICT`；流水线校验失败返回 `VALIDATION_ERROR`。带 `worker_id` 时在提交前做准入：未知 worker 返回 `NOT_FOUND`，Offline（心跳超时）worker 返回 `CONFLICT`；准入通过后运行记录 stamp `worker_id`，执行仍由本地引擎完成。

### 4.5 `get_run`

参数：`run_id`（必填）。返回 `RunRecord`（状态 `Pending|Running|Succeeded|Failed|Cancelled`、步骤、错误摘要、时间戳等）。不存在返回 `NOT_FOUND`。

### 4.6 `get_run_logs`

参数：`run_id`（必填）、`step_id`（可选，返回步骤日志）、`offset`（可选，≥0，默认0）。返回 `LogChunk`：

```json
{"run_id":"run-1","offset":0,"next_offset":123,"content":"[attempt 1] step 'count' started\n...","eof":true}
```

### 4.7 `cancel_run`

参数：`run_id`（必填）。校验存在后写入取消标记并返回当前 `RunRecord`；后台执行器停止进程并落盘 `Cancelled`，步骤状态与日志体现取消。不存在返回 `NOT_FOUND`。

### 4.8 `worker_list`（0.2.2）

参数：无（`{}`，拒绝未知字段）。返回 `Array[WorkerDescriptor]`，`status` 为读时派生（`Active`/`Offline`）。与 `GET /api/v1/workers` 同语义。Worker 注册/摘除经 API/CLI，不经 MCP。

### 4.9 `worker_heartbeat`（0.2.2）

参数：`worker_id`（必填）。刷新心跳（`last_heartbeat_at=now`、`status=Active`）并返回描述符；未知 worker 返回 `NOT_FOUND`，缺 `worker_id` 返回 `VALIDATION_ERROR`。与 `POST /api/v1/workers/{id}/heartbeat` 同语义。

### 4.10 `knowledge_ingest`（0.6.0）

参数：`title`（必填，1..200 字符）、`content`（必填，1..200000 字符）；可选 `id`（1..128 字符 `[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`）、`source`（≤500 字符）、`tags`（`string[]`，最多 20 个、每个 1..64 字符）。

行为：校验后写入 `<data_dir>/knowledge/<id>.json`（`schema_version="1.0"`）并返回 `KnowledgeDocument`；缺省 `id` 自动生成 `kb-<now_ms>`（碰撞追加 `-2` 等后缀）；同 id 重入库保留 `created_at_ms`、更新 `updated_at_ms` 与内容。重复入库/未知参数/非法字段返回 `VALIDATION_ERROR`。

### 4.11 `knowledge_search`（0.6.0）

参数：`query`（必填，非空且 ≤1000 字符）、`limit`（可选，1..20，默认 5）。

行为：读取全部知识文档，按本地词法打分（正文命中 1.0、标题命中 2.0、标签命中 1.5，重复命中小幅加权）分块排序，返回 `KnowledgeSearchResult`：

```json
{"query":"knowledge search","hits":[{"document_id":"kb-1","title":"OpForge MCP","source":"knowledge/mcp.md","chunk_index":0,"score":3.5,"snippet":"..."}],"total_documents":1,"total_chunks":2}
```

### 4.12 `knowledge_list`（0.6.0；0.7.0 增补分页/标签过滤）

参数：均可选 `page`（整数，1..100000，默认 1）、`page_size`（整数，1..100，默认 20）、`tag`（非空 1..64 字符，按文档 tags 精确过滤后再分页）；拒绝未知字段与错误类型。三者均缺省时保持旧行为返回按 id 升序的 `Array[KnowledgeDocument]`；任一存在时返回 `KnowledgeListPage` 对象：`{documents,total,page,page_size,has_more}`，其中 `total` 为过滤后的匹配总数。非法 page/page_size/tag 返回 `isError` `VALIDATION_ERROR`。损坏文档仍跳过并向 stderr 输出诊断，不阻塞其余文档。

### 4.13 `knowledge_get`（0.6.0）

参数：`id`（必填）。返回单个 `KnowledgeDocument` 全文与元数据；不存在返回 `NOT_FOUND`，非法 id 返回 `VALIDATION_ERROR`，损坏文档返回 `INTERNAL_ERROR`。

### 4.14 `suggest_pipeline`（0.6.2）

参数：`target`（必填，1..500 字符）；可选 `pipeline_id`（安全 id，默认 `suggested-pipeline`）、`name`、`max_operators`（1..4，默认 3）、`max_evidence`（1..20，默认 5）。重复/未知参数或越界返回 `VALIDATION_ERROR`。

行为：只读聚合三类证据并返回 `PipelineSuggestion`（与 `POST /api/v1/pipelines/suggest` 共用 `@runtime.suggest_pipeline_from_store`，同一数据目录与参数返回完全相同的 `data`）：
1. `operator_evidence`：对 Active 算子按目标分词匹配 id/name/category/tags/description 打分，优先 Builtin 后按 id 升序决胜；自动为必填无默认参数生成合法草案值。
2. `composition_evidence`：对已保存流水线运行组合挖掘，仅保留全部算子活跃且与目标相关的有序组合，按得分/支持度排序并标注 `selected`。
3. `knowledge_evidence`：复用本地 RAG 检索返回引用片段 `KnowledgeSearchHit`。

`pipeline` 为未保存草案，可直接 `validate_pipeline` 后 `run_pipeline`（或 `pipeline validate` / `save` 再运行）；无匹配活跃算子返回 `VALIDATION_ERROR`。草案不自动持久化。

### 4.15 `knowledge_answer`（0.6.3）

参数：`question`（必填，非空且 ≤1000 字符）、`limit`（可选，1..20，默认 5；拒绝未知/重复参数）。

行为：与 `POST /api/v1/knowledge/answer` 共用 `@runtime.answer_knowledge_question`。先按 `question` 检索本地知识片段；无命中返回固定本地回答与 `warnings`；未配置外部 LLM 时返回 `provider="local-extractive"` 的抽取式引用回答；显式配置 `OPFORGE_LLM_PROVIDER=openai-compatible` 时调用 `<OPFORGE_LLM_BASE_URL>/chat/completions` 并返回 `provider`、`model` 与模型回答。返回 `KnowledgeAnswer`：`question`、`answer`、`provider`、`model`（可空）、`citations[]`（`KnowledgeSearchHit`）、`warnings[]`。外部适配器错误映射为 `isError` `INTERNAL_ERROR`，不静默回退。

### 4.16 `knowledge_hybrid_search`（0.6.3）

参数：`query`（必填，非空且 ≤1000 字符）、`limit`（可选，1..20，默认 5）、`alpha`（可选，0..1，默认 0.5；`0` 为纯词法）。

行为：与 `POST /api/v1/knowledge/hybrid-search` 共用 `@runtime.search_knowledge_hybrid`。返回 `KnowledgeSearchResult`；每条 hit 的 `score` 为 `词法分 + alpha * 4.0 * dense`，其中 `dense = 2*dot(a,b)/(||a||²+||b||²)`，向量来自确定性 64 维 hashed embedding（词 token 权重 1.0 + ASCII 长度≥4 的 3-gram 权重 0.5）。排序按融合分降序、`document_id`/`chunk_index` 升序决胜。既有 `knowledge_search` 行为不变。

### 4.17 `knowledge_delete`（0.7.0）

参数：`id`（必填，知识文档 id；拒绝未知/重复参数）。行为：与 `DELETE /api/v1/knowledge/{id}` 共用 `@runtime.delete_knowledge_document`，在数据目录锁内加载并删除 `<data_dir>/knowledge/<id>.json`，成功返回被删除的 `KnowledgeDocument`；不存在返回 `isError` `NOT_FOUND`，非法 id 返回 `VALIDATION_ERROR`。删除后文档不再出现在 `knowledge_list`、`knowledge_search`、`knowledge_hybrid_search`、`knowledge_answer` 引用与 `opforge://knowledge/<id>` 资源中；已保存流水线/运行记录不回溯修改。

### 4.18 `knowledge_batch_delete`（0.7.1）

参数：`ids`（必填，1..100 个唯一合法知识文档 id 的字符串数组；拒绝未知/重复参数与错误类型/非字符串元素）。行为：与 `POST /api/v1/knowledge/batch-delete` 共用 `@runtime.batch_delete_knowledge_documents`，先做 shared 校验（空数组、超过 100、重复 id、非法 id 返回 `isError` `VALIDATION_ERROR`，不删除任何文档），随后在单次数据目录锁内按请求顺序删除已存在文档并收集缺失 id。返回 `KnowledgeBatchDeleteResult`：`{deleted_documents,missing_ids,deleted_count,missing_count}`；缺失 id 只进入 `missing_ids` 而非 `isError`，部分缺失视为成功且不回滚已删项。结果与 REST 相同，删除后各入口一致不可见。

### 4.19 `knowledge_stats`（0.7.1）

参数：无；仅接受空对象或省略 `arguments`，未知字段返回 `isError` `VALIDATION_ERROR`。行为：与 `GET /api/v1/knowledge/stats` 共用 `@runtime.get_knowledge_stats`，复用列表读取（损坏文档跳过并告警）后返回 `KnowledgeStats`：`{document_count,chunk_count,tag_count,tags}`，其中 `tags` 为 `{tag,document_count}` 数组，同一文档内重复 tag 只计一次，按 tag 字典序升序。

### 4.20 `knowledge_export`（0.7.2）

参数：可选 `tag`（字符串，trim 后 1..64 字符，精确匹配文档 tags；省略导出全部），仅接受 `tag` 一个字段，未知参数/错误类型返回 `isError` `VALIDATION_ERROR`。行为：与 `GET /api/v1/knowledge/export[?tag=]` 共用 `@runtime.export_knowledge_bundle`，先校验/规范化标签，再复用列表读取（跳过损坏文档、按 id 升序）构造 `KnowledgeExportBundle`：`{bundle_version:"1.0",document_count,documents}`。返回载荷与 REST `data` 相同，可原样 JSON 序列化后交给 `knowledge_import`。

### 4.21 `knowledge_import`（0.7.2）

参数：`bundle`（必填 JSON 对象，`KnowledgeExportBundle`；缺失/`null`/非对象/字段类型错误返回 `isError` `VALIDATION_ERROR`）、`overwrite`（可选布尔，缺省 false；非布尔值返回 `VALIDATION_ERROR`）；仅接受这两个字段并拒绝未知参数。行为：与 `POST /api/v1/knowledge/import` 共用 `@runtime.import_knowledge_bundle`；先整包校验 `bundle_version="1.0"`、`document_count==documents.length()`、文档数 1..100、逐文档 `schema_version`/合法 id/时间戳/`title`/`source`/`tags`/`content`/`chunk_count` 及包内 id 唯一，任一失败整包返回 `VALIDATION_ERROR` 且不写入任何文件；校验通过后在单次数据目录锁内按包内顺序处理：不存在 id 原子写入并进入 `imported_documents`，已存在且 `overwrite=false` 进入 `skipped_existing_ids`，`overwrite=true` 原子覆盖（可修复同 id 损坏文件）并进入 `imported_documents`。返回 `KnowledgeImportResult {imported_documents,skipped_existing_ids,imported_count,skipped_count}`，与 REST `data` 相同。

### 4.22 `knowledge_purge`（0.7.3）

参数：可选 `tag`（字符串，trim 后 1..64 字符，精确匹配文档 tags；省略清空全部可读文档）、`dry_run`（可选布尔，缺省 false）、`confirm`（可选布尔，缺省 false）；仅接受这三个字段，未知参数/错误类型返回 `isError` `VALIDATION_ERROR`。行为：与 `POST /api/v1/knowledge/purge` 共用 `@runtime.purge_knowledge_documents`；`dry_run=true` 只扫描返回命中 id、不删文件不加锁，允许省略 `confirm`；实际删除要求 `confirm=true`，否则 `VALIDATION_ERROR` 且零删除。扫描跳过损坏 `.json` 并计入 `skipped_corrupt_count`，损坏文件不被删除。返回 `KnowledgePurgeResult {dry_run,tag,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}`，与 REST `data` 相同；`matched_ids` 按 id 升序，dry-run 的 `deleted_ids=[]`/`deleted_count=0`，实际删除在单次数据目录锁内执行且 `deleted_ids==matched_ids`。

## 5. Resources 与 Prompts（0.6.1）

`initialize` 在 `capabilities` 中声明：

```json
{
  "tools": {"listChanged": false},
  "resources": {"subscribe": false, "listChanged": false},
  "prompts": {"listChanged": false}
}
```

### 5.1 `resources/list`

无需参数或 `{}`，返回 `{resources:[...]}`：

1. 持久化知识文档：`uri = "opforge://knowledge/<id>"`、`name = "knowledge:<id>"`、`title = document.title`、`description = source`（缺省 `"OpForge local knowledge document"`）、`mimeType = "text/plain"`，按 id 升序。
2. 随包知识文档：扫描 `<agent_root>/knowledge/*.md`，`uri = "opforge://knowledge/file/<filename>"`、`name = "knowledge-file:<filename>"`、`title` 取首个 `# ` 标题（否则文件名）、`description = "Shipped OpForge knowledge document"`、`mimeType = "text/markdown"`，按文件名升序。仅列出扁平安全文件名（`^[A-Za-z0-9._-]+\.md$`、不以 `.` 开头、不含 `..`）；`knowledge/` 不存在时该部分为空。

示例：

```json
{"jsonrpc":"2.0","id":10,"method":"resources/list"}
```

```json
{"jsonrpc":"2.0","id":10,"result":{"resources":[{"uri":"opforge://knowledge/kb-demo","name":"knowledge:kb-demo","title":"Demo","description":"OpForge local knowledge document","mimeType":"text/plain"},{"uri":"opforge://knowledge/file/mcp-tools.md","name":"knowledge-file:mcp-tools.md","title":"OpForge MCP 工具与资源参考（17 个工具 + Resources/Prompts）","description":"Shipped OpForge knowledge document","mimeType":"text/markdown"}]}}
```

### 5.2 `resources/read`

参数：`{ "uri": "<uri>" }`（必填非空字符串）。返回 `{contents:[{uri,mimeType,text}]}`，`text` 为知识原文（持久化 `content` 或随包 Markdown 文件全文）。

- `opforge://knowledge/<id>`：`id` 必须满足知识 ID 规则；读取 `<data_dir>/knowledge/<id>.json`，`mimeType = "text/plain"`。
- `opforge://knowledge/file/<filename>`：只读取 `<agent_root>/knowledge/<filename>`，`mimeType = "text/markdown"`；拒绝子目录、`..`、不带 `.md` 或非法字符的文件名。
- 缺 `uri`、空/空白 `uri`、params 非对象 → `-32602`；未知 URI、不安全 URI、缺失文档/文件 → `-32002`；内部读取/解析故障 → `-32603`。

示例：

```json
{"jsonrpc":"2.0","id":11,"method":"resources/read","params":{"uri":"opforge://knowledge/kb-demo"}}
```

```json
{"jsonrpc":"2.0","id":11,"result":{"contents":[{"uri":"opforge://knowledge/kb-demo","mimeType":"text/plain","text":"OpForge knowledge search returns citations."}]}}
```

### 5.3 `prompts/list`

无需参数或 `{}`，固定返回两个提示词：`opforge-skill`（`title = "OpForge Agent Skill"`）与 `opforge-rules`（`title = "OpForge Agent Rules"`），各带 `description`。

### 5.4 `prompts/get`

参数：`{ "name": "opforge-skill" | "opforge-rules", "arguments"?: {} }`。`arguments` 可省略、为 `null` 或空对象；本版本提示词不接受任何参数，非对象或非空对象返回 `-32602`。

- `opforge-skill` 读取 `<agent_root>/skills/opforge/SKILL.md`；`opforge-rules` 读取 `<agent_root>/skills/opforge/rules.md`。
- 返回 `{description, messages:[{role:"user", content:{type:"text", text}}]}`，`text` 为文件原始内容；每次调用实时读盘，无缓存。
- 未知 prompt、空/非字符串 `name`、缺 params 或 params 非对象 → `-32602`；提示词文件缺失/不可读 → `-32603`。

示例：

```json
{"jsonrpc":"2.0","id":12,"method":"prompts/get","params":{"name":"opforge-rules"}}
```

```json
{"jsonrpc":"2.0","id":12,"result":{"description":"OpForge Agent Rules (R1-R5): ...","messages":[{"role":"user","content":{"type":"text","text":"# OpForge Agent Rules\n..."}}]}}
```

### 5.5 Agent 根目录

`agent_root` 取 `OPFORGE_AGENT_ROOT`（trim 后非空）否则当前工作目录；根目录下需存在 `skills/opforge/` 与 `knowledge/`。持久化知识资源只依赖 `--data-dir`，不依赖 `agent_root`。标准客户端配置见 §2 的 `cwd`/`env`。

## 6. 完整对话示例

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"demo","version":"1.0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_operators","arguments":{}}}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_operator","arguments":{"id":"text.length"}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"validate_pipeline","arguments":{"pipeline_id":"pipeline-count-text"}}}' \
  '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"run_pipeline","arguments":{"pipeline_id":"pipeline-count-text","run_id":"run-demo"}}}' \
  '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"get_run","arguments":{"run_id":"run-demo"}}}' \
  '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"get_run_logs","arguments":{"run_id":"run-demo","offset":0}}}' \
  '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-demo","title":"Demo Knowledge","content":"OpForge knowledge search returns citations."}}}' \
  '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"knowledge_search","arguments":{"query":"knowledge citations","limit":5}}}' \
| ./_build/native/debug/build/mcp/mcp.exe --data-dir data
```

`run_pipeline` 返回后按需重复调用 `get_run` 直到终态；取消时调用 `cancel_run` 并继续轮询 `get_run`。

## 7. 与 HTTP 后端共享数据目录

- 共享 `operators.json`、`workers.json`、`pipelines/<id>.json`、`runs/<run_id>/...`、`inputs/` 与 `knowledge/<id>.json`。
- HTTP/CLI 注册的算子、Worker、保存的流水线与运行记录，MCP 重启加载后可见且结果一致（`list_operators`/`worker_list`/`validate_pipeline`/`get_run`/`get_run_logs`）。Worker 注册表每次调用读盘，心跳/摘除跨进程即时可见。
- 知识库每次 `knowledge_list/knowledge_search/knowledge_get/knowledge_export` 读盘，跨进程写入后可直接读取；写入、导入与删除经数据目录锁，写入采用临时文件+原子替换。
- 注意：算子列表为启动时内存快照，跨进程写入后需重启 MCP 才能看到新算子；请避免多进程同时写同一数据目录（沿用既有风险约定）。

## 8. 限制与故障排查

- 仅 stdio 传输；已实现 Resources（仅 `resources/list|read`）与 Prompts（仅 `prompts/list|get`），未实现 Resource 订阅/变更通知、分页 cursor、`resources/templates/list`、二进制 Blob、提示词参数模板与 Sampling/Elicitation。
- `resources/list` 每次调用实时扫描 `<data_dir>/knowledge/` 与 `<agent_root>/knowledge/`；跨进程入库后无需重启即可见，但依赖正确的 `OPFORGE_AGENT_ROOT`/cwd 才能看到随包知识与提示词。
- RAG 为本地词法检索（英文小写词 + 中文单字/二元组 + 标题/标签加权），不使用外部 Embedding/向量库/LLM；0.7.0 已提供分页/标签过滤与单条删除，0.7.1 已提供批量删除（1..100，部分缺失报告）与文档/分块/标签统计，0.7.2 已提供可移植文档包导出/导入（整包校验、默认跳过/可选覆盖），0.7.3 已提供带 dry-run 预览与显式 confirm 的按标签清理/清空（损坏文件跳过计数且保留），但仍无回收站/恢复、更新历史、全文过滤、配额管理、压缩/加密导出与后台索引缓存。
- 不暴露算子生成/批量注册端点（`POST /api/v1/operators/generate`、`/batch`，v0.3.3）：MCP 保持只读算子查询契约，仅新增知识库写入工具 `knowledge_ingest`；生成/批量写入请走 REST 或 CLI（见 [operator-generation.md](operator-generation.md)）。
- 客户端关闭 stdin（EOF）时服务退出，未完成的后台运行会被取消；请保持会话开启直到轮询到终态。
- 工具输入拒绝未知字段与错误类型；请参考 `tools/list` 返回的 `inputSchema`；资源与提示词参数错误分别返回 `-32602`/`-32002`/`-32603`。
- 沙箱无标准 MCP 客户端；仓库提供 [scripts/e2e.sh](../scripts/e2e.sh) 的 MCP FIFO 流程与 `mcp/mcp_wbtest.mbt` 协议/工具/资源/提示词集成测试。
