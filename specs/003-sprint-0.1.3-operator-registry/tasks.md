# 任务清单：算子注册表与持久化（v0.1.3）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.3`
- 状态：`Verified`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001, FR-002 | US-001 | AC-001, AC-002 | T002, T003 | S3-T1, S3-T2 |
| FR-003, FR-004 | US-001, US-003 | AC-003, AC-007, AC-008 | T004, T005 | S3-T2 |
| FR-005, FR-006 | US-002 | AC-004, AC-005, AC-006 | T006 | S3-T2, S3-T3 |
| FR-010 | US-004 | AC-009, AC-010 | T001, T007 | S3-T4 |
| FR-007 | US-004 | AC-009, AC-010 | T008, T009 | S3-T4 |
| FR-008 | US-005 | AC-011, AC-012 | T010 | S3-T5 |
| FR-009 | US-006 | AC-013, AC-014 | T011, T012, T013 | S3-T6 |
| FR-012 | US-001–006 | AC-001–AC-014 | T014 | S3-T7 |
| FR-011 | US-006 | AC-015 | T015 | S3-T8 |

## Phase 1：共享快照与核心注册表

- [x] **T001** 在 `shared/registry.mbt` 增加 `OperatorListResult`、`OperatorSnapshot` 及 JSON 往返测试
  - 文件：`shared/registry.mbt`、`shared/operator_test.mbt`
  - 验收：JSON 往返、非法字段失败
  - 映射：FR-010

- [x] **T002** 定义 `OperatorStore` trait、`MemoryOperatorStore`、`OperatorFilter` 与校验/比较辅助
  - 文件：`core/registry.mbt`、`core/moon.pkg`
  - 验收：`moon check --deny-warn --target all` 通过
  - 映射：FR-001

- [x] **T003** 实现注册/查询/列表筛选分页/更新/激活/废弃/删除服务函数
  - 文件：`core/registry.mbt`
  - 验收：单测覆盖全部状态与错误路径
  - 映射：FR-002–FR-006

- [x] **T004** 编写 `core/registry_wbtest.mbt` 单元测试
  - 文件：`core/registry_wbtest.mbt`
  - 验收：`moon test --deny-warn --target native core` 全通过
  - 映射：FR-012 / AC-001–AC-008

## Phase 2：持久化与种子

- [x] **T005** 实现 `runtime` `FileOperatorStore`、数据目录解析与快照加载/保存
  - 文件：`runtime/operator_store.mbt`、`runtime/moon.pkg`
  - 验收：往返、重启加载、空目录行为正确
  - 映射：FR-007 / AC-009

- [x] **T006** 实现原子写（临时文件+rename）与损坏文件备份恢复
  - 文件：`runtime/operator_store.mbt`
  - 验收：损坏文件备份 `.corrupt`，返回可读错误，不 panic
  - 映射：FR-007 / AC-010

- [x] **T007** 编写持久化与损坏恢复测试
  - 文件：`runtime/operator_store_wbtest.mbt`
  - 验收：临时目录测试全通过且清理
  - 映射：FR-012 / AC-009–AC-010

- [x] **T008** 新增种子数据 `examples/operators/text_length.json`、`echo.json`
  - 文件：`examples/operators/*.json`
  - 验收：可被 `OperatorDescriptor` 解码并通过注册校验
  - 映射：FR-008 / AC-011

- [x] **T009** 实现种子加载与 `OPFORGE_NO_SEED` 开关
  - 文件：`runtime/operator_store.mbt`、`backend/main.mbt`
  - 验收：仅空库写入；开关禁用；缺失种子告警不阻止启动
  - 映射：FR-008 / AC-011–AC-012

## Phase 3：后端 API 与端到端测试

- [x] **T010** 扩展路由层支持算子路径、HTTP 方法与 query 解析
  - 文件：`backend/router.mbt`
  - 验收：路由单测通过，旧路由不破坏
  - 映射：FR-009

- [x] **T011** 在 HTTP 适配层接入 store、请求体 JSON 解码、错误码→状态码映射
  - 文件：`backend/app.mbt`、`backend/main.mbt`
  - 验收：注册/列表/详情/更新/激活/废弃/删除成功路径正确
  - 映射：FR-009 / AC-013

- [x] **T012** 处理非法输入/不存在/冲突的错误响应
  - 文件：`backend/app.mbt`、`backend/router.mbt`
  - 验收：400/404/409 与统一 `ApiResponse` 错误体
  - 映射：FR-009 / AC-014

- [x] **T013** 编写 API 端到端测试
  - 文件：`backend/operator_api_wbtest.mbt`
  - 验收：进程内 server 测试全部通过
  - 映射：FR-012 / AC-013–AC-014

## Phase 4：文档、质量与发布

- [x] **T014** 编写 `docs/api-operators.md` 并更新 `docs/protocol.md`、架构/README/路线图
  - 文件：`docs/api-operators.md`、`docs/protocol.md` 等
  - 验收：与实现/示例一致
  - 映射：FR-011 / AC-015

- [x] **T015** 执行质量门禁、生成 `docs/quality/sprint-0.1.3.md`
  - 文件：全仓库、`docs/quality/sprint-0.1.3.md`
  - 验收：check/test/复杂度/变异通过并记录
  - 映射：NFR-001–NFR-007

- [x] **T016** 发布 `v0.1.3`：更新 `CHANGELOG.md`、`moon.mod`、`shared/version.mbt`，创建 tag
  - 文件：`CHANGELOG.md`、`moon.mod`、`shared/version.mbt`
  - 验收：版本一致，tag 指向发布提交
  - 映射：发布清单
