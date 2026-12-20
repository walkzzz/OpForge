# Sprint 质量报告：<版本 / Sprint>

- 版本：`0.1.N`
- Sprint：`N`
- 报告日期：YYYY-MM-DD
- 关联规格：`specs/NNN-sprint-.../`
- 关联质量规范：[docs/testing-system.md](../testing-system.md)

## 1. 执行摘要

（本 Sprint 的质量结论：通过/风险/需要行动的事项，2–4 句）

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | | | 100% | | `moon test` |
| cΔ | 覆盖率 / 变更覆盖率 | | | ≥ 80%（核心逻辑） | | `moon coverage analyze` |
| d | 缺陷密度 | | | 0 遗留 P0/P1 | | 缺陷记录 |
| e | 缺陷逃逸率 | | | 试用期起采集 | | 发布后反馈 |
| τ | 平均修复时长 | | | 同 Sprint 关闭 | | 缺陷记录 |
| t_fb | 反馈时长（check/test-fast） | | | 本地 ≤ 2 分钟 | | 计时 |
| f | Flaky 率 | | | 0 | | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 耗时 |
| --- | --- | --- | --- |
| `moon check --deny-warn --target all` | | — | |
| `moon test --deny-warn --target native` | | | |
| `moon test --deny-warn --target wasm` | | | |
| `moon test --deny-warn --target wasm-gc` | | | |
| `moon test --deny-warn --target js`（需 Node） | | | |
| `moon build frontend --target js` | | — | |

## 4. 覆盖率

- `moon coverage analyze` 结果：未覆盖行 / 文件
- 关键缺口与原因：
- 已补充的测试：
- 已知不可覆盖/排除项（如入口 `main` 适配层）：

## 5. 圈复杂度

- `tools/quality complexity` 结果：函数数、最大值、阈值、违规数
- 违规处理与拆分计划：

## 6. 变异测试

- `tools/quality mutation` 范围与配置（`--max-mutants`、`--min-score`）
- 结果：候选数、选中数、击杀数、存活数、得分
- 存活变异清单与处理结论（补测试 / 重构 / 等价变异说明）：

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| | | | | | |

## 8. Flaky 用例

- 发现数量：
- 隔离/修复记录（`#skip("quarantine: ...")` 与到期时间）：

## 9. 门禁结果与豁免

- 通过的门禁：
- 豁免/降级项（原因、到期/复核条件）：

## 10. 调整与后续行动

| 行动 | 对应理论项（L1–L7 / 层） | 负责人 | 截止（下 Sprint/版本） |
| --- | --- | --- | --- |
| | | | |
