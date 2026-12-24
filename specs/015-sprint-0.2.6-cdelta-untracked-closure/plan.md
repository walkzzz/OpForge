# Sprint 15 (v0.2.6) 计划

## T1 cΔ 修复实现要点（scripts/diff-coverage-gate.py）

- 新函数 `untracked_product_files(repo)`：`git ls-files --others --exclude-standard` → 逐行 norm → `is_product_mbt` 过滤 → 列表。
- 新函数 `intent_to_add(repo, paths)` / `undo_intent_to_add(repo, paths)`：`git add -N --` / `git reset -q --`（失败抛 RuntimeError，还原尽力而为并告警）。
- `main()` WORKTREE 分支：枚举 → add -N → try: git_diff/计算 finally: undo。打印「WORKTREE: included N untracked product file(s) via intent-to-add (index restored)」。
- self-test 增：新文件 diff（--- /dev/null + @@ -0,0 +1,3 @@）解析断言；is_product_mbt 对未跟踪候选同规则（已有断言复用）。
- sh 包装/CI 不改。

## T1 真实证伪（探针，VERIFY 阶段）

1. 写 `runtime/cdelta_probe.mbt`（4 行伪代码文本）。
2. `git add scripts/diff-coverage-gate.py`（制造一个真实 staged 文件）。
3. 运行 py gate `--head WORKTREE --coverage-json .csiv/cov-coveralls.json`（既有 JSON，避免 moon 调用）→ 报告含 probe（not-instrumented）。
4. 断言：`git status --short` probe 为 `??`；`git diff --cached --name-only` 含 py 脚本。
5. 删除 probe；`git reset` 该 py 文件回未 staged（或保留 staged 进入后续提交）。
6. 对照：用 git stash? 不需要——修复前行为已由 S14 首轮实测证明（76.36% 漏新文件）。

## T2 收官文档结构（docs/quality/0.2.x-closure.md）

1. 退出标志矩阵（Sprint 10–15，逐条证据指针）。
2. 累计指标表（native 280→309、业务覆盖、complexity、cΔ、变异闭环、e2e 场景数）。
3. 已知限制台账（persistence §2.3 边界、难触达防御分支、全量变异周度、CSIV sync 命名空间、A1/A2/C1）。
4. 0.3.x 候选方向（算子自动生成/组合子挖掘、CUDA/GPU、远程 Worker、可视化 DAG、registry 复制、日志锁、A2 IO 夹具）。

## T3 收口与验证顺序

版本三处 0.2.6 → testing-system §9.6 更新 → roadmap-0.2 Sprint15 行+收口说明 → CHANGELOG → sprint/质量报告 → info/fmt/check → 四目标 test（native --enable-coverage）→ coverage-gate → complexity → cΔ（self-test + 真实区间 v0.2.4..v0.2.5 + WORKTREE trivial）→ 探针证伪 → e2e。

## 发布

commit(-F) → tag v0.2.6 → github-push-api.py（tag 名改 v0.2.6）→ update-ref → moon publish → 复盘/自迭代 → 可视化。