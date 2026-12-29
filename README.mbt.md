# walkzzz/opforge

opforge 是一个使用 MoonBit 全栈开发的通用异构数据处理算子库与智能编排平台（`0.7.x` 迭代中）。

当前版本（`0.7.2`）：交付 **知识库导出与导入**——新增可移植知识文档包（`KnowledgeExportBundle`、`KNOWLEDGE_BUNDLE_VERSION="1.0"`、`KnowledgeImportRequest`/`KnowledgeImportResult`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS=100`、`GET /api/v1/knowledge/export[?tag=]`、`POST /api/v1/knowledge/import`、MCP `knowledge_export`/`knowledge_import`、CLI `knowledge export [--tag]`/`knowledge import --file [--overwrite]`）。导包按 id 升序并支持标签精确过滤；导入先做整包校验（版本、计数、1..100 篇、id 唯一合法、schema/title/source/tags/content/chunk_count/时间戳），任一失败整包拒绝且不写入；单次数据目录锁内按包内顺序处理，默认跳过已有 id，`overwrite=true` 原子覆盖。旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条/批量删除与统计、`SCHEMA_VERSION="1.0"` 保持兼容；`export`、`import` 为知识路由保留字；MCP 工具面扩展至 21 个（9 个平台工具 + 11 个知识工具 + `suggest_pipeline`），e2e 校验导出→导入、标签过滤、跳过/覆盖、非法包零写入及 HTTP/MCP/CLI 一致（详见 [docs/agent.md](docs/agent.md) 与 [docs/mcp.md](docs/mcp.md)）。

0.5.0：在 0.4.0 已补齐远程任务租约、显式续租、超时回收重排/失败与取消终态的基础上，**新增生成算子输出名可配置（`OpGenRequest` / `GeneratedOperator` 的 `output_name`，缺省仍为 `output.txt`）并支持两个生成算子按不同输出名直接串联**（旧请求、默认脚本与既有流水线保持兼容，见 [docs/operator-generation.md](docs/operator-generation.md)）。0.3.x 已延续 0.2.x 的安全与一致性底座——0.3.1 完成算子注册表跨进程 RMW 一致性，0.3.2 补齐 IO 故障夹具并去除静默 JSON 降级，0.3.3 引入模板驱动算子自动生成，0.3.4 增加只读组合子挖掘，0.3.5 新增远程 Worker 协议骨架（`remote-tasks.json` 任务队列与 HTTP 领取/完成/失败端点、`examples/remote_worker/loopback_worker.py` 本地回环参考实现）；0.4.0 在协议骨架上补齐任务租约、显式续租、超时回收重排/失败与取消终态 `Cancelled`（旧 0.3.5 快照兼容，鉴权/TLS/多租户/真实远程调度仍明确推迟，见 [docs/remote-worker-protocol.md](docs/remote-worker-protocol.md)）。在 0.1.x 稳定版（安全、可观测性、兼容性、性能基线）基础上，0.2.1 引入 DAG 并行调度（`ExecutionPlan.parallel_groups` 拓扑分层 + 引擎按层并行，`max_parallel_steps` 可配，缺省串行零回归）；0.2.2 引入 Worker 注册与健康检查（`WorkerDescriptor` 模型、`workers.json` 生命周期存储、心跳/读时派生健康/超时摘除、运行准入路由 `worker_id`，准入与执行分离），API/CLI/MCP 三形态接入；0.2.3 定义外部算子适配协议（`Process` 进程边界契约形式化 + Python 参考包装器，注册→校验→并行运行端到端，见 [docs/external-adapter.md](docs/external-adapter.md)）。子进程 direct argv/无 shell、程序路径与参数 NUL/`..` 校验、cwd 词法规范化、`OPFORGE_ALLOWED_PROGRAMS` 白名单；HTTP 请求超时（`OPFORGE_REQUEST_TIMEOUT_MS`）、并发上限（`OPFORGE_MAX_CONCURRENCY`）与内部错误脱敏；统一 JSON 深度/大小限制（1 MiB / 64 层）；结构化 JSON 日志（stderr、`OPFORGE_LOG_LEVEL`、请求/运行 id 与错误码）；持久化数据 `schema_version` 严格校验与损坏备份；性能基线工具 `tools/perf`；`make e2e` 覆盖成功/校验失败/执行失败/超时/取消/并行/Worker/外部 Python 算子/MCP/远程 Worker 回环。安全审计见 [docs/security.md](docs/security.md)，性能基线见 [docs/performance.md](docs/performance.md)，已知限制见 [docs/known-issues.md](docs/known-issues.md)，MCP 接入见 [docs/mcp.md](docs/mcp.md)，Web 手测见 [docs/web-manual-test.md](docs/web-manual-test.md)，全接口见 [docs/api.md](docs/api.md)，执行模型见 [docs/execution.md](docs/execution.md)，Worker 生命周期见 [docs/workers.md](docs/workers.md)，DSL 见 [docs/pipeline-dsl.md](docs/pipeline-dsl.md)，算子接口见 [docs/api-operators.md](docs/api-operators.md)，组合子挖掘见 [docs/composition-mining.md](docs/composition-mining.md)。

## 快速开始

```bash
# 检查与测试（全 target）
moon check --deny-warn --target all
moon test --deny-warn --target all

# 构建前端并启动后端
moon build frontend --target js
moon run backend --target native

# 浏览器打开 http://127.0.0.1:8080/
# 健康检查：http://127.0.0.1:8080/api/v1/health
# 算子列表（首次启动含内置种子）：http://127.0.0.1:8080/api/v1/operators
# 流水线校验/计划：POST /api/v1/pipelines/validate、/api/v1/pipelines/plan
# 运行流水线：POST /api/v1/runs（外部输入放 data/inputs/，日志 GET /api/v1/runs/{id}/logs）

# CLI 版本与帮助
moon run cmd/main --target native -- version
moon run cmd/main --target native -- --help

# CLI 快速开始（默认 server http://127.0.0.1:8080，可用 --server 或 OPFORGE_SERVER 覆盖）
moon run cmd/main --target native -- operator list --json
moon run cmd/main --target native -- operator register --file examples/operators/text_length.json
moon run cmd/main --target native -- pipeline validate --file examples/pipelines/count_text.json
moon run cmd/main --target native -- pipeline save --file examples/pipelines/count_text.json
# 准备外部输入后再运行：data/inputs/raw_text
moon run cmd/main --target native -- run start --pipeline-id pipeline-count-text --run-id demo-run --json
# 并行运行（0.2.1）：同一并行分组内最多 2 个独立步骤并发，缺省串行
moon run cmd/main --target native -- run start --pipeline-id pipeline-count-text --max-parallel-steps 2 --json
# Worker 生命周期（0.2.2）：注册/心跳/准入运行/摘除，详见 docs/workers.md
moon run cmd/main --target native -- worker register --file examples/workers/local.json
moon run cmd/main --target native -- worker list --json
moon run cmd/main --target native -- worker heartbeat local-1
moon run cmd/main --target native -- run start --pipeline-id pipeline-count-text --worker-id local-1 --json
moon run cmd/main --target native -- worker remove local-1
# 远程 Worker 协议（0.4.0）：回环参考 Worker（注册/心跳/领取/echo 回报；支持租约、续租、回收与取消；无鉴权/TLS，仅受信回环），详见 docs/remote-worker-protocol.md
python examples/remote_worker/loopback_worker.py --server http://127.0.0.1:8080 --worker-id loopback-1 --once
# 外部 Python 算子（0.2.3）：脚本路径替换为绝对路径后注册，菱形流水线并行运行，详见 docs/external-adapter.md
moon run cmd/main --target native -- operator register --file examples/operators/python_word_count.json
moon run cmd/main --target native -- run start --pipeline-id pipeline-python-parallel --max-parallel-steps 2 --json
moon run cmd/main --target native -- run get demo-run
moon run cmd/main --target native -- run logs demo-run --offset 0
moon run cmd/main --target native -- run cancel demo-run

# MCP 服务端（JSON-RPC 2.0 over stdio；与后端/CLI 共用数据目录；0.6.0 起含知识库/RAG 工具，0.6.1 起含 Resources/Prompts）
moon build mcp --target native
moon run mcp --target native -- --version
moon run mcp --target native -- --data-dir data
# 客户端配置与工具说明见 docs/mcp.md；Agent Skill/Rules/知识库见 docs/agent.md、skills/opforge/、knowledge/

# 端到端脚本（自启停后端、临时数据目录与随机端口）
sh scripts/e2e.sh

# Web 控制台：构建前端并启动后端后打开 http://127.0.0.1:8080/
moon build frontend --target js
moon run backend --target native
# 手测清单：docs/web-manual-test.md
```

也可以使用 Makefile：

```bash
make verify          # check + test
make test-fast       # check + native tests（快速内环）
make coverage        # 覆盖率观测
make complexity      # 圈复杂度门禁（单函数 ≤ 15）
make mutation        # 变异测试（默认 native 路径，前 20 个变异体）
make gate            # verify + coverage + complexity
make build-frontend
make run-backend
make dev             # build frontend + run backend
make e2e             # build frontend + verify + complexity + scripts/e2e.sh
```

质量与性能工具可以独立运行：

```bash
moon run tools/quality --target native -- complexity --max 15
moon run tools/quality --target native -- mutation --list
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
moon run tools/perf --target native      # 性能基线 JSON（详见 docs/performance.md）
```

## 本地终端脚本

Windows（在项目根目录 PowerShell 或 cmd 执行）：

```powershell
.\scripts\quality.cmd complexity
.\scripts\quality.cmd mutation
.\scripts\quality.cmd mutation --list
.\scripts\quality.cmd coverage
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd gate
.\scripts\quality.cmd all
```

也可以直接运行 PowerShell 脚本（如执行策略受限，使用 `.cmd` 包装即可）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\quality.ps1 complexity
```

Linux / macOS / Git Bash：

```bash
sh scripts/quality.sh complexity
sh scripts/quality.sh mutation
sh scripts/quality.sh mutation --list
sh scripts/quality.sh coverage
sh scripts/quality.sh test-fast
sh scripts/quality.sh gate
sh scripts/quality.sh all
```

常用参数：

- `--max 15` / `-MaxComplexity 15`：圈复杂度阈值
- `--max-mutants 20` / `-MaxMutants 20`：变异测试抽样数量
- `--min-score 80` / `-MinScore 80`：变异测试最低得分
- `--list` / `-ListMutants`：仅列出变异候选
- `--detailed` / `-DetailedCoverage`：覆盖率输出逐行明细（默认 summary）

## 推送提交与标签

Windows 本地终端（项目根目录）：

```powershell
.\scripts\push.cmd --dry-run   # 先预览待推送提交、标签和 git push --dry-run 结果
.\scripts\push.cmd             # 一次性推送 main 与全部标签（git push origin main --tags）
```

Linux / macOS / Git Bash：

```bash
sh scripts/push.sh --dry-run
sh scripts/push.sh
```

脚本会校验当前分支/远端/工作区，`git fetch` 并检查是否落后远端；落后时会提示先 `git pull --rebase`，不会强推。可用 `--allow-dirty`（需谨慎）、`--remote <name>`、`--branch <name>` 调整行为。

环境变量：

- `OPFORGE_ADDR`：后端监听地址，默认 `127.0.0.1:8080`，示例 `OPFORGE_ADDR=127.0.0.1:9090`。
- `OPFORGE_DATA_DIR`：算子注册表数据目录，默认 `data`（数据文件 `data/operators.json`）。
- `OPFORGE_NO_SEED`：设为 `1`/`true` 时禁止首次空库写入 `examples/operators/` 种子算子。
- `OPFORGE_MAX_BODY_BYTES`：请求体大小上限（UTF-8 字节），默认 `1048576`；非法值回退默认。
- `OPFORGE_REQUEST_TIMEOUT_MS`：HTTP 请求超时（毫秒，正整数），默认 `30000`；非法/非正回退默认。
- `OPFORGE_MAX_CONCURRENCY`：HTTP 并发请求上限（正整数），默认 `64`；非法/非正回退默认。
- `OPFORGE_ALLOWED_PROGRAMS`：进程算子程序白名单（逗号分隔 basename，大小写不敏感并容忍 `.exe`）；空/未设置不限制，仅阻止 shell 与非法路径。
- `OPFORGE_LOG_LEVEL`：结构化日志最低级别（stderr JSON 行），`debug`/`info`/`warn`/`warning`/`error`，大小写不敏感；默认 `info`，非法值回退 `info`。
- `OPFORGE_SERVER`：CLI 默认服务端地址，默认 `http://127.0.0.1:8080`；`--server` 优先。

详细命令见 [quickstart](specs/001-sprint-0.1.1-fullstack-skeleton/quickstart.md)。

## 目录结构

| 目录 | 说明 |
| --- | --- |
| `shared/` | 共享领域模型、协议与版本常量（target 无关） |
| `core/` | 核心业务逻辑：算子注册表、流水线校验与执行计划、运行状态机（纯逻辑，存储接口可注入） |
| `runtime/` | native 运行时适配：注册表/运行记录/日志持久化、内置与子进程执行器、超时/取消/重试 |
| `backend/` | native HTTP API 与静态资源服务 |
| `console/` | target 无关 Web 控制台状态机与效应模型（可单测） |
| `frontend/` | JS Rabbita Web 界面（视图与 HTTP 映射） |
| `cmd/main/` | 命令行工具 |
| `mcp/` | native MCP 服务端（stdio JSON-RPC 2.0 与工具） |
| `tools/quality/` | 质量工具：圈复杂度统计与变异测试 |
| `tools/perf/` | 性能基线工具：注册表/规划/并发运行/日志吞吐 |
| `docs/adr/` | 关键架构决策记录（JSON 限制、结构化日志、schema_version 策略） |
| `specs/` | SDD 规格包（spec / plan / tasks / contracts） |
| `sprints/` | 各 Sprint 迭代计划 |
| `docs/` | 架构、安全、性能、已知问题、开发流程、测试系统与质量报告 |

## 开发流程与计划

- 迭代路线图：[roadmap.md](roadmap.md)（0.1.x）· [roadmap-0.2.md](roadmap-0.2.md) · [roadmap-0.3.md](roadmap-0.3.md) · [roadmap-0.4.md](roadmap-0.4.md) · [roadmap-0.5.md](roadmap-0.5.md) · [roadmap-0.6.md](roadmap-0.6.md) · [roadmap-0.7.md](roadmap-0.7.md)
- SDD 开发流程：[docs/sdd.md](docs/sdd.md)
- 各版本设计过程概要（0.1.0–0.7.2）：[docs/design-process-overview.md](docs/design-process-overview.md)
- 共享协议文档：[docs/protocol.md](docs/protocol.md)
- 完整 REST API 文档：[docs/api.md](docs/api.md)
- 算子 API 文档：[docs/api-operators.md](docs/api-operators.md)
- 流水线 DSL 与校验规则：[docs/pipeline-dsl.md](docs/pipeline-dsl.md)
- 执行模型与子进程契约：[docs/execution.md](docs/execution.md)
- Worker 生命周期：[docs/workers.md](docs/workers.md)
- 远程 Worker 协议（0.4.0 租约/回收/取消）：[docs/remote-worker-protocol.md](docs/remote-worker-protocol.md)
- 外部算子适配协议：[docs/external-adapter.md](docs/external-adapter.md)
- 算子自动生成（0.3.3 起，0.5.0 输出名可配置）：[docs/operator-generation.md](docs/operator-generation.md)
- MCP 服务端接入文档：[docs/mcp.md](docs/mcp.md)
- Agent 能力交付（MCP + Skills + Rules + 知识库/RAG + Resources/Prompts + 工作流建议 + grounded answer/混合检索 + 知识库批量治理/统计 + 知识库导出/导入，0.7.2）：[docs/agent.md](docs/agent.md)
- Web 控制台手测清单：[docs/web-manual-test.md](docs/web-manual-test.md)
- 测试系统规范：[docs/testing-system.md](docs/testing-system.md)
- 架构说明：[docs/architecture.md](docs/architecture.md)
- 安全审计清单：[docs/security.md](docs/security.md)
- 性能基线：[docs/performance.md](docs/performance.md)
- 已知问题与限制：[docs/known-issues.md](docs/known-issues.md)
- 架构决策记录：[docs/adr/](docs/adr/)
- 当前迭代规格：[specs/029-sprint-0.7.2-knowledge-export-import/spec.md](specs/029-sprint-0.7.2-knowledge-export-import/spec.md)
- 当前质量报告：[docs/quality/sprint-0.7.2.md](docs/quality/sprint-0.7.2.md)
- 变更记录：[CHANGELOG.md](CHANGELOG.md)

## 版本与质量门禁

- 版本节奏：每个 Sprint 对应一个 `0.N.x` 版本（0.1.x → 0.2.x → 0.7.x；见 [roadmap.md](roadmap.md)、[roadmap-0.7.md](roadmap-0.7.md) 与 [设计过程概要](docs/design-process-overview.md)）
- 合并/发布门禁：`moon check --deny-warn --target all`、`moon test --deny-warn --target all`、`moon fmt` 无差异
- 质量度量：`moon coverage analyze`、`tools/quality complexity`（单函数 ≤ 15）、`tools/quality mutation`；每 Sprint 产出质量报告