# opforge REST API（v0.5.0）

本文档汇总 opforge 后端全部 HTTP 接口、状态码与错误码。协议模型见 [protocol.md](protocol.md)，算子字段细节见 [api-operators.md](api-operators.md)，流水线 DSL 见 [pipeline-dsl.md](pipeline-dsl.md)，执行与进程契约见 [execution.md](execution.md)，Worker 生命周期见 [workers.md](workers.md)，远程 Worker 协议见 [remote-worker-protocol.md](remote-worker-protocol.md)，安全边界见 [security.md](security.md)。

- 基础地址默认：`http://127.0.0.1:8080`（`OPFORGE_ADDR` 可覆盖）
- API 前缀：`/api/v1`
- 编码：UTF-8 JSON
- 成功响应：`ApiResponse[T]` → `{"ok":true,"data":...}`
- 失败响应：`ApiResponse[T]` → `{"ok":false,"error":{"code":"...","message":"..."}}`
- 例外：未知路由保留 Sprint 1 的 `ApiErrorEnvelope` → `{"error":{"code":"NOT_FOUND","message":"route not found: ..."}}`
- 结构化日志：所有响应/持久化/错误日志写 stderr 单行 JSON（`ts`/`level`/`component`/`message`，可选 `request_id`/`run_id`/`error_code`）；`OPFORGE_LOG_LEVEL` 可配置

## 1. 通用约定

### 1.1 请求体与请求边界

- 默认最大请求体 `1,048,576` 字节；环境变量 `OPFORGE_MAX_BODY_BYTES` 可覆盖，非法值或非正数回退默认。
- 超限返回 `413 PAYLOAD_TOO_LARGE`。
- 仅 `POST` / `PUT` 校验 `Content-Type`：空值接受；包含 `application/json` 或 `text/plain` 接受；其它返回 `415 UNSUPPORTED_MEDIA_TYPE`。
- JSON 解析失败返回 `400 INVALID_JSON`；JSON 合法但模型/参数非法返回 `400 VALIDATION_ERROR`。
- JSON 解析受大小/深度限制（默认最大 1,048,576 字符、嵌套深度 64）；超限/结构错误返回 `400 INVALID_JSON`（消息含 `size limit` 或 `depth`）。
- 请求超时默认 30000ms（`OPFORGE_REQUEST_TIMEOUT_MS` 正整数可覆盖，非法/非正回退默认）；超时返回 `TIMEOUT`。
- 并发请求默认上限 64（`OPFORGE_MAX_CONCURRENCY` 正整数可覆盖），超出在入口排队。

### 1.2 状态码与错误码

| HTTP | code | 场景 |
| --- | --- | --- |
| 400 | `INVALID_JSON` | 请求体不是合法 JSON 或超出 JSON 大小/深度限制 |
| 400 | `VALIDATION_ERROR` | 字段/参数/分页/请求选项非法、路径 id 非法 |
| 404 | `NOT_FOUND` | 资源/运行/步骤/流水线/算子不存在；未知路由 |
| 405 | `METHOD_NOT_ALLOWED` | 已知路径使用了不支持的方法 |
| 408 | `TIMEOUT` | 请求或运行超时 |
| 409 | `CONFLICT` | 重复创建、运行 id 已存在、非法状态迁移、`CANCELLED` |
| 413 | `PAYLOAD_TOO_LARGE` | 请求体超限 |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | Content-Type 不支持 |
| 422 | `UNPROCESSABLE_ENTITY` | 流水线创建/更新语义校验失败 |
| 500 | `EXECUTION_FAILED` / `INTERNAL_ERROR` | 执行失败 / 内部错误（`INTERNAL_ERROR` 响应消息固定为 `internal server error`，细节仅记录服务端日志/错误码） |

### 1.3 分页参数

列表接口使用 `page`（`>= 1`，默认 1）与 `page_size`（`1..100`，默认 20）。非法值返回 `400 VALIDATION_ERROR`。

## 2. 健康检查与静态资源

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| GET | `/api/v1/health` | 健康检查 | 200 `HealthResponse` |
| GET | `/` | Web 页面（`backend/index.html`） | 200 HTML |
| GET | `/frontend.js` | 前端 JS 构建产物 | 200 JS / 503 `FRONTEND_NOT_BUILT` |

```bash
curl http://127.0.0.1:8080/api/v1/health
# {"status":"ok","service":"opforge","version":"0.1.6"}
```

## 3. 算子 API

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| POST | `/api/v1/operators` | 注册算子 | 201 `OperatorDescriptor` |
| GET | `/api/v1/operators` | 列表/筛选/分页 | 200 `OperatorListResult` |
| GET | `/api/v1/operators/{id}` | 最新 active 版本 | 200 `OperatorDescriptor` |
| GET | `/api/v1/operators/{id}/versions/{ver}` | 指定版本 | 200 `OperatorDescriptor` |
| PUT | `/api/v1/operators/{id}/versions/{ver}` | 更新草稿/定义 | 200 `OperatorDescriptor` |
| POST | `/api/v1/operators/{id}/versions/{ver}/activate` | 激活 | 200 `OperatorDescriptor` |
| POST | `/api/v1/operators/{id}/versions/{ver}/deprecate` | 废弃 | 200 `OperatorDescriptor` |
| DELETE | `/api/v1/operators/{id}/versions/{ver}` | 删除 | 200 `OperatorDescriptor` |
| POST | `/api/v1/operators/generate` | 模板生成算子脚本与描述符（可选 `output_name`，缺省 `output.txt`）；`auto_register=true` 经 RMW 注册 | 200（预览）/ 201（已注册）`GeneratedOperator` |
| POST | `/api/v1/operators/batch` | 原子批量注册（经 RMW） | 201 `Array[OperatorDescriptor]` |

列表查询参数：`status`（`draft|active|deprecated`，大小写不敏感）、`category`、`modality`、`tag`、`keyword`、`page`、`page_size`。

```bash
curl -X POST http://127.0.0.1:8080/api/v1/operators \
  -H "Content-Type: application/json" \
  -d @examples/operators/text_length.json
```

字段与生命周期规则见 [api-operators.md](api-operators.md)。

## 4. 流水线 API

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| POST | `/api/v1/pipelines/validate` | 校验流水线（返回报告，无论有效与否均 200） | 200 `ValidationReport` |
| POST | `/api/v1/pipelines/plan` | 生成执行计划；语义非法 400 | 200 `ExecutionPlan` |
| POST | `/api/v1/pipelines/suggest` | 按目标文本生成流水线草案（算子匹配 + 组合挖掘 + RAG 证据） | 200 `PipelineSuggestion` |
| POST | `/api/v1/pipelines` | 创建并保存（保存前校验） | 201 `PipelineDefinition` |
| GET | `/api/v1/pipelines` | 列出全部已保存流水线（按 id 字典序升序） | 200 `Array[PipelineDefinition]` |
| GET | `/api/v1/pipelines/{id}` | 查看指定流水线 | 200 `PipelineDefinition` |
| PUT | `/api/v1/pipelines/{id}` | 更新（body.id 必须等于路径 id，重新校验） | 200 `PipelineDefinition` |
| DELETE | `/api/v1/pipelines/{id}` | 删除并返回被删定义 | 200 `PipelineDefinition` |

持久化路径：`{data_dir}/pipelines/<id>.json`（临时文件 + 原子 rename）。保留 id `validate`、`plan`、`suggest` 与非安全路径 id 返回 `400 VALIDATION_ERROR`。

流水线草案建议（0.6.2）：

请求体：`{"target":"<目标>","pipeline_id":"<可选>","name":"<可选>","max_operators":3,"max_evidence":5}`；`target` 1..500 字符，`max_operators` 1..4（默认 3），`max_evidence` 1..20（默认 5），`pipeline_id` 需为安全 id（默认 `suggested-pipeline`）。响应 `PipelineSuggestion` 包含 `target`、`pipeline`（可直接 `pipeline validate` / `save` 的草案）、`selected_operators`、`operator_evidence`、`composition_evidence`、`knowledge_evidence` 与 `warnings`。仅使用状态为 Active 的已注册算子；只读，不自动保存草案。无匹配算子或参数越界返回 `400 VALIDATION_ERROR`；HTTP 与 MCP `suggest_pipeline` 返回同一 `data`。

创建/更新错误语义：

- 已存在同名 id（POST）：`409 CONFLICT`
- 语义校验失败（POST/PUT）：`422 UNPROCESSABLE_ENTITY`（message 含首个校验问题）
- 更新/查询/删除不存在：`404 NOT_FOUND`
- PUT body.id 与路径不一致：`400 VALIDATION_ERROR`

```bash
curl -X POST http://127.0.0.1:8080/api/v1/pipelines \
  -H "Content-Type: application/json" \
  -d @examples/pipelines/count_text.json

curl http://127.0.0.1:8080/api/v1/pipelines
curl http://127.0.0.1:8080/api/v1/pipelines/pipeline-count-text
curl -X DELETE http://127.0.0.1:8080/api/v1/pipelines/pipeline-count-text
```

## 5. 运行 API

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| POST | `/api/v1/runs` | 提交运行（内联 `pipeline` 或已保存 `pipeline_id`） | 200 `RunRecord` |
| GET | `/api/v1/runs` | 运行列表（过滤/分页） | 200 `RunListResult` |
| GET | `/api/v1/runs/{id}` | 运行详情 | 200 `RunRecord` |
| GET | `/api/v1/runs/{id}/logs?offset=` | 全运行日志增量 | 200 `LogChunk` |
| GET | `/api/v1/runs/{id}/steps/{step_id}/logs?offset=` | 单步骤日志增量 | 200 `LogChunk` |
| POST | `/api/v1/runs/{id}/cancel` | 请求取消运行 | 200 `RunRecord`（当前记录） |

运行提交可选字段（0.2.1 增补）：`max_parallel_steps`（正整数，默认 1=串行）——同一并行分组内最多并发执行的独立步骤数；`<=0` 返回 `422 VALIDATION_ERROR`。计划输出新增 `parallel_groups`（拓扑分层，见 [execution.md §1.2](execution.md)）。

运行提交可选字段（0.2.2 增补）：`worker_id`（字符串）——将运行归属到已注册 Worker。提交前做准入校验：未知 worker 返回 `404 NOT_FOUND`，心跳超时（Offline）worker 返回 `409 CONFLICT`；准入通过后 `RunRecord.worker_id` 记录该 id。不传 `worker_id` 时行为与 0.2.1 完全一致（本地引擎执行，`worker_id=None`）。Worker 注册/心跳/摘除见 [workers.md](workers.md)。

运行列表查询参数：

- `status`：`Pending|Running|Succeeded|Failed|Cancelled`（大小写不敏感）
- `pipeline_id`：按流水线 id 过滤
- `page` / `page_size`

响应形状（`RunListResult`）：

```json
{
  "ok": true,
  "data": {
    "items": [ ...RunRecord... ],
    "total": 3,
    "page": 1,
    "page_size": 20
  }
}
```

排序：`created_at` 降序、`id` 升序。`offset` 必须为非负整数，否则 `400 VALIDATION_ERROR`；运行或步骤不存在 `404 NOT_FOUND`。

```bash
# 使用已保存流水线运行（外部输入放 data/inputs/raw_text）
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  -d '{"run_id":"demo-run","pipeline_id":"pipeline-count-text","timeout_ms":5000}'

# 并行运行：同一分组内最多 2 个独立步骤并发（0.2.1）
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  -d '{"pipeline_id":"pipeline-count-text","max_parallel_steps":2}'

curl "http://127.0.0.1:8080/api/v1/runs?status=succeeded&page=1&page_size=20"
curl http://127.0.0.1:8080/api/v1/runs/demo-run
curl "http://127.0.0.1:8080/api/v1/runs/demo-run/logs?offset=0"
curl "http://127.0.0.1:8080/api/v1/runs/demo-run/steps/count/logs?offset=0"
curl -X POST http://127.0.0.1:8080/api/v1/runs/demo-run/cancel
```

字段与执行规则见 [execution.md](execution.md)。

## 6. Worker API（0.2.2）

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| POST | `/api/v1/workers` | 注册 Worker | 201 `WorkerDescriptor` |
| GET | `/api/v1/workers` | 列出全部 Worker（status 读时派生） | 200 `Array[WorkerDescriptor]` |
| GET | `/api/v1/workers/{id}` | 查看指定 Worker（派生 status） | 200 `WorkerDescriptor` |
| POST | `/api/v1/workers/{id}/heartbeat` | 心跳刷新（last_heartbeat=now，Active） | 200 `WorkerDescriptor` |
| DELETE | `/api/v1/workers/{id}` | 摘除 Worker | 200 `{"id":"..."}` |

注册请求体为 `WorkerDescriptor` JSON；服务器覆盖 `registered_at`/`last_heartbeat_at`/`status=Active`（客户端传值忽略）。`id`/`name` 必填，`heartbeat_timeout_ms`/`max_parallel_steps` 必须为正整数（缺省用默认 30000/1）。

错误语义：

- 注册重复 id：`409 CONFLICT`
- 描述符非法（缺 id/name、非正超时/并行度、不安全 id）：`400 VALIDATION_ERROR`
- get/heartbeat/remove 未知 id：`404 NOT_FOUND`
- 运行准入未知 worker：`404 NOT_FOUND`；Offline worker：`409 CONFLICT`

健康状态读时派生：`now - last_heartbeat_at > heartbeat_timeout_ms` → `Offline`（恰等于阈值仍 `Active`）；无后台线程。持久化路径 `{data_dir}/workers.json`（临时文件 + 原子 rename，损坏备份 `.corrupt`）。

```bash
curl -X POST http://127.0.0.1:8080/api/v1/workers \
  -H "Content-Type: application/json" \
  -d @examples/workers/local.json

curl http://127.0.0.1:8080/api/v1/workers
curl -X POST http://127.0.0.1:8080/api/v1/workers/local-1/heartbeat
curl -X DELETE http://127.0.0.1:8080/api/v1/workers/local-1

# 带 worker 准入的运行提交
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  -d '{"pipeline_id":"pipeline-count-text","worker_id":"local-1"}'
```

字段与生命周期规则见 [workers.md](workers.md)。

## 7. 分析 API（0.3.4，只读）

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| GET | `/api/v1/analytics/compositions` | 已保存流水线的高频算子组合统计与推荐（只读，不落盘） | 200 `CompositionReport` |

查询参数：`min_support`（默认 1，范围 1..1000）、`max_pattern_length`（默认 3，范围 2..4）、`max_results`（默认 20，范围 1..200）；空白按缺省处理，非整数或越界返回 `400 VALIDATION_ERROR`。非 GET 返回 `405 METHOD_NOT_ALLOWED`。

```bash
curl "http://127.0.0.1:8080/api/v1/analytics/compositions?min_support=2"
```

统计口径（support/occurrences、DAG 简单路径、确定性排序与截断）见 [composition-mining.md](composition-mining.md)。

## 8. 知识库 API（0.6.2 起；0.6.3 增补 grounded answer/混合检索；0.7.0 增补分页/标签过滤与删除；0.7.1 增补批量删除与统计；0.7.2 增补导出与导入；0.7.3 增补按标签清理与清空）

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| GET | `/api/v1/knowledge` | 列出全部知识文档（id 升序，跳过损坏项；保持旧行为） | 200 `Array[KnowledgeDocument]` |
| GET | `/api/v1/knowledge/page` | 分页/标签过滤列表；查询参数 `page`（默认 1，1..100000）、`page_size`（默认 20，1..100）、`tag`（可选精确匹配 1..64 字符） | 200 `KnowledgeListPage` |
| POST | `/api/v1/knowledge` | 入库或更新知识文档（请求体同 `KnowledgeIngestRequest`） | 200 `KnowledgeDocument` |
| POST | `/api/v1/knowledge/search` | 本地词法 RAG 检索，请求体 `{"query":"...","limit":5}` | 200 `KnowledgeSearchResult` |
| POST | `/api/v1/knowledge/answer` | Grounded answer，请求体 `{"question":"...","limit":5}`（question 1..1000 字符） | 200 `KnowledgeAnswer` |
| POST | `/api/v1/knowledge/hybrid-search` | 词法+本地 embedding 混合检索，请求体 `{"query":"...","limit":5,"alpha":0.5}`（alpha 0..1） | 200 `KnowledgeSearchResult` |
| GET | `/api/v1/knowledge/{id}` | 读取单个知识文档全文 | 200 `KnowledgeDocument` |
| DELETE | `/api/v1/knowledge/{id}` | 删除单个知识文档并返回被删文档 | 200 `KnowledgeDocument`（不存在 404 `NOT_FOUND`） |
| POST | `/api/v1/knowledge/batch-delete` | 批量删除 1..100 个唯一 id（请求体 `{"ids":["a","b"]}`）；部分缺失正常返回并报告 `missing_ids` | 200 `KnowledgeBatchDeleteResult` |
| GET | `/api/v1/knowledge/stats` | 知识库文档/分块/标签统计（跳过损坏文档） | 200 `KnowledgeStats` |
| GET | `/api/v1/knowledge/export` | 导出可移植知识文档包；可选查询参数 `tag`（trim 后 1..64 字符精确过滤），默认全部且按 id 升序 | 200 `KnowledgeExportBundle` |
| POST | `/api/v1/knowledge/import` | 整包校验并导入知识文档包（请求体 `KnowledgeImportRequest`，`overwrite` 可省略默认 false 跳过已存在 id，true 覆盖） | 200 `KnowledgeImportResult` |
| POST | `/api/v1/knowledge/purge` | 预览或删除按 tag 精确过滤或全部可读知识文档（请求体 `KnowledgePurgeRequest`；`dry_run=true` 只预览，实际删除必须 `confirm=true`） | 200 `KnowledgePurgeResult` |

知识 API 与 MCP `knowledge_ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats/export/import/purge` 复用同一 `@runtime` 实现和存储路径；字段校验、NOT_FOUND / VALIDATION_ERROR 语义一致。仅 POST 的路径（如 `GET /api/v1/knowledge/search|answer|hybrid-search|batch-delete|import|purge`）与非 GET 的 `/api/v1/knowledge/page|stats|export` 返回 `405 METHOD_NOT_ALLOWED`；`page`、`stats`、`batch-delete`、`export`、`import`、`purge` 为知识路由保留字，不作文档 id。

`KnowledgeBatchDeleteResult` 字段：`deleted_documents[]`（按请求顺序返回被删文档）、`missing_ids[]`（按请求顺序返回缺失 id）、`deleted_count`、`missing_count`。批量删除在单次数据目录锁内按请求顺序处理，部分缺失视为成功且不回滚已删项；空 ids、超过 100、重复 id、非法 id 或请求体结构不符返回 `400 VALIDATION_ERROR`，非法 JSON 返回 `400 INVALID_JSON`，均不删除任何文档。`KnowledgeStats` 字段：`document_count`、`chunk_count`（各文档 `chunk_count` 之和）、`tag_count`、`tags[]`（`KnowledgeTagSummary{tag,document_count}`，同一文档内重复 tag 只计一次，按 tag 字典序升序）。

`KnowledgeExportBundle` 字段：`bundle_version`（固定 `"1.0"`）、`document_count`、`documents[]`（按 id 升序的 `KnowledgeDocument`；导出跳过损坏文档，超过 100 篇时需按 tag 分组导出以便导入）。`KnowledgeImportRequest` 字段：`bundle`（必填 `KnowledgeExportBundle`）、`overwrite`（可选布尔，缺省 false）。整包校验要求 `bundle_version` 匹配、`document_count` 与数组长度一致、文档数 1..100、文档 id 唯一且合法、`schema_version="1.0"`、`created_at_ms >= 0` 且 `updated_at_ms >= created_at_ms`、title/source/tags/content 重新校验通过且 `chunk_count` 一致；任一失败返回 `400 VALIDATION_ERROR` 且不写入任何文件。导入在单次数据目录锁内按包内顺序处理：不存在的 id 原子写入并进入 `imported_documents`，已存在且 `overwrite=false` 进入 `skipped_existing_ids`，`overwrite=true` 则原子覆盖并进入 `imported_documents`；`KnowledgeImportResult` 字段为 `imported_documents[]`、`skipped_existing_ids[]`、`imported_count`、`skipped_count`。`GET /export?tag=` 空标签或超长标签返回 `400 VALIDATION_ERROR`。

`KnowledgePurgeRequest` 字段：`tag`（可选，trim 后 1..64 字符精确过滤；省略/`null` 匹配全部可读文档）、`dry_run`（可选布尔，缺省 false）、`confirm`（可选布尔，缺省 false；`dry_run=false` 时必须为 true，否则 `400 VALIDATION_ERROR` 且不删除）。`dry_run=true` 只扫描返回结果，不加锁不写盘不删文件。`KnowledgePurgeResult` 字段：`dry_run`、`tag`（规范化后的 tag，可省略）、`matched_ids[]`（按 id 升序的命中可读文档 id）、`deleted_ids[]`（实际删除 id，dry-run 为空）、`deleted_count`、`skipped_corrupt_count`（扫描期间因读取/解析/schema 失败被跳过的 `.json` 条目数）。实际删除在单次数据目录锁内重新扫描并逐项删除命中可读文档，未命中文档与损坏文件保留；清空全部只删可读文档，损坏文件仍留在磁盘并计入跳过数。

`KnowledgeListPage` 字段：`documents[]`（当前页 `KnowledgeDocument`）、`total`（标签过滤后的匹配总数）、`page`、`page_size`、`has_more`；先按 `tag` 精确过滤再按 id 升序切页。非法 page/page_size/tag 或非整数参数返回 `400 VALIDATION_ERROR`。删除后文档不再出现在列表、分页、search/hybrid-search/answer 引用与 MCP Resources 中；重复删除返回 `404 NOT_FOUND`；已保存流水线/运行记录不回溯修改。

`KnowledgeAnswer` 字段：`question`、`answer`、`provider`、`model`（可空）、`citations[]`（`KnowledgeSearchHit`）、`warnings[]`。未配置外部 LLM 时 `provider="local-extractive"`，不发起外部请求；显式配置 `OPFORGE_LLM_PROVIDER=openai-compatible`、`OPFORGE_LLM_BASE_URL`、`OPFORGE_LLM_MODEL`（可选 `OPFORGE_LLM_API_KEY`）时调用 `<base_url>/chat/completions`，失败返回 `INTERNAL_ERROR`，不静默降级。混合检索 `score = 词法分 + alpha * 4.0 * dense`，`alpha=0` 退化为纯词法，既有 `/search` 行为不变。

```bash
curl -X POST http://127.0.0.1:8080/api/v1/knowledge \
  -H "Content-Type: application/json" \
  -d '{"id":"kb-demo","title":"Demo","content":"OpForge knowledge body"}'
curl http://127.0.0.1:8080/api/v1/knowledge
curl "http://127.0.0.1:8080/api/v1/knowledge/page?page=1&page_size=20&tag=text"
curl http://127.0.0.1:8080/api/v1/knowledge/kb-demo
curl -X DELETE http://127.0.0.1:8080/api/v1/knowledge/kb-demo
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/batch-delete \
  -H "Content-Type: application/json" \
  -d '{"ids":["kb-a","kb-b"]}'
curl http://127.0.0.1:8080/api/v1/knowledge/stats
curl http://127.0.0.1:8080/api/v1/knowledge/export > bundle.json
curl "http://127.0.0.1:8080/api/v1/knowledge/export?tag=text"
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/import \
  -H "Content-Type: application/json" \
  -d "{\"bundle\":$(cat bundle.json),\"overwrite\":false}"
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/purge \
  -H "Content-Type: application/json" \
  -d '{"tag":"text","dry_run":true}'
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/purge \
  -H "Content-Type: application/json" \
  -d '{"tag":"text","confirm":true}'
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/search \
  -H "Content-Type: application/json" \
  -d '{"query":"knowledge body","limit":3}'
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/answer \
  -H "Content-Type: application/json" \
  -d '{"question":"knowledge body","limit":3}'
curl -X POST http://127.0.0.1:8080/api/v1/knowledge/hybrid-search \
  -H "Content-Type: application/json" \
  -d '{"query":"knowledge body","limit":3,"alpha":0.5}'
```

## 9. 远程 Worker 协议 API（0.4.0，回环 + 租约/回收/取消）

| 方法 | 路径 | 说明 | 成功 |
| --- | --- | --- | --- |
| POST | `/api/v1/remote-tasks` | 投递远程任务（目标 Worker 须 Active；可选 `lease_ms` / `max_attempts`） | 201 `RemoteTask`（`Pending`） |
| GET | `/api/v1/remote-tasks` | 任务列表（`created_at` 升序、`id` 升序） | 200 `Array<RemoteTask>` |
| GET | `/api/v1/remote-tasks/{id}` | 查询单个任务 | 200 `RemoteTask` |
| POST | `/api/v1/workers/{id}/tasks/claim` | 先回收过期任务，再由目标 Worker 领取最早 `Pending` 任务（写入租约） | 200 `RemoteTask`（`Running`） |
| POST | `/api/v1/remote-tasks/{id}/complete` | Worker 完成未过期 `Running` 任务（过期 409） | 200 `RemoteTask`（`Succeeded`） |
| POST | `/api/v1/remote-tasks/{id}/fail` | Worker 标记未过期 `Running` 任务失败（过期 409） | 200 `RemoteTask`（`Failed`） |
| POST | `/api/v1/remote-tasks/{id}/renew` | 归属 Worker 续租未过期 `Running` 任务 | 200 `RemoteTask`（`lease_expires_at` 更新） |
| POST | `/api/v1/remote-tasks/reclaim` | 显式扫描过期 `Running`：未耗尽 `max_attempts` 重排 `Pending`，否则 `Failed` | 200 `RemoteTaskReclaimResult` |
| POST | `/api/v1/remote-tasks/{id}/cancel` | 取消 `Pending`/`Running` 任务（可选 `reason`） | 200 `RemoteTask`（`Cancelled`） |

字段、状态机、租约/回收/取消语义与兼容性说明见 [remote-worker-protocol.md](remote-worker-protocol.md)。该协议不改变 `POST /api/v1/runs` 的 `worker_id` 本地执行语义；鉴权/TLS/多租户/真实远程执行仍明确推迟。

## 10. 方法与路由边界

- 已知路径使用了不支持的方法（例如 `GET /api/v1/pipelines/validate`、`DELETE /api/v1/runs`）返回 `405 METHOD_NOT_ALLOWED`（`ApiResponse` 包装）。
- 未知路径返回 `404`（保留 `ApiErrorEnvelope` 兼容形状）。
- 非法 JSON 请求体返回 `400 INVALID_JSON`；合法 JSON 但字段缺失/类型不符返回 `400 VALIDATION_ERROR`。

## 11. 环境变量

| 变量 | 默认 | 说明 |
| --- | --- | --- |
| `OPFORGE_ADDR` | `127.0.0.1:8080` | 后端监听地址 `ip:port` |
| `OPFORGE_DATA_DIR` | `data` | 数据目录（注册表、运行、日志、已保存流水线） |
| `OPFORGE_NO_SEED` | 未设置 | 设为 `1`/`true` 禁止首次空库写入示例算子 |
| `OPFORGE_MAX_BODY_BYTES` | `1048576` | 请求体大小上限（UTF-8 字节） |
| `OPFORGE_REQUEST_TIMEOUT_MS` | `30000` | 请求超时（毫秒，正整数；非法/非正回退默认） |
| `OPFORGE_MAX_CONCURRENCY` | `64` | 并发请求上限（正整数；非法/非正回退默认） |
| `OPFORGE_ALLOWED_PROGRAMS` | 未设置 | 进程算子程序白名单（逗号分隔 basename，大小写不敏感、容忍 `.exe`） |
| `OPFORGE_LOG_LEVEL` | `info` | stderr 结构化日志最低级别（`debug`/`info`/`warn`/`warning`/`error`，大小写不敏感） |
| `OPFORGE_SERVER` | `http://127.0.0.1:8080` | CLI 默认服务端地址 |
| `OPFORGE_LLM_PROVIDER` | 未设置（本地） | 设为 `openai-compatible` 时显式启用外部 LLM 适配器；`none`/`local`/`local-extractive` 或空保持本地抽取式回答 |
| `OPFORGE_LLM_BASE_URL` | 未设置 | OpenAI-compatible 服务基址（需 `http://` 或 `https://`），调用 `<base_url>/chat/completions` |
| `OPFORGE_LLM_MODEL` | 未设置 | 外部 LLM 模型名 |
| `OPFORGE_LLM_API_KEY` | 未设置 | 可选 Bearer token；设置后附加 `Authorization: Bearer <key>` |

## 12. CLI 对应关系

CLI 通过 `--server <url>`（或 `OPFORGE_SERVER`）访问上述 API，`--json` 原样输出 API 响应 JSON：

| CLI | API |
| --- | --- |
| `opforge version` | 无（本地版本；`--json` 输出 `{"version":"0.1.6"}`） |
| `opforge operator list` | `GET /api/v1/operators` |
| `opforge operator get <id> [--version <ver>]` | `GET /api/v1/operators/{id}[/versions/{ver}]` |
| `opforge operator register --file <path>` | `POST /api/v1/operators` |
| `opforge operator activate <id> <ver>` | `POST /api/v1/operators/{id}/versions/{ver}/activate` |
| `opforge operator deprecate <id> <ver>` | `POST /api/v1/operators/{id}/versions/{ver}/deprecate` |
| `opforge operator generate --file <spec.json> [--register]` | `POST /api/v1/operators/generate`（`--register` 置 `auto_register=true`） |
| `opforge operator register-batch --file <batch.json>` | `POST /api/v1/operators/batch` |
| `opforge pipeline validate --file <path>` | `POST /api/v1/pipelines/validate`（报告无效退出码 1） |
| `opforge pipeline save --file <path>` | 先 `POST /api/v1/pipelines`，409 时自动 `PUT /api/v1/pipelines/{id}` |
| `opforge pipeline list|get|delete` | `GET /api/v1/pipelines[/{id}]` / `DELETE /api/v1/pipelines/{id}` |
| `opforge pipeline suggest --target <text>` | `POST /api/v1/pipelines/suggest`（可选 `--pipeline-id`、`--name`、`--max-operators`、`--max-evidence`） |
| `opforge knowledge ingest --file <request.json>` | `POST /api/v1/knowledge` |
| `opforge knowledge search <query> [--limit N]` | `POST /api/v1/knowledge/search` |
| `opforge knowledge answer <question> [--limit N]` | `POST /api/v1/knowledge/answer` |
| `opforge knowledge hybrid-search <query> [--limit N] [--alpha A]` | `POST /api/v1/knowledge/hybrid-search` |
| `opforge knowledge list [--page N --page-size N --tag T]` | 无参数 `GET /api/v1/knowledge`；任一参数 `GET /api/v1/knowledge/page` |
| `opforge knowledge get <id>` | `GET /api/v1/knowledge/{id}` |
| `opforge knowledge delete <id>` | `DELETE /api/v1/knowledge/{id}` |
| `opforge knowledge batch-delete --ids <id1,id2,...>` | `POST /api/v1/knowledge/batch-delete`（逗号分隔、各段 trim 后非空，1..100 唯一合法 id） |
| `opforge knowledge stats` | `GET /api/v1/knowledge/stats`（人类输出首行 `documents: X chunks: Y tags: Z`，随后每标签一行 `tag: count`） |
| `opforge knowledge export [--tag T]` | `GET /api/v1/knowledge/export[?tag=T]`（人类输出首行 `knowledge export: documents=X bundle_version=1.0`，随后每文档 `document: <id> <title>`；`--json` 输出 API JSON，可配合 `knowledge import` 作为备份） |
| `opforge knowledge import --file <bundle.json> [--overwrite]` | 本地读取导出包（原始 bundle 或 `knowledge export --json` 输出的 `ApiResponse` 包装均可）并构造 `KnowledgeImportRequest` POST `/api/v1/knowledge/import`（缺文件/非法 JSON/非文档包本地报错；人类输出首行 `imported: X skipped: Y` 后接 `imported:`/`skipped:` 行） |
| `opforge knowledge purge [--tag T] [--dry-run] [--confirm]` | 本地校验 tag 与 `dry_run`/`confirm` 后 POST `/api/v1/knowledge/purge`（人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>`，后接 `target:`/`deleted:` 行；`--json` 输出 API JSON） |
| `opforge run start` | `POST /api/v1/runs`（支持 `--worker-id <id>` 透传 `worker_id`） |
| `opforge run list|get|logs|cancel` | 对应运行接口（`run logs` 支持 `--offset`、`--step`） |
| `opforge worker register --file <path>` | `POST /api/v1/workers` |
| `opforge worker list` | `GET /api/v1/workers` |
| `opforge worker get <id>` | `GET /api/v1/workers/{id}` |
| `opforge worker heartbeat <id>` | `POST /api/v1/workers/{id}/heartbeat` |
| `opforge worker remove <id>` | `DELETE /api/v1/workers/{id}` |
| `opforge analytics compositions [--min-support N] [--max-pattern-length N] [--max-results N]` | `GET /api/v1/analytics/compositions`（仅携带显式给出的查询参数） |

远程任务协议（§8）当前仅提供 REST 端点与参考 Worker `examples/remote_worker/loopback_worker.py`，0.4.0 不新增 CLI 子命令；既有 `worker` 子命令保持不变。

退出码：`0` 成功；`1` 通用错误/本地文件失败/HTTP 4xx/`pipeline validate` 报告无效；`2` 参数错误；`3` HTTP 5xx 或连接失败。
