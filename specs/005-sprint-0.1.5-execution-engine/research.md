# 调研记录：Sprint 5 执行引擎

## 1. 现有实现调研

- `shared/planning.mbt` 的 `ExecutionPlan` 提供稳定拓扑序、已填默认参数与数据绑定；运行时直接消费。
- `shared/run.mbt` 已有 `RunRecord`、`StepRun`、`ErrorSummary`、`RunStatus`、`LogEvent`；`RunRecord.steps` 可初始化自计划步骤顺序。
- `core/registry.mbt` 的 `OperatorStore` 与 `@core.get_operator` 可按 id/version 取描述符。
- `runtime/operator_store.mbt` 的 `ensure_data_dir`/`write_temp_file`/`replace_file` 可复用于运行记录原子写。
- `moonbitlang/core/async/process` 提供 `spawn`（argv 数组、`extra_env`、`cwd`、`stdin/stdout/stderr` 重定向、`Process::try_wait/cancel/wait`），`ProcessOutput::ToFile` 可避免管道阻塞。

## 2. 设计要点

- 状态机纯函数化：所有迁移返回新记录，非法迁移 `CONFLICT`；重试使用专用 `Failed -> Pending` 迁移保留 attempts。
- 运行目录布局：`runs/<id>/run.json`、`logs/<step>.log`、`steps/<step>/{input,output}`、`cancel` 标记。
- 进程适配：命令模板逐参数占位符替换，禁止 shell；占位符包含 `{data_dir}` 支持访问数据目录内夹具；环境变量注入目录与运行信息。
- 超时/取消：轮询循环同时检查取消标记/超时；`Process::cancel()` 后 `wait()` 回收；输出重定向文件后读取追加日志。
- 网络测试：进程内 HTTP server + 客户端；取消测试通过 task group 并发提交取消请求。

## 3. 复杂度控制

- 初版执行器 `wait_process`/`execute_step_with_retries` 复杂度 16/28 超阈值；通过拆分 `spawn_worker_process`/`poll_process`、`step_loop_iteration`、`apply_attempt_outcome`、`mark_step_*`、`handle_failed_attempt` 降至 ≤14。
- 后端路由与处理拆分为 `resolve_run_route`/`handle_run_route`/`parse_run_options`/`resolve_submitted_pipeline` 等。

## 4. 未决/后续

- 异步运行队列与并行调度留待 0.2.x；MVP 为同步执行 + 并发取消。
- 日志大小上限与截断标记尚未实现（当前完整追加）；分布式 Worker 不在范围。
