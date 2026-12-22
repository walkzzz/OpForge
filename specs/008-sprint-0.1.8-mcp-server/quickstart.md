# 快速开始（Sprint 8：MCP 服务端）

## 1. 检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native
moon test --deny-warn --target wasm
moon test --deny-warn --target wasm-gc
moon build mcp --target native
```

Windows 本地：

```powershell
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd gate
```

Linux / macOS：

```bash
sh scripts/quality.sh test-fast
sh scripts/quality.sh gate
```

## 2. 启动 MCP 服务端

```bash
moon build mcp --target native
# 可执行文件：_build/native/debug/build/mcp/mcp.exe
OPFORGE_DATA_DIR=data ./_build/native/debug/build/mcp/mcp.exe
# 或
./_build/native/debug/build/mcp/mcp.exe --data-dir data
```

查看参数/版本：

```bash
./_build/native/debug/build/mcp/mcp.exe --help
./_build/native/debug/build/mcp/mcp.exe --version
```

## 3. 用 JSON-RPC 行驱动（管道示例）

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"cli","version":"1.0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
| OPFORGE_DATA_DIR=data ./_build/native/debug/build/mcp/mcp.exe
```

stdout 每行一条 JSON-RPC 响应，stderr 为启动/诊断日志。

## 4. 标准 MCP 客户端配置示例

```json
{
  "mcpServers": {
    "opforge": {
      "command": "/absolute/path/to/_build/native/debug/build/mcp/mcp.exe",
      "args": ["--data-dir", "/absolute/path/to/data"]
    }
  }
}
```

（Windows 使用 `mcp.exe` 绝对路径；无参数时使用 `OPFORGE_DATA_DIR` 或 `data`。）

## 5. 全流程示例（内联流水线）

```json
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"demo","version":"1.0"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_operators","arguments":{}}}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"validate_pipeline","arguments":{"pipeline":{"schema_version":"1.0","id":"p1","name":"P","description":"","steps":[{"id":"count","operator_ref":{"id":"text.length","version":"1.0.0"},"params":{"text":["StringValue","hello"]},"inputs":[],"outputs":[{"name":"stats"}]}],"edges":[]}}}}
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"run_pipeline","arguments":{"pipeline":{"schema_version":"1.0","id":"p1","name":"P","description":"","steps":[{"id":"count","operator_ref":{"id":"text.length","version":"1.0.0"},"params":{"text":["StringValue","hello"]},"inputs":[],"outputs":[{"name":"stats"}]}],"edges":[]},"run_id":"run-demo"}}}
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"get_run","arguments":{"run_id":"run-demo"}}}
{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"get_run_logs","arguments":{"run_id":"run-demo","offset":0}}}
```

`run_pipeline` 立即返回 `run_id`；客户端按需轮询 `get_run` 直至终态，再读取日志；取消运行调用 `cancel_run` 并轮询 `get_run` 至 `Cancelled`。

## 6. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 7. 文档

- MCP 接入文档：[docs/mcp.md](../../../docs/mcp.md)
- 契约：[contracts/mcp.md](contracts/mcp.md)
- 质量报告：`docs/quality/sprint-0.1.8.md`
- 规格包：`specs/008-sprint-0.1.8-mcp-server/`
