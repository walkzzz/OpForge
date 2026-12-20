# 技术方案：工程地基与全栈骨架（v0.1.1）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.1`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.1.md](../../sprints/sprint-0.1.1.md)

---

## 1. 技术上下文

- 语言/工具链：MoonBit，`moon 0.1.20261207`
- 模块：`walkzzz/opforge`
- Targets：`preferred_target = "native"`；`supported_targets = "+wasm+wasm-gc+js+native"`
- 依赖：
  - `moonbit-community/rabbita@0.18.0`（前端，JS target）
  - `moonbitlang/core/async/http`、`async/socket`、`async/fs`、`async/stdio`（后端，native）
  - `moonbitlang/core/argparse`、`json`、`env`、`string`（通用/CLI）
- 运行环境：本地开发与 GitHub Actions（ubuntu/macos/windows）

## 2. Constitution Check

- [x] 有规格与任务追溯：`spec.md`（FR/AC）→ `tasks.md`（Txxx → S1-Ty）
- [x] 共享契约位于 `shared`：`HealthResponse`、`ApiError`、`OPFORGE_VERSION`
- [x] 包依赖方向与 target 约束：`shared` 无依赖；`frontend` 仅依赖 `shared`+Rabbita；`backend` 依赖 `shared`；`core`/`runtime` 先建立骨架
- [x] 测试与门禁命令：`make check`/`make test`/`make verify` 与 CI
- [x] 安全与输入边界：仅本地监听、JSON 错误结构、无外部输入执行
- [x] 垂直切片可演示：浏览器页面调用健康检查端到端可见
- [x] 日志与持久化策略：本迭代仅启动/请求日志；无持久化
- [x] 文档与变更记录：`docs/architecture.md`、README、`CHANGELOG.md`
- [x] 版本与发布动作：发布时 `moon.mod` 升 `0.1.1` 并打 tag

## 3. 技术决策

### D-001 单模块按 target 拆分前后端

- 背景：需要 MoonBit 同时覆盖 native 后端与 JS 前端，并共享协议。
- 选择：同一 `moon.mod` 下分 `shared`/`backend`/`frontend` 等包，通过 `supported_targets` 隔离。
- 备选：多仓库/多模块；后端不共享类型。
- 理由：MoonBit 单模块多 target 是官方 fullstack 模式；共享模型避免协议漂移，简化构建。
- 影响：所有包必须在 `moon.pkg` 声明 target；共享包保持 target 无关。

### D-002 共享契约与版本常量集中在 `shared`

- 背景：健康检查响应被后端/前端/CLI 共同使用，版本号多处展示。
- 选择：`shared/health.mbt` 定义 `HealthResponse`，`shared/error.mbt` 定义 `ApiError`/`ApiErrorEnvelope`，`shared/version.mbt` 定义 `OPFORGE_VERSION`。
- 备选：各包自行定义结构体。
- 理由：单一事实来源（章程第二条），测试只需覆盖一份 JSON 编解码。
- 影响：后续 Sprint 2 在 `shared` 扩展完整领域模型时沿用同一模式。

### D-003 后端路由与 HTTP 服务分离

- 背景：需要可单元测试的路由逻辑，并减少对真实端口的测试依赖。
- 选择：`backend/router.mbt` 提供纯路由决策/响应构造（输入 method/path，输出状态码、headers、body/动作），`backend/main.mbt` 负责 `@http.Server` 监听、请求读取、静态文件读取与响应写出。
- 备选：全部写在 server 回调里。
- 理由：路由、错误映射、静态响应头可无端口单测；main 仅做薄适配。
- 影响：后续 API 增多时路由模块持续扩展即可。

### D-004 后端托管前端静态资源，前端使用同源相对路径

- 背景：避免 CORS 与额外部署步骤，保证本地一键演示。
- 选择：后端 `GET /` 返回 `backend/index.html`，`GET /frontend.js` 返回 `moon build frontend --target js` 的构建产物；前端请求 `/api/v1/health`（相对路径）。
- 备选：前端独立 dev server + CORS。
- 理由：最小依赖、部署一致。
- 影响：前端构建产物路径由后端集中配置；缺失时返回带构建提示的错误响应。

### D-005 前端使用 Rabbita 的 Elm 架构最小实现

- 背景：后续 Web 控制台要扩展为多页面状态管理，首版需建立可测结构。
- 选择：`frontend/model.mbt` 放纯状态与消息转换逻辑（Loading/Loaded/Failed），`frontend/main.mbt` 放视图与挂载；HTTP 请求封装为返回消息的 effect。
- 备选：直接操作 DOM。
- 理由：状态逻辑可单测，与 Rabbita 后续页面一致。
- 影响：需要将 update 逻辑与 DOM/effect 解耦，便于测试。

### D-006 CLI 使用最小手动解析并提供确定性退出码

- 背景：脚本与 CI 需要稳定输出与退出码。
- 选择：`cmd/main` 在 Sprint 1 使用最小手动参数解析（纯函数 + 可白盒测试）：`version` 输出 `opforge <version>`；未知子命令输出用法到 stderr、退出码 2。Sprint 6 引入 `argparse` 扩展完整子命令集。
- 备选：仅 `--version` 选项；Sprint 1 即引入 `argparse`。
- 理由：避免为两个子命令引入额外依赖与不确定的默认退出行为，同时为 Sprint 6 保留结构。
- 影响：帮助信息与错误输出约定在 `contracts/cli.md`。

### D-007 版本一致性由发布清单保证，后续迭代加自动校验

- 背景：MoonBit 编译期无法直接读取 `moon.mod` 到共享常量。
- 选择：`shared.OPFORGE_VERSION` 为代码侧唯一来源；发布任务要求同步更新 `moon.mod`、`CHANGELOG.md` 与 tag。
- 备选：运行时读取 `moon.mod`（部署脆弱）。
- 理由：简单可靠，避免运行时文件依赖。
- 影响：更新版本时需同时修改两处，纳入发布检查清单；后续可在 CI 增加校验脚本。

## 4. 项目结构（新增/修改）

```text
moon.mod                         # 多 target、Rabbita 依赖
moon.pkg                         # 根包（保持轻量，预留门面）
shared/
  moon.pkg                       # target 无关，无依赖
  health.mbt                     # HealthResponse
  error.mbt                      # ApiError / ApiErrorEnvelope
  version.mbt                    # OPFORGE_VERSION
  health_test.mbt                # JSON 往返与字段测试
  error_test.mbt                 # 错误 JSON 形状测试
core/
  moon.pkg                       # 依赖 shared，target 无关（占位）
  core.mbt                       # 占位文件（后续 Sprint 实现）
runtime/
  moon.pkg                       # native，依赖 shared/core（占位）
  runtime.mbt                    # 占位文件
backend/
  moon.pkg                       # native executable，依赖 shared，启用实验包
  main.mbt                       # HTTP server 启动、静态文件、连接响应
  router.mbt                     # 路由与响应构造（可单测）
  router_wbtest.mbt              # 路由与响应构造白盒单测
  server_wbtest.mbt              # 启动真实 HTTP 服务的集成测试
  index.html                     # 页面骨架，引用 /frontend.js
frontend/
  moon.pkg                       # js executable，依赖 shared + rabbita
  model.mbt                      # 状态模型与纯函数
  main.mbt                       # Rabbita 视图、HTTP 请求、挂载
  model_wbtest.mbt               # 状态转换白盒单测
cmd/main/
  moon.pkg                       # native executable，依赖 shared + env
  main.mbt                       # version 子命令与退出码
  main_wbtest.mbt                # 解析/输出逻辑白盒测试
Makefile                         # 开发与验证命令
.github/workflows/stable_check.yml # 全 target 检查/测试/前端构建/格式
docs/architecture.md             # 架构与依赖规则
README.mbt.md                    # 快速开始（或 README.md）
```

说明：`core`、`runtime` 在 Sprint 1 只建立包骨架，用于固定后续分层与 target 配置；不写业务逻辑。

## 5. 接口与契约

- HTTP API：[contracts/http-api.md](contracts/http-api.md)
- CLI：[contracts/cli.md](contracts/cli.md)

契约在实现期间冻结；如有调整必须回写规格与方案。

## 6. 数据模型

见 [data-model.md](data-model.md)。

## 7. 测试策略

| 层 | 测试内容 | 方式 |
| --- | --- | --- |
| `shared` | `HealthResponse`/`ApiError` JSON 往返、字段默认/必填、错误结构 | 单元测试（白盒+黄金字符串） |
| `backend` | 路由：health 200、未知路径 404、静态路径映射、缺失产物错误 | `router_test.mbt` 纯函数单测 |
| `frontend` | 初始/加载成功/加载失败状态转换与文本生成 | `model_test.mbt` 纯函数单测 |
| `cmd/main` | version 输出内容、未知子命令退出码与错误输出 | 白盒单测/手工命令行验证 |
| 集成 | 启动后端后 `GET` 健康检查与静态资源、浏览器展示 | 本地命令 + 页面验收（记录在 tasks 验证项） |
| 全局 | 全 target check/test、前端构建、格式 | `make verify` 与 CI |

## 8. 风险与回退

| 风险 | 影响 | 缓解/回退 |
| --- | --- | --- |
| Rabbita 0.18 API 与教程示例不一致 | 前端无法编译 | 实施 T014 前查 `moon ide doc @rabbita`，以最小可编译示例为准；必要时回退固定 curl/原生 DOM 方案并记录方案变更 |
| `core/async/http` 实验包选项/API 变化 | 后端编译失败 | 按 `moon ide doc` 核对签名；将服务启动封装在 `main.mbt`，路由层独立不受影响 |
| 前端构建产物路径不确定 | 后端找不到 JS | 实现时先执行构建确认实际输出路径，配置集中常量并记录到 docs |
| CI Windows 无 make | CI 失败 | CI 直接调用 `moon` 命令，不依赖 make；Makefile 仅本地便捷入口 |
| 版本常量与 `moon.mod` 漂移 | 展示版本不一致 | 发布清单强制核对；测试校验常量非空格式；后续迭代加自动检查 |

## 9. 实施阶段

1. **Setup**：配置 `moon.mod`、各包 `moon.pkg` 与静态占位文件。
2. **Shared 契约**：实现 `HealthResponse`、`ApiError`、`OPFORGE_VERSION` 与测试。
3. **Backend**：路由纯函数 + HTTP server + 静态托管 + 路由测试。
4. **Frontend**：模型、视图、HTTP 请求、挂载与单测。
5. **CLI**：`version` 子命令、退出码与测试。
6. **工具链与文档**：Makefile、CI、架构文档、README。
7. **验证与发布**：`make verify`、端到端手工验收、`CHANGELOG` 与 `0.1.1` 发布动作。

任务级拆解见 [tasks.md](tasks.md)。

## 10. 快速开始

见 [quickstart.md](quickstart.md)。
