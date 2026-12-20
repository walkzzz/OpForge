# 技术调研记录（research.md）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)

## R-001 MoonBit 单模块多 target 全栈模式

- 依据：内置教程 `/app/share/doc/moonbit/tutorial/fullstack-one-project.md`。
- 结论：同一 module 内用 `supported_targets` 区分 `js` 前端与 `native` 后端，`shared` 包保持 target 无关；后端通过 `options("allow-experimental-packages": true)` 使用 `moonbitlang/core/async/http`。
- 影响：`frontend` 依赖 `rabbita` 且 `supported_targets = "js"`；`backend`/`cmd/main` 为 `native` 可执行包（`pkgtype(kind: "executable")`）。

## R-002 Rabbita 版本与 API

- 检查：本地 registry 缓存 `moonbit-community/rabbita` 存在 `0.16.5` 与 `0.18.0`；内置示例使用 `0.18.0`。
- 选择：固定 `moonbit-community/rabbita@0.18.0`。
- 实施前核对：使用 `moon ide doc "@rabbita"` / `"@rabbita/html"` 确认 `elmish` 或 `new` API 与 `html` 标签签名，以最小可编译示例为准。
- 回退：若 0.18.0 前端最小页面受阻，记录变更并考虑固定 0.16.5（教程版本）或延迟前端到技术验证通过后再实现，不阻塞后端/共享契约。

## R-003 后端 HTTP Server API

- 依据：教程示例使用 `@http.Server(@socket.Addr::parse(addr))` 与 `server.run_forever((request, conn) => ...)`；响应通过 `conn.send_response` / `write_string` / `end_response` 链式调用。
- 选择：`main.mbt` 负责监听与 IO，`router.mbt` 输出纯数据路由结果（状态码、headers、响应体），降低对具体连接 API 的耦合。
- 实施前核对：`moon ide doc "@moonbitlang/core/async/http"` 与 `@socket` 的请求字段（method/path/headers）及响应写法；若版本签名不同，以实际文档调整适配层。

## R-004 静态文件与前端构建产物路径

- 检查：已实际执行 `moon build frontend --target js`，确认产物路径为 `_build/js/debug/build/frontend/frontend.js`。
- 决策：后端集中定义常量/查找逻辑定位 `backend/index.html` 与前端 JS；路径解析放在可测试函数中，允许测试注入目录。
- 缺失处理：`/frontend.js` 找不到产物返回 `503 FRONTEND_NOT_BUILT` 并提示构建命令。

## R-005 CLI 参数解析与退出码

- 依据：模板已有 `moonbitlang/core/argparse` 使用示例；CLI 使用 `@env.args()` 读取参数。
- 决策：Sprint 1 仅需 `version` 与帮助/未知命令处理，采用最小手动解析并提取为纯函数返回枚举，便于白盒测试；Sprint 6 再引入 `argparse`；`@env.exit(code)` 控制退出码。
- 未知命令：stderr 输出用法，退出码 2。

## R-006 版本一致性

- 约束：MoonBit 运行时不直接提供 `moon.mod` 内容；`shared` 为 target 无关包，不应读取文件系统。
- 决策：`shared/version.mbt` 定义 `OPFORGE_VERSION`；发布流程同步 `moon.mod` 与 `CHANGELOG.md`；本迭代不引入自动校验脚本，后续迭代可增加 CI 检查。
- 风险：人为遗漏；缓解：发布任务 T035 内含核对步骤，T033 验收检查版本输出。

## 待实施阶段确认项

| 编号 | 待确认 | 关联任务 | 处理方式 |
| --- | --- | --- | --- |
| Q-001 | Rabbita 0.18 API 具体签名 | T017–T021 | 已确认并实现：采用 `@rabbita.new` + `create_state_with_init` + `@rabbita/html` + `@rabbita/http` |
| Q-002 | 前端 JS 产物准确路径 | T014 | 已确认：`_build/js/debug/build/frontend/frontend.js` |
| Q-003 | `@http.Server` 响应 API 签名 | T012–T013 | 已确认并封装：`send_response` + `text.write` + `end_response` |
