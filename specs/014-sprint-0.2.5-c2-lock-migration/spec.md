# Sprint 14 (v0.2.5) 规格：C2 跨进程数据目录锁 + schema_version 迁移框架

- task_id: S14-0.2.5-c2-lock-migration-2026-12-24
- 档位：M（标准特性；additive 公开 API，缺省行为零回归）
- 基线：0.2.4（a130160，tag v0.2.4，origin/main）
- 来源：0.1.x backlog C2（docs/quality/enhancement-2026-12-23.md §6）；roadmap-0.2.md Sprint 14。
- 退出标志（roadmap-0.2）：**并发写数据目录无损坏；格式变更经迁移框架而非静默改格式。**

## 1. 目标（What/Why）

1. **跨进程写串行化**：多个 opforge 进程（backend/CLI/MCP）共享同一数据目录时，持久化写入必须互斥，杜绝并发写竞态。现状仅有 tmp+rename 原子替换（单文件不损坏），但无跨进程互斥。
2. **迁移框架**：把 roadmap.md §3.3「加载旧版本数据时提供迁移函数或给出明确错误，禁止静默损坏」落成可注册、可链式执行、可验证的框架。当前 SCHEMA_VERSION="1.0" 无旧格式，框架随附空默认注册表；未来格式变更必须经框架。

## 2. 事实基础（DISCOVER）

- `moonbitlang/core/async/fs` 提供 OS 级文件锁：`File::lock(Lock)`、`File::try_lock(Lock) -> Bool raise`、`File::unlock()`，`Lock::{Shared,Exclusive}`；进程退出/崩溃由 OS 自动释放（无陈旧锁问题）。
- runtime 为 native-only 包（moon.pkg supported_targets="native"）。
- 写边界：`save_operator_store`（operator_store.mbt:313）、`save_workers`（worker_store.mbt:119）、`save_run_record`（run_store.mbt:116）、`save_pipeline`（run_store.mbt:443）。
- RMW 操作：`register_worker`/`heartbeat_worker`/`remove_worker` 均 load_workers→修改→save_workers；锁必须覆盖整个 RMW，内部 save 不得再次加锁（同进程二次加锁会死锁）。
- `seed_example_operators` 末尾调用 save_operator_store（单次，无嵌套）。
- schema 校验现状：operator/worker 在 validate_*_snapshot 拒绝非 SCHEMA_VERSION；run_record/pipeline 在加载时内联拒绝。错误码 `ErrorCode::Timeout` 已存在；`@async.sleep(ms)` 可用。

## 3. 范围（In Scope）

- **T1 锁**：`runtime/data_lock.mbt`——`DataLock`、`acquire_data_lock(data_dir, timeout_ms?=10000)`（`.opforge.lock` OpenOrCreate + try_lock(Exclusive) 退避重试至超时→Timeout 错误）、`DataLock::release`、`with_data_lock` 泛型助手。接入四个 save 边界；worker 三个 RMW 操作整体持锁 + 私有 `save_workers_unlocked`。读路径保持无锁（原子替换保证读到完整新旧之一）。
- **T2 迁移框架**：`runtime/schema_migration.mbt`——`SchemaMigration{from_version,to_version,migrate}`、`apply_migrations(json,from,to,migrations)`（BFS 注册序找链、逐跳应用、环安全、终态 schema_version 必须等于 to 否则 Err、无路径明确 Err）。四个加载路径增可选参数 `migrations? : Array[SchemaMigration] = []`：空注册表时行为与现状逐字节一致；非空且版本不符时先尝试迁移链。
- **T3 测试**：锁获取/释放/竞争超时/助手释放语义；迁移单跳/多跳/无路径/环/失败跳/终态校验；operator/worker/run/pipeline 加载迁移集成（旧版本文件经迁移加载成功；无迁移仍拒绝+.corrupt）；e2e 新增「concurrent data-dir writers (C2)」：两个 backend 共享数据目录并行注册，断言双算子均在且无 .corrupt。
- **T4 文档/版本**：docs/persistence.md（新：锁设计/保证边界/迁移框架用法/schema 政策）；roadmap-0.2 Sprint 14 链接与退出标志回写；CHANGELOG [0.2.5]；sprints-0.2/sprint-0.2.5.md；docs/quality/sprint-0.2.5.md；版本三处同步 0.2.5。

## 4. 不在范围（Out of Scope）

- 读路径加锁（原子替换已保证读完整性；共享锁留后续按需）。
- 日志追加（append_step_log）跨进程互斥（同进程单写者；记录为已知边界）。
- 真实旧格式迁移（无 0.x 旧格式存在；框架以合成迁移测试证明）。
- 分布式锁/远程 Worker；schema_version  bump（仍 "1.0"）。

## 5. 验收标准（AC，可证伪）

- AC1：acquire_data_lock 获取后 `.opforge.lock` 存在；第二获取（timeout_ms=100）返回 Timeout；release 后再获取成功。
- AC2：with_data_lock 正常/错误路径均释放锁（后续 acquire 成功）；action 结果/错误原样透传。
- AC3：worker RMW 持锁期间 save_workers_unlocked 不二次加锁（register/heartbeat/remove 在持锁助手内完成，无死锁，native 全绿）。
- AC4：apply_migrations——identity/单跳/多跳/无路径 Err/环安全/失败跳 Err/终态版本校验 Err 各有断言测试。
- AC5：旧 schema_version 文件经注册迁移在 operator/worker/run/pipeline 四路径加载成功；空注册表行为与 0.2.4 一致（既有拒绝+.corrupt 测试不回归）。
- AC6：e2e 并发场景 exit 0：两 backend 共享数据目录并行注册后双算子均存在、无 .corrupt。
- AC7：四目标测试全绿（native ≥288 不降）；业务覆盖 ≥82.36% 不降；complexity max ≤15 违规 0；check --deny-warn 绿；cΔ 门禁对本 Sprint 变更行 ≥80%。
- AC8：版本三处同步 0.2.5；.mbti 变更全部 additive（新 pub 项 + 可选参数），逐条入 CHANGELOG。

## 6. 风险与回退

- 同进程嵌套加锁死锁 → 设计上锁只在最外层（save 边界 / RMW 整体），内部 unlocked 变体；测试覆盖 RMW 全链路。
- Windows/POSIX 锁语义差异 → 用 try_lock 轮询而非阻塞 lock，超时可控；e2e 双进程真实验证。
- 迁移链静默损坏 → 终态 schema_version 强制校验 + 无路径明确 Err + 既有 corrupt 备份流不变。
- 回退：移除 data_lock/schema_migration 与接入点、还原可选参数即回到 0.2.4 行为；无持久化格式变更。