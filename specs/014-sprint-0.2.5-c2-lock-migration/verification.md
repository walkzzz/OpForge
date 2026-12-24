# Sprint 14 (v0.2.5) 验证记录：C2 锁 + 迁移框架

任务号：`S14-0.2.5-c2-lock-migration-2026-12-24`。所有命令经 Git Bash 统一运行（`& "C:\Program Files\Git\bin\bash.exe" -lc "bash <script>"`），退出码真实采集于 `.csiv/s14-*.txt`。

## 1. 门禁矩阵（最终轮 `.csiv/s14-final.sh`）

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 接口/格式 | `moon info` / `moon fmt` | exit 0 / 0；`.mbti` additive（7 新公开项 + 4 可选参数 + 版本常量） |
| 静态检查 | `moon check --deny-warn --target all` | exit 0，无警告 |
| native | `moon test --deny-warn --target native --enable-coverage` | **309/309**（基线 288，+21），exit 0 |
| wasm | `moon test --deny-warn --target wasm` | 98/98，exit 0 |
| wasm-gc | `moon test --deny-warn --target wasm-gc` | 98/98，exit 0 |
| js | `moon test --deny-warn --target js` | 100/100，exit 0 |
| 业务覆盖 | `scripts/coverage-gate.sh` | 4061/4928 = **82.41%**（基线 82.36%，+0.05pp，floor 80）PASS |
| 全仓覆盖 | `moon coverage report -f summary` | 5020/5887 |
| 复杂度 | `tools/quality complexity --max 15` | 52 文件 / 698 函数，max=15（executor.mbt:204），违规 **0** PASS |
| cΔ 变更覆盖 | `scripts/diff-coverage-gate.sh --head WORKTREE`（base origin/main=v0.2.4） | 110 可执行变更行覆盖 100 = **90.91%** ≥ 80 PASS（cΔ 门禁首次真实计分；schema_migration.mbt 28/28=100%） |
| e2e | `scripts/e2e.sh` | exit 0，含新场景「concurrent data-dir writers (C2, 0.2.5)」 |
| 定向变异 | `tools/quality mutation runtime/data_lock.mbt --max-mutants 6 --min-score 80` | 首轮 66%（4/6）→ 补断言 → 复跑 **100%（6/6）**，exit 0 |

## 2. AC 逐条证据

- **AC1**（获取/竞争超时/恢复）：`data_lock_wbtest` "acquire creates lock file..."、"contended acquire times out..."（Timeout 错误码断言 + release 后再获取）。
- **AC2**（助手释放语义）："with_data_lock propagates result/error and releases"（成功值 42 透传、Conflict 透传，后续 acquire 成功证明释放）。
- **AC3**（RMW 无死锁）：register/heartbeat/remove 全部既有回归在持锁形态下通过（native 309 全绿）；e2e worker 生命周期场景通过。
- **AC4**（迁移链语义）：identity/单跳/多跳/无路径/环/失败跳/终态校验/终态缺版本/最短路径优先 9 条断言测试。
- **AC5**（四路径集成 + 零回归）：operator/worker/run/pipeline 旧版本经迁移加载成功 4 条 + 四路径失败拒绝 1 条；空注册表拒绝+.corrupt 既有测试不回归。
- **AC6**（e2e 并发）：双 backend 共享 DATA，并行 worker 注册（RMW）与 pipeline 保存，worker list 双在、pipeline list 双在、无 `.corrupt`，exit 0。
- **AC7**（门禁不降）：见 §1；native +21、覆盖 +0.05pp、cΔ 90.91%、复杂度违规 0。
- **AC8**（版本/additive）：moon.mod / shared/version.mbt / shared/health_test.mbt 三处 0.2.5；`.mbti` diff 逐条核对仅新增与可选参数（`.csiv/s14-mbti-diff.txt` + 最终 info 复跑）。

## 3. 变异闭环（定律7）

首轮（`.csiv/s14-mutation.txt`，data_lock+schema_migration，total_found=38，selected=6）：4 杀 2 活 = 66%。存活均为真实断言缺口：

| 存活变异 | 根因 | 处置 |
| --- | --- | --- |
| `data_lock.mbt` 默认 `10000 -> 10001` | 无测试观测默认超时值 | 提取 `pub const DEFAULT_DATA_LOCK_TIMEOUT_MS` + 黄金断言 |
| `data_lock.mbt` `recursive=true -> false` | 夹具目录均已存在，`allow_existing=true` 掩盖递归语义 | 新增嵌套不存在目录 `a/b/c` 递归创建测试 |

复跑（`.csiv/s14-mutation2.txt`，data_lock 单文件，total_found=19，selected=6）：**6/6=100%**，exit 0。运行后 `git status`/`numstat` 甄别无变异残留（worktree diff 仅本期有意编辑）。

## 4. 过程问题与已知限制

- cΔ 首轮 76.36% FAIL 的两个根因均已闭环：四加载路径迁移失败分支补测（+5 覆盖行）；新文件需 stage 后才进入 `git diff`（门禁盲区已记 issue，建议 WORKTREE 模式 `git add -N`）。
- 未覆盖防御分支（cΔ 10 行）：data_lock mkdir/open 失败 catch、store 迁移包装个别分支——难触达 fs 故障，沿用 S13 政策记录为已知限制。
- 算子注册表跨进程快照复制（含删除语义）与日志追加互斥为明确已知边界（docs/persistence.md §2.3），非本期目标。
- CSIV sync verify-failed（1.4.5 vs 1.4.9 命名空间）复发，doctor PASS 不阻断，issue open。