# Sprint 15 (v0.2.6) 规格：cΔ 门禁未跟踪文件盲区修复 + 0.2.x 收官复盘

- task_id: S15-0.2.6-cdelta-untracked-closure-2026-12-24
- 档位：M（门禁控制系统行为变更 + 收官文档；零 MoonBit 产品行为变更）
- 基线：0.2.5（c7292a2 + 补 f10436c，tag v0.2.5，origin/main=f10436c）
- 来源：S14 复盘 issue（cΔ WORKTREE 模式 git diff 不含 untracked，新文件漏计分）；上一轮明示排序「cΔ 盲区小修 + 0.2.x 收官」。

## 1. 目标（What/Why）

1. **修复 cΔ 盲区**：`--head WORKTREE` 模式必须把未跟踪的新增产品 `.mbt` 文件纳入变更行计分。S14 实证：首轮 cΔ 仅见已跟踪修改行（76.36% FAIL），`git add -A` 后新文件才可见（90.91%）——门禁在「新文件未 stage」这一最常见开发状态下漏检，属控制系统传感器盲区（定律3/5：传感器失真导致 Goodhart 风险）。
2. **0.2.x 收官**：Sprint 10–15 退出标志逐条核验、指标聚合、已知限制台账、0.3.x 候选方向，形成可审计的收官复盘。

## 2. 事实基础（DISCOVER）

- `scripts/diff-coverage-gate.py`：`git_diff(base, "WORKTREE", repo)` = `git diff --unified=0 <base>`——git 语义上不含 untracked 文件；`parse_changed_lines` 已能解析新文件 diff（`+++ b/path` + `@@ -0,0 +1,N @@`）。
- `is_product_mbt` 过滤：tools/*、*_test/*_wbtest、.mbti、入口 main.mbt 排除。
- `--self-test` 纯内建夹具（不依赖 moon/git）；sh 包装透传 `--base/--head/--threshold/--self-test`；CI push 用 HEAD~1、PR 用 origin/base_ref（均为已提交 ref，不受本修复影响）。
- 0.2.x 退出标志见 roadmap-0.2 §2 表（Sprint 10–14 均已收口发布）；backlog 剩余 A1/A2/C1（enhancement-2026-12-23.md §5）；Out of scope：CUDA/GPU、远程 Worker、算子自动生成/组合子挖掘（0.3.x）、可视化 DAG 编辑器。

## 3. 范围（In Scope）

- **T1 修复**：WORKTREE 模式在 diff 前 `git ls-files --others --exclude-standard` 取未跟踪文件 → `is_product_mbt` 过滤 → `git add -N -- <paths>`（intent-to-add，使新文件进入 diff）→ 计算 → **finally `git reset -q -- <paths>` 还原**（仅还原本次 add -N 的路径，worktree 不动，已 stage 文件不受影响）。输出透明化提示（纳入 N 个未跟踪产品文件，已还原）。
- **T1 自证**：`--self-test` 增新文件 diff 形状夹具（`--- /dev/null` + `@@ -0,0 +1,N @@`）与未跟踪过滤同规则断言。
- **T1 真实证伪**：临时未跟踪探针文件 `runtime/cdelta_probe.mbt`（纯文本，不参与编译——探针存在期间不调 moon test/build，coveralls 用既有 JSON）：修复前不可见 → 修复后出现在报告（not-instrumented）；gate 后探针回到 untracked、已 stage 文件保持 staged；探针删除。
- **T2 收官**：`docs/quality/0.2.x-closure.md`——Sprint 10–15 退出标志矩阵、累计指标（测试/覆盖/复杂度/cΔ/变异）、已知限制台账、0.3.x 候选方向（含 backlog A1/A2/C1 与 persistence 边界）。
- **T3 收口**：版本三处 0.2.6；roadmap-0.2 增 Sprint 15 行 + 0.2.x 主题收口说明；CHANGELOG [0.2.6]；sprints-0.2/sprint-0.2.6.md；docs/quality/sprint-0.2.6.md；docs/testing-system.md §9.6 WORKTREE 语义更新；specs/015 verification.md。

## 4. 不在范围（Out of Scope）

- MoonBit 产品代码变更（本期仅版本常量）；新算子/新 API。
- CI job 改动（push/PR 均用已提交 ref，语义不变）。
- backlog A1/A2/C1 实施（列入 0.3.x 候选）。
- 定向变异（本期无新增 MoonBit 可执行产品行，cΔ 为 trivial；变异无标的）。

## 5. 验收标准（AC，可证伪）

- AC1：探针证伪——未跟踪产品文件在 WORKTREE 报告可见（修复前不可见）；gate 退出后 `git status` 探针为 `??`、预先 staged 的文件仍在 `git diff --cached`。
- AC2：`--self-test` PASS（含新文件 diff 夹具）。
- AC3：真实区间回归——`--base v0.2.4 --head v0.2.5`（已提交 ref）结果与 S14 口径一致（110 行 90.91%）；`--head WORKTREE` 本期仅版本常量 → trivial PASS。
- AC4：四目标测试全绿（native 309/wasm 98/wasm-gc 98/js 100 不降）；业务覆盖 ≥82.41% 不降；complexity 违规 0；check --deny-warn 绿；e2e exit 0。
- AC5：版本三处 0.2.6；`.mbti` 仅版本常量变化；CHANGELOG/roadmap-0.2/收官文档齐备且数字与实测一致。

## 6. 风险与回退

- `git add -N` 副作用污染 index → finally 还原 + 仅操作本次枚举路径 + AC1 断言 staged 文件不受影响；异常路径（diff 失败）同样还原。
- 还原误删用户 staged 内容 → `git reset -q -- <path>` 对 intent-to-add 条目仅移除 index 占位，不动 worktree；对已 staged 文件不在枚举范围（ls-files --others 不含已跟踪）。
- 回退：还原 diff-coverage-gate.py 单文件即回 0.2.5 门禁行为；无产品/格式变更。