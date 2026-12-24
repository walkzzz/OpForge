# Tasks 010 · 任务卡（Tasks Ready）

> 状态图例：[ ] 待办 / [R] RED 已落 / [G] GREEN 通过 / [x] 复核完成

## S10-T1 计划并行分组

- [x] RED：`shared/planning_test.mbt` 增 parallel_groups JSON 往返与默认保守分组断言；`core/validation_wbtest.mbt` 增线性/菱形/宽并行/孤立/单步/多分量分层黄金用例（RED 编译失败 12 errors 已确认）
- [x] GREEN：shared 字段 + core `compute_parallel_groups` + `build_plan_from_context` 填充
- [x] 复核：`moon test -p walkzzz/opforge/shared -p walkzzz/opforge/core` 全绿；`.mbti` diff 仅新增（parallel_groups 字段）

## S10-T2 并行执行引擎

- [x] RED：`runtime/parallel_wbtest.mbt`：互等夹具重叠、并发上限、层内失败停止、失败重试后成功、取消、run 超时、默认串行回归（RED 编译失败已确认）
- [x] GREEN：`RunOptions.max_parallel_steps` + `runtime/parallel_executor.mbt` + 分派
- [x] 复核：runtime 58/58 绿；单写者不变量自查（并行任务无 save_run_record 调用，迁移仅批间顺序应用）；复杂度门禁 violations=0

## S10-T3 三形态接入

- [x] RED：shared RunRequest 往返、backend parse_run_options 422/默认、cli 解析/请求构造、mcp 参数校验/白名单/schema 测试（RED 编译失败已确认）
- [x] GREEN：四处透传
- [x] 复核：backend/cmd/mcp 测试绿；既有断言仅黄金快照按 additive 契约增补 parallel_groups 字段

## S10-T4 文档与发布收口

- [x] docs/execution.md、docs/api.md、docs/mcp.md、README、roadmap 引用更新
- [x] scripts/e2e.sh 并行场景；Windows Git Bash 本地通过（见 verification.md）
- [x] 全 target check/test、coverage-gate、complexity；docs/quality/sprint-0.2.1.md
- [x] CHANGELOG + 版本 0.2.1（moon.mod / shared/version.mbt / health 黄金串 / cmd 版本前缀断言）+ tag（push/publish 待凭证，见质量报告已知限制）

## 追溯矩阵

| 需求 | 任务 | 测试证据 | 文档 |
| --- | --- | --- | --- |
| FR1 | S10-T1 | shared/planning_test.mbt、core/validation_wbtest.mbt | docs/execution.md §并行分组 |
| FR2 | S10-T2 | runtime/parallel_wbtest.mbt | docs/execution.md §并行执行 |
| FR3 | S10-T3 | shared/execution_test.mbt、backend/app_wbtest.mbt、cmd/main/cli_wbtest.mbt、mcp/mcp_wbtest.mbt | docs/api.md、docs/mcp.md、README |
| FR4 | S10-T4 | scripts/e2e.sh、docs/quality/sprint-0.2.1.md | CHANGELOG 0.2.1 |