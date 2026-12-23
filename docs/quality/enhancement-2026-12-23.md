# 质量与工程卫生加固报告（2026-12-23，累计更新）

> CSIV 受控工程闭环：事实采集 → 变更 → 真实命令验证 → 复盘。
> 对象：`walkzzz/opforge`（MoonBit 全栈，Apache-2.0，`v0.1.9`）。本文档随每次增量迭代更新。

## 1. 累计指标（基线 ec86ab6 → 当前 HEAD 728a8c8，共 21 次增强提交）
| 指标 | 基线 | 当前 |
|---|---|---|
| native 单元/白盒测试 | 178 全过 | **209 全过**（+31） |
| `moon check --deny-warn --target all` | 通过 | 通过 |
| 圈复杂度（≤15；44 包 / 645 函数）违规 | 0 | **0**（max=15 runtime/executor.mbt:194） |
| 覆盖率未覆盖行 | 572 行 / 27 文件 | **492 行 / 21 文件** |
| 业务包覆盖率（排除 tools/*） | — | **85.20%**（3528/4141）≥ 80% 门禁 |
| `moon fmt --check` | — | 通过 |
| 覆盖率门禁 | 无 | **有**（业务包 ≥80%） |
| 提交前格式门禁 | 无 | **有** |
| CI 接口漂移检查 | 无 | **有**（`moon info` + `git diff --exit-code`） |

## 2. 工程门禁增强
- `.githooks/pre-commit`：`moon check --deny-warn --target all` + `moon fmt --check`。
- `.github/workflows/stable_check.yml`（+ `scripts/ci` 同步）：`moon info` + `git diff --exit-code`（`.mbti` 漂移门禁，roadmap §3.4）；新增 ubuntu `coverage-gate` 作业。
- `scripts/coverage-gate.sh` + Makefile `coverage-gate`：业务包行覆盖率 ≥80% 门禁（排除 tools/*）。
- `tools/perf/main.mbt`：拆分 `main`（原 16 → ≤15）；`tools/quality` 复杂度扫描路径纳入 `tools/perf`。
- `CHANGELOG.md`：合并重复的 `## [0.1.1]` 标题为单节。

## 3. 测试覆盖增量（+31 tests）
覆盖 cmd/main CLI（格式化回退、状态文本）、core/run_state、core/registry、core/validation、console 状态机与标签、shared/json_limits（JSON 转义扫描）、runtime/run_store + operator_store + process_worker、mcp（cli / schema / protocol / tools 参数解析）、backend（app 路由、router 方法校验、log 错误码）等的错误与边界分支。

## 4. 复现命令
```bash
moon check --deny-warn --target all
moon test --deny-warn --target all
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze
sh scripts/coverage-gate.sh --min 80
```

## 5. 后续 backlog（未在此轮完成，需更高投入）
- **A1** frontend 测试（当前 0 测试，需 js 测试夹具）。
- **A2** runtime/executor 等 IO/异步模块错误分支覆盖（需强制 IO 失败的夹具）。
- **C1** 去“静默降级”JSON 解码（部分为既有契约，需谨慎、非静默回归）。
- **C2** 跨进程数据目录锁 + `schema_version` 迁移框架（0.2.x）。
