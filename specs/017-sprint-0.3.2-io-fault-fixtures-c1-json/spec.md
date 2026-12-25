# Sprint 17 (v0.3.2) 规格：A2 IO 故障夹具 + C1 去静默 JSON 降级

- task_id: S17-0.3.2-io-fault-fixtures-c1-json-2026-12-25
- 档位：M（测试夹具扩展 + 一处显式契约收口；可回滚；无持久化格式变更）
- 基线：0.3.1（cee28e6 + 补 fc337f6，tag v0.3.1，origin/main=fc337f6）
- 来源：`docs/quality/0.2.x-closure.md` 限制台账 L3/C1（A2 强制 IO 失败夹具、C1 去静默 JSON 降级）；`roadmap-0.3.md` Sprint 17（里程碑 M12）。

## 1. 目标（What/Why）

1. **A2 强制 IO 失败夹具**：把 `runtime/` 中「正常路径走不到、只有磁盘/进程/环境异常才触发」的防御分支纳入可测——通过真实制造 IO 失败（路径被普通文件占位、lock/数据文件被目录占位、快照校验失败、进程无法启动、日志目录无法创建、环境 allowlist 拒绝）而非 mock。
2. **C1 静默 JSON 降级收口**：CLI 对 `PipelineValidate` 2xx 响应的判定在响应体不可解码时**由静默 exit 0 改为显式 `INVALID_RESPONSE` 错误（exit 1）**；其余 JSON 解码回退点逐项登记台账并给出「显式错误 / 显式接受」判决（`docs/quality/silent-fallback-ledger.md`）。
3. **业务覆盖不降**，难触达分支覆盖率可观测上升；全门禁绿；四目标测试不降。

Why：S16 的定向变异暴露了「防御分支从未被真实异常驱动」的系统性风险（`@fs.exists` 吞错为 false 可致静默覆盖）；S18 起算子自动生成将程序化批量注册并跨进程写入，其前面的故障注入传感器必须先到位。同时 CLI `pipeline validate` 在 2xx 但 body 不可解码时 exit 0，会让脚本把「服务端返回了非预期响应」当成「流水线有效」——这是唯一的**语义性**静默降级点（其余为显示层回退或已显式报错），必须收口。

## 2. 事实基础（DISCOVER）

- 产品代码（非测试）JSON 解码站点共 31 处：`cmd/main/cli.mbt` 15、`backend/app.mbt` 5、`runtime/operator_store.mbt` 2、`runtime/run_store.mbt` 2、`runtime/worker_store.mbt` 1、`shared/json_limits.mbt` 1、`backend/log.mbt` 1、`backend/worker_api.mbt` 1、`mcp/protocol.mbt` 1、`mcp/tools.mbt` 1、`console/model.mbt` 1。
- 其中仅 `pipeline_report_is_invalid`（cli.mbt:1197）在解码失败时返回 `false` 并参与 **exit code** 决策（`format_http_response` 2xx 分支）；其余：
  - 显式错误：json_limits（Err）、operator_store:198/228、run_store:218/445、worker_store:51、worker_api:9、app:440/462/623/720/728、mcp/protocol:75、mcp/tools:177、cli:839/1034（均已返回结构化 Err）。
  - 显示层回退（stdout 原样输出原始 body，不影响 exit code）：cli 的 `format_*_body`（operator/validation/pipeline/run/log/worker/api_error）共 11 处 + console `parse_pipeline_id`（返回 None → 不跳转）；由 `cli_wbtest.mbt:804`「cli format helpers fall back to raw body」钉为既有契约。
  - 日志增强：`backend/log.mbt:64` 解析失败 → 错误码字段缺省（仅日志字段）。
- `cmd/main/cli.mbt:1197-1202` `pipeline_report_is_invalid` 与 1503-1529 `format_http_response`；既有测试 `cli_wbtest.mbt:612/617/813` 钉死旧 Bool 语义（613 行断言 `!pipeline_report_is_invalid(bad)` 即旧契约，本期显式变更，不属静默回归）。
- `cli.mbt` 含 489 个变异候选（`--list --max-mutants 400` 仍只到 1123 行），first-N 选择无法覆盖 1197+ 的变更行；S16 先例：把本期变更函数收敛到同包新文件 `cmd/main/http_response_policy.mbt`，使定向变异可定向（`moon run tools/quality -- mutation <文件>`）。
- 未覆盖防御分支（`.csiv/s17-uncovered.txt`，S16 终值）：`runtime/data_lock.mbt`（:34 mkdir 失败、:47 open 失败、:100 acquire Err 传播）、`runtime/operator_rmw.mbt`（:35 stat 失败、:44 read 失败、:55 校验失败、:74 保存失败）、`runtime/executor.mbt`（:196 spawn 失败、:240 allowlist 拒绝、:245 ensure logs 目录失败 等 61 行）、`runtime/operator_store.mbt` 22 行（含 :270 read 失败、:310 ensure_data_dir、:319 write_temp_file、:328 replace_file）、`run_store/worker_store/parallel_executor` 等。
- 强制 IO 失败手段（本机 Windows + MoonBit `@fs`）：把目标路径用**类型不符的占位物**占据（目录占文件路径 / 文件占目录路径）即可让 mkdir/read_text/open/write_text/rename 真实失败，无需替身。
- `@env.set_env_var` / `unset_env_var` 可用（`operator_store_wbtest.mbt:43` 既有先例），可向 `OPFORGE_ALLOWED_PROGRAMS` 注入拒绝态并在 defer 还原。
- 同包 wbtest 共享私有助手：`with_temp_data_dir`、`sample_operator`（operator_store_wbtest.mbt）、`with_exec_dir`、`exec_store`、`exec_plan`、`count_step`（execution_wbtest.mbt）可直接复用。

## 3. 范围（In Scope）

- **T1 C1 收口（产品代码）**：`pipeline_report_is_invalid(String) -> Result[Bool, String]`（解码失败 = `Err`，不再返回 false）；`format_http_response` 的 `PipelineValidate` 2xx 分支：`Ok(invalid)` → 既有 exit 1/0 行为不变；`Err(message)` → `format_error_output("INVALID_RESPONSE", message, json_mode, 1)`。两函数 + 私有 `format_success_payload` 定稿于同包新文件 `cmd/main/http_response_policy.mbt`（REFACTOR；`.mbti` 仅 `pipeline_report_is_invalid` 签名变更）。`decode_validation_report` 留在 cli.mbt（同包可达）。
- **T2 C1 测试**：更新 `cli_wbtest.mbt:612/617/813` 三处旧断言；新增「不可解码 2xx 校验响应 → 显式 INVALID_RESPONSE」用例（human：stdout 空、stderr `opforge: ` 前缀、exit 1；json：stdout 为 `{"ok":false,"error":{"code":"INVALID_RESPONSE",...}}`、exit 1），以及 `pipeline_report_is_invalid` 三态（invalid/valid/Err）直测。
- **T3 C1 台账**：新增 `docs/quality/silent-fallback-ledger.md`——逐站点判决表（显式错误 / 本期收口 / 显式接受+理由+钉死测试），结论「降级点台账清零（语义性）或显式接受（显示层/日志层）」。
- **T4 A2 夹具**：新增 `runtime/io_failure_wbtest.mbt`（8 用例），强制 IO/进程失败覆盖：
  1. `acquire_data_lock`：data_dir 为普通文件 → mkdir 失败 Err(INTERNAL_ERROR, "failed to create data directory for lock")；
  2. `with_data_lock`：获取失败 → 直接 Err，action 不执行；
  3. `load_operator_store` + `mutate_operator_store`：`operators.json` 被目录占位 → read 失败 Err("failed to read operator data file")（不备份不覆盖）；
  4. `mutate_operator_store`：快照可解码但校验失败（重复 id@version）→ Err(VALIDATION_ERROR)，文件字节不变；
  5. `save_operator_store`：`operators.json.tmp` 被目录占位 → write_temp 失败 Err("failed to write temp file")，原文件字节不变；
  6. `save_operator_store`：`operators.json` 被目录占位 → replace 失败 Err("failed to replace")，临时文件被清理；
  7. 执行器：不存在的程序 → spawn 失败 → 步骤 `EXECUTION_FAILED`（消息含 "failed to start process"）；
  8. 执行器：`runs/<run_id>/logs` 被普通文件占位 → `EXECUTION_FAILED`（消息含 "failed to create data directory"）。
  - 试做后剔除并显式接受的两项（见 verification.md 与台账 #43/#44）：`OPFORGE_ALLOWED_PROGRAMS` 注入（进程级全局变量，moon test 同包并发执行会污染其它测试 → 3 例假红）；`.opforge.lock` 为目录（Windows 下 `@fs.open` 对目录成功 → 得到 Timeout 而非 open 失败）。
- **T5 收口文档**：版本三处 0.3.2；`CHANGELOG.md` [0.3.2]；`roadmap-0.3.md` Sprint 17 行补链接并标注完成；`sprints-0.3/sprint-0.3.2.md`；`docs/quality/sprint-0.3.2.md`；`specs/017-…/verification.md`；`docs/quality/silent-fallback-ledger.md`。

## 4. 不在范围（Out of Scope）

- CLI 显示层 `format_*_body` 的 `None => body` 回退（既有契约，钉死测试，台账显式接受；改它会破坏人类可读输出对未知字段/新响应的容忍度）。
- `console/model.mbt`、`backend/log.mbt` 的解码回退（显示/日志层，接受）。
- `runtime/run_store.mbt list_run_records` 跳过损坏记录（既有契约 + 既有测试，接受）。
- `runtime/executor.mbt` 中需要平台特定条件才能触发的分支（如 WaitFailed 无退出码），若本机手段无法稳定制造则在 verification 中逐条标注「不可达/接受」。
- 持久化格式 / SCHEMA_VERSION；HTTP API 契约（非 validate 路径）零变更；新增依赖。

## 5. 验收标准（AC，可证伪）

- AC1（C1 语义）：`pipeline_report_is_invalid("not-json-body")` 为 `Err(_)`；`format_http_response(PipelineValidate("p.json"), 200, "not-json-body", false)` → `exit_code=1`、`stdout=""`、`stderr` 以 `opforge: ` 开头；json_mode=true → `exit_code=1`、stdout 可 `@json.parse` 且 `error.code == "INVALID_RESPONSE"`。旧行为（exit 0 + 静默）由新用例证伪（RED 证据：改动前编译/断言失败）。
- AC2（C1 无回归）：可解码 valid → exit 0；可解码 invalid → exit 1；非 2xx 路径与原 `format_http_response` 测试全绿。
- AC3（A2）：新增夹具全部绿；`runtime/data_lock.mbt` :34/:47/:100、`runtime/operator_rmw.mbt` :44/:55、`runtime/operator_store.mbt` read/write_temp/replace 失败分支、`runtime/executor.mbt` :196/:240/:245 在 `moon coverage analyze` 中由未覆盖转为覆盖（以 `.csiv/s17-cov-after.txt` 对比 `.csiv/s17-uncovered.txt` 为证）。
- AC4（覆盖不降）：业务覆盖 ≥ 82.47%（S16 终值 4089/4958），全仓覆盖不降；四目标测试：native ≥ 318 + 新增数、wasm/wasm-gc ≥ 98、js ≥ 100；`moon check --deny-warn --target all` exit 0；复杂度违规 0；cΔ self-test PASS / WORKTREE ≥ 80% / 真实区间 v0.2.4..v0.2.5 无漂移；e2e exit 0。
- AC5（台账）：`docs/quality/silent-fallback-ledger.md` 覆盖 31 处解码站点，逐项判决；语义性静默降级计数 = 0；显示层/日志层接受项均附钉死测试或理由。
- AC6（发布与文档）：版本 0.3.2 三处；`.mbti` diff 仅 `pipeline_report_is_invalid` 签名变更 + 版本常量；CHANGELOG [0.3.2] 显式声明契约变更；定向变异（`cmd/main/http_response_policy.mbt`）得分为 100% 或存活项逐条给出等价/接受说明并入台账；commit + tag v0.3.2 + 外发 + `moon publish` 200 OK；复盘/自迭代/state 收口。

## 6. 风险与回退

- **契约变更**：`pipeline_report_is_invalid` 返回类型变更只影响 `cmd/main` 包内调用与测试（grep 确认无跨包引用）；CHANGELOG 显式列「Changed（契约）」；回退 = 还原 cli.mbt/http_response_policy.mbt + 测试。
- **Windows 文件系统占位语义差异**：以目录占位文件、文件占位目录的失败码/文案依平台而异（断言只查消息关键字，不查 OS 错误码文本）；若某占位手段在 Windows 上不失败（例如 rename 覆盖目录），该用例删除并在 verification 记录「不可达」。
- **环境变量夹具（已撤销）**：`OPFORGE_ALLOWED_PROGRAMS` 为进程级全局变量，moon test 同包并发执行，defer 还原仍无法避免窗口期污染（实测 3 例假红）→ 不采用；执行器 allowlist 拒绝分支保留 process_worker 单元测试覆盖，executor 调用点记为显式接受。
- **污染风险**：所有 IO 失败夹具在 `@fs.tmpdir` 临时目录内制造，不触碰仓库/用户数据目录。
- 回退：还原 `cmd/main` 两文件与 `cli_wbtest.mbt` 三处断言即回 0.3.1 行为；A2 夹具为纯新增文件，删除即回退。