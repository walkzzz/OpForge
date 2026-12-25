# Sprint 17 (v0.3.2) 独立验证记录

- 日期：2026-12-25
- 环境：Windows + Git Bash；moon 工具链；证据文件 `.csiv/s17-*.txt`（gitignored）
- 基线：origin/main = fc337f6（v0.3.1 发布 + tasks 补提交）
- 最终电池：`.csiv/s17-final-out.txt`；分项 `.csiv/s17-f-*.txt`；覆盖率对比 `.csiv/s17-uncovered.txt`（S16 终值）与 `.csiv/s17-cov-after.txt`（S17 终值）

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 C1 语义（静默 → 显式） | ✅ | RED：`cli_wbtest.mbt` 先改为 `Result` 断言，旧实现编译失败（`s17-red-out.txt`：`Constr Type Mismatch(constructor Err) has type Result[_/0,_/1] wanted Bool`）。GREEN：`pipeline_report_is_invalid("not-json-body")` → `Err(_)`；`format_http_response(PipelineValidate("p.json"), 200, "not-json-body", false)` → `exit_code=1`、`stdout=""`、`stderr` 以 `opforge: ` 开头且含 `does not decode`；`json_mode=true` → `exit_code=1`、`stdout` 为 `{"ok":false,"error":{"code":"INVALID_RESPONSE","message":…}}`（`validate response that does not decode is an explicit INVALID_RESPONSE`，`s17-green-out.txt` 33/33） |
| AC2 C1 无回归 | ✅ | 可解码 valid → exit 0 / stdout `pipeline valid`；可解码 invalid → exit 1 / 含 `pipeline invalid`；非 2xx（404 human、500 json、400）与 3xx（300 → exit 1）边界均按原契约；`http response formatting covers success and error paths` 等既有测试全绿 |
| AC3 A2 夹具 | ✅ | `runtime/io_failure_wbtest.mbt` 8/8 绿（`runtime` 包 116/116，`s17-a2-out2.txt`）。未覆盖行 **468 → 450（-18）**（`s17-cov-diff.py` 对比 `s17-uncovered.txt` / `s17-cov-after.txt`）：`runtime/data_lock.mbt` 3→1（:34 mkdir 失败、:100 with_data_lock 获取失败 Err 传播 转覆盖）；`runtime/operator_rmw.mbt` 4→2（:44 read 失败、:55 校验失败 转覆盖）；`runtime/operator_store.mbt` 22→15（:271/:276 read 失败、:311 ensure_data_dir 失败、:320 write_temp 失败、:329 replace 失败、:360/:364/:368 保存失败路径 转覆盖）；`runtime/executor.mbt` 61→57（:196 spawn 失败、:245 logs 目录创建失败、:291 WaitFailed 转覆盖，另 :132 连带）；`runtime/run_store.mbt` 31→29（执行器夹具连带）；`cmd/main/cli.mbt` 67→66（两函数迁出后行重排）。`runtime/parallel_executor.mbt` 在两次电池间 21↔18 波动（异步调度计时相关行，非本期目标），不计入收益 |
| AC4 门禁不降 | ✅ | `.csiv/s17-final-out2.txt`（变异后终值电池；首轮 `.csiv/s17-final-out.txt` 同结论）：`moon check --deny-warn --target all` exit 0；native **327/327**（+9）、wasm **98/98**、wasm-gc **98/98**、js **100/100**；业务覆盖 **4095/4939=82.91%** PASS（floor 80；基线 82.47% = 4089/4958，**+0.44pp**）；全仓 **5077/5921**（基线 5048/5917，覆盖行 +29）；复杂度 **54 文件/700 函数 max=15**（runtime/executor.mbt:204）违规 **0**；cΔ self-test PASS、WORKTREE **100.00%（17/17，changed_files=2）** PASS（`cmd/main/http_response_policy.mbt` 17/17 + `shared/version.mbt`）、真实区间 v0.2.4..v0.2.5 **93.64%（103/110）** PASS；e2e exit 0（`.csiv/s17-f-e2e.txt`，产品代码自该轮后未变） |
| AC5 C1 台账 | ✅ | `docs/quality/silent-fallback-ledger.md`：产品代码 31 处 `@json.parse`/`@json.from_json` 站点逐项判决（16 显式错误 / 1 本期收口 / 13 显示层显式接受 / 1 日志层显式接受），**语义性静默降级 = 0**；显示层接受项均附钉死测试（`cli format helpers fall back to raw body…` 等） |
| AC6 版本/文档/变异/发布 | ✅ | 版本 0.3.2 三处 + `.mbti` diff 仅 `pipeline_report_is_invalid` 签名与版本常量（`s17-mbti-diff.txt`）；CHANGELOG [0.3.2] 显式声明契约变更；commit `d3a2d2f`、tag `v0.3.2`、Git Data API 外发（tree `b37c076` / commit SHA 逐字节一致，`s17-push-out.txt`）、`moon publish` 0.3.2 `Server status: 200 OK`（`s17-publish-out.txt`）；复盘 45 条（0 blocker / 3 major 历史已解决 / 29 minor / 13 nit，`复盘报告.md`）、自迭代 7 提案未 apply、`state.json` 定稿 S17 DONE/G5_pass/converged |

## 定向变异（`cmd/main/http_response_policy.mbt`）

命令：`moon run tools/quality --target native -- mutation --max-mutants 16 --min-score 100 cmd/main/http_response_policy.mbt`；证据 `.csiv/s17-mutation1.txt`。

| 轮次 | 结果 | 证据 |
| --- | --- | --- |
| 第一轮 | **16/16 = 100%**（0 存活，0 错误） | `.csiv/s17-mutation1.txt`：`:13` Err 消息字符串；`:27/:29` 成功分支 stderr `""`；`:44` 状态边界 `>=/<`、`200→201`、`&&→||`、`<→>=`、`300→301`；`:54/:56` exit code `1/0`；`:60` `INVALID_RESPONSE` 字符串与 exit code `1`；`:62` 非 validate 成功 exit `0`；`:67/:70` 错误分支 stdout/stderr `""` 与 `opforge: HTTP {status}: {message}` 模板——全部 KILLED |

- 变异前加固（先于本轮运行）：新用例补齐 `valid_out.stderr == ""`、json/human 成功 `stderr == ""`、`status=300` 边界（exit 1、stdout 空、stderr 含 `HTTP 300`）与 `server_error.stderr == ""` 断言，使 stderr/边界变异体可被观测。
- 结论：响应策略 16 个变异体全部被新增/既有断言杀死，无需第二轮。

## 显式接受（不可达/不安全注入，台账 #43/#44）

| 分支 | 尝试 | 结论 |
| --- | --- | --- |
| `runtime/data_lock.mbt:47-51`（lock open 失败） | `.opforge.lock` 建成目录 → `acquire_data_lock` 返回 `Timeout`（`try_lock` 对目录句柄失败直至超时），非 open 失败 | Windows `@fs.open(OpenOrCreate)` 对已存在目录成功；分支平台不可达，显式接受（台账 #44） |
| `runtime/executor.mbt:240`（执行器 allowlist 拒绝） | `@env.set_env_var("OPFORGE_ALLOWED_PROGRAMS","python,node")` 后运行 `git.bundle` → `PROCESS_PROGRAM_FORBIDDEN` 正确，但同包并发的 `execution_wbtest` 3 例（timeout/cancel/process worker）同时被拒绝 → 假红 | 进程级全局变量不可在并发测试中安全注入；allowlist 判定由 `execution_wbtest.mbt`「process allowlist blocks disallowed program」与 `process_worker_wbtest.mbt` 的 `validate_program_allowlist` / `resolve_program_allowlist_from` 单元测试覆盖；执行器调用点显式接受（台账 #43） |
| `runtime/operator_rmw.mbt:35`（stat 失败）、`:74`（保存失败透传） | 未找到稳定的 Windows 占位手段（`exists` 对不可 stat 路径不报错；`save_operator_store_unlocked` 失败需数据目录只读等宿主级设置） | 显式接受（保持未覆盖） |

## 硬门与台账

- CSIV 硬门（2026-12-25，`.csiv/s17-gate-out.txt`）：doctor **PASS**（exit 0）；sync_publish auto 仍 **verify-failed**（远端 1.4.18，本地/活动根 1.4.14，install 落命名空间子目录 `@user_c9c99682/...`）——第五次复发，台账 #40 open（minor，不阻断）；本轮流程依据活动根 1.4.14 SKILL.md。
- 本轮新增台账：`.csiv/issues.jsonl` #43（env allowlist 并发污染，resolved/显式接受）、#44（Windows `@fs.open` 对目录成功，resolved/显式接受）、#45（mutation 工具 first-N 无法定向大文件，resolved/以新文件定稿规避）。

## 结论

AC1–AC6 全部通过。定向变异 `cmd/main/http_response_policy.mbt` 首轮 16/16=100%（0 存活）；两次完整门禁电池（变异前 `s17-final-out.txt` / 变异后 `s17-final-out2.txt`）全绿，覆盖数字口径以终值为准（业务 4095/4939=82.91%，未覆盖 450 行）。

## RELEASE 结果

- commit `d3a2d2f6b57bd0234a95cea3d52bf26978f12e97`（18 文件，parent `fc337f6`），tree `b37c0768171aa0d995a83e6c0808b77b3e246002`；tag `v0.3.2` 指向该提交。
- 外发（Git Data API，`s17-push-out.txt`）：remote main `fc337f6` == local parent；18 blobs 上传；tree / commit SHA 逐字节一致；`main -> d3a2d2f`；`tag v0.3.2 created -> d3a2d2f`；本地 `origin/main` 同步至 `d3a2d2f`。
- `moon publish`（`s17-publish-out.txt`）：打包 zip 校验 + 解包 `moon check` 通过，`Server status: 200 OK`（版本 0.3.2）。
- 复盘（`复盘报告.md`，exit 1 属 issues>0 正常）：45 条 — 0 blocker / 3 major（S13 历史项，已解决）/ 29 minor / 13 nit；G5 偏差闭环。
- 自迭代（`selfiter-s17-out.txt`）：7 提案（PROP-001..007，与 S12–S16 同类），未 `--apply`，留待用户决定。
- `state.json` 定稿：S17 DONE / G5_pass / converged / historical_major_resolved=true。