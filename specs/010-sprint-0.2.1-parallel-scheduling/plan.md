# Plan 010 · 实现计划（How）

## 架构决策

### D1 分层算法放 core，数据放 shared

- `shared/planning.mbt`：`ExecutionPlan` 增加 `parallel_groups` 字段（derive JSON 自动覆盖）。`new` 保持 4 参签名不变：默认填保守分组（每步一组，按 ordered_steps 序，语义=顺序执行），core 构建计划时以真实分层覆盖——外部构造方零破坏且不变量恒成立。
- `core/validation.mbt`：新增纯函数 `compute_parallel_groups(topo, rev) -> Array[Array[String]]`（最长路径分层：level(s) = 0（无依赖）或 1+max(level(deps))；按 topo 序装组保证确定性）。`build_plan_from_context` 增加 graph 入参并填充分组。
- 备选（弃）：在 runtime 现算分组——会让计划消费方（前端/客户端）看不到并行结构，违背 G1。

### D2 层同步 + 批并发 + 单写者

- 新文件 `runtime/parallel_executor.mbt`：`execute_submitted_pipeline_run` 在 `options.max_parallel_steps > 1` 时委托 `execute_parallel_run`。
- 每层：批前取消/超时检查 → 按 `max_parallel_steps` 切批 → 批内先顺序 `begin_step_attempt`（记录 Running+attempt）→ `@async.with_task_group` 并发跑 IO（`run_step_attempt` + 成功时 `validate_step_outputs`，日志即时追加）→ 批结束后所有者顺序应用 outcome（mark_step_succeeded/failed/cancelled）。
- 层内失败处理：应用完该层全部 outcome 后，按组内顺序对失败步骤走 `handle_failed_attempt`；RetryStep → 复用既有 `execute_step_with_retries` 顺序重试；StopRun → 返回终态。取消 → `save_cancelled_run`。
- 备选（弃）：完全异步事件驱动（步骤完成即触发下游）——需要重入式记录合并与更复杂的取消传播，超出 MVP 风险预算；层同步的代价（层尾屏障）记录为已知限制。

### D3 参数链路 additive

- `shared.RunRequest.max_parallel_steps : Int32?`（None → 1）。
- backend `parse_run_options` / mcp `parse_run_options_arguments` / cli `parse_run_start` 各自校验正整数并透传；MCP `protocol.mbt` inputSchema 与 `tools.mbt` 白名单同步。
- `RunOptions::new()` 默认 `max_parallel_steps: 1`，既有调用点零改动。

## 任务切分与 RGR

| 任务 | RED | GREEN | 触点 |
| --- | --- | --- | --- |
| S10-T1 | core 分组黄金用例 + shared JSON 往返（先失败：字段不存在编译错） | 分层函数 + 字段 | shared/planning.mbt、core/validation.mbt、对应 *_test/_wbtest |
| S10-T2 | 互等夹具重叠测试、上限测试、失败/重试/取消/超时（先失败：选项不存在） | parallel_executor.mbt | runtime/executor.mbt（RunOptions+分派）、runtime/parallel_executor.mbt、execution_wbtest |
| S10-T3 | 三形态解析/校验契约测试 | 参数透传 | shared/execution.mbt、backend/app.mbt、cmd/main/cli.mbt、mcp/{tools,protocol}.mbt |
| S10-T4 | e2e 并行场景 | docs/CHANGELOG/版本 | scripts/e2e.sh、docs/*、moon.mod、shared/version.mbt |

## 验证与回滚

- 每任务 RGR 后跑受影响包测试；收口跑全 target check/test、coverage-gate、complexity、e2e。
- 回滚开关：不传 `max_parallel_steps`（=1）即旧行为；并行路径独立文件可整体 revert。
- `.mbti` diff 审查：预期仅新增字段/函数，无既有签名破坏（`ExecutionPlan::new` 保持 4 参，默认保守分组）。