# Sprint 14 · v0.2.5 C2 跨进程数据目录锁 + schema_version 迁移框架

- 任务号：`S14-0.2.5-c2-lock-migration-2026-12-24`
- 档位：M（标准特性：additive 公开 API，缺省行为零回归）
- 基线：`v0.2.4`（`a130160`，tag v0.2.4 = origin/main）
- 规格包：[specs/014-sprint-0.2.5-c2-lock-migration/](../specs/014-sprint-0.2.5-c2-lock-migration/spec.md)
- 来源：0.1.x backlog C2（`docs/quality/enhancement-2026-12-23.md` §6）；roadmap-0.2 Sprint 14。

## 主题与退出标志

并发写数据目录无损坏；格式变更经迁移框架而非静默改格式。

## 交付

- **T1 跨进程数据目录锁**（`runtime/data_lock.mbt`）：`{data_dir}/.opforge.lock` + OS 级 `File::try_lock(Exclusive)`，退避重试（10ms 起倍增封顶 50ms）至 `timeout_ms`（默认 10000）→ `ErrorCode::Timeout`；进程死亡 OS 自动释放，无陈旧锁。`acquire_data_lock` / `DataLock::release` / `with_data_lock`（defer 释放）/ `data_lock_path`。
- **锁接入（防嵌套纪律）**：四个写边界 `save_operator_store` / `save_workers` / `save_run_record` / `save_pipeline` 持锁包裹私有 `*_unlocked` 体；`register_worker` / `heartbeat_worker` / `remove_worker` 整个 RMW 持锁（锁内重读磁盘 + unlocked 保存），跨进程无丢失更新。读路径保持无锁（原子 tmp+rename）。
- **T2 迁移框架**（`runtime/schema_migration.mbt`）：`SchemaMigration{from_version,to_version,migrate}` + `apply_migrations`（注册序 BFS 最短链、visited 防环、逐跳错误透传、终态 schema_version 强制校验）。四加载入口 additive 可选参数 `migrations?= []`：空表零行为变更；非空且版本不符先走迁移链，失败维持明确拒绝。
- **T3 测试 +21**：`data_lock_wbtest.mbt`（7）+ `schema_migration_wbtest.mbt`（14：链语义 9 + 四路径成功集成 4 + 四路径失败拒绝 1）；e2e 新场景「concurrent data-dir writers (C2, 0.2.5)」双 backend 共享数据目录并行 worker 注册/pipeline 保存，断言全持久化且无 `.corrupt`。
- **T4 文档/版本**：`docs/persistence.md`（新）；版本三处同步 0.2.5；roadmap-0.2 Sprint 14 收口 + 已知边界说明；CHANGELOG [0.2.5]；质量报告。

## 关键决策

- **OS 级锁而非锁文件 hack**：`async/fs` 提供 `try_lock(Exclusive)`，进程崩溃自动释放——无需 PID/陈旧锁清理；`try_lock` 轮询而非阻塞 `lock`，超时可控、跨 Windows/POSIX 语义一致可测。
- **锁只在最外层**：同进程二次 open+lock 会自阻塞（Windows 按句柄互斥）；RMW 整体持锁 + 内层 unlocked 变体是唯一安全形态，写入 spec 与 persistence.md 纪律。
- **不做算子注册表 naive merge**：存在 `delete_operator`，无 tombstone 的并集合并会复活已删除算子；跨进程注册表复制（tombstone/版本向量）明确列为已知边界（persistence.md §2.3），C2 只承诺写串行化 + worker RMW 一致 + 无损坏。e2e 并发场景据此设计为 worker/pipeline（真实 RMW 与按 id 隔离写），而非分叉内存快照的算子全量覆盖。
- **迁移框架默认空注册表**：SCHEMA_VERSION 仍 "1.0"，无旧格式；框架以合成迁移（含失败/环/终态校验）证明机制，未来格式变更必须注册迁移链。终态强制校验杜绝「链走完但版本未更新」的静默损坏。

## 验证

见 [verification.md](../specs/014-sprint-0.2.5-c2-lock-migration/verification.md) 与 [质量报告](../docs/quality/sprint-0.2.5.md)。