# Sprint 20 实施计划

## 技术方案

1. **协议层（shared）**：新增 `RemoteTaskStatus`、`RemoteTask`、`RemoteTaskSnapshot`、`RemoteTaskRequest`、`RemoteTaskCompletion`、`RemoteTaskFailure`，沿用项目 `#derive(Eq, Debug, ToJson, FromJson)` 与显式 extend 风格；枚举遵循既有 `WorkerStatus` 约定，JSON 使用 PascalCase（`Pending`/`Running`/`Succeeded`/`Failed`）。
2. **存储层（runtime）**：`remote_task_store.mbt` 镜像 `worker_store.mbt` 的锁内 RMW 与原子替换模式：
   - `remote_task_file_path(data_dir)` → `{data_dir}/remote-tasks.json`
   - `load_remote_tasks` / `save_remote_tasks_unlocked`
   - `create_remote_task`（锁内 `admit_worker` → 校验 → 去重 → 生成 id → 写入）
   - `list_remote_tasks`（读取后按 `created_at,id` 排序）
   - `get_remote_task`
   - `claim_remote_task`（锁内 `admit_worker` → 找目标 worker 最早 Pending → Running/attempts+1）
   - `complete_remote_task` / `fail_remote_task`（锁内校验存在、Running、worker 匹配）
3. **API 层（backend）**：`router.mbt` 新增路由枚举与解析；新增 `backend/remote_task_api.mbt` 处理 JSON 解码与响应；`app.mbt` 分派。
4. **参考实现**：`examples/remote_worker/loopback_worker.py` 仅用 `urllib`/`json`/`argparse`；`--once` 单任务模式便于 e2e，`--max-tasks` 可连续处理；注册 409 时视为已注册并继续心跳。
5. **端到端**：`scripts/e2e.sh` 新增场景，使用参考 worker 完成回环并断言任务状态、结果、错误分支（未知 worker、重复投递、非 Running 完成 409、未知任务 404）。

## 风险与缓解

- **锁重入**：`create/claim` 在 `with_data_lock` 回调内调用只读 `admit_worker`/`load_workers`，不再次获取数据锁，避免死锁。
- **JSON 可选字段**：按既有协议约定，`String?` 为 `None` 时从 JSON 中省略；消费方（含 e2e 与参考 Worker）使用 `.get(...)`/可选解码并容忍键缺失，协议文档已明确。
- **生成 id 冲突**：时钟相同或并发由锁串行化，生成时扫描现有 id 并追加 `-N` 后缀。
- **既有行为回归**：不改 `handle_create_run`、`worker_store.mbt` 与现有 CLI/MCP；新增路由仅在未知路径前匹配具体前缀。

## 测试策略

- shared：类型默认值、JSON 往返、枚举字符串、快照构造。
- runtime：生命周期、准入失败、重复 id、损坏文件、状态冲突、并发领取、锁内 RMW 持久化。
- backend：六个端点成功/失败/405/404、既有 worker API 回归。
- e2e：真实进程 + HTTP 回环；参考 worker CLI 退出码与 JSON 输出。
- 文档：协议文档、API、持久化、已知问题、README、CHANGELOG、roadmap 一致性检查。