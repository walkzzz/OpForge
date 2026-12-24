# Spec 012 · Sprint 12（v0.2.3）外部算子适配协议

- 任务号：`S12-0.2.3-external-adapter-2026-12-24`
- 档位：M（标准特性；新增文档化协议契约 + 参考实现 + e2e，无引擎行为变更，additive 可回滚）
- 基线：`v0.2.2`（commit `277994c`，工作区清理 `baab1d9`）
- 路线图：[roadmap-0.2.md](../../roadmap-0.2.md) Sprint 12 / 里程碑 M8

## 1. 目标（What/Why）

让非 MoonBit 编写的外部算子（首个参考：Python）经标准协议接入 opforge，兑现里程碑 M8「外部生态起步」。退出标志：**Python 算子经注册 → 校验 → 并行运行端到端通过**。

Why：0.2.1 并行调度、0.2.2 Worker 模型已就绪；外部算子生态是 0.2.x 主题「并行调度与外部算子生态地基」的第三块。现有 `Process` 算子执行机制（direct argv + 占位符 + I/O 目录 + 退出码）已能承载外部程序，本 Sprint 将其**形式化为文档化适配协议**并提供可运行参考实现与端到端证据，而非新增引擎机制。

## 2. 需求

- FR1：协议文档 `docs/external-adapter.md` 形式化进程边界契约（环境变量、argv 占位符、输入/输出、退出码、日志、超时/取消/重试、安全约束、路径可移植性）。
- FR2：Python 参考包装器（仅标准库）`examples/external/python/{word_count,char_count,merge_stats}.py`，遵守契约。
- FR3：示例算子描述符 `examples/operators/python_*.json`（`runtime_kind=Process` + `process_command`）与示例流水线 `examples/pipelines/python_parallel.json`（菱形 DAG，wc/cc 并行 → merge）。
- FR4：e2e 场景「external Python adapter protocol」覆盖注册 → 校验 → 保存 → 并行运行 → 输出存在性断言；Windows Git Bash 通过。
- FR5：版本 bump 0.2.3（moon.mod / shared/version.mbt / health 黄金串）；README/roadmap/CHANGELOG 引用；质量报告。

## 3. 非目标

- 引擎执行机制改动（现有 Process 契约已满足；本 Sprint 无 `.mbt` 产品行为变更）。
- C2 跨进程数据目录锁与 schema 迁移框架 → 移至 0.2.4（Sprint 13）。理由：C2 是「未来持久化格式变更」的前置守卫，非外部算子接入的前置；外部优先可先兑现 M8。
- 远程/分布式外部算子、GPU 真实调度、算子自动生成（roadmap Out of scope）。
- 输出内容 schema 校验（引擎只校验输出文件存在性）。

## 4. 约束与兼容

- 所有新增为文档/示例/e2e，additive；不改既有 API/MCP/CLI 契约与持久化格式。
- 外部算子复用既有安全约束（无 shell、cwd 限制、NUL/`..` 拒绝、可选白名单）。
- 路径可移植性：脚本路径须 OS 适配绝对路径（Windows `cygpath -m`；MSYS `/d/...` 直传原生解释器会失败）。
- 流水线须连通（孤立步骤 `STEP_ISOLATED` 被拒）。

## 5. 验收

- 退出标志事实达成：spike 与 e2e 中 Python 菱形流水线 `--max-parallel-steps 2` 运行 Succeeded，wc/cc 并发（时间戳重叠）、merge 汇聚，三输出文件存在且内容正确。
- 全门禁绿（check/test 全 target、coverage ≥80%、complexity ≤15、e2e）。