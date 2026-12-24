# Spec 011 · Sprint 11（v0.2.2）Worker 注册与健康检查

- 任务号：`S11-0.2.2-workers-2026-12-24`，档位 M
- 上游：[roadmap-0.2.md](../../roadmap-0.2.md) Sprint 11 / M7
- 基线：v0.2.1（commit 1a91295，已发布）；wasm 88 / wasm-gc 88 / js 90 / native 251 全绿

## 1. 问题与目标（What/Why）

0.2.1 已兑现 DAG 结构并行，但执行体只有隐式本地进程，无法为 0.2.3 外部算子接入提供承载模型。
本 Sprint 建立 **Worker 描述模型 + 注册/心跳/超时摘除生命周期 + 运行准入路由**（本地进程 Worker 优先）。

### 需求（可追踪）

- **FR1 Worker 描述模型**：`WorkerDescriptor`（id/name/kind/capabilities/max_parallel_steps/heartbeat_timeout_ms/status/registered_at/last_heartbeat_at），JSON 往返，`schema_version="1.0"`；`WorkerKind` 仅 `LocalProcess`（扩展点）；`WorkerStatus` = `Active | Offline`。
- **FR2 生命周期存储**：`{data_dir}/workers.json` 快照持久化（原子写、损坏备份 `.corrupt`、schema 严格校验，沿用 operators.json 约定）；注册（重复 id → 409）、查询、列表、删除（未知 → 404）。
- **FR3 心跳与健康检查**：heartbeat 刷新 `last_heartbeat_at` 并置 Active；健康为**读时派生**：`now - last_heartbeat_at > heartbeat_timeout_ms` → Offline（等于阈值仍 Active）；摘除 = 派生 Offline + 运行准入拒绝，不物理删除记录。
- **FR4 运行路由（准入）**：`RunRequest.worker_id` 可选；指定时未知 worker → 404、Offline → 409；准入通过后 `RunRecord.worker_id` 记录归属（additive 可选字段，None = 隐式本地，0.1.x 行为不变）。执行仍在本地引擎（外部派发属 0.2.3，显式非目标）。
- **FR5 三形态接入**：API `/api/v1/workers` 全生命周期；CLI `worker register/list/get/heartbeat/remove` + `run start --worker-id`；MCP 新增 `worker_list`、`worker_heartbeat` 工具 + `run_pipeline.worker_id` 参数（注册/删除经 API/CLI，与算子注册不进 MCP 的既有设计一致）。

### 非目标

外部 Worker 真实派发（0.2.3）；远程/分布式 Worker、鉴权；后台定时摘除线程（读时派生足够）；前端 Worker 管理页；GPU 路由。

## 2. 约束与兼容

- 全部新字段可选带默认；缺省行为与 0.2.1 完全一致（默认串行、隐式本地执行）。
- 持久化 `schema_version` 策略不变；workers.json 为新文件，无迁移；旧 RunRecord 缺 worker_id 解码为 None。
- 公共接口变更以 `.mbti` diff 为准逐条进 CHANGELOG；复杂度 ≤15/函数；业务覆盖率 ≥80%。
- 回滚：不传 worker_id 即旧行为；worker 模块（shared/worker.mbt、core/worker.mbt、runtime/worker_store.mbt、backend/worker_api.mbt）独立可整体 revert。

## 3. 验收（退出标志）

1. Worker 生命周期 API/CLI 闭环 + 心跳超时摘除回归测试全绿（含边界：恰好等于阈值仍 Active）。
2. 带 worker_id 的运行准入三态（成功/404/409）测试全绿；RunRecord 归属可见（API/CLI run get）。
3. 默认路径零回归：全 target 既有断言不修改通过（黄金快照仅 additive 增补）。
4. e2e 增 worker 场景（注册→心跳→带 worker 运行→超时拒绝→删除）Windows Git Bash 通过。
5. 全门禁绿：check/test 全 target、coverage ≥80%、complexity 0 违规。