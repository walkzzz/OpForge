# Sprint 13 (v0.2.4) 验证：测试系统全面加固

- task_id: S13-0.2.4-hardening-2026-12-24
- 运行环境：Git Bash 统一执行 moon/git（PS 把 moon stderr 包成 NativeCommandError 假失败，判定以 Total tests 汇总行为准）。
- 证据文件：`.csiv/v-step1-out.txt`（fmt/info/check/mbti）、`.csiv/v-step2-out.txt`（四目标/覆盖率/复杂度）、`.csiv/v-step3-out.txt`（业务覆盖/目标行/cΔ）、`.csiv/v-e2e.txt`（e2e）、`.csiv/v-mutation2.txt`（定向变异）。

## AC 核对

| AC | 判据 | 结果 | 证据 |
| --- | --- | --- | --- |
| AC1 | `diff-coverage-gate.py --self-test` 退出 0，夹具断言通过 | PASS | v-step3：self-test PASS（compute/threshold/diff-parse/exclusions） |
| AC2 | 真实区间 cΔ 输出 changed/executable/covered/score 且与逐行一致；低于阈值非 0 | PASS | v0.2.1..v0.2.2 = 261/304 = 85.86%；self-test 含阈值边界断言（50%<80 → fail） |
| AC3 | operator_store:141 由新回归覆盖（coveralls ≥1）；新测试 native 通过且断言真实 | PASS | v-step6：operator_store:141=2、:19=3；worker_store:61=1；run_store:228=1；native 288/288 |
| AC4 | 业务覆盖 ≥82.13% 且不降；四目标全绿（native ≥280） | PASS | 业务 3987/4841=82.36%（+0.23pp）；native 288/wasm 98/wasm-gc 98/js 100 |
| AC5 | complexity max ≤15 违规 0；check --deny-warn 绿；.mbti 仅版本变化 | PASS | max=15 违规 0；check exit 0；.mbti 仅 OPFORGE_VERSION 0.2.3→0.2.4 |
| AC6 | roadmap 无悬空链接；testing-system 基线一致；版本三处同步 0.2.4 | PASS | roadmap.md:7 改有效链接；testing-system §9.5 max=15/82%；moon.mod+version.mbt+health_test.mbt=0.2.4 |
| AC7 | 定向变异样本 MS 报告且存活变异有处置说明 | 见下 | v-mutation2.txt |
| AC8 | e2e exit 0（含 Python 适配场景不回归） | PASS | v-e2e：e2e_exit=0，external Python adapter protocol 通过 |

## 变异样本（AC7）

定向抽样三个加固存储文件，`--max-mutants 6 --min-score 0`：

- 首轮（v-mutation2.txt）：total_found=252 selected=6 killed=4 survived=2 errors=0 **score=66%**（≥60% 断言有效阈值）。存活：`operator_store.mbt:19` env 名 `"OPFORGE_DATA_DIR"`、`:28` 反斜杠 `"\\"`——均真实断言缺口。
- 定律7 闭环补断言：新增 `resolve_data_dir honors OPFORGE_DATA_DIR` 测试 + `operator_file_path("data\\")` 断言。
- 复跑（v-mutation3.txt）：total_found=71 selected=6 **killed=6 survived=0 errors=0 score=100%**；两存活全击杀，line 19 转覆盖。
- 运行后 `git diff --numstat` 空，无变异残留。

## 门禁汇总

- native 288/288、wasm 98/98、wasm-gc 98/98、js 100/100（均 exit 0）。
- 业务覆盖率 82.36%（3987/4841，floor 80 PASS）；全仓 4916/5770。
- complexity 50 文件/692 函数 max=15 违规 0。
- cΔ self-test PASS；真实区间 v0.2.1..v0.2.2 = 85.86% PASS；本 Sprint 无可执行产品变更 trivial PASS。
- e2e exit 0。
- check --deny-warn exit 0；.mbti 仅版本串。
- 定向变异 MS 66% → 闭环补断言 → 100%。

## 结论

全部 AC 通过（AC7 以定向样本 MS 与存活处置佐证）。加固零产品行为/公开 API 变更，可进入 RELEASE。