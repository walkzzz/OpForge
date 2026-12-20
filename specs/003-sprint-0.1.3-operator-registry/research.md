# 调研记录：Sprint 3 算子注册表

## 1. MoonBit 语言/库约束

- trait 在具体类型上不能直接以 `store.get(...)` 方式调用，泛型服务函数内部可直接调用；测试/外部调用需用 `OperatorStore::get(store, ...)` 或泛型包装。
- `String::compare` 在本工具链为 SHORTLEX（先比较长度，再比较内容），与常见字典序不同；排序与版本回退需显式逐字符比较。
- 错误处理为 checked effect：`pub fn` 不带 `raise` 时不能调用 `fail`，测试 helper 可用 `abort`（diverge）或返回 `Result`。
- `@fs` 提供 `read_text`、`write_text`、`rename(replace?)`、`mkdir(recursive?, allow_existing?)`、`remove`、`exists`、`tmpdir` 等异步 API。
- `@http` 提供服务端 `ServerConnection.text.read_all()` 读取请求体，客户端 `@http.post_text`/`put_text`/`get`；`RequestMethod` 含 `Delete` 等，可用于 `request_text`。
- `@async.Mutex` 可用于单进程串行化写操作。

## 2. 现有代码调研

- `shared` 已具备 `OperatorDescriptor`（含 `status`、`created_at`/`updated_at`、`params`、`capabilities`）、`OperatorStatus`、`OpforgeError`、`ApiResponse[T]`，可直接复用。
- `backend` 路由层目前只支持 GET 与三个固定路径，需扩展为方法+路径匹配；`handle_request` 当前为纯响应，需要注入 store 与请求体读取。
- `runtime` 仍为占位包，Sprint 3 起承载 native 适配器。
- `tools/quality` 支持 `complexity` 与 `mutation`，需保证新增函数圈复杂度 ≤ 15 且测试能击杀变异。

## 3. 决策依据

- 采用 trait+泛型服务：测试可在无文件 IO 下覆盖全部状态机与筛选逻辑。
- 采用快照 JSON + 原子 rename：实现简单、易人工检查，满足重启持久化与半写防护。
- 损坏文件采用“备份 + 日志 + 空库继续”，满足验收“服务不崩溃”。
- 种子数据放 `examples/operators/`，环境变量开关便于部署控制。

## 4. 未决/后续

- 并发写目前仅单进程内互斥；多进程部署留给后续 SQLite 适配（Sprint 后续版本）。
- 算子执行、流水线规划分别由 Sprint 5、Sprint 4 实现，本 Sprint 只存描述符与生命周期。
