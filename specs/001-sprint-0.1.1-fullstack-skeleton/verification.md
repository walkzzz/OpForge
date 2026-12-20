# 验证记录：001 工程地基与全栈骨架（v0.1.1）

- 规格：[spec.md](spec.md)
- 任务：[tasks.md](tasks.md)
- 对应版本：`0.1.1`

## 1. 执行命令与结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（exit 0） |
| `moon check --deny-warn --target all` | 通过（exit 0，零错误零警告） |
| `moon test --deny-warn --target native` | 通过：37/37（测试系统补强后新增回归与质量工具测试） |
| `moon test --deny-warn --target wasm-gc` | 通过：6/6 |
| `moon test --deny-warn --target wasm` | 通过：6/6 |
| `moon coverage analyze -- -f summary` | 通过：业务逻辑模块 100%；产品包 111/135（入口 `main` 适配行未覆盖） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：87 个函数，max=13，违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：20/20 击杀，得分 100%（首轮 60%，按存活变异补测后复测） |
| `moon build frontend --target js` | 成功，产物 `_build/js/debug/build/frontend/frontend.js` |
| `moon run cmd/main --target native -- version` | 输出 `opforge 0.1.1`，退出码 0 |
| `moon run cmd/main --target native -- nope` | stderr 输出用法，退出码 2 |
| `moon run cmd/main --target native -- --help` | 输出帮助，退出码 0 |
| 非法 `OPFORGE_ADDR=bad` 启动后端 | 退出码 1，stderr 输出地址格式提示 |

说明：当前验证环境的沙箱未安装 `node`，因此 `moon test --target all` 中 JS target 的测试执行依赖 `node` 无法运行；JS target 的类型检查（`moon check --target all`）与前端 JS 构建均通过，CI（GitHub Actions）环境自带 Node，可执行 JS 测试。native 测试包含真实启动 HTTP 服务的集成测试（`backend/server_wbtest.mbt`）。

## 2. 验收标准逐项核对

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| AC-001 健康检查返回正确 JSON | 通过 | `shared/health_test.mbt`、`backend/router_wbtest.mbt`、`backend/server_wbtest.mbt`（实际 `GET /api/v1/health` 返回 200 并解析为 `HealthResponse`） |
| AC-002 未知路径返回统一 404 JSON | 通过 | `backend/router_wbtest.mbt`、`backend/server_wbtest.mbt`（实际 `GET /api/v1/unknown` 返回 404 `NOT_FOUND`） |
| AC-003 根页面与前端脚本可访问 | 通过 | `backend/server_wbtest.mbt`（实际 `GET /` 200 且包含 `#app`；`GET /frontend.js` 200） |
| AC-004 页面展示服务状态与版本 | 通过（构建与状态逻辑已验证；浏览器渲染由前端代码审查与 JS 构建确认） | `frontend/model_wbtest.mbt`（状态转换与展示文本）；`frontend/main.mbt` 视图渲染 |
| AC-005 后端不可达时页面显示错误 | 通过（状态逻辑与错误映射） | `frontend/model_wbtest.mbt`；`frontend/main.mbt` HTTP 错误映射 |
| AC-006 前端产物缺失时返回明确提示 | 通过（响应构造单测 + 路由/处理分支） | `backend/router_wbtest.mbt` 的 `FRONTEND_NOT_BUILT` 用例；`backend/main.mbt` 缺失读取分支 |
| AC-007 CLI 版本输出正确 | 通过 | 手动执行输出 `opforge 0.1.1`；`cmd/main/main_wbtest.mbt` |
| AC-008 CLI 未知子命令退出码 2 | 通过 | 手动执行退出码 2 且 stderr 输出用法 |
| AC-009 `make verify` 通过 | 部分通过（当前环境缺 Node，JS 测试未执行；native/wasm/wasm-gc 与全 target check 通过） | 见上方命令结果；CI 环境应完整执行 |
| AC-010 前端 JS 构建成功 | 通过 | `moon build frontend --target js` 成功产出 `frontend.js` |
| AC-011 CI 执行全 target 检查、测试、前端构建与格式检查 | 通过（配置已更新，尚未在远端运行） | `.github/workflows/stable_check.yml` |

## 3. 环境与限制

- MoonBit 工具链：`moon 0.1.20261207`
- 依赖：`moonbit-community/rabbita@0.18.0`
- 已知限制：
  - 当前沙箱无 `node`，JS-target 单元测试未在本地执行；CI 的 ubuntu/macos/windows runner 自带 Node。
  - 浏览器端到端自动化测试推迟到 Sprint 6/7，本迭代以状态逻辑单测 + 前端构建 + 页面代码审查验证。
  - 版本号一致性目前由发布清单人工核对（`moon.mod` 与 `shared.OPFORGE_VERSION` 已同步为 `0.1.1`）。

## 4. 遗留与后续

- Sprint 2 引入完整领域模型与协议；
- Sprint 6 引入 `argparse` 与完整 CLI 子命令；
- 后续可在 CI 增加版本一致性自动校验与前端单元测试运行环境说明（Node 前置条件）。
