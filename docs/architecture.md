# opforge 架构说明（0.1.x）

本文档描述当前工程的目录职责、target 划分、依赖方向与运行方式。规格与决策依据见 `specs/`，完整开发流程见 [sdd.md](sdd.md)。

## 1. 总览

opforge 使用**单个 MoonBit 模块**（`walkzzz/opforge`）同时构建：

- `native` 后端服务、CLI 与后续 MCP 服务
- `js` 前端页面
- target 无关的共享契约与核心逻辑

前后端共享同一份领域类型与 JSON 编解码逻辑，避免协议漂移。

## 2. 目录与职责

| 路径 | target | 职责 |
| --- | --- | --- |
| `shared/` | 无关 | 共享领域模型、协议、错误码、版本常量（见 [protocol.md](protocol.md)） |
| `core/` | 无关 | 纯业务逻辑（注册表、校验、规划、状态机），不做 IO |
| `runtime/` | `native` | 文件持久化、子进程 Worker 等副作用适配 |
| `backend/` | `native` | HTTP API 与静态资源托管 |
| `console/` | 无关 | Web 控制台纯状态机/效应模型与路径构建（可 native/wasm 单测） |
| `frontend/` | `js` | Rabbita Web 控制台视图与 HTTP 效应映射 |
| `cmd/main/` | `native` | `opforge` CLI |
| `mcp/` | `native` | MCP 服务端（Sprint 8 加入） |
| `tools/quality/` | `native` | 质量工具：圈复杂度检查与变异测试（`moon run tools/quality --target native -- ...`） |
| `specs/` | — | SDD 规格包（spec / plan / tasks / contracts） |
| `sprints/` | — | 各 Sprint 迭代计划 |
| `docs/` | — | 架构、协议、SDD 流程、测试系统（`testing-system.md`）、质量报告（`quality/`） |

## 3. 依赖方向

```text
shared  （target 无关）
  ▲
core    （target 无关，纯逻辑）
  ▲
runtime （native IO/进程适配）
  ▲
backend / cmd/main / mcp （native 可执行入口）

console （target 无关，纯状态机/效应，仅依赖 shared）
  ▲
frontend （js，依赖 shared + console 与 rabbita）
```

约束：

- `shared` 不依赖任何业务包，可在所有 target 使用。
- `core` 不直接做 IO，便于单元测试。
- `console` 只依赖 `shared`，不依赖浏览器/native API，便于在 native/wasm 单测。
- `frontend` 只依赖 `shared`、`console` 与浏览器生态，不依赖 native 包。
- 共享类型与错误结构只定义在 `shared`。

## 4. Target 配置

`moon.mod`：

- `preferred_target = "native"`
- `supported_targets = "+wasm+wasm-gc+js+native"`

各包：

- `frontend`：`supported_targets = "js"`，通过 `pkgtype(kind: "executable")` 构建 JS bundle
- `backend`、`cmd/main`、`runtime`：`supported_targets = "native"`
- `shared`、`core`、`console`：不限制 target

`backend/moon.pkg` 需启用实验包选项以使用 `moonbitlang/core/async/http`：

```text
options("allow-experimental-packages": true)
```

## 5. 请求链路（0.1.3）

```text
浏览器
  GET /              -> backend 读取 backend/index.html
  GET /frontend.js   -> backend 读取前端 JS 构建产物
  GET /api/v1/health -> backend 使用 shared.HealthResponse 生成 JSON
前端 JS（Rabbita）
  fetch /api/v1/health -> 解析 shared.HealthResponse -> 渲染状态/版本
算子 API（v0.1.3）
  /api/v1/operators[/{id}[/versions/{ver}[/activate|deprecate]]]
    -> backend router 纯路由解析与 query 解析
    -> core 注册表服务（OperatorStore trait 泛型注入）
    -> runtime FileOperatorStore（data/operators.json 原子持久化）
    -> 统一 ApiResponse[T] 响应与错误码到 HTTP 状态映射
流水线 API（v0.1.4）
  POST /api/v1/pipelines/validate|plan
    -> backend 解码 PipelineDefinition
    -> core 校验器（算子解析/参数默认值/DAG/数据契约/能力）与稳定拓扑计划
    -> 统一 ApiResponse[T]（校验报告/执行计划）
运行 API（v0.1.5）
  POST /api/v1/runs, GET /api/v1/runs[/{id}[/logs]], POST .../cancel
    -> core 运行状态机（Pending/Running/Succeeded/Failed/Cancelled）
    -> runtime 顺序执行器（内置 text.length / 无 shell 子进程 Worker）
    -> runtime 持久化（runs/<id>/run.json、logs/<step>.log、steps/<step>/{input,output}）
    -> 超时/取消/重试与增量日志 LogChunk
完整 API 与 CLI（v0.1.6）
  POST/GET /api/v1/pipelines, GET/PUT/DELETE /api/v1/pipelines/{id}
    -> backend 解码/请求体限制/Content-Type/统一错误映射（413/415/405/422/400）
    -> core build_execution_plan 保存前校验
    -> runtime save_pipeline/list_pipelines/delete_pipeline（pipelines/<id>.json）
  GET /api/v1/runs?status=&pipeline_id=&page=&page_size= 与 .../steps/{step}/logs
    -> runtime list_run_records 过滤分页 / read_step_logs
  CLI（cmd/main，argparse）
    -> 全局 --server/--json/OPFORGE_SERVER；pipeline save 409 自动 PUT
    -> 人类可读摘要或原样 JSON；退出码 0/1/2/3；连接失败明确提示
Web 控制台（v0.1.7）
  GET / -> backend/index.html（内联响应式 CSS）+ GET /frontend.js（Rabbita bundle）
    -> console 纯状态机 update(model, msg) -> { model, effects }
    -> frontend Effect -> @rhttp 请求（ApiResponse[T] 解码）/ @rabbita.delay 轮询
    -> 算子目录/详情与激活废弃、流水线 JSON 编辑/校验/保存（409 PUT）/运行
    -> 运行列表过滤分页、运行详情步骤/错误、增量日志（offset 去重/暂停/复制）、取消
MCP 服务端（v0.1.8）
  opforge-mcp --data-dir data（或 OPFORGE_DATA_DIR）
    -> @stdio 逐行 JSON-RPC 2.0（initialize/notifications/ping/tools/list/tools/call）
    -> 协议层解析/错误码/版本协商/工具定义与 ParamSpec JSON Schema
    -> 工具层复用 core/runtime：list_operators/get_operator/validate_pipeline
    -> run_pipeline 提交 Pending RunRecord 后后台异步执行并立即返回 run_id
    -> get_run/get_run_logs/cancel_run 轮询、日志增量与取消；stdout 仅协议 JSON
```

静态资源路径常量集中在 `backend/router.mbt`：

- `INDEX_HTML_PATH = "backend/index.html"`
- `FRONTEND_JS_PATH = "_build/js/debug/build/frontend/frontend.js"`

后端默认监听 `127.0.0.1:8080`，可通过环境变量 `OPFORGE_ADDR` 覆盖（格式 `ip:port`）。算子注册表数据目录默认 `data`，可通过 `OPFORGE_DATA_DIR` 覆盖；首次空库启动默认写入 `examples/operators/` 种子，设置 `OPFORGE_NO_SEED=1` 可关闭。请求体默认上限 1 MiB，可通过 `OPFORGE_MAX_BODY_BYTES` 覆盖。CLI 默认服务地址为 `http://127.0.0.1:8080`，可通过 `--server` 或 `OPFORGE_SERVER` 覆盖。接口说明见 [api.md](api.md)。

## 6. 常用命令

```bash
make check            # moon check --deny-warn --target all
make test             # moon test --deny-warn --target all
make test-fast        # check + native tests（内环）
make coverage         # moon coverage analyze
make complexity       # 圈复杂度门禁（单函数 ≤ 15）
make mutation         # 变异测试（tools/quality）
make gate             # verify + coverage + complexity
make build-frontend   # moon build frontend --target js
make run-backend      # moon run backend --target native
make dev              # 构建前端并启动后端
make verify           # check + test
```

质量工具：

```bash
moon run tools/quality --target native -- complexity --max 15
moon run tools/quality --target native -- mutation --list
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 60
```

测试系统与度量规范见 [testing-system.md](testing-system.md)，当前质量报告见 [quality/sprint-0.1.8.md](quality/sprint-0.1.8.md)。

CLI：

```bash
moon run cmd/main --target native -- version
moon run cmd/main --target native -- operator list --json
moon run cmd/main --target native -- pipeline validate --file examples/pipelines/count_text.json
moon run cmd/main --target native -- run start --pipeline-id pipeline-count-text --run-id demo-run --json
sh scripts/e2e.sh
```

Web 控制台：

```bash
moon build frontend --target js
moon run backend --target native
# 打开 http://127.0.0.1:8080/ ；手测清单见 docs/web-manual-test.md
```

MCP 服务端：

```bash
moon build mcp --target native
moon run mcp --target native -- --data-dir data
# 客户端配置与 JSON-RPC 示例见 docs/mcp.md
```

## 7. 当前迭代与后续扩展

- 当前：Sprint 8 / v0.1.8 MCP 服务端（[规格](../specs/008-sprint-0.1.8-mcp-server/spec.md)，[接入文档](mcp.md)）
- 已落地：JSON-RPC 2.0 over stdio（initialize/notifications/ping/tools/list/tools/call、错误码/版本协商）；7 工具（算子查询 + ParamSpec JSON Schema、校验、异步运行/轮询/日志/取消）；runtime 提交/执行两段式 API；协议/工具/集成测试与 e2e MCP 流程。
- 后续：Sprint 9 加固与 0.1.x 稳定版。
