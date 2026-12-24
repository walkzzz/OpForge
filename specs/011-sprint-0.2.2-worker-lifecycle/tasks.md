# Tasks 011 · 任务卡

> 状态图例：[ ] 待办 / [x] 复核完成（先事实后动作：实现+测试+复核后才勾选）

## S11-T1 Worker 模型与存储

- [x] RED：shared/worker_test.mbt（JSON 往返/默认值/可选省略）；core/worker_wbtest.mbt（校验用例 + 健康派生边界 ==阈值 Active / >阈值 Offline）；runtime/worker_store_wbtest.mbt（快照往返/损坏备份/schema 拒绝/register 重复 409/get/list/remove/heartbeat 404）
- [x] GREEN：shared/worker.mbt + core/worker.mbt + runtime/worker_store.mbt
- [x] 复核：三包测试绿；.mbti diff 仅新增

## S11-T2 运行路由（准入 + 归属）

- [x] RED：RunRequest/RunRecord.worker_id 往返；execute_pipeline_run stamp 归属（串行+并行）；admit 三态（ok/404/409）
- [x] GREEN：shared 字段 + RunOptions.worker_id + executor stamp + admit_worker
- [x] 复核：runtime/shared 测试绿；默认 None 零回归

## S11-T3 三形态接入

- [x] RED：router /workers 路由用例；backend worker API（register 201/409/400、list、get 404、heartbeat、delete）+ create_run 准入；CLI worker 子命令解析 + --worker-id 透传；MCP worker_list/worker_heartbeat + run_pipeline.worker_id 白名单/schema
- [x] GREEN：router.mbt/app.mbt/worker_api.mbt + cli.mbt + mcp tools/protocol
- [x] 复核：backend/cmd/mcp 测试绿；既有断言仅 additive 快照增补

## S11-T4 文档与发布收口

- [x] docs/workers.md（新）+ api/mcp/README/roadmap 引用
- [x] scripts/e2e.sh worker 场景；Windows Git Bash 通过
- [x] 全 target check/test、coverage-gate、complexity；docs/quality/sprint-0.2.2.md
- [x] CHANGELOG + 版本 0.2.2（moon.mod/shared/version.mbt/health 黄金串/cmd 前缀断言）+ commit/tag/外发

## 追溯矩阵

| 需求 | 任务 | 测试证据 | 文档 |
| --- | --- | --- | --- |
| FR1 | S11-T1 | shared/worker_test.mbt | docs/workers.md §模型 |
| FR2 | S11-T1 | runtime/worker_store_wbtest.mbt | docs/workers.md §存储 |
| FR3 | S11-T1/T2 | core/worker_wbtest.mbt、runtime/worker_store_wbtest.mbt | docs/workers.md §健康 |
| FR4 | S11-T2 | runtime/execution_wbtest.mbt 增补、backend/worker_api_wbtest.mbt | docs/workers.md §路由 |
| FR5 | S11-T3 | backend/router_wbtest、cmd/cli_wbtest、mcp/mcp_wbtest 增补 | docs/api.md、docs/mcp.md |