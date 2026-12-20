# 调研记录：Sprint 6 完整 API 与 CLI

## 1. 现有实现调研

- `shared/error.mbt` 已有 7 个错误码与统一 `ApiResponse[T]`；需扩展 HTTP 边界错误码并更新映射。
- `runtime/run_store.mbt` 已有 `load_pipeline_by_id` 与运行记录/日志/取消辅助；可扩展流水线 CRUD 与单步骤日志。
- `backend/router.mbt` 使用纯函数解析方法+路径段；`app.mbt` 已有 `read_request_body`/JSON 解码/统一响应 helper；需增加流水线路由、运行分页/步骤日志、请求体限制与状态码判断。
- `cmd/main` 当前只有最小 `parse_args/run_cli` 与 `version/help`；需保留旧符号以兼容既有测试，同时新增 argparse CLI。
- `@argparse` 支持 `Command` 子命令、`FlagArg`/`OptionArg`/`PositionArg`、`global` 选项、`parse_outcome`（Parsed/Help/Version/Failed）。
- `@http` 提供 `get/post_text/put_text/request_text` 与 headers；`@encoding/utf8` 可用于请求体字节数判断。

## 2. 设计要点

- 流水线保存前校验使用 `@core.build_execution_plan(store, pipeline)`；校验失败返回 422，重复创建 409。
- 运行列表在 `@runtime.list_run_records` 结果上过滤/分页，返回 `RunListResult`。
- 单步骤日志按步骤日志文件读取并复用 `LogChunk`。
- 状态码：400/404/405/408/409/413/415/422/500 统一由 `ErrorCode` 映射；未知路由保留旧 `ApiErrorEnvelope`。
- CLI 解析/请求/格式化/退出码拆为纯函数，`main` 只负责 IO/HTTP。

## 3. 约束与兼容

- 运行列表形状变化与错误方法 405 为行为升级，在 CHANGELOG/`docs/api.md` 明确记录并同步测试。
- Content-Type 对无头/`text/plain` 保持兼容（既有测试/客户端），其他类型 415。
- JSON 解析失败使用 `INVALID_JSON`，模型/字段错误仍 `VALIDATION_ERROR`。

## 4. 未决/后续

- Web 控制台与 MCP 分别由 Sprint 7/8 实现；CLI 不实现交互式 shell。
- 请求体限制当前为读取后检查，后续可按 Content-Length/流式限流优化。
