# Sprint 14 (v0.2.5) 计划：C2 锁 + 迁移框架

## T1 锁实现要点（runtime/data_lock.mbt）

- 锁文件：`{data_dir}/.opforge.lock`（OpenOrCreate，ReadWrite）。OS 建议锁，进程死亡自动释放。
- acquire：mkdir(recursive,allow_existing) → open → 循环 `try_lock(Exclusive)`：成功→DataLock；失败/异常→退避 sleep（10ms 起，倍增封顶 50ms），累计等待 ≥ timeout_ms（默认 10000）→ close + `OpforgeError::timeout`。等待以累计 sleep 近似（确定性、可测）。
- release：unlock（catch 忽略）+ close。
- `with_data_lock[T](data_dir, action, timeout_ms?)`：acquire→Err 透传；Ok→`defer release`→action()。
- 接入（避免嵌套）：
  - operator_store：save_operator_store = with_data_lock(store.data_dir, save_operator_store_unlocked)。
  - worker_store：save_workers = with_data_lock(save_workers_unlocked)；register/heartbeat/remove 整体 with_data_lock，内部 load_workers（无锁）+ save_workers_unlocked。
  - run_store：save_run_record / save_pipeline 各自 with_data_lock 包裹原体（私有 unlocked 变体）。
- 读路径无锁；日志追加不在范围（spec §4）。

## T2 迁移框架要点（runtime/schema_migration.mbt）

- `SchemaMigration{from_version,to_version,migrate:(Json)->Result[Json,OpforgeError]}`。
- apply_migrations：from==to→Ok；BFS（注册序、visited 防环）找 from→to 链；逐跳应用（Err 附上下文透传）；终态 json 的 schema_version 必须 == to，否则 Err；无路径→Err internal（明确，不静默）。
- 接入（可选参数默认 []，空表零行为变更）：
  - operator_store.decode_snapshot(text, migrations)：parse 后若 migrations 非空且 schema_version 为 String 且 ≠ SCHEMA_VERSION → apply_migrations → from_json(迁移后)；失败→Err（消息含 schema_version）。load_operator_store(data_dir?, migrations?=[])。
  - worker_store.decode_worker_snapshot 同构；load_workers(data_dir, migrations?=[])。
  - run_store.load_run_record / load_pipeline_by_id：版本不符分支先尝试迁移链（非空时），成功继续、失败维持原拒绝。
- 迁移函数契约：终跳必须把 schema_version 置为目标版本（框架强制校验）。

## T3 测试与 e2e

- data_lock_wbtest：roundtrip/竞争超时/release 语义/助手错误透传+释放。
- schema_migration_wbtest：identity/单跳/多跳/无路径/环/失败跳/终态校验；四加载路径集成（合成 0.9→1.0）。
- e2e.sh 新场景：第二 backend 共享 DATA（不同端口），并行 curl 注册两算子 → 列表双在、无 .corrupt。

## 验证顺序

fmt/info/check → 四目标 test → coverage（业务≥82.36%）→ complexity → cΔ（本 Sprint 变更行 ≥80%）→ e2e（含并发场景）。

## 发布

版本三处 0.2.5 → commit(-F) → tag v0.2.5 → github-push-api.py（tag 名改 v0.2.5）→ moon publish → 复盘/自迭代。