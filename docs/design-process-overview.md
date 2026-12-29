# OpForge 各版本设计过程概要（0.1.0–0.7.3）

- 覆盖范围：`v0.1.0` 基线至 `v0.7.3`（Sprint 30）全部已发布版本，共 32 个版本条目。
- 文档目的：把散落在规格包 `plan.md`、Sprint 文档、`CHANGELOG.md` 与质量报告中的设计背景、设计过程、关键取舍和边界收拢到一处，便于追溯「为什么这样设计」以及各版本之间的演进关系。
- 阅读边界：本文是**设计过程概要**，不是完整规格或实现文档；字段、契约、验收细节以对应规格包与正式文档为准。

## 1. 总览

### 1.1 版本索引

| 版本 | Sprint | 主题 | 核心设计命题 | 主要记录 |
| --- | --- | --- | --- | --- |
| `0.1.0` | 基线 | 空模板与路线图 | 用什么架构和流程承载 0.1.x 全栈闭环 | [CHANGELOG](../CHANGELOG.md)、[roadmap.md](../roadmap.md) |
| `0.1.1` | Sprint 1 | 工程地基与全栈骨架 | 单模块多 target，最小健康链路与质量地基 | [plan](../specs/001-sprint-0.1.1-fullstack-skeleton/plan.md) |
| `0.1.2` | Sprint 2 | 共享领域模型与协议 | 冻结跨语言 JSON 协议、统一错误与参数校验 | [plan](../specs/002-sprint-0.1.2-domain-protocol/plan.md) |
| `0.1.3` | Sprint 3 | 算子注册表 | 可注入存储、生命周期、原子快照与损坏恢复 | [plan](../specs/003-sprint-0.1.3-operator-registry/plan.md) |
| `0.1.4` | Sprint 4 | 流水线校验与执行计划 | 一次收集全部问题、稳定拓扑与数据名契约 | [plan](../specs/004-sprint-0.1.4-pipeline-planning/plan.md) |
| `0.1.5` | Sprint 5 | 执行引擎 MVP 与 Worker 适配 | 纯状态机、无 shell 子进程与运行持久化 | [plan](../specs/005-sprint-0.1.5-execution-engine/plan.md) |
| `0.1.6` | Sprint 6 | 完整 REST API 与 CLI | 统一 HTTP 边界、流水线 CRUD 与 CLI 分层 | [plan](../specs/006-sprint-0.1.6-api-cli/plan.md) |
| `0.1.7` | Sprint 7 | Rabbita Web 控制台 | 纯状态机 `console` 与 Effect 驱动的界面 | [plan](../specs/007-sprint-0.1.7-web-console/plan.md) |
| `0.1.8` | Sprint 8 | MCP 服务端 | 协议/执行分层、两段式运行与干净 stdio | [plan](../specs/008-sprint-0.1.8-mcp-server/plan.md) |
| `0.1.9` | Sprint 9 | 加固与 0.1.x 稳定版 | 入口级安全、可观测性、严格 schema 与基线 | [plan](../specs/009-sprint-0.1.9-hardening/plan.md) |
| `0.1.10` | 加固 | 稳定性与覆盖率加固 | 补前端测试、覆盖率门禁与工程卫生 | [CHANGELOG](../CHANGELOG.md)、[质量加固报告](quality/enhancement-2026-12-23.md) |
| `0.2.1` | Sprint 10 | 并行调度 MVP | 确定性分层 + 层同步批并发 + 单写者 | [plan](../specs/010-sprint-0.2.1-parallel-scheduling/plan.md) |
| `0.2.2` | Sprint 11 | Worker 注册与健康检查 | 读时派生健康、准入与执行分离 | [plan](../specs/011-sprint-0.2.2-worker-lifecycle/plan.md) |
| `0.2.3` | Sprint 12 | 外部算子适配协议 | 形式化既有 Process 契约而非新增机制 | [plan](../specs/012-sprint-0.2.3-external-adapter/plan.md) |
| `0.2.4` | Sprint 13 | 测试系统全面加固 | cΔ 门禁、故障注入回归与变异纪律 | [plan](../specs/013-sprint-0.2.4-hardening/plan.md) |
| `0.2.5` | Sprint 14 | C2 数据目录锁与迁移框架 | OS 建议锁 + BFS 迁移链 + 终态校验 | [plan](../specs/014-sprint-0.2.5-c2-lock-migration/plan.md) |
| `0.2.6` | Sprint 15 | cΔ 盲区修复与 0.2.x 收官 | 未跟踪产品文件可见化与收官台账 | [plan](../specs/015-sprint-0.2.6-cdelta-untracked-closure/plan.md) |
| `0.3.1` | Sprint 16 | 算子注册表跨进程一致性 | 锁内重读-变更-原子写（RMW） | [plan](../specs/016-sprint-0.3.1-operator-registry-rmw/plan.md) |
| `0.3.2` | Sprint 17 | IO 故障夹具 + 去静默降级 | 真实占位故障注入与显式失败契约 | [plan](../specs/017-sprint-0.3.2-io-fault-fixtures-c1-json/plan.md) |
| `0.3.3` | Sprint 18 | 算子自动生成 MVP | 模板派生 + 原子批量注册 + 受控修订 | [plan](../specs/018-sprint-0.3.3-operator-generation-mvp/plan.md) |
| `0.3.4` | Sprint 19 | 组合子挖掘首切片 | 只读分析、确定性排序与畸形图容忍 | [plan](../specs/019-sprint-0.3.4-composition-mining/plan.md) |
| `0.3.5` | Sprint 20 | 远程 Worker 协议骨架 | 协议模型、队列状态机与回环参考实现 | [plan](../specs/020-sprint-0.3.5-remote-worker-protocol/plan.md) |
| `0.4.0` | Sprint 21 | 远程任务租约、超时回收与取消 | 可选租约字段兼容旧快照、到期回收重排/耗尽失败、取消终态 | [plan](../specs/021-sprint-0.4.0-remote-task-lease/plan.md) |
| `0.5.0` | Sprint 22 | 生成算子输出名可配置与直接串联 | 可选 `output_name` 严格校验、默认脚本零回归、两个生成算子按不同输出名直接串联 | [plan](../specs/022-sprint-0.5.0-opgen-output-name/plan.md) |
| `0.6.0` | Sprint 23 | Agent 知识库与 RAG 检索底座 | 本地知识库持久化、确定性词法 RAG、MCP 知识工具、Skill/Rules/知识库交付包 | [plan](../specs/023-sprint-0.6.0-agent-knowledge/plan.md) |
| `0.6.1` | Sprint 24 | MCP Resources & Prompts | 标准 MCP 客户端可发现知识资源与 Skill/Rules 提示词；能力协商 additive、URI 白名单与无参数提示词 | [plan](../specs/024-sprint-0.6.1-mcp-resources-prompts/plan.md) |
| `0.6.2` | Sprint 25 | Agent 工作流与网关对齐 | 目标→算子/组合/RAG 证据→确定性流水线草案；知识 REST/CLI 与 MCP 共用运行时；HTTP/MCP 行为一致 | [plan](../specs/025-sprint-0.6.2-agent-workflow-gateway/plan.md) |
| `0.6.3` | Sprint 26 | 可选模型适配与混合检索 | 显式配置的 OpenAI-compatible 适配层与本地抽取式回答；确定性 hashed embedding 混合检索；REST/MCP/CLI 一致 | [plan](../specs/026-sprint-0.6.3-model-adapter-hybrid-retrieval/plan.md) |
| `0.7.0` | Sprint 27 | 知识库生命周期治理 | 知识列表分页/标签精确过滤与锁内删除；旧数组/旧 schema 兼容，删除后检索/回答/Resources 一致清理 | [plan](../specs/027-sprint-0.7.0-knowledge-lifecycle/plan.md) |
| `0.7.1` | Sprint 28 | 知识库批量删除与统计 | 单次锁内按序批量删除（1..100 唯一 id，部分缺失报告）与文档/分块/去重标签统计；工具面 17→19，旧列表/单删/schema 兼容 | [plan](../specs/028-sprint-0.7.1-knowledge-batch-stats/plan.md) |
| `0.7.2` | Sprint 29 | 知识库导出与导入 | 可移植文档包导出（标签过滤）/整包校验/单次锁内跳过或覆盖导入；非法整包零写入，工具面 19→21，旧入口与 schema 兼容 | [plan](../specs/029-sprint-0.7.2-knowledge-export-import/plan.md) |
| `0.7.3` | Sprint 30 | 知识库按标签清理与清空 | 按 tag 精确过滤或清空全部可读文档：dry-run 预览零写入、实际删除必须 confirm=true、损坏文件跳过计数且保留、锁内删除；工具面 21→22，旧入口与 schema 兼容 | [plan](../specs/030-sprint-0.7.3-knowledge-purge/plan.md) |

### 1.2 设计主线

- **0.1.x（闭环与稳定）**：以契约为先。先在 `shared` 冻结数据结构、错误码和 JSON 形状，再用 `core` 承载可单测的纯逻辑，用 `runtime` 承担文件与进程 IO，最后通过 API / CLI / Web / MCP 四种形态交付同一条主干链路；Sprint 9 以安全、可观测性和性能基线收成稳定版。
- **0.2.x（并行、外部生态与测试传感器）**：从「能跑」走向「可并行、可扩展、可度量」。并行调度坚持确定性计划与单写者状态机；Worker 先做本地生命周期与准入；外部适配优先形式化已有进程契约；测试体系补上 cΔ 与故障注入；最后用跨进程锁和迁移框架补持久化并发安全。
- **0.3.x（多进程一致性与算子生态）**：先收口 L1 多进程一致性，再推进自动生成、组合子挖掘与远程 Worker 骨架。每个版本都坚持 additive 优先、`SCHEMA_VERSION` 不轻易变更、明确写下已知边界，并把受控修订落入规格与质量记录。
- **0.4.x（远程任务生命周期可靠性）**：在 0.3.5 协议骨架上补齐租约、续租、过期回收与取消，默认 `SCHEMA_VERSION="1.0"` 与旧快照兼容，回收/续租/取消全部沿用锁内 RMW；鉴权/TLS/真实远程调度仍不随本系列宣称。
- **0.5.x（生成算子可组合性）**：以最小 additive 改动收口 0.3.3 遗留的生成算子串联边界（#47）。在 `shared/opgen.mbt` 增加可选 `output_name` 并做扁平文件名校验，默认保持 `output.txt` 与旧脚本文本；输出名随 `GeneratedOperator` 返回，使两个生成算子以不同输出名在流水线 DSL 中直接首尾相接，不改 DSL、执行引擎与 `SCHEMA_VERSION`。
- **0.6.x（Agent 能力交付）**：把 OpForge 从平台工具扩展为 Agent 可直接消费的 MCP + Skill + Rules + 知识库 + RAG 能力包。先用纯 MoonBit 本地词法检索与分块排序做出离线可复现的知识检索底座，不做外部 Embedding/LLM；持久化沿用数据目录锁与原子写；MCP 以 additive 方式从 9 工具扩到 13 工具，并随仓库交付 `skills/opforge/` 与 `knowledge/`，使外部 Agent 有明确的技能入口、行为规则和可引用语料。0.6.1 再把知识文档与 Skill/Rules 接入 MCP 标准 `resources/list|read` 与 `prompts/list|get`，通过能力协商让标准客户端可发现；资源 URI 白名单与扁平文件名限制防止路径穿越，提示词直接读取仓库原文避免第二事实源。0.6.2 进一步把知识管理对齐到 REST/CLI，并以纯函数建议器把目标文本、活跃算子、组合挖掘与 RAG 证据合成为未保存草案，HTTP 与 MCP 共用运行时编排确保行为一致。

跨版本反复出现的设计约束：SDD 规格包先行、TDD/RGR、公共接口以 `.mbti` diff 审查、写盘采用 `tmp + rename` 与 `.corrupt` 备份、单函数圈复杂度 ≤ 15、业务覆盖 floor 80%、e2e 与定向变异按风险抽样、文档与 CHANGELOG 随版本同步。

---

## 2. 0.1.x：全栈闭环与稳定版

### 0.1.0 基线：空模板、路线图与流程定型

- **问题与约束**：项目只有 MoonBit 空模板，需要先回答「用什么形态做全栈、按什么节奏演进、哪些能力明确不做」。
- **设计过程**：完成技术可行性与价值评估，确定 0.1.x 不追求算子数量与 GPU 性能，而是验证「算子注册 → 流水线校验 → 调度执行 → 多形态访问」的最小闭环；选择 MoonBit 单模块多 target 架构，规划 `shared/core/runtime/backend/frontend/cmd/mcp` 包结构；确定 9 个双周 Sprint、每个 Sprint 一个 `0.1.N` 版本，并采用 SDD（Specify → Clarify → Plan → Tasks → Implement → Verify）流程。
- **关键决策**：四种交付形态（API / CLI / Web / MCP）同时作为 0.1.x 的主干验收；250+ 算子、CUDA/GPU、自动生成、多租户与远程 Worker 明确推迟；打 `v0.1.0` 作为基线。
- **后续影响**：后续所有版本沿用分层依赖、SDD 规格包、质量门禁与每 Sprint 发布节奏。

### 0.1.1 工程地基与全栈骨架

- **问题与约束**：需要一条能跑通的最小全栈链路，同时建立可持续的工程与质量基础设施。
- **设计过程**：先按 target 切分包并隔离 `shared`；把后端纯路由与 HTTP 服务分离，保证路由和错误映射可无端口单测；采用后端同源托管前端静态资源，避免 CORS 与额外部署；前端用 Rabbita 的 Elm 架构拆分纯状态与视图；CLI 先用最小手动解析保证确定性退出码。同期将测试系统规范、质量工具（圈复杂度/变异）、Makefile 与 CI 纳入地基，而不是留到以后补。
- **关键决策**：单模块多 target；`shared` 集中 `HealthResponse` / `ApiError` / `OPFORGE_VERSION`；版本一致性由发布清单保证（后续再加自动校验）；质量基础设施与功能骨架同批交付。
- **边界与影响**：本版不含业务领域模型；为后续协议层、注册表和执行引擎提供了稳定目录与门禁入口。

### 0.1.2 共享领域模型与协议

- **问题与约束**：后端、前端、CLI、MCP 需要共享同一套模型与校验语义，且跨语言调用方要能稳定解析。
- **设计过程**：决定把 MoonBit 派生 JSON 规则直接冻结为协议（字段 `snake_case`、`None` 省略、枚举 flat、`Int64` 十进制字符串）；错误码用手动映射表确保非法值被拒绝并兼容既有错误信封；参数校验设计为纯函数并一次返回全部错误，供后续流水线校验复用；黄金样例放 `shared/testdata/`，由 native 测试校验，保持 `shared` 无文件 IO 依赖。
- **关键决策**：`ApiResponse[T]` 采用泛型派生；`SCHEMA_VERSION = "1.0"` 随聚合模型携带；`ErrorCode` 的 `as_code` / `from_code` 成为唯一映射表。
- **边界与影响**：跨语言消费方必须遵守枚举数组与 Int64 字符串约定；这一套 JSON 规则成为后续所有版本的兼容基础。

### 0.1.3 算子注册表

- **问题与约束**：算子需要可注册、可版本化、可废弃且重启后仍在，同时核心逻辑要可测试、存储可替换。
- **设计过程**：在 `core` 抽象 `OperatorStore` trait，测试用内存实现、运行时用文件实现；版本比较采用点分数字语义，非数字时显式逐字符字典序回退；生命周期设计为 `draft → active → deprecated`，同 id 仅允许一个 active，注册/激活新 active 时自动降级旧版本；持久化采用单快照 JSON + `tmp + rename` 原子写；读损坏文件时备份为 `.corrupt` 并返回空注册表，避免启动崩溃或静默覆盖。
- **关键决策**：种子算子仅在空库且未设置 `OPFORGE_NO_SEED` 时写入；路由扩展为方法 + 路径模式匹配并保持纯函数；API 错误码统一映射 HTTP 状态。
- **边界与影响**：当时仅用进程内互斥保护写操作，跨进程一致性留待 0.2.5 与 0.3.1；`.corrupt` 恢复语义成为后续所有存储的范式。

### 0.1.4 流水线校验与执行计划

- **问题与约束**：需要一次性给出可读的流水线校验报告，并产出确定性的执行计划，还要避免路由函数触发复杂度门禁。
- **设计过程**：设计单次遍历的 `analyze_pipeline`，在校验阶段尽量继续分析并累计所有错误/警告，`build_execution_plan` 复用同一分析结果；拓扑排序选 Kahn 算法，并在入度为 0 的节点中固定选「声明索引最小」者，保证黄金测试稳定；数据引用采用声明式名称契约：无产出者的输入视为外部输入，有产出者则必须在消费者祖先集合中；能力要求做成 `StepSpec` 可选字段以兼容旧 JSON；参数校验复用 Sprint 2 的校验器并映射到 `PARAM_*`。
- **关键决策**：校验与计划 API 为 `POST /api/v1/pipelines/validate` 与 `/plan`；路由拆出 `resolve_pipeline_route` 等函数把单函数复杂度控制在阈值内。
- **边界与影响**：输出名全局唯一、外部输入无需流水线级声明；确定性拓扑与数据绑定记录成为后续执行与组合分析的基础。

### 0.1.5 执行引擎 MVP 与 Worker 适配

- **问题与约束**：流水线要真正执行起来，并具备运行记录、日志、超时、取消、重试和进程隔离。
- **设计过程**：状态迁移写成纯函数（`core/run_state.mbt`），运行时逐步持久化；为运行设计目录布局（`run.json`、步骤日志、步骤输入输出目录、取消标记）；执行器按 `RuntimeKind` 分发，内置算子走函数表，`Process` 算子直接以 argv spawn，不使用 shell；参数通过占位符展开，环境变量注入运行上下文，工作目录限制在数据目录内，拒绝常见 shell；轮询 `try_wait` 同时检查取消标记与截止时间；日志先写临时文件再分块追加，避免管道阻塞。
- **关键决策**：`POST /api/v1/runs` 同时兼容直接流水线 DSL 与包装请求，并同步返回最终运行记录；有效超时取步骤超时与运行剩余超时的较小值；失败重试通过专用迁移表达且保留 `attempts`。
- **边界与影响**：本版按计划顺序执行，尚无并行；同步 HTTP 返回与取消标记机制为后续并行执行和 MCP 异步提交提供了基础。

### 0.1.6 完整 REST API 与 CLI

- **问题与约束**：API 与 CLI 要形成完整主流程，边界错误必须有可预期状态码，同时保持 CLI 可测试、脚本友好。
- **设计过程**：扩展错误码并集中 HTTP 状态映射；补流水线 CRUD 与保存前校验，拒绝保留 id；运行列表升级为分页/过滤结果对象，并补单步骤日志；统一请求体上限、JSON 解析错误、Content-Type、已知路径错误方法等边界；CLI 用 `argparse` 但把解析、请求构造、输出格式化、退出码判断拆成纯函数；`pipeline save` 遇 409 自动 PUT。
- **关键决策**：这是首个显式契约变更版本：`GET /api/v1/runs` 的 `data` 从数组升级为 `RunListResult`；非法 JSON 细分为 `INVALID_JSON`；已知路径错误方法从 404 改为 405。同期修复 `start_step` 的 `attempts` 递增方向错误。
- **边界与影响**：CLI 退出码约定（0 成功 / 1 业务或本地文件错误 / 2 参数错误 / 3 服务端或连接错误）在后续版本沿用；`pipeline save` 冲突回退被 Web 控制台复用。

### 0.1.7 Rabbita Web 控制台

- **问题与约束**：浏览器端要覆盖算子、流水线、运行与日志主流程，但 `frontend` 目标为 JS，测试环境无法直接运行其测试。
- **设计过程**：把纯状态逻辑抽到 target 无关的 `console` 包（`Model` / `Msg` / `Effect` / `Update`），在 native/wasm/wasm-gc 上单测 `update` 产生的状态与效应；`frontend` 只负责把 Effect 映射到 HTTP 请求与 Rabbita 延迟轮询；日志用 `offset` 增量追加去重，运行中每 1.2s 轮询，到终态停止；保存流水线遇 409 回退 PUT；API 基地址支持 `?api=`、全局变量与同源相对路径三级选择；样式内联、无外部 CDN，并兼顾可访问性。
- **关键决策**：轮询不是订阅；切换运行或刷新页面会从 offset 0 重新拉取；日志 chunk 只接受与当前 offset 匹配的响应以丢弃过期响应。
- **边界与影响**：本版不做 DAG 拖拽编辑器；`console` 纯状态机模式证明了「把 UI 逻辑下沉到可测层」的有效性，为后续前端维护提供测试抓手。

### 0.1.8 MCP 服务端

- **问题与约束**：需要让标准 MCP 客户端通过 stdio 完成算子查询、校验、运行、状态、日志与取消，同时保证 stdout 只含协议 JSON，异步运行不产生竞态。
- **设计过程**：拆成纯协议层（解析、错误码、版本协商、工具定义）、参数/工具层和薄 stdio 循环层；定义 7 个工具与严格参数白名单；由 `ParamSpec` 派生参数 JSON Schema；为让 `run_pipeline` 立即返回且立即可查，把 runtime 执行拆为 `submit_pipeline_run`（校验并持久化 Pending）与 `execute_submitted_pipeline_run`（后台执行），原同步 `execute_pipeline_run` 组合两者保持兼容；`--data-dir` 与后端共享目录语义。
- **关键决策**：业务/工具错误返回 `isError: true` 与 `ApiErrorEnvelope`，协议级错误返回 JSON-RPC error；算子注册不经 MCP，保持最小工具面；测试采用进程内任务组 + e2e FIFO 全流程双重覆盖。
- **边界与影响**：客户端 EOF 会结束任务组并取消未完成后台运行；stdout 洁净约束在后续结构化日志设计中继续被强制遵守。

### 0.1.9 加固与 0.1.x 稳定版

- **问题与约束**：0.1.x 要作为可演示稳定版发布，需要补齐输入限制、安全边界、可观测性、持久化兼容策略和性能基线。
- **设计过程**：以风险为导向，把加固项落到 ADR：JSON 在解析前做词法与大小/深度预扫描（ADR-0001）；结构化 JSON 日志统一写 stderr，避免污染 MCP stdout（ADR-0002）；`operators.json` / run / pipeline 加载严格校验 `schema_version == "1.0"`，不匹配明确拒绝，不做自动迁移（ADR-0003）；进程安全复用现有解析层，补路径规范化、cwd 包含检查、NUL/`..`/shell 拒绝和可选 `OPFORGE_ALLOWED_PROGRAMS` 白名单；HTTP 在入口统一加超时、并发信号量和内部错误脱敏；性能基线工具输出 JSON 指标而不设脆弱的绝对阈值。
- **关键决策**：先严格拒绝不兼容 schema，迁移框架留到需要时再设计；补齐日志级别与阈值测试消除变异存活；拆分超复杂度函数并修正 schema 错误优先级。
- **边界与影响**：0.1.x 以 `v0.1.9` 稳定版收口，后续 `v0.1.10` 只做维护加固；安全审计、性能基线与已知问题文档成为后续版本固定产物。

### 0.1.10 稳定性与覆盖率加固

- **问题与约束**：稳定版发布后，`frontend` 仍无测试，覆盖率与工程卫生存在缺口，需要一次不改变产品契约的维护型加固。
- **设计过程**：为前端补 JS 目标纯函数测试，结束 `frontend` 零测试状态；补齐 CLI 解析错误/请求构造、`console` 边界、`core` 计划构造缺省分支与 MCP 参数校验分支；把业务包行覆盖率 ≥80% 固化为 `coverage-gate` 并接入 Makefile/CI；pre-commit 增加 `moon fmt --check`；把 `moon info` + `.mbti` diff 检查接入 CI；同步陈旧 CI 副本；把 `tools/perf` 纳入复杂度扫描并拆分 `main`。
- **结果**：业务行覆盖率 80.75%→83.01%，全目标测试 wasm 85 / wasm-gc 85 / js 87 / native 238；无产品契约变更。
- **边界与影响**：本版没有独立 SDD 规格包，属稳定版后的工程卫生版本；质量与覆盖率门禁从此进入常态门禁清单。

---

## 3. 0.2.x：并行调度、外部生态与测试传感器

### 0.2.1 并行调度 MVP

- **问题与约束**：要让独立步骤真正并行，同时不破坏既有计划签名、运行状态机和串行默认行为。
- **设计过程**：把图算法放 `core`、数据字段放 `shared`；采用最长路径分层生成确定性 `parallel_groups`；`ExecutionPlan::new` 保持 4 个参数不变，默认填「每步一组」的保守分组，避免外部构造方被破坏；运行侧采用「层同步 + 批并发 + 单写者」——每层内按 `max_parallel_steps` 分批，批内异步只做 IO，批结束后由所有者顺序应用所有状态迁移；曾评估完全异步事件驱动，因重入式记录合并与取消传播复杂、风险超预算而否决。
- **关键决策**：层内失败先应用本层全部结果，再按组内顺序处理重试/停止；重试复用串行路径，取消/超时语义与串行一致；`max_parallel_steps` 作为可选参数贯通 API/CLI/MCP，默认 1 保持零回归。
- **边界与影响**：存在层尾屏障，批执行期间批内步骤状态在整批结束后才落盘；完全事件驱动调度留待后续。

### 0.2.2 Worker 注册与健康检查

- **问题与约束**：需要建立 Worker 生命周期和运行准入，但还没有真实远程派发能力，不能假装存在外部执行。
- **设计过程**：健康状态设计为**读时派生**——`worker_effective_status(descriptor, now)` 纯函数根据上次心跳与超时判断，不引入后台定时线程；存储沿用 run_store 的函数式快照模式；明确将「准入与执行分离」：`worker_id` 只用于准入校验与运行归属记录，执行仍走本地引擎；MCP 只增加最小工具面 `worker_list` 与 `worker_heartbeat`，并允许 `run_pipeline.worker_id`；错误语义固定为重复注册 409、未知资源 404、离线准入 409、描述符非法 400。
- **关键决策**：所有新增字段可选（`RunRequest.worker_id`、`RunRecord.worker_id`、`RunOptions.worker_id`），不传 `worker_id` 的行为与 0.2.1 完全一致。
- **边界与影响**：真实外部派发留给 0.2.3 适配协议；读时派生健康避免了定时器与测试不确定性问题。

### 0.2.3 外部算子适配协议

- **问题与约束**：需要让 Python 等外部程序以标准协议接入并参与并行执行，同时尽量不引入引擎新机制。
- **设计过程**：先做 DISCOVER 事实 spike：实际注册三个 Python Process 算子，用时间戳重叠验证菱形 DAG 中 `wc` / `cc` 真实并行、`merge` 在两者之后执行；spike 顺带暴露并修正「孤立步骤」和 MSYS 路径被原生 Python 误解析两个问题。基于既有 `Process` 执行契约能够承载外部程序这一事实，决定**形式化协议而非新增机制**；同时调整排序：C2 跨进程锁与迁移框架推迟到 0.2.4/0.2.5，因为它守卫未来格式变更，不是外部算子接入的前置条件。路径可移植性用 `@ADAPTER_DIR@` 占位符与 e2e 中的 `cygpath -m` 处理。
- **关键决策**：交付协议文档、Python 标准库参考包装器、示例算子与菱形流水线、e2e 场景；零引擎改动，风险档位保持 M。
- **边界与影响**：Windows/POSIX 路径差异写入协议文档；C2 顺延但未取消，成为 0.2.5 的主交付。

### 0.2.4 测试系统全面加固

- **问题与约束**：既有测试数量在增长，但缺少变更覆盖率门禁，持久化错误路径与变异中断纪律也没有系统化。
- **设计过程**：按《测试系统理论》逐项映射落地：用 coveralls 逐行覆盖率与 `git diff` 变更行求交，实现 cΔ 门禁脚本并内置 `--self-test`；阈值为 80%，排除 `tools/*`、测试文件、`.mbti` 与入口适配 `main.mbt`；CI 首版以告警为主，避免数据不足时误杀；针对持久化错误路径补真实故障注入回归；补充变异中断安全纪律；清理文档悬空链接与漂移。
- **关键决策**：本轮零产品行为与零公开 API 变更；把测试传感器本身当作需要自证的工具，而不是只产出数字。
- **边界与影响**：cΔ 首版存在未跟踪新文件盲区，随后在 0.2.6 修复；告警式门禁为后续升阻断留下证据积累路径。

### 0.2.5 C2 跨进程数据目录锁与迁移框架

- **问题与约束**：多个后端进程共享数据目录时，进程内互斥不够；未来持久化格式升级也需要受控迁移入口。
- **设计过程**：锁选择 OS 建议锁 `.opforge.lock`，`try_lock(Exclusive)` 配指数退避（10ms 起、封顶 50ms、默认超时 10s），进程死亡由 OS 自动释放，避免陈旧锁；接入时采用「公开写函数加锁 + 私有 `*_unlocked` 变体」避免嵌套死锁，覆盖算子、Worker、运行、流水线四个写边界；Worker 的注册/心跳/摘除整个读-改-写持锁；读路径不加锁，依赖原子 `tmp + rename` 保证读完整性。迁移框架提供 `SchemaMigration`，用注册序 BFS 找最短链、visited 防环、逐跳错误透传，并强制终态 `schema_version` 等于目标版本；四个加载入口新增可选 `migrations` 参数且默认空表，空表行为零变化。
- **关键决策**：迁移无路径或终态不符必须明确报错，不静默损坏；本轮不引入新格式，`SCHEMA_VERSION` 仍为 `1.0`。
- **边界与影响**：锁保证写串行化与 Worker RMW，但算子注册表跨进程「整体快照复制含删除语义」未解决（tombstone/版本向量推迟），日志追加不在锁范围；这两个边界写入 `docs/persistence.md`。

### 0.2.6 cΔ 未跟踪文件盲区修复与 0.2.x 收官

- **问题与约束**：0.2.5 期间发现 cΔ 门禁的传感器盲区：`git diff` 不包含未跟踪的新 `.mbt` 文件，导致新文件在 `git add -A` 前对变更覆盖率不可见，分数失真。
- **设计过程**：修复 `--head WORKTREE` 路径：用 `git ls-files --others --exclude-standard` 枚举未跟踪文件并按产品文件规则过滤，临时 `git add -N` 使其进入 diff，`finally` 中 `git reset -q` 仅还原本次占位，保证已暂存内容与工作区不受影响；`--self-test` 增加新文件 diff 形状与未插桩判定夹具；用真实探针做「修复前不可见→修复后可见」的证伪；整理 0.2.x 收官文档，包含退出标志矩阵、累计指标、L1–L8 已知限制与 0.3.x 候选方向。
- **关键决策**：只修质量工具与文档，不改任何 MoonBit 产品代码；0.2.x 主题在此闭环。
- **边界与影响**：修复仅在本地 WORKTREE 模式枚举未跟踪文件，sh 包装与 CI 调用方式不变；L1（注册表跨进程一致性）被列为 0.3.x 首个候选。

---

## 4. 0.3.x：多进程一致性与算子生态

### 0.3.1 算子注册表跨进程一致性（RMW，L1 收口）

- **问题与约束**：自动生成会程序化批量注册算子，放大注册表跨进程丢失更新与删除复活问题，因此决定先收口 L1，再做自动生成主线。
- **设计过程**：设计 `mutate_operator_store`：进程内 store 锁 + 数据目录锁内**重读磁盘快照 → 应用变更 → 原子写回**；mutation 失败不写盘；损坏盘直接报错，不备份、不清空、不静默丢数据。实现初版落在 `operator_store.mbt`，REFACTOR 阶段抽出为独立 `runtime/operator_rmw.mbt`，目的是让定向变异 first-N 选择落在本期新代码小文件上，避免被旧代码等价变异体淹没。backend 五个变更 handler 全部改走 RMW，原 `respond_persisted` 收敛为只做日志与响应的 `respond_operator_result`。
- **关键决策**：除新 API 行为测试外，增加双 store 并发回归与「旧式整体快照写丢失更新」的证伪对照；e2e 用双 backend 做跨进程注册与删除；`save_operator_store` 保留为单写者批量接口并在文档声明边界。
- **边界与影响**：离线分叉快照合并（tombstone/版本向量）继续推迟；跨进程读新鲜度仍依赖下次重读或重载；RMW 入口成为后续算子生成、远程任务队列等所有变更流的统一范式。

### 0.3.2 A2 IO 故障夹具 + C1 去静默 JSON 降级

- **问题与约束**：难触达的 IO 失败与防御分支缺少可测手段；代码中存在 JSON 解析失败后的静默回退，需要逐个判定是否可接受。
- **设计过程**：先建立静默降级台账，逐项审计产品代码中的 JSON 解析/解码站点并分类判决（显式错误、本期收口、显示层显式接受、日志层显式接受）；只把唯一一处语义性静默降级——CLI `pipeline_report_is_invalid` 把不可解码响应当成 `false`（等价于流水线有效）——改为 `Result[Bool, String]`，并输出显式 `INVALID_RESPONSE`；为防止 cli.mbt 旧候选淹没变异抽样，把 HTTP 响应策略抽到同包 `http_response_policy.mbt`。A2 侧坚持真实占位制造失败而非 mock，用目录占位、缺失程序、只读占位等构造 8 项夹具；另外 2 项在 Windows/同包环境无法安全强制，明确记录为接受。
- **关键决策**：这是显式契约变更，但仅影响 `cmd/main` 可执行入口；13 处显示层 `None => body` 回退保持原契约；断言使用消息关键字而非 OS 错误文本，保证跨平台稳定。
- **边界与影响**：显示层回退与接受项写入台账；真实故障夹具成为后续防御分支测试的模板。

### 0.3.3 算子自动生成 MVP

- **问题与约束**：需要验证「模板 → 生成 → 校验 → 批量注册 → 运行」闭环，同时避免生成能力引入路径注入或批量注册的部分写入。
- **设计过程**：把生成模型与模板目录放 `shared/opgen.mbt` 纯函数层，定义 4 个模板及槽位 `ParamSpec`，由声明与槽位合并推导参数 schema，按确定性规则渲染 Python 3 标准库脚本与 `Process` 描述符；对 id、脚本名、目录、program 做路径与占位符注入校验；`core` 增加两阶段原子批量注册（先全量校验与冲突检查，全部通过再应用，任一项失败零写入）；`runtime` 提供生成脚本幂等保存（同内容成功、不同内容冲突）；backend 提供生成预览/自动注册与批量注册端点，CLI 提供 `operator generate` 与 `operator register-batch`；MCP 维持只读。
- **关键决策与受控修订**：原始 AC7 要求 `gen.affix → gen.case` 两步串联，但流水线 DSL 输出名全局唯一且生成脚本固定写 `output.txt`，二者冲突；受控改为「生成 `gen.affix` → 内置 `text.length` 串联 + 独立 `gen.case` 流水线」，并把「生成算子不能直接串联」明确写入边界与后续候选。另修正计划文档中 `params` 记为 Optional 与实现为数组的不一致。
- **边界与影响**：生成脚本路径要求绝对 `OPFORGE_DATA_DIR`；脚本落盘与注册非原子，注册失败可能留孤儿脚本；同名脚本冲突显式报错；生成期不设 program 白名单，沿用运行时白名单。

### 0.3.4 组合子挖掘首切片

- **问题与约束**：需要在不改变任何执行语义的前提下，从已保存流水线中发现高频组合，且结果必须可复算、排序确定、对畸形 DAG 安全。
- **设计过程**：选择只读分析路线：`shared/composition.mbt` 纯函数读取流水线定义，按 `operator_ref.id` 序列枚举长度 2..`max_pattern_length` 的有向简单路径；`support` 统计不同流水线数，`occurrences` 统计路径总出现次数，`pipeline_ids` 升序去重；排序为 `support` 降序 → `occurrences` 降序 → 长度降序 → 算子序列字典序升序，比较器显式实现而不依赖 SHORTLEX；对环、自环、重复边、缺端点边安全容忍；查询参数设默认值并做范围校验。
- **关键决策**：backend 仅提供 `GET /api/v1/analytics/compositions` 且只调用 `list_pipelines`，不写盘；CLI 增加 `analytics compositions`；e2e 在未注册 `echo` 的环境下改用两条 `python.word_count → text.length` 流水线，并验证两次输出逐字节一致、空推荐与 POST 405；定向变异抽样 first-N 16/94。
- **边界与影响**：数据源仅限 `<data_dir>/pipelines/*.json` 已保存流水线；组合忽略算子版本与参数；高分支 DAG 的路径数量没有单流水线预算上限，仅受 `max_pattern_length` 与 `max_results` 约束；MCP 不暴露该端点。

### 0.3.5 远程 Worker 协议骨架

- **问题与约束**：在已有 Worker 生命周期和 RMW 入口之上，需要一套远程任务协议骨架和可运行回环参考实现，但鉴权、TLS、租约、重试与真实远程调度尚未到落地阶段。
- **设计过程**：协议模型放 `shared/remote_worker.mbt`，沿用 PascalCase 枚举、`Int64` 十进制字符串、Optional 为 None 时省略字段；存储层 `remote_task_store.mbt` 镜像 `worker_store` 的锁内 RMW + 原子写模式，`create` / `claim` 在数据锁内调用只读 `admit_worker` 避免重新取锁；状态机只允许 `Pending → Running → Succeeded / Failed`，完成/失败必须处于 `Running` 且 Worker 匹配；HTTP 层新增 6 个端点；参考 Worker 只用 Python 标准库实现注册、心跳、领取、`echo` 完成与未知 kind 失败回报；e2e 覆盖回环生命周期与错误路径。
- **关键决策与过程修正**：首轮复杂度 `validate_remote_task_entry` 17>15，拆分为字段校验与结果校验；首轮业务覆盖 85.28% 低于目标 85.40%，补快照不变量与非法体断言后达到 85.82%；回环 e2e 暴露 3 个真实缺陷并修正（Int64 时间戳写数字导致 400→改字符串；空体 POST 未显式 Content-Type 导致 415→统一显式 `application/json`；None 字段触发 KeyError→消费方使用 `.get(key)` 并把省略约定写入协议文档）；既有 operator generation e2e 暴露读侧内存快照竞态，改为并发批处理后启动 fresh reader backend 从磁盘读取真值。
- **边界与影响**：仅用于受信 `127.0.0.1` 回环，不提供鉴权/TLS/多租户/配额；无租约、重试、自动回收与取消端点，Worker 领取后崩溃会使任务停留在 `Running`；参考 Worker 仅 echo，不执行流水线；`remote-tasks.json` 仅接受 `schema_version="1.0"`；既有 `worker_id` 运行提交仍只做准入、归属记录与本地执行。

---

## 5. 0.4.x：远程任务生命周期可靠性

### 0.4.0 远程任务租约、超时回收与取消

- **问题与约束**：0.3.5 回环骨架中 Worker 领取后崩溃会让任务永久停留在 `Running`，且无取消入口；本 Sprint 需在不改 `worker_id` 本地执行语义、不引入鉴权/TLS/真实远程调度、不破坏 0.3.5 客户端与旧 `remote-tasks.json` 快照的前提下，补齐租约、回收与取消。
- **设计过程**：`RemoteTaskStatus` 增加终态 `Cancelled`；`RemoteTask` 增加可选 `lease_ms` / `max_attempts` / `lease_expires_at` / `cancel_reason`，保留旧 `RemoteTask::new` 签名并默认租约 30000ms、最多 3 次；`claim` 在锁内先回收过期任务，再设置 `lease_expires_at = now_ms + effective_lease_ms` 并 `attempts += 1`；过期判定为 `now_ms > lease_expires_at`（边界时刻仍有效），过期后 `complete`/`fail`/`renew` 返回 409；`renew` 仅归属 Worker 对 `Running` 且未过期任务续租；`reclaim` 对过期 `Running` 按 `attempts < max_attempts` 重排 `Pending` 或转 `Failed`；`cancel` 接受 `Pending`/`Running`，终态再取消 409、空白原因 400；新增 `reclaim`/`renew`/`cancel` 三个端点与路由方法边界；旧快照缺字段解码为 `None`（旧 `Running` 无租约不过期，旧 `Pending` 缺 `max_attempts` 按 1，避免旧任务自动重排）。
- **关键决策与过程修正**：租约字段全部 Optional 且 `SCHEMA_VERSION` 保持 `1.0`，让 0.3.5 文件无需迁移即可升级；`claim` 内联回收而非引入后台线程，保证单进程同步模型与确定性，回收结果仍通过显式 `reclaim` 端点可观测；e2e 首轮将租约设为 150ms，在 Python/HTTP 调试构建下第二次领取后完成触发 409，先调为 `1000ms`/`2000ms`，最终重跑时在高负载下再次超时，进一步放宽为 `lease-retry`/`lease-renew` 5000ms 与 5.2s/0.3s 等待（`lease-fail` 200ms 只等待过期）；实现阶段 PowerShell 批量替换曾将 `moon.mod` 拼成一行并给两个源文件引入 BOM/转义错误，已回滚并改用编辑工具逐处修正，后续统一以只读核对 + 精确编辑推进版本号。
- **边界与影响**：过期回收只由显式 `POST /api/v1/remote-tasks/reclaim` 或任意 `claim` 触发，无背景定时扫描或心跳驱动自动重派；显式 `fail` 仍直接终态、不自动重试；协议仍无鉴权/TLS/多租户与真实远程执行，参考 Worker 仅 `echo`；回退到 0.3.5 前需归档含 `Cancelled` 或新字段语义的 `remote-tasks.json`。

---

## 6. 0.5.x：生成算子可配置输出名

### 0.5.0 生成算子输出名可配置与直接串联

- **问题与约束**：0.3.3 生成的 Python 脚本固定写 `OPFORGE_OUTPUT_DIR/output.txt`，而流水线 DSL 要求输出数据名全局唯一（`DATA_OUTPUT_DUPLICATE`），导致两个 `operator generate` 产物无法在同一流水线中直接首尾相接（`docs/known-issues.md` #47，0.3.3 AC7 受控修订遗留）。本 Sprint 要在不改 DSL/执行引擎/`SCHEMA_VERSION`、不破坏旧请求、默认脚本和旧流水线的前提下补上输出名配置入口。
- **设计过程**：在 `shared/opgen.mbt` 的 `OpGenRequest` 增加可选 `output_name : String?`（`new` 默认 `None`），`GeneratedOperator` 增加解析后的 `output_name : String`；新增私有 `resolve_output_name`：`None` 返回 `"output.txt"`，`Some` 校验长度 1..128、仅 `[A-Za-z0-9._-]`、首字符不为 `.`、不含 `..`，否则返回带 `output_name` 说明的 `validation` 错误；`render_script` 用 `py_quote(output_name)` 生成 `os.path.join(output_dir, ...)` 写入行与 docstring，默认输出名的脚本文本保持不变。先以 TDD 改 shared/backend 测试与 e2e 观察红灯（`OpGenRequest` 缺字段的编译错误、测试 JSON 中 `timestamp_ms` Int64/数字字面量形状不匹配），再实现转绿。
- **关键决策**：输出名限定为扁平安全文件名（拒绝路径分隔符、`..`、空白、占位符花括号与隐藏文件），不支持子目录，复用 `py_quote` 保证字符串字面量安全；校验放在纯函数解析阶段，HTTP 400 时不会落盘脚本；`GeneratedOperator.output_name` 返回最终值，客户端可据此声明流水线步骤 `outputs`；e2e 新增 `gen.chain_affix`（`affix.txt`）→ `gen.chain_case`（`case.txt`）直接串联场景，并断言既有默认 `output.txt` 场景与 0.4.0 场景零回归。
- **边界与影响**：流水线级输出重命名/自动改名仍不在范围；未配置 `output_name` 的两个生成算子仍不能直接串联，需显式配置不同输出名或接可自定义输出名的下游步骤；原 #47 从「无配置入口」更新为「默认值行为+可选配置」，0.3.3 历史规格与质量报告不改写。

---

## 7. Agent 能力与知识库治理交付（0.6.x–0.7.x）

### 0.6.0 Agent 知识库与 RAG 检索底座

- **问题与约束**：0.5.0 的 OpForge 已具备 9 个 MCP 工具，但缺少 Agent 可直接使用的 Skill、Rules、知识库与 RAG 检索；同时项目坚持 MoonBit 零 C FFI、离线可测与 additive 兼容，不能靠外部向量库/Embedding 服务作为默认依赖。
- **设计过程**：在 `shared/knowledge.mbt` 定义 `KnowledgeDocument` / `KnowledgeIngestRequest` / `KnowledgeSearchHit` / `KnowledgeSearchResult` 与校验、分块（段落感知、块长 480、超长行硬切）、分词（英文数字小写词 + 中文单字/二元组）、标题/标签加权排序与 snippet 纯函数；在 `runtime/knowledge_store.mbt` 以 `knowledge/<id>.json` 持久化，沿用数据目录锁、临时文件+原子替换与 `schema_version="1.0"` 校验，缺省 ID 生成 `kb-<now_ms>` 并处理碰撞，同 ID 更新保留 `created_at_ms`，列表跳过损坏项。MCP 层新增 `knowledge_ingest`、`knowledge_search`、`knowledge_list`、`knowledge_get` 四个工具与 JSON Schema，更新 `tools/list` 期望为 13 个工具；同时交付 `skills/opforge/{SKILL.md,rules.md,mcp.json}` 与 `knowledge/*.md` 语料。
- **关键决策**：默认检索采用无外部依赖的本地词法排序（正文 1.0、标题 2.0、标签 1.5，重复命中小幅加权），结果确定、可离线复现；知识 ID 限定为 1..128 字符 `[A-Za-z0-9._-]` 扁平安全名，拒绝 `.` 开头与 `..` 防目录穿越；RAG 只返回带 `document_id`/`chunk_index`/`source`/`snippet` 的证据片段，不内置 LLM 答案；Skill/Rules 作为仓库交付物显式定义“工具真实优先、引用可追溯、先校验后运行、隐私与边界诚实”。
- **边界与影响**：MCP 仍仅 stdio，无 Resources/Prompts/Sampling、HTTP/SSE；知识库无删除、分页、后台索引缓存与 REST/CLI 管理入口；RAG 语义召回有限；外部 Embedding/向量混合检索与可选 LLM 适配留待 0.6.x 后续版本。既有 9 个 MCP 工具、算子/流水线/运行行为与 `SCHEMA_VERSION="1.0"` 保持兼容。

### 0.6.1 MCP Resources & Prompts

- **问题与约束**：0.6.0 已把知识、Skill、Rules 交付为文件与工具，但标准 MCP 客户端只能调 `tools/call`，无法通过 `capabilities` 发现知识资源与提示词；同时必须保持零依赖本地 stdio、既有 13 工具零回归，且不能让资源 URI 成为任意文件读取入口。
- **设计过程**：在 `mcp/resources.mbt` 实现 `resources/list`、`resources/read`、`prompts/list`、`prompts/get`，`server.mbt` 的 `dispatch_method` 接入四个方法，`initialize.capabilities` 以 additive 方式新增 `resources`/`prompts` 并声明 `subscribe:false`、`listChanged:false`；新增错误码 `RPC_RESOURCE_NOT_FOUND=-32002`。持久化知识 URI 为 `opforge://knowledge/<id>`（`text/plain`），随包文档为 `opforge://knowledge/file/<filename>`（`text/markdown`）；提示词固定 `opforge-skill` 与 `opforge-rules`，每次请求直接读取 `<agent_root>/skills/opforge/` 原文。`agent_root` 取 `OPFORGE_AGENT_ROOT` 否则 cwd；`mcp/moon.pkg` 为主程序引入 `moonbitlang/core/async/fs`。
- **关键决策**：不把 Skill/Rules 内容复制成第二份源码常量，也不写入 data_dir，而是把仓库文件作为唯一事实源，通过 `OPFORGE_AGENT_ROOT`/`cwd` 定位；资源读取只接受两类固定前缀，文件名必须为 `knowledge/` 下扁平安全 `.md`，id 复用知识 ID 校验，未知/不安全 URI 一律 `-32002`；`resources/list` 先持久化（id 升序）再随包（文件名升序），缺失 `knowledge/` 或目录不可读时返回空列表而不失败；`prompts/get` 的 `arguments` 仅接受省略/null/`{}`，拒绝非空与非法类型，避免未声明参数被静默忽略；未实现订阅、分页、模板提示词与 Sampling，保持有界范围。
- **边界与影响**：MCP 仍仅 stdio；Resources 无订阅通知、`listChanged`、分页 cursor、模板列表与二进制 Blob；Prompts 固定两项且无参数、无缓存；随包知识资源与提示词依赖 `OPFORGE_AGENT_ROOT`/cwd 指向仓库根，未配置时持久化资源仍可用但随包列表为空、`prompts/get` 返回 `-32603`；每次 `resources/list` 实时扫描目录。既有 13 工具、`tools/list`、协议协商、知识 schema 与 `SCHEMA_VERSION="1.0"` 保持兼容；`mcp.json` 示例新增 `cwd` 与 `env.OPFORGE_AGENT_ROOT`。

### 0.6.2 Agent 工作流与网关对齐

- **问题与约束**：0.6.1 已有本地知识、RAG、MCP Resources/Prompts，但知识库只能通过 MCP 读写，且缺少从自然语言目标到可运行流水线的受控入口；同时建议需要可追溯证据、确定性结果与 HTTP/MCP 一致行为，不引入 LLM/外部依赖且不改变既有校验/运行语义。
- **设计过程**：在 `shared/workflow.mbt` 定义请求/响应与证据模型，完成目标校验、英文停用词过滤与知识分词复用、Active 算子相关性打分（Builtin 优先、id 决胜）、必填无默认参数合法值合成、已保存流水线组合挖掘过滤与草案线性流水线构造；在 `runtime/workflow.mbt` 分页聚合活跃算子、读取流水线并调用本地 RAG，输出给后端与 MCP 共用。后端新增 `POST /api/v1/pipelines/suggest` 与知识库 `GET/POST /api/v1/knowledge`、`POST /api/v1/knowledge/search`、`GET /api/v1/knowledge/{id}`；CLI 新增 `pipeline suggest` 与 `knowledge ingest|search|list|get`；MCP 新增第 14 个工具 `suggest_pipeline`。
- **关键决策**：建议器保持只读，草案不自动保存，必须经 `validate_pipeline` / `pipeline validate` 后再运行；证据分为算子匹配、组合挖掘与 RAG 三类并在缺失时给出 `warnings`；组合仅采纳全部活跃且与目标相关的有序组合；HTTP、MCP、CLI 复用同一运行时入口，e2e 直接比对 HTTP 与 MCP 返回 `data` 逐字段相等；知识 REST/CLI 复用 MCP 同一 `@runtime` 实现与存储，保证字段校验和错误语义一致。
- **边界与影响**：推荐是本地启发式而非语义规划，合成参数是保守合法值，运行前需人工审阅；不提供 LLM、Embedding、自动保存草案、知识删除/分页/后台索引；既有 13 个 MCP 工具、Resources/Prompts、全部算子/流水线与运行 API、`SCHEMA_VERSION="1.0"` 保持兼容；新增 REST/CLI/MCP 接口均为 additive。

### 0.6.3 可选模型适配与混合检索

- **问题与约束**：0.6.2 的知识能力只有词法检索，既不能基于证据直接回答，也无法在不引入默认外部依赖的前提下尝试语义召回；同时 LLM 适配必须显式启用、可拔插，未配置密钥时纯本地行为与旧 API 不能变化。
- **设计过程**：在 `shared/model.mbt` 定义 `KnowledgeAnswerRequest`/`KnowledgeAnswer`/`KnowledgeHybridSearchRequest` 及校验、确定性 64 维 hashed embedding、相似度、抽取式回答与引用上下文；在 `shared/knowledge.mbt` 新增 `search_knowledge_documents_hybrid`，融合词法分与 `alpha * 4.0 * dense`；在 `runtime/knowledge_model.mbt` 增加环境配置加载、OpenAI-compatible `/chat/completions` 请求构造与响应解析、无命中/未配置本地回退，以及 `answer_knowledge_question`/`search_knowledge_hybrid`。后端新增 `POST /api/v1/knowledge/answer` 与 `/hybrid-search`；MCP 新增 `knowledge_answer`、`knowledge_hybrid_search`（工具面 14→16）；CLI 新增 `knowledge answer|hybrid-search`。
- **关键决策**：外部适配器只在 `OPFORGE_LLM_PROVIDER=openai-compatible` 且 `OPFORGE_LLM_BASE_URL`/`OPFORGE_LLM_MODEL` 合法时启用，未配置直接返回带 `warnings` 的 `local-extractive` 抽取式回答；外部请求/响应错误返回 `INTERNAL_ERROR`，不静默降级；混合检索独立成路由/工具，不改变既有 `knowledge_search`，`alpha=0` 可退化为纯词法；本地 embedding 只用确定性哈希特征（词 token + ASCII 3-gram），跨 target 可复现。
- **边界与影响**：本地 embedding 非语义模型，无向量库/ANN/外部 Embedding 服务；外部 LLM 仅非流式 `/chat/completions`，无工具调用、重试与多 Provider SDK；既有知识检索、14 个既有工具（9 平台 + 4 知识 + `suggest_pipeline`）、REST/CLI 与 `SCHEMA_VERSION="1.0"` 保持兼容；新增接口、工具与 CLI 均为 additive。

### 0.7.0 知识库生命周期治理

- **问题与约束**：0.6.x 知识库只能整表读取和增改、无法删除单条文档，也缺少分页/标签过滤，语料增长后客户端需拉取全部文档且无法轮换过期条目；同时必须保持旧 `GET /api/v1/knowledge`、无参 `knowledge_list` 与 `SCHEMA_VERSION="1.0"` 行为不变，避免破坏已有 Agent/CLI。
- **设计过程**：在 `shared/knowledge.mbt` 定义 `KnowledgeListOptions`/`KnowledgeListPage` 与边界校验、纯函数 `paginate_knowledge_documents`（先按 tag 精确过滤再稳定切片，返回 `total`/`has_more`）；在 `runtime/knowledge_store.mbt` 新增 `list_knowledge_page` 与数据目录锁内 `delete_knowledge_document`（校验 id、缺失 404、删除并返回被删文档）。后端新增 `GET /api/v1/knowledge/page` 与 `DELETE /api/v1/knowledge/{id}`，`page` 作为保留字；MCP `knowledge_list` 加可选 `page`/`page_size`/`tag`（无参数保持旧数组，任一存在返回分页对象），新增 `knowledge_delete`（工具面 16→17）；CLI 新增 `knowledge list --page/--page-size/--tag`（无选项保持旧路径/格式）与 `knowledge delete`。e2e 增加分页 HTTP/MCP 逐字段一致、删除后 GET/重复删除 404、检索清理与删除后 MCP Resource 返回 `-32002`。
- **关键决策**：分页/过滤不改变旧端点响应类型，新增专用 `/page` 路由与「有参数才返回分页对象」的 MCP 契约以保持 additive；分页与删除均为确定性、离线、无索引缓存的内存/磁盘操作，删除沿用数据目录锁避免与并发写冲突；删除只影响后续读取，已保存流水线/运行中的 RAG 证据快照不回溯修改；删除后检索/回答/Resources 因每次读盘而自然一致，无需额外缓存失效机制。
- **边界与影响**：提供单条删除与标签精确过滤分页，仍无批量删除/清空、删除确认、更新历史/版本、全文过滤、配额与后台索引缓存；`page` 保留为路由字。工具面 17（9 平台 + 7 知识 + `suggest_pipeline`）；旧 REST/CLI/MCP 无参数行为、既有 16 工具与 `SCHEMA_VERSION="1.0"` 保持兼容；新增接口/工具/CLI 均为 additive。

### 0.7.1 知识库批量删除与统计

- **问题与约束**：0.7.0 只提供单条 DELETE 删除，客户端清理多文档需逐条请求且无法获知哪些 id 缺失；Agent 也无法在不拉取全部文档的情况下得到文档/分块/标签规模。批量操作必须避免部分规则失败导致误删，同时保持旧 `GET /api/v1/knowledge`、无参 `knowledge_list`、单条删除与 `SCHEMA_VERSION="1.0"` 兼容。
- **设计过程**：在 `shared/knowledge.mbt` 新增 `MAX_KNOWLEDGE_BATCH_DELETE=100`、`KnowledgeBatchDeleteRequest`/`KnowledgeBatchDeleteResult`、`validate_knowledge_batch_delete_ids`（数量 1..100、逐项严格 id、拒绝重复，且不做 trim）、`KnowledgeTagSummary`/`KnowledgeStats` 与 `summarize_knowledge_documents`（同一文档重复 tag 只计一次、tag 字典序升序）。`runtime/knowledge_store.mbt` 新增 `batch_delete_knowledge_documents`（先校验，再在单次 `with_data_lock` 内按请求顺序读取/删除，缺失 id 收集到 `missing_ids`，其他错误直接返回）与 `get_knowledge_stats`（复用 `list_knowledge_documents` 跳过损坏项后汇总）。后端新增 `POST /api/v1/knowledge/batch-delete` 与 `GET /api/v1/knowledge/stats`，并将 `stats`/`batch-delete` 设为知识保留字；MCP 新增 `knowledge_batch_delete(ids)`（数组 schema `minItems=1`/`maxItems=100`）与 `knowledge_stats`（空 schema，拒绝未知字段），工具面 17→19；CLI 新增 `knowledge batch-delete --ids a,b`（逗号分段 trim 后非空并本地校验）与 `knowledge stats`，定义人类输出格式。e2e 覆盖 CLI/HTTP 批量删除部分缺失、非human 输出、stats 前后收敛、非法重复 id、MCP/CLI 逐字段一致与删除后清理。
- **关键决策**：批量删除采用「结构校验全部先过、单次锁内逐项处理、缺失只报告不回滚」，既保证非法请求零副作用又允许幂等清理；不新增按标签批量删除/清空等更宽授权操作，控制危险面；统计作为列表读取的纯派生视图，不维护缓存/索引，保证与单删/批删实时一致；路由保留字与无参数 MCP stats 延续 `knowledge_list`/`knowledge_delete` 的 additive 风格。
- **边界与影响**：提供 1..100 批量删除与文档/分块/标签统计，仍无清空/按标签批量删除、回收站/确认、更新历史、全文过滤、配额与持久化索引；`stats`/`batch-delete` 保留为路由字不可作文档 id。工具面 19（9 平台 + 9 知识 + `suggest_pipeline`）；旧数组端点、无参 `knowledge_list`、单条删除与既有 schema 保持兼容；新增接口/工具/CLI 均为 additive。

### 0.7.2 知识库导出与导入

- **问题与约束**：0.7.x 已有知识库 CRUD、分页、批删与统计，但文档只存在单一 `<data_dir>/knowledge/<id>.json`，缺少可移植备份/跨实例迁移格式；Agent 需要把一组文档安全搬到另一实例，同时不能因坏包产生半导入状态，也不能破坏旧入口、`SCHEMA_VERSION="1.0"` 与已有 19 个工具。导出还要能按标签分组绕开单包 100 篇上限，导入需明确已有 id 是跳过还是覆盖。
- **设计过程**：在 `shared/knowledge.mbt` 新增 `KNOWLEDGE_BUNDLE_VERSION="1.0"`、`MAX_KNOWLEDGE_IMPORT_DOCUMENTS=100`、`KnowledgeExportBundle`/`KnowledgeImportRequest`/`KnowledgeImportResult`、`normalize_knowledge_tag_filter`（省略为 None，存在则 trim 后 1..64 字符）、`build_knowledge_export_bundle`（标签精确过滤、保持输入顺序）与 `validate_knowledge_import_bundle`（版本/计数/1..100 篇、逐文档 schema/合法 id/时间戳、以 ingest 规则重建 title/source/tags/content、校验 `chunk_count` 与包内 id 唯一，成功返回规范化文档）。`runtime/knowledge_store.mbt` 新增 `export_knowledge_bundle`（先校验标签，再复用列表读取按 id 升序打包）与 `import_knowledge_bundle`（先 shared 整包校验且失败不进入锁不写盘；单次 `with_data_lock` 内按包顺序处理，新 id 原子写入，已有 id 默认跳过或 `overwrite=true` 原子覆盖且可修复损坏同 id 文件）。后端新增 `GET /api/v1/knowledge/export[?tag=]` 与 `POST /api/v1/knowledge/import`，保留 `export`/`import` 路由字并区分非法/空标签、非法 JSON 与结构错误；知识路由按保留字分派抽成 `resolve_knowledge_reserved_route` 保持圈复杂度 ≤15。MCP 新增 `knowledge_export(tag?)` 与 `knowledge_import(bundle, overwrite?)`，工具面 19→21，新增 `opt_bool_field`、bundle 解码 helper 与严格参数白名单。CLI 新增 `knowledge export [--tag]` 与 `knowledge import --file [--overwrite]`，本地读取并解析导出包（兼容原始 bundle 与 `knowledge export --json` 输出的 `ApiResponse` 包装，便于直接重定向备份），构造 `KnowledgeImportRequest` 并定义人类输出；抽出 export/import 请求构建 helper 保持复杂度门禁。e2e 覆盖导出全部/标签过滤、跳过不改旧文档、覆盖还原、非法整包零写入、坏文件本地拒绝、MCP 导出/导入/跳过/恢复/错误与清理。
- **关键决策**：导入采用「整包先校验、单次锁内顺序应用、默认跳过、显式覆盖」——校验失败零副作用，默认模式避免误覆盖已有语料，覆盖模式支持备份恢复与修复损坏文件；顺序与计数全部由包内数组派生，不引入额外排序或半成功语义。导出按 id 升序且跳过损坏项，单包上限 100 篇以匹配批删/导入边界，超出由调用方用标签分组；`export`/`import` 保留为路由字延续既有 `/page`、`/stats`、`/batch-delete` 风格。CLI 导入兼容 API 包装与原始 bundle，使 `knowledge export --json` 文件可直接作为备份回灌；REST/MCP 直接传递 `KnowledgeExportBundle` 载荷保持契约单一。
- **边界与影响**：提供 1..100 篇可移植包的导出、整包校验与跳过/覆盖导入，仍无清空/按标签批量删除、回收站、更新历史/版本、全文过滤、配额管理、压缩/加密导出、多文件分片与后台索引缓存；`export`/`import` 保留为路由字不可作文档 id。工具面 21（9 平台 + 11 知识 + `suggest_pipeline`）；旧 REST/MCP/CLI 行为、既有 19 工具与 `SCHEMA_VERSION="1.0"` 保持兼容；新增接口/工具/CLI 均为 additive。

### 0.7.3 知识库按标签清理与清空

- **问题与约束**：0.7.0–0.7.2 已具备分页/标签过滤、单条删除、最多 100 个显式 id 的批量删除、统计与导出/导入，但清理某个标签下全部文档或清空整个知识库仍需客户端先分页遍历再分批删除；期间缺少统一的“预览命中 → 显式确认 → 单次锁内删除”语义，也没有对损坏 `.json` 的统一跳过口径，误删与部分清理风险高。同时必须保持旧知识 REST/MCP/CLI 行为、`SCHEMA_VERSION="1.0"`、`<data_dir>/knowledge/<id>.json` 布局与既有 21 个 MCP 工具兼容。
- **设计过程**：在 `shared/knowledge.mbt` 新增 `KnowledgePurgeRequest {tag?,dry_run?,confirm?}`、`KnowledgePurgeOptions {tag?,dry_run}`、`KnowledgePurgeResult {dry_run,tag?,matched_ids,deleted_ids,deleted_count,skipped_corrupt_count}` 与 `validate_knowledge_purge_request`（复用 `normalize_knowledge_tag_filter` 对 tag trim 并校验 1..64 字符；`dry_run`/`confirm` 缺省 false；非 dry-run 必须 `confirm=true`，否则 `VALIDATION_ERROR`）。`runtime/knowledge_store.mbt` 新增 `purge_knowledge_documents` 与私有 `KnowledgeScan`/扫描 helper：先 shared 校验且失败不进入锁不写盘；扫描 `knowledge/*.json` 时跳过加载失败条目并累计 `corrupt_count`、文档按 id 升序；`dry_run=true` 不加锁不删除，只返回命中 id、`deleted_ids=[]`、`deleted_count=0` 与损坏计数；实际删除在单次 `with_data_lock` 内重新扫描并按 tag 精确过滤或全量匹配，逐项 `@fs.remove(..., allow_missing=true)` 删除命中可读文档，删除失败返回 `INTERNAL_ERROR`。后端新增 `POST /api/v1/knowledge/purge` 路由、保留字 `purge`、`decode_knowledge_purge_request` 与 handler；非法 JSON 映射 `INVALID_JSON`，结构/标签/确认失败 `VALIDATION_ERROR`，非 POST 405。MCP 新增第 22 个工具 `knowledge_purge(tag?, dry_run?, confirm?)`（工具面 21→22，严格白名单与布尔类型校验），复用 runtime 返回与 REST 相同载荷并更新 instructions。CLI 新增 `knowledge purge [--tag] [--dry-run] [--confirm]`，解析阶段调用 shared 校验提前拒绝非法 tag 与未确认非 dry-run 调用、规范化 tag，构造 POST 请求并定义人类输出首行与 `target:`/`deleted:` 行；为控制复杂度抽取 `parse_knowledge_ingest` 与 `build_knowledge_page_request` 两个 helper。e2e 覆盖预览零删除、未确认拒绝、按标签清理、全量预览与清空、损坏文件跳过计数与保留、导出备份→清空→恢复及 HTTP/MCP/CLI 一致（MCP id 58–66）。
- **关键决策**：清理采用「默认安全、显式确认」——`dry_run=true` 允许无 confirm 仅预览，实际删除必须 `confirm=true`，把破坏性默认值反转；预览无锁无写盘，实际删除单次锁内重扫避免 TOCTOU；损坏文件不参与删除、只计数并保留，避免把不可读文件误当垃圾永久删除；按标签精确匹配与无 tag 全量清空共用同一结果模型与计数口径。MCP/CLI/REST 共用 shared 校验与 runtime 扫描/删除实现，避免三套语义；`purge` 保留为路由字延续 `/page`、`/stats`、`/batch-delete` 风格。为控制复杂度新增 CLI 解析与列表分页请求 helper，但不改旧命令行为。
- **边界与影响**：提供带 dry-run 预览与显式 confirm 的按标签清理/清空（损坏文件保留并计数），仍无回收站/恢复、更新历史/版本、全文过滤、配额管理、压缩/加密导出、多文件分片与后台索引缓存；`purge` 为路由字不可作文档 id。工具面 22（9 平台 + 12 知识 + `suggest_pipeline`）；旧 REST/MCP/CLI 行为、既有 21 工具与 `SCHEMA_VERSION="1.0"` 保持兼容；新增接口/工具/CLI 均为 additive。

---

## 8. 跨版本设计方法与受控修订

### 8.1 反复验证有效的设计方法

1. **契约先行、单一事实来源**：`shared` 冻结模型与 JSON 形状，`.mbti` diff 是公共接口变化的审查入口；跨包变更默认 additive，破坏性变更必须在 CHANGELOG 显式记录并给出迁移说明。
2. **纯逻辑下沉、IO 隔离**：`core` 和 `shared` 保持纯函数与可注入存储接口（`OperatorStore` trait、运行状态机、计划分层、组合挖掘），`runtime` 实现文件、进程、锁和迁移，backend/MCP/CLI 只做协议适配；这让测试与变异主要落在可快速复跑的小函数上。
3. **持久化纪律**：快照写盘统一 `tmp + rename`，损坏或 schema 不兼容备份 `.corrupt` 并返回结构化错误；变更入口统一走锁内 RMW；格式迁移必须经过迁移框架并校验终态版本，不静默改格式。
4. **渐进式门禁**：新观测先告警积累证据再升阻断；每 Sprint 检查复杂度 ≤15、业务覆盖 floor 80%、cΔ 变更覆盖、定向变异、e2e，并把偏差写进质量报告。
5. **边界显式化**：每个版本把「本版明确不做」写入规格、CHANGELOG、已知问题或最终摘要；未具备生产条件的能力（远程派发、鉴权、流水线级输出重命名等）不夸大宣称。

### 8.2 关键转折与受控修订

| 版本 | 触发 | 处理 |
| --- | --- | --- |
| `0.1.6` | `start_step` 尝试计数方向错误导致重试异常 | 修复并补回归 |
| `0.1.9` | 未来 `schema_version` 数据缺字段被误判为损坏 | 先从原始 JSON 提取版本并优先返回含 schema_version 的错误 |
| `0.2.3` | C2 与外部适配排序冲突 | 重新评估依赖：C2 守卫未来格式变更而非外部接入前置，顺延至 0.2.5 |
| `0.2.5 → 0.2.6` | cΔ WORKTREE 对未跟踪新文件不可见 | 0.2.6 以 intent-to-add + finally 还原修复，并做探针证伪与 self-test |
| `0.3.1` | 变异 first-N 会被旧文件候选淹没 | 把 RMW 实现抽成独立 `operator_rmw.mbt` 后再抽样 |
| `0.3.2` | CLI 校验响应不可解码被静默当成「有效」 | 显式改为 `Result` 与 `INVALID_RESPONSE`，同步台账与契约说明 |
| `0.3.3` | AC7 要求生成算子串联，与 DSL 全局唯一输出名冲突 | 受控修订 e2e：生成算子接内置 `text.length`，串联能力登记为边界；同步修正计划中 `params` Optional 假设 |
| `0.3.4` | e2e 环境未注册 `echo` | 改用已注册的 `python.word_count → text.length` 两条流水线，并记录到质量报告 |
| `0.3.5` | 回环 e2e 暴露 Int64/Content-Type/None 字段三处协议细节；既有 e2e 读快照竞态 | 修参考 Worker 与 e2e 断言、补协议文档；fresh reader backend 从磁盘读取校验 |
| `0.4.0` | e2e 租约初设 150ms 过紧，1000ms 在共享负载下仍超时；PowerShell 批量替换版本号破坏 `moon.mod` 与源文件编码 | 租约最终放宽到 5000ms（`lease-retry` sleep 5.2s）并重跑 e2e exit 0；回滚后改用编辑工具逐处改版本并核对 BOM/换行 |
| `0.5.0` | 0.3.3 遗留边界 #47：生成脚本固定 `output.txt` 导致两个生成算子无法直接串联 | 增加可选 `output_name`（默认 `output.txt`、严格扁平文件名校验）并在 e2e 新增直接串联场景；不改 DSL/执行引擎/`SCHEMA_VERSION`，旧请求与旧流水线零回归 |
| `0.6.0` | Agent 能力交付需要知识与引用证据，但项目坚持无外部依赖与原生 MoonBit | 新增本地知识库与确定性词法 RAG、MCP 四工具、Skill/Rules/知识库交付包；不引入向量库/Embedding/LLM，既有 9 工具零回归 |
| `0.6.1` | 标准 MCP 客户端只能调工具，知识/Skill/Rules 缺少能力发现与资源读取入口 | 新增 `resources/list|read` 与 `prompts/list|get`，能力协商 additive；URI 仅两类白名单、扁平安全文件名、无参数提示词；既有 13 工具与知识 schema 零回归 |
| `0.6.2` | 知识库仅 MCP 可访问，且缺少从目标到可运行流水线的证据驱动入口 | 新增共享建议器与运行时编排、`POST /api/v1/pipelines/suggest`/MCP `suggest_pipeline`/CLI `pipeline suggest`，知识 REST/CLI 与 MCP 共用实现；e2e 贯通建议→校验→运行并校验 HTTP/MCP 逐字段一致 |
| `0.6.3` | 知识能力只有词法检索与证据片段，缺少可拔插模型适配与融合召回，且需避免默认外部依赖 | 新增显式配置 LLM 适配层与本地 `local-extractive` 回退、确定性本地 hashed embedding 混合检索、REST/MCP/CLI 三形态及 HTTP/MCP 一致性 e2e；既有词法检索与 14 工具零回归 |
| `0.7.0` | 知识库只能整表读取和增改，无单条删除/分页过滤，语料增长后无法治理 | 新增分页/标签过滤与锁内单条删除，新增 `/knowledge/page`、`DELETE /knowledge/{id}`、MCP `knowledge_delete` 与 CLI 选项；保留旧数组端点与 schema，e2e 校验分页一致与删除后检索/Resources 清理 |
| `0.7.1` | 批量清理需逐条 DELETE 且 Agent 无法快速获知文档/分块/标签规模 | 新增单次锁内批量删除（1..100 唯一 id、部分缺失报告）与实时统计，`/knowledge/batch-delete`、`/knowledge/stats`、MCP 两工具（17→19）与 CLI 两命令；非法/重复/空 ids 先校验零删除，保留旧端点与 schema |
| `0.7.2` | 知识文档缺少可移植备份/迁移格式，坏包或重复 id 易造成半导入；CLI `--json` 导出与导入文件格式需打通 | 新增 1..100 篇可移植文档包、整包校验与单次锁内默认跳过/可选覆盖导入，`/knowledge/export`、`/knowledge/import`、MCP 两工具（19→21）与 CLI 两命令；CLI 导入同时接受原始 bundle 与 `--json` API 包装；非法整包不进入锁零写入，保留旧入口与 schema |
| `0.7.3` | 清理某个标签下全部文档或清空整个知识库需要客户端分页遍历再分批删除；缺少预览、显式确认与损坏文件统一跳过口径，误删风险高 | 新增 `KnowledgePurgeRequest`/`KnowledgePurgeResult` 与 `POST /api/v1/knowledge/purge`、MCP `knowledge_purge`、CLI `knowledge purge [--tag] [--dry-run] [--confirm]`；dry-run 只预览不写盘不加锁，实际删除必须 `confirm=true`，单次锁内重扫并删除命中可读项，损坏文件跳过计数且保留；工具面 21→22，保留旧入口与 schema |

### 8.3 维护规则

- 新增版本发布后，在 §1.1 增加一行并在对应 `0.x` 章节追加条目，结构保持「问题与约束 / 设计过程 / 关键决策 / 边界与影响」四要素，不重写既有版本的历史结论。
- 每个条目只链接对应规格包 `plan.md`、Sprint 文档或质量报告；完整字段与验收证据以规格包 `spec.md` / `verification.md` 为准。
- 设计过程出现受控修订时，同步更新对应规格包、CHANGELOG、质量报告与本文 §8.2。