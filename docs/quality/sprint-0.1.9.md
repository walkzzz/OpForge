# Sprint 质量报告：v0.1.9 加固与 0.1.x 稳定版

- 版本：`0.1.9`
- Sprint：`9`
- 关联规格：[spec.md](../../specs/009-sprint-0.1.9-hardening/spec.md)
- 安全审计：[docs/security.md](../security.md)
- 性能基线：[docs/performance.md](../performance.md)
- 已知问题：[docs/known-issues.md](../known-issues.md)
- 验证记录：[verification.md](../../specs/009-sprint-0.1.9-hardening/verification.md)

## 1. 执行摘要

Sprint 9 完成 0.1.x 稳定版加固：子进程/路径安全策略（无 shell、程序/参数 NUL 与 `..` 拒绝、cwd 词法规范化、`OPFORGE_ALLOWED_PROGRAMS` 白名单）；HTTP 请求超时与并发上限、内部错误脱敏、请求体与 JSON 深度/大小限制；统一 stderr 结构化 JSON 日志（级别可配、请求/运行 id 与错误码，runtime/backend/mcp 关键操作接入）；持久化数据 `schema_version` 严格校验与损坏备份；性能基线工具 `tools/perf` 与文档；e2e 脚本覆盖校验失败/执行失败/超时/MCP 无效流水线与 `make e2e`、CI Ubuntu e2e job；安全/性能/已知问题/ADR/规格包/质量报告与版本 0.1.9 收口。全 target 检查零警告；native 178/178、wasm 74/74、wasm-gc 74/74；全仓覆盖率 80.5%（业务包 84.1%）；复杂度 43 文件/636 函数 max=15 零违规；变异抽样 20/20（100%）。

## 2. 状态向量

| 分量 | 指标 | 本 Sprint | 上 Sprint | 目标 | 状态 | 数据来源 |
| --- | --- | --- | --- | --- | --- | --- |
| p | 测试通过率 | native 178/178；wasm 74/74；wasm-gc 74/74（均 100%） | 169/169, 71/71, 71/71 | 100% | 达标 | `moon test` |
| cΔ | 覆盖率 | 全仓 4136/5141（80.5%）；业务包（不含 `tools/quality`/`tools/perf`）3903/4639（84.1%）；`shared/log.mbt` 63/66、`shared/json_limits.mbt` 42/44，其余既有 shared 100% | 产品 3571/4269（83.7%）；全仓 3804/4663（81.6%） | 核心逻辑 ≥ 80% | 达标 | `moon coverage analyze -- -f summary` |
| d | 缺陷密度 | 0 遗留；开发期闭环 6 类问题（见第 7 节） | 0 遗留 | 0 遗留 P0/P1 | 达标 | 质量记录 |
| e | 缺陷逃逸率 | N/A（0.1.x 稳定版刚发布，试用反馈待采集） | N/A | 试用期起采集 | 暂无数据 | 发布反馈 |
| τ | 平均修复时长 | 同 Sprint 闭环（复杂度拆分、schema 错误优先级、白名单 `.exe`、日志变异补测） | 同 Sprint 闭环 | 同 Sprint 关闭 | 达标 | 开发记录 |
| t_fb | 反馈时长 | check 暖缓存秒级；native 暖测试 ~4s；coverage ~10s；complexity 秒级；变异抽样分钟级；perf 秒级 | 同量级 | 本地 fast ≤ 2 分钟 | 达标 | 执行记录 |
| f | Flaky 率 | 0（native/wasm/wasm-gc 连续通过；未依赖固定端口/外部网络） | 0 | 0 | 达标 | 测试记录 |

## 3. 测试执行结果

| 命令 | 结果 | 通过/总数 | 备注 |
| --- | --- | --- | --- |
| `moon fmt` | 通过 | — | 无格式差异 |
| `moon check --deny-warn --target all` | 通过 | — | 零错误零警告（含 mcp/tools/perf native 与既有 js/wasm） |
| `moon test --deny-warn --target native` | 通过 | 178/178 | 既有 169 + `shared/log_test` 3（含 JSON 限制）+ `runtime/process_worker_wbtest` 1 + `runtime/operator_store_wbtest` 2 + `runtime/run_store_wbtest` 1 + `backend/app_wbtest` 1 + `backend/router_wbtest` 1（含调整/合计 9 个新增，详见文件） |
| `moon test --deny-warn --target wasm` | 通过 | 74/74 | 既有 71 + `shared/log_test` 3 |
| `moon test --deny-warn --target wasm-gc` | 通过 | 74/74 | 同上 |
| `moon test --deny-warn --target js` | 未在当前环境执行 | — | 沙箱无 Node；CI 配置 Node 20 |
| `moon build frontend --target js` | 通过 | — | Rabbita bundle 构建成功 |
| `moon build mcp --target native` | 通过 | — | 生成 `mcp.exe` |
| `moon run tools/perf --target native` | 通过 | — | 基线数据见第 5 节与 `docs/performance.md` |
| `sh scripts/e2e.sh` | 未在当前环境执行 | — | 沙箱禁止 `sh` 且升级执行未获批准；脚本已扩展并接入 `make e2e` 与 CI Ubuntu e2e job，需本地/CI 复验 |

新增/调整测试覆盖：

- `shared/log_test.mbt`（3 组）：日志级别解析/阈值（大小写、`warn`/`warning`、非法回退、全组合启用判断、代码串）；结构化日志行字段/转义/可选字段省略；JSON 大小/深度/字符串转义/结构错误/受限解析。
- `runtime/process_worker_wbtest.mbt`：`normalize_fs_path`（POSIX/Windows/`.`/`..`/重复分隔符）、`validate_process_cwd`（越界/前缀相似/驱动器切换）、白名单解析与校验（大小写/`.exe`/空=不限制/禁止程序）、程序/参数穿越与 NUL 拒绝。
- `runtime/operator_store_wbtest.mbt`：不兼容 `schema_version=9.9` 被拒绝并备份 `.corrupt`；深嵌套 JSON 被拒绝并备份。
- `runtime/run_store_wbtest.mbt`：未来 schema 运行记录/流水线拒绝且错误含 `schema_version`；81 层深 JSON 拒绝。
- `backend/app_wbtest.mbt`：超时/并发默认值与非法回退；请求 JSON 深度/大小限制（1 MiB+）与 run 请求深 JSON。
- `backend/router_wbtest.mbt`：`InternalError` 响应消息替换为 `internal server error`。

## 4. 覆盖率

执行 `moon coverage analyze -- -f summary`（native 测试后）：

| 范围 | 覆盖行/总行 | 说明 |
| --- | --- | --- |
| `shared/log.mbt` | 63/66 | 日志级别/格式化/阈值新增逻辑（少量防御分支） |
| `shared/json_limits.mbt` | 42/44 | 大小/深度/字符串/结构限制 |
| `shared` 其他既有文件 | 100% | 模型、错误码、协议与版本常量 |
| `mcp/protocol.mbt` | 120/125 | 协议解析/错误/版本协商/工具定义（含行限制） |
| `mcp/schema.mbt` | 65/70 | ParamSpec→JSON Schema |
| `mcp/cli.mbt` | 22/24 | 启动参数解析 |
| `mcp/tools.mbt` | 225/308 | 7 工具主路径与错误路径 |
| `mcp/server.mbt` | 58/83 | 分发/stdio 循环/工具日志 |
| `mcp/log.mbt` | 16/17 | MCP 日志适配 |
| `mcp/main.mbt` | 0/28 | 进程入口（沿用入口排除约定） |
| `console/model.mbt` | 367/388 | 既有控制台状态机 |
| `core/registry.mbt` | 242/264 | 既有注册表 |
| `core/validation.mbt` | 290/303 | 既有校验 |
| `core/run_state.mbt` | 60/74 | 既有状态机 |
| `runtime/executor.mbt` | 321/441 | 执行/IO/日志分支 |
| `runtime/operator_store.mbt` | 134/172 | 存储/损坏备份分支 |
| `runtime/run_store.mbt` | 218/294 | 流水线/日志/运行 IO 分支 |
| `runtime/process_worker.mbt` | 206/224 | 进程策略/路径/白名单 |
| `backend/app.mbt` | 544/596 | HTTP 路由/超时/并发/JSON 限制 |
| `backend/router.mbt` | 156/163 | 路由与错误脱敏 |
| `backend/log.mbt` | 33/35 | 后端日志适配与参数解析 |
| `backend/main.mbt` | 0/25 | 进程入口（沿用入口排除约定） |
| `cmd/main/cli.mbt` | 532/694 | 既有 CLI |
| `cmd/main/main.mbt` | 18/33 | 既有入口 |
| `tools/perf/main.mbt` | 0/108 | 基准工具（入口，不计入业务包） |
| `tools/quality/*` | 233/394 | 质量工具（不计入业务包） |
| 业务包合计（不含 `tools/quality`/`tools/perf`） | 3903/4639（84.1%） | 核心逻辑 ≥ 80% 达标 |
| 全仓合计 | 4136/5141（80.5%） | 含 `tools/quality` 与 `tools/perf` |

说明：`frontend/*.mbt` 为 js-only，native 覆盖率不统计；`mcp/main.mbt`/`backend/main.mbt` 进程入口与工具入口不计入逻辑达标判断。

## 5. 性能基线

执行 `moon run tools/perf --target native`（native debug，临时目录，固定样例）：

```json
{
  "registry_list_1000_iterations": 50,
  "registry_list_1000_total_ms": 51,
  "registry_list_1000_avg_ms": 1.02,
  "registry_query_keyword_iterations": 100,
  "registry_query_keyword_total_ms": 49,
  "registry_query_keyword_avg_ms": 0.49,
  "pipeline_100_plan_iterations": 20,
  "pipeline_100_plan_total_ms": 158,
  "pipeline_100_plan_avg_ms": 7.9,
  "concurrent_runs_4_ms": 81,
  "concurrent_runs_succeeded": 4,
  "log_append_iterations": 300,
  "log_append_ms": 1120,
  "log_append_bytes": 77100,
  "log_append_bytes_per_sec": 68839
}
```

详细样例、复现方式与观察见 [docs/performance.md](../performance.md)。结论：注册表查询 <3ms/次、100 步计划 ~6–8ms/次、4 并发运行 ~70–81ms、日志追加 ~67–69 KB/s（调试构建），无严重瓶颈，不做硬阈值门禁。

## 6. 圈复杂度

- 工具：`moon run tools/quality --target native -- complexity --max 15`
- 结果：43 个文件、636 个函数；最大值 `15`（`runtime/executor.mbt:194 run_process_attempt`），阈值 15，违规 `0`。
- 本轮将 `runtime/process_worker.mbt` `normalize_fs_path`（初版 23）与 `shared/json_limits.mbt` `validate_json_limits`（初版 17）按职责拆分辅助函数；默认扫描路径与质量工具保持业务包范围（`tools/quality`、`tools/perf` 为工具目录，不纳入该门禁）。

## 7. 变异测试

- 命令：`moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80`
- 首轮：`total_found=2107 selected=20 killed=17 survived=3 errors=0 score=85%`（存活位于 `shared/log.mbt` 的 `warn` 字面量与日志等级数值映射）。
- 补测/重构后复跑：`total_found=2109 selected=20 killed=20 survived=0 errors=0 score=100%`。原数值映射改为显式 `(min_level, level)` 匹配并补齐 `warn`/`warning`/全等级组合断言，存活项清零。

## 8. 缺陷与反馈闭环

| 缺陷/问题 | 来源 | 根因 | 修复 | 回归测试 | 状态 |
| --- | --- | --- | --- | --- | --- |
| `shared/log_test.mbt` 黑盒测试未限定包名与 `Error` 歧义 | `moon check --deny-warn` | 黑盒测试需 `@shared.`；`Error` 同时属于 `ValidationSeverity`/`LogLevel` | 统一 `@shared.*` 并用 `LogLevel::Error` 消歧 | `moon check`、shared 3 测试 | 关闭 |
| `normalize_fs_path` 复杂度 23 > 15 | complexity 门禁 | 单函数承担拆分/归一化/拼接 | 抽出 `split_fs_path_parts`/`fs_drive_prefix`/`normalize_fs_parts`/`join_fs_parts` | complexity 0 违规、路径测试 | 关闭 |
| `validate_json_limits` 复杂度 17 > 15 | complexity 门禁 | 大小/字符串状态/深度/错误分支集中 | 抽出 `check_json_size`/`advance_json_string_state`/`update_json_depth`/`scan_json_structure` | complexity 0 违规、JSON 限制测试 | 关闭 |
| 未来 schema 最小 JSON 被误报 corrupt | run_store 新测试失败 | 先完整解码后检查版本，缺字段提前解码失败 | 先从原始 JSON 提取 `schema_version` 再解码，优先返回含 `schema_version` 错误 | `run_store_wbtest` 新测试 | 关闭 |
| 白名单 `GIT` 不匹配 `C:\Git\git.exe` | process_worker 新测试失败 | basename 含 `.exe` 与配置名直接比较 | 容忍可选 `.exe` 后缀（双侧）并保持大小写不敏感 | `process_worker_wbtest` 新测试 | 关闭 |
| 变异存活 3/20（85%） | mutation 门禁 | `parse_log_level("warn")` 未断言；等级数值等价/覆盖不足 | 增加 `warn`/`warning` 与全组合阈值断言；改为显式匹配消除数值等价项 | mutation 20/20（100%） | 关闭 |
| 日志阈值测试断言方向写反（`log_level_enabled` 参数顺序） | 补测时测试失败 | 误写 `!enabled(Warn, Error)` | 修正语义并补充 Debug/Error 组合断言 | native/wasm/wasm-gc 178/74/74 通过 | 关闭 |

## 9. Flaky 用例

- 发现数量：0。
- runtime 测试均使用独立临时目录；性能工具在临时目录运行且无网络；backend 测试使用进程内请求/路由与固定输入；测试不依赖共享端口或外部服务。Windows 临时目录清理沿用 best-effort（Sprint 8 修复）。

## 10. 门禁结果与豁免

- 通过：`moon fmt`、`moon check --deny-warn --target all`、native 178/178、wasm 74/74、wasm-gc 74/74、`moon build frontend --target js`、`moon build mcp --target native`、覆盖率观测（全仓 80.5%/业务包 84.1%）、复杂度 0 违规、变异 20/20（100%）、性能基线输出。
- 未在当前沙箱执行：`moon test --target js`（无 Node；CI 配置 Node 20）、`sh scripts/e2e.sh`（沙箱禁止 `sh`，升级执行未获批准；脚本已更新并接入 `make e2e` 与 CI Ubuntu e2e job）。需在本地 Git Bash/CI 复验一次 e2e 全流程并查看 CI 结果。
- CI：`.github/workflows/stable_check.yml` 保持全 target check/test、前端构建、fmt diff、release 测试、复杂度、覆盖率，并新增 `e2e (ubuntu-latest)` job 运行 `sh scripts/e2e.sh`。

## 11. 调整与后续行动

| 行动 | 对应理论项 | 负责人 | 截止 |
| --- | --- | --- | --- |
| 本地/CI 运行 `sh scripts/e2e.sh` 复验新增的校验失败/执行失败/超时/MCP 无效流水线场景 | 端到端验证 | 开发 | 发布后立即 |
| 在具备 Node 的环境运行 JS target 测试与前端覆盖率 | A1 可观测性 | 开发 | 持续 |
| 评估将 `tools/perf` 纳入复杂度扫描（当前 `main` 若显式扫描为 16，可拆分后纳入） | 质量门禁范围 | 开发 | 0.2.x |
| 实现 `schema_version` 迁移框架与跨进程数据目录锁 | 兼容性/一致性 | 开发 | 0.2.x |
| 日志批量写入/轮转与保留策略（当前 ~67–69 KB/s 调试构建） | 可观测性与性能 | 开发 | 0.2.x |
| 按 0.2.x roadmap 接入外部算子生态、并行调度与 GPU/CPU 路由 | 路线图 | 开发 | 0.2.x |
