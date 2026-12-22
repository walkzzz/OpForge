# Sprint 质量报告：v0.1.7 Rabbita Web 控制台

- 版本：`0.1.7`
- Sprint：`7`
- 关联规格：[spec.md](../../specs/007-sprint-0.1.7-web-console/spec.md)
- 手测清单：[docs/web-manual-test.md](../web-manual-test.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/007-sprint-0.1.7-web-console/verification.md)

## 1. 执行摘要

Sprint 7 交付 Rabbita Web 控制台：算子目录/详情与激活废弃、流水线 JSON 编辑/校验定位/保存（409 自动 PUT）/提交运行、运行列表过滤分页、运行详情步骤/错误/增量日志轮询（暂停/恢复/复制/自动滚动）/取消、统一错误/空态与响应式无障碍样式。纯状态机与效应模型抽到 target 无关 `console` 包，新增 17 组单测在 native/wasm/wasm-gc 运行并通过。全 target 检查零警告；native 162/162、wasm 71/71、wasm-gc 71/71；产品包覆盖率 84.0%（`console/model.mbt` 94.6%、`backend/app` 91.5%）；复杂度 32 文件/538 函数 max=14 0 违规；默认变异 20/20（100%）。前端 JS 构建通过且无外部 CDN 依赖。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 162/162；wasm 71/71；wasm-gc 71/71（均 100%） | 145/145, 54/54, 54/54 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 156/156（100%）；`console/model.mbt` 367/388（94.6%）；产品包 2932/3489（84.0%）；全仓 3321/4039（82.2%） | 产品 2565/3101（82.7%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 6 类问题（测试环境变量竞态、unused_constructor、视图返回值、复杂度/构建调整等） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 暖测试 ~3 s；coverage ~10 s；complexity 秒级；变异抽样分钟级 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告（含 frontend JS 类型检查） |
| `moon test --deny-warn --target native` | 通过 | 162/162 | 既有回归 + `console` 17 组纯状态机测试 |
| `moon test --deny-warn --target wasm` | 通过 | 71/71 | `shared`/`core`/`console` 纯逻辑 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 71/71 | 同上 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过 | — | Rabbita 控制台 bundle 生成成功 |

新增测试覆盖（`console/model_wbtest.mbt`，17 组）：

- 初始状态/效应（CheckHealth + FetchOperators）、默认流水线模板 JSON 可解析。
- 算子/运行查询路径构建与筛选字段、分页、导航懒加载去重。
- 健康检查 loading/loaded/failed。
- 算子刷新/筛选/选择/清除、列表成功/失败/空数据、激活/废弃生命周期限制与结果处理。
- 流水线加载/编辑/校验成功失败/空输入、保存成功与 409 自动 PUT 回退/二次冲突防循环/422/传输错误、运行提交成功/失败与跳转详情（活跃/终态效应差异）。
- 运行列表加载/失败/过滤/分页/选择进入详情。
- 运行详情成功/失败、活动轮询/暂停/恢复、终态无轮询、日志 offset 追加/重复忽略/eof/错误、切换运行过期响应忽略、取消条件/取消中防重复/终态错误/取消结果成功失败、手动刷新 offset。
- 状态标签、耗时格式、校验定位、全部路径 helper、日志追加 helper、API 错误文本与空数据错误。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`（native 测试后）：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 156/156（100%） | 模型、错误码与协议全部覆盖 |
| `console/model.mbt` | 367/388（94.6%） | 新增纯状态机/效应/路径/错误映射主路径全面覆盖，少量防御分支 |
| `core/registry.mbt` | 242/264（91.7%） | 部分防御性错误分支 |
| `core/validation.mbt` | 290/303（95.7%） | 少量聚合边界分支 |
| `core/run_state.mbt` | 60/74（81.1%） | 主要迁移路径覆盖 |
| `runtime/operator_store.mbt` | 127/164（77.4%） | 磁盘 IO 失败等不可稳定注入分支 |
| `runtime/run_store.mbt` | 206/274（75.2%） | 流水线/步骤日志路径，部分 IO 错误分支 |
| `runtime/process_worker.mbt` | 107/111（96.4%） | 少量错误分支 |
| `runtime/executor.mbt` | 301/421（71.5%） | 执行/控制主路径，IO 失败分支 |
| `backend/app.mbt` | 529/578（91.5%） | API 主路径与请求边界 |
| `backend/router.mbt` | 153/160（95.6%） | 路由与方法映射 |
| `backend/main.mbt` | 0/25 | 进程入口/监听适配（沿用排除约定） |
| `cmd/main/cli.mbt` | 532/694（76.7%） | CLI 纯逻辑与请求路径 |
| `cmd/main/main.mbt` | 18/33 | 进程入口与旧 CLI 兼容分支 |
| 产品包合计（不含 `tools/quality`） | 2932/3489（84.0%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 3321/4039（82.2%） | 含 tools/quality 工具代码 |

说明：`frontend/*.mbt` 为 js-only 视图/HTTP 映射，native 覆盖率不统计；其类型检查与 JS 构建通过，视图行为由手测清单覆盖。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 新增 `console` 到默认扫描路径；`frontend/view.mbt` 按页面与局部组件拆分，`console` 状态机按功能组拆分 update/helper。
- 结果：32 个文件、538 个函数；最大值 `14`（`runtime/executor.mbt:194 run_process_attempt`），阈值 15，违规 `0`。

## 6. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 结果：`Mutation summary: total_found=1555 selected=20 killed=20 survived=0 errors=0 score=100%`
- 候选前 20 个位于 `shared/run.mbt:106` 与 `shared/error.mbt:86–110`，全部被测试击杀。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 413 测试导致其他后端测试偶发 413 | native 测试运行 | 通过 `OPFORGE_MAX_BODY_BYTES=16` 修改进程环境并发影响其他测试 | 改为发送超过默认 1 MiB 的请求体验证 413；配置解析继续由纯函数单测覆盖 | `backend/pipeline_api_wbtest.mbt`、`backend/app_wbtest.mbt` | 关闭 |
| `console` 公共枚举构造器 unused 警告 | `moon check --deny-warn` | 枚举声明为 `pub enum`，外部包无法构造 | 改为 `pub(all) enum` | `moon check` 零警告 | 关闭 |
| `view_run_steps` 单元未返回 Html | 编译检查 | 块内两个表达式未组合 | `@html.div([...])` 包裹 | `moon check`、JS 构建 | 关闭 |
| 视图/渲染类型不匹配（`main` 标签、未使用参数） | 编译检查 | HTML DSL 标签名/参数签名差异 | 使用 `div`、移除多余参数 | `moon check`、JS 构建 | 关闭 |
| 前端逻辑无法在无 Node 沙箱运行测试 | 测试策略 | `frontend` 仅 js target | 抽出 target 无关 `console` 包，17 组测试在 native/wasm/wasm-gc 运行 | 三 target `moon test` | 关闭 |
| 保守前端测试依赖旧健康页模型 | 重构 | 原 `frontend/model.mbt` 被新控制台替代 | 删除旧模型/测试，新状态机测试覆盖健康检查 | `console/model_wbtest.mbt` | 关闭 |

## 8. Flaky 用例

- 发现数量：0（修复 413 环境变量竞态后全量 native 测试连续通过）。
- `console` 单测纯函数无 IO/时间依赖；后端测试使用临时目录与随机端口。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、`moon build frontend --target js`、复杂度 0 违规、默认变异 20/20（100%）。
- 未执行/说明：JS target 测试在沙箱无 Node 未执行（CI 配置 Node 20）；浏览器端交互按 `docs/web-manual-test.md` 提供人工验证清单，未在沙箱执行；`sh scripts/e2e.sh` 仍建议本地复验。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| 本地按 `docs/web-manual-test.md` 执行浏览器主流程/错误/空态/刷新恢复手测并记录 | 端到端验证 | 开发 | 0.1.8 前 |
| 在具备 Node 的环境运行 JS target 测试与前端覆盖率 | A1 可观测性 | 开发 | 持续 |
| Sprint 8 MCP 服务端复用 `shared`/`core`/`runtime` 能力并补 JSON-RPC golden/客户端集成测试 | L3 分层经济 | 开发 | 0.1.8 |
| 保持 `console` 纯状态机与 `frontend` 薄视图分层，新增页面先补状态机单测 | 分层测试 / 闭环增值 | 开发 | 持续 |
