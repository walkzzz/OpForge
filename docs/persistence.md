# 持久化层：数据目录锁与 schema 迁移框架（v0.2.5 / C2）

本文档描述 `runtime` 持久化层的并发与格式演进契约。对应规格：`specs/014-sprint-0.2.5-c2-lock-migration/`。

## 1. 存储布局

| 文件 | 写入入口 | 粒度 |
|---|---|---|
| `{data_dir}/operators.json` | `save_operator_store` | 全量快照 |
| `{data_dir}/workers.json` | `save_workers` / `register_worker` / `heartbeat_worker` / `remove_worker` | 全量快照（RMW） |
| `{data_dir}/runs/<run_id>/run.json` | `save_run_record` | 单 run |
| `{data_dir}/pipelines/<id>.json` | `save_pipeline` | 单 pipeline |
| `{data_dir}/generated/<script_name>` | `save_generated_script`（v0.3.3） | 单生成脚本（幂等：同内容 `Ok`、不同内容 `CONFLICT`；**非 schema 制品**，不参与迁移，可重建） |
| `{data_dir}/.opforge.lock` | `acquire_data_lock`（内部） | 锁文件 |

所有数据文件写入均为「临时文件 + 原子 rename」：读者任何时刻看到的都是完整的新文件或旧文件，不会读到半截 JSON。

`{data_dir}/generated/`（v0.3.3 起）不属于 schema 数据（`SCHEMA_VERSION` 不覆盖）：脚本由 `save_generated_script` 幂等落盘（先校验脚本路径段安全，同名不同内容报 `CONFLICT` 而非覆盖），随后（可选）的注册仍经 `mutate_operator_store` RMW 入口写入 `operators.json`。落盘与注册非原子：注册失败可能留下孤儿脚本，不影响注册表一致性；详见 [operator-generation.md](operator-generation.md)。

## 2. 跨进程数据目录锁

### 2.1 机制

- 锁文件：`{data_dir}/.opforge.lock`，以 `OpenOrCreate` 打开。
- 使用 OS 级建议锁（`moonbitlang/core/async/fs` 的 `File::try_lock(Exclusive)`）：
  - Windows：按文件句柄互斥；POSIX：按 open file description 互斥。
  - **进程退出或崩溃时由 OS 自动释放**——不存在陈旧锁，无需 PID 文件或超时清理 hack。
- 获取策略：`try_lock` 非阻塞尝试 + 退避重试（10ms 起、倍增、封顶 50ms），超过 `timeout_ms`（默认 10000ms）返回 `ErrorCode::Timeout` 结构化错误，绝不无限等待。
- API：
  - `acquire_data_lock(data_dir, timeout_ms?=10000) -> Result[DataLock, OpforgeError]`
  - `DataLock::release()`：解锁并关闭句柄。
  - `with_data_lock(data_dir, action, timeout_ms?)`：持锁执行 `action`，成功/失败均释放（`defer`）。

### 2.2 接入点与防嵌套纪律

锁只加在**最外层写入边界**，内部持久化体为私有 `*_unlocked` 变体：

- `save_operator_store` → 持锁 → `save_operator_store_unlocked`
- `save_workers` → 持锁 → `save_workers_unlocked`
- `register_worker` / `heartbeat_worker` / `remove_worker` → **整个读-改-写持锁** → 内部 `load_workers`（无锁读）+ `save_workers_unlocked`
- `save_run_record` / `save_pipeline` → 持锁 → 各自 `*_unlocked`

**禁止嵌套取锁**：同进程对同一锁文件二次 open + lock 会自阻塞（Windows 按句柄互斥）。任何新的 RMW 操作必须沿用「外层 `with_data_lock` + 内层 unlocked」模式。

### 2.3 保证边界（诚实声明）

**保证：**

1. 并发写串行化：任意时刻至多一个进程执行数据文件写入；tmp+rename 不会交错。
2. Worker RMW 跨进程一致：注册/心跳/移除在锁内重读磁盘，两个进程并行注册不同 worker 均持久化，无丢失更新（e2e「concurrent data-dir writers」场景以双 backend 真实验证）。
3. **算子注册表 RMW 跨进程一致（0.3.1 / Sprint 16，L1 收口）**：`mutate_operator_store` 在进程内锁 + 数据目录锁内重读磁盘快照、应用变更、原子写回。backend 五个变更端点（register/update/activate/deprecate/delete）全部经此入口。两个进程并行注册不同算子均持久化（无丢失更新）；一方删除后另一方的后续变更不会复活被删算子；同 id@version 并发注册恰一成功（另一个 Conflict）。锁内重读失败（损坏盘）直接报错，不备份、不清空、不静默丢数据。e2e 并发场景以双 backend 并行注册 + 跨进程 DELETE 真实验证。
4. 单 run / 单 pipeline 文件按 id 隔离，并发写不同 id 互不覆盖。
5. 读路径无锁：原子 rename 保证读完整性；损坏文件仍走 `.corrupt` 备份 + 结构化错误。

**不保证（已知边界，非本期目标）：**

- **整体快照保存的分叉覆盖**：`save_operator_store` 仍以调用方内存快照为权威写全量，保留为**单写者批量接口**（如启动播种）。长期存活且内存视图分叉的进程若绕过 RMW 入口直接整体保存，后写者仍会覆盖先写者。受支持的变更流（backend 五端点）已全部走 RMW，不受此边界影响。离线分叉快照合并（tombstone/版本向量）仅当出现真实需求时立项（roadmap-0.3 out of scope）。
- **跨进程读新鲜度**：读路径走进程内快照，不加锁不重读；进程 A 的变更对进程 B 的可见性以 B 的下一次 RMW 重读或重新加载为准（e2e 断言经最后写者读取磁盘真值）。
- **日志追加**（`append_step_log`）：同进程单写者语义，未加跨进程锁。
- 分布式/远程数据目录（网络文件系统上的建议锁语义不由本项目保证）。

## 3. schema_version 迁移框架

### 3.1 政策（roadmap.md §3.3）

> 加载旧版本数据时提供迁移函数或给出明确错误，禁止静默损坏。

当前 `SCHEMA_VERSION = "1.0"`，无历史旧格式；框架随附**空默认注册表**。未来任何格式变更必须注册迁移链，不得直接改格式后静默拒绝旧数据。

### 3.2 API

```moonbit
pub(all) struct SchemaMigration {
  from_version : String
  to_version : String
  migrate : (@json.Json) -> Result[@json.Json, @shared.OpforgeError]
}

pub fn apply_migrations(
  json : @json.Json,
  from_version : String,
  to_version : String,
  migrations : Array[SchemaMigration],
) -> Result[@json.Json, @shared.OpforgeError]
```

语义：

- `from == to`：原样返回（identity）。
- 否则按**注册序 BFS** 找最短迁移链（确定性），逐跳应用；visited 集合保证环安全。
- 三类明确错误（绝不静默）：无路径（`no migration path ...`）、某跳失败（`migration X -> Y failed: ...`）、**终态校验失败**——链结果的 `schema_version` 必须等于目标版本，否则报错。迁移函数契约：终跳必须把 `schema_version` 置为目标版本。

### 3.3 加载路径接入

四个加载入口均新增可选参数 `migrations? : Array[SchemaMigration] = []`（additive，缺省行为与 0.2.4 逐字节一致）：

- `load_operator_store(data_dir?, migrations?=[])`
- `load_workers(data_dir, migrations?=[])`
- `load_run_record(data_dir, run_id, migrations?=[])`
- `load_pipeline_by_id(data_dir, pipeline_id, migrations?=[])`

行为：空注册表 → 与现状完全一致（不支持的版本被拒绝，operator/worker 损坏流仍 `.corrupt` 备份）；非空且文件 `schema_version` 不符 → 先尝试迁移链，成功则继续正常解码与校验，失败则维持明确拒绝。

### 3.4 注册示例（未来格式变更时）

```moonbit
let migrations = [
  {
    from_version: "1.0",
    to_version: "1.1",
    migrate: json => {
      match json {
        Object(map) => {
          // ...字段变换...
          map.set("schema_version", @json.Json::string("1.1"))
          Ok(@json.Json::object(map))
        }
        _ => Err(@shared.OpforgeError::internal("expected object"))
      }
    },
  },
]
let store = load_operator_store(Some(dir), migrations~)
```

## 4. 验证

- 单元/白盒：`runtime/data_lock_wbtest.mbt`（获取/竞争超时/释放语义/零超时）、`runtime/schema_migration_wbtest.mbt`（identity/单跳/多跳/无路径/环/失败跳/终态校验/最短路径优先 + 四加载路径集成）。
- e2e：`scripts/e2e.sh`「concurrent data-dir writers (C2, 0.2.5)」——双 backend 共享数据目录，并行 worker 注册与 pipeline 保存，断言全部持久化且无 `.corrupt`。