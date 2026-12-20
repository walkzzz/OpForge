# 验证记录：002 共享领域模型与协议（v0.1.2）

- 规格：[spec.md](spec.md)
- 任务：[tasks.md](tasks.md)
- 对应版本：`0.1.2`
- 质量报告：[docs/quality/sprint-0.1.2.md](../../docs/quality/sprint-0.1.2.md)

## 1. 执行命令与结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（exit 0） |
| `moon check --deny-warn --target all` | 通过（exit 0，零错误零警告） |
| `moon test --deny-warn --target native` | 通过：56/56 |
| `moon test --deny-warn --target wasm` | 通过：24/24 |
| `moon test --deny-warn --target wasm-gc` | 通过：24/24 |
| `moon coverage analyze -- -f summary` | 通过：`shared` 100%；产品包 235/259（90.7%）；全仓 468/653 |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：19 文件、121 函数、max=13、违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：首轮 18/20（90%），补 2 个错误消息断言后复测 20/20（100%） |

说明：当前验证环境无 `node`，JS target 测试未在本机执行；CI 配置 Node 20。`shared` 测试保持 target 无关，黄金样例由 native 测试 `backend/golden_wbtest.mbt` 读取核对。

## 2. 验收标准逐项核对

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| AC-001 描述符/参数 JSON 往返 | 通过 | `shared/operator_test.mbt`、`shared/params_test.mbt` |
| AC-002 参数校验矩阵 | 通过 | `shared/params_test.mbt`（必填/类型/枚举/范围/未知/路径/默认值） |
| AC-003 线性流水线自动边 | 通过 | `shared/pipeline_test.mbt` |
| AC-004 DAG 显式边与 schema_version | 通过 | `shared/pipeline_test.mbt` |
| AC-005 运行/日志模型 | 通过 | `shared/run_test.mbt` |
| AC-006 七种错误码映射与非法码失败 | 通过 | `shared/protocol_test.mbt` |
| AC-007 ApiResponse 成功/失败形状 | 通过 | `shared/protocol_test.mbt` |
| AC-008 黄金样例解码一致 | 通过 | `backend/golden_wbtest.mbt` + `shared/testdata/*.json` |
| AC-009 缺字段/非法 JSON/非法枚举失败 | 通过 | 各 `shared/*_test.mbt` 失败路径用例 |
| AC-010 协议文档与实现一致 | 通过 | `docs/protocol.md`、`specs/002.../contracts/protocol.md` |

## 3. 版本与发布

- `moon.mod`：`0.1.2`
- `shared/version.mbt`：`OPFORGE_VERSION = "0.1.2"`、`SCHEMA_VERSION = "1.0"`
- `CHANGELOG.md`：`[0.1.2]` 条目完整
- Tag：`v0.1.2`
