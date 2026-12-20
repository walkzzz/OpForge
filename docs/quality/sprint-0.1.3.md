# Sprint 质量报告：v0.1.3 算子注册表与持久化

- 版本：`0.1.3`
- Sprint：`3`
- 关联规格：[spec.md](../../specs/003-sprint-0.1.3-operator-registry/spec.md)
- 接口文档：[docs/api-operators.md](../api-operators.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/003-sprint-0.1.3-operator-registry/verification.md)

## 1. 执行摘要

Sprint 3 完成算子注册表核心逻辑、`runtime` JSON 文件持久化与损坏恢复、种子算子及后端算子 REST API，并补充单元测试、持久化测试与进程内端到端测试。全 target 检查零警告；native 80/80、wasm 34/34、wasm-gc 34/34 全通过；产品包行覆盖率 88.2%（`shared` 100%、`core/registry` 91.7%、`backend/app` 94.8%、`backend/router` 96.9%、`runtime/operator_store` 76.8%）；圈复杂度 max=14、0 违规；默认变异门禁 20/20（100%），附加定向抽样的 4 个存活变异通过补测后复测 20/20（100%）。无遗留 P0/P1 缺陷，Flaky 为 0。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 80/80；wasm 34/34；wasm-gc 34/34（均 100%） | 56/56, 24/24, 24/24 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 100%；产品包（不含 tools）810/918（88.2%）；全仓 1043/1312（79.5%） | `shared` 100%；产品 235/259（90.7%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 4 类问题（排序语义、编译/类型、变异存活 4 个） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 测试数秒；coverage ~10 s；变异 20 样本数分钟 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告 |
| `moon test --deny-warn --target native` | 通过 | 80/80 | 注册表、持久化、API 端到端、既有回归 |
| `moon test --deny-warn --target wasm` | 通过 | 34/34 | `shared`/`core` 纯逻辑测试 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 34/34 | `shared`/`core` 纯逻辑测试 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过（回归） | — | 前端无改动 |

新增测试覆盖：

- `core/registry_wbtest.mbt`：注册/重复冲突/多版本、最新 active、生命周期（激活/自动降级/废弃/非法迁移）、draft 更新与删除、删除指定版本（保留其他版本与其他 id）、描述符校验矩阵、筛选/稳定排序/分页、版本号语义比较与字典序回退、`OperatorFilter` 默认值。
- `runtime/operator_store_wbtest.mbt`：保存/加载往返、重载保留、空目录、原子写临时文件清理、损坏 JSON 与非法快照备份 `.corrupt`、种子写入/非空库不重复/`OPFORGE_NO_SEED=1`。
- `backend/operator_api_wbtest.mbt`：真实进程内 HTTP 服务上的注册/重复冲突/列表/详情/更新/激活/废弃/非法迁移/删除/重启后再次提供、筛选/排序/分页、非法 JSON、非法分页/状态、404，以及种子算子 API。
- `backend/router_wbtest.mbt`、`backend/app_wbtest.mbt`：算子路由方法/路径解析、错误码→HTTP 状态映射、统一 `ApiResponse` 形状、query 与筛选参数解析、描述符解码失败路径。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 100% | 既有模型与新增 `OperatorListResult`/`OperatorSnapshot` 全部覆盖 |
| `core/registry.mbt` | 242/264（91.7%） | 未覆盖为部分防御性错误分支 |
| `runtime/operator_store.mbt` | 126/164（76.8%） | 未覆盖主要为 IO 失败/备份失败/种子读取异常等不可稳定注入分支 |
| `backend/app.mbt` | 199/210（94.8%） | 入口与部分错误分支 |
| `backend/router.mbt` | 94/97（96.9%） | 少量分支 |
| `backend/main.mbt` | 0/25 | 进程入口/监听适配（与既有报告一致） |
| 产品包合计（不含 `tools/quality`） | 810/918（88.2%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 1043/1312（79.5%） | 被工具 CLI/入口行拉低 |

关键缺口与说明：

- `runtime` 的磁盘 IO 失败路径（目录不可创建、临时文件写入失败、rename 失败、损坏文件备份失败）需要注入失败文件系统，当前通过返回 `Result` 与代码审查保证，不在单测中强制模拟。
- `backend/main.mbt` 为进程入口适配层，既有排除约定保持；主要处理逻辑已抽为纯函数并覆盖。
- 已补充 `core` 的 remove 循环边界与默认分页值断言，消除 4 个存活变异。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 扫描：19 个文件，198 个函数；最大值 `14`（`backend/app.mbt:50 handle_request`、`backend/router.mbt:73 resolve_operator_route`），阈值 15，违规 `0`。
- 新增代码较高函数：`handle_request` 14、`resolve_operator_route` 14、`seed_example_operators` 12、`matches_filter` 11、`load_operator_store` 9，均低于阈值。

## 6. 变异测试

### 6.1 默认门禁抽样

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 候选总数：388；抽样前 20 个（位于 `shared`）。
- 结果：击杀 20 / 存活 0 / 错误 0，得分 **100%**。

### 6.2 新增包定向抽样

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80 core runtime backend`
- 首轮结果：候选 322，抽样 20，击杀 16 / 存活 4 / 错误 0，得分 **80%**。
- 存活变异与处理：

| 存活变异 | 根因 | 反馈动作 | 结果 |
| --- | --- | --- | --- |
| `core/registry.mbt:71` 循环 `index + 1`（算术/常量） | 删除测试只覆盖单元素存储 | 新增多版本/多 id 删除测试 | 已击杀 |
| `core/registry.mbt:73` `&& -> \|\|` | 删除条件未覆盖“同 id 不同版本/同版本不同 id” | 新增仅删除指定版本的断言 | 已击杀 |
| `core/registry.mbt:102` `page_size 20 -> 21` | 未断言默认分页字段 | 在列表测试中断言 `page=1`、`page_size=20` | 已击杀 |

- 复测结果（同一 20 样本）：击杀 20 / 存活 0 / 错误 0，得分 **100%**。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 列表排序与非数字版本比较结果不符预期 | `moon test core` | MoonBit `String::compare` 为 SHORTLEX（长度优先），非字典序 | 新增显式逐字符 `compare_lexicographic` 用于 id 排序与非数字版本回退 | `core/registry_wbtest.mbt` 列表排序与版本比较用例 | 关闭 |
| 测试 helper 编译错误（无 `raise` 调用 `fail`、trait 方法直调、未忽略返回值） | `moon check` | 测试 helper 未声明错误效果/未用 trait 泛型调用 | 改用 `abort`、`must_get_operator`、`ignore` | `core/registry_wbtest.mbt` 8/8 | 关闭 |
| `runtime` 保存函数类型不匹配（`catch` 返回 `Result`） | `moon check` | `@fs` API 返回 `Unit`，`catch` 分支需返回 `Unit` | 抽出 `ensure_data_dir`/`write_temp_file`/`replace_file` 返回 `String?` | `runtime/operator_store_wbtest.mbt` 6/6 | 关闭 |
| 后端 `method` 保留字、泛型函数语法与 `ApiResponse` 方法解析 | `moon check` | MoonBit 保留字/泛型函数声明顺序/派生扩展未生成方法 | 改名为 `http_method`、`pub fn[T : ...]`、`@json.ToJson::to_json` | `backend` 全部测试 | 关闭 |
| 4 个存活变异 | 定向变异测试 | 删除循环边界与默认分页未断言 | 补充测试断言 | `core/registry_wbtest.mbt` | 关闭 |
| 后端测试 helper 缺少 `raise` 标注 | `moon check` | 测试 helper 调用 `@json.from_json`/`assert_*` | 标注 `raise` | `backend/operator_api_wbtest.mbt` | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- 持久化测试全部使用 `@fs.tmpdir` 随机临时目录并在结束时清理；API 测试使用 `127.0.0.1:0` 随机端口；不依赖固定时间/端口/网络。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 0 违规、默认变异抽样 100%（≥80%）、定向变异抽样复测 100%、前端构建。
- 观测/未执行项：JS target 测试在当前沙箱因无 Node 未执行（CI 配置 Node 20）；覆盖率未设置自动阻断阈值（核心逻辑已 ≥ 80%，`shared` 100%）。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| Sprint 4 复用注册表查询与 `validate_params` 实现流水线校验/规划，并补充 DAG/环检测/能力检查测试 | L3 分层经济 / 契约先行 | 开发 | 0.1.4 |
| 为 `runtime` 存储 IO 失败路径设计可注入文件系统或故障钩子，提升可测性 | A1 可观测性 / 边界覆盖 | 开发 | 0.1.5 |
| 周度工作流扩大变异样本覆盖 `core`/`runtime`/`backend` 全量候选 | L7 闭环增值 | 开发 | 持续 |
| 在具备 Node 的环境/CI 完整运行 JS target 测试并归档覆盖率 | A1 可观测性 | 开发 | 持续 |
