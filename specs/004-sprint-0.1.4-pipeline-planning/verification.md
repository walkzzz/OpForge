# 验证记录：004 流水线校验与执行计划（v0.1.4）

- 规格：[spec.md](spec.md)
- 任务：[tasks.md](tasks.md)
- 对应版本：`0.1.4`
- 质量报告：[docs/quality/sprint-0.1.4.md](../../docs/quality/sprint-0.1.4.md)

## 1. 执行命令与结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（exit 0） |
| `moon check --deny-warn --target all` | 通过（exit 0，零错误零警告） |
| `moon test --deny-warn --target native` | 通过：99/99 |
| `moon test --deny-warn --target wasm` | 通过：48/48 |
| `moon test --deny-warn --target wasm-gc` | 通过：48/48 |
| `moon coverage analyze -- -f summary` | 通过：`shared` 100%；产品包（不含 `tools/quality`）1155/1284（90.0%）；全仓 1388/1678（82.7%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：21 文件、241 函数、max=14、违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：候选 519、抽样 20、击杀 20/20（100%） |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80 core/validation.mbt` | 首轮 10/20（50%），补充字段/消息断言后复测 20/20（100%） |
| `moon build frontend --target js` | 通过（回归构建） |

说明：当前验证环境无 `node`，JS target 测试未在本机执行；CI 配置 Node 20。`shared`/`core` 通过 native/wasm/wasm-gc 测试；`backend`/`runtime` 为 native。

## 2. 验收标准逐项核对

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| AC-001 一次报告多个问题且字段可定位 | 通过 | `core/validation_wbtest.mbt`（图/参数/数据/能力多问题用例） |
| AC-002 仅警告时 valid=true | 通过 | 废弃算子用例 `old_report` |
| AC-003 最新 active 解析/无 active/未知算子 | 通过 | 算子解析用例中 `latest`、`no_active`、`missing` |
| AC-004 版本不存在/draft/deprecated | 通过 | `version`、`is_draft`、`old` 用例 |
| AC-005 参数六类错误映射 | 通过 | `parameter validation maps all error kinds` |
| AC-006 默认值填充到计划 | 通过 | `step_params` 中 `count=5`、`max_chars=100` 断言 |
| AC-007 重复 id/悬空边/自环/环/孤立节点 | 通过 | `graph errors are reported together`、`step id empty` |
| AC-008 allow_isolated_steps | 通过 | `isolated steps are configurable` |
| AC-009 输入仅来自上游或外部 | 通过 | `data bindings resolve...`、`data contract errors...` |
| AC-010 重复输出/空数据名/媒体类型警告 | 通过 | `data contract errors and media type warning` |
| AC-011 能力声明检查 | 通过 | `capability requirements are checked...` |
| AC-012 线性/菱形 DAG 稳定拓扑序 | 通过 | `diamond DAG topological order...` |
| AC-013 step_params/data_bindings | 通过 | 线性流水线计划断言 |
| AC-014 非法流水线 build_execution_plan 返回 Err(report) | 通过 | `graph errors` / `empty pipeline` 用例 |
| AC-015 validate API 200 + 报告 | 通过 | `backend/pipeline_api_wbtest.mbt` |
| AC-016 plan API 200/400 | 通过 | `backend/pipeline_api_wbtest.mbt` |
| AC-017 DSL 文档一致 | 通过 | `docs/pipeline-dsl.md`、`docs/protocol.md` |
| AC-018 确定性与无副作用 | 通过 | 线性用例重复调用 `Eq` 断言与 store 长度不变 |
| 黄金输出快照 | 通过 | `backend/pipeline_api_wbtest.mbt` 固定 ExecutionPlan JSON 断言 |

## 3. 版本与发布

- `moon.mod`：`0.1.4`
- `shared/version.mbt`：`OPFORGE_VERSION = "0.1.4"`、`SCHEMA_VERSION = "1.0"`
- `CHANGELOG.md`：`[0.1.4]` 条目完整
- Tag：`v0.1.4`
- DSL 文档：`docs/pipeline-dsl.md`
- 规格包：`specs/004-sprint-0.1.4-pipeline-planning/`
