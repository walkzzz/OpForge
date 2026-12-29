# SDD（Spec-Driven Development）开发流程

本文档定义 opforge 的规格驱动开发流程。所有功能开发遵循：

**Constitution（章程）→ Specify（规格）→ Clarify（澄清）→ Plan（技术方案）→ Tasks（任务拆解）→ Implement（实现）→ Verify & Release（验证与发布）**

开发计划与版本节奏见 [roadmap.md](../roadmap.md)，每个 Sprint 对应一份独立规格包。

---

## 1. 核心原则

1. **规格先行**：先明确「为什么做、做什么、如何验收」，再决定「怎么做」，最后拆任务写代码。没有规格与任务 ID 的代码不进入主干。
2. **单一事实来源**：前后端共享的类型与协议只定义在 `shared`，禁止在实现层复制粘贴契约。
3. **可验证**：每条需求（FR/NFR）必须能映射到验收场景（AC）与自动化测试或演示步骤。
4. **可追溯**：需求 → 任务 → 提交 → 测试 → 版本变更全链路可追踪（`US-xxx`、`FR-xxx`、`Txxx`、`Sx-Ty`）。
5. **小步垂直切片**：优先交付端到端可演示的最小能力，再迭代扩展；每个 Sprint 结束必须可演示。
6. **自动化门禁**：`moon check --deny-warn --target all`、`moon test --deny-warn --target all`、格式与接口 diff 检查作为合并前提；复杂度、覆盖率与变异测试按 [docs/testing-system.md](testing-system.md) 分阶段纳入门禁。
7. **范围克制**：规格中明确写出 Out of scope；新增范围必须更新规格并重新评审。
8. **质量闭环**：按《测试系统理论》执行四层模型与双环反馈；每个 Sprint 产出质量报告，缺陷修复必须补回归测试，存活变异与覆盖率缺口必须回流为测试或重构任务。

---

## 2. 阶段与出口门禁

| 阶段 | 输入 | 产出 | 出口门禁 |
| --- | --- | --- | --- |
| G0 Constitution | 项目目标与长期约束 | `specs/constitution.md` | 原则、技术底线、质量门禁明确 |
| S1 Specify | 产品需求 / roadmap / Sprint 主题 | `spec.md` | 范围、用户故事、FR/NFR、验收场景完整，无 TBD |
| S2 Clarify | `spec.md` 中的开放问题 | `spec.md` 的 Clarifications 章节 | 所有影响实现的歧义已定稿 |
| S3 Plan | `spec.md` + 章程 | `plan.md`、`research.md`、`data-model.md`、`contracts/`、`quickstart.md` | 方案通过 Constitution Check；接口契约冻结；风险与回退明确 |
| S4 Tasks | `spec.md` + `plan.md` | `tasks.md` + 检查清单 | 任务可独立执行、有文件路径/依赖/验收、映射 FR 与 AC，无循环依赖 |
| S5 Implement | `tasks.md` | 代码、测试、文档，任务勾选 | 每个任务完成后对应测试通过；缺陷修复附回归测试；不偏离规格 |
| S6 Verify & Release | 实现结果 + 规格 | 验收记录、Sprint 质量报告（`docs/quality/sprint-x.y.z.md`）、`CHANGELOG.md`、版本号与 tag | 全部 AC 验证通过；门禁全绿；复杂度/覆盖率/变异结果与质量报告完成；变更记录完整 |

门禁不通过时不得进入下一阶段；发现规格缺陷时回到对应阶段修订，并在变更记录中说明。

---

## 3. 目录与命名约定

```text
specs/
├── constitution.md                    # 项目章程（长期有效，修订需记录）
├── templates/
│   ├── spec-template.md
│   ├── plan-template.md
│   └── tasks-template.md
└── NNN-sprint-x.y.z-slug/             # 每个 Sprint/特性一个规格包
    ├── spec.md
    ├── research.md
    ├── plan.md
    ├── data-model.md
    ├── contracts/                     # API / 协议 / CLI 契约
    ├── quickstart.md
    ├── tasks.md
    └── checklists/
        ├── requirements.md            # 规格质量检查
        └── readiness.md               # 实施就绪检查
```

命名规则：

- 规格包目录：`NNN-sprint-<目标版本>-<短描述>`，如 `001-sprint-0.1.1-fullstack-skeleton`。
- 需求编号：`US-xxx`（用户故事）、`FR-xxx`（功能需求）、`NFR-xxx`（非功能需求）、`AC-xxx`（验收场景）。
- 任务编号：`Txxx`；对应 Sprint 计划的 `Sx-Ty` 在任务中注明映射关系。
- 规格状态：`Draft` → `Clarified` → `Planned` → `Tasks Ready` → `Implementing` → `Verified` → `Released`。

---

## 4. 各阶段操作细则

### 4.1 Specify（写规格）

- 只描述**问题、目标、行为与验收**，不预先绑定具体实现细节（技术约束可写入 Assumptions/Constraints）。
- 必须包含：背景与问题、目标、非目标、角色、用户故事（带优先级 P0/P1/P2）、功能需求、非功能需求、关键实体、验收场景（Given/When/Then）、边界与异常、Out of scope、依赖与假设。
- 每条 FR 必须可测试；禁止「较好地支持」「性能优秀」等模糊描述。

### 4.2 Clarify（澄清）

- 列出所有影响设计/实现的问题，逐条给出结论并记录到 `Clarifications` 章节。
- 未解决的问题不得进入 Plan；若确实需要延后，明确标注为 Out of scope 或未来版本。

### 4.3 Plan（技术方案）

- 技术上下文：语言/工具链版本、target、依赖、运行环境。
- Constitution Check：逐条说明方案如何满足章程原则。
- 决策记录：关键选型写成 `D-xxx`（背景 / 选择 / 备选 / 理由 / 影响），必要时对应 `docs/adr/`。
- 项目结构：列出新增/修改的目录与文件职责。
- 数据模型与契约：`data-model.md`、`contracts/`（HTTP/CLI/MCP/事件协议等）。
- 测试策略、风险与回退、实施阶段划分、`quickstart.md` 可执行命令。

### 4.4 Tasks（任务拆解）

- 按阶段组织（Setup / 契约 / 后端 / 前端 / CLI / 工具链 / 验证 / 发布）。
- 每个任务包含：编号、描述、涉及文件、依赖、验收标准、映射的 FR/AC 与 Sprint 任务。
- 单个任务建议 ≤ 1 人日；可并行的任务标记 `[P]`。
- 必须包含测试、文档、CI 与发布任务，禁止只拆功能代码。
- 任务顺序满足依赖；发现任务无法独立验收时先调整方案。

### 4.5 Implement（实现）

- 严格按 `tasks.md` 顺序推进，每完成一项勾选并运行相关测试。
- 行为变更先写/更新测试；修复缺陷必须补回归测试。
- 发现规格不清或方案不可行：停止编码，先更新 `spec.md` / `plan.md` / `tasks.md` 并记录原因。
- 提交信息引用任务 ID，例如 `feat(backend): add health endpoint (T009)`。

### 4.6 Verify & Release（验证与发布）

- 逐条核对 `spec.md` 的验收场景与 `tasks.md` 的验收项。
- 执行门禁命令；检查 `.mbti` diff、`moon fmt` 无差异。
- 执行质量观测：`moon coverage analyze`、`tools/quality complexity`，按 Sprint 范围运行 `tools/quality mutation`；结果写入质量报告。
- 按 [docs/testing-system.md](testing-system.md) 生成 `docs/quality/sprint-x.y.z.md`，并处理缺陷、存活变异与 Flaky 的闭环项。
- 更新 `CHANGELOG.md`、`roadmap.md` 状态；按版本规则提升 `moon.mod` 版本并创建 tag。
- 在 Sprint 文档中记录完成情况与偏差（范围、进度、经验教训）。

---

## 5. 与 Sprint / 版本管理的衔接

- 每个 Sprint 开始前，先完成对应规格包的 **Specify → Clarify → Plan → Tasks**，状态达到 `Tasks Ready` 后才进入实现。
- Sprint 验收标准与规格中的 AC 一一对应；`roadmap.md` 只保留里程碑级摘要。
- 版本发布以规格状态 `Verified` 为前提；发布说明引用规格包路径。
- 0.1.x 规划映射：

| 版本 | 规格包目录 | 主题 |
| --- | --- | --- |
| 0.1.1 | `specs/001-sprint-0.1.1-fullstack-skeleton/` | 工程地基与全栈骨架 |
| 0.1.2 | `specs/002-sprint-0.1.2-domain-protocol/` | 共享领域模型与协议 |
| 0.1.3 | `specs/003-sprint-0.1.3-operator-registry/` | 算子注册表 |
| 0.1.4 | `specs/004-sprint-0.1.4-pipeline-planning/` | 流水线校验与执行计划 |
| 0.1.5 | `specs/005-sprint-0.1.5-execution-engine/` | 执行引擎 MVP 与 Worker 适配 |
| 0.1.6 | `specs/006-sprint-0.1.6-api-cli/` | 完整 REST API 与 CLI |
| 0.1.7 | `specs/007-sprint-0.1.7-web-console/` | Rabbita Web 控制台 |
| 0.1.8 | `specs/008-sprint-0.1.8-mcp-server/` | MCP 服务端 |
| 0.1.9 | `specs/009-sprint-0.1.9-hardening/` | 加固与 0.1.x 稳定版 |

后续 Sprint 使用 `specs/templates/` 下的模板创建新规格包。0.2.x（`specs/010`–`specs/015`，v0.2.1–v0.2.6）、0.3.x（`specs/016`–`specs/020`，v0.3.1–v0.3.5）、0.4.x（`specs/021`，v0.4.0）、0.5.x（`specs/022`，v0.5.0）与 0.6.x（`specs/023`–`specs/024`，v0.6.0 起）沿用同一流程；各版本的设计背景、关键决策与边界见[设计过程概要](design-process-overview.md)。

---

## 6. 变更控制

- 规格变更：修改 `spec.md` 并同步更新 `plan.md` / `tasks.md` / 契约；在规格包 `Changelog` 小节记录。
- 实现偏离方案：必须更新 `plan.md` 的决策记录，说明原因与影响。
- 破坏性变更：任务与提交中显式标记，更新 `CHANGELOG.md` 的 Breaking 小节与迁移说明。
- 规格状态仅在当前阶段门禁全部勾选后推进。

---

## 7. 测试系统与质量闭环

本项目测试体系以《测试系统理论》为基础，落地规范见 [testing-system.md](testing-system.md)，质量报告模板见 [templates/sprint-quality-report.md](templates/sprint-quality-report.md)。

- **四层模型**：L1 规范层（规格/契约/门槛）→ L2 观测层（测试/覆盖率/复杂度/变异/质量报告）→ L3 决策层（本机与 CI 门禁）→ L4 进化层（缺陷回归、阈值校准、Sprint 回顾）。
- **双环反馈**：内环是提交级快环（`make test-fast` / `make gate`），外环是 Sprint 级慢环（质量报告 → 风险排序 → 下个 Sprint 计划与阈值调整）。
- **阶段要求**：
  - S3 Plan：测试策略必须覆盖分层测试、验收场景、复杂度/覆盖率/变异观测方式与风险；
  - S4 Tasks：必须包含测试、回归测试、CI 门禁、质量观测与质量报告任务；
  - S5 Implement：新增逻辑有测试，缺陷修复附回归测试，Flaky 用例立即隔离登记，单函数圈复杂度不超过阈值（默认 15）；
  - S6 Verify & Release：必须产出 `docs/quality/sprint-x.y.z.md`，记录状态向量、覆盖率、圈复杂度、变异得分、缺陷闭环与调整项；未完成质量报告不得标记 `Verified`。
- **当前观测工具**：`moon test`、`moon coverage analyze`、`moon run tools/quality --target native -- complexity`、`moon run tools/quality --target native -- mutation`。
- 演进策略遵循 L4 门禁适配定律：先观测告警、后渐进阻断，不在数据不足时启用高强度门禁。

---

## 8. 当前迭代与历史规格包

- **当前版本**：Sprint 29 / `v0.7.2` 知识库导出与导入（[规格](../specs/029-sprint-0.7.2-knowledge-export-import/spec.md)，[验证](../specs/029-sprint-0.7.2-knowledge-export-import/verification.md)，[质量报告](quality/sprint-0.7.2.md)）。
- **全部已发布版本**：0.1.0–0.7.2 全部版本的设计过程见[设计过程概要](design-process-overview.md)，规格包索引见[路线图](../roadmap.md)、[0.3.x 路线图](../roadmap-0.3.md)、[0.4.x 路线图](../roadmap-0.4.md)、[0.5.x 路线图](../roadmap-0.5.md)、[0.6.x 路线图](../roadmap-0.6.md)与[0.7.x 路线图](../roadmap-0.7.md)。

以下为 0.1.x 九个已完成规格包的历史记录：

已完成的首个规格包：[specs/001-sprint-0.1.1-fullstack-skeleton/spec.md](../specs/001-sprint-0.1.1-fullstack-skeleton/spec.md)

- 目标版本：`0.1.1`
- 主题：工程地基与全栈骨架
- 状态：`Released`（验证记录与质量报告见规格包及 `docs/quality/sprint-0.1.1.md`）

已完成的第二个规格包：[specs/002-sprint-0.1.2-domain-protocol/spec.md](../specs/002-sprint-0.1.2-domain-protocol/spec.md)

- 目标版本：`0.1.2`
- 主题：共享领域模型与协议
- 状态：`Released`（协议文档 `docs/protocol.md`，质量报告 `docs/quality/sprint-0.1.2.md`）
已完成的第三个规格包：[specs/003-sprint-0.1.3-operator-registry/spec.md](../specs/003-sprint-0.1.3-operator-registry/spec.md)

- 目标版本：`0.1.3`
- 主题：算子注册表与持久化
- 状态：`Released`（接口文档 `docs/api-operators.md`，质量报告 `docs/quality/sprint-0.1.3.md`）

已完成的第四个规格包：[specs/004-sprint-0.1.4-pipeline-planning/spec.md](../specs/004-sprint-0.1.4-pipeline-planning/spec.md)

- 目标版本：`0.1.4`
- 主题：流水线校验与执行计划
- 状态：`Released`（DSL 文档 `docs/pipeline-dsl.md`，质量报告 `docs/quality/sprint-0.1.4.md`）

已完成的第五个规格包：[specs/005-sprint-0.1.5-execution-engine/spec.md](../specs/005-sprint-0.1.5-execution-engine/spec.md)

- 目标版本：`0.1.5`
- 主题：执行引擎 MVP 与 Worker 适配
- 状态：`Released`（执行文档 `docs/execution.md`，质量报告 `docs/quality/sprint-0.1.5.md`）

已完成的第六个规格包：[specs/006-sprint-0.1.6-api-cli/spec.md](../specs/006-sprint-0.1.6-api-cli/spec.md)

- 目标版本：`0.1.6`
- 主题：完整 REST API 与 CLI
- 状态：`Released`（接口文档 `docs/api.md`，质量报告 `docs/quality/sprint-0.1.6.md`）

已完成的第七个规格包：[specs/007-sprint-0.1.7-web-console/spec.md](../specs/007-sprint-0.1.7-web-console/spec.md)

- 目标版本：`0.1.7`
- 主题：Rabbita Web 控制台
- 状态：`Released`（手测清单 `docs/web-manual-test.md`，质量报告 `docs/quality/sprint-0.1.7.md`）

已完成的第八个规格包：[specs/008-sprint-0.1.8-mcp-server/spec.md](../specs/008-sprint-0.1.8-mcp-server/spec.md)

- 目标版本：`0.1.8`
- 主题：MCP 服务端
- 状态：`Released`（接入文档 `docs/mcp.md`，质量报告 `docs/quality/sprint-0.1.8.md`）

已完成的第九个规格包：[specs/009-sprint-0.1.9-hardening/spec.md](../specs/009-sprint-0.1.9-hardening/spec.md)

- 目标版本：`0.1.9`
- 主题：加固与 0.1.x 稳定版
- 状态：`Released`（安全审计 `docs/security.md`，性能基线 `docs/performance.md`，已知问题 `docs/known-issues.md`，ADR `docs/adr/`，质量报告 `docs/quality/sprint-0.1.9.md`）
- 后续阶段：0.2.x（外部算子生态、并行调度与 Worker 注册）与 0.3.x（多进程一致性、算子生成、组合子挖掘、远程 Worker 骨架）均已收口，详见[设计过程概要](design-process-overview.md)。
