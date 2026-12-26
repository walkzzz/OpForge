# Sprint 20 (v0.3.5) 独立验证记录

- 日期：2026-12-26
- 环境：Windows + Git Bash；moon 工具链；Python 3（参考 Worker 与 e2e）
- 基线：origin/main = `e3b8a92`（v0.3.4 tag `v0.3.4`，origin/main=`e3b8a92`）
- 最终门禁电池：`.csiv/s20-final-out.txt`；分项 `.csiv/s20-f-*.txt`；覆盖率 `.csiv/s20-cov-after.txt` / `.csiv/s20-f-cov-summary.txt`；`.mbti` diff `.csiv/s20-mbti-diff.txt`；e2e `.csiv/s20-e2e-final2.txt`；定向变异 `.csiv/s20-mutation1.txt`；复盘 `.csiv/retro-s20-out.txt`；度量 `.csiv/s20-metrics-out.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 协议类型 | ✅ | `shared/remote_worker_test.mbt`：`remote task types roundtrip and default fields`（Pending/attempts=0/result=None/error=None、PascalCase JSON 往返）；`remote task snapshot preserves schema and order`；`remote task request and reports decode with defaults`（请求/完成/失败可选字段）；`remote task rejects invalid status and missing required fields`（非法枚举/缺字段拒绝） |
| AC2 状态机与持久化 | ✅ | `runtime/remote_task_store_wbtest.mbt`（9 用例）：`remote_task_file_path joins data dir`、`create remote task generates id and persists`、`create remote task enforces admission and validation`（未知/离线/重复 id/非法字段）、`claim remote task lifecycle and errors`（最早 Pending、attempts=1、无待领取）、`complete and fail remote task state machine`（仅 Running 且 worker 匹配；非法转换 409）、`remote task store recovers corrupt file`（`.corrupt` + 结构化错误、缺失文件为空）、`remote task store rejects duplicate persisted ids`、`concurrent claim yields single winner`（并发领取恰一成功）、`remote task store validates persisted snapshot invariants`（schema/字段/状态不变量、语法合法但结构非法 JSON）。全部 RMW 经 `with_data_lock`，原子 `.tmp+rename` |
| AC3 准入复用 | ✅ | `create_remote_task` 与 `claim_remote_task` 在锁内只读 `admit_worker`；`create remote task enforces admission and validation`、`claim remote task lifecycle and errors` 断言未知 404 / 离线 409；`backend/remote_task_api_wbtest.mbt` 与 e2e 断言 HTTP 404 未知 Worker |
| AC4 HTTP 端点 | ✅ | `backend/remote_task_api_wbtest.mbt`：`remote task API loopback lifecycle`（投递 201、列表/查询、claim、complete、fail、重复投递/重复完成 409）、`remote task API rejects invalid requests and transitions`（无效 JSON/字段 400、未知 worker 404、离线 409、错状态 409、无任务 404、损坏任务文件列表 500）、`remote task API method and path boundaries`（405/404，既有 worker API 不回归）；backend 全包 62/62 通过 |
| AC5 回环参考实现 | ✅ | `examples/remote_worker/loopback_worker.py --server <base> --worker-id <id> --once`；`scripts/e2e.sh` 场景「remote worker loopback (0.3.5)」输出：`loopback idle registered: 201`、`remote task dispatched: loopback-echo-1`、`loopback echo ok: loopback-echo-1 hello loopback`、`unsupported task dispatched`、`loopback unsupported kind failed cleanly: unsupported task kind: unsupported.kind`、`loopback queue drained`、`e2e completed successfully`；最终 e2e exit 0（`.csiv/s20-e2e-final2.txt`） |
| AC6 文档与版本 | ✅ | `docs/remote-worker-protocol.md` 新（时序/字段/端点/状态机/错误码/回环步骤/安全边界与鉴权推迟）；`docs/api.md` §8、`docs/workers.md` §9、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md` [0.3.5]、`roadmap-0.3.md`；版本三处 `0.3.5`（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）；`.mbti` diff 全部 additive（见 §公开接口 diff） |
| AC7 质量门禁 | ✅ | 见 §AC7 门禁明细：native 396/396（基线 380 且新增全绿）、wasm/wasm-gc 142/142、js 144/144；业务覆盖 5537/6452 = 85.82% ≥ 85.40%；复杂度违规 0；cΔ self-test/WORKTREE/真实区间 PASS；e2e exit 0；定向变异 `shared/remote_worker.mbt` 3/3 KILLED，0 存活。 |
| AC8 版本与发布（收口附加） | ✅ | 版本 0.3.5 三处一致；`health_test` 断言版本 0.3.5；CHANGELOG/roadmap/known-issues/README 同步；RELEASE 结果见 §RELEASE 结果 |

## 实际 Test List 与任务勾选

| 编号 | 测试意图 | 层级 | 实际用例 |
| --- | --- | --- | --- |
| T-01 | 协议类型默认值与 JSON 往返稳定（PascalCase 状态） | shared | `remote task types roundtrip and default fields` |
| T-02 | 快照构造器填充 `schema_version` 且保留任务顺序 | shared | `remote task snapshot preserves schema and order`；`remote task request and reports decode with defaults`；`remote task rejects invalid status and missing required fields` |
| T-03 | 创建任务：缺省 id 生成、payload 默认空、时间戳/状态 Pending | runtime | `remote_task_file_path joins data dir`；`create remote task generates id and persists` |
| T-04 | 创建任务：未知/离线 worker 被准入拒绝，非法字段 400，重复 id 409 | runtime | `create remote task enforces admission and validation`；`remote task store rejects duplicate persisted ids` |
| T-05 | 领取任务：仅最早 Pending 被领取、attempts=1、无任务/未知/离线错误 | runtime | `claim remote task lifecycle and errors` |
| T-06 | 完成/失败：仅 Running 且匹配 worker，非法转换 409 | runtime | `complete and fail remote task state machine` |
| T-07 | 损坏快照备份 `.corrupt` 并返回 INTERNAL_ERROR；缺失文件为空；状态不变量校验 | runtime | `remote task store recovers corrupt file`；`remote task store validates persisted snapshot invariants` |
| T-08 | 并发领取同一 Pending 仅一个成功 | runtime | `concurrent claim yields single winner` |
| T-09 | HTTP 全生命周期：投递 201、列表/查询、领取、完成、失败 | backend | `remote task API loopback lifecycle` |
| T-10 | HTTP 错误：无效 JSON/字段 400、未知 worker 404/离线 409、重复 409、错状态 409、无任务 404、损坏文件 500 | backend | `remote task API rejects invalid requests and transitions` |
| T-11 | HTTP 方法与未知路径：405/404，既有 worker API 不回归 | backend | `remote task API method and path boundaries` |
| T-12 | 参考 worker 回环：注册→心跳→领取 echo→完成，退出码 0 | e2e | `scripts/e2e.sh` 场景 `remote worker loopback (0.3.5)` |
| T-13 | 参考 worker 未知 kind 回报 Failed | e2e | 同上场景（`loopback unsupported kind failed cleanly`） |
| T-14 | 版本 0.3.5 健康检查与三处版本一致 | shared/build | `shared/health_test.mbt` 更新；`shared/health_test` 通过 |

## 受控纠偏（未改目标/未删测试）

1. **复杂度违规**：首轮全量门禁 `runtime/remote_task_store.mbt:43 validate_remote_task_entry complexity=17 > 15`；等价拆分为 `validate_remote_task_fields` + `validate_remote_task_outcome` + `validate_remote_task_entry` 包装，复跑 `Summary: files=60 functions=808 max=15 ... violations=0`。
2. **覆盖率未达 S20 目标**：首轮业务覆盖 5498/6447 = 85.28%（高于 floor 80% 但低于 S20 目标 85.40%）；补充持久化快照不变量测试与 backend 非法体/损坏文件分支断言（runtime 9 用例、backend 断言加强），最终 5537/6452 = 85.82% PASS。
3. **e2e 回环三轮缺陷**：见质量报告 §5 台账（descriptor Int64 数字 → 字符串 `"0"`；空体 POST Content-Type → 始终显式 application/json；None 可选字段 KeyError → `.get(...)` + 协议文档说明）。回环场景通过。
4. **既有 e2e 读侧内存快照竞态**：最终代码复跑 e2e 两次在既有 `operator generation MVP (0.3.3)` 失败（`generated operator gen.case missing after concurrent batch`）。这是 `docs/persistence.md` §2.3 已声明的读侧边界（进程内快照仅在下一次 RMW 重读）；脚本从参与并发 batch 的 BASE2 读取导致结果依赖两个 batch 完成顺序。修复为并发批处理后启动 fresh reader backend 从磁盘加载持久化快照再经 HTTP list 校验 5 个生成算子；e2e exit 0（台账 `ISS-issuesjsonl-b53f3195`，closed）。
5. **计划文档可选字段假设**：`plan.md` 早期写 ToJson 输出 `null`，与既有协议及实现（None 省略）不一致；已受控修正为省略约定。

## AC7 门禁明细（最终电池 `.csiv/s20-final-out.txt`）

- `moon info` exit 0；`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0
- native **396/396**（基线 380，新增 16：shared +4、runtime +9、backend +3）
- wasm **142/142**（基线 138，+4）；wasm-gc **142/142**（基线 138，+4）；js **144/144**（基线 140，+4）
- 业务覆盖 **5537/6452 = 85.82%**（floor 80%）；全仓 **6262/7177**；`COVERAGE GATE: PASS`
- 复杂度：**60 文件 / 808 函数 max=15 (runtime/executor.mbt:204) threshold=15 violations=0**
- cΔ self-test exit 0；WORKTREE **91.77%**（301/328；changed_files=6：backend/app 1/1、backend/remote_task_api 73/77、backend/router 21/22、runtime/remote_task_store 198/220、shared/remote_worker 8/8、shared/version ok）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）PASS（无漂移）
- e2e exit 0（最终重跑 `.csiv/s20-e2e-final2.txt`，含新回环场景且 `e2e completed successfully`；修复既有 operator generation 场景读快照竞态后）
- 定向变异见 §定向变异

## 定向变异（`shared/remote_worker.mbt`）

命令：`moon run tools/quality --target native -- mutation --max-mutants 100 --min-score 100 shared/remote_worker.mbt`；证据 `.csiv/s20-mut-list.txt`（3 候选）、`.csiv/s20-mutation1.txt`（`total_found=3 selected=3 killed=3 survived=0 errors=0 score=100%`）。

| 轮次 | 结果 | 证据 |
| --- | --- | --- |
| 第一轮（全量 3/3） | **3/3 KILLED，0 SURVIVED，0 ERROR，score 100%** | `:27 true -> false`、`:28 false -> true`、`:79 0 -> 1` 均 KILLED |

- 小样本边界：候选数 3 < 5，按 CSIV 定律 3；覆盖该文件全部候选且无存活，但不作为整体充分性证明。未对 `runtime/remote_task_store.mbt` / `backend/remote_task_api.mbt` 运行变异（成本高），由 wbtest/e2e/diffcov 约束。运行后 `shared/remote_worker.mbt` 无 `mutated` 残留，最终门禁复跑通过。

## 公开接口 diff（`.csiv/s20-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION` `"0.3.4" -> "0.3.5"`；新增 `RemoteTaskStatus{Pending, Running, Succeeded, Failed}`（`is_terminal`）、`RemoteTask{schema_version, id, worker_id, kind, payload, status, attempts, created_at, updated_at, result, error}`（`new`）、`RemoteTaskSnapshot`（`new`）、`RemoteTaskRequest`（`new`）、`RemoteTaskCompletion`（`new`）、`RemoteTaskFailure`（`new`），均派生 `Eq/Debug/FromJson/ToJson`
- `runtime`：新增 `remote_task_file_path`、`load_remote_tasks`、`save_remote_tasks`、`create_remote_task`、`list_remote_tasks`、`get_remote_task`、`claim_remote_task`、`complete_remote_task`、`fail_remote_task`
- `backend`：`Route` 新增 `CreateRemoteTask`、`ListRemoteTasks`、`GetRemoteTask(String)`、`ClaimWorkerTask(String)`、`CompleteRemoteTask(String)`、`FailRemoteTask(String)`
- 其余 `.mbti` 无变化；既有公开签名零破坏

## CSIV 硬门、度量与复盘

- 活动根 SKILL.md 版本 **1.36.0**；`sync_publish.py --mode auto --project-root D:/forMoonbit365/OpForge` 返回 `up-to-date-unverified`（版本号相等但本机无内容回执，不宣称已上线）；`doctor.sh` **DOCTOR PASS**。
- `成熟度.py`：**M1**（L1 缺准出判据文件、L2 缺 `.csiv/metrics.json`、L3 state 无 `gate_mode`、L4 有）；沿用既有 qsys/门禁电池口径，未跨级阻断。
- `度量.py`（`.csiv/s20-metrics-out.txt`，exit 3）：`status=insufficient-data`，`H=null`，`values.p=1.0`、`values.c=0.9177`、`values.d=2.67`（窗口 0 天 `comparable=false`），`missing=["e","tau","tfb","f"]`；`e` 因 55 条台账 `found_phase` 均为空不可测，`tau` 缺 `closed_at`，`tfb` 无 `.csiv/采集-tfb.json`。因 H 不可测未写入 `.csiv/metrics.json`；`loopValue.rate=0.8333`（closed=36，asseted=30）。
- `事后复盘.py`（`.csiv/retro-s20-out.txt`，exit 0）：台账 55 条 — 未关 19（0 blocker / 0 major / 14 minor / 5 nit），已关闭 36（0 blocker / 4 major / 24 minor / 8 nit）；`blocking=false`。
- `关闭问题.py`（`.csiv/s20-close.txt` / `.csiv/s20-close2.txt`）：关闭本轮 4 条 resolved（回环 e2e 3 条：`ISS-issuesjsonl-5a6bd637`、`ISS-issuesjsonl-a09d4351`、`ISS-issuesjsonl-e3764343`；既有 e2e 读快照竞态 1 条：`ISS-issuesjsonl-b53f3195`），同步 `issues.json`。
- `自我迭代.py`（`.csiv/selfiter-s20-out.txt`，exit 0）：9 提案，未 `--apply`。

## RELEASE 结果

- 主提交 `1c8fe14b43a0b819ca806dcacd32e4f0b0c6b155`（30 文件，+3206/-19，parent `e3b8a92`，tree `3bcfb03b8208a19429a2f7b817406d62f5baee66`）；tag `v0.3.5` 指向该提交（`.csiv/s20-commit-out.txt`、`.csiv/s20-commit-console.txt`）。
- 外发（Git Data API，`.csiv/s20-push-out.txt`）：remote main `e3b8a92` == local parent；30 blobs 上传；tree / commit SHA 逐字节一致（`match: True`）；`main -> 1c8fe14`；`tag v0.3.5 created -> 1c8fe14`；本地 `origin/main` 同步至 `1c8fe14`。首次尝试在 blob 上传时触发 60s 读超时（网络可重试类），将超时调整为 180s 后重试成功（30 blobs 全部上传）。
- `moon publish`（`.csiv/s20-publish-out.txt`，exit 0）：`Check passed` → 打包 `walkzzz-opforge-0.3.5.zip` 校验 → 解包 `moon check` 通过，`Server status: 200 OK`（版本 0.3.5）。
- 补提交（发布后文档回写）：见 `.csiv/s20-followup-out.txt` 与最终 `origin/main`。

## 结论

AC1–AC7 全部通过；AC8 文档/版本与发布通过。最终门禁电池全绿且相对 0.3.4 基线不降：native 396/396、wasm 142/142、wasm-gc 142/142、js 144/144；业务覆盖 5537/6452=85.82%；复杂度违规 0；cΔ WORKTREE 91.77%（301/328）、真实区间 93.64%（103/110）无漂移；e2e exit 0；定向变异 3/3（小样本声明）。鉴权/TLS/租约/重试/真实远程执行明确推迟并登记。RELEASE：commit `1c8fe14` + tag `v0.3.5` + Git Data API 外发 + `moon publish` 0.3.5 `Server status: 200 OK`。