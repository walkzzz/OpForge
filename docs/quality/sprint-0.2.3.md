# 质量报告 · Sprint 12（v0.2.3）外部算子适配协议

- 任务号：`S12-0.2.3-external-adapter-2026-12-24`
- 基线：`v0.2.2`（`277994c`）；工作区清理 `baab1d9`
- 档位：M（标准特性；无引擎行为变更，additive 文档/示例/e2e）
- 日期：2026-12-24

## 1. 门禁结果（真实退出码，Git Bash 统一运行）

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 格式 | `moon fmt` | exit 0 |
| 接口 | `moon info` | exit 0；`.mbti` 无产品行为变更（仅版本串） |
| 静态检查 | `moon check --deny-warn --target all` | exit 0，无警告 |
| 测试 | `moon test --deny-warn --target all` | wasm 98/98、wasm-gc 98/98、js 100/100、native 280/280，exit 0 |
| 业务覆盖率 | `scripts/coverage-gate.sh` | 3976/4841 = **82.13%** ≥ 80%，PASS |
| 复杂度 | `tools/quality complexity --max 15` | 50 文件 / 692 函数，max=15（`runtime/executor.mbt:204 run_process_attempt`），违规 **0**，PASS |
| 端到端 | `scripts/e2e.sh` | exit 0；全场景含「external Python adapter protocol (0.2.3)」通过 |

测试集合与 0.2.2 基线一致（本 Sprint 无 `.mbt` 产品行为变更，仅版本黄金串随 0.2.3 更新）；日志中的 WARN 行均为既有负向测试场景（校验失败/冲突/超时/取消/shell 拒绝/输出缺失等），非回归。

## 2. 退出标志事实证据

里程碑 M8「外部生态起步」退出标志：**Python 算子经注册 → 校验 → 并行运行端到端通过**。

- 事实 spike（`.csiv/py-spike-out.txt`）：注册三个 Python `Process` 算子 → 校验 `valid:true` → 保存 → `run start --max-parallel-steps 2` Succeeded；`wc`（started 355401 / finished 357479）与 `cc`（started 355964 / finished 358043）时间戳重叠 → 真实并发；`merge`（started 358473）在两者之后 → 菱形汇聚语义正确。输出 `wc.json{words:4,chars:19,lines:1}`、`cc.json{chars:19}`、`merged.json` 合并两者（输入 "hello world foo bar"）。
- e2e「external Python adapter protocol」场景：注册 → 校验 `valid:true` → 保存 → 并行运行 Succeeded → 三输出文件存在性断言（`wc.json`/`cc.json`/`merged.json`）。

## 3. 端到端

`scripts/e2e.sh` 全场景：版本/帮助、算子注册、流水线校验/保存、成功运行、校验失败、执行失败、超时、取消、并行、Worker 生命周期、**外部 Python 算子**、MCP。结果 `e2e_exit=0`（`.csiv/e2e-s12-out.txt`），Python 场景注册 → 校验 `valid:true` → 保存 → 并行运行 Succeeded → 三输出存在性断言全部通过。

## 4. 关键决策与风险

- **协议形式化而非新机制**：外部算子复用既有 `Process` 执行契约（`runtime/process_worker.mbt`、`runtime/executor.mbt`），零引擎改动，最低风险兑现 M8。
- **scope 排序**：C2（跨进程数据目录锁 + schema 迁移框架）移至 Sprint 13 / 0.2.4——C2 守卫未来格式变更，非外部算子前置；0.2.3 不引入新持久化格式。
- **路径可移植性**（spike 两次失败已修复并记账）：① 孤立步骤 `STEP_ISOLATED` → 菱形 DAG；② MSYS `/d/...` 路径被原生 Windows python 误解析 → `cygpath -m` 转 `D:/...`。协议文档 §4 明示。

## 5. 兼容性与回滚

所有新增为文档/示例/e2e，additive；既有 API/MCP/CLI 契约与缺省行为零回归。回滚即移除新增文件并还原版本串，无持久化格式迁移。