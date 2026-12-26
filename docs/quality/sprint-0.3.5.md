# Sprint 20（v0.3.5）质量报告：远程 Worker 协议骨架

- 日期：2026-12-26
- 档位：M（跨包 shared/runtime/backend 新增协议骨架与持久化队列；仅 additive；可回滚；无既有执行语义变更）
- 基线：v0.3.4（`e3b8a92`，tag `v0.3.4`，origin/main=`e3b8a92`）
- 证据：`.csiv/s20-final-out.txt`、`.csiv/s20-f-*.txt`、`.csiv/s20-cov-after.txt`、`.csiv/s20-f-cov-summary.txt`、`.csiv/s20-f-complexity.txt`、`.csiv/s20-mbti-diff.txt`、`.csiv/s20-mut-list.txt`、`.csiv/s20-mutation1.txt`、`.csiv/s20-e2e-final2.txt`、`.csiv/复盘报告.md`、`.csiv/s20-metrics-out.txt`（gitignored）

## 1. 摘要

兑现 `roadmap-0.3.md` Sprint 20（里程碑 M15 远程骨架）：在不改变既有本地执行和 `worker_id` 准入语义的前提下，新增远程任务协议模型（`shared/remote_worker.mbt`）、基于 S16 `runtime.with_data_lock` 的 `remote-tasks.json` 队列与状态机（`runtime/remote_task_store.mbt`）、六个 HTTP 端点（`backend/remote_task_api.mbt` + 路由）、仅依赖 Python 3 标准库的参考 Worker（`examples/remote_worker/loopback_worker.py`）与回环 e2e 场景。协议边界明确：鉴权、TLS、多租户、租约/重试、真实远程执行均推迟；`SCHEMA_VERSION` 保持 `1.0`，既有 HTTP/CLI/MCP/流水线 DSL/执行契约零变更，公开接口全部 additive。

**过程纠偏（5 项）**：
- 首轮全量门禁复杂度失败：`runtime/remote_task_store.mbt:43 validate_remote_task_entry complexity=17 > 15`；拆为 `validate_remote_task_fields` + `validate_remote_task_outcome` + 包装函数，复跑复杂度违规 0。
- 首轮全量门禁业务覆盖 5498/6447 = 85.28%，低于 S20 目标 85.40%；补充持久化快照不变量验证测试与 backend 非法体/损坏文件断言，最终 5537/6452 = 85.82%，超过目标。
- e2e 回环场景前三轮暴露 3 个真实实现/断言缺陷（台账三条 resolved 并已关闭）：注册 descriptor Int64 写成数字导致 400；空体 POST 未显式 `Content-Type` 导致心跳 415；e2e 对 None 可选字段直接下标访问触发 KeyError。分别修正为字符串 `"0"`、始终显式 `Content-Type: application/json`、使用 `.get(...)` 并写入协议文档；回环场景最终通过。
- 最终代码复跑 e2e 时在既有 `operator generation MVP (0.3.3)` 场景失败：`generated operator gen.case missing after concurrent batch`。根因是既有读侧内存快照边界（`docs/persistence.md` §2.3 已声明：进程内快照仅在下一次 RMW 重读，跨进程读新鲜度不保证）；脚本原先从参与并发批处理的 BASE2 列算子，结果依赖两个 batch 的完成顺序。修复为并发批处理后启动 fresh reader backend 从磁盘加载持久化快照再经 HTTP 校验 5 个生成算子；e2e exit 0（台账 `ISS-issuesjsonl-b53f3195`，closed）。
- 计划文档中关于可选字段序列化的早期假设（输出 `null`）与实现/协议不一致；已在 `plan.md` 修正为 None 字段从 JSON 省略（与 `docs/protocol.md` 既有约定一致）。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.3.4） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **396/396**；wasm 142/142；wasm-gc 142/142；js 144/144（均 100%） | native 380；wasm 138；wasm-gc 138；js 140 | 100% | 达标（+16：shared +4、runtime +9、backend +3） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 5537/6452 = **85.82%** | 5175/6060 = 85.40% | ≥80% 且达 S20 目标 ≥85.40% | 达标（**+0.42pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 6262/7177 | 5891/6776 | 参考 | 覆盖行 +371 | `moon coverage report -f summary` |
| 复杂度 | 60 文件/808 函数，max=15（runtime/executor.mbt:204），违规 0 | 57/767，max=15，违规 0 | max≤15 | 达标（拆分后 0 违规） | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **91.77%**（301/328；changed_files=6）PASS | 96.43%（189/196；5） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 见 §3 | 见 §3 | 100% 或存活逐条说明 | 3/3 = 100%（小样本） | `moon run tools/quality --target native -- mutation --max-mutants 100 --min-score 100 shared/remote_worker.mbt` |
| e2e | exit 0（含新场景「remote worker loopback (0.3.5)」） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁 ~10–12 分钟（native 覆盖 ~5 分钟）；e2e ~3 分钟；complexity 秒级；变异 3 候选 ~11 分钟（含基线） | 同量级 | 本地 fast ≤2 分钟 | 可接受（全量收口电池） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。本期新增可执行行集中在 `shared/remote_worker.mbt`（8/8）、`runtime/remote_task_store.mbt`（242/267）、`backend/remote_task_api.mbt`（97/101），以及 `backend/router.mbt`、`backend/app.mbt`、`shared/version.mbt`。cΔ WORKTREE 明细：`shared/remote_worker.mbt` 8/8、`runtime/remote_task_store.mbt` 198/220、`backend/remote_task_api.mbt` 73/77、`backend/router.mbt` 21/22、`backend/app.mbt` 1/1、`shared/version.mbt` ok。

## 3. 定向变异（本期核心）

标的：`shared/remote_worker.mbt`（新增协议模型文件；候选共 3 个，全部选中，无需抽样）。

| 轮次 | 采样 | 得分 | 存活 | 处置 |
| --- | --- | --- | --- | --- |
| 第一轮（工具，全量 native） | **3 / 3**（`--max-mutants 100 --min-score 100`） | **3/3 = 100%**（0 错误） | 0 | 无需补测；证据 `.csiv/s20-mutation1.txt`：`total_found=3 selected=3 killed=3 survived=0 errors=0 score=100%` |

- 候选与结果（`.csiv/s20-mut-list.txt` / `.csiv/s20-mutation1.txt`）：`:27 true -> false`、`:28 false -> true`、`:79 0 -> 1` 均 KILLED。
- 小样本声明：本文件仅 3 个可变异候选（<5），按 CSIV 定律 3 口径 MS 只作趋势、不当作充分性证明；但覆盖了该文件全部候选且无存活。运行后核对 `shared/remote_worker.mbt` 无 `mutated` 残留；随后最终门禁复跑通过。
- 抽样边界（沿用台账 #49 同类）：变异工具每个变异体运行一次完整 native 测试；本轮因候选仅 3 个可全量执行。`runtime/remote_task_store.mbt`、`backend/remote_task_api.mbt` 未跑变异（候选量更大），其分支覆盖由 wbtest + e2e 与 diffcov 91.77% 约束，作为已知边界保留。

## 4. 变更清单

- `shared/remote_worker.mbt`（新）：`RemoteTaskStatus` + `is_terminal`、`RemoteTask`、`RemoteTaskSnapshot`、`RemoteTaskRequest`、`RemoteTaskCompletion`、`RemoteTaskFailure` 及构造器/JSON 往返
- `shared/remote_worker_test.mbt`（新，4 用例）
- `runtime/remote_task_store.mbt`（新）：`remote_task_file_path`、`load_remote_tasks`、`save_remote_tasks`、`create_remote_task`、`list_remote_tasks`、`get_remote_task`、`claim_remote_task`、`complete_remote_task`、`fail_remote_task` 及校验/锁内 RMW helper
- `runtime/remote_task_store_wbtest.mbt`（新，9 用例）
- `backend/router.mbt`：新增 `Route::CreateRemoteTask` / `ListRemoteTasks` / `GetRemoteTask` / `ClaimWorkerTask` / `CompleteRemoteTask` / `FailRemoteTask`、claim 子路由与 `is_known_path` / `resolve_route` 分派
- `backend/remote_task_api.mbt`（新）：JSON 解码与六个端点 handler；`backend/app.mbt` 接入 `handle_api_route`
- `backend/remote_task_api_wbtest.mbt`（新，3 个 async 用例）
- `examples/remote_worker/loopback_worker.py`（新）：注册/心跳/领取/`echo` 完成/未知 `kind` 失败 + JSON 摘要
- `scripts/e2e.sh`：新增「remote worker loopback (0.3.5)」场景
- 文档：`docs/remote-worker-protocol.md`（新）、`docs/api.md` §8、`docs/workers.md` §9、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`、`roadmap-0.3.md`、`CHANGELOG.md` [0.3.5]、`sprints-0.3/sprint-0.3.5.md`、`specs/020/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` → `0.3.5`；`.mbti` additive（见 verification.md）

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| 参考 Worker 注册 descriptor 将 Int64 时间戳写成 JSON 数字，后端 400 拒绝（`ISS-issuesjsonl-5a6bd637`） | 改为字符串 `"0"`；协议文档 §3 明确 Int64 字符串编码；e2e 回环注册钉住 | closed（resolved） |
| 参考 Worker 空体 POST 未显式 `Content-Type`，urllib 默认表单类型触发 415（`ISS-issuesjsonl-a09d4351`） | `request_json` 始终显式 `Content-Type: application/json`；e2e 心跳成功钉住 | closed（resolved） |
| e2e 断言 `task["error"] is None` 触发 KeyError：None 可选字段按协议从 JSON 省略（`ISS-issuesjsonl-e3764343`） | 改为 `task.get(...)`；协议文档 §3 记录省略约定；e2e exit 0 钉住 | closed（resolved） |
| 最终 e2e 复跑在既有 operator generation MVP 场景失败：`generated operator gen.case missing after concurrent batch`（`ISS-issuesjsonl-b53f3195`） | 既有读侧内存快照边界 + 脚本从 BASE2 读导致依赖 batch 完成顺序；改为并发批处理后启动 fresh reader backend 从磁盘加载快照并经 HTTP 校验 5 个生成算子；e2e exit 0 | closed（resolved） |
| 首轮复杂度 17>15（未单列台账，归入门禁过程纠偏） | 拆分 `validate_remote_task_entry`；复杂度违规 0 | 已修复 |
| 首轮覆盖率 85.28% 低于 S20 目标 85.40%（未单列台账） | 补持久化快照不变量与 backend 非法体/损坏文件断言；最终 85.82% | 已修复 |

## 6. CSIV 硬门与复盘

- 活动根 SKILL.md 版本 **1.36.0**；`sync_publish.py --mode auto` 返回 `up-to-date-unverified`（版本号相等但无本机内容回执，不宣称已上线）；`doctor.sh` **DOCTOR PASS**。
- `成熟度.py`：**M1**（L1 缺准出判据文件、L2 缺 `.csiv/metrics.json`、L3 state 无 `gate_mode`、L4 有）；沿用既有 qsys/门禁电池口径，未跨级阻断。
- `度量.py --input .csiv/s20-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：退出 3，`status=insufficient-data`，`H=null`，`missing=["e","tau","tfb","f"]`；实测 `p=1.0`、`c=0.9177`，`d=2.67`（窗口 0 天 `comparable=false`）；`e` 因台账 55 条均无 `found_phase` 不可测，`tau` 缺 `closed_at`，`tfb` 无 CI 采集。因 H 不可测，脚本未写入 `.csiv/metrics.json`（不编造、不以 0 顶替）。`loopValue.rate=0.8333`（closed=36，asseted=30）。
- `事后复盘.py`（`.csiv/retro-s20-out.txt`，exit 0）：台账 55 条 — 未关 19（0 blocker / 0 major / 14 minor / 5 nit），已关闭 36（0 blocker / 4 major / 24 minor / 8 nit）；`blocking=false`。本轮 4 条 resolved 经 `关闭问题.py --resolution` 关闭并同步 `issues.json`（3 条回环 e2e + 1 条既有 e2e 读快照竞态）。
- `自我迭代.py`（`.csiv/selfiter-s20-out.txt`，exit 0）：9 提案，**未 `--apply`**，留待用户决定。

## 7. 结论

AC1–AC7 全部通过：协议模型/状态机/持久化/准入/HTTP 端点/回环参考实现/文档与版本均落地；全门禁绿且相对 0.3.4 基线不降（native +16、业务覆盖 +0.42pp 并跨越 S20 目标、复杂度违规 0、cΔ WORKTREE 91.77%、真实区间无漂移、e2e exit 0、定向变异 3/3）。鉴权/TLS/租约/重试/真实远程执行明确推迟并登记于 `docs/known-issues.md` 与协议文档 §8。RELEASE 结果见 `specs/020/verification.md`。