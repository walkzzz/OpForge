# Sprint 质量报告：v0.1.2 共享领域模型与协议

- 版本：`0.1.2`
- Sprint：`2`
- 关联规格：[spec.md](../../specs/002-sprint-0.1.2-domain-protocol/spec.md)
- 协议文档：[docs/protocol.md](../protocol.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/002-sprint-0.1.2-domain-protocol/verification.md)

## 1. 执行摘要

Sprint 2 完成 `shared` 领域模型与协议冻结：参数 Schema/校验、算子、流水线、运行、统一错误码与 `ApiResponse[T]`，配套 5 份黄金样例与 `docs/protocol.md`。质量上新增契约测试与校验矩阵，`shared` 行覆盖率达到 100%；圈复杂度 0 违规；变异抽样首轮 18/20（90%），针对 2 个存活变异补充错误消息断言后复测 20/20（100%）。无遗留缺陷，Flaky 为 0。JS target 测试仍需在具备 Node 的环境执行；全量 105 个变异候选在周度工作流按需执行。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 56/56；wasm 24/24；wasm-gc 24/24（均 100%） | 37/37, 6/6, 6/6 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 100%；产品包 235/259（90.7%）；全仓 468/653（71.7%） | 产品 111/135（82.2%） | 核心逻辑 ≥ 80% | 达标并提升 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期处理覆盖率缺口 4 行、存活变异 2 个 | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存 ~0.3 s；native 测试数秒；coverage ~10 s；变异 20 样本 ~148 s | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 计时与执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告；`shared` 保持全 target 可编译 |
| `moon test --deny-warn --target native` | 通过 | 56/56 | 含 shared 24、golden、既有全部回归 |
| `moon test --deny-warn --target wasm` | 通过 | 24/24 | shared 契约测试（无文件 IO 依赖） |
| `moon test --deny-warn --target wasm-gc` | 通过 | 24/24 | shared 契约测试 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过（既有回归） | — | 无前端改动 |
| 黄金样例（`backend/golden_wbtest.mbt`） | 通过 | 1/1 | 5 份 `shared/testdata/*.json` 解码与模型 `Eq` |

新增测试覆盖：

- 所有新增公共类型 JSON 往返与 `schema_version`
- 缺字段、非法 JSON、非法枚举、非法 `ErrorCode` 的失败路径（不 panic）
- 参数校验矩阵：必填缺失、类型不符、枚举越界、数值越界、未知参数、空路径、默认值、默认值非法、无范围数值
- 模型构造器默认值契约
- 黄金样例文件解码

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*`（含新增 params/operator/pipeline/run/error/health/version） | 100% | 所有业务模型与校验函数行覆盖 |
| 产品包合计（排除 `tools/quality`） | 235/259（90.7%） | 仅剩入口适配层未覆盖 |
| `backend/main.mbt` | 0/15 | 进程入口/监听适配 |
| `cmd/main/main.mbt` | 18/27 | stdout/stderr 输出与 exit 调用 |
| `tools/quality/*` | 233/394 | 工具核心逻辑已覆盖，CLI/入口行未覆盖 |
| 全仓合计 | 468/653（71.7%） | 被工具入口行拉低 |

反馈闭环：

1. 首次覆盖观测发现 `shared/error.mbt` 1 行与 `shared/params.mbt` 3 行未覆盖（`OpforgeError::new`、数值无界分支、非法默认值分支）。
2. 补充 `OpforgeError::new`、无范围数值、非法默认值测试，并补充模型构造器默认值契约测试。
3. 复测 `shared` 覆盖率 100%，产品包覆盖从 82.2% 提升到 90.7%。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 扫描：19 个文件，121 个函数；最大值 `13`（`tools/quality/complexity.mbt:120 scan_function_body`），阈值 15，违规 `0`。
- 新增模型中最高：`validate_param_value` 10、`validate_params` 9、`ErrorCode::from_code` 8、`ErrorCode::as_code` 7，均低于阈值。

## 6. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 候选总数：105；本 Sprint 抽样前 20 个（耗时约 148 s）。
- 首轮结果：击杀 18 / 存活 2 / 错误 0，得分 **90%**。
- 存活变异与处理：

| 存活变异 | 反馈动作 | 结果 |
| --- | --- | --- |
| `shared/error.mbt:122` 错误消息 `"unknown error code: ..."` | 增加解码异常消息断言 `contains("unknown error code")` | 已击杀 |
| `shared/error.mbt:124` 错误消息 `"error code must be a JSON string"` | 增加类型错误消息断言 | 已击杀 |

- 复测结果（同一 20 样本）：击杀 20 / 存活 0 / 错误 0，得分 **100%**。
- 说明：其余 85 个候选与 `frontend` 路径（需 Node）由周度质量工作流按需执行；`--min-score 80` 门禁通过。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| `shared` 4 行未覆盖（构造函数/无界数值/非法默认值） | `moon coverage analyze` | 边界用例遗漏 | 补测试与默认值契约测试 | `shared/params_test.mbt`、`shared/protocol_test.mbt` | 关闭 |
| 2 个错误消息变异存活 | `tools/quality mutation` | 只断言失败未断言错误消息 | 补充消息断言 | `shared/protocol_test.mbt` | 关闭 |
| 构造器默认值缺少契约断言 | 变异测试预判 | 仅覆盖自定义字段 | 增加 4 组默认值测试 | `shared/*_test.mbt` | 关闭 |
| 模型实现编译问题 | `moon check` | 无（首次检查即通过） | — | 全 target check | 无 |

## 8. Flaky 用例

- 发现数量：0。
- 黄金样例读取失败时明确 `fail`，不依赖当前时间/随机数/网络；时间戳为固定字面量。

## 9. 门禁结果与豁免

- 通过：`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 0 违规、变异抽样得分 100% ≥ 80%。
- 观测/未执行项：JS target 测试在当前沙箱因无 Node 未执行（CI 配置 Node 20）；覆盖率未设置自动阈值阻断（按 Sprint 2 起核心逻辑 ≥ 80% 检查，业务模块已 100%）。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| Sprint 3 注册表复用 `validate_params` 与 `OperatorDescriptor`，补 CRUD/状态机/持久化错误路径测试 | L3 分层经济 / 契约先行 | 开发 | 0.1.3 |
| 新增 `shared` 模型变更必须同步 `docs/protocol.md` 与黄金样例 | A3 闭合性 / 文档同步 | 开发 | 持续 |
| 周度工作流运行更大样本/全量 105 变异候选，处理存活变异 | L7 闭环增值 | 开发 | 持续 |
| 在 CI 完整运行 JS target 测试并归档覆盖率 | A1 可观测性 | 开发 | 0.1.3 |
