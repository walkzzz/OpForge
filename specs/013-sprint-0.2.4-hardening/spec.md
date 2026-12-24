# Sprint 13 (v0.2.4) 规格：测试系统全面加固（理论驱动）

- task_id: S13-0.2.4-hardening-2026-12-24
- 档位：M（受控增强：新增门禁脚本 + 回归测试 + 文档收口；不改产品行为、不改公开 API）
- 基线：0.2.3（55d18d02 + 文档收口 535805d，origin/main）
- 指导框架：《测试系统理论（完善版）》v1.2（TS=⟨O,R,M,G,F,θ⟩；四层次/七定律/状态向量 S(t)/反脆弱）
- 用户指令：「请你先全面再次加固已有代码」——先于 C2 锁/迁移框架（C2 顺延 Sprint 14 / v0.2.5）。

## 1. 目标（O）与背景

Sprint 9 已做过一次测试系统加固；其后 Sprint 10–12 持续新增能力，测试体系需再次全面加固。
以理论为依据，本轮聚焦三件事：
1. **把理论最实用的领先指标 cΔ（变更覆盖率，§6.1/§11.1）落成可运行门禁**——此前 testing-system.md §5.2/§8 将其标为「推迟」。
2. **对已有高风险错误路径补故障注入回归（§8 反脆弱 / 定律7 闭环增值）**，以真实断言提升覆盖与变异击杀。
3. **收口文档漂移与工具健壮性缺口**（L1 规范一致性）。

## 2. 范围（In Scope）

- **T1 cΔ 变更覆盖率门禁**：`scripts/diff-coverage-gate.py`（基于 `moon coverage report -f coveralls` 的逐行覆盖 JSON：null=非可执行、0=未覆盖、≥1=已覆盖）+ `scripts/diff-coverage-gate.sh` 包装；对 `git diff <base> <head>` 的新增/修改行计算变更覆盖率，排除 `tools/*` 与生成文件；阈值默认 80%；`--self-test` 内建夹具自证；Makefile `diff-coverage` + quality.sh/ps1/cmd `diff-coverage` 任务 + CI 接线。
- **T2 持久化错误路径故障注入回归**：operator_store `validate_snapshot` 的 `validate_descriptor` 失败分支（合法 JSON 但非法 descriptor，line 141）；worker_store / run_store 同构可测错误路径（按未覆盖明细定位）。真实断言（错误码/消息/.corrupt 备份/恢复），非僵尸用例。
- **T3 文档漂移收口**：roadmap.md:7 悬空链接（已删评估报告）；testing-system.md 陈旧基线（complexity max=13→15、Sprint 1/0.1.x 叙述→0.2.x、变异基线）；cΔ 门禁落地后更新 §5.2/§8/§9。
- **T4 变异工具中断健壮性**：docs/testing-system.md §9.3 增补「外部中断残留变异」风险与「运行前后 git status 校验 + 干净 worktree」操作纪律（issue 已入账）。
- **T5 版本/规格/质量/CHANGELOG/roadmap-0.2**：bump 0.2.4（moon.mod + shared/version.mbt + shared/health_test.mbt 黄金串）；specs/013；docs/quality/sprint-0.2.4.md；CHANGELOG [0.2.4]；roadmap-0.2.md Sprint 13=加固 0.2.4、C2→Sprint 14/0.2.5。

## 3. 不在范围（Out of Scope）

- C2 锁 + 迁移框架（顺延 Sprint 14 / v0.2.5）。
- 难触达防御分支（executor spawn/poll catch、parallel cancel 等）的强行补测——边际收益低，记录为已知限制。
- 全量 2347 变异体运行（成本过高）；本轮以小型定向样本验证断言质量，全量留周度。
- 产品行为变更 / 公开 API 变更 / 新算子。

## 4. 验收标准（AC，可证伪）

- AC1：`scripts/diff-coverage-gate.py --self-test` 退出 0，内建夹具断言通过（已覆盖/未覆盖/非可执行/缺文件/阈值边界各情形）。
- AC2：对真实 ref 区间运行 cΔ 门禁，输出 changed/executable/covered/score 且与逐行覆盖一致；低于阈值返回非 0。
- AC3：operator_store line 141（validate_descriptor 失败分支）由新回归测试覆盖（coveralls 该行 ≥1）；新增测试在 native 通过且断言真实（错误码+消息+.corrupt）。
- AC4：业务覆盖率（排除 tools/）≥82.13% 基线且不降；四目标测试全绿（native ≥280，wasm/wasm-gc/js 不降）。
- AC5：complexity max ≤15 违规 0；moon check --deny-warn 绿；moon info && moon fmt 后 .mbti 仅版本相关变化。
- AC6：roadmap.md 无悬空链接；testing-system.md 基线数字与当前一致；版本三处同步 0.2.4。
- AC7：定向变异样本（新增测试所在包）MS 报告且存活变异有处置说明。
- AC8：e2e exit 0（含 Python 适配场景不回归）。

## 5. 风险与回退

- cΔ 门禁解析脆弱性 → 以 coveralls 逐行 null 区分可执行/非可执行，self-test 夹具固化；缺文件/非 MoonBit 变更跳过。
- 变异运行污染源码 → 运行前后 git status 校验；本轮仅在干净树上跑定向小样本。
- 版本黄金串遗漏 → health_test.mbt:7 同步；cmd/main/main_wbtest.mbt:26 前缀 "opforge 0.2." 仍匹配。