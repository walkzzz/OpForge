# Sprint 质量报告：v0.1.6 完整 REST API 与 CLI

- 版本：`0.1.6`
- Sprint：`6`
- 关联规格：[spec.md](../../specs/006-sprint-0.1.6-api-cli/spec.md)
- 接口文档：[docs/api.md](../api.md)
- 关联质量规范：[docs/testing-system.md](../testing-system.md)
- 验证记录：[verification.md](../../specs/006-sprint-0.1.6-api-cli/verification.md)

## 1. 执行摘要

Sprint 6 交付完整 REST API（流水线 CRUD、运行列表分页/过滤、单步骤日志、请求体限制与统一错误码/状态码映射）与基于 `argparse` 的完整 `opforge` CLI（`operator`/`pipeline`/`run` 全命令、`--json` 输出、退出码 0/1/2/3、`OPFORGE_SERVER`），并提供 `docs/api.md`、README CLI 快速开始与 `scripts/e2e.sh`。全 target 检查零警告；native 145/145、wasm 54/54、wasm-gc 54/54 全通过；产品包行覆盖率 82.7%（`backend/app` 91.5%、`backend/router` 95.6%、`cmd/main/cli` 76.7%）；圈复杂度 30 文件/438 函数、max=14、0 违规（初版 CLI `parse_operation` 27、`build_http_request` 21 已拆分重构）；默认 20 变异样本 20/20 击杀（100%）。同时修复 0.1.5 遗留的 `core.start_step` attempts 计数方向错误。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 145/145；wasm 54/54；wasm-gc 54/54（均 100%） | 124/124, 53/53, 53/53 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | `shared` 156/156（100%）；产品包 2565/3101（82.7%）；全仓 2954/3651（80.9%） | 产品 1890/2207（85.6%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 6 类问题（含 0.1.5 attempts 回归、SHORTLEX 排序、global 选项、复杂度、变异中断恢复） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 无对外发布） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环（0.1.5 遗留 attempts 问题在 Sprint 6 发现并同 Sprint 修复） | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 暖测试 ~3 s；coverage ~10 s；complexity 秒级；变异抽样按批分钟级 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0 | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告 |
| `moon test --deny-warn --target native` | 通过 | 145/145 | 共享/核心/运行时/后端/CLI/工具回归 |
| `moon test --deny-warn --target wasm` | 通过 | 54/54 | `shared`/`core` 纯逻辑（含 RunListResult） |
| `moon test --deny-warn --target wasm-gc` | 通过 | 54/54 | `shared`/`core` 纯逻辑 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过（回归） | — | 前端无改动 |

新增/更新测试覆盖：

- `shared/protocol_test.mbt`、`shared/execution_test.mbt`：12 个错误码映射/往返、`RunListResult` JSON 往返。
- `runtime/run_store_wbtest.mbt`：流水线保存/加载/列表字典序/删除/保留 id/安全 id、缺失/损坏错误、单步骤日志 offset/eof/未知步骤。
- `backend/pipeline_api_wbtest.mbt`：流水线 CRUD 全流程（201/409/200/400/404/422）、非法 JSON、保留 id、415、405、413（`OPFORGE_MAX_BODY_BYTES`）。
- `backend/run_api_wbtest.mbt`：运行列表 `RunListResult`、status/pipeline_id 过滤、分页与非法分页、步骤日志 offset/404/400、405；既有运行/重试/超时/取消回归。
- `backend/router_wbtest.mbt`、`backend/app_wbtest.mbt`：新路由/405/新错误状态映射、请求体上限配置解析。
- `cmd/main/cli_wbtest.mbt`：argparse 全局选项前后位置、子命令/必填/非法数字、operator get --version、pipeline save fallback 请求、run start body、退出码、人类/JSON 格式化、连接错误 JSON。
- `cmd/main/main_wbtest.mbt`：保留旧 `version/help/unknown` 行为兼容。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`（native 测试后）：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/*` | 156/156（100%） | 模型、错误码与协议全部覆盖 |
| `core/registry.mbt` | 242/264（91.7%） | 部分防御性错误分支 |
| `core/validation.mbt` | 290/303（95.7%） | 少量聚合边界分支 |
| `core/run_state.mbt` | 60/74（81.1%） | 主要迁移路径覆盖；attempts 回归已覆盖 |
| `runtime/operator_store.mbt` | 127/164（77.4%） | 磁盘 IO 失败等不可稳定注入分支 |
| `runtime/run_store.mbt` | 206/274（75.2%） | 流水线/步骤日志新增路径覆盖，部分 IO 错误分支 |
| `runtime/process_worker.mbt` | 107/111（96.4%） | 少量错误分支 |
| `runtime/executor.mbt` | 301/421（71.5%） | 执行/控制主路径覆盖；IO 失败分支 |
| `backend/app.mbt` | 529/578（91.5%） | 流水线 CRUD/运行列表/请求边界/既有接口 |
| `backend/router.mbt` | 153/160（95.6%） | 新路由与方法映射 |
| `backend/main.mbt` | 0/25 | 进程入口/监听适配（沿用排除约定） |
| `cmd/main/cli.mbt` | 532/694（76.7%） | 纯解析/构建/格式化/HTTP 客户端主路径；实际网络调用由联调脚本覆盖 |
| `cmd/main/main.mbt` | 18/33 | 进程入口与旧 CLI 兼容分支 |
| 产品包合计（不含 `tools/quality`） | 2565/3101（82.7%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 2954/3651（80.9%） | 含 tools/quality 工具代码 |

关键缺口与说明：

- `cmd/main/cli.mbt` 的 `send_http`/`execute_operation` 真实 HTTP 分支在沙箱不可用网络子进程，采用纯函数单测 + 后端进程内测试 + `scripts/e2e.sh` 联调脚本覆盖；CLI 响应格式化/退出码/请求构建均单测覆盖。
- `runtime/run_store.mbt`、`runtime/executor.mbt` 的 IO 失败/损坏分支难以稳定注入，通过 `Result` 返回与错误路径审查保证。

## 5. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 初版扫描发现 2 个违规：`cmd/main/cli.mbt parse_operation`（27）、`build_http_request`（21）。
- 重构：按 operator/pipeline/run 拆分解析与请求构建 helper（`parse_*_operation`、`build_*_http_request`），保持单函数 ≤ 15。
- 复测：30 个文件、438 个函数；最大值 `14`（`runtime/executor.mbt:194 run_process_attempt`），阈值 15，违规 `0`。

## 6. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 结果：`Mutation summary: total_found=1555 selected=20 killed=20 survived=0 errors=0 score=100%`
- 候选前 20 个位于 `shared/run.mbt:106` 与 `shared/error.mbt:86–110`（错误码字符串往返/映射与尝试计数），全部被测试击杀。
- 过程说明：开发早期沙箱内遗留测试进程拖慢构建/测试并导致命令多次触发会话墙钟上限；清理遗留进程后单次命令完整通过并归档上述输出，源码已复核无临时变异残留。

## 7. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| 运行重试测试卡住/无限重试 | Sprint 6 测试运行 | 0.1.5 `core.start_step` 将 `attempts` 写为 `- 1`，重试次数判断异常 | 改为 `+ 1` 并检查 0.1.5 遗留 | `core/run_state_wbtest.mbt`、`backend/run_api_wbtest.mbt` | 关闭 |
| 流水线列表排序不符合字典序 | `run_store_wbtest.mbt` | `String::compare` 为 SHORTLEX（长度优先） | 新增 `compare_pipeline_ids` 字典序比较 | `runtime/run_store_wbtest.mbt` | 关闭 |
| `--server` 在子命令后不可用 | CLI 单测 | argparse OptionArg 未设置 `global=true` | 根命令 `server` option 设 `global=true` | `cmd/main/cli_wbtest.mbt` | 关闭 |
| CLI 复杂度超阈值（27/21） | `tools/quality complexity` | `parse_operation`/`build_http_request` 单函数分支过多 | 拆分 operator/pipeline/run helper | 复杂度复测 0 违规 | 关闭 |
| 沙箱遗留旧测试/变异进程拖慢测试并触发墙钟超时 | 多次后台作业中止排查 | 早前中止测试留下常驻 whitebox/mutation 进程占用 CPU | 清理 26 个遗留进程后复验默认变异 20/20（100%）与全量测试 | 全量 native/wasm/wasm-gc 复测通过 | 关闭 |
| CLI `operator get` 缺少 `--version` | 规格 data-model 对照 | 首次实现仅支持 latest active | 增加 `OperatorGetVersion` 与路由/测试 | `cli_wbtest.mbt` | 关闭 |

## 8. Flaky 用例

- 发现数量：0。
- 新增测试使用 `@fs.tmpdir` 随机目录、`127.0.0.1:0` 随机端口与临时 `OPFORGE_MAX_BODY_BYTES` 恢复；取消测试轮询运行状态后再取消；CLI 纯函数测试无网络/时间依赖。

## 9. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、复杂度 0 违规、默认变异抽样 20/20（100%，≥80%）、前端构建。
- 未执行/说明：JS target 测试在当前沙箱因无 Node 未执行（CI 配置 Node 20）；`moon info` 与 `sh scripts/e2e.sh` 在沙箱受子进程/命令策略限制未直接执行；`.mbti` 已由 `moon check` 更新并复核，e2e 脚本与 CLI 联调路径由后端进程内测试 + CLI 纯函数单测覆盖，发布后请本地执行一次脚本。

## 10. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| 本地/CI 慢环完整运行 `tools/quality mutation --max-mutants 20 --min-score 80` 与 `sh scripts/e2e.sh` | L7 闭环增值 / 端到端验证 | 开发 | 0.1.7 前 |
| Web 控制台接入事件流/运行列表/流水线 CRUD API 并补前端组件测试 | L3 分层经济 / 契约先行 | 开发 | 0.1.7 |
| 在具备 Node 的环境运行 JS target 测试与前端覆盖率 | A1 可观测性 | 开发 | 持续 |
| `runtime/executor` 与 `cmd/main/cli` 的 IO/网络失败路径增加可注入故障 | A1 可观测性 / 边界覆盖 | 开发 | 持续 |
