# Quickstart（Sprint 9）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.9`

## 1. 基础门禁

```bash
moon fmt
moon check --deny-warn --target all
moon test --deny-warn --target native
moon test --deny-warn --target wasm
moon test --deny-warn --target wasm-gc
moon build frontend --target js
moon build mcp --target native
```

## 2. 质量与基线

```bash
moon coverage analyze -- -f summary
moon run tools/quality --target native -- complexity --max 15
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
moon run tools/perf --target native
```

## 3. 运行与端到端

```bash
# 本地/Git Bash/Linux/macOS（自启停后端、临时数据目录与随机端口）
sh scripts/e2e.sh

# 或通过 Makefile（构建前端 + verify + complexity + e2e）
make e2e
```

覆盖场景：成功运行与日志、取消、无效流水线校验失败、进程执行失败、运行超时、CLI 参数/404/连接错误、MCP 握手/工具/无效流水线校验。

## 4. 环境变量示例

```bash
# 结构化日志级别（stderr JSON 行）
OPFORGE_LOG_LEVEL=debug moon run backend --target native

# 请求超时与并发
OPFORGE_REQUEST_TIMEOUT_MS=5000 OPFORGE_MAX_CONCURRENCY=16 moon run backend --target native

# 进程程序白名单（逗号分隔，按 basename 匹配）
OPFORGE_ALLOWED_PROGRAMS=git,/bin/sleep moon run backend --target native
```

## 5. 安全/兼容快速验证

```bash
# 数据文件 schema 不匹配或深嵌套 JSON 应被拒绝（详见 tests）
moon test --deny-warn --target native runtime/operator_store_wbtest.mbt runtime/run_store_wbtest.mbt
# 进程策略与白名单
moon test --deny-warn --target native runtime/process_worker_wbtest.mbt
# 日志格式与 JSON 限制
moon test --deny-warn --target wasm shared/log_test.mbt
```
