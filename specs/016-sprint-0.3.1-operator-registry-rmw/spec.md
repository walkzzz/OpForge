# Sprint 16 (v0.3.1) 规格：算子注册表跨进程一致性（RMW 变更入口，L1 收口）

- task_id: S16-0.3.1-operator-registry-rmw-2026-12-24
- 档位：M（跨进程行为变更，可回滚；无持久化格式变更）
- 基线：0.2.6（aa8d23f + 补 7b002ed，tag v0.2.6，origin/main=7b002ed）
- 来源：0.2.x 收官复盘 L1（docs/persistence.md §2.3 已知边界）；roadmap-0.3 Sprint 16。

## 1. 目标（What/Why）

1. **跨进程并发变更无损**：两个进程（backend）共享数据目录并发注册/更新/激活/弃用/删除算子时，任何已成功的变更不得被另一进程的整体快照写覆盖丢失。
2. **删除不复活**：进程 A 删除算子后，进程 B 的后续变更不得把被删算子带回磁盘。
3. **同记录竞争恰一成功**：并发注册同一 id@version（或并发激活同一 draft）时，恰好一个成功，另一个得到既有语义的 Conflict/NotFound 错误。
4. **HTTP 契约零回归**：五个变更端点的请求/响应/状态码/错误语义与 0.2.6 逐字节一致。

Why：S14 的锁只保证写串行化与文件不损坏；算子变更仍是「内存快照整体覆盖写」，分叉快照后写覆盖先写（丢失更新），且删除会被陈旧快照复活。自动生成（S18）将程序化批量注册，必须先收口此边界。

## 2. 事实基础（DISCOVER）

- `runtime/operator_store.mbt`：`FileOperatorStore{data_dir, operators:Array, lock:@async.Mutex}`；trait `put/remove` 仅改内存；`save_operator_store` = `with_data_lock` → `save_operator_store_unlocked`（整体快照原子写，**不重读磁盘**）。
- `backend/app.mbt`：五个 handler（register/update/activate/deprecate/delete）= `store.lock()` → `@core.X`（同步内存变更）→ `respond_persisted`（内部 `save_operator_store` + 响应）。`respond_persisted` 仅这五处使用。
- `core/registry.mbt`：`register_operator` 拒绝重复 id@version、Active 注册弃用同 id 其他 Active；`delete_operator` 仅 Draft 可删；五者均返回 `Result[OperatorDescriptor, OpforgeError]`。
- MCP 对算子只读（list/get/validate/run）；CLI 构造 HTTP 请求经 backend。变更面收敛为五个 backend handler。
- `runtime/worker_store.mbt`：`register_worker` 已示范 RMW（`with_data_lock` → `load_workers` → 变更 → `save_workers_unlocked`）。
- `runtime/data_lock.mbt`：`with_data_lock[T](data_dir, action : async () -> Result[T, OpforgeError], timeout_ms~=10000)`；同进程嵌套 open+lock 会自阻塞（S14 教训），内部必须用 unlocked 变体。
- `seed_example_operators`：仅空 store 时播种相同示例算子，跨进程竞态无害（幂等并集），本期不改。
- 数组清空：仓库无 `.clear()` 用例；`Array::remove(index)` 已验证可用（operator_store.mbt:116）。

## 3. 范围（In Scope）

- **T1 runtime**：新增 `pub async fn[T] mutate_operator_store(store, mutation : (FileOperatorStore) -> Result[T, OpforgeError], migrations? : Array[SchemaMigration] = [])`——进程内 `store.lock()`（defer unlock）→ `with_data_lock` → 锁内从磁盘重读（缺文件→空；**stat 失败→Err，不得猜测为缺文件**；解码/校验失败→Err 且不写不备份）刷新 `store.operators` → 应用 `mutation`（Err→不保存）→ `save_operator_store_unlocked`。私有 `mutate_operator_store_locked` 承载锁内体。定稿于独立文件 `runtime/operator_rmw.mbt`（REFACTOR，便于定向变异）。
- **T2 backend**：五个 handler 改为 `mutate_operator_store(store, (s) => @core.X(s, ...))`；`respond_persisted` 重构为 `respond_operator_result(status, reason, result)`（仅日志+响应，不再保存——保存已在 mutate 内完成）。
- **T3 测试**：runtime 双 store 并发回归（丢失更新/删除复活/恰一成功/失败不写/损坏盘报错不备份/缺文件创建/迁移参数透传）；既有 backend operator_api_wbtest 全绿证明 HTTP 零回归。
- **T4 e2e**：并发场景扩展——双 backend 并行注册算子 + 一方删除 draft，断言终态注册表含全部新增且被删项不在。
- **T5 收口**：版本三处 0.3.1；docs/persistence.md §2.3 更新（L1 对受支持变更流收口；离线分叉快照合并仍为边界）；roadmap-0.3（已建）Sprint 16 链接；CHANGELOG [0.3.1]；sprints-0.3/sprint-0.3.1.md；docs/quality/sprint-0.3.1.md；specs/016 verification.md。

## 4. 不在范围（Out of Scope）

- 持久化格式变更 / tombstone / 版本向量 / SCHEMA_VERSION bump（RMW 重读已覆盖全部受支持变更流；离线分叉合并明确推迟，见 roadmap-0.3）。
- `save_operator_store` 整体快照接口移除（保留为单写者批量接口，文档声明边界）。
- seed_example_operators 改造（幂等播种，竞态无害）。
- MCP/CLI 变更（MCP 只读；CLI 经 HTTP 自动受益）。
- 读路径加锁（原子 tmp+rename 已保证读完整性）。

## 5. 验收标准（AC，可证伪）

- AC1 丢失更新证伪：storeA/storeB 共享目录（各持陈旧快照），A mutate 注册 op1、B mutate 注册 op2 → 重读磁盘 op1、op2 均在。（修复前整体快照写模式可复现丢失：B 后写覆盖 op1。）
- AC2 删除不复活：A mutate 删除 draft op1，B（陈旧快照含 op1）mutate 注册 op3 → 重读磁盘 op1 不在、op3 在。
- AC3 恰一成功：A、B 并发 mutate 注册同一 id@version → 恰一个 Ok，另一个 Conflict；磁盘仅一条。
- AC4 失败不写：mutation 返回 Err → 磁盘字节不变；损坏盘 mutate → Err 且原文件不被备份/清空。
- AC5 HTTP 零回归：既有 operator_api_wbtest 全绿；四目标测试不降（native ≥309+新增）；业务覆盖 ≥82.41%；complexity 违规 0；cΔ WORKTREE 新增行 ≥80%；e2e exit 0 含新并发算子场景。
- AC6 版本三处 0.3.1；`.mbti` 变更仅新增 `mutate_operator_store`（+ 版本常量）；CHANGELOG/roadmap/persistence/质量报告齐备且数字与实测一致。

## 6. 风险与回退

- 同进程嵌套锁自阻塞 → mutate 内只用 `save_operator_store_unlocked`；handler 不再显式 `store.lock()`（mutate 内部持有）。
- 锁内重读失败（损坏盘）→ 直接 Err，不备份不清空（与 load 的备份语义区分：变更路径不得静默丢数据）。
- mutation 成功但保存失败 → 内存已变更、磁盘未变（与 0.2.6 respond_persisted 失败语义一致），返回 Err；文档声明。
- 回退：还原 operator_store.mbt 新增函数 + app.mbt 五 handler 即回 0.2.6 行为；无格式变更。