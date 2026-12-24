# Spec 010 · Sprint 0.2.1 并行调度 MVP

- 状态：Approved（单人项目自查清单通过，见 checklists/）
- 档位：M；任务号：S10-0.2.1-parallel-2026-12-24
- 上游：roadmap-0.2.md §1/§3；0.1.x backlog 不含本项（0.2.x 首项）

## 1. 问题与目标（What/Why）

现行引擎对 `plan.ordered_steps` 纯顺序执行（runtime/executor.mbt `execute_submitted_pipeline_run`），DAG 中相互独立的步骤无法并发，吞吐受限于最慢路径的串行和。0.2.x 需要并行调度；本 Sprint 交付最小可控版本：

- G1：执行计划显式输出**并行分组**（拓扑分层），确定性、可测试、可被前端/客户端消费。
- G2：引擎支持**按层并行**执行，层内并发上限可配（`max_parallel_steps`），默认 1 = 现行串行行为。
- G3：API / CLI / MCP 三形态以**可选参数**暴露并行度，缺省行为与 v0.1.10 完全一致。

## 2. 非目标

Worker 注册/健康检查；外部算子包装器；跨进程锁与迁移框架；动态工作窃取调度；前端并行可视化；GPU 路由。

## 3. 功能需求与验收

### FR1 计划并行分组（S10-T1）

- `shared.ExecutionPlan` 新增 `parallel_groups : Array[Array[String]]`（步骤 id 分组）。
- 分层规则：group 0 = 无上游步骤依赖的步骤；group k = 全部依赖位于 group <k 且至少一个依赖位于 group k-1。
- 确定性：组间按层号升序；组内步骤按 `ordered_steps` 中的相对顺序。
- 不变量：各组两两不相交；并集 = 全部步骤 id；`ordered_steps` 本身不变（兼容既有消费方）。
- 验收：线性链（n 组各 1 步）、菱形（1/2/1）、宽并行（1 组 n 步）、孤立节点（入 group 0）、单步、多连通分量黄金用例；JSON 往返测试。
- 兼容性：ExecutionPlan 不持久化（每次由 `build_execution_plan` 现算），新增输出字段为 additive；`ExecutionPlan::new` 签名不变，默认每步一组（保守顺序分组）；`schema_version` 维持 "1.0"。

### FR2 并行执行引擎（S10-T2）

- `runtime.RunOptions` 新增 `max_parallel_steps : Int32`，默认 1；≤1 走既有串行路径（代码路径不变）。
- >1 时按 `parallel_groups` 逐层执行；层内按 `max_parallel_steps` 分批并发（TaskGroup）；批内任务只做 IO（目录准备/进程或内置执行/输出校验/日志追加），**全部 RunRecord 状态迁移由单一所有者在批间顺序应用**（保持单写者不变量）。
- 语义保持：
  - 步骤失败 → 层结束后按组内顺序处理：可重试（≤max_retries）则顺序重试；重试耗尽 → run Failed（取组内顺序首个终态失败），后续层不再启动；同批已启动步骤允许跑完。
  - 取消：`is_run_cancel_requested` 轮询在进程等待内生效；任一取消 outcome → run Cancelled。
  - 超时：步骤有效超时 = min(step timeout, 剩余 run timeout)；批前检查剩余 run timeout ≤0 → run Failed(TIMEOUT)。
- 验收（wbtest）：双进程互等夹具证明真实重叠（串行执行必然超时失败）；并发上限用起止时间戳重叠数断言；失败停止/重试/取消/超时/默认串行回归全部通过。

### FR3 三形态参数接入（S10-T3）

- `shared.RunRequest` 新增可选 `max_parallel_steps : Int32?`；backend 校验正整数（≤0 → 422 VALIDATION），缺省 1。
- CLI `run start --max-parallel-steps <n>`（正整数校验，非法 → 退出码 2）；请求体带该字段。
- MCP `run_pipeline` 参数白名单与 inputSchema 增加 `max_parallel_steps`（integer, minimum 1）；≤0 → 工具参数错误。
- 验收：三形态契约测试 + 既有测试零断言修改。

### FR4 文档与端到端（S10-T4）

- docs/execution.md（并行分组与执行语义）、docs/api.md、docs/mcp.md、README CLI 帮助同步。
- scripts/e2e.sh 新增并行场景：宽并行流水线以 `max_parallel_steps=2+` 运行成功。
- 质量报告 docs/quality/sprint-0.2.1.md；CHANGELOG；发布版本 0.2.1。

## 4. 约束与风险

- 单写者不变量：并行任务禁止直接改 RunRecord / 调 save_run_record（评审重点）。
- 圈复杂度 ≤15：并行执行器拆小函数（新文件 runtime/parallel_executor.mbt，复用包内 priv 辅助）。
- 时序测试防 Flaky：重叠证明用「互等夹具 + 宽松超时」，不用裸 sleep 断言 wall-clock 差值。
- 回滚：`max_parallel_steps` 缺省 1 即回滚开关；并行路径独立文件，可整体 revert。