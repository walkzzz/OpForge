# 任务清单：MCP 服务端（v0.1.8）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.8`
- 状态：`Released`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-001 | AC-001–AC-003 | T002, T003 | S8-T1 |
| FR-002 | US-001/002 | AC-002, AC-005 | T002, T004 | S8-T2 |
| FR-003 | US-002/003 | AC-006–AC-010 | T003, T004 | S8-T3 |
| FR-004 | US-003 | AC-008–AC-010 | T001, T004 | S8-T2/T3 |
| FR-005 | US-004 | AC-011 | T005 | S8-T4 |
| FR-006 | US-004 | AC-012, AC-014 | T006, T007 | S8-T5/T6 |
| FR-007 | US-004 | AC-013, AC-014 | T008, T009, T010 | S8-T7 |

## Phase 1：runtime 异步运行支撑

- [x] **T001** runtime 提交/执行两段式 API 与测试
  - 文件：`runtime/executor.mbt`、`runtime/execution_wbtest.mbt`
  - 验收：`submit_pipeline_run` 持久化 Pending、重复冲突；`execute_submitted_pipeline_run` 执行并成功写输出；`execute_pipeline_run` 保持既有行为；新增测试通过
  - 映射：FR-004 / AC-008

## Phase 2：MCP 协议与工具实现

- [x] **T002** JSON-RPC 协议层与工具定义
  - 文件：`mcp/protocol.mbt`、`mcp/moon.pkg`
  - 验收：逐行解析/通知/id 保持、错误码 -32700/-32600/-32601、版本协商、initialize/ping/tools/list 定义 7 工具与 Schema
  - 映射：FR-001, FR-002 / AC-001–AC-003

- [x] **T003** 服务分发与 stdio 循环
  - 文件：`mcp/server.mbt`
  - 验收：tools/call 校验名称/params；工具业务错误 `isError`；stdout 仅协议行；通知无响应；异常映射 -32603；EOF 退出
  - 映射：FR-001, FR-003 / AC-002, AC-003, AC-011, AC-012

- [x] **T004** 7 工具执行与 ParamSpec→JSON Schema
  - 文件：`mcp/tools.mbt`、`mcp/schema.mbt`
  - 验收：list/get/validate/run/get_run/logs/cancel 参数校验与结果；`run_pipeline` 异步提交返回 pending；schema 覆盖全部 ParamType/min/max/default/required
  - 映射：FR-002–FR-004 / AC-004–AC-010

- [x] **T005** CLI 参数与入口
  - 文件：`mcp/cli.mbt`、`mcp/main.mbt`
  - 验收：`--data-dir[=]`/`--help`/`--version`；加载存储与种子降级；日志 stderr；数据目录优先级正确
  - 映射：FR-005 / AC-011

## Phase 3：测试、文档与发布

- [x] **T006** MCP 协议/工具/集成测试
  - 文件：`mcp/mcp_wbtest.mbt`
  - 验收：协议解析与错误、工具定义/ParamSpec schema、CLI 参数、握手/列表/错误映射、算子查询与参数校验、校验→运行→轮询→日志→重复冲突/已保存 id、慢运行取消
  - 映射：FR-006 / AC-012, AC-014

- [x] **T007** 真实 stdio 脚本与质量工具路径
  - 文件：`scripts/e2e.sh`、`tools/quality/complexity.mbt`、`tools/quality/main.mbt`
  - 验收：e2e 在同一数据目录驱动 MCP 全流程并断言 stdout 全 JSON；complexity/mutation 默认扫描含 `mcp`
  - 映射：FR-007 / AC-012, AC-013

- [x] **T008** 文档与版本
  - 文件：`docs/mcp.md`、`README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.8.md`、`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`
  - 验收：接入文档/配置/工具样例完整；版本 `0.1.8` 一致
  - 映射：FR-007 / AC-013

- [x] **T009** 质量门禁与质量报告
  - 文件：`docs/quality/sprint-0.1.8.md`、`specs/008-sprint-0.1.8-mcp-server/verification.md`
  - 验收：check/test/复杂度/覆盖率/变异通过并记录；规格包状态 `Released`
  - 映射：NFR-001–NFR-007 / AC-014

- [x] **T010** 发布 `v0.1.8`
  - 文件：版本/Changelog/规格状态/tag
  - 验收：版本一致、tag `v0.1.8`
  - 映射：发布清单
