# opforge 迭代路线图（0.1.x）

> 起始基线：`v0.1.0`（现有空模板）  
> 目标版本：`v0.1.9`（0.1.x 稳定版 / 可演示 MVP）  
> 迭代节奏：9 个 Sprint，每个 Sprint 2 周，共 18 周  
> 当前进度：0.1.x 已收口（`v0.1.10` 已发布）；0.2.x 进行中（见 [roadmap-0.2.md](roadmap-0.2.md)）  
> 关联文档：[测试系统规范](docs/testing-system.md) · [0.2.x 路线图](roadmap-0.2.md)

---

## 0. 开发流程：SDD（规格驱动开发）

本项目采用 SDD 流程开发，完整流程、门禁与目录规范见 [docs/sdd.md](docs/sdd.md)。测试体系建设遵循《测试系统理论》，落地规范见 [docs/testing-system.md](docs/testing-system.md)。

- 项目章程：[specs/constitution.md](specs/constitution.md)
- 模板：`specs/templates/`
- 第一个迭代规格包：[specs/001-sprint-0.1.1-fullstack-skeleton/spec.md](specs/001-sprint-0.1.1-fullstack-skeleton/spec.md)
- 第二个迭代规格包：[specs/002-sprint-0.1.2-domain-protocol/spec.md](specs/002-sprint-0.1.2-domain-protocol/spec.md)（协议文档：[docs/protocol.md](docs/protocol.md)）
- 第三个迭代规格包：[specs/003-sprint-0.1.3-operator-registry/spec.md](specs/003-sprint-0.1.3-operator-registry/spec.md)（接口文档：[docs/api-operators.md](docs/api-operators.md)）
- 第四个迭代规格包：[specs/004-sprint-0.1.4-pipeline-planning/spec.md](specs/004-sprint-0.1.4-pipeline-planning/spec.md)（DSL 文档：[docs/pipeline-dsl.md](docs/pipeline-dsl.md)）
- 第五个迭代规格包：[specs/005-sprint-0.1.5-execution-engine/spec.md](specs/005-sprint-0.1.5-execution-engine/spec.md)（执行文档：[docs/execution.md](docs/execution.md)）
- 第六个迭代规格包：[specs/006-sprint-0.1.6-api-cli/spec.md](specs/006-sprint-0.1.6-api-cli/spec.md)（接口文档：[docs/api.md](docs/api.md)）
- 第七个迭代规格包：[specs/007-sprint-0.1.7-web-console/spec.md](specs/007-sprint-0.1.7-web-console/spec.md)（手测清单：[docs/web-manual-test.md](docs/web-manual-test.md)）
- 第八个迭代规格包：[specs/008-sprint-0.1.8-mcp-server/spec.md](specs/008-sprint-0.1.8-mcp-server/spec.md)（接入文档：[docs/mcp.md](docs/mcp.md)）
- 第九个迭代规格包：[specs/009-sprint-0.1.9-hardening/spec.md](specs/009-sprint-0.1.9-hardening/spec.md)（安全审计：[docs/security.md](docs/security.md)，性能基线：[docs/performance.md](docs/performance.md)，已知问题：[docs/known-issues.md](docs/known-issues.md)）
- 每个 Sprint 开始前完成 `Specify → Clarify → Plan → Tasks`，达到 `Tasks Ready` 后按 `tasks.md` 实现与验收。
- 每个 Sprint 结束生成质量报告：`docs/quality/sprint-0.1.N.md`（模板 `docs/templates/sprint-quality-report.md`）。

---

## 1. 0.1.x 定位

`opforge` 的长期目标是「通用异构数据处理算子库 + 智能编排 + 多形态交付」。  
`0.1.x` 不追求算子数量与 GPU 性能，而是验证并打通**最小闭环**：

1. 用 MoonBit 单仓库全栈开发，前后端共享数据类型与校验协议。
2. 打通「算子注册 → 流水线编排校验 → 调度执行 → 多形态访问」主干链路。
3. 以 **API / CLI / Web / MCP** 四种形态同时交付一个可演示的 MVP。
4. 建立可复用的工程规范、测试体系与发布流程，为 `0.2.x` 接入外部算子与异构调度打地基。

### 1.1 范围边界

**In scope（0.1.x 必须完成）**

- MoonBit 单模块全栈骨架（`shared` / `core` / `runtime` / `backend` / `frontend` / `cmd` / `mcp`）
- 算子描述协议、参数 Schema、流水线 DSL、运行状态模型
- 算子注册表与生命周期管理（草稿 / 启用 / 废弃）
- 流水线校验与执行计划生成（DAG、拓扑排序、参数校验）
- 本地执行引擎 MVP（子进程算子适配、日志、超时、取消、重试）
- REST API、CLI、Rabbita Web 控制台、MCP 服务端
- 内置示例算子（进程内 + 子进程适配各至少 1 个）与端到端演示
- 测试、CI、版本发布与文档规范

**Out of scope（明确推迟到 0.2.x 及之后）**

- 250+ 原子算子实际接入
- CUDA / GPU 真实调度与加速
- 算子自动生成、组合子挖掘
- 多租户、鉴权、计费、分布式集群、远程 Worker
- 复杂可视化 DAG 拖拽编辑器（0.1.x 以 JSON 编辑 + 校验 + 运行为主）

---

## 2. 目标架构与包规划

```text
opforge/
├── moon.mod                  # module: walkzzz/opforge
├── moon.pkg                  # 根包（保留为轻量门面/兼容入口）
├── shared/                   # 领域模型、协议、错误码、纯校验（target 无关）
├── core/                     # 注册表、流水线校验/规划、运行状态机（纯逻辑，易测）
├── runtime/                  # native：文件持久化、子进程 Worker 适配、日志
├── backend/                  # native：HTTP API 服务（async/http）
├── frontend/                 # js：Rabbita Web 控制台
├── cmd/main/                 # native：opforge CLI
├── mcp/                      # native：MCP 服务端（stdio / JSON-RPC）
├── examples/                 # 示例算子与流水线定义
├── docs/                     # 架构说明、ADR、API/MCP 使用文档
├── sprints/                  # 各 Sprint 迭代计划
├── Makefile                  # 统一开发/验证入口
├── CHANGELOG.md              # 版本变更记录
└── roadmap.md
```

**分层依赖原则**

- `shared`：零业务依赖，前端与后端共同 import。
- `core`：只依赖 `shared`，纯逻辑 + 可注入存储接口，禁止直接做 IO。
- `runtime`：实现 `core` 定义的存储 / Worker 接口，允许 native IO 与子进程。
- `backend` / `mcp` / `cmd`：组合 `core` + `runtime`，对外暴露协议。
- `frontend`：只依赖 `shared` 与浏览器 API，不依赖 native 包。

**target 配置**

- `moon.mod`：`preferred_target = "native"`，`supported_targets = "+wasm+wasm-gc+js+native"`
- `shared` / `core`：target 无关
- `frontend`：`supported_targets = "js"`，依赖 `moonbit-community/rabbita`（固定版本）
- `backend` / `runtime` / `cmd` / `mcp`：`supported_targets = "native"`

---

## 3. 版本管理规范（0.1.x）

### 3.1 版本号与发布节奏

采用「每个 Sprint 一个版本」的节奏，`0.1.x` 的 `x` 即 Sprint 序号：

| 版本 | Sprint | 主题 | 发布类型 |
| --- | --- | --- | --- |
| `0.1.0` | 基线 | 空模板基线，打 tag 留档 | 基线 |
| `0.1.1` | Sprint 1 | 工程地基与全栈骨架 | minor |
| `0.1.2` | Sprint 2 | 共享领域模型与协议 | minor |
| `0.1.3` | Sprint 3 | 算子注册表 | minor |
| `0.1.4` | Sprint 4 | 流水线校验与执行计划 | minor |
| `0.1.5` | Sprint 5 | 执行引擎 MVP 与 Worker 适配 | minor |
| `0.1.6` | Sprint 6 | 完整 REST API 与 CLI | minor |
| `0.1.7` | Sprint 7 | Rabbita Web 控制台 | minor |
| `0.1.8` | Sprint 8 | MCP 服务端 | minor |
| `0.1.9` | Sprint 9 | 安全加固、性能基线与 0.1.x 稳定版 | 稳定版 |

规则：

- 开发期 `moon.mod` 保持上一个已发布版本号；仅在发布 PR 中提升为目标版本号（避免未发布代码冒用版本号）。
- 每次发布创建附注 tag：`v0.1.N`，并同步更新 `CHANGELOG.md`。
- 紧急修复：从对应 tag 切 `hotfix/0.1.N-xxx`，发布 `0.1.N-hotfix.K`，并在下一个 Sprint 版本中合入；不跳过 Sprint 版本号。
- 任何版本都必须满足：`main` 分支可构建、全量测试通过、可演示对应 Sprint 的验收场景。

### 3.2 分支与提交规范

- 主干开发：`main` 始终可发布；每个 Sprint 可建 `sprint/0.1.N` 集成分支（多人协作时使用）。
- 功能分支：`feat/<scope>-<short-desc>`、`fix/<scope>-<short-desc>`、`chore/...`、`docs/...`。
- 合并方式：Squash merge 到 `main`，PR 标题遵循 Conventional Commits：
  - `feat(shared): add pipeline definition model`
  - `fix(backend): return 400 on malformed json`
  - `feat(api)!: rename /runs to /jobs`（`!` 或 `BREAKING CHANGE:` footer 标记破坏性变更）
- PR 必须关联 Sprint 任务 ID（如 `S2-T3`）与对应 Sprint 文档。

### 3.3 兼容性与变更管理

- `0.x` 允许破坏性变更，但必须显式记录：
  - PR 标注 `BREAKING CHANGE`，说明迁移方式；
  - `CHANGELOG.md` 的 `Breaking` 小节逐条列出；
  - 公共 API 以 `moon info` 生成的 `.mbti` diff 为准，评审时重点检查。
- 弃用策略：公共 API / CLI 参数 / API 字段先标记 deprecated，至少保留 1 个版本后移除。
- 协议与持久化数据必须携带 `schema_version` 字段；加载旧版本数据时提供迁移函数或给出明确错误，禁止静默损坏。
- API 路径统一前缀 `/api/v1`；MCP 工具名与参数保持向后兼容，新增字段可选。

### 3.4 发布流程（每个 Sprint 结束时执行）

- [ ] 确认 Sprint 验收标准全部勾选
- [ ] `moon check --deny-warn --target all` 通过
- [ ] `moon test --deny-warn --target all` 通过
- [ ] `moon info && moon fmt` 后检查 `.mbti` diff 符合预期
- [ ] `make coverage` 与 `make complexity` 执行完成，无复杂度违规
- [ ] 按 Sprint 范围执行 `make mutation`，记录变异得分与存活变异
- [ ] 生成 `docs/quality/sprint-0.1.N.md`（状态向量、覆盖率、复杂度、变异、缺陷闭环、调整项）
- [ ] 更新 `CHANGELOG.md`（Added / Changed / Fixed / Breaking）
- [ ] 发布 PR 提升 `moon.mod` 版本号
- [ ] 打 tag `v0.1.N` 并记录发布说明
- [ ] 使用推送脚本推送提交与标签（Windows：`.\scripts\push.cmd --dry-run` 后 `.\scripts\push.cmd`；Linux/macOS：`sh scripts/push.sh`）
- [ ] 在 `main` 上复验一次构建与端到端演示脚本

### 3.5 质量门禁（Definition of Done）

- 代码块遵循 `///|` 分隔与项目编码规范，`moon fmt` 后无 diff。
- `moon check --deny-warn --target all` 零警告零错误。
- `moon test --deny-warn --target all` 全通过；新增逻辑具备单元测试。
- 涉及跨层链路的功能具备端到端测试或脚本验证。
- 单函数圈复杂度 ≤ 15（`make complexity`）；超阈值必须拆分或评审记录。
- 新增/修改核心逻辑行覆盖率目标 ≥ 80%（`moon coverage analyze`）；覆盖率缺口与变异存活项进入补测/重构清单。
- 每个缺陷修复附回归测试；出现的 Flaky 用例必须隔离并登记（`#skip("quarantine: ...")`）。
- 公共 API 有文档注释；用户可见行为变更同步更新 README / docs。
- 无硬编码路径、密钥或调试残留；外部输入有边界校验。
- PR 至少 1 人评审（单人项目则自查清单 + CI 全绿）。

---

## 4. Sprint 总览

| Sprint | 版本 | 周期 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- | --- |
| [Sprint 1](sprints/sprint-0.1.1.md) | `0.1.1` | W1–W2 | 工程地基与全栈骨架 | `shared`/`core`/`backend`/`frontend`/`cmd` 骨架，health 链路贯通，Makefile + CI | 前端页面能调通后端 health 接口，全 target check/test 通过 |
| [Sprint 2](sprints/sprint-0.1.2.md) | `0.1.2` | W3–W4 | 共享领域模型与协议 | 算子描述、参数 Schema、流水线 DSL、运行模型、错误码、JSON 契约 | 所有模型 JSON 往返测试通过，错误模型统一 |
| [Sprint 3](sprints/sprint-0.1.3.md) | `0.1.3` | W5–W6 | 算子注册表 | 注册 CRUD、版本与生命周期、筛选、持久化、API | 可注册/查询/废弃算子，重启后数据仍在 |
| [Sprint 4](sprints/sprint-0.1.4.md) | `0.1.4` | W7–W8 | 流水线校验与执行计划 | DAG 校验、拓扑排序、参数/能力校验、可读错误报告 | 合法/非法流水线用例全部覆盖，输出执行计划 |
| [Sprint 5](sprints/sprint-0.1.5.md) | `0.1.5` | W9–W10 | 执行引擎 MVP 与 Worker 适配 | 运行状态机、顺序执行、子进程适配、日志、超时/取消/重试 | 示例流水线可通过 API 成功运行并查看日志 |
| [Sprint 6](sprints/sprint-0.1.6.md) | `0.1.6` | W11–W12 | 完整 REST API 与 CLI | 流水线/运行 API 完整化、CLI 全命令、JSON 输出与退出码 | CLI 完成「注册→校验→运行→查日志」全流程 |
| [Sprint 7](sprints/sprint-0.1.7.md) | `0.1.7` | W13–W14 | Rabbita Web 控制台 | 算子目录、流水线编辑校验、运行列表与日志详情 | 浏览器完成端到端演示，不依赖命令行 |
| [Sprint 8](sprints/sprint-0.1.8.md) | `0.1.8` | W15–W16 | MCP 服务端 | MCP 工具：列算子、校验、运行、查状态、取消 | 标准 MCP 客户端完成握手与全流程工具调用 |
| [Sprint 9](sprints/sprint-0.1.9.md) | `0.1.9` | W17–W18 | 加固与 0.1.x 稳定版 | 安全、性能基线、文档、发布流水线、缺陷收敛 | 四种形态端到端演示通过，CI 全绿，tag `v0.1.9` |

---

## 5. 里程碑

- **M1 全栈可运行（0.1.2）**：工程骨架 + 共享契约，前端/后端/CLI 可通信。
- **M2 领域核心可用（0.1.4）**：算子注册表 + 流水线校验/规划，纯逻辑闭环。
- **M3 可执行（0.1.5）**：流水线真实跑起来，具备运行记录与日志。
- **M4 多形态交付贯通（0.1.8）**：API / CLI / Web / MCP 四种形态均可完成主流程。
- **M5 0.1.x 稳定版（0.1.9）**：安全与质量加固，文档齐备，可对外演示与试用。

---

## 6. 测试与验证策略

| 层 | 方式 | 重点 |
| --- | --- | --- |
| `shared` / `core` | 单元测试（白盒 + 黑盒），黄金样例 | JSON 往返、校验规则、拓扑排序、状态机 |
| `runtime` | 临时目录测试、子进程夹具 | 原子写入、命令参数构造、超时与取消、日志采集 |
| `backend` | Handler 级测试 + 启动服务后的 HTTP 端到端脚本 | 状态码、错误码、边界输入、并发请求 |
| `frontend` | update 逻辑单元测试 + `moon build --target js` | 状态更新、HTTP 结果渲染、错误提示 |
| `cmd` | 参数解析测试 + CLI 冒烟流程 | 退出码、`--json` 输出、错误信息 |
| `mcp` | JSON-RPC golden 测试 + 客户端集成 | 握手、`tools/list`、`tools/call`、错误映射 |
| 全局 | `make verify` / `make e2e` | 全 target 检查与测试、端到端演示脚本 |

测试原则：

- 遵循 [docs/testing-system.md](docs/testing-system.md) 的四层模型与双环反馈，测试目标是压缩质量不确定性而非追求零缺陷。
- 端到端测试使用内置示例算子与临时数据目录，不依赖外部网络与 Python 环境。
- 子进程适配测试使用跨平台可用的夹具（MoonBit 辅助程序或内置模拟命令），禁止依赖 shell 管道。
- 每个 Bug 修复必须补充回归测试；存活变异必须补测/重构或记录等价说明。
- 观测工具：`moon test`、`moon coverage analyze`、`moon run tools/quality --target native -- complexity`、`moon run tools/quality --target native -- mutation`。
- 质量记录：每 Sprint 产出 `docs/quality/sprint-0.1.N.md`，状态向量包括通过率 p、覆盖率 cΔ、缺陷密度 d、逃逸率 e、修复时长 τ、反馈时长 t_fb、Flaky 率 f。

**各 Sprint 测试系统重点**

| Sprint | 质量目标 |
| --- | --- |
| 1 | 建立 SDD/测试规范、统一门禁、覆盖率/圈复杂度/变异工具与首份质量报告 |
| 2 | 领域模型契约测试与 JSON 黄金样例；核心逻辑覆盖 ≥ 80%；复核变异存活项 |
| 3 | 注册表 CRUD/版本/生命周期/持久化错误路径测试；不变量测试 |
| 4 | DAG 校验与规划黄金用例、非法输入矩阵；性能边界 |
| 5 | 执行状态机、子进程超时/取消/失败路径；临时目录隔离；零 Flaky |
| 6 | REST API 契约测试与 CLI 全流程端到端；错误码覆盖 |
| 7 | 前端状态逻辑单测 + 浏览器主流程验证；构建产物检查 |
| 8 | MCP JSON-RPC golden 与客户端集成；错误映射覆盖 |
| 9 | 状态向量与健康度趋势、阈值校准、性能基线、发布质量收口 |

---

## 7. 主要风险与缓解

| 风险 | 影响 | 缓解措施 |
| --- | --- | --- |
| MoonBit 生态（Rabbita、async/http）仍快速演进 | 升级破坏、构建失败 | 固定依赖版本；核心逻辑隔离在 `shared`/`core`；CI 尽早发现 |
| 进程型 Worker 存在命令注入与路径穿越风险 | 安全漏洞 | 全程 argv 数组、禁用 shell；数据目录白名单；参数类型校验；Sprint 9 专项审计 |
| 评估报告范围过大导致 0.1.x 失控 | 延期、质量下降 | 严格 In/Out scope；GPU、自动生产、组合子挖掘全部推迟 |
| 前端与后端模型漂移 | 联调频繁出错 | 协议模型唯一来源 `shared`；前后端均从同一类型编解码 |
| 跨平台差异（native 子进程、路径） | 部分环境不可用 | 路径 API 统一抽象；CI 至少覆盖本地主平台；文档说明限制 |
| 单人开发验证不足 | 盲区累积 | 每个 Sprint 末尾执行固定验收集与演示脚本；提交前跑 `make verify` |

---

## 8. 0.1.x 发布完成标准（Exit Criteria）

`v0.1.9` 发布需同时满足：

- [x] `moon check --deny-warn --target all` 与 `moon test --deny-warn --target all` 全绿
- [x] 前端可构建并由后端静态托管；Web 控制台完成主流程
- [x] CLI 完成注册算子、校验流水线、启动运行、查看日志与状态、取消运行
- [x] MCP 服务通过标准 JSON-RPC 握手并暴露全部约定工具
- [x] API 文档、CLI 帮助、MCP 接入说明、快速开始文档齐全
- [x] 端到端演示脚本 `make e2e` 一键通过（含成功、校验失败、执行失败、超时、取消与 MCP 场景；脚本已更新，沙箱外/CI 复验见质量报告）
- [x] 安全自查清单全部通过（命令注入、路径穿越、请求体大小、超时、JSON 限制、内部错误脱敏）
- [x] 性能基线已记录（注册表查询、100 步流水线规划、并发运行数、日志吞吐）
- [x] 质量门禁：圈复杂度零违规；核心逻辑（`shared`/`core`）行覆盖率 ≥ 80%；变异得分达到当版阈值并记录趋势；Flaky 率 0
- [x] 每个 Sprint 质量报告齐全（`docs/quality/sprint-0.1.1.md`–`0.1.9.md`），状态向量与阈值校准完成
- [x] 无未关闭的 P0/P1 缺陷；已知问题在 `docs/known-issues.md` 登记
- [x] `CHANGELOG.md` 完整，tag `v0.1.9` 已创建

---

## 9. 0.1.x 之后展望

- **0.2.x**：外部算子适配生态（Python/CUDA/Data-Juicer 包装）、并行调度与 CPU/GPU 路由、Worker 注册与健康检查
- **0.3.x**：算子自动生产流水线、组合子挖掘、流水线模板与版本管理增强
- **0.4.x**：多用户与权限、远程 Worker、部署与可观测性
- **1.0**：协议与扩展接口稳定，支持第三方算子包分发

0.1.x 已收口（稳定版 `v0.1.9` + 加固版 `v0.1.10`）。0.2.x 路线图见 [roadmap-0.2.md](roadmap-0.2.md)，Sprint 文档目录 `sprints-0.2/`（当前：Sprint 10 并行调度 MVP，`v0.2.1`）。
