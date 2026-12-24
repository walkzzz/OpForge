# Sprint 14 (v0.2.5) 任务：C2 锁 + 迁移框架

- [x] T1.1 runtime/data_lock.mbt（DataLock/acquire/release/with_data_lock）
- [x] T1.2 operator_store save 边界接入（unlocked 变体）
- [x] T1.3 worker_store save + register/heartbeat/remove RMW 整体持锁
- [x] T1.4 run_store save_run_record/save_pipeline 接入
- [x] T2.1 runtime/schema_migration.mbt（SchemaMigration/apply_migrations BFS+终态校验）
- [x] T2.2 operator/worker decode + load 可选 migrations 接入
- [x] T2.3 run_record/pipeline load 可选 migrations 接入
- [x] T3.1 data_lock_wbtest（获取/嵌套目录/竞争/释放/助手/默认常量，7 条）
- [x] T3.2 schema_migration_wbtest（链/环/无路径/终态/四路径成功+失败集成，14 条）
- [x] T3.3 e2e.sh concurrent data-dir writers 场景（双 backend，exit 0）
- [x] T3.4 docs/persistence.md
- [x] T4.1 版本三处 0.2.5 + roadmap-0.2 Sprint14 回写 + CHANGELOG [0.2.5]
- [x] T4.2 sprints-0.2/sprint-0.2.5.md + docs/quality/sprint-0.2.5.md + specs/014 verification.md
- [x] V1 四目标 test（native 309/wasm 98/wasm-gc 98/js 100）+ coverage 82.41% + complexity max15 违规0 + check --deny-warn all + info/fmt（.mbti additive）+ cΔ 90.91%
- [x] V2 e2e（含并发场景）exit 0
- [x] V3 定向变异（data_lock，6 变异体）66%→补断言→100%
- [x] R1 commit c7292a2 + tag v0.2.5 + 外发（tree/commit SHA 一致）+ moon publish 200 OK
- [x] R2 复盘（38 issues，0 blocker/3 历史 major 已解决）+ 自迭代（4 提案未 apply）+ 可视化交付