# 验证记录：MCP 服务端（v0.1.8）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 任务：[tasks.md](tasks.md)
- 接入文档：[docs/mcp.md](../../docs/mcp.md)
- 质量报告：[docs/quality/sprint-0.1.8.md](../../docs/quality/sprint-0.1.8.md)

## 1. 验收场景核对

| AC | 结论 | 证据 |
| --- | --- | --- |
| AC-001 initialize 结果/版本协商/能力/serverInfo | 通过 | `mcp/protocol.mbt` `initialize_result`/`negotiate_protocol_version`；`mcp/mcp_wbtest.mbt` 协议测试与握手测试；stdio 冒烟输出 |
| AC-002 通知无响应/ping/tools list 7 工具与 Schema | 通过 | `handle_rpc_line` 通知返回 None；`mcp/mcp_wbtest.mbt` ping/tools list/工具定义测试；stdio 冒烟 |
| AC-003 JSON-RPC 错误码与持续服务 | 通过 | `parse_rpc_line` -32700/-32600；`dispatch_method` -32601；`handle_tools_call` -32602；协议/握手测试与 stdio 冒烟（非法 JSON 后继续） |
| AC-004 list_operators 过滤分页与后端一致 | 通过 | `tools.mbt` `tool_list_operators` + core list；单测 category/status/page 过滤；e2e 同数据目录校验 |
| AC-005 get_operator operator + ParamSpec JSON Schema | 通过 | `schema.mbt` 全 ParamType 映射与 required；`mcp/mcp_wbtest.mbt` get_operator/schema 测试 |
| AC-006 工具参数/域错误 isError 不崩溃 | 通过 | 参数 helper（类型/未知字段/整数范围/必填）+ `ApiErrorEnvelope` 结果；单测缺失算子/类型错误/未知字段/arguments 非对象 |
| AC-007 validate_pipeline 内联与已保存/报告 | 通过 | `tool_validate_pipeline` + `resolve_pipeline_argument`；单测 valid/invalid/缺失 pipeline_id；e2e pipeline_id |
| AC-008 run_pipeline 异步提交/选项/重复冲突 | 通过 | runtime `submit_pipeline_run` 持久化 Pending + 后台 `execute_submitted_pipeline_run`；单测 pending 返回/重复 CONFLICT/无效流水线/超时校验/已保存 id；runtime 回归测试 |
| AC-009 get_run 与 get_run_logs 增量/错误 | 通过 | `tool_get_run`/`tool_get_run_logs`；单测轮询终态、运行/步骤日志、负数 offset、缺失运行 |
| AC-010 cancel_run 取消流程与未知运行 | 通过 | `tool_cancel_run` + 执行器 cancel 标记；单测慢运行 Running→Cancelled（步骤状态/日志）与缺失 NOT_FOUND；e2e 慢运行取消 |
| AC-011 --data-dir/OPFORGE_DATA_DIR/加载种子/日志 stderr | 通过 | `mcp/cli.mbt` 参数解析单测；`mcp/main.mbt` 加载存储/种子；stdio 冒烟 stderr 仅含种子日志，stdout 全协议行；e2e `--data-dir` |
| AC-012 测试覆盖与真实 stdio 冒烟 | 通过 | `mcp/mcp_wbtest.mbt` 6 组测试；本地 `moon run mcp` 管道冒烟；`scripts/e2e.sh` FIFO 流程与 stdout 全 JSON 校验 |
| AC-013 docs/mcp.md 与 e2e | 通过 | `docs/mcp.md`（配置/工具/示例/限制）；`scripts/e2e.sh` MCP 段落 |
| AC-014 门禁与质量观测 | 通过 | 第 2 节结果 |

## 2. 质量门禁结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（无格式差异） |
| `moon check --deny-warn --target all` | 通过（0 错误 0 警告） |
| `moon test --deny-warn --target native` | 通过：169/169 |
| `moon test --deny-warn --target wasm` | 通过：71/71 |
| `moon test --deny-warn --target wasm-gc` | 通过：71/71 |
| `moon test --deny-warn --target js` | 未执行（沙箱无 Node；CI 配置 Node 20） |
| `moon build frontend --target js` | 通过 |
| `moon build mcp --target native` | 通过 |
| `moon coverage analyze -- -f summary` | `shared` 156/156（100%）；`mcp` 474/620（76.5%，逻辑 474/592=80.1%）；产品包 3571/4269（83.7%）；全仓 3804/4663（81.6%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：files=38 functions=599 max=14 violations=0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：`total_found=1893 selected=20 killed=20 survived=0 errors=0 score=100%` |

## 3. 关键回归与修复

- runtime `execute_pipeline_run` 重构为 `submit_pipeline_run` + `execute_submitted_pipeline_run`，保持既有同步行为并通过既有执行测试；新增 Pending 提交/冲突/执行回归测试，支撑 MCP 异步 `run_pipeline` 无竞态返回 run_id。
- 修复 `mcp/tools.mbt` `tool_run_pipeline` 复杂度 17 → 拆分 `parse_run_options_arguments`，复杂度门禁 0 违规。
- 修复 MCP 协议模型 `method` 保留字警告（改 `rpc_method`）与测试中 Json `Bool` 模式错误；全 target deny-warn 零警告。
- 修复本地 stdio 冒烟与 e2e 对 RunRecord 状态大小写（`Succeeded`/`Running`/`Cancelled`）的匹配。
- 质量工具默认扫描路径加入 `mcp`（complexity/mutation）。

## 4. 未在沙箱执行项

- 标准 MCP 客户端交互：沙箱无外部 MCP 客户端；通过 in-process JSON-RPC/工具集成测试与 `moon run mcp` 管道冒烟替代，建议本地按 [docs/mcp.md](../../docs/mcp.md) 配置客户端复验。
- `sh scripts/e2e.sh` 完整脚本：包含真实 HTTP + CLI + MCP FIFO 流程，需后端/CLI/MCP 二进制与 POSIX shell/Git Bash 环境，建议本地执行复验。
- JS target 测试：沙箱无 Node；CI 配置 Node 20。
