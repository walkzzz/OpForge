# 规格：工程地基与全栈骨架（v0.1.1）

- 规格 ID：`001`
- 对应版本：`0.1.1`（Sprint 1）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.1.md)、[SDD 流程](../../docs/sdd.md)
- 创建日期：随 0.1.x 规划启动

---

## 1. 背景与问题

当前仓库只有 MoonBit 空模板（根包为空、`cmd/main` 打印 `Hello`、无共享包、无前后端）和一份产品评估报告。团队需要先建立可运行、可验证、可扩展的 MoonBit 全栈工程骨架，否则后续算子注册表、流水线引擎、Web 控制台与 MCP 服务都缺少统一的构建、通信与验证基线。

本迭代要验证的核心假设：

- MoonBit 单模块可按 target 拆分 native 后端与 JS 前端，并共享同一份类型契约；
- 前后端、CLI、CI 能被统一命令与质量门禁管理；
- 开发者能在本地按文档快速启动并看到端到端结果。

## 2. 目标

交付一个可运行的最小 MoonBit 全栈骨架：native 后端提供健康检查与静态资源托管，JS 前端调用健康检查并展示结果，CLI 输出版本号，全 target 检查/测试与 CI 门禁建立。

## 3. 非目标（Out of scope）

- 任何算子、流水线、运行执行的业务逻辑（Sprint 2–5）
- 持久化存储、数据库、鉴权、多用户
- Web 页面样式精细化与业务页面（Sprint 7）
- MCP 服务（Sprint 8）
- 部署、容器化、性能优化

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 开发者 | 本地启动项目并验证前后端链路 | 一条命令检查、构建、运行，页面能看到后端返回 |
| 集成方 | 调用后端健康检查确认服务状态 | 稳定的 JSON 响应与明确错误格式 |
| 维护者 | 执行 CI 与版本发布 | 全 target 检查/测试通过、版本可追溯 |

## 5. 用户故事

### US-001 运行后端健康检查（优先级：P0）

作为集成方，我希望通过 HTTP 获取服务状态，以便确认服务可用及版本信息。

**验收场景**

- **AC-001**：Given 后端服务监听本地地址，When `GET /api/v1/health`，Then 返回 `200`、`application/json`，响应体可被共享 `HealthResponse` 类型解析，且 `status="ok"`、`service="opforge"`、`version` 与当前版本一致。
- **AC-002**：Given 请求未知路径（含 `/api/v1/unknown`），When 发出 `GET`，Then 返回 `404` 与统一 JSON 错误结构，且不泄露内部信息。

### US-002 浏览器查看全栈页面（优先级：P0）

作为开发者，我希望打开后端托管的页面就能看到前端请求后端健康检查的结果，以便确认前后端链路与共享契约已打通。

**验收场景**

- **AC-003**：Given 前端已构建、后端已启动，When 浏览器访问 `/`，Then 返回 `200` HTML 页面并加载 `/frontend.js`。
- **AC-004**：Given 页面加载且健康检查成功，When 响应返回，Then 页面展示服务状态、服务名与版本号。
- **AC-005**：Given 后端不可达或返回非预期响应，When 页面请求失败，Then 页面展示可读错误提示且不白屏。
- **AC-006**：Given 前端未构建（`/frontend.js` 不存在），When 请求 `/frontend.js`，Then 返回明确错误（含构建提示）而非崩溃。

### US-003 CLI 输出版本（优先级：P1）

作为开发者，我希望通过命令行输出版本号，以便脚本与发布检查使用。

**验收场景**

- **AC-007**：When 执行 `opforge version`，Then 标准输出为 `opforge <version>`，退出码 0，版本号与共享版本常量一致。
- **AC-008**：When 使用未知子命令，Then 标准错误输出用法提示，退出码非 0（约定为 2）。

### US-004 统一工程门禁（优先级：P1）

作为维护者，我希望用统一命令与 CI 验证全项目，以便每次提交/发布都有稳定质量基线。

**验收场景**

- **AC-009**：When 执行 `make verify`，Then 全 target `moon check --deny-warn --target all` 与 `moon test --deny-warn --target all` 通过。
- **AC-010**：When `moon build frontend --target js` 执行，Then 成功产出可供后端托管的前端 JS 产物。
- **AC-011**：When CI 在 push/pull_request 触发，Then 执行全 target 检查/测试、前端构建与格式检查。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 对应故事 |
| --- | --- | --- | --- |
| FR-001 | `moon.mod` 配置 `preferred_target = "native"`、`supported_targets = "+wasm+wasm-gc+js+native"`，引入固定版本 Rabbita 依赖 | P0 | US-001, US-002 |
| FR-002 | 建立 `shared`、`core`、`runtime`、`backend`、`frontend`、`cmd/main` 包及依赖配置，依赖方向符合章程第三条 | P0 | US-004 |
| FR-003 | `shared` 定义 `HealthResponse`（`status`、`service`、`version`）与 `ApiError`，实现 `Eq`、JSON 编解码及测试；定义 `OPFORGE_VERSION` 常量 | P0 | US-001, US-003 |
| FR-004 | 后端提供 `GET /api/v1/health` 返回共享 `HealthResponse` | P0 | US-001 |
| FR-005 | 后端对所有未知路径返回统一 JSON 错误结构（`error.code`、`error.message`）与 404 状态码 | P0 | US-001 |
| FR-006 | 后端 `GET /` 返回 `index.html`，`GET /frontend.js` 返回前端构建产物；缺失时返回明确错误与提示 | P0 | US-002 |
| FR-007 | 前端启动后请求 `/api/v1/health`，展示加载中、成功（状态/服务/版本）、失败（错误信息）三种状态 | P0 | US-002 |
| FR-008 | CLI 支持 `version` 子命令，输出 `opforge <version>`；未知子命令输出用法并以退出码 2 结束 | P1 | US-003 |
| FR-009 | 提供 `Makefile` 目标：`build-frontend`、`run-backend`、`check`、`test`、`fmt`、`verify`、`e2e`、`clean`、`dev` | P1 | US-004 |
| FR-010 | 更新 CI 工作流：全 target check/test、前端 JS 构建、格式 diff 检查 | P1 | US-004 |
| FR-011 | 提供 `docs/architecture.md` 与 README 快速开始，说明目录职责、依赖规则与运行命令 | P1 | US-004 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 编译检查与测试零警告 | `moon check/test --deny-warn --target all` 退出码 0 |
| NFR-002 | 无外部运行时依赖即可演示 | 不访问外网、不依赖 CDN 与数据库 |
| NFR-003 | 服务默认仅监听本地回环地址，端口可配置 | 默认 `127.0.0.1:8080`，支持 `OPFORGE_ADDR` 覆盖 |
| NFR-004 | 错误响应为结构化 JSON，不泄露内部路径/堆栈 | 契约测试与代码审查 |
| NFR-005 | 健康检查本地响应快速 | 启动后请求在 1 秒内返回（本地环境） |
| NFR-006 | 版本、类型、协议单一事实来源 | `HealthResponse`/`ApiError` 仅定义于 `shared`；版本常量集中于 `shared` |

## 8. 关键实体与数据

- **HealthResponse**：`status : String`（固定 `"ok"`）、`service : String`（固定 `"opforge"`）、`version : String`（共享版本常量）。
- **ApiError**：`code : String`、`message : String`。
- **ApiErrorEnvelope**：`{ "error": ApiError }`。
- **Frontend Model**：`health : Loading | Loaded(HealthResponse) | Failed(String)`（具体命名实现时可调整，但需覆盖三种状态）。

详细字段与约束见 [data-model.md](data-model.md)。

## 9. 边界与异常场景

- 端口被占用：后端启动失败并输出可读错误，不静默退出。
- `OPFORGE_ADDR` 非法：启动失败并给出格式提示。
- 前端请求后端失败/超时/返回非 JSON：页面展示错误提示。
- 请求未知路由：404 JSON 错误。
- 前端未构建：`/frontend.js` 返回可读错误与构建命令提示。
- 根页面文件缺失：返回结构化错误并记录日志。

## 10. 验收标准（汇总）

- [x] AC-001 健康检查返回正确 JSON
- [x] AC-002 未知路径返回统一 404 JSON
- [x] AC-003 根页面与前端脚本可访问
- [x] AC-004 页面展示服务状态与版本
- [x] AC-005 后端不可达时页面显示错误
- [x] AC-006 前端产物缺失时返回明确提示
- [x] AC-007 CLI 版本输出正确
- [x] AC-008 CLI 未知子命令退出码为 2
- [x] AC-009 `make verify` 通过
- [x] AC-010 前端 JS 构建成功
- [x] AC-011 CI 执行全 target 检查、测试、前端构建与格式检查

## 11. 依赖与假设

- 使用本地 MoonBit 工具链（当前环境 `moon 0.1.20261207`）与 `moonbitlang/core` 标准库（`async/http`、`async/fs`、`async/socket`、`argparse`、`json` 等）。
- 依赖 `moonbit-community/rabbita@0.18.0`（本地 registry 缓存中已验证存在该版本）。
- 后端 `moon.pkg` 需启用实验包选项 `options("allow-experimental-packages": true)` 以使用 `moonbitlang/core/async/http`。
- 构建与运行命令在仓库根目录执行；后端默认从仓库根读取静态文件与构建产物。
- 本迭代不要求自动化浏览器端到端测试，浏览器验收以手工步骤与页面状态判断。

## 12. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| 健康检查响应是否直接返回对象还是包一层 `data`？ | 直接返回 `HealthResponse`；错误响应包一层 `{"error":{...}}` | 简化首版契约；Sprint 2 引入统一 `ApiResponse` 时按版本演进 |
| 版本号如何保证 CLI 与 `moon.mod` 一致？ | 共享常量 `OPFORGE_VERSION` 作为代码侧唯一来源；发布清单要求同步 `moon.mod`，CI 后续版本补自动校验 | Sprint 1 的 CLI/健康检查统一读取共享常量 |
| 前端如何定位后端地址？ | 同源相对路径 `/api/v1/health`，由后端托管前端与 API | 无需 CORS 配置；开发与部署一致 |
| 前端构建产物路径如何确定？ | 实现时通过 `moon build frontend --target js` 输出位置确认，并在后端集中配置路径常量；缺失时返回构建提示 | 影响 T011 静态文件路由实现 |
| 端口与监听地址是否可配置？ | 支持 `OPFORGE_ADDR`，默认 `127.0.0.1:8080` | 便于测试与并行运行 |
| 未知路径是否统一 JSON 错误（包括非 `/api`）？ | 是，统一 404 JSON，便于前后端一致处理 | 简化错误契约 |

## 13. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.x 启动 | 初版规格创建，完成 Clarify 结论 |
