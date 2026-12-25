# Sprint 16 (v0.3.1) 独立验证记录

- 日期：2026-12-25（S16 收口；实现与首轮验证 2026-12-24）
- 环境：Windows + Git Bash；moon 工具链；证据文件 `.csiv/s16-*.txt`（gitignored）
- 基线：origin/main = 7b002ed（v0.2.6 发布 + 补提交）
- 最终电池：`.csiv/s16-final-out.txt`（首轮备份 `.csiv/s16-final-round1.txt`）；分项 `.csiv/s16-f-*.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 丢失更新证伪 | ✅ | `rmw concurrent registrations preserve both updates`（storeA 注册 op1、storeB 注册 op2 → 重读磁盘二者均在）；证伪对照 `legacy whole-snapshot save loses updates (falsification control)` 用旧式「内存 put + save_operator_store 整体写」复现 op1 丢失，证明测试族对缺陷敏感（`runtime/operator_rmw_wbtest.mbt`，9/9 绿） |
| AC2 删除不复活 | ✅ | `rmw delete is not resurrected by a stale peer`（A mutate 删 draft，B 持陈旧快照再 mutate → 重读 op1 不在、op3 在）；e2e 跨进程 HTTP DELETE 后 `operator list --page-size 100 --json` 断言 `e2e.op.draft` 不在 |
| AC3 恰一成功 | ✅ | `rmw duplicate registration yields exactly one success`（一 Ok 一 Conflict，磁盘仅一条） |
| AC4 失败不写 / 损坏盘 | ✅ | `rmw mutation failure leaves disk bytes unchanged`；`rmw corrupt disk fails without backup or silent reset`（原文件内容不变、无 `.corrupt` 生成）；`rmw missing file creates the store`、`rmw applies migrations before mutating`、`rmw missing file clears stale in-memory operators`（变异闭环新增夹具） |
| AC5 HTTP 零回归 / 门禁不降 | ✅ | `.csiv/s16-final-out.txt`：`moon check --deny-warn --target all` exit 0；native **318/318**（+9）、wasm **98/98**、wasm-gc **98/98**、js **100/100**；业务覆盖 **4089/4958=82.47%** PASS（floor 80，基线 82.41% 不降反升）；全仓 **5048/5917**；复杂度 **53 文件/699 函数 max=15**（runtime/executor.mbt:204）违规 **0**；cΔ self-test PASS、WORKTREE **86.96%（40/46）** PASS（backend/app.mbt 18/18、runtime/operator_rmw.mbt 22/28、shared/version.mbt 常量行）、真实区间 v0.2.4..v0.2.5 **90.91%（100/110）** 无漂移；e2e exit 0（含双 backend 并行注册 + 跨进程 DELETE 的并发算子场景，无 `.corrupt` 备份） |
| AC6 版本与文档 | ✅ | 版本 0.3.1 四处（moon.mod / shared/version.mbt / shared/health_test.mbt 黄金串 / cmd/main/main_wbtest.mbt 前缀 `opforge 0.3.`）；`.csiv/s16-mbti-diff.txt` 仅 `runtime/pkg.generated.mbti` 新增 `mutate_operator_store` 与 `shared/pkg.generated.mbti` 版本常量 `0.2.6→0.3.1`（SCHEMA_VERSION 仍 `1.0`）；CHANGELOG [0.3.1]、roadmap-0.3 Sprint 16、docs/persistence.md §2.3、sprints-0.3/sprint-0.3.1.md、docs/quality/sprint-0.3.1.md 齐备，数字与实测一致 |

## 定向变异（mutate 锁内体，`runtime/operator_rmw.mbt`）

| 轮次 | 结果 | 证据 |
| --- | --- | --- |
| 第一轮 | **5/8 = 62% FAIL**（3 存活） | `.csiv/s16-mutation-round1.txt`：`:31 false -> true` 存活（`@fs.exists` catch 吞错为 false，stat 失败被误判缺文件可致静默覆盖）；`:56/:57 0 -> 1` 存活（缺文件分支清空循环在既有夹具均从空内存出发，无观测） |
| 处置 | — | `exists` 改为**错误传播**（stat 失败 → Err，不猜缺文件；消除 boolean 变异体，新增 stat 消息字符串变异体）；新增夹具 `rmw missing file clears stale in-memory operators`（内存先注册不保存 → mutate 后断言陈旧项不泄漏） |
| 第二轮 | **8/8 = 100%**（0 存活） | `.csiv/s16-mutation2.txt`：stat/read 消息变异体、`:58/:59` 与 `:65/:66` 边界与清空循环变异体全部 KILLED |

定律 7 闭环：防御分支的默认值选择本身可能是缺陷（吞错误为 false）；清空/重置逻辑需要「非空初始状态」夹具。台账第 41 条已 resolved。

## 硬门与台账

- CSIV 硬门（2026-12-25 复跑，`.csiv/s16-gate-out.txt`）：doctor **PASS**（exit 0）；sync_publish auto 仍 **verify-failed**（远端 1.4.18，本地与活动根 1.4.14，install 落命名空间子目录 `@user_c9c99682/...`）——第四次复发，台账第 40 条已更新复检记录（open/minor，不阻断）。本轮流程依据活动根 1.4.14 SKILL.md。
- 2026-12-24 晚间会话环境写入权限突变（默认通道与 Write 工具被拒、升级通道挂起，约 22:06–次日 10:38），已记入台账第 42 条（minor，已恢复）；S16 产生物全部安全在盘，未发生半成品提交/外发/publish。

## 结论

AC1–AC6 全部通过。进入 RELEASE（commit + tag v0.3.1 + Git Data API 外发 + moon publish）。