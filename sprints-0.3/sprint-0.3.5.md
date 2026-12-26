# Sprint 20（v0.3.5）：远程 Worker 协议骨架

- 规格包：`specs/020-sprint-0.3.5-remote-worker-protocol/`
- 档位：M（跨包 shared/runtime/backend 新增协议骨架与持久化队列；仅 additive 公开接口；可回滚；无既有执行语义变更）
- 基线：v0.3.4（`e3b8a92`，tag `v0.3.4`，origin/main=`e3b8a92`）
- 路线图：`roadmap-0.3.md`（Sprint 20；里程碑 M15 远程骨架）
- 收口日期：2026-12-26

## 交付

1. **协议模型层**（`shared/remote_worker.mbt`，新）：
   - `RemoteTaskStatus{Pending, Running, Succeeded, Failed}`，`is_terminal`（`Succeeded`/`Failed` 为终态）；JSON 枚举沿用 opforge PascalCase 约定。
   - `RemoteTask{schema_version, id, worker_id, kind, payload, status, attempts, created_at, updated_at, result, error}` 及 `RemoteTask::new`（`Pending` / `attempts=0` / `result=None` / `error=None`）。
   - `RemoteTaskSnapshot{schema_version, tasks}`、`RemoteTaskRequest{id?, worker_id, kind, payload?}`、`RemoteTaskCompletion{worker_id, result}`、`RemoteTaskFailure{worker_id, error}` 及构造器/JSON 往返。
   - 可选字段 `None` 按既有协议约定从 JSON 中省略；Int64 时间戳按十进制字符串编码。
2. **队列存储与状态机**（`runtime/remote_task_store.mbt`，新）：
   - `remote_task_file_path`、`load_remote_tasks`、`save_remote_tasks`。
   - `create_remote_task`：锁内校验字段 + 只读 `admit_worker`（未知 404 / 离线 409）+ 重复 id 409 + 缺省 id `task-<now_ms>[-N]`。
   - `list_remote_tasks`（`created_at` 升序、`id` 升序）、`get_remote_task`。
   - `claim_remote_task`：锁内准入，领取目标 Worker 最早 `Pending` 任务，转为 `Running` 且 `attempts += 1`；无待领取 404。
   - `complete_remote_task` / `fail_remote_task`：仅 `Running` 且 Worker 匹配；终态或错误状态 409；失败 `error` 去空白非空。
   - 全部 RMW 在 `runtime.with_data_lock` 数据锁内执行（复用 S16 一致性入口，不嵌套取锁）；原子写 `.tmp + rename`；缺失文件为空队列，损坏/不一致快照备份 `.corrupt` 并返回结构化 `INTERNAL_ERROR`。
   - `validate_remote_task_entry` 拆分为 `validate_remote_task_fields` / `validate_remote_task_outcome` + 包装函数，满足复杂度阈值。
3. **HTTP 端点**（`backend/remote_task_api.mbt` 新 + `backend/router.mbt` / `backend/app.mbt`）：
   - `POST /api/v1/remote-tasks`（201）、`GET /api/v1/remote-tasks`、`GET /api/v1/remote-tasks/{id}`；
   - `POST /api/v1/workers/{id}/tasks/claim`、`POST /api/v1/remote-tasks/{id}/complete`、`POST /api/v1/remote-tasks/{id}/fail`；
   - 错误语义：400 非法 JSON/字段、404 未知 Worker/任务、409 离线 Worker/重复 id/非法状态或 Worker 不匹配、405 方法、404 未知路径；既有端点行为不变。
   - 不新增 CLI/MCP 命令，既有接口零变更。
4. **参考 Worker**（`examples/remote_worker/loopback_worker.py`，新）：仅 Python 3 标准库；注册（201；409 容忍）、显式 `Content-Type: application/json` 心跳、领取、`echo` 完成、未知 `kind` 失败回报；输出一行 JSON 摘要；支持 `--once` 与 `--max-tasks`。
5. **端到端**（`scripts/e2e.sh` 新场景「remote worker loopback (0.3.5)」）：空队列注册 → echo 投递/领取/完成 → 重复投递/重复完成 409 → 未知 Worker 404 → 未知 kind 回报 Failed → 队列耗尽 → `e2e completed successfully`。
6. **文档与版本**：`docs/remote-worker-protocol.md`（新）；`docs/workers.md` §9、`docs/api.md` §8（节号顺延）、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md` [0.3.5]、`roadmap-0.3.md`；版本三处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）升至 `0.3.5`；`moon info && moon fmt` 完成，`.mbti` diff 全部 additive。

## 验证（详见 specs/020 verification.md）

- `moon check --deny-warn --target all` exit 0；native **396/396**（基线 380，+16：shared +4、runtime +9、backend +3）；wasm 142/142（+4）；wasm-gc 142/142（+4）；js 144/144（+4）
- 业务覆盖 **5537/6452 = 85.82%**（基线 5175/6060 = 85.40%，+0.42pp；达到 S20 目标 ≥85.40% 且 PASS floor 80%）；全仓 6262/7177
- 复杂度 60 文件/808 函数，max=15（runtime/executor.mbt:204），违规 **0**
- cΔ：self-test PASS；WORKTREE **91.77%**（301/328，6 变更文件）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（含新回环场景）；`.mbti` 仅 additive（新类型/函数/Route 枚举项 + 版本常量）
- 定向变异 `shared/remote_worker.mbt`：3 候选全部 KILLED（3/3，score 100%，0 survived/error；候选量 <5 属小样本，仅作趋势，已在 verification 声明）

## 已知边界

- 鉴权/授权、TLS、多租户、配额、跨主机发现明确推迟；仅用于受信 `127.0.0.1` 回环验证，不得暴露公网。
- 无租约、重试、自动回收与取消端点：Worker 领取后崩溃会使任务停留在 `Running`。
- 参考 Worker 仅实现 `echo`，不加载流水线执行引擎；流水线步骤级远程调度与真实远程执行推迟。
- `remote-tasks.json` 仅接受 `schema_version="1.0"`；首个格式变更时接入 `runtime/schema_migration.mbt` 框架。
- 既有 `worker_id` 运行提交语义不变：`POST /api/v1/runs` 带 `worker_id` 仍为准入 + 归属记录 + 本地执行。