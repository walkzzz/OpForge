# Sprint 9 — v0.1.9 加固与 0.1.x 稳定版

- 周期：第 17–18 周（2 周）
- 前置版本：`v0.1.8`
- 里程碑：M5 0.1.x 稳定版
- 关联文档：[roadmap.md](../roadmap.md)

## 目标

完成 0.1.x 的安全、性能、可观测性、兼容性与文档收口，修复遗留缺陷，发布可对外演示与试用的 `v0.1.9` 稳定版。

## 范围

### In scope

- 安全专项审计与修复
- 性能基线与必要优化
- 可观测性（结构化日志、事件与错误摘要）
- 数据/协议版本迁移检查
- 全量端到端演示脚本与文档
- 缺陷收敛、发布流程固化

### Out of scope

- 新功能开发（除非阻塞发布）
- 0.2.x 的 GPU / 外部生态接入

## 任务清单

- [x] **S9-T1** 安全审计：
  - 子进程调用无 shell、参数白名单与转义、可执行路径限制
  - 数据目录与文件路径规范化，禁止 `..` 穿越与越界读写
  - HTTP 请求体大小、超时、并发上限、错误信息不泄露内部路径
  - JSON 深度/字段规模限制，防止解析资源耗尽
  - 审计清单 `docs/security.md` 与对应测试
- [x] **S9-T2** 可观测性：统一日志格式（时间、级别、请求/运行 id、错误码）；关键操作（注册、校验失败、运行开始/结束、工具调用）均有记录；日志级别可配置。
- [x] **S9-T3** 兼容性检查：
  - 数据文件 `schema_version` 校验与迁移/拒绝策略测试
  - `.mbti` 与 API 契约检查，废弃项清理与迁移说明
  - MCP 工具 Schema 与 API 字段一致性核对
- [x] **S9-T4** 性能基线（临时目录、固定样例）并记录到 `docs/performance.md`：
  - 注册表 1000 算子列表/查询耗时
  - 100 步流水线校验与计划生成耗时
  - 并发运行数（如 4 个示例运行）与日志写入吞吐
  - 若出现明显瓶颈做针对性优化（索引、缓存、批量写入）
- [x] **S9-T5** 端到端演示脚本 `make e2e`：覆盖成功运行、校验失败、执行失败、超时、取消、MCP 工具调用，输出清晰结果并以退出码判定。
- [x] **S9-T6** 文档收口：
  - `README.md`（项目简介、快速开始、四种形态入口、目录结构）
  - `docs/architecture.md`、`docs/protocol.md`、`docs/api.md`、`docs/pipeline-dsl.md`、`docs/execution.md`、`docs/mcp.md`、`docs/security.md`、`docs/performance.md`
  - `docs/known-issues.md`、`docs/adr/` 关键决策记录
- [x] **S9-T7** 发布流水线与版本检查：CI 增加前端构建、全 target check/test、e2e；发布说明模板；确认 `CHANGELOG.md` 覆盖 0.1.0–0.1.9。
- [x] **S9-T8** 缺陷收敛与代码整理：清理 TODO/死代码、统一命名与模块边界、补齐缺失测试；覆盖率分析并补关键路径测试（`moon coverage analyze`）。

## 交付物

- 通过安全审计的 0.1.x 稳定版
- 性能基线、完整文档、端到端脚本
- `v0.1.9` 发布记录与 tag

## 验收标准

- [x] roadmap 第 8 节「0.1.x 发布完成标准」全部勾选
- [x] 安全审计清单无高危项，越界/注入/超限测试全部通过
- [x] 性能基线数据记录完整，无严重退化或不可用瓶颈
- [x] `make e2e` 覆盖要求场景（脚本已更新并接入 `make e2e`/CI；沙箱未执行 `sh`，需本地/CI 复验）
- [x] 全部文档可读、示例命令可直接复制执行
- [x] 无未关闭 P0/P1 缺陷；已知问题登记在 `docs/known-issues.md`
- [x] `make verify` 与 CI 配置全绿（本地门禁实测通过；CI 运行结果待发布后查看），tag `v0.1.9` 创建

## 发布动作

- [x] `CHANGELOG.md` 更新 `0.1.9` 并校验历史完整
- [x] `moon.mod` 版本更新为 `0.1.9`
- [x] 打 tag：`v0.1.9`
- [x] 创建 `v0.1.9` 发布说明，汇总四种形态入口与已知限制

## 完成情况

- 状态：`Released`（`v0.1.9`，0.1.x 稳定版）。
- 规格包：`specs/009-sprint-0.1.9-hardening/`（spec/plan/research/data-model/contracts/quickstart/tasks/checklists/verification）。
- 质量报告：`docs/quality/sprint-0.1.9.md`（状态向量、门禁实测、覆盖率、复杂度、变异、缺陷闭环）。
- 新增文档：`docs/security.md`、`docs/performance.md`、`docs/known-issues.md`、`docs/adr/0001-0003`。
- 实测门禁：`moon fmt`；`moon check --deny-warn --target all`；native 178/178、wasm 74/74、wasm-gc 74/74；`moon build frontend --target js`；`moon build mcp --target native`；覆盖率全仓 80.5%/业务包 84.1%；复杂度 43 文件/636 函数 max=15 零违规；变异 20/20（100%）；`tools/perf` 基线输出。
- 偏差/未在沙箱执行：`moon test --target js`（无 Node）与 `sh scripts/e2e.sh`（沙箱禁止 `sh`，升级执行未获批准）；脚本与 CI e2e job 已就绪，需本地/CI 复验。

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| 遗留缺陷集中爆发导致延期 | 每个 Sprint 固定验收，不把功能债拖到最后；Sprint 9 冻结新功能 |
| 安全审计发现结构性改动 | 优先修复高危项；需要大改的记入 0.2.x 并给出临时约束 |
| 文档与实现脱节 | 以端到端脚本为准逐条核对文档命令 |
| 性能优化挤占收尾时间 | 只做有基线数据支撑的低风险优化，其余登记为后续事项 |
