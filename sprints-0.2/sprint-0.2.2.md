# Sprint 11 · v0.2.2 Worker 注册与健康检查

- 规格包：[specs/011-sprint-0.2.2-worker-lifecycle](../specs/011-sprint-0.2.2-worker-lifecycle/spec.md)
- 任务号：`S11-0.2.2-workers-2026-12-24`（档位 M）
- 基线：v0.2.1（1a91295）；退出标志见 spec §3

## 交付

1. Worker 描述模型 + workers.json 生命周期存储（注册/查询/列表/删除，损坏备份）
2. 心跳刷新 + 读时派生健康（超时摘除 = Offline + 运行准入拒绝）
3. 运行准入路由：RunRequest/RunRecord.worker_id（additive），未知 404 / Offline 409
4. API /workers 全生命周期；CLI worker ×5 + --worker-id；MCP worker_list/worker_heartbeat + run_pipeline.worker_id
5. docs/workers.md、e2e worker 场景、质量报告、版本 0.2.2 发布

## 显式非目标

外部 Worker 真实派发（0.2.3）；后台摘除线程；远程 Worker/鉴权；前端管理页。