# Sprint 质量报告：v0.1.1 工程地基与全栈骨架

- 版本：`0.1.1`
- Sprint：`1`
- 报告类型：Sprint 1 基线 + 测试系统落地补录
- 关联规格：[spec.md](../../specs/001-sprint-0.1.1-fullstack-skeleton/spec.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 关联验证记录：[verification.md](../../specs/001-sprint-0.1.1-fullstack-skeleton/verification.md)

## 1. 执行摘要

Sprint 1 完成了 MoonBit 全栈骨架与基础门禁。按《测试系统理论》补建 L1–L4 基线后，通过覆盖率观测补测、圈复杂度工具自检重构、变异测试首轮 20 个样本（初始得分 60% → 处理后 100%），形成可重复的度量与反馈闭环。当前无遗留缺陷，复杂度违规为 0，已执行测试 100% 通过；主要遗留是 JS target 测试需在具备 Node 的环境（CI）执行、变异测试尚未跑全量 61 个候选、产品包入口 `main` 适配行未被覆盖。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 37/37；wasm-gc 6/6；wasm 6/6（均 100%） | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 / 变更覆盖率 | 产品包 111/135 行（82.2%）；业务逻辑模块（`shared`/`backend` app+router）100%；全仓 344/529（含质量工具与入口） | 核心逻辑 ≥ 80% | 达标（Sprint 2 起按变更覆盖复核） | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留 P0/P1；开发期修复编译错误 3、deny-warn 警告 6、覆盖率缺口 13 行、存活变异 8 个 | 0 遗留 P0/P1 | 达标 | 开发记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | Sprint 内闭环（所有发现项均在同 Sprint 修复并回归） | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存 ~0.3 s；native 测试 ~2.6–7 s（含重编译）；coverage ~8.7–10.3 s；变异 20 样本 ~84–114 s | 本地 fast 路径 ≤ 2 分钟 | 达标 | 计时执行 |
| f | Flaky 率 | 0（未出现非确定性失败，无隔离用例） | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon check --deny-warn --target all` | 通过（exit 0） | — | 零错误零警告 |
| `moon test --deny-warn --target native` | 通过 | 37/37 | 含 shared/backend/CLI/质量工具测试 |
| `moon test --deny-warn --target wasm` | 通过 | 6/6 | shared 契约测试 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 6/6 | shared 契约测试 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 `setup-node` 后执行 |
| `moon build frontend --target js` | 成功 | — | 产物 `_build/js/debug/build/frontend/frontend.js` |

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`（native 范围）：

| 文件 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*`、`backend/app.mbt`、`backend/router.mbt` | 业务逻辑行全部覆盖 | 状态转换、路由、JSON 契约、错误分支均已覆盖 |
| `frontend/` 模型逻辑 | JS 单元测试（需 Node） | 当前沙箱未执行，CI 配置 Node 后运行 |
| `backend/main.mbt` | 0/15 | 进程入口与监听适配（需真实进程/环境变量，保留为入口集成验证） |
| `cmd/main/main.mbt` | 18/27 | `main` 中 stdout/stderr 输出与 `exit` 调用；核心 `run_cli` 已覆盖 |
| `tools/quality/main.mbt` | 41/152 | 质量工具 CLI 参数解析已补测；`run_mutation`/`run_complexity` 端到端入口未在单测执行 |
| `tools/quality/lexer.mbt` | 89/94 | 词法分析主体覆盖 |
| `tools/quality/mutation.mbt` | 39/48 | 变异算子与候选生成主体覆盖 |
| `tools/quality/complexity.mbt` | 64/100 | 复杂度统计主体覆盖 |
| **合计** | **344/529（65.1%）** | 产品包 111/135（82.2%）；全仓数值被工具入口行拉低 |

覆盖率反馈闭环（初始 → 处理 → 现状）：

1. 初始观测：13 行未覆盖（`backend/main.mbt`、`cmd/main/main.mbt`、`backend/router.mbt`）。
2. 反馈动作：提取 `resolve_addr_text_from` / `parse_listen_addr` / `run_cli` / `response_for_route` 等可测纯函数，补充缺失文件、非法地址、CLI 输出与退出码测试；删除未使用的 `text_response`。
3. 结果：业务逻辑模块行覆盖 100%；剩余未覆盖集中在入口 `main` 适配层与质量工具 CLI 入口，已记录为已知边界。

## 5. 圈复杂度

工具：`moon run tools/quality --target native -- complexity --max 15`

- 扫描：15 个生产/工具源文件，87 个函数。
- 最大值：`13`（`tools/quality/complexity.mbt:120 scan_function_body`），阈值 15。
- 违规：`0`。
- 自检改进：首次运行发现工具自身 5 个违规（`tokenize` 62、`analyze_source` 37、`run_mutation` 33、`collect_mutants` 20、`run_complexity` 17）；已拆分为词法辅助方法、函数扫描辅助函数、参数解析/执行/报告分离，最大复杂度降至 13。

## 6. 变异测试

配置：`tools/quality mutation --max-mutants 20 --min-score 80`（默认路径 `shared core runtime backend cmd/main`）。

- 候选总数：61；本 Sprint 抽样执行前 20 个（耗时约 84–114 s）。
- 首轮结果：击杀 12 / 存活 8，得分 60%。
- 存活变异与处理：

| 存活变异 | 反馈动作 | 结果 |
| --- | --- | --- |
| 日志消息（missing index / request log / invalid addr / listening） | 提取为 `missing_index_message` 等纯函数并断言精确文本 | 已击杀 |
| 退出码 `1 -> 2`（`@env.exit(1)`） | 提取 `EXIT_FAILURE` 常量并测试契约值 | 已击杀 |
| `FRONTEND_JS_PATH` 字符串 | 增加路径常量断言测试 | 已击杀 |
| JS `Content-Type` 字符串 | 收紧集成测试为精确值断言 | 已击杀 |

- 复测结果（同一 20 个样本）：击杀 20 / 存活 0 / 错误 0，得分 **100%**。
- 说明：得分按抽样 20 个样本统计；全量 61 个候选与 `frontend` 路径（需 Node）后续在周度工作流或 Sprint 内继续执行；`--min-score 80` 已接入 `make mutation` 与质量工作流。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 多处类型/语法错误（3 项） | 编译/`moon check` | 新 API 使用与格式不熟 | 按诊断修复 | 后续 check/test 覆盖 | 关闭 |
| deny-warn 警告（6 项） | `moon check --deny-warn` | 未使用导入/保留字/空块写法 | 调整依赖与代码 | check 门禁 | 关闭 |
| 13 行未覆盖 | `moon coverage analyze` | 入口逻辑硬编码、不可注入 | 提取纯函数/删除死代码/补测 | 新增测试 | 关闭 |
| 8 个存活变异 | `tools/quality mutation` | 日志/常量/内容类型断言不足 | 提取消息函数、常量契约与精确断言 | 新增/收紧测试 | 关闭 |
| 工具自身复杂度违规（5 函数） | `tools/quality complexity` | 单函数分支过多 | 拆分辅助函数 | 复杂度门禁 | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- 稳定性措施：HTTP 集成测试使用临时端口 `127.0.0.1:0`；文件读取使用固定仓库资源与不存在的路径夹具；子进程/测试不依赖外部网络。
- 隔离/修复记录：无。

## 9. 门禁结果与豁免

- 通过：`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、`moon fmt` 无差异、复杂度门禁（0 违规）、前端 JS 构建。
- 观测不代表全绿项：
  - JS-target 单元测试在当前沙箱因缺少 Node 未执行（CI 已配置 Node 20）；
  - 变异测试当前为抽样 20 个候选，未运行全量 61 个；
  - 覆盖率未设自动阈值门禁，按 Sprint 2 起「核心逻辑 ≥ 80%」人工/CI 检查项推进。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| Sprint 2 领域模型加入契约测试与 JSON 黄金样例 | L3 覆盖必要不充分 / 契约先行 | 开发 | 0.1.2 |
| 新/改核心逻辑变更覆盖率 ≥ 80% 纳入合并检查 | cΔ / L4 门禁适配 | 开发 | 0.1.2 起每 Sprint |
| 周度或 Sprint 内运行变异测试，处理存活变异 | L7 闭环增值 | 开发 | 持续 |
| CI 执行 JS 测试与覆盖率报告归档 | A1 可观测性 | 开发 | 0.1.2 |
| 为质量工具 CLI 入口补充集成测试或明确排除范围 | L5 信噪比 / 覆盖率口径 | 开发 | 0.1.3 前 |
| 发布后采集逃逸率与修复时长，校准阈值与权重 | 外环价值校准 | 开发 | 0.1.x 末期 / 0.2.x |
