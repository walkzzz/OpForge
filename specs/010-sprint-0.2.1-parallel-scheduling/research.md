# Research 010 · 现状事实（DISCOVER 输出）

- 执行引擎：`runtime/executor.mbt` `execute_submitted_pipeline_run` 对 `plan.ordered_steps` 纯顺序 for 循环；进程等待用 `proc.try_wait()` + `@async.sleep(10)` 轮询，取消经 `is_run_cancel_requested`（数据目录文件标记）。
- 状态机：`core/run_state.mbt` 迁移按步骤独立（start_step 仅要求该步 Pending 且 run Running），天然支持多步同时 Running；`finish_run_succeeded` 要求全部步骤 Succeeded；`finish_run_failed/cancelled` 不检查步骤终态（未执行步骤保持 Pending，与串行失败语义一致）。
- 计划：`core/validation.mbt` `analyze_pipeline` → `build_plan_from_context(pipeline, nodes, topo, ctx)`；图结构 `PipelineGraph{adj, rev, indegree}` 为 priv；topo 用确定性 Kahn（find_ready_node 按 nodes 序）。
- ExecutionPlan 不持久化：backend/mcp 每次现算（`build_execution_plan`）；持久化仅 operators/runs/pipelines。
- RunOptions 组装点：backend/app.mbt `parse_run_options`（~L772）、mcp/tools.mbt `parse_run_options_arguments`（~L324）+ 白名单（~L368）+ protocol.mbt schema（~L307）、cmd/main/cli.mbt `parse_run_start`（~L466）+ 请求构造（~L750）。
- async 能力：`@async.with_task_group` / `TaskGroup` 已在 spawn 中使用，可并发多任务；`@async.now()` 毫秒时钟。
- 基线：v0.1.10 已发布；全 target 测试绿（native 238）；业务覆盖率 83.01%（门禁 80%）；复杂度 0 违规；e2e Windows Git Bash 通过（FIFO 桥已修）。
- 工作区既有未提交改动（coverage-gate.sh mode-only、shared/log.mbt 行尾、已删评估报告 md、.csiv/）：登记保留，不纳入本 Sprint 提交。