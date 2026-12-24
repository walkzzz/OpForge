# Sprint 15（v0.2.6）：cΔ 未跟踪文件盲区修复 + 0.2.x 收官

- 规格包：`specs/015-sprint-0.2.6-cdelta-untracked-closure/`
- 档位：M（门禁控制系统行为变更 + 收官文档；零 MoonBit 产品行为变更）
- 基线：v0.2.5（c7292a2 + 补 f10436c）

## 交付

1. **cΔ 盲区修复**（`scripts/diff-coverage-gate.py`）：`--head WORKTREE` 纳入未跟踪产品 `.mbt` 新文件——`git ls-files --others --exclude-standard` 枚举（与既有排除规则同源）→ `git add -N` intent-to-add → `try/finally` 中 `git reset -q` 仅还原本次占位；已 stage 内容与 worktree 不受影响；输出透明化提示。sh 包装与 CI（push HEAD~1 / PR origin/base_ref）不变。
2. **self-test 加固**：新文件 diff 形状夹具、未插桩新文件 not-instrumented 判定、未跟踪候选排除规则断言。
3. **真实证伪**：临时探针 `runtime/cdelta_probe.mbt`（存在期间禁 moon test/build，coveralls 复用既有 JSON）——修复前不可见 → 修复后报告可见；index 无损还原、staged 保留；探针删除。
4. **0.2.x 收官复盘**：`docs/quality/0.2.x-closure.md`——Sprint 10–15 退出标志矩阵全 ✅、累计指标演进、已知限制台账 L1–L8、0.3.x 候选方向。
5. **收口**：版本三处 0.2.6；roadmap-0.2 Sprint 15 行 + 收口说明 + M9/M10；CHANGELOG [0.2.6]；testing-system §9.6；质量报告 `docs/quality/sprint-0.2.6.md`。

## 验证（详见 specs/015 verification.md）

- native 309/309、wasm 98/98、wasm-gc 98/98、js 100/100；check --deny-warn 全 target 绿
- 业务覆盖 82.41%（4061/4928）不降；全仓 5020/5887；复杂度 52/698 max=15 违规 0
- cΔ：self-test PASS；真实区间 v0.2.4..v0.2.5 = 90.91%（100/110）无漂移；WORKTREE trivial PASS
- e2e exit 0（含 C2 双 backend 并发写场景）；`.mbti` 仅版本常量
- 定向变异：无新增 MoonBit 可执行产品行，无标的（spec §4 声明）

## 已知边界

- CSIV sync verify-failed 复发（远端 1.4.10 vs 活动根 1.4.5），doctor PASS 不阻断，台账 open。
- 0.2.x 已知限制台账（L1–L8）见收官复盘；0.3.x 规划待用户启动。