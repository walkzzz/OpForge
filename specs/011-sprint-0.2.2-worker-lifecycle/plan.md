# Plan 011 · 技术方案（How）

## 1. 现状事实（DISCOVER 结论）

- 模型模式：`shared/operator.mbt` struct + `#derive(Eq,Debug,ToJson,FromJson)` + 四个 `pub extend` + `::new()` 默认值；快照 `OperatorSnapshot{schema_version,operators}`（shared/registry.mbt）。
- 持久化模式：`runtime/operator_store.mbt` 快照文件 + 原子写（tmp+rename）+ 损坏备份 `.corrupt` + `parse_json_limited` + schema 严格校验；pipelines/runs 为按调用 load/save 的函数式 IO（run_store.mbt）。
- 路由模式：`backend/router.mbt` 纯函数 `resolve_route` → `Route` enum；`backend/app.mbt` `handle_api_route` 分发；错误码→HTTP 映射固定（404/409/422 等）。
- 运行链路：`handle_create_run` → decode RunRequest → resolve pipeline → build plan → parse_run_options → `@runtime.execute_pipeline_run`（submit 创建 RunRecord → execute_submitted 分派串行/并行）。
- CLI：`CliOperation` enum + argparse 子命令；`RunStartOptions` → `build_run_start_body` 组 RunRequest JSON。
- MCP：7 工具（list_operators/get_operator/validate_pipeline/run_pipeline/get_run/get_run_logs/cancel_run）；`ensure_allowed_arguments` 白名单 + protocol.mbt schema；算子注册不经 MCP（既有设计）。

## 2. 设计决策

- **D1 健康读时派生**：`worker_effective_status(descriptor, now)` 纯函数放 core；`elapsed > timeout` → Offline（== 阈值 Active）。存储不跑后台线程；heartbeat/register 写 Active，读路径派生。理由：无定时器依赖、测试确定性强、单进程语义足够（MVP）。
- **D2 函数式 worker 存储**：沿用 run_store 按调用 load/save 模式（workers.json 快照），不引入长生命周期 struct/mutex。心跳频率低，IO 开销可接受；与 backend 每请求加载 pipeline 的模式一致。
- **D3 准入与执行分离**：worker_id 只做准入（存在 + Active）与归属记录（RunRecord.worker_id），执行仍走本地引擎。真实外部派发 = 0.2.3 适配协议。`RunOptions.worker_id : String?` additive；`execute_pipeline_run` 在 submit 后 stamp 归属再执行。
- **D4 MCP 最小面**：新增 worker_list/worker_heartbeat 两工具 + run_pipeline.worker_id；注册/删除经 API/CLI（与算子一致）。
- **D5 错误语义**：注册重复 → 409；get/heartbeat/remove 未知 → 404；run 准入未知 → 404、Offline → 409；描述符非法 → 400（validation）。CLI 对应退出码 1（服务端错误）/2（本地解析错误），沿用既有约定。

## 3. 变更清单（文件级）

| 层 | 文件 | 变更 |
| --- | --- | --- |
| shared | worker.mbt（新） | WorkerKind/WorkerStatus/WorkerDescriptor/WorkerSnapshot + new() |
| shared | run.mbt / execution.mbt | RunRecord.worker_id、RunRequest.worker_id（可选） |
| core | worker.mbt（新） | validate_worker_descriptor、worker_effective_status |
| runtime | worker_store.mbt（新） | load/save 快照 + register/list/get/heartbeat/remove/admit |
| runtime | executor.mbt | RunOptions.worker_id + submit 后 stamp |
| backend | router.mbt / app.mbt / worker_api.mbt（新） | /workers 路由与处理器；create_run 准入 |
| cmd/main | cli.mbt | worker 子命令 ×5 + --worker-id |
| mcp | tools.mbt / protocol.mbt | 2 工具 + run_pipeline.worker_id |
| 测试 | shared/worker_test、core/worker_wbtest、runtime/worker_store_wbtest、runtime/execution_wbtest（增补）、backend/worker_api_wbtest（新）、backend/router_wbtest（增补）、cmd/main/cli_wbtest（增补）、mcp/mcp_wbtest（增补） | RED 先行 |
| 文档 | docs/workers.md（新）、docs/api.md、docs/mcp.md、README、roadmap、CHANGELOG、e2e | T4 |

## 4. 风险与回滚

- 风险：RunRecord/RunRequest/RunOptions 加字段影响黄金快照 → 契约 additive，快照按新字段增补并在 CHANGELOG 逐条列出。
- 回滚：缺省 worker_id=None 全链路旧行为；新文件独立可 revert。