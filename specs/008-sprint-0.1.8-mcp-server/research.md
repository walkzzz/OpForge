# 调研记录：Sprint 8 MCP 服务端

## 1. 标准与传输选择

- 采用 JSON-RPC 2.0 行分隔协议 over stdio（MCP 0.1.x 范围约定），不实现 HTTP/SSE。
- 方法：`initialize`、`notifications/initialized`、`ping`、`tools/list`、`tools/call`。
- 协议版本支持 `2025-06-18`、`2025-03-26`、`2024-11-05`，未知客户端版本回落服务器最新支持版本，符合 MCP 初始化版本协商流程。
- stdio 要求：stdout 仅协议 JSON 行；诊断/启动日志写 stderr（`@stdio.stdout.write` 与 `eprintln` 分离）。

## 2. MoonBit 异步 stdio 能力验证

- `@stdio.stdin.text.read_line()` 按行读取返回 `String?`；EOF 返回 `None`。
- `@stdio.stdout.write(@utf8.encode(line + "\n"))` 输出协议行；错误被捕获避免服务崩溃。
- `@async.with_task_group(group => ...)` 提供后台任务组，`group.spawn_bg(no_wait=true)` 启动异步运行任务，主循环继续读取 stdin 请求。
- 本地 `moon run mcp --target native` 管道冒烟验证：initialize、tools/list、ping、未知方法、非法 JSON 输出均为单行 JSON，stderr 无污染。

## 3. 异步运行模型

- 需求风险明确要求：`run_pipeline` 只返回 run_id，由 `get_run` 轮询；取消通过 `cancel_run` 写取消标记。
- 直接 `execute_pipeline_run` 会先创建并持久化记录再执行，若在后台任务调用则 `run_pipeline` 返回与记录落盘存在竞态。
- 方案：拆分 runtime 为 `submit_pipeline_run`（校验/冲突/创建 Pending 记录并持久化）与 `execute_submitted_pipeline_run`（转 Running 并顺序执行）；`execute_pipeline_run` 组合两者保持旧 API 行为与同步测试不变。
- 结果：`run_pipeline` 提交后立即返回 `{run_id,pipeline_id,status:"pending"}`，紧接着 `get_run` 必然可见记录。

## 4. 工具 Schema 与 ParamSpec

- `get_operator` 返回 `{operator, params_schema}`；`params_schema` 使用 ParamSpec 派生 JSON Schema，覆盖 7 种 ParamType 与 default/min/max/description/required。
- 工具输入 Schema 使用 `additionalProperties:false`，与工具层未知字段拒绝一致。
- 工具业务/参数错误采用 MCP 工具结果 `isError:true`（content 为 `ApiErrorEnvelope` JSON）；协议级错误（未知工具、缺名称、params 非对象）使用 JSON-RPC `-32602`。

## 5. 与 HTTP 后端一致性

- 复用 `@runtime.load_operator_store`/`seed_example_operators`/`load_pipeline_by_id` 与 `@core` 列表/校验/计划；同一数据目录语义一致。
- 已知限制沿用 risk：算子存储为启动时内存快照，跨进程写入后需重启；同目录并发写由用户避免（文档说明）。

## 6. 测试与平台

- MCP 包仅支持 native；测试在临时目录创建 `FileOperatorStore`，注册 `text.length`（内置）与 `slow.op`（进程，按 OS 用 `ping.exe` 或 `/bin/sleep`）避免外部夹具。
- 真实 stdio 管道由 `scripts/e2e.sh` 覆盖：与 HTTP 流程共享同一数据目录，验证算子/流水线/运行一致、stdout 全 JSON 行。
- 沙箱无标准 MCP 客户端/Node；协议与异步执行以 in-process 异步测试 + 本地 `moon run mcp` 冒烟验证。
