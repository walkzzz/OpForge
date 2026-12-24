# 质量报告 · Sprint 14（v0.2.5）C2 跨进程数据目录锁 + schema_version 迁移框架

- 任务号：`S14-0.2.5-c2-lock-migration-2026-12-24`
- 基线：`v0.2.4`（`a130160`，tag v0.2.4 = origin/main）
- 档位：M（标准特性；additive 公开 API，缺省行为零回归）
- 日期：2026-12-24
- 退出标志（roadmap-0.2）：**并发写数据目录无损坏；格式变更经迁移框架而非静默改格式。**

## 1. 门禁结果（真实退出码，Git Bash 统一运行）

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 格式/接口 | `moon fmt` / `moon info` | exit 0；`.mbti` 全部 additive |
| 静态检查 | `moon check --deny-warn --target all` | exit 0，无警告 |
| 测试 | `moon test --deny-warn --target <t>` | native **309/309**（+21）、wasm 98/98、wasm-gc 98/98、js 100/100，均 exit 0 |
| 业务覆盖率 | `scripts/coverage-gate.sh` | 4061/4928 = **82.41%**（基线 82.36%，+0.05pp）≥ 80%，PASS |
| 全仓覆盖率 | `moon coverage report -f summary` | 5020/5887（基线 4916/5770） |
| 复杂度 | `tools/quality complexity --max 15` | 52 文件 / 698 函数，max=15（`runtime/executor.mbt:204`），违规 **0**，PASS |
| 变更覆盖率 cΔ | `scripts/diff-coverage-gate.sh --head WORKTREE` | 100/110 = **90.91%** ≥ 80%，PASS（**cΔ 门禁首次真实计分**；schema_migration.mbt 28/28=100%） |
| 端到端 | `scripts/e2e.sh` | exit 0；含新场景「concurrent data-dir writers (C2, 0.2.5)」 |
| 定向变异 | `tools/quality mutation runtime/data_lock.mbt --max-mutants 6 --min-score 80` | 首轮 66% → 定律7 补断言 → **100%（6/6）**，exit 0 |

## 2. 交付与事实证据

### 2.1 跨进程数据目录锁（C2 前半）

- `runtime/data_lock.mbt`：`{data_dir}/.opforge.lock` + OS 级 `File::try_lock(Exclusive)`；退避 10ms 起倍增封顶 50ms；`DEFAULT_DATA_LOCK_TIMEOUT_MS=10000` 超时 → `ErrorCode::Timeout`；进程死亡 OS 自动释放（无陈旧锁 hack）。
- 接入：四个写边界（`save_operator_store`/`save_workers`/`save_run_record`/`save_pipeline`）持锁包裹私有 `*_unlocked` 体；worker 三个 RMW（register/heartbeat/remove）**整体持锁 + 锁内重读磁盘**，跨进程无丢失更新。读路径无锁（原子 tmp+rename）。
- 防嵌套纪律：同进程二次 open+lock 自阻塞（Windows 按句柄互斥）——锁只在最外层，内层 unlocked 变体；写入 spec 与 persistence.md。
- **e2e 实证**：双 backend 共享同一数据目录，并行 worker 注册与 pipeline 保存 → 全部持久化、无 `.corrupt`（`.csiv/s14-f-e2e.txt`）。

### 2.2 schema_version 迁移框架（C2 后半）

- `runtime/schema_migration.mbt`：`SchemaMigration` + `apply_migrations`（注册序 BFS 最短链、visited 防环、逐跳错误透传、**终态 schema_version 强制校验**）。无路径/失败跳/终态不符均明确 Err，绝不静默损坏。
- 四加载入口 additive 可选参数 `migrations?= []`；空表行为与 0.2.4 逐字节一致（既有拒绝+.corrupt 测试零回归）。
- `SCHEMA_VERSION` 仍 "1.0"，本期不改格式；框架以合成迁移证明机制，未来格式变更必须注册迁移链（roadmap.md §3.3 政策落地）。

### 2.3 保证边界（诚实声明，docs/persistence.md §2.3）

- 保证：写串行化、worker RMW 跨进程一致、按 id 隔离写互不覆盖、读完整性、损坏备份流。
- 不保证（已知边界）：算子注册表跨进程快照复制（存在 `delete_operator`，无 tombstone 的 naive merge 会复活删除项，故不做）；日志追加跨进程互斥；网络文件系统锁语义。

## 3. 变异测试（定律7 闭环）

首轮（data_lock + schema_migration，total_found=38，selected=6）：4 杀 2 活 = 66%。存活均为真实断言缺口：

| 存活变异 | 根因 | 处置 |
| --- | --- | --- |
| 默认 `10000 -> 10001` | 无测试观测默认超时 | 提取 `DEFAULT_DATA_LOCK_TIMEOUT_MS` 公开常量 + 黄金断言 |
| `recursive=true -> false` | 夹具目录均存在，`allow_existing` 掩盖递归语义 | 新增嵌套不存在目录递归创建测试 |

复跑（data_lock 单文件，total_found=19，selected=6）：**6/6 = 100%**。运行后 git 甄别无变异残留。全量候选留周度。

## 4. 关键决策与风险

- **OS 级锁优于锁文件 hack**：崩溃自动释放、无 PID/陈旧锁清理；`try_lock` 轮询使超时可控、跨平台可测。
- **cΔ 门禁首次真实计分即暴露两个盲区并闭环**：迁移失败分支补测（+5 行）；新文件需 stage 才进入 diff（已记 issue，建议 WORKTREE 模式 `git add -N`，下个小 sprint 修）。
- **不做 naive merge**：删除语义使并集合并不可接受；跨进程注册表复制留专项（tombstone/版本向量）。
- 残余未覆盖：data_lock mkdir/open 失败 catch 等难触达防御分支（cΔ 10 行），沿用既定政策记录为已知限制。
- CSIV sync verify-failed（活动根 1.4.5 vs 远端 1.4.9 命名空间安装）复发，doctor PASS 不阻断，issue open。

## 5. 发布

- 版本三处同步 0.2.5；CHANGELOG [0.2.5]；roadmap-0.2 Sprint 14 收口 + 已知边界说明。
- commit + tag v0.2.5 经 `.csiv/github-push-api.py` 外发（tree/commit SHA 逐字节校验）；`moon publish` 发布 0.2.5。