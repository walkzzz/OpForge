# Sprint 15（v0.2.6）质量报告：cΔ 未跟踪文件盲区修复 + 0.2.x 收官

- 日期：2026-12-24
- 档位：M（门禁控制系统行为变更 + 收官文档；零 MoonBit 产品行为变更）
- 基线：v0.2.5（origin/main=f10436c）
- 证据：`.csiv/s15-final-out.txt`、`.csiv/s15-f-*.txt`、`.csiv/s15-probe-out.txt`、`.csiv/s15-mbti-diff.txt`（gitignored）

## 1. 摘要

修复 Sprint 14 发现的 cΔ 传感器盲区：`--head WORKTREE` 模式下 `git diff` 不含未跟踪新文件，导致「新文件未 stage」这一最常见开发状态下漏计分。修复采用 intent-to-add（`git add -N`）+ `try/finally` 还原，index 无损、已 stage 内容不受影响，并以真实探针证伪。同期完成 0.2.x（Sprint 10–15）收官复盘，退出标志矩阵全 ✅。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.2.5） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native 309/309；wasm 98/98；wasm-gc 98/98；js 100/100（均 100%） | 同左 | 100% | 达标 | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 4061/4928 = **82.41%** | 82.41% | ≥80% 且不降 | 达标 | `scripts/coverage-gate.sh` |
| 全仓覆盖 | 5020/5887 | 同左 | 参考 | 持平 | `moon coverage report -f summary` |
| 复杂度 | 52 文件/698 函数，max=15（runtime/executor.mbt:204），违规 0 | 同左 | max≤15 | 达标 | `moon run tools/quality --target native -- complexity --max 15` |
| cΔ 变更覆盖（self-test） | PASS（含新文件夹具） | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **90.91%**（100/110） | 90.91% | ≥80% 且无漂移 | 达标 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5` |
| cΔ WORKTREE | 仅 shared/version.mbt 常量行（非可执行）→ trivial PASS | — | exit 0 | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| 静态检查 | `moon check --deny-warn --target all` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| e2e | exit 0（含 C2 双 backend 并发写场景） | 同左 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全 target 测试分钟级；coverage ~1–2 分钟；complexity 秒级；e2e ~1 分钟 | 同量级 | 本地 fast ≤2 分钟 | 达标 | 执行记录 |

## 3. 传感器证伪（本期核心）

| 步骤 | 结果 |
| --- | --- |
| 创建未跟踪探针 `runtime/cdelta_probe.mbt`（纯文本；存在期间禁 moon test/build） | `??` |
| 预先 stage `scripts/diff-coverage-gate.py` | `M ` staged |
| 运行 WORKTREE 门禁（coveralls 复用既有 JSON） | 报告含 `runtime/cdelta_probe.mbt not-instrumented`；提示「included 1 untracked product file(s) via intent-to-add (index restored)」；exit 0 |
| gate 退出后状态 | 探针回到 `??`（index 占位已还原）；py 脚本仍在 `git diff --cached`（staged 不受影响） |
| 删除探针 | status 无残留 |

修复前同一探针对 `git diff` 完全不可见（S14 实证：首轮 76.36% 漏计新文件，`git add -A` 后才 90.91%）。修复后传感器在「未 stage」状态下即可观测新文件——盲区清零。

## 4. 定向变异

本期无新增 MoonBit 可执行产品行（仅版本常量），定向变异无标的（spec §4 声明跳过理由）。门禁脚本自身行为由真实探针证伪 + self-test 内建夹具双重约束。

## 5. 变更清单

- `scripts/diff-coverage-gate.py`：新增 `untracked_product_files` / `intent_to_add` / `undo_intent_to_add`；main WORKTREE 分支 try/finally；self-test 新文件夹具；docstring 与输出透明化
- `docs/quality/0.2.x-closure.md`（新）：收官复盘（退出标志矩阵/指标演进/限制台账 L1–L8/0.3.x 候选）
- `docs/testing-system.md` §9.6：WORKTREE 未跟踪纳入机制
- `roadmap-0.2.md`：Sprint 15 行 + 收口说明 + M9/M10 + 收官标注
- `CHANGELOG.md`：[0.2.6]
- 版本三处：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`（黄金串）；`shared/pkg.generated.mbti` 仅常量
- `specs/015-sprint-0.2.6-cdelta-untracked-closure/`（spec/plan/tasks/verification）、`sprints-0.2/sprint-0.2.6.md`

## 6. 问题台账（本期新增）

| # | 问题 | 处置 | 状态 |
| --- | --- | --- | --- |
| 1 | CSIV sync verify-failed 复发（远端 1.4.10 vs 活动根 1.4.5，命名空间子目录安装） | 追加 issues.jsonl 第 39 条；doctor PASS 不阻断；升级活动根由用户决定 | open |
| 2 | cΔ WORKTREE 未跟踪盲区（S14 遗留 open） | 本期修复 + 探针证伪 + self-test 夹具 | resolved |

## 7. 结论

AC1–AC5 全部通过（specs/015 verification.md）；全门禁绿且与 0.2.5 基线逐项持平；0.2.x 六个 Sprint 退出标志逐条核验达成，主题闭环。RELEASE：commit + tag v0.2.6 + 外发 + moon publish。