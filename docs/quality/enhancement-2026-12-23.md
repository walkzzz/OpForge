# 质量与工程卫生加固报告（2026-12-23）

> CSIV（受控 SDD/TDD 工程）流程产出：事实采集 → 变更 → 真实命令验证 → 复盘与 backlog。
> 对象：`walkzzz/opforge`（MoonBit 全栈，Apache-2.0，`v0.1.9` 0.1.x 稳定版）。

## 1. 定位与范围
- 档位：M（跨文件、可回滚、低风险）。
- 本轮主题：质量与工程卫生加固（工程门禁 + 回归测试 + 文档/CI 一致性）。
- 不含：0.2.x 级架构改造（鉴权 / 多租户 / 分布式 Worker / 数据迁移 / 跨进程锁 / GPU），见第 6 节 backlog。

## 2. 变更前基线（实命令采集）
- 工具链：`moon 0.1.20261207`（本次安装）；`moon update` 解析依赖 `moonbit-community/rabbita` 等。
- `moon check --deny-warn --target all`：通过。
- 测试：native **178** 全过；wasm / wasm-gc 各 74 全过。
- 圈复杂度 `complexity --max 15`：636 函数，max=15（`runtime/executor.mbt:194 run_process_attempt`），违规 **0**。
- 覆盖率 `moon coverage analyze`：**570** 行未覆盖 / 27 文件（runtime 153、tools 130、cmd 107、mcp 76、backend 56、core 28、console 18、shared 2）。

## 3. 本轮变更
1. 回归测试（`cmd/main/cli_wbtest.mbt`）：新增 7 个用例——错误/版本格式化双模式、退出码分桶、PUT 请求构造、尾斜杠边界、非法流水线体解析。native **178→185**。
2. pre-commit 加固（`.githooks/pre-commit`）：在 `moon check --deny-warn --target all` 后增加 `moon fmt --check`，拦截未格式化提交。
3. CI 副本同步（`scripts/ci/`）：`stable_check.yml` / `quality.yml` 与 `.github/workflows/` 对齐（补齐 e2e job），消除陈旧副本漂移。

## 4. 变更后验证（实命令）+ 前后指标
- `moon check --deny-warn --target all`：通过。
- `moon test --deny-warn --target all`：native **185**、wasm 74、wasm-gc 74、js 74 全过。
- `complexity --max 15`：违规 **0**（维持）。
- `moon fmt --check`：通过。
- 覆盖：**570 → 569** 未覆盖行；`cmd/main/cli.mbt` 101 → 100。

## 5. 诚实结论与限制
- 本轮为低风险增量，覆盖率净收益有限（-1 行）。剩余未覆盖点集中在 argparse 错误分支、IO / 超时 / 取消路径与解码回退，需配合夹具与更深改动，手工补测边际收益低。
- 因此**不**宣称“全面完成”；下列 substantive 增强列为后续 backlog，待评审排期。

## 6. 后续增强 backlog（仓库调研定位，按价值排序）
- **A1** frontend 测试（当前 0 测试且不计入 native 覆盖率）：`frontend/view.mbt`(1074)、`frontend/api.mbt`(278)——M
- **A2** executor / mcp / cli 错误与 IO 分支覆盖（executor ~73%、mcp/tools ~73%、mcp/server ~70%、cli ~77%）——M
- **C1** 去“静默降级”JSON 解码（`cli.mbt` 12 处、`backend/log.mbt`、`mcp/protocol.mbt` 的 `catch { _ => None }`）改为显式错误——S/M
- **B2** `run_process_attempt` 复杂度=15 临界，拆分留余量；将 `tools/perf` 纳入复杂度扫描（其 `main`=16 需先拆）——S/M
- **C2** 跨进程数据目录锁 + `schema_version` 迁移框架（0.2.x 债务，最高正确性风险）——L
- **D1** CHANGELOG 存在重复的 `## [0.1.1]` 标题（当前两处），建议合并为单节——S

## 7. 复现命令
```bash
moon check --deny-warn --target all
moon test --deny-warn --target all
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze
moon fmt --check
```
