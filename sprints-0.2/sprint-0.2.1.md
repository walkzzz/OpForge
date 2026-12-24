# Sprint 10（v0.2.1）：并行调度 MVP

> 规格包：[specs/010-sprint-0.2.1-parallel-scheduling](../specs/010-sprint-0.2.1-parallel-scheduling/spec.md)
> 路线图：[roadmap-0.2.md](../roadmap-0.2.md)
> 档位：M（跨 shared/core/runtime/backend/cmd/mcp 的可回滚行为变更，默认行为不变）

## 目标

把 DAG 的结构并行性兑现为真实执行并发：执行计划输出确定性的并行分组（拓扑分层），执行引擎在 `max_parallel_steps > 1` 时按层并行执行独立步骤；API/CLI/MCP 以可选参数暴露，默认串行、零回归。

## 非目标

- Worker 注册/健康检查（0.2.2）、外部算子包装器（0.2.3）
- 跨进程数据目录锁与迁移框架（C2，0.2.3）
- 前端并行可视化；GPU 路由；工作窃取式动态调度

## 任务

| ID | 任务 | 验收 |
| --- | --- | --- |
| S10-T1 | `shared.ExecutionPlan.parallel_groups` + `core` 拓扑分层计算 | 线性/菱形/宽并行/孤立节点/单步黄金用例全过；JSON 往返；分组内保持拓扑序 |
| S10-T2 | `runtime.RunOptions.max_parallel_steps`（默认 1）+ 按层并行执行器 | 并行重叠可复现（双进程互等夹具）；并发上限生效；失败/重试/取消/超时语义与串行一致；默认路径零回归 |
| S10-T3 | API/CLI/MCP 可选 `max_parallel_steps` | RunRequest 字段 + 422 校验；CLI `--max-parallel-steps`；MCP 参数 schema + 白名单；契约测试 |
| S10-T4 | 文档/e2e/质量报告/发布收口 | docs 更新；e2e 增加并行场景；`docs/quality/sprint-0.2.1.md`；CHANGELOG；版本 0.2.1 |

## 退出标志

- `moon check/test --deny-warn --target all` 全绿；覆盖率门禁 ≥80%；复杂度零违规
- `scripts/e2e.sh` 含并行场景通过（Windows Git Bash 与 CI）
- 默认（未传 `max_parallel_steps`）行为与 v0.1.10 完全一致（既有全部测试不改断言通过）