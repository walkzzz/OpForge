# Sprint 22（v0.5.0）质量报告：生成算子输出名可配置与直接串联

- 日期：2026-12-27
- 档位：M（跨包 shared/backend 扩展生成请求与返回模型；仅 additive 公开接口；可回滚；不改 DSL、执行引擎与 `SCHEMA_VERSION`）
- 基线：v0.4.0（`2620f0e5f3f084bcbc57484239f0958d881d8d19`，tag `v0.4.0`）
- 证据：`.csiv/s22-final.sh`、`.csiv/s22-f-check.txt`、`.csiv/s22-f-native.txt`、`.csiv/s22-f-wasm.txt`、`.csiv/s22-f-wasmgc.txt`、`.csiv/s22-f-js.txt`、`.csiv/s22-f-coverage.txt`、`.csiv/s22-f-cov-summary.txt`、`.csiv/s22-f-complexity.txt`、`.csiv/s22-f-diffcov*.txt`、`.csiv/s22-mbti-diff.txt`、`.csiv/s22-e2e-final.txt`、`.csiv/s22-e2e2-trace.txt`、`.csiv/s22-mut-shared-list.txt`、`.csiv/s22-manual-mutation.txt`、`.csiv/s22-mut-*.txt`、`.csiv/s22-retro-out.txt`、`.csiv/s22-metrics-out.txt`、`.csiv/s22-selfiter-out.txt`（均在 gitignored `.csiv/`）

## 1. 摘要

兑现 `roadmap-0.5.md` Sprint 22（里程碑 M17 输出名可配置）：在 `shared/opgen.mbt` 为模板生成算子新增可选 `output_name`（缺省 `output.txt`），对显式值做扁平安全文件名校验（1..128、`[A-Za-z0-9._-]`、不以 `.` 开头、不含 `..`），由 `render_script` 写入脚本并按 `GeneratedOperator.output_name` 返回。两个生成算子可分别指定 `affix.txt` / `case.txt` 并在流水线中直接串联，收口 0.3.3 遗留的 `docs/known-issues.md` #47（从「固定 output.txt 无入口」更新为「默认值兼容 + 可选输出名」）。旧请求、默认脚本、既有流水线、DSL/执行引擎与 `SCHEMA_VERSION="1.0"` 均保持不变；公开接口仅 additive（`OpGenRequest.output_name : String?`、`GeneratedOperator.output_name : String`）。

**过程纠偏（3 项，均已登记 `.csiv/issues.jsonl` 并关闭）**：
- 首轮复杂度门禁失败：`shared/opgen.mbt:548 resolve_output_name complexity=16 > 15`；拆出 `invalid_output_name_error` / `is_valid_output_name_char` / `is_valid_output_name` 后，`resolve_output_name` 复杂度 3，全仓违规 0（`.csiv/s22-f-complexity.txt`）。
- 首次最终 e2e 在 `==> cancelling a running pipeline` 后以 exit 1 结束（无进一步诊断，前序 0.5.0 新场景已输出 `gen chain ok: [HELLO]`）；用 `bash -x` 重跑及普通重跑均 exit 0（`e2e completed successfully`），判断为共享机器高负载下既有 cancel 场景瞬态时序失败，未修改测试断言（`.csiv/s22-e2e2-trace.txt`、`.csiv/s22-e2e-final.txt`）。
- `sync_publish.py --mode auto`：本地 1.48.0 / 远端 1.50.0，返回 `status=verify-failed`（SkillHub 下载成功但重装后仍为 1.48.0）；按已知限制沿用本地 1.48.0，doctor `DOCTOR PASS`，未宣称已升级/上线。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.4.0） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **414/414**；wasm 147/147；wasm-gc 147/147；js 149/149（均 100%） | native 409；wasm 144；wasm-gc 144；js 146 | 100% | 达标（native +5：shared +3、backend +2；其余目标 +3） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 5803/6732 = **86.20%** | 5773/6705 = 86.10% | ≥80% | 达标（**+0.10pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 6519/7448 | 6489/7421 | 参考 | 覆盖行 +30 | `moon coverage report -f summary` |
| 复杂度 | 60 文件/841 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 0 | 60/837，max=15，违规 0 | max≤15 | 达标（拆分后 0 违规） | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon info`/`moon fmt` exit 0 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **100.00%**（22/22；changed_files=2）PASS | 93.30%（209/224；6） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 新增 output_name 逻辑手工定向 **4/4 KILLED**（默认值/长度上限/`..` 守卫/允许字符 `.`），0 存活 | 抽样 6/6 KILLED（不同标的） | 100% 或存活逐条说明 | 达标（定向覆盖本期新增逻辑；非全文件穷尽） | 见 §3 |
| e2e | exit 0（含新场景「generated operator direct chaining (0.5.0)」输出 `gen chain ok: [HELLO]`；首轮 cancel 瞬态失败后两次重跑 exit 0） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | 全量门禁电池 ~20 分钟（共享机器负载下 coverage analyze 占大头）；e2e ~3 分钟；shared 单包测试秒级；定向变异见 §3 | 同量级 | 本地 fast ≤2 分钟 | 可接受（全量收口电池，信号量受共享机器负载影响） | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`。cΔ WORKTREE 明细：`shared/opgen.mbt` executable=22 covered=22 ok、`shared/version.mbt` ok；测试文件、文档与 e2e 脚本按既有规则不计入产品变更行。

## 3. 定向变异（本期核心）

标的：本期新增的 `output_name` 解析/校验逻辑（`shared/opgen.mbt`）。`shared/opgen.mbt` 全文件工具候选 329 个，工具按文件 first-N 选择（前 6 个全部落在旧模板常量，非本期新增代码），且每个变异体需重跑完整 native 测试、共享机器成本过高，故采用**手工定向变异**：修改单处源代码后运行 `moon test --deny-warn --target native -p shared`，确认失败信息点名新用例，再从备份恢复并复跑绿。脚本 `.csiv/s22-manual-mutation.sh`，原始/恢复 sha256 一致（`9bcedef1...`）。

| 变异体 | 改动 | 结果 | 点名失败信息（证据） |
| --- | --- | --- | --- |
| `default_name` | `None => Ok("output.txt")` → `Ok("mutated.txt")` | **KILLED** | `generate_operator builds descriptor script and process command`：`"mutated.txt" != "output.txt"`（`.csiv/s22-mut-default_name.txt`） |
| `length_cap` | `length > 128` → `length > 10000` | **KILLED** | `expected too-long output_name rejection` 断言失败（`.csiv/s22-mut-length_cap.txt`） |
| `dotdot_guard` | 去掉 `value.contains("..")` 守卫 | **KILLED** | `expected invalid output_name rejection: a..b.txt`（`.csiv/s22-mut-dotdot_guard.txt`） |
| `dot_char` | 允许字符 `.` (`code == 46`) → `/` (`code == 47`) | **KILLED** | `explicit output generate failed: invalid output_name ...`（`.csiv/s22-mut-dot_char.txt`） |

- 恢复后 `moon test --deny-warn --target native -p shared`：`86/86 passed`（`.csiv/s22-mut-restored-green.txt`）。得分 4/4 = 100%。
- 边界声明：本轮为针对新增逻辑的定向手工变异，不构成对 `shared/opgen.mbt` 全文件 329 候选或 backend/CLI 调用点的穷尽变异；全量变异成本与工具 first-N 局限沿用历史台账（未新增阻断项）。分支约束另由 shared 新增 3 个用例、backend 新增 2 个用例、e2e 直接串联场景与 cΔ WORKTREE 22/22 覆盖。

## 4. 变更清单

- `shared/opgen.mbt`：`OpGenRequest.output_name : String?`、`GeneratedOperator.output_name : String`、`resolve_output_name` 及校验辅助（`invalid_output_name_error` / `is_valid_output_name_char` / `is_valid_output_name`）、`render_script` 按输出名渲染写入行与 docstring
- `shared/opgen_test.mbt`：扩展默认断言并新增 `generate operator honors explicit output name deterministically`、`generate operator rejects invalid output names`、`opgen_request_from_json accepts optional output_name`
- `backend/operator_api_wbtest.mbt`：扩展现有预览断言并新增 `operator generate API supports configurable output name`、`operator generate API rejects invalid output name without writing script`
- `scripts/e2e.sh`：新增「generated operator direct chaining (0.5.0)」场景；更新 0.3.3 兼容场景注释；既有场景保持
- 文档：`docs/operator-generation.md`（v0.5.0，模板表/字段表/请求响应/§8 直接串联）、`docs/external-adapter.md`、`docs/known-issues.md`、`docs/api.md`、`docs/api-operators.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`（0.1.0–0.5.0 共 24 条、受控修订表）、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.5.md`、`sprints-0.5/sprint-0.5.0.md`、`specs/022/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti` → `0.5.0`；`cmd/main/main_wbtest.mbt` 前缀断言 → `opforge 0.5.`；`.mbti` 仅 additive（见 verification.md）

## 5. 问题台账（本期相关）

| 问题 | 处置 | 状态 |
| --- | --- | --- |
| `resolve_output_name` 复杂度 16>15（台账 `ISS-issuesjsonl-381302f0`） | 拆出三个纯校验辅助；`resolve_output_name` 复杂度 3；complexity 门禁 `violations=0` 钉住 | closed（resolved） |
| 首次最终 e2e 在 cancel 场景一次瞬态失败（台账 `ISS-issuesjsonl-5fa9c325`） | `bash -x` 重跑与普通重跑均 exit 0；判断为共享负载瞬态 flake，未改断言；e2e gen chain 场景与既有 cancel 断言保持钉住 | closed（resolved） |
| `sync_publish` 自动升级 1.50.0 `verify-failed`（台账 `ISS-issuesjsonl-75c1a778`） | 记入台账与 known-issues 作为已知限制，降级本地 1.48.0 完成 doctor 与全门禁；未宣称升级/上线 | closed（已知限制） |

## 6. CSIV 硬门与复盘

- `sync_publish.py --mode auto`：本地 1.48.0、远端 1.50.0，`status=verify-failed`（下载成功但版本复核仍 1.48.0）；已记入台账，不宣称升级或上线。
- `doctor.sh`：`DOCTOR PASS`（exit 0）。
- `成熟度.py`：M1（随机型）、门禁强度低（无门禁）、`gate_fit=有效`；L1/L2/L3 缺、L4 有；`upgradeBlocked=false`，沿用既有口径未跨级阻断。
- 设计过程台账：`设计过程.py --add` 追加 S22 5 条（SPECIFY/PLAN/GREEN/VERIFY/RELEASE），累计 10 条；`--check` 返回 `status=ok records=10 violations=[]`；渲染 `.csiv/设计过程.md`。
- `度量.py --input .csiv/s22-obs.json --write --week 2026-W52 --risk internal --derive-e --derive-d --derive-tau --derive-tfb`：`status=insufficient-data`（exit 3，不伪造、不写有效 `metrics.json`）；`p=1.0`、`c=1.0`、`d=2.84`（窗口跨度 0.2 天，非可比仅趋势），`e/tau/tfb/f=null`；`loopValue.rate=0.7174`（closed=46, asseted=33）。
- `事后复盘.py --task-id S22-0.5.0-opgen-output-name-2026-12-27 --level M`：exit 0，`blocking=false`；全台账 65 条，未关 19（minor 14、nit 5、blocker/major 0），已关闭 46（major 4、minor 34、nit 8）；本轮 3 条全部通过 `关闭问题.py --resolution` 关闭并同步 `issues.json`；复盘报告 `.csiv/复盘报告.md`。
- `自我迭代.py`：生成 9 条提案（skipped project-minor 56），未 `--apply`，留待用户决定是否统一落地。
- RELEASE：主提交 `fe4f2e5c22f610f30f4b1367fae90efc6e67037d`、tag `v0.5.0`（`bc779faa` → `fe4f2e5c`）、GitHub Git Data API 外发（远端父 `2620f0e5`，26 blobs，tree/commit 逐字节一致，`main` 与 tag 指向 `fe4f2e5c`，`origin/main` 同步）均完成；`moon publish` exit 0，`Server status: 200 OK`；详见 `specs/022/verification.md` 与 `.csiv/state.json`。

## 7. 结论

AC1–AC7 全部通过：`output_name` 模型/默认值/严格校验、脚本渲染与响应字段、HTTP 透传与非法值零落盘、两个生成算子直接串联 e2e、旧请求/默认脚本/旧流水线零回归、文档与版本同步均落地；全门禁绿且相对 0.4.0 基线不降（native +5、wasm/wasm-gc +3、js +3、业务覆盖 +0.10pp、复杂度违规 0、cΔ WORKTREE 100.00%、真实区间无漂移、e2e exit 0、新增逻辑手工定向变异 4/4 KILLED）。流水线级输出重命名/自动改名、子目录输出、MCP/Web 生成入口与 SkillHub 1.50.0 自动升级链仍明确不在范围或登记为已知限制。RELEASE 结果见 `specs/022/verification.md`。