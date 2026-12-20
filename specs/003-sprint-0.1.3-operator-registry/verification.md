# 验证记录：003 算子注册表与持久化（v0.1.3）

- 规格：[spec.md](spec.md)
- 任务：[tasks.md](tasks.md)
- 对应版本：`0.1.3`
- 质量报告：[docs/quality/sprint-0.1.3.md](../../docs/quality/sprint-0.1.3.md)

## 1. 执行命令与结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（exit 0） |
| `moon check --deny-warn --target all` | 通过（exit 0，零错误零警告） |
| `moon test --deny-warn --target native` | 通过：80/80 |
| `moon test --deny-warn --target wasm` | 通过：34/34 |
| `moon test --deny-warn --target wasm-gc` | 通过：34/34 |
| `moon coverage analyze -- -f summary` | 通过：`shared` 100%；产品包（不含 `tools/quality`）810/918（88.2%）；全仓 1043/1312（79.5%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：19 文件、198 函数、max=14、违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：候选 388、抽样 20、击杀 20/20（100%） |
| `moon build frontend --target js` | 通过（无前端改动，回归构建） |

说明：当前验证环境无 `node`，JS target 测试未在本机执行；CI 配置 Node 20。运行时/后端仅支持 native；`shared`/`core` 通过 native/wasm/wasm-gc 测试。

## 2. 验收标准逐项核对

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| AC-001 注册/查询 | 通过 | `core/registry_wbtest.mbt`、`backend/operator_api_wbtest.mbt` |
| AC-002 重复注册冲突 | 通过 | `core/registry_wbtest.mbt`、API 端到端 409 断言 |
| AC-003 缺省查询最新 active | 通过 | `core/registry_wbtest.mbt`（多版本激活/降级） |
| AC-004 active 唯一性自动降级 | 通过 | `core/registry_wbtest.mbt`、`runtime`/API 测试 |
| AC-005 非法迁移冲突 | 通过 | `core/registry_wbtest.mbt`、API 端到端 409 断言 |
| AC-006 仅 draft 可删除/更新 | 通过 | `core/registry_wbtest.mbt`、API 端到端 200/409 断言 |
| AC-007 筛选与 total 准确 | 通过 | `core/registry_wbtest.mbt`、API 筛选端到端测试 |
| AC-008 排序稳定与分页越界 | 通过 | `core/registry_wbtest.mbt`、API 分页端到端测试 |
| AC-009 持久化往返/重启保留 | 通过 | `runtime/operator_store_wbtest.mbt`、API 重启测试 |
| AC-010 损坏文件备份与恢复 | 通过 | `runtime/operator_store_wbtest.mbt`（`.corrupt` 备份、不崩溃、空库继续） |
| AC-011 空库种子写入 | 通过 | `runtime/operator_store_wbtest.mbt`、`backend/operator_api_wbtest.mbt` |
| AC-012 非空库/开关不写种子 | 通过 | `runtime/operator_store_wbtest.mbt`（`OPFORGE_NO_SEED=1`） |
| AC-013 API 成功路径 | 通过 | `backend/operator_api_wbtest.mbt`（201/200） |
| AC-014 错误路径 400/404/409 | 通过 | `backend/operator_api_wbtest.mbt`、`backend/router_wbtest.mbt` |
| AC-015 接口文档一致 | 通过 | `docs/api-operators.md`、`docs/protocol.md` |
| 质量门禁 | 通过 | 见本文件第 1 节与 `docs/quality/sprint-0.1.3.md` |

## 3. 版本与发布

- `moon.mod`：`0.1.3`
- `shared/version.mbt`：`OPFORGE_VERSION = "0.1.3"`、`SCHEMA_VERSION = "1.0"`
- `CHANGELOG.md`：`[0.1.3]` 条目完整
- Tag：`v0.1.3`
- 接口文档：`docs/api-operators.md`
- 规格包：`specs/003-sprint-0.1.3-operator-registry/`
