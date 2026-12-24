# Plan 012 · Sprint 12（v0.2.3）外部算子适配协议

## 风险档位与裁剪

档位 M：新增文档化协议 + Python 参考实现 + e2e，无引擎行为变更，additive 可回滚。无持久化格式/并发契约/公开 API 破坏，不触发高危升级。

| 阶段 | 动作 | 本档位要求 |
| --- | --- | --- |
| DISCOVER | 读 roadmap/execution/process_worker/executor；事实 spike 验证 Python 接入 | 事实先行（已完成，见下） |
| SPECIFY | 本规格包 + 协议契约 | spec.md |
| PLAN | 任务拆分、验证映射 | plan/tasks/verification |
| IMPLEMENT | 协议文档 + Python 包装器 + 示例 + e2e + 版本 | 按 tasks |
| VERIFY | 全门禁 + e2e + 独立复算 | 真实退出码 |
| RELEASE | 0.2.3 bump、Git Data API 外发、moon publish | 用户授权全权 |
| REVIEW | issues + 事后复盘 + 自我迭代 | 闭环 |

## 事实 spike（DISCOVER 证据）

`.csiv/py-spike.sh` 起 backend，注册三个 Python Process 算子（脚本路径经 `cygpath -m` 转 Windows 绝对路径），校验 `valid:true`、保存、`run start --max-parallel-steps 2`：
- run Succeeded；wc(started 355401/finished 357479) 与 cc(started 355964/finished 358043) 时间戳重叠 → 真实并发；merge 在两者之后 → 菱形语义正确。
- 输出 `wc.json{words:4,chars:19,lines:1}`、`cc.json{chars:19}`、`merged.json` 合并两者（输入 "hello world foo bar"）。
- 两次失败已修复并记账：① 孤立步骤 `STEP_ISOLATED` → 改菱形 DAG；② MSYS `/d/...` 路径被原生 python 误解析 → `cygpath -m`。

## 架构决策

- **协议形式化而非新机制**：现有 `Process` 执行契约（`runtime/process_worker.mbt` 占位符/安全 + `runtime/executor.mbt` env/输出/退出码）已承载外部程序；本 Sprint 将其文档化并提供参考实现，零引擎改动，最低风险兑现 M8。
- **scope 排序**：C2（跨进程锁 + 迁移框架）移至 0.2.4。C2 守卫未来格式变更，非外部算子前置；外部优先。roadmap-0.2.md 同步调整。
- **路径可移植性**：示例用 `@ADAPTER_DIR@` 占位符，e2e 以 `sed` + `cygpath -m` 替换；协议文档明示 Windows/POSIX 差异。

## 验证策略

退出标志由 e2e「external Python adapter protocol」场景断言（注册/校验/并行运行/三输出存在）。其余门禁沿用 0.2.2 基线（无产品代码变更，测试集合不变，仅版本黄金串随 0.2.3 更新）。