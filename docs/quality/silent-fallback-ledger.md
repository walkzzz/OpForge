# 静默 JSON 降级点台账（C1 收口）

- 建立日期：2026-12-25（Sprint 17 / v0.3.2）
- 覆盖范围：产品代码（非测试）中所有 `@json.parse` / `@json.from_json` 站点及其解码失败的后续行为
- 来源：`docs/quality/0.2.x-closure.md` 限制台账 C1（「去静默 JSON 降级」）；`roadmap-0.3.md` Sprint 17（退出标志：降级点台账清零或显式接受）
- 统计口径：**语义性静默降级** = 解码失败后仍继续执行、且结果会影响 exit code / 持久化 / 协议判定的站点；**显示层回退** = 仅 stdout 人类可读排版回落为原始 body，exit code 仍由 HTTP 状态码决定；**日志层增强** = 仅用于日志字段补全。

## 1. 结论

| 类别 | 站点数 | 判决 |
| --- | --- | --- |
| 解码失败即显式错误（Err / 4xx / RPC error） | 16 | 无需改动（已是显式） |
| 本期收口为显式错误 | 1 | `pipeline_report_is_invalid` → `Result[Bool, String]`；2xx 不可解码 → `INVALID_RESPONSE` exit 1 |
| 显示层回退（原始 body 原样输出） | 13 | 显式接受（既有契约，钉死测试） |
| 日志层增强 | 1 | 显式接受（不影响控制流） |
| **语义性静默降级** | **0** | 清零 |
| 合计 | 31 | — |

## 2. 逐站点判决（31 处）

### 2.1 解码失败即显式错误（16）

| 站点 | 函数 | 解码失败后的行为 |
| --- | --- | --- |
| `shared/json_limits.mbt:116` | `parse_json_limited` | 返回 `Err("invalid JSON")` |
| `runtime/operator_store.mbt:198` | `decode_snapshot` | `Err(INTERNAL_ERROR, "operator data file is not a valid snapshot")` |
| `runtime/operator_store.mbt:228` | `decode_descriptor` | `Err(INTERNAL_ERROR, "seed data is not a valid operator")` |
| `runtime/run_store.mbt:218` | `load_run_record` | `Err(INTERNAL_ERROR)`（损坏记录不静默当缺失） |
| `runtime/run_store.mbt:445` | `load_step_records`（步骤记录） | `Err(INTERNAL_ERROR)` |
| `runtime/worker_store.mbt:51` | `decode_worker_snapshot` | `Err(INTERNAL_ERROR)` |
| `backend/app.mbt:440` | `parse_request_json` | `Err(VALIDATION_ERROR)` → HTTP 400 |
| `backend/app.mbt:462` | `decode_operator_descriptor_from_text` | `Err(VALIDATION_ERROR)` → HTTP 400 |
| `backend/app.mbt:623` | `decode_pipeline_from_text` | `Err(VALIDATION_ERROR)` → HTTP 400 |
| `backend/app.mbt:720` | `decode_run_request_from_text` | 顶层 `@json.from_json` 失败 → `Err(VALIDATION_ERROR)` → HTTP 400 |
| `backend/app.mbt:728` | `decode_run_request_from_text` | 回退为 `RunRequest` 也失败 → `Err(VALIDATION_ERROR)` → HTTP 400 |
| `backend/worker_api.mbt:9` | worker 注册体解码 | `Err(VALIDATION_ERROR)` → HTTP 400 |
| `mcp/protocol.mbt:75` | `parse_rpc_line` | `RpcProtocolError`（JSON-RPC `-32700` 解析错误响应） |
| `mcp/tools.mbt:177` | pipeline 参数解码 | `Err` → MCP `isError: true` 工具结果 |
| `cmd/main/cli.mbt:839` | `build_run_request`（`run --file`） | `Err("run --file must contain a valid pipeline definition JSON")` → exit 1 |
| `cmd/main/cli.mbt:1034` | `extract_pipeline_id` | `Err("pipeline file must contain a valid pipeline definition JSON")` → exit 1 |

### 2.2 本期收口为显式错误（1）

| 站点 | 函数 | 旧行为（≤0.3.1） | 新行为（0.3.2） |
| --- | --- | --- | --- |
| `cmd/main/cli.mbt:1185`（`decode_validation_report`）→ `cmd/main/http_response_policy.mbt` | `pipeline_report_is_invalid` → `Result[Bool, String]`；`format_http_response` | `PipelineValidate` 2xx 但 body 不可解码 → 返回 `false` → **exit 0**（静默当作 valid） | 解码失败 → `Err(message)` → `format_error_output("INVALID_RESPONSE", message, json_mode, 1)`：human 模式 stderr `opforge: …`、stdout 空、exit 1；`--json` 模式 stdout `{"ok":false,"error":{"code":"INVALID_RESPONSE",…}}`、exit 1 |

- 钉死测试：`cmd/main/cli_wbtest.mbt` → `validate response that does not decode is an explicit INVALID_RESPONSE`；旧契约断言（`cli_wbtest.mbt:804` 原 `!pipeline_report_is_invalid(bad)`）已同步更新为 `Err` 断言。
- 同一解码站点的**显示层**用途（`format_validation_body` 不可解码 → 原样输出 body）保持不变、仍属显式接受，由 `cli format helpers fall back to raw body…`（`format_validation_body(bad) == bad`）钉死；该站点只在 2.2 计一次。
- 可解码 body 的 exit code 不变（valid → 0，valid=false → 1）；非 2xx 路径不变（`exit_code_for_status`）。
- 变更性质：**显式契约变更**（非静默回归），已写入 `CHANGELOG.md` [0.3.2] Changed 与 `specs/017`。

### 2.3 显示层回退——显式接受（13）

以下函数在 body 不可解码（或 `data` 缺省）时返回原始 body 字符串，仅影响人类可读 stdout 排版；**exit code 仍由 HTTP 状态码决定（2xx→0 / 4xx→1 / 5xx→3）**，`--json` 模式直接透传 body。接受理由：CLI 的人类模式是「排版增强」而非「校验器」，对未知/新增字段或代理返回的非 JSON body 保持原样输出是可诊断性要求；若改为报错会把「服务端返回了合法但未知形状的响应」误报为失败。

| 站点 | 函数 | 钉死测试 |
| --- | --- | --- |
| `cmd/main/cli.mbt:1129` | `format_operator_body` | `cli format helpers fall back to raw body…`（`cli_wbtest.mbt`） |
| `cmd/main/cli.mbt:1146` | `format_operator_list_body` | 同上 |
| `cmd/main/cli.mbt:1224` | `format_pipeline_named_body` | 同上 |
| `cmd/main/cli.mbt:1242` | `format_pipeline_list_body` | 同上 |
| `cmd/main/cli.mbt:1278` | `format_run_body` | 同上 |
| `cmd/main/cli.mbt:1314` | `format_run_list_body` | 同上 |
| `cmd/main/cli.mbt:1341` | `format_log_chunk_body` | 同上 |
| `cmd/main/cli.mbt:1378` | `format_worker_body` | 同上族 + `format_success_human` 测试 |
| `cmd/main/cli.mbt:1395` | `format_worker_list_body` | 同上 |
| `cmd/main/cli.mbt:1420` | `format_worker_removed_body` | 同上 |
| `cmd/main/cli.mbt:1468` | `api_error_message`（`ApiResponse` 形状） | `http response formatting covers success and error paths`（`api_error_message("plain") == "plain"`） |
| `cmd/main/cli.mbt:1480` | `api_error_message`（`ApiErrorEnvelope` 形状） | 同上 |
| `console/model.mbt:538` | `parse_pipeline_id` | 返回 `None` → 控制台不跳转，无副作用（显示层） |

> 计数说明：`decode_validation_report`（cli.mbt:1185）一个站点服务两条路径——`format_validation_body` 显示层回退（接受，见 2.2 注）与 `pipeline_report_is_invalid` 语义判定（本期收口），站点只在 2.2 计一次。合计 16 + 1 + 12(cli 显示层) + 1(console) + 1(日志层) = 31。

### 2.4 日志层增强——显式接受（1）

| 站点 | 函数 | 行为 | 接受理由 |
| --- | --- | --- | --- |
| `backend/log.mbt:64` | `error_code_from_response` | 4xx/5xx 响应体不可解析或无 `error.code` → 日志 `error_code` 字段缺省 | 只影响日志字段补全，不影响响应体/状态码/控制流；响应体按设计不回显内部错误详情（`backend/log.mbt:59` 注释） |

## 3. 判据与复核

- 复核命令：`grep -n '@json\.\(parse\|from_json\)' <产品文件>`（排除 `*_test.mbt` / `*_wbtest.mbt` / `tools/`），本期实测 31 处，与 §2 表合计一致。
- 新站点准入：新增任何解码站点必须在本表登记判决（显式错误 / 显式接受 + 理由 + 钉死测试）；语义性静默降级计数必须保持 0。
- 回归防线：`cmd/main/cli_wbtest.mbt` 的 `validate response that does not decode is an explicit INVALID_RESPONSE` 为语义性降级复发的探针；显示层回退由 `cli format helpers fall back to raw body…` 钉死，改动即红。