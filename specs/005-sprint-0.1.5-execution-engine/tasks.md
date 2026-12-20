# 任务清单：执行引擎 MVP 与 Worker 适配（v0.1.5）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.5`
- 状态：`Verified`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-002/003/005 | AC-008, AC-017 | T001 | S5-T3, S5-T5 |
| FR-002 | US-001 | AC-001 | T002 | S5-T1 |
| FR-003 | US-001/005 | AC-002, AC-003, AC-019 | T003, T004 | S5-T2, S5-T6 |
| FR-004 | US-002 | AC-004, AC-005, AC-006 | T005 | S5-T5 |
| FR-005 | US-002 | AC-004 | T005 | S5-T3 |
| FR-006 | US-003 | AC-008–AC-012 | T006 | S5-T4 |
| FR-007 | US-002 | AC-007 | T005 | S5-T5 |
| FR-008 | US-004 | AC-013–AC-016 | T007 | S5-T7 |
| FR-009 | US-005 | AC-017–AC-021 | T008, T009 | S5-T8 |
| FR-010 | US-006 | AC-022 | T011 | S5-T10 |
| FR-011 | US-001–006 | AC-001–AC-023 | T010, T012 | S5-T9 |

## Phase 1：共享模型与状态机

- [x] **T001** `shared` 增加 `ProcessCommand`/`process_command`、`RunRequest`、`LogChunk` 及 JSON 测试
  - 文件：`shared/operator.mbt`、`shared/execution.mbt`、`shared/execution_test.mbt`
  - 验收：JSON 往返、旧描述符兼容
  - 映射：FR-001 / AC-008

- [x] **T002** `core` 运行状态机与单元测试
  - 文件：`core/run_state.mbt`、`core/run_state_wbtest.mbt`
  - 验收：合法迁移、非法迁移冲突、重试保留 attempts、终态防护
  - 映射：FR-002 / AC-001

## Phase 2：运行时持久化与执行器

- [x] **T003** 运行存储：原子保存/加载/列表、日志追加与增量读取、取消标记、保存流水线加载、路径安全校验
  - 文件：`runtime/run_store.mbt`、`runtime/run_store_wbtest.mbt`
  - 验收：往返、损坏错误、offset 读取、重启可查
  - 映射：FR-003 / AC-002, AC-003, AC-019

- [x] **T004** 日志与取消标记辅助
  - 文件：`runtime/run_store.mbt`
  - 验收：步日志追加、取消标记幂等、无效路径拒绝
  - 映射：FR-003 / AC-015

- [x] **T005** 内置算子执行、数据目录准备、输入复制、输出校验与运行记录编排
  - 文件：`runtime/executor.mbt`、`runtime/execution_wbtest.mbt`
  - 验收：单步/多步内置成功、外部输入缺失/输出缺失/空输出失败
  - 映射：FR-004, FR-005, FR-007 / AC-004–AC-007

- [x] **T006** 子进程 Worker 模板解析/占位符/shell 禁止/cwd 白名单/执行与日志采集
  - 文件：`runtime/process_worker.mbt`、`runtime/process_worker_wbtest.mbt`、`runtime/executor.mbt`
  - 验收：特殊字符 argv、shell 拒绝、模板错误、git 夹具成功/失败、空输出
  - 映射：FR-006 / AC-008–AC-012

- [x] **T007** 超时/取消/重试与进程取消回收
  - 文件：`runtime/executor.mbt`、`runtime/execution_wbtest.mbt`
  - 验收：超时失败 TIMEOUT、取消 Cancelled、retry attempts 与日志
  - 映射：FR-008 / AC-013–AC-016

## Phase 3：后端 API 与集成测试

- [x] **T008** 扩展路由与请求处理：`/api/v1/runs`、详情、日志、取消，请求体双形态解码与选项校验
  - 文件：`backend/router.mbt`、`backend/app.mbt`
  - 验收：所有路由/错误码映射正确，旧接口回归
  - 映射：FR-009 / AC-017–AC-021

- [x] **T009** 后端 API 端到端测试（内置/保存流水线/错误/重试/超时/取消/重启）
  - 文件：`backend/run_api_wbtest.mbt`、`backend/router_wbtest.mbt`、`backend/app_wbtest.mbt`
  - 验收：进程内 HTTP 测试全通过
  - 映射：FR-009 / AC-017–AC-021

- [x] **T010** 扩展/完善运行时测试与黄金示例
  - 文件：`runtime/execution_wbtest.mbt`、`examples/pipelines/count_text.json`、`examples/operators/git_bundle.json`
  - 验收：重启恢复、日志增量、子进程成功/失败、超时/取消/重试全部覆盖
  - 映射：FR-011 / AC-001–AC-023

## Phase 4：文档、质量与发布

- [x] **T011** 编写 `docs/execution.md`，更新协议/架构/README/路线图/示例说明
  - 文件：`docs/execution.md`、`docs/protocol.md`、`docs/architecture.md` 等
  - 验收：数据布局、错误码、占位符、环境变量、API 与实现一致
  - 映射：FR-010 / AC-022

- [x] **T012** 执行质量门禁、生成 `docs/quality/sprint-0.1.5.md` 与验证记录
  - 文件：全仓库、`docs/quality/sprint-0.1.5.md`、`verification.md`
  - 验收：check/test/复杂度/覆盖率/变异通过并记录
  - 映射：NFR-001–NFR-007

- [x] **T013** 发布 `v0.1.5`：更新 `CHANGELOG.md`、`moon.mod`、`shared/version.mbt`，创建 tag
  - 文件：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`
  - 验收：版本一致，tag 指向发布提交
  - 映射：发布清单
