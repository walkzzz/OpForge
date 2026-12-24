# opforge 测试系统落地规范

> 理论依据：附件《测试系统理论》（系统论 · 控制论 · 信息论 · 双环反馈）。  
> 本文把理论中的四层模型、双环、七条定律、状态向量与控制机制映射到 opforge 的 MoonBit 工程实践、工具与门禁。

---

## 1. 定位与公理

测试的目标不是「证明没有 Bug」，而是在给定成本下，把关于质量的不确定性压缩到可接受的水平。opforge 把测试视为闭环控制系统：

**TS = ⟨O, R, M, G, F, θ⟩**

| 要素 | 含义 | opforge 载体 |
| --- | --- | --- |
| O（Object） | 被测对象与环境 | MoonBit 源码（`shared` / `core` / `runtime` / `backend` / `frontend` / `cmd` / `tools`）、构建产物、数据目录 |
| R（Rules） | 标准层 | [specs/constitution.md](../specs/constitution.md)、[docs/sdd.md](sdd.md)、`specs/` 契约、本文档 |
| M（Measurement） | 观测与度量 | `moon test`、`moon coverage analyze`、`tools/quality complexity`、`tools/quality mutation`、`docs/quality/` 质量报告 |
| G（Gate） | 决策与门禁 | `make verify` / `gate`、CI 工作流、发布清单、PR 评审 |
| F（Feedback） | 反馈回路 | 缺陷 → 回归测试；覆盖率缺口 → 补测；变异存活 → 补断言/重构；Sprint 质量报告 → 阈值与计划调整 |
| θ（Policy） | 策略与阈值 | 复杂度阈值、覆盖率目标、变异得分阈值、Flaky 隔离策略、`deny-warn` 策略 |

三条公理：

- **A1 可观测性**：无法度量的质量属性无法控制。所有新增能力必须同时提供可执行的检查命令与可记录的数据。
- **A2 不完备性**：测试只能证明缺陷存在，不能证明缺陷不存在。覆盖率与变异得分都是「下界/抽样信号」，必须与风险分析、评审、线上问题反馈组合判断。
- **A3 闭合性**：没有反馈回路的测试只是重复劳动。每次缺陷、遗漏和存活变异都必须沉淀为测试、规则或阈值调整。

---

## 2. 四层模型与当前落地

| 层 | 职责 | opforge 载体 | 当前状态（0.2.x） |
| --- | --- | --- | --- |
| L1 规范层 | 定目标：测什么、什么算合格 | `specs/` 规格与契约、`specs/constitution.md`、本文档、各 Sprint 验收标准 | 已建立；每个 Sprint 先写规格与测试范围 |
| L2 观测层 | 看现状：用数据替代主观判断 | 单测/集成测试、`moon coverage analyze`、圈复杂度报告、变异测试报告、`docs/quality/sprint-x.y.z.md` | 已建立基线（测试、覆盖率、复杂度、变异工具已接入） |
| L3 决策层 | 做拦截：不合格不得进入下一阶段 | `moon check --deny-warn --target all`、`moon test`、CI、`make gate`、PR 评审、发布门槛 | 基础门禁 + 业务覆盖率 floor 80% + 变更覆盖率 cΔ 门禁已生效；变异按成熟度渐进收紧 |
| L4 进化层 | 再校准：让系统越跑越准 | Sprint 质量报告、缺陷闭环、存活变异复盘、阈值与计划调整、回顾记录 | 每 Sprint 质量报告 + 复盘/自我迭代闭环持续运转（0.2.x） |

结构完整性：任一层缺失系统即降级。0.2.x 已补齐 L2 数据（复杂度、覆盖率、变异得分、变更覆盖率 cΔ）并把 L4 反馈落实到每个 Sprint 的路线图/阈值调整；当前重点是按成熟度把变异得分升为 CI 阻断、常态化故障注入（§8 反脆弱）。

---

## 3. 双环耦合

### 3.1 内环：质量控制环（快环，提交级）

1. 规范：任务对应的 FR/AC 与测试范围。
2. 开发：写测试 + 实现；`moon fmt` / `moon check`。
3. 观测：`make test-fast`（全 target 检查 + native 测试）、`make coverage`、`make complexity`。
4. 门禁：PR 必须通过检查；发现回归立即修复。
5. 修正：补测/改代码 → 回到观测。

目标：本地快快乐乐跑完的反馈时间 `t_fb` 目标 ≤ 2 分钟（当前基线见质量报告），CI 完整流水线尽量短。

### 3.2 外环：价值校准环（慢环，Sprint 级）

1. 双源反馈：用户/评审反馈 + 测试观测（覆盖率、变异、复杂度、缺陷、Flaky）。
2. 分析转化：Sprint 质量报告、缺陷归类、存活变异根因。
3. 决策排序：按风险与价值决定下个 Sprint 的测试/重构投入。
4. 迭代交付：小步发布 `0.1.N`。
5. 验证沉淀：更新阈值、测试策略与路线图。

### 3.3 耦合接口

- 内环 → 外环：Sprint 质量报告输出通过率、覆盖率缺口、圈复杂度违规、变异得分、缺陷与 Flaky 数据。
- 外环 → 内环：调整下个 Sprint 的门禁阈值、补充高风险模块的契约/集成/变异测试、将存活变异转为具体测试任务。

---

## 4. 支配定律与工程映射

| 定律 | 在 opforge 的落地 |
| --- | --- |
| L1 反馈延迟定律 | `make test-fast`、分层测试（单测/集成/E2E）、小批量提交；`t_fb` 纳入质量报告 |
| L2 分层经济定律 | 大量快速单测覆盖 `shared`/`core`，少量集成测试覆盖 `backend` 真实 HTTP（`server_wbtest.mbt`），端到端演示放 Sprint 6/7 |
| L3 覆盖必要不充分定律 | 覆盖率是下界约束；用**变异测试**与契约测试补足「执行但不断言」的盲区 |
| L4 门禁适配定律 | 先告警后阻断：复杂度先接入 CI，变异测试先手动/周度运行，得分达标后再提高阈值 |
| L5 信噪比定律 | 禁止 Flaky 用例长期存在；发现即隔离并登记，限期修复；测试必须确定性（临时端口、临时目录、无外部网络） |
| L6 逃逸守恒定律 | 发布后缺陷反馈进入下一 Sprint 质量报告与测试盲区分析（0.1.x 试用期开始采集） |
| L7 闭环增值定律 | 每个缺陷修复必须附回归测试；每个存活变异必须补断言/重构或记录等价说明；每次缺口沉淀为门禁或清单项 |

---

## 5. 状态向量与度量

### 5.1 状态向量 S(t)

| 分量 | 含义 | 度量方式 | 当前目标（0.1.x） |
| --- | --- | --- | --- |
| p | 测试通过率 | 各 target 执行测试通过数 / 总数 | 100%（已执行 target 必须全绿） |
| cΔ | 覆盖率 / 变更覆盖率 | `moon coverage analyze`（存量）；`scripts/diff-coverage-gate.sh`（变更行，coveralls ∩ git diff） | 业务行覆盖 floor 80%；变更行覆盖 cΔ ≥ 80%（Sprint 13 起自动门禁） |
| d | 缺陷密度 | 已知缺陷数 / KLOC，来源为缺陷记录与评审 | 0 个遗留 P0/P1；每 Sprint 统计 |
| e | 缺陷逃逸率 | 上线/交付后发现缺陷 / 总缺陷 | 0.1.x 无对外发布，试用期开始采集 |
| τ | 平均修复时长 MTTR | 缺陷登记到关闭时长 | 当前单人开发以「同 Sprint 内关闭」为目标 |
| t_fb | 反馈时长 | `moon check`、`moon test --target native`、`make verify` 墙钟时间 | 本地 fast 路径 ≤ 2 分钟；CI 完整路径尽量短 |
| f | Flaky 率 | 非确定性失败用例数 / 总用例数 | 0；出现即隔离并登记 |

健康度公式（理论）：

`H = w1·p + w2·cΔ − w3·d − w4·e − w5·τ − w6·t_fb − w7·f`

0.1.x 先采集数据、建立趋势；Sprint 9 起固定权重并计算趋势，避免早期数据不足时被公式误导。

### 5.2 门禁组合（渐进）

- **必须阻断**：`moon check --deny-warn --target all`、已启用 target 的测试失败、阻塞级缺陷数 > 0、Flaky 未隔离。
- **当前告警/报告**：覆盖率、变异得分（先观测后按阈值收紧）。
- **已阻断**：圈复杂度单个函数 > 15（`tools/quality complexity`，阈值可通过 `--max` 调整并需评审）；业务逻辑行覆盖 < 80%（`scripts/coverage-gate.sh`，排除 `tools/`）。
- **已阻断（Sprint 13 / v0.2.4 起）**：变更覆盖率 cΔ < 80%（`scripts/diff-coverage-gate.sh`，基于 coveralls 逐行覆盖 ∩ `git diff` 变更行；排除 `tools/`、测试文件、入口适配 `main.mbt`；`--self-test` 内建夹具自证）。
- **成熟度提升后**：变异得分阈值升为 CI 阻断（当前周度/验收抽样运行）。

Goodhart 警告：不得只用覆盖率单一指标；必须结合变异得分、缺陷逃逸与评审，防止「只执行不断言的僵尸用例」。

---

## 6. 控制机制

| 触发条件（观测） | 控制动作 | 预期效果 |
| --- | --- | --- |
| 覆盖率缺口集中在某模块 | 补单测/边界用例，复核断言质量 | 把执行覆盖转化为真实断言 |
| 变异测试出现存活变异 | 补断言或增加边界测试；若等价变异则记录说明并排除 | 提升测试对错误的检出能力 |
| 圈复杂度超过阈值（>15） | 拆分函数/提取纯函数，补对应测试 | 降低理解与修改成本，提升可测试性 |
| 某测试路径反馈时间过长 `t_fb` | 分层执行：单测本地，集成/E2E 放 CI；缓存构建 | 缩短内环周期（L1） |
| Flaky 率 > 0 | 立即隔离（`#skip("quarantine: ...")` 并登记），限期修复 | 提升信噪比（L5） |
| 缺陷重复出现 | 根因分析 + 回归测试 + 门禁/规则更新 | 闭环增值（L7） |
| 逃逸率上升（发布后） | 提高对应模块覆盖/变异/集成测试投入，调整阈值 | 恢复召回能力 |
| 门禁被频繁绕过 | 降低强度/先告警，补足自动修复路径，豁免登记与到期 | 避免门禁虚设（L4） |

---

## 7. 失败模式自查

| 失效模式 | 症状 | opforge 自查点 |
| --- | --- | --- |
| 反馈断裂 | 做完不知道有没有用 | 每 Sprint 必须产出质量报告与回顾结论 |
| 结构倒挂 | 集成测试很多但单测稀少 | 优先补 `shared`/`core` 纯逻辑单测 |
| 门禁虚设 | 红灯无人处理 | 门禁必须在 CI 阻断；豁免记录到配置/文档 |
| 指标操纵 | 覆盖率高但缺陷/变异存活多 | 覆盖率 + 变异得分 + 缺陷闭环联合判断 |
| 噪声淹没 | 测试不稳定、输出不可读 | 固定临时端口/目录；禁止网络依赖；Flaky 立即隔离 |
| 局部最优 | 单测全绿但接口联调失败 | 契约测试 + 真实 HTTP 集成测试 + Sprint 6/7 端到端 |
| 复杂度失控 | 函数难以测试与评审 | `make complexity` 门禁；阈值违规必须拆分 |

---

## 8. 成熟度评估与目标

| 级别 | 特征 | opforge 状态 |
| --- | --- | --- |
| L1 随机型 | 无统一标准，靠个人经验 | 已超越 |
| L2 规范型 | 有分层与流程，数据零散 | 已达成：SDD 规格、分层测试、统一门禁 |
| L3 度量型 | 覆盖率/通过率可见，CI 有基础门禁 | 已达成：覆盖率/圈复杂度/变异工具接入，业务覆盖率 floor 与变更覆盖率 cΔ 门禁阻断 |
| L4 闭环型 | 双环运转，逃逸率驱动改进，阈值动态调整 | 进行中：每 Sprint 质量报告 + 复盘/自我迭代 + 阈值校准闭环（0.2.x 持续） |
| L5 自适应型 | 质量可预测，测试组合自主优化，故障注入常态化 | 目标：故障注入常态化、变异得分升为 CI 阻断、测试组合按风险自主优化 |

跃迁原则：先补缺失的层，再提升强度；不在数据不足时盲目启用高强度自适应门禁。

---

## 9. MoonBit 具体命令与工具

### 9.1 测试与观测命令

| 目的 | 命令 |
| --- | --- |
| 格式 | `moon fmt` |
| 全 target 静态检查 | `moon check --deny-warn --target all` |
| native 测试（最快反馈） | `moon test --deny-warn --target native` |
| 全 target 测试（需要 Node 运行 JS 测试） | `moon test --deny-warn --target all` |
| 覆盖率 | `moon coverage analyze`（默认输出未覆盖行；可加 `-- -f summary` 等参数） |
| 变更覆盖率 cΔ | `sh scripts/diff-coverage-gate.sh --base origin/main --head HEAD`（`--self-test` 自证） |
| 圈复杂度 | `moon run tools/quality --target native -- complexity` |
| 变异测试（列表/执行） | `moon run tools/quality --target native -- mutation --list` / `... mutation --max-mutants 20 --min-score 60` |
| 接口差异检查 | `moon info` 后评审 `pkg.generated.mbti` 变更 |
| 快照更新 | `moon test --update`（必须逐条复核差异） |

### 9.2 圈复杂度工具

- 实现：`tools/quality`（MoonBit native 可执行包），源码包含轻型 MoonBit 词法分析器（跳过注释/字符字面量，识别字符串与 token）。
- 计算规则（启发式，明确记录）：
  `复杂度 = 1 + if + for + while + guard + catch + && + || + (match 分支数 - 1)`
  - 忽略注释与字符串中的关键字/运算符；
  - `match` 分支按匹配体内 `=>` 计数；
  - 不统计类型/数据声明本身的复杂度。
- 默认扫描：`shared core runtime backend frontend cmd/main tools/quality`，跳过测试文件与生成目录。
- 阈值：单函数默认 `--max 15`，超出退出码 1；CI 阻断。
- 已知边界：启发式统计不是编译器 AST，遇到复杂嵌套 lambda/模式会在报告中人工复核；工具代码本身有白盒测试（`tools/quality/quality_wbtest.mbt`）。

### 9.3 变异测试工具

- 实现：`tools/quality mutation`，纯 MoonBit 实现，内置变异算子：
  - 关系运算：`== ↔ !=`、`< ↔ >=`、`<= ↔ >`、`> ↔ <=`、`>= ↔ <`
  - 逻辑运算：`&& ↔ ||`
  - 算术运算：`+ ↔ -`
  - 布尔字面量：`true ↔ false`
  - 数值字面量：整数 +1
  - 字符串字面量：替换为 `"mutated"`
- 执行流程：收集候选 → 基线 native 测试必须通过 → 逐个应用变异并运行 `moon test --deny-warn --target native` → 立即恢复源文件 → 统计击杀/存活/得分（击杀数 / 有效变异数）。
- 默认范围：`shared core runtime backend cmd/main mcp`（排除 `frontend`：其 JS 测试需要 Node 环境；Node 可用时把 `frontend` 作为**位置参数**显式纳入，如 `... mutation frontend`）。路径为位置参数（非 `--paths`），可传目录或单个 `.mbt` 文件以定向抽样。
- 迭代成本控制：`--max-mutants` 限制单次数量（默认 40），支持 `--list` 只生成候选；`--min-score` 设置得分门槛（0 表示仅报告）。
- 判定口径：测试进程非零退出（断言失败或编译失败）计为 KILLED（保守口径，文档记录）；捕获进程异常计 ERROR 并中止；任何情况下必须恢复原始文件（写入前读取原文，测试结束后立即回写）。
- 已知边界：不是完整 AST 级变异工具；对等价变异与入口 `main` 的存活变异需要人工归类。存活变异必须进入下一轮补测/重构清单（L7）。
- **中断安全纪律（Sprint 13 增补）**：正常流程在每个变异体测试后立即回写原文，但**外部强制中断（kill/TaskStop）不会触发回写**，可能在源文件残留变异（实测曾残留 `shared/log.mbt` 字符串变异）。因此：① 运行前确认 `git status` 干净；② 运行期间禁止并发其它 `moon` 命令；③ 运行后（无论正常或中断）必须 `git status`/`git diff` 甄别，发现残留变异立即 `git checkout -- <file>` 恢复；④ 全量运行成本高（每变异体重跑完整 native 测试），交互式发现优先用 `--list` 与小型 `--max-mutants` 定向样本。

### 9.4 本地终端脚本

为方便在本地终端直接执行，提供两套等价脚本：

- Windows PowerShell：[scripts/quality.ps1](../scripts/quality.ps1)，以及避免执行策略限制的包装 [scripts/quality.cmd](../scripts/quality.cmd)
- Linux / macOS / Git Bash：[scripts/quality.sh](../scripts/quality.sh)

示例：

```powershell
.\scripts\quality.cmd complexity
.\scripts\quality.cmd complexity --max 15
.\scripts\quality.cmd mutation
.\scripts\quality.cmd mutation --list --max-mutants 20
.\scripts\quality.cmd coverage
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd gate
.\scripts\quality.cmd all
```

```bash
sh scripts/quality.sh complexity
sh scripts/quality.sh mutation --max-mutants 20 --min-score 80
sh scripts/quality.sh gate
sh scripts/quality.sh all
```

脚本任务约定：

| 任务 | 行为 |
| --- | --- |
| `check` | `moon check --deny-warn --target all` |
| `test-fast` | check + native 测试（最快内环） |
| `test` | check + native/wasm/wasm-gc；检测到 `node` 时再跑 JS target |
| `verify` | check + 测试 |
| `complexity` | 圈复杂度门禁（默认 `--max 15`） |
| `coverage` | `moon coverage analyze`（默认 summary，`--detailed` 输出逐行） |
| `diff-coverage` | 变更覆盖率 cΔ 门禁（默认 base origin/main，阈值 80%） |
| `mutation` | 变异测试（默认 `--max-mutants 20 --min-score 80`） |
| `quality` | complexity + coverage |
| `gate` | verify + complexity + coverage + diff-coverage |
| `all` | gate + mutation（较慢） |

### 9.5 当前运行策略（L4 门禁适配）

- 圈复杂度：每次 PR / CI 阻断（轻量快速，当前基线 max=15，位于 `runtime/executor.mbt` 的 `run_process_attempt`，阈值 15，违规 0）。
- 变异测试：Sprint 验收与周度/手动触发（成本较高，每个变异体重跑完整 native 测试）；`make mutation` 使用抽样 20 个变异体与 `--min-score 80`，历史基线 20/20 击杀（得分 100%），全量候选（约 2347）每周/按需执行。运行纪律见 §9.3。
- 覆盖率：CI 运行 `moon coverage analyze` 输出报告；业务逻辑模块（排除 `tools/`）行覆盖 floor 80%（`scripts/coverage-gate.sh`，当前基线约 82%），未覆盖项集中在进程入口 `main` 适配层、质量工具 CLI 入口与难触达防御分支。
- 变更覆盖率 cΔ：`scripts/diff-coverage-gate.sh`（Sprint 13 / v0.2.4 落地）基于 `moon coverage report -f coveralls` 逐行覆盖与 `git diff` 变更行计算，floor 80%，已接入 `make gate` 与 CI（`diff-coverage` job）；详见 §5.2 与 §9.6。

### 9.6 变更覆盖率门禁（cΔ）

- 理论定位：§6.1/§11.1 最实用的领先指标——存量覆盖率是滞后量，变更行覆盖率直接约束「新引入代码是否被测试约束」，防 Goodhart（定律3/定律5）。
- 实现：[scripts/diff-coverage-gate.py](../scripts/diff-coverage-gate.py) + [scripts/diff-coverage-gate.sh](../scripts/diff-coverage-gate.sh)。
- 数据源：`moon coverage report -f coveralls` 的逐行 JSON——`source_files[].coverage[L-1]` 为 `null`（非可执行行）/ `0`（未覆盖可执行行）/ `≥1`（已覆盖）。以 `null` 区分可执行性，避免把注释/声明误判为未覆盖。
- 变更行：`git diff --unified=0 <base> <head>` 解析 hunk 新侧行号（新增/修改，删除不计）。`--head WORKTREE` 额外纳入未跟踪的产品 `.mbt` 新文件（Sprint 15 / v0.2.6 修复传感器盲区：`git ls-files --others --exclude-standard` 枚举 → `git add -N` intent-to-add 使其进入 diff → 计算后 `git reset -q` 仅还原本次占位；已 stage 内容与 worktree 不受影响，输出透明化提示）。
- 计算：`cΔ = 已覆盖的可执行变更行 / 可执行变更行总数`；排除 `tools/*`、`*_test.mbt`/`*_wbtest.mbt`、`.mbti`、入口适配 `main.mbt`（`mcp/main`、`backend/main`、`cmd/main`）。
- 判定：`score < threshold`（默认 80）退出 1；无可执行变更行退出 0（注明 trivial pass）；运行错误退出 2。
- 自证：`--self-test` 内建夹具断言已覆盖/未覆盖/非可执行/缺文件/阈值边界/diff 解析/新文件 diff 形状/排除规则，不依赖 moon/git。
- 用法：`sh scripts/diff-coverage-gate.sh --base origin/main --head HEAD --threshold 80`（`--head WORKTREE` 含未提交改动与未跟踪新文件）；`make diff-coverage`；`scripts/quality.cmd diff-coverage`。
- 已知边界：coveralls 路径为 Windows 反斜杠，脚本归一化为 `/`；base 缺失回退 `HEAD~1`；CI 中 PR 以 `origin/<base_ref>` 为基线、push 以 `HEAD~1` 为基线。

---

## 10. 0.1.x 落地清单

- [x] **L1 规范**：章程、SDD 流程、Sprint 规格与验收场景、测试系统文档
- [x] **L2 观测（基线）**：单元/集成测试、覆盖率命令、圈复杂度工具、变异测试工具、质量报告模板与 Sprint 1 报告
- [x] **L3 决策（基础）**：`moon check/test` CI 门禁、复杂度阻断；覆盖率与变异报告逐步收紧
- [x] **L4 反馈（启动）**：缺陷→回归测试规则、存活变异清单、每 Sprint 质量报告
- [ ] **Sprint 2**：契约测试与新增模型边界测试；核心逻辑覆盖 ≥ 80%；复核变异得分并补测存活变异
- [ ] **Sprint 3–5**：注册表/规划/执行引擎的等价类与错误路径测试；子进程/取消/超时稳定性测试（零 Flaky）
- [ ] **Sprint 6–8**：API/CLI/Web/MCP 端到端脚本与契约测试；跨层回归集
- [ ] **Sprint 9**：完整状态向量与健康度趋势、阈值校准、性能基线、发布质量门禁收口

---

## 11. 质量报告与维护

- 每 Sprint 结束生成 `docs/quality/sprint-0.1.N.md`，模板见 [docs/templates/sprint-quality-report.md](templates/sprint-quality-report.md)。
- 报告必须包含：状态向量、测试与覆盖率结果、复杂度与变异结果、缺陷与回归测试闭环、Flaky 处理、门禁豁免、阈值/计划调整。
- 本文档与工具规则变更需同步更新 `specs/constitution.md`、`docs/sdd.md`、`roadmap.md` 与 `CHANGELOG.md`。
