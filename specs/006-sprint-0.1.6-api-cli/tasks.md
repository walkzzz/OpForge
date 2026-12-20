# 任务清单：完整 REST API 与 CLI（v0.1.6）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.6`
- 状态：`Released`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-003 | AC-009–AC-013 | T001 | S6-T3 |
| FR-002 | US-001 | AC-001–AC-005 | T002 | S6-T1 |
| FR-003 | US-001 | AC-001–AC-005 | T003 | S6-T1 |
| FR-004 | US-002 | AC-006 | T004 | S6-T2 |
| FR-005 | US-002 | AC-007 | T004 | S6-T2 |
| FR-006 | US-003 | AC-009–AC-013 | T001, T005 | S6-T3 |
| FR-007 | US-004 | AC-014–AC-017 | T006 | S6-T4 |
| FR-008 | US-004 | AC-018–AC-020 | T007 | S6-T4, S6-T5 |
| FR-009 | US-005 | AC-021–AC-022 | T010 | S6-T7 |
| FR-010 | US-001–005 | AC-001–AC-023 | T008, T009 | S6-T6 |

## Phase 1：共享模型与运行时存储

- [x] **T001** 扩展 `ErrorCode` 新错误码/构造器与 `RunListResult`，更新协议测试
  - 文件：`shared/error.mbt`、`shared/execution.mbt`、`shared/protocol_test.mbt`、`shared/execution_test.mbt`
  - 验收：as_code/from_code/JSON 往返、RunListResult 往返
  - 映射：FR-001 / AC-009–AC-013

- [x] **T002** 运行时流水线 CRUD 存储与单步骤日志
  - 文件：`runtime/run_store.mbt`、`runtime/run_store_wbtest.mbt`
  - 验收：保存/读取/列表/删除/存在检查、保留 id/安全 id、单步骤日志 offset/eof
  - 映射：FR-002, FR-005 / AC-001–AC-007

- [x] **T003** 后端流水线 CRUD API
  - 文件：`backend/router.mbt`、`backend/app.mbt`、`backend/pipeline_api_wbtest.mbt`
  - 验收：POST 201/409/422、GET 200/404、PUT 200/404/422、DELETE 200/404
  - 映射：FR-003 / AC-001–AC-005

## Phase 2：运行 API 完整化与请求边界

- [x] **T004** 运行列表分页/过滤与单步骤日志 API
  - 文件：`backend/router.mbt`、`backend/app.mbt`、`backend/run_api_wbtest.mbt`
  - 验收：`RunListResult`、status/pipeline_id 过滤、分页校验、步骤日志 200/404/400
  - 映射：FR-004, FR-005 / AC-006–AC-008

- [x] **T005** 请求体限制、非法 JSON/Content-Type/405/422 状态映射
  - 文件：`backend/moon.pkg`、`backend/app.mbt`、`backend/router.mbt`、`backend/router_wbtest.mbt`、`backend/app_wbtest.mbt`
  - 验收：413/400 INVALID_JSON/415/405/422/500 与配置解析测试
  - 映射：FR-006 / AC-009–AC-013

- [x] **T006** API 边界/CRUD/分页/步骤日志集成测试更新
  - 文件：`backend/*_wbtest.mbt`
  - 验收：全部后端测试通过，前序错误方法/JSON 断言更新
  - 映射：FR-010 / AC-001–AC-013

## Phase 3：CLI 实现与测试

- [x] **T007** CLI argparse 命令定义、解析结果与请求构建
  - 文件：`cmd/main/cli.mbt`、`cmd/main/moon.pkg`
  - 验收：全局选项（前后位置）/子命令/必填/错误参数解析；operator/pipeline/run 请求构建
  - 映射：FR-007 / AC-014–AC-017

- [x] **T008** CLI 响应解码/人类与 JSON 输出/退出码/连接失败处理
  - 文件：`cmd/main/main.mbt`、`cmd/main/cli.mbt`
  - 验收：0/1/2/3 退出码、--json 原样响应、server 配置与连接失败提示
  - 映射：FR-008 / AC-018–AC-020

- [x] **T009** CLI 单元测试与 `--json`/配置测试
  - 文件：`cmd/main/cli_wbtest.mbt`、`cmd/main/main_wbtest.mbt`
  - 验收：解析/请求/格式化/退出码/保留旧命令测试全部通过
  - 映射：FR-010 / AC-014–AC-020

## Phase 4：文档、端到端与发布

- [x] **T010** `docs/api.md`、README CLI 快速开始、`scripts/e2e.sh`
  - 文件：`docs/api.md`、`README.mbt.md`、`scripts/e2e.sh`
  - 验收：接口/状态码/错误码文档齐全；e2e 脚本自启停并覆盖全流程
  - 映射：FR-009 / AC-021–AC-022

- [x] **T011** 质量门禁、质量报告与验证记录
  - 文件：全仓库、`docs/quality/sprint-0.1.6.md`、`verification.md`
  - 验收：check/test/复杂度/覆盖率/变异通过并记录
  - 映射：NFR-001–NFR-007

- [x] **T012** 发布 `v0.1.6`：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`、tag
  - 文件：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`
  - 验收：版本一致，tag 指向发布提交
  - 映射：发布清单
