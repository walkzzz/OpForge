# 技术方案：Rabbita Web 控制台（v0.1.7）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.7`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.7.md](../../sprints/sprint-0.1.7.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`console`（新增，target 无关纯状态机）、`frontend`（`js`，Rabbita 视图/HTTP）、`backend`（`native`，静态托管）
- 依赖：`moonbit-community/rabbita@0.18.0`（`rabbita`、`rabbita/html`、`rabbita/http`、`rabbita/cmd`）、`moonbitlang/core/json`
- 质量门禁：复杂度 ≤ 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 规格与任务追溯（US/FR/NFR/AC ↔ 实现/测试）
- [x] 共享类型与错误模型只在 `shared`，前端通过 `shared` 编解码
- [x] 纯状态机抽到 target 无关包，视图/IO 外置，便于测试
- [x] API 调用复用 Sprint 6 REST 契约，不新增后端接口
- [x] 错误/加载/空态与轮询去重/冲突回退有明确状态模型和测试
- [x] 无外部 CDN/资源依赖；静态产物由既有 `/frontend.js` 托管
- [x] 文档 `docs/web-manual-test.md` 与版本发布任务齐备

## 3. 技术决策

### D-001 抽出 target 无关 `console` 包承载纯状态机

- 选择：新增 `console/`（依赖 `shared` + `core/json`），定义 `Model`、`Msg`（按功能分组）、`Effect`、`Update`、`update(model,msg)`、路径/查询构建与状态辅助；`frontend` 仅负责 `@rhttp` 请求映射、`@rabbita` 视图与挂载。
- 理由：`frontend` target 为 `js`，沙箱无 Node 无法运行其测试；纯状态机在 native/wasm/wasm-gc 运行单测，覆盖模型更新与效应生成。
- 影响：模块新增包；复杂度工具已扫描 `frontend` 并默认包含新包路径（需在默认路径中确认 `console`；若未包含可在文档说明或工具默认路径加入 `console`）。

### D-002 Effect 驱动的副作用映射

- 选择：`update` 返回 `Update { model, effects }`；Effect 表达检查健康、拉取列表、校验/保存/运行、激活/废弃、读取详情/日志、取消、轮询 `PollRun`。`frontend` 将每个 Effect 映射为 `@rhttp` 请求（`expect_json` 解码 `ApiResponse[T]`）与 `@rabbita.delay` 轮询命令。
- 理由：纯函数可断言效应列表（例如保存冲突自动生成 PUT、运行中才安排轮询），IO 映射保持薄层。
- 影响：响应消息均携带必要的目标 id（run_id）用于丢弃过期响应。

### D-003 日志增量与轮询

- 选择：`RunDetailState` 保存 `logs`、`log_offset`、`log_eof`、`logs_loaded`、`polling_enabled`；`append_log_chunk` 仅接受与当前 offset 一致的 chunk（重复/过期忽略），终端运行结束不再产生 `PollRun`；`PollRun` 映射为 1.2s 延迟批请求（detail + logs(offset)）。
- 理由：offset 机制满足“不重复、不丢行”；切换运行/暂停轮询由 run_id 与开关控制。
- 影响：页面刷新重新从 offset 0 拉取恢复；轮询无额外订阅 API。

### D-004 流水线保存冲突回退

- 选择：`POST /api/v1/pipelines` 返回 `ApiResponse` 错误码 `CONFLICT` 时，从编辑器文本解析 `PipelineDefinition.id` 并追加 `SavePipelineUpdate(id, text)`（PUT）；解析失败或 PUT 失败展示错误。
- 理由：与 CLI `pipeline save` 行为一致，Web 端一次点击完成新建/更新。
- 影响：解析依赖 `shared.PipelineDefinition` 的 `FromJson`。

### D-005 可配置 API 基地址与错误统一

- 选择：`frontend` 通过 `extern "js" fn api_url(path : String) -> String` 拼接基地址：优先 `?api=` 查询参数，其次 `globalThis.OPFORGE_API_BASE`，否则相对同源路径。HTTP 失败/解码失败统一转 `"request failed: ..."` 字符串；API 业务错误通过 `ApiResponse.error` 转 `CODE: message`。
- 理由：后端已同源托管 `/` 与 `/frontend.js`，相对路径零配置；查询参数便于联调。
- 影响：无新增后端接口；测试验证错误映射与路径构建。

### D-006 样式与托管

- 选择：`backend/index.html` 内联 CSS 变量与响应式布局（导航 tabs、卡片/表格、错误/空态、日志 `pre`、禁用按钮样式），无外部 CDN；语义化标签与 `label for`、键盘可操作按钮/表单。
- 理由：满足 AC-001/AC-003/AC-017 与可访问性，避免额外静态资源与构建链。

## 4. 项目结构（新增/修改）

```text
console/model.mbt            # Model/Msg/Effect/Update 状态机（新增）
console/model_wbtest.mbt     # 纯状态机与效应单测（新增）
console/moon.pkg             # 依赖 shared/json，target 无关（新增）
frontend/main.mbt            # Rabbita 挂载与更新循环（改造）
frontend/api.mbt             # Effect -> @rhttp Cmd / 错误映射（新增）
frontend/view.mbt            # 各页面视图（新增，按页面拆分函数）
frontend/moon.pkg            # 增加 console 依赖
backend/index.html           # 控制台样式与页面壳
docs/web-manual-test.md      # 浏览器手测清单
docs/quality/sprint-0.1.7.md # 质量报告
specs/007-sprint-0.1.7-web-console/  # 本规格包
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| `console` | 初始状态/加载、算子筛选路径与操作、流水线编辑/校验/保存 409 回退/运行跳转、运行列表过滤分页、运行详情日志追加去重/轮询/取消/过期响应、错误映射、空态 | native/wasm/wasm-gc 白盒单测 |
| `frontend` | 视图类型检查、JS 构建、手动浏览器主流程 | `moon check --target all`、`moon build frontend --target js`、`docs/web-manual-test.md` |
| `backend` | `/` 静态页与 `/frontend.js` 托管回归 | 既有 server_wbtest/golden 测试 |
| 全局 | check/test/复杂度/覆盖率/变异/发布 | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| Rabbita 0.18 API 或事件类型差异 | 复用现有 `create_state_with_init` 与 `@rhttp`/`@rabbita.delay` 已验证模式；JS 构建门禁 |
| 前端测试无法在沙箱运行（无 Node） | 纯逻辑放 `console` 运行 native/wasm 单测；浏览器手测清单补充视图手感 |
| 日志轮询重复/竞态 | offset 一致性校验 + run_id 过滤过期响应；终态停止轮询 |
| 长 JSON 编辑器/大日志影响渲染 | 单 textarea + `pre` 渲染；日志仅在变化时追加 |
| 复杂度超阈值 | 按页面/消息组拆分 update/view；工具门禁 ≤15 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务/清单
2. `console` 模型/效应与单测
3. `frontend` API 映射、视图、样式与后端页面壳
4. `docs/web-manual-test.md`、文档/质量门禁与 `v0.1.7` 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
