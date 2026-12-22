# 任务清单：Rabbita Web 控制台（v0.1.7）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.7`
- 状态：`Released`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-001–005 | AC-001–AC-018 | T001 | S7-T1 |
| FR-002 | US-002 | AC-004–AC-006 | T002 | S7-T2 |
| FR-003 | US-003 | AC-007–AC-011 | T003 | S7-T3 |
| FR-004 | US-004 | AC-012–AC-015 | T004 | S7-T4, S7-T5 |
| FR-005 | US-001/004 | AC-001–AC-003, AC-013–AC-015 | T005 | S7-T1, S7-T4 |
| FR-006 | US-001 | AC-001, AC-003, AC-017 | T006 | S7-T6, S7-T7 |
| FR-007 | US-005 | AC-016–AC-017 | T007 | S7-T8 |
| FR-008 | US-005 | AC-018 | T008 | S7-T8 |

## Phase 1：规格与纯状态机

- [x] **T001** 创建 `console` 包：Model/Msg/Effect/Update、初始加载、查询/路径构建、错误映射、状态标签
  - 文件：`console/moon.pkg`、`console/model.mbt`
  - 验收：Model/Msg/Effect 完整定义；initial_update 生成 CheckHealth + FetchOperators；复杂度 ≤15
  - 映射：FR-001 / AC-001–AC-018

- [x] **T002** 算子目录状态处理
  - 文件：`console/model.mbt`
  - 验收：筛选字段更新、刷新 Effect 路径、列表成功/失败、详情选择/清除、激活/废弃条件与结果
  - 映射：FR-002 / AC-004–AC-006

- [x] **T003** 流水线工作区状态处理
  - 文件：`console/model.mbt`
  - 验收：列表加载、加载到编辑器、编辑清状态、校验报告/错误、保存 409 自动 PUT、运行成功跳转详情
  - 映射：FR-003 / AC-007–AC-011

- [x] **T004** 运行列表与详情/日志/取消处理
  - 文件：`console/model.mbt`
  - 验收：运行列表过滤分页、详情拉取、日志 offset 去重追加、轮询开关与 terminal 停止、取消、过期 run_id 忽略
  - 映射：FR-004 / AC-012–AC-015

- [x] **T005** `console` 纯逻辑单测
  - 文件：`console/model_wbtest.mbt`
  - 验收：覆盖初始 Effect、查询路径、算子操作/错误、校验/保存冲突回退/运行跳转、运行列表分页、日志去重/eof、轮询、取消、过期响应、空态/错误文本
  - 映射：FR-007 / AC-016

## Phase 2：前端视图与后端壳

- [x] **T006** `frontend` API 效应映射
  - 文件：`frontend/api.mbt`、`frontend/moon.pkg`
  - 验收：所有 Effect 映射到 @rhttp 请求/解码类型；可配置基地址；网络错误转换；轮询延迟批量命令
  - 映射：FR-005 / AC-001–AC-003, AC-013–AC-015

- [x] **T007** `frontend` 视图与挂载
  - 文件：`frontend/main.mbt`、`frontend/view.mbt`、`frontend/moon.pkg`
  - 验收：导航/健康条/算子目录与详情/流水线编辑器与校验报告/运行列表/运行详情与日志/取消/空态错误；按页面拆分 ≤15 复杂度
  - 映射：FR-006 / AC-001–AC-015

- [x] **T008** 后端页面壳与样式
  - 文件：`backend/index.html`
  - 验收：响应式 CSS 变量、tabs/卡片/表格/表单/日志样式、无外部 CDN；既有静态路由测试通过
  - 映射：FR-006 / AC-003, AC-017

## Phase 3：测试、文档与发布

- [x] **T009** 手测清单与文档
  - 文件：`docs/web-manual-test.md`、`README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.7.md`
  - 验收：覆盖主流程/错误/空态/刷新恢复；文档链接齐全
  - 映射：FR-008 / AC-018

- [x] **T010** 质量门禁与质量报告
  - 文件：`docs/quality/sprint-0.1.7.md`、`specs/007-sprint-0.1.7-web-console/verification.md`
  - 验收：check/test/JS 构建/复杂度/覆盖率/变异通过并记录
  - 映射：NFR-001–NFR-007 / AC-017

- [x] **T011** 发布 `v0.1.7`：版本/Changelog/规格状态/tag
  - 文件：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`CHANGELOG.md`、规格包
  - 验收：版本一致、规格 `Released`、tag `v0.1.7`
  - 映射：发布清单
