# 调研记录：Sprint 7 Web 控制台

## 1. 现有基础

- `frontend/` 当前仅有健康检查示例：`main.mbt` 使用 `@rabbita.new` + `create_state_with_init`，`model.mbt` 定义 `Model/Msg/reduce/status_message`，`model_wbtest.mbt` 为基础单测。
- `frontend/moon.pkg` 已依赖 `walkzzz/opforge/shared`、`rabbita`、`rabbita/html`、`rabbita/http`、`rabbita/cmd`，target 固定 `js`。
- `backend/index.html` 已有最小样式与 `#app` + `/frontend.js`；`backend` 静态路由/测试已覆盖 `/` 与 `/frontend.js`。
- Sprint 6 REST API 提供算子列表/详情/激活/废弃、流水线 validate/CRUD、运行提交/列表/详情/日志/取消，响应统一 `ApiResponse[T]`。

## 2. Rabbita 0.18 能力确认

- `rabbita/http`：`get/post/put/delete` 返回 `Request`/`RequestWithBody`；`with_text`/`with_json` 构造请求体；`expect_json[T]` 将响应 JSON 解码为 `T`（HTTP 4xx/5xx 响应体同样走 JSON 解码，因此可直接解码 `ApiResponse[T]` 并检查 `ok/error`）；网络/解析失败为 `Err(Error)`。
- `rabbita`：`create_state_with_init(init=emit => (Model, Cmd), update=(model,msg,emit)=>(Model,Cmd))`；`@rabbita.batch` 组合命令；`@rabbita.delay(cmd, ms)` 延迟执行（用于轮询）；`@cmd.none` 无副作用。
- `rabbita/html`：提供语义化标签构造器 `div/section/nav/button/input/textarea/select/option/table/tr/td/th/pre/code/span/p/ul/ol/li/...`；`input`/`textarea` 支持 `on_input`/`on_change`；`button` 支持 `disabled`/`type_`/`on_click`。

## 3. 约束与结论

- `frontend` 仅 `js` target，沙箱无 Node 时其测试文件无法运行；把纯状态机与效应定义放到新的 target 无关 `console/` 包，使单测可在 native/wasm/wasm-gc 真实执行。
- 后端 API 已满足控制台需求，不新增接口；后端只需更新 `index.html` 样式/壳。
- 浏览器端主流程通过本地手测清单验证（`docs/web-manual-test.md`），JS 构建作为自动门禁。

## 4. 参考

- `/app/share/doc/moonbit/tutorial/fullstack-one-project.md`（Rabbita fullstack 模式）
- `.mooncakes/moonbit-community/rabbita/http/*`、`rabbita/html/pkg.generated.mbti`、`rabbita/pkg.generated.mbti`
- `docs/api.md`、`docs/protocol.md`（Sprint 6 API 契约）
