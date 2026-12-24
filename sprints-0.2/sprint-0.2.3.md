# Sprint 12 · v0.2.3 外部算子适配协议

- 任务号：`S12-0.2.3-external-adapter-2026-12-24`
- 档位：M（标准特性）
- 基线：`v0.2.2`（`277994c`）；工作区清理 `baab1d9`
- 规格包：[specs/012-sprint-0.2.3-external-adapter/](../specs/012-sprint-0.2.3-external-adapter/spec.md)
- 里程碑：M8 外部生态起步

## 主题与退出标志

让非 MoonBit 外部算子（首个参考：Python）经标准协议接入 opforge。退出标志：**Python 算子经注册 → 校验 → 并行运行端到端通过**。

## 交付

- 协议文档 `docs/external-adapter.md`：形式化 `Process` 进程边界契约（env / argv 占位符 / 输入输出 / 退出码 / 日志 / 超时取消重试 / 安全 / 路径可移植性）。
- Python 参考包装器（仅标准库）：`examples/external/python/{word_count,char_count,merge_stats}.py`。
- 示例算子 `examples/operators/python_*.json` + 菱形流水线 `examples/pipelines/python_parallel.json`（wc/cc 并行 → merge）。
- e2e 场景「external Python adapter protocol」：注册 → 校验 → 保存 → 并行运行 → 三输出存在性断言。
- 版本 0.2.3、README/roadmap/CHANGELOG、质量报告。

## 关键决策

- **协议形式化而非新机制**：现有 `Process` 执行契约已承载外部程序，本 Sprint 零引擎改动，最低风险兑现 M8。
- **scope 排序**：C2（跨进程锁 + 迁移框架）移至 Sprint 13 / 0.2.4——C2 守卫未来格式变更，非外部算子前置。

## 事实 spike（DISCOVER）

`.csiv/py-spike.sh`：注册三 Python 算子（`cygpath -m` 转 Windows 绝对路径）→ 校验 `valid:true` → 保存 → `run start --max-parallel-steps 2` Succeeded；wc/cc 时间戳重叠（真实并发）、merge 汇聚；输出 `wc.json{words:4,chars:19,lines:1}`、`cc.json{chars:19}`、`merged.json` 合并正确。两次失败已修复：孤立步骤 `STEP_ISOLATED` → 菱形 DAG；MSYS `/d/...` 路径误解析 → `cygpath -m`。

## 验证

见 [verification.md](../specs/012-sprint-0.2.3-external-adapter/verification.md) 与 [质量报告](../docs/quality/sprint-0.2.3.md)。