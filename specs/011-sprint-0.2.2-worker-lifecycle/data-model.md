# Data Model 011 · Worker 与运行归属

## WorkerDescriptor（shared/worker.mbt，新）

| 字段 | 类型 | 默认（::new(id,name)） | 说明 |
| --- | --- | --- | --- |
| schema_version | String | "1.0"（SCHEMA_VERSION） | 持久化兼容锚 |
| id | String | 必填 | 安全路径分量（[A-Za-z0-9._-]，非空/./..） |
| name | String | 必填非空 | 展示名 |
| kind | WorkerKind | LocalProcess | 枚举，仅 LocalProcess（0.2.3 扩展） |
| capabilities | Capabilities | cpu=true,gpu=false | 复用算子能力模型 |
| max_parallel_steps | Int32 | 1 | 容量声明（>0；本期仅记录，不做调度约束） |
| heartbeat_timeout_ms | Int32 | 30000 | >0；读时派生 Offline 的阈值 |
| status | WorkerStatus | Active | Active/Offline；读路径按 last_heartbeat 派生 |
| registered_at | Int64 | 0（注册时服务器时钟） | 毫秒 |
| last_heartbeat_at | Int64 | 0（注册时=registered_at） | 毫秒；heartbeat 刷新 |

## WorkerSnapshot（持久化 `{data_dir}/workers.json`）

`{schema_version:"1.0", workers:[WorkerDescriptor...]}`；原子写 tmp+rename；损坏备份 `.corrupt`；schema 不符拒绝加载（沿用 operators.json 约定）。

## 健康派生（core/worker.mbt，纯函数）

`worker_effective_status(d, now_ms) = if now_ms - d.last_heartbeat_at > d.heartbeat_timeout_ms { Offline } else { Active }`
边界：差值 == 阈值 → Active。heartbeat/register → last_heartbeat=now、status=Active。

## 运行归属（additive）

- `RunRequest.worker_id : String?`（None=隐式本地）
- `RunOptions.worker_id : String?`
- `RunRecord.worker_id : String?`（submit 后 stamp；旧记录缺字段解码 None）

## 准入语义

指定 worker_id：未知 → 404 NOT_FOUND；派生 Offline → 409 CONFLICT；Active → 放行并 stamp。删除 worker 不影响已准入运行（记录保留归属 id）。