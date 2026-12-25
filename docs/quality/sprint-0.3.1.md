# Sprint 16（v0.3.1）质量报告：算子注册表跨进程一致性（RMW 变更入口，L1 收口）

- 日期：2026-12-25（首轮实现与验证 2026-12-24）
- 档位：M（跨进程行为变更，可回滚；无持久化格式变更）
- 基线：v0.2.6（origin/main=7b002ed）
- 证据：`.csiv/s16-final-out.txt`（首轮备份 `s16-final-round1.txt`）、`.csiv/s16-f-*.txt`、`.csiv/s16-mutation-round1.txt`、`.csiv/s16-mutation2.txt`、`.csiv/s16-mbti-diff.txt`、`.csiv/s16-gate-out.txt`（gitignored）

## 1. 摘要

收口 0.2.x 限制台账 L1：算子注册表的变更入口从「内存快照整体覆盖写」改为 **RMW（重读磁盘 → 应用变更 → 原子写回）**。新增 `runtime/operator_rmw.mbt` 的 `mutate_operator_store[T]`（进程内 store 锁 + 数据目录锁内重读），backend 五个算子变更 handler 全部接入；跨进程并发变更不再丢失更新、删除不再被陈旧快照复活、同 id@version 竞争恰一成功；损坏盘直接报错不备份不清空。HTTP 契约逐字节零回归，无持久化格式变更。0.3.x 首期收官。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.2.6） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **318/318**；wasm 98/98；wasm-gc 98/98；js 100/100（均 100%） | native 309；其余同左 | 100% | 达标 | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 4089/4958 = **82.47%** | 82.41%（4061/4928） | ≥80% 且不降 | 达标（+0.06pp） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 5048/5917 | 5020/5887 | 参考 | 持平 | `moon coverage report -f summary` |
| 复杂度 | 53 文件/699 函数，max=15（runtime/executor.mbt:204），违规 0 | 52/698，max=15，违规 0 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **90.91%**（100/110） | 90.91% | ≥80% 且无漂移 | 达标 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5` |
| cΔ WORKTREE | **86.96%（40/46）** PASS：backend/app.mbt 18/18、runtime/operator_rmw.mbt 22/28、shared/version.mbt 常量行 | trivial PASS | exit 0 | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| 静态检查 | `moon check --deny-warn --target all` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| e2e | exit 0（含双 backend 并行注册 + 跨进程 HTTP DELETE 的并发算子场景；无 `.corrupt`） | 同左 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | native 全覆盖 ~3 分钟；coverage ~1–2 分钟；complexity 秒级；e2e ~2 分钟 | 同量级 | 本地 fast ≤2 分钟 | 达标 | 执行记录 |

## 3. 定向变异（本期核心）

标的：`runtime/operator_rmw.mbt`（REFACTOR 阶段自 operator_store.mbt 抽出为独立新文件，使 8 个候选变异体全部落在新代码；first-N 选择不再被旧代码同质变异体淹没）。

| 轮次 | 得分 | 存活变异体 | 处置 |
| --- | --- | --- | --- |
| 第一轮 | **5/8 = 62% FAIL** | `:31 false -> true`（`@fs.exists` catch 吞错为 false）；`:56 0 -> 1`、`:57 0 -> 1`（缺文件分支清空循环无观测） | `exists` 改为错误传播（stat 失败 → Err，不猜缺文件）；新增夹具 `rmw missing file clears stale in-memory operators`（内存先注册不保存 → mutate 后陈旧项不泄漏） |
| 第二轮 | **8/8 = 100%** | 0 | stat/read 消息字符串变异体、边界（`>`→`<=`）与清空循环变异体全部 KILLED |

证据：`.csiv/s16-mutation-round1.txt`、`.csiv/s16-mutation2.txt`。首轮暴露的两项均为真实语义缺陷（吞错为 false 可致静默覆盖），非等价变异体，已按定律 7 闭环并台账 resolved（第 41 条）。

## 4. 变更清单

- `runtime/operator_rmw.mbt`（新）：`mutate_operator_store[T]` + 私有 `mutate_operator_store_locked`
- `runtime/operator_rmw_wbtest.mbt`（新）：9 项双 store 并发回归（含旧式整体快照写丢失更新证伪对照）
- `backend/app.mbt`：五 handler 接入 RMW；`respond_persisted` → `respond_operator_result`
- `scripts/e2e.sh`：并发算子增删场景扩展
- `docs/persistence.md` §2.3：L1 升为保证，重述剩余边界
- `roadmap-0.3.md`（新）、`CHANGELOG.md` [0.3.1] + Planned、`sprints-0.3/sprint-0.3.1.md`（新）
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`cmd/main/main_wbtest.mbt` 前缀黄金串 → 0.3.1；`.mbti` 仅新增 `mutate_operator_store` + 版本常量
- 规格包 `specs/016-sprint-0.3.1-operator-registry-rmw/`（spec/plan/tasks/verification）

## 5. 问题台账（本期相关）

| # | 问题 | 处置 | 状态 |
| --- | --- | --- | --- |
| 40 | CSIV sync verify-failed 第四次复发（远端 1.4.18 vs 本地/活动根 1.4.14，命名空间子目录安装） | 更新 detail 复检记录；doctor PASS 不阻断；活动根升级由用户决定 | open |
| 41 | 定向变异首轮 62%（3 存活，其中 2 类真实语义缺陷） | 错误传播硬化 + 新夹具 → 第二轮 8/8=100% | resolved |
| 42 | 2026-12-24 晚间会话环境写入权限突变（默认通道/Write 工具被拒，升级通道挂起） | 次日 10:38 恢复；S16 产物全部在盘，无半成品提交/外发/publish | resolved |

## 6. 结论

AC1–AC6 全部通过（specs/016 verification.md）；全门禁绿且相对 0.2.6 基线全面不降（native +9、业务覆盖 +0.06pp、复杂度违规 0、cΔ 真实区间无漂移）；定向变异 62%→100% 闭环；L1 限制关闭。RELEASE：commit + tag v0.3.1 + 外发 + moon publish。