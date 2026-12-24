# Sprint 15 (v0.2.6) 独立验证记录

- 日期：2026-12-24
- 环境：Windows + Git Bash；moon 工具链；证据文件 `.csiv/s15-*.txt`（gitignored）
- 基线：origin/main = f10436c（v0.2.5 + S14 补）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 探针证伪 | ✅ | `.csiv/s15-probe-out.txt` + 探针脚本输出：未跟踪 `runtime/cdelta_probe.mbt` 出现在 WORKTREE 报告（`not-instrumented`，修复前该文件对 `git diff` 不可见）；提示「included 1 untracked product file(s) via intent-to-add (index restored)」；gate 退出后 `git status` 探针为 `??`、预先 staged 的 `scripts/diff-coverage-gate.py` 仍在 `git diff --cached`；探针删除后 status 无残留 |
| AC2 self-test | ✅ | `diff-coverage-gate self-test: PASS (compute/threshold/diff-parse/new-file/exclusions)`，exit 0；含新文件 diff 形状（`--- /dev/null` + `@@ -0,0 +1,3 @@` → {1,2,3}）、未插桩新文件 not-instrumented、排除规则同源断言 |
| AC3 cΔ 双口径 | ✅ | 真实区间 `--base v0.2.4 --head v0.2.5`：changed_files=6 executable=110 covered=100 **90.91% PASS**（`.csiv/s15-f-diffcov-range.txt`，与 S14 口径逐字一致，无漂移）；WORKTREE：仅 `shared/version.mbt`（常量行非可执行）→ trivial PASS exit 0（`.csiv/s15-f-diffcov.txt`） |
| AC4 门禁不降 | ✅ | `.csiv/s15-final-out.txt`：check --deny-warn --target all exit 0；native **309/309**、wasm **98/98**、wasm-gc **98/98**、js **100/100**；业务覆盖 **4061/4928=82.41%** PASS（floor 80）；全仓 **5020/5887**；复杂度 **52 文件/698 函数 max=15**（runtime/executor.mbt:204）违规 **0**；e2e exit 0（含 C2 双 backend 并发场景） |
| AC5 版本与文档 | ✅ | 三处 0.2.6（moon.mod / shared/version.mbt / shared/health_test.mbt 黄金串）；`.csiv/s15-mbti-diff.txt` 仅 `OPFORGE_VERSION "0.2.5"→"0.2.6"` 一行；CHANGELOG [0.2.6]、roadmap-0.2 Sprint 15 行+收口+M9/M10、docs/testing-system.md §9.6、docs/quality/0.2.x-closure.md、sprints-0.2/sprint-0.2.6.md、docs/quality/sprint-0.2.6.md 齐备，数字与实测一致 |

## 定向变异说明

本期无新增 MoonBit 可执行产品行（仅版本常量，cΔ WORKTREE trivial），定向变异无标的——spec §4 已声明跳过理由。门禁脚本自身的行为变更由 AC1 真实证伪 + AC2 内建夹具覆盖（传感器先于产品被证伪）。

## 硬门与台账

- CSIV 硬门：doctor PASS；sync verify-failed 复发（远端 1.4.10 vs 活动根 1.4.5，命名空间子目录安装），已追加 `.csiv/issues.jsonl`（第 39 条，open，minor，不阻断）。
- 探针纪律：探针存在期间未运行任何 moon test/build；coveralls 复用既有 `.csiv/cov-coveralls.json`（S14 时点）经 `--coverage-json` 传入；VERIFY 阶段由 sh 包装以 S15 新 trace 重新生成后复跑双口径。

## 结论

AC1–AC5 全部通过，0.2.x 收官条件达成。进入 RELEASE（commit + tag v0.2.6 + 外发 + moon publish）。