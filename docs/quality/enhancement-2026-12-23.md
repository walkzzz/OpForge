# 质量与工程卫生加固报告（2026-12-23，累计更新）

> CSIV 受控工程闭环：事实采集 → 变更 → 真实命令验证 → 复盘。
> 对象：`walkzzz/opforge`（MoonBit 全栈，Apache-2.0，`v0.1.9`）。本文档随每次增量迭代更新。

## 1. 累计指标（基线 ec86ab6 → 当前 HEAD）
| 指标 | 基线 | 当前 |
|---|---|---|
| native 单元/白盒测试 | 178 全过 | **200 全过**（+22） |
| `moon check --deny-warn --target all` | 通过 | 通过 |
| 圈复杂度（≤15；44 包 / 645 函数）违规数 | 0 | **0**（max=15 runtime/executor.mbt:194） |
| 覆盖率未覆盖行 | 572 行 / 27 文件 | **540 行 / 22 文件** |
| 业务包覆盖率（排除 tools/*） | — | **83.64%**（3493/4176）≥ 80% 门禁 |
| 覆盖率门禁 | 无 | **有**（业务包 ≥80%） |
| 提交前格式门禁 | 无 | **有**（`moon fmt --check`） |
| CI 接口漂移检查 | 无 | **有**（`moon info` + `git diff --exit-code`） |

## 2. 工程门禁增强
- `.githooks/pre-commit`：`moon check` 之外增加 `moon fmt --check`，拦截未格式化提交。
- `.github/workflows/stable_check.yml`（+ `scripts/ci` 同步）：格式检查步骤加 `moon info` + `git diff --exit-code`（`.mbti` 接口漂移门禁，落实 roadmap §3.4）；新增 ubuntu `coverage-gate` 作业。
- `scripts/coverage-gate.sh` + Makefile `coverage-gate`：业务包行覆盖率 ≥80% 门禁（排除 tools/*）。
- `tools/perf/main.mbt`：拆分 `main`（原 16 → 现 ≤15）；`tools/quality` 复杂度扫描路径纳入 `tools/perf`。
- `CHANGELOG.md`：合并重复的 `## [0.1.1]` 标题为单节。

## 3. 测试覆盖增量（+22 tests）
覆盖 cmd/main CLI、core/run_state、core/registry、core/validation、console 状态机与标签、shared/json_limits（JSON 字符串转义扫描）、runtime/run_store + operator_store（快照校验 / 非法 run id）、mcp（cli / schema / protocol）、backend/router 等的错误与边界分支。

## 4. 迭代记录（ec86ab6 之后）
| commit | 内容 |
|---|---|
| 43b6e64 | mcp/backend：bool/json 参数值、rpc 深度限制、非法方法算子路由 |
| feb088b | mcp：空 data-dir、参数 schema 值映射、tool-outcome 错误码回退 |
| d8e5982 | runtime：join_path、非法 run id、快照校验分支 |
| 7d0f4f6 | shared/core：JSON 转义扫描、取消终态步骤分支 |
| b9334fa | core：非法算子 id / 空输入名校验分支 |
| 4fdc08e | console：状态标签、query 组装边界 |
| 4699bcf | core：descriptor 校验边界（空参数名 / 空 schema_version / from_operators） |
| 4ce7e80 | core：run 状态机非法启动 / 未知步骤 |
| 53f6bb9 | CI：业务包覆盖率门禁 |
| 74d7c61 | tools/perf 复杂度拆分并纳入门禁 |
| a46c540 | CI `.mbti` 漂移检查 + CHANGELOG 去重 |
| 1041389 | pre-commit 加固 + 7 个 CLI 回归测试 |

## 5. 复现命令
```bash
moon check --deny-warn --target all
moon test --deny-warn --target all
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze
sh scripts/coverage-gate.sh --min 80
```

## 6. 后续 backlog（未在此轮完成）
- **A1** frontend 测试（当前 0 测试）。
- **A2** executor / mcp-tools / backend-app 等 IO 模块的错误分支覆盖（需夹具与集成构造）。
- **C1** 去“静默降级”JSON 解码（部分为既有契约，需谨慎、非静默回归）。
- **C2** 跨进程数据目录锁 + `schema_version` 迁移框架（0.2.x）。
