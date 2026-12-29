# opforge 架构说明（0.1.x–0.6.x）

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
| `shared/` | 无关 | 共享领域模型、协议、错误码、版本常量、知识/RAG 纯函数（见 [protocol.md](protocol.md)） |
| `core/` | 无关 | 纯业务逻辑（注册表、校验、规划、状态机），不做 IO |
| `runtime/` | `native` | 文件持久化、知识库存储、子进程 Worker 等副作用适配 |
| `backend/` | `native` | HTTP API 与静态资源托管 |
| `console/` | 无关 | Web 控制台纯状态机/效应模型与路径构建（可 native/wasm 单测） |
| `frontend/` | `js` | Rabbita Web 控制台视图与 HTTP 效应映射 |
| `cmd/main/` | `native` | `opforge` CLI |
| `mcp/` | `native` | MCP 服务端（Sprint 8 加入；0.6.0 增补知识库/RAG 工具，0.6.1 增补 Resources/Prompts，0.6.2 增补 `suggest_pipeline`，0.6.3 增补 `knowledge_answer`/`knowledge_hybrid_search`，0.7.0 增补 `knowledge_list` 分页/标签过滤与 `knowledge_delete`，0.7.1 增补 `knowledge_batch_delete` 与 `knowledge_stats`，0.7.2 增补 `knowledge_export` 与 `knowledge_import`，0.7.3 增补 `knowledge_purge`） |
| `shared/workflow.mbt` / `runtime/workflow.mbt` | `shared` / `native` | 目标驱动流水线建议纯函数与运行时编排（0.6.2；REST/MCP/CLI 共用） |
| `shared/model.mbt` / `runtime/knowledge_model.mbt` | `shared` / `native` | Grounded answer/混合检索纯函数与可选 LLM 适配运行时（0.6.3；REST/MCP/CLI 共用） |
| `shared/knowledge.mbt` / `runtime/knowledge_store.mbt` | `shared` / `native` | 知识文档模型、分页/标签过滤、批量删除校验与统计汇总纯函数，锁内持久化单条/批量删除、统计与检索（0.7.0 增补生命周期治理；0.7.1 增补批量治理与统计；0.7.2 增补导出包纯函数、锁内导入与校验；0.7.3 增补清理校验与预览/确认结果模型、损坏计数扫描与锁内按标签/全量清理） |
| `skills/opforge/` | — | Agent Skill、Rules 与 MCP 配置示例（0.6.0；0.6.1 作为 Prompts 源） |
| `knowledge/` | — | 随包交付的 OpForge 知识库 Markdown 语料（0.6.0；0.6.1 作为 MCP Resources 源） |
| `tools/quality/` | `native` | 质量工具：圈复杂度检查与变异测试（`moon run tools/quality --target native -- ...`） |
| `tools/perf/` | `native` | 性能基线工具：注册表 list/query、100 步计划、4 并发运行、日志追加吞吐（Sprint 9 加入） |
| `docs/adr/` | — | 关键架构决策记录（JSON 限制、结构化日志、schema_version 策略等） |
| `specs/` | — | SDD 规格包（spec / plan / tasks / contracts） |
| `sprints/` | — | 各 Sprint 迭代计划 |
| `docs/` | — | 架构、协议、安全、性能、已知问题、SDD 流程、测试系统（`testing-system.md`）、质量报告（`quality/`） |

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

后端默认监听 `127.0.0.1:8080`，可通过环境变量 `OPFORGE_ADDR` 覆盖（格式 `ip:port`）。算子注册表数据目录默认 `data`，可通过 `OPFORGE_DATA_DIR` 覆盖；首次空库启动默认写入 `examples/operators/` 种子，设置 `OPFORGE_NO_SEED=1` 可关闭。请求体默认上限 1 MiB，可通过 `OPFORGE_MAX_BODY_BYTES` 覆盖。请求超时默认 30000ms（`OPFORGE_REQUEST_TIMEOUT_MS`），并发上限默认 64（`OPFORGE_MAX_CONCURRENCY`）。CLI 默认服务地址为 `http://127.0.0.1:8080`，可通过 `--server` 或 `OPFORGE_SERVER` 覆盖。接口说明见 [api.md](api.md)。

### 5.1 加固与可观测性（v0.1.9）

- **子进程**：direct argv 无 shell；程序空/NUL/`..` 与参数 NUL 拒绝；cwd 词法规范化后必须位于数据目录内；`OPFORGE_ALLOWED_PROGRAMS` 可按 basename 配置程序白名单（不匹配 `PROCESS_PROGRAM_FORBIDDEN`）。
- **HTTP 入口**：请求体 1 MiB 上限（413）、`OPFORGE_REQUEST_TIMEOUT_MS` 超时（`TIMEOUT`）、`OPFORGE_MAX_CONCURRENCY` 异步信号量排队；`InternalError` 响应体脱敏为 `internal server error`。
- **JSON 限制**：`shared/json_limits.mbt` 预扫描大小（默认 1 MiB）与深度（默认 64 层），应用于后端请求解析、runtime 数据文件加载与 MCP 协议行；字符串/转义中的括号不误判。
- **结构化日志**：`shared/log.mbt` 输出 stderr 单行 JSON（`ts`/`level`/`component`/`message`，可选 `request_id`/`run_id`/`error_code`）；`OPFORGE_LOG_LEVEL` 可配置级别；runtime/backend/mcp 关键操作均记录，MCP stdout 仍仅协议 JSON。
- **数据兼容**：`operators.json`/run/pipeline 加载校验 `schema_version == "1.0"`；不匹配明确拒绝，算子快照损坏/不兼容备份 `.corrupt` 后空库继续。
- 审计清单见 [security.md](security.md)，性能基线见 [performance.md](performance.md)，已知限制见 [known-issues.md](known-issues.md)，决策记录见 `docs/adr/`。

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

测试系统与度量规范见 [testing-system.md](testing-system.md)，当前质量报告见 [quality/sprint-0.7.3.md](quality/sprint-0.7.3.md)。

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

- 当前：Sprint 30 / `v0.7.3` 知识库按标签清理与清空（[规格](../specs/030-sprint-0.7.3-knowledge-purge/spec.md)，[Agent 能力](agent.md)，[MCP](mcp.md)，[已知问题](known-issues.md)）。
- 0.1.x 已落地：四种形态（API/CLI/Web/MCP）主流程、子进程/路径/白名单安全策略、HTTP 超时/并发/内部错误脱敏、JSON 大小/深度限制、stderr 结构化 JSON 日志、持久化 `schema_version` 严格校验与 `.corrupt` 备份、性能基线工具 `tools/perf`。
- 0.2.x 已落地：并行调度（确定性分层 + 层同步批并发）、Worker 生命周期与准入、外部算子适配协议、cΔ 变更覆盖率门禁与故障注入回归、跨进程数据目录锁与 migration 框架。
- 0.3.x 已落地：算子注册表锁内 RMW 一致性、IO 故障夹具与去静默 JSON 降级、模板驱动算子自动生成、只读组合子挖掘、本地回环远程 Worker 协议骨架。
- 0.4.x 已落地：远程任务租约与显式续租、过期回收重排/耗尽失败、取消终态 `Cancelled`（0.3.5 快照兼容）。
- 0.5.x 已落地：模板生成算子可选 `output_name`（缺省 `output.txt`，严格文件名校验），两个生成算子可按不同输出名直接串联，旧请求/旧脚本/旧流水线兼容。
- 0.6.x 已落地：0.6.0 Agent 知识库与本地 RAG 检索（`knowledge/<id>.json`）、MCP 四个知识工具（9→13）、`skills/opforge/` Skill/Rules/MCP 配置与 `knowledge/` 随包语料；0.6.1 MCP Resources（持久化/随包知识）与 Prompts（Skill/Rules），`initialize` 声明三类能力；0.6.2 目标驱动流水线草案建议（`shared/workflow.mbt`、`runtime/workflow.mbt`、REST/MCP/CLI 共用）与知识库 REST/CLI 管理入口；0.6.3 grounded answer 与可选 OpenAI-compatible 适配层（显式配置才启用）、确定性本地 hashed embedding 混合检索（REST/MCP/CLI 共用，无外部密钥时纯本地行为不变）。
- 0.7.x 已落地：0.7.0 知识库生命周期治理——`knowledge_list` 可选分页/标签过滤（`GET /api/v1/knowledge/page`、CLI `knowledge list --page/--page-size/--tag`）、`knowledge_delete` / `DELETE /api/v1/knowledge/{id}` / CLI `knowledge delete` 锁内删除，删除后与检索/回答引用/Resources 一致清理；工具面 16→17，旧数组行为与 `SCHEMA_VERSION="1.0"` 不变。0.7.1 知识库批量治理与统计——`POST /api/v1/knowledge/batch-delete` / MCP `knowledge_batch_delete` / CLI `knowledge batch-delete --ids`（1..100 唯一 id，单次锁内按序删除，部分缺失返回 `missing_ids`），`GET /api/v1/knowledge/stats` / MCP `knowledge_stats` / CLI `knowledge stats`（文档/分块/去重标签统计，tag 升序）；工具面 17→19，`stats`/`batch-delete` 为路由保留字。0.7.2 知识库导出与导入——`GET /api/v1/knowledge/export[?tag=]` / `POST /api/v1/knowledge/import`、MCP `knowledge_export` / `knowledge_import`、CLI `knowledge export [--tag]` / `knowledge import --file [--overwrite]`，可移植文档包整包校验（1..100 篇、id 唯一、文档字段与 chunk_count 一致）、单次锁内按序跳过/覆盖原子导入，非法整包零写入；工具面 19→21，`export`/`import` 为路由保留字。0.7.3 知识库按标签清理与清空——`POST /api/v1/knowledge/purge` / MCP `knowledge_purge` / CLI `knowledge purge [--tag] [--dry-run] [--confirm]`，`dry_run=true` 只预览命中 id、不删文件不加锁，实际删除必须 `confirm=true`，按 tag 精确过滤或清空全部可读文档，损坏 `.json` 跳过并计入 `skipped_corrupt_count` 且保留，实际清理在单次数据目录锁内执行；工具面 21→22，`purge` 为路由保留字。
- 各版本设计过程与取舍见[设计过程概要](design-process-overview.md)；后续候选（向量索引/外部 Embedding、知识清空/按标签批删、远程 Worker 鉴权/TLS 等）见 [roadmap-0.7.md](../roadmap-0.7.md)、[roadmap-0.6.md](../roadmap-0.6.md)、[roadmap-0.5.md](../roadmap-0.5.md)、[roadmap-0.4.md](../roadmap-0.4.md) 与 [known-issues.md](known-issues.md)。
