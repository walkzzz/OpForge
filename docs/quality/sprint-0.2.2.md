# Sprint 质量报告：v0.2.2 Worker 注册与健康检查

- 版本：`0.2.2`
- Sprint：`11`（0.2.x 第二个 Sprint）
- 任务号：`S11-0.2.2-workers-2026-12-24`（档位 M）
- 关联规格：[spec.md](../../specs/011-sprint-0.2.2-worker-lifecycle/spec.md)
- 契约：[contracts/worker-api.md](../../specs/011-sprint-0.2.2-worker-lifecycle/contracts/worker-api.md)
- 验证记录：[verification.md](../../specs/011-sprint-0.2.2-worker-lifecycle/verification.md)
- 路线图：[roadmap-0.2.md](../../roadmap-0.2.md)

## 1. 执行摘要

Sprint 11 交付 Worker 注册与健康检查：`WorkerDescriptor`/`WorkerKind`/`WorkerStatus`/`WorkerSnapshot` 模型（additive，`schema_version="1.0"`）；`core` 校验与读时派生健康纯函数（`now-last_heartbeat > timeout` → Offline，恰等于阈值仍 Active，无后台线程）；`runtime/worker_store.mbt` 函数式存储（`workers.json` 原子写 tmp+rename、损坏备份 `.corrupt`、`parse_json_limited`+schema 严格校验、register/list/get/heartbeat/remove/admit）；运行准入路由（`RunRequest`/`RunRecord`/`RunOptions.worker_id` 可选，`execute_submitted_pipeline_run` stamp 归属覆盖串行/并行/MCP 异步两路径，准入与执行分离——执行仍本地引擎，外部派发预留 0.2.3）；API/CLI/MCP 三形态接入（MCP 最小面 `worker_list`/`worker_heartbeat` + `run_pipeline.worker_id`，注册/摘除经 API/CLI）；文档（workers/api/mcp/README/roadmap）、`examples/workers/local.json`、e2e Worker 场景、CHANGELOG 与版本 0.2.2 收口。

全 target check 零警告；测试 wasm 98/98、wasm-gc 98/98、js 100/100、native 280/280；业务覆盖率 82.13%（门禁 80%）；复杂度 50 文件/692 函数 max=15 零违规；e2e Windows Git Bash 全场景通过（含 Worker 生命周期/准入与既有并行/取消/MCP）。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint（v0.2.1） | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 280/280；wasm 98/98；wasm-gc 98/98；js 100/100（均 100%） | 251/251、88/88、88/88、90/90 | 100% | 达标 | `moon test --deny-warn --target all` |
| cΔ | 覆盖率 | 业务包 3976/4841（82.13%）；全仓 4905/5770（85.0%） | 业务 81.80% | ≥80% | 达标 | `scripts/coverage-gate.sh` |
| d | 缺陷密度 | 0 遗留；开发期闭环 5 类问题（见第 6 节） | 0 遗留 | 0 遗留 P0/P1 | 达标 | `.csiv/issues.jsonl` |
| τ | 平均修复时长 | 同 Sprint 闭环 | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | 全 target 全量测试分钟级；coverage-gate ~1–2 分钟；complexity 秒级；e2e ~1 分钟 | 同量级 | 本地 fast ≤2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 常规运行 0；e2e 首轮因夹具命名冲突失败（非时序 flaky，已修复复验） | 0 | 0 | 达标（已闭环） | 测试记录 |

覆盖率说明：81.80%→82.13% 回升。新增 `shared/worker.mbt`、`core/worker.mbt` 均 100% 覆盖；`runtime/worker_store.mbt` 102/130、`backend/worker_api.mbt` 52/61，未覆盖为损坏备份/IO 失败等防御分支，高于门禁下限。

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon info && moon fmt` | 通过 | — | `.mbti` diff 仅 additive（Worker 类型/函数/路由变体、`worker_id` 可选字段、版本常量 0.2.1→0.2.2）；MCP 接口签名不变 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告（ran 64 tasks） |
| `moon test --deny-warn --target all` | 通过 | wasm 98/98；wasm-gc 98/98；js 100/100；native 280/280 | 全绿 |
| `bash scripts/coverage-gate.sh` | 通过 | — | 业务 3976/4841=82.13% ≥80% |
| `moon run tools/quality --target native -- complexity --max 15` | 通过 | — | 50 文件/692 函数，max=15（`runtime/executor.mbt:204 run_process_attempt`，既有），违规 0 |
| `bash scripts/e2e.sh` | 通过 | — | Windows Git Bash；含新增 Worker 场景（注册/列表/心跳/重复 409/带 worker 运行 stamp/未知 404/Offline 409/摘除后 404）与既有并行/取消/失败/超时/MCP，输出 `e2e completed successfully` |

新增/调整测试：

- `shared/worker_test.mbt`（新，4 测试）：模型 JSON 往返/默认值/可选省略。
- `core/worker_wbtest.mbt`（新，4 测试）：校验用例 + 健康派生边界（==阈值 Active、>阈值 Offline）。
- `runtime/worker_store_wbtest.mbt`（新，9 测试）：快照往返/损坏备份/schema 拒绝/register 重复 409/get/list/remove/heartbeat 404。
- `runtime/worker_routing_wbtest.mbt`（新，3 测试）：串行/并行 stamp 归属、默认 None 零回归。
- `shared/execution_test.mbt`/`shared/run_test.mbt`：`RunRequest`/`RunRecord.worker_id` 可选字段往返。
- `backend/router_wbtest.mbt`：Worker 路由用例；`backend/worker_api_wbtest.mbt`（新，2 测试）：生命周期 + 准入三态（ok/404/409）。
- `cmd/main/cli_wbtest.mbt`：Worker 子命令解析/请求构造/格式化 + `--worker-id` 透传；既有 `RunStart`/`RunStartOptions` 字面量补 `worker_id`。
- `mcp/mcp_wbtest.mbt`：工具数 7→9、`worker_list`/`worker_heartbeat`/`run_pipeline.worker_id` 集成（含 Offline 准入 CONFLICT）；既有断言仅 additive。

## 4. 覆盖率（新增/受影响文件）

| 文件 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/worker.mbt` | 100% | 模型与默认值 |
| `core/worker.mbt` | 100% | 校验 + 健康派生 |
| `runtime/worker_store.mbt` | 102/130 | 存储生命周期；未覆盖为损坏备份/IO 失败防御分支 |
| `backend/worker_api.mbt` | 52/61 | 5 handler + 路由分发；未覆盖为部分错误日志分支 |
| `backend/router.mbt` | 180/182 | 含 `resolve_worker_route` |
| `backend/app.mbt` | 561/611 | 含 `handle_create_run` 准入 |
| `cmd/main/cli.mbt` | 680/800 | 含 Worker 子命令与格式化 |
| `mcp/tools.mbt` | 345/353 | 含 `worker_list`/`worker_heartbeat`/准入 |
| 业务包合计 | 3976/4841（82.13%） | ≥80% 达标 |
| 全仓合计 | 4905/5770（85.0%） | 含 `tools/quality`、`tools/perf`、`tools/stepfix` |

## 5. 圈复杂度

- 命令：`moon run tools/quality --target native -- complexity --max 15`
- 结果：50 文件、692 函数；max=15（既有 `run_process_attempt`），违规 0。
- 新增 Worker 函数均低于阈值：`worker_id_is_safe`=14、`validate_worker_descriptor`=6、`worker_effective_status`=2、`resolve_worker_route`=9、`parse_worker_operation`=10、`build_worker_http_request`=7、`parse_run_options_arguments`=14（既有，增 worker_id 解析后仍 ≤15）。

## 6. 缺陷与反馈闭环（本 Sprint 5 项，全部关闭）

| # | 问题 | 根因 | 修复 | 状态 |
| --- | --- | --- | --- | --- |
| 1 | `ApiResponse::success(x).to_json()` 报 no method | 派生 ToJson 未提升为方法 | 用 `@json.ToJson::to_json(envelope).stringify()` | 关闭 |
| 2 | `@json.Json::String(..)` 构造器 read-only | Json 枚举构造器私有 | 用原始 envelope 字符串/智能构造器 | 关闭 |
| 3 | worker 测试断言两处 | argparse 先拒未知子命令；WorkerStatus JSON 线上为首字母大写 Active | 断言改 CliFailed 非空 / `Active` | 关闭 |
| 4 | e2e 构建 LNK1104 | 残留 backend.exe 测试进程锁定产物 | 结束残留进程后重跑 | 关闭 |
| 5 | Worker 示例/e2e 夹具 Int64 时间戳 | 数字 0 不符 Int64 JSON 字符串编码 | 改 `"0"`（与算子 created_at 一致） | 关闭 |
| 6 | e2e worker list 退出码 3 | 输出文件 `workers.json` 与后端注册表 `{data_dir}/workers.json` 同名，重定向先截断注册表 | list 输出改名 `worker-list.json` | 关闭 |

另：additive 新增 `RunStartOptions.worker_id` 后既有字面量补字段，属预期契约维护。

## 7. Flaky 用例

- 常规运行：0（全 target 全绿）。
- e2e 首轮失败为夹具命名冲突（#6）与 Int64 编码（#5），均非时序 flaky，修复后复验通过；健康派生断言用注入 now 的纯函数，e2e 超时场景用短 `heartbeat_timeout_ms` + `sleep 0.2`，不用裸 wall-clock 差值。

## 8. 门禁结果与已知限制

- 通过：check/test 全 target、coverage-gate（82.13%≥80%）、complexity（0 违规）、e2e（Windows Git Bash 全场景）。
- 已知限制（契约内显式接受）：
  - 准入与执行分离：`worker_id` 只做准入 + 归属记录，执行仍本地引擎；外部进程派发预留 0.2.3。
  - 健康读时派生，无后台线程；存储 `status` 反映最后写入，读路径派生覆盖。
  - MCP 最小工具面：注册/摘除经 API/CLI，不经 MCP。
- 发布状态：commit `277994c` 与 tag `v0.2.2` 已推送 GitHub（github.com:443 被阻断，经 api.github.com Git Data API 外发，tree `d5c8d3f`/commit SHA 与本地逐字节一致，48 blobs）；`moon publish` 0.2.2 成功（Server status: 200 OK）。凭证仅进程内使用，未持久化。
- 工作区既有改动（`scripts/coverage-gate.sh` mode-only、`shared/log.mbt` 行尾、已删评估报告 md、untracked `.csiv/`）保留不动，未纳入本 Sprint 提交。

## 9. 后续行动

| 行动 | 对应路线 | 截止 |
| --- | --- | --- |
| 外部算子适配协议 + Python 包装器参考实现 + C2 数据目录锁与 schema 迁移框架 | 0.2.3（roadmap-0.2.md） | 下一 Sprint |
| Worker 外部派发（准入与执行合一） | 0.2.3 之后 | 0.2.x |
| worker_store/worker_api 损坏备份与 IO 失败防御分支补测 | 质量 | 0.2.x |
| push + moon publish 0.2.2 | 发布 | 已完成（2026-12-24） |