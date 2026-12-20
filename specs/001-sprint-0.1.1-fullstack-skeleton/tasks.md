# 任务清单：工程地基与全栈骨架（v0.1.1）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.1`
- 状态：`Verified`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-001/002 | AC-001/003/010 | T001 | S1-T1 |
| FR-002 | US-004 | AC-009 | T002 | S1-T2 |
| FR-003 | US-001/003 | AC-001/007 | T004–T007 | S1-T3 |
| FR-004 | US-001 | AC-001 | T009, T012, T013 | S1-T4 |
| FR-005 | US-001 | AC-002 | T010, T011, T015 | S1-T4 |
| FR-006 | US-002 | AC-003/006 | T003, T010, T013, T014 | S1-T6 |
| FR-007 | US-002 | AC-004/005 | T017–T021 | S1-T5 |
| FR-008 | US-003 | AC-007/008 | T024–T026 | S1-T7 |
| FR-009 | US-004 | AC-009 | T027 | S1-T8 |
| FR-010 | US-004 | AC-011 | T028 | S1-T9 |
| FR-011 | US-004 | AC-009 | T029, T034 | S1-T10 |

---

## Phase 1：工程准备（Setup）

- [x] **T001** [P] 更新 `moon.mod`：`preferred_target = "native"`、`supported_targets = "+wasm+wasm-gc+js+native"`，引入 `moonbit-community/rabbita@0.18.0`，补充 description/keywords（版本号保持 `0.1.0`，发布时再提升）
  - 文件：`moon.mod`
  - 依赖：无
  - 验收：`moon check` 可解析配置；依赖可拉取
  - 映射：FR-001 / S1-T1

- [x] **T002** [P] 建立包骨架：`shared`、`core`、`runtime`、`backend`、`frontend`、`cmd/main` 的 `moon.pkg` 与占位 `.mbt` 文件；声明 target、依赖与可执行类型；`backend` 启用实验包选项
  - 文件：各目录 `moon.pkg` 与占位 `.mbt`
  - 依赖：T001
  - 验收：`moon check --deny-warn --target all` 通过（占位代码无警告）
  - 映射：FR-002 / 章程第三条 / S1-T2

- [x] **T003** [P] 创建 `backend/index.html` 页面骨架：标题、`<div id="app"></div>`、引用 `/frontend.js`、基础内联样式（无外网资源）
  - 文件：`backend/index.html`
  - 依赖：无
  - 验收：文件存在且包含 `#app` 与脚本引用
  - 映射：FR-006 / AC-003 / S1-T6

## Phase 2：共享契约（Shared）

- [x] **T004** 实现 `HealthResponse`（`status`、`service`、`version`），派生 `Eq`、`Show`、`ToJson`、`FromJson`，并补 JSON 往返与字段测试
  - 文件：`shared/health.mbt`、`shared/health_test.mbt`
  - 依赖：T002
  - 验收：JSON 往返相等；缺失字段解析失败（或补自定义解析满足）
  - 映射：FR-003 / AC-001 / S1-T3

- [x] **T005** 实现 `ApiError` 与 `ApiErrorEnvelope`（`error.code`、`error.message`）及 JSON 编解码与形状黄金测试
  - 文件：`shared/error.mbt`、`shared/error_test.mbt`
  - 依赖：T002
  - 验收：序列化结果与契约 JSON 完全一致
  - 映射：FR-003 / AC-002 / S1-T3

- [x] **T006** 定义 `OPFORGE_VERSION` 常量及非空/格式测试
  - 文件：`shared/version.mbt`
  - 依赖：T002
  - 验收：值为 `0.1.1` 且格式为 `主.次.修订`
  - 映射：FR-003 / AC-007 / NFR-006 / S1-T3

- [x] **T007** 核对 `shared` 公共接口（`.mbti`）与测试覆盖，确保类型名称、字段、编解码符合 data-model
  - 文件：`shared/*`
  - 依赖：T004, T005, T006
  - 验收：`moon test --target all` 通过；`.mbti` 与设计一致
  - 映射：FR-003 / NFR-006

## Phase 3：后端（Backend）

- [x] **T008** 设计并实现可测试的路由层：定义请求摘要（method/path）与响应规格（状态码、headers、body/来源），实现 `/api/v1/health` 路由与健康响应序列化
  - 文件：`backend/router.mbt`
  - 依赖：T004, T005, T006
  - 验收：纯函数单测覆盖健康路由返回 200 与正确 JSON
  - 映射：FR-004 / AC-001 / S1-T4 / D-003

- [x] **T009** 在路由层实现统一 404 与静态路由规则（`/` → index.html、`/frontend.js` → 构建产物；产物缺失返回 `503 FRONTEND_NOT_BUILT` 提示）
  - 文件：`backend/router.mbt`
  - 依赖：T008
  - 验收：未知路径返回 404 错误 JSON；静态路由映射与缺失提示正确（路径可注入）
  - 映射：FR-005, FR-006 / AC-002, AC-003, AC-006 / S1-T4, S1-T6

- [x] **T010** 路由单元测试：health、未知路由、错误信封、静态路由映射、前端缺失场景、特殊路径（末尾斜杠/查询串不误判）
  - 文件：`backend/router_wbtest.mbt`
  - 依赖：T009
  - 验收：`moon test backend --target native` 全通过
  - 映射：FR-004, FR-005, FR-006 / AC-001, AC-002, AC-006

- [x] **T011** 实现 HTTP 服务启动：解析 `OPFORGE_ADDR`（默认 `127.0.0.1:8080`）、非法地址/端口占用的可读错误、启动日志
  - 文件：`backend/main.mbt`
  - 依赖：T002, T009
  - 验收：默认地址可启动；非法地址输出错误并非零退出；源码中无静默失败
  - 映射：FR-004 / NFR-003 / S1-T4

- [x] **T012** 实现请求适配与响应写出：读取 method/path、调用路由层、读取静态文件、设置 `Content-Type`、未知错误映射为结构化 500（不泄露路径/堆栈）、请求日志；补充启动真实 HTTP 服务的集成测试
  - 文件：`backend/main.mbt`、`backend/server_wbtest.mbt`
  - 依赖：T011
  - 验收：`GET /api/v1/health` 实际返回 200 JSON；`GET /` 返回 HTML；`GET /frontend.js` 可返回 JS 或在缺失时 503
  - 映射：FR-004, FR-005, FR-006 / AC-001, AC-002, AC-003, AC-006

- [x] **T013** 执行 `moon build frontend --target js` 确认产物实际路径，并将路径配置集中到后端常量/函数；更新快速开始与架构说明中的路径说明
  - 文件：`backend/router.mbt` 或 `backend/main.mbt`、文档
  - 依赖：T022
  - 验收：后端能定位并返回构建产物；路径非硬编码散落
  - 映射：FR-006 / AC-003, AC-006 / D-004 / S1-T6

- [x] **T014** 后端检查与测试：`moon check backend --target native`、`moon test backend --target native`
  - 文件：`backend/*`
  - 依赖：T010, T012, T013
  - 验收：零警告通过
  - 映射：NFR-001

## Phase 4：前端（Frontend）

- [x] **T015** 设计前端状态模型：`Loading` / `Loaded(HealthResponse)` / `Failed(String)` 与消息定义，实现纯状态转换逻辑
  - 文件：`frontend/model.mbt`
  - 依赖：T004, T006
  - 验收：成功/失败/重试状态转换可单测且无 IO
  - 映射：FR-007 / AC-004, AC-005 / D-005 / S1-T5

- [x] **T016** 前端模型单元测试：初始 Loading、加载成功、网络/解析失败、重试回到 Loading 等状态与展示文本
  - 文件：`frontend/model_wbtest.mbt`
  - 依赖：T015
  - 验收：`moon test frontend --target js` 通过
  - 映射：FR-007 / AC-004, AC-005

- [x] **T017** 实现健康检查请求 effect/命令：调用同源 `/api/v1/health`，成功解析 `HealthResponse`，失败（网络、非 2xx、非法 JSON）返回可读错误消息
  - 文件：`frontend/main.mbt` 或 `frontend/http.mbt`
  - 依赖：T015
  - 验收：在浏览器中请求可发出并映射到模型消息；错误不导致崩溃
  - 映射：FR-007 / AC-004, AC-005

- [x] **T018** 实现 Rabbita 视图：加载中提示、成功展示 `status`/`service`/`version`、失败展示错误与重试按钮；挂载到 `#app`
  - 文件：`frontend/main.mbt`
  - 依赖：T017
  - 验收：构建后页面能展示三种状态及重试交互
  - 映射：FR-007 / AC-004, AC-005 / S1-T5

- [x] **T019** 前端构建验证：`moon build frontend --target js` 成功产出 JS，且无外部 CDN/网络资源依赖
  - 文件：`frontend/*`
  - 依赖：T018
  - 验收：构建退出码 0；产物存在
  - 映射：FR-001, FR-007 / AC-010 / NFR-002

## Phase 5：CLI

- [x] **T020** 实现 `cmd/main` 参数解析与 `version` 子命令，输出 `opforge <OPFORGE_VERSION>`，正常退出码 0；处理帮助
  - 文件：`cmd/main/main.mbt`、`cmd/main/moon.pkg`
  - 依赖：T002, T006
  - 验收：命令输出与契约一致
  - 映射：FR-008 / AC-007 / S1-T7

- [x] **T021** 实现未知子命令/非法参数处理：stderr 输出用法，退出码 2；提取可测的解析函数
  - 文件：`cmd/main/main.mbt`
  - 依赖：T020
  - 验收：退出码与输出流符合契约
  - 映射：FR-008 / AC-008 / S1-T7

- [x] **T022** CLI 测试与验证：参数解析/输出逻辑白盒测试；手工执行 `version` 与未知子命令核对 stdout/stderr/退出码
  - 文件：`cmd/main/main_wbtest.mbt`
  - 依赖：T021
  - 验收：测试通过；手工输出符合 `contracts/cli.md`
  - 映射：FR-008 / AC-007, AC-008

## Phase 6：工具链与文档

- [x] **T023** 编写 `Makefile`：`build-frontend`、`run-backend`、`check`、`test`、`fmt`、`verify`、`e2e`、`clean`、`dev` 目标（命令均可在仓库根执行）
  - 文件：`Makefile`
  - 依赖：T002
  - 验收：`make verify` 可执行并返回正确退出码；`e2e` 覆盖基础链路或给出明确检查脚本
  - 映射：FR-009 / AC-009 / S1-T8

- [x] **T024** 更新 `.github/workflows/stable_check.yml`：全 target `check --deny-warn`、`test --deny-warn`、前端 JS 构建、格式 diff 检查（不依赖 make）
  - 文件：`.github/workflows/stable_check.yml`
  - 依赖：T001, T019
  - 验收：YAML 合法；步骤命令与本地一致；跨 OS 可用
  - 映射：FR-010 / AC-011 / S1-T9

- [x] **T025** 编写 `docs/architecture.md`：目录职责、依赖方向、target 约定、运行方式与后续扩展点
  - 文件：`docs/architecture.md`
  - 依赖：T002
  - 验收：与 `plan.md` 结构一致
  - 映射：FR-011 / S1-T10

- [x] **T026** 更新 `README.mbt.md`（或补充 README）：项目简介、快速开始、常用命令、目录结构、当前迭代状态链接
  - 文件：`README.mbt.md`
  - 依赖：T023, T025
  - 验收：按文档命令可复现构建与运行
  - 映射：FR-011 / S1-T10

- [x] **T027** 更新 `.githooks/pre-commit` 为全 target check（或保持轻量）并记录在 README；确保不阻碍正常提交
  - 文件：`.githooks/pre-commit`、`.githooks/README.md`
  - 依赖：T023
  - 验收：脚本格式正确、说明一致
  - 映射：FR-009 / S1-T8

## Phase 7：验证与发布

- [x] **T028** 执行 `moon fmt` 与 `moon info`，检查 `.mbti` diff 与公共 API 符合设计，确保无格式/接口意外变更
  - 文件：全仓库
  - 依赖：T014, T019, T022, T024, T026
  - 验收：`moon fmt` 后无 diff；`.mbti` 已评审
  - 映射：NFR-001 / 章程第四条

- [x] **T029** 运行 `make verify` 并修复全部检查/测试问题
  - 文件：全仓库
  - 依赖：T028
  - 验收：`moon check --deny-warn --target all` 与 `moon test --deny-warn --target all` 退出码 0
  - 映射：AC-009 / NFR-001

- [x] **T030** 端到端手工验收：启动后端，核对 `/api/v1/health`、未知路径 404、`/`、`/frontend.js`、浏览器展示与失败提示、CLI version/未知命令，记录结果
  - 文件：验收记录（可写入 `specs/.../verification.md`）
  - 依赖：T029
  - 验收：AC-001–AC-008 全部逐项通过或记录问题并修复
  - 映射：AC-001–AC-008

- [x] **T031** 更新 `CHANGELOG.md` 的 `0.1.1` 条目（Added/Changed/Fixed）并核对版本常量
  - 文件：`CHANGELOG.md`
  - 依赖：T030
  - 验收：条目涵盖本迭代全部用户可见变更；`OPFORGE_VERSION` 与发布版本一致
  - 映射：FR-011 / 章程第九条

- [x] **T032** 发布动作：`moon.mod` 版本提升为 `0.1.1`，执行最终 `make verify`，创建 tag `v0.1.1`（不自动推送）
  - 文件：`moon.mod`、git tag
  - 依赖：T031
  - 验收：版本号一致；tag 已创建（推送需另行授权）
  - 映射：发布清单 / 章程第九条

- [x] **T033** 更新 Sprint/规格状态：规格状态改为 `Verified`/`Released`，Sprint 任务勾选，记录偏差与回顾结论
  - 文件：`specs/001-.../spec.md`、`sprints/sprint-0.1.1.md`、`roadmap.md`
  - 依赖：T032
  - 验收：状态与验收记录一致
  - 映射：SDD 阶段 S6

---

## 完成检查

- [x] 所有 FR 已映射任务并实现
- [x] AC-001–AC-011 全部验证通过
- [x] `make verify` 与前端构建通过
- [x] `CHANGELOG.md`、README、架构文档、`.mbti` 已更新
- [x] `v0.1.1` 发布动作完成（本地 tag，推送经授权后执行）
