# Sprint 13 · v0.2.4 测试系统全面加固（理论驱动）

- 任务号：`S13-0.2.4-hardening-2026-12-24`
- 档位：M（受控增强：新增门禁脚本 + 回归测试 + 文档收口；不改产品行为/公开 API）
- 基线：`v0.2.3`（`55d18d0` + 文档收口 `535805d`）
- 规格包：[specs/013-sprint-0.2.4-hardening/](../specs/013-sprint-0.2.4-hardening/spec.md)
- 指导框架：《测试系统理论（完善版）》v1.2（TS=⟨O,R,M,G,F,θ⟩；四层/七定律/状态向量/反脆弱）
- 用户指令：「请你先全面再次加固已有代码」——先于 C2（C2 顺延 Sprint 14 / 0.2.5）。

## 主题与退出标志

以测试系统理论为依据对已有代码做全面加固。退出标志：**cΔ 变更覆盖率门禁自证 + 真实区间接入 CI；持久化错误路径故障注入回归全绿；业务覆盖不降；全门禁绿**。

## 交付

- **T1 cΔ 变更覆盖率门禁**（理论 §6.1/§11.1 最实用领先指标落地）：`scripts/diff-coverage-gate.py`（coveralls 逐行覆盖 ∩ `git diff` 变更行；null 区分可执行性；排除 tools/测试/入口适配）+ `scripts/diff-coverage-gate.sh`（python3 回退、trace 采集）；`--self-test` 内建夹具自证；Makefile `diff-coverage` + `make gate` 纳入；quality.sh/ps1/cmd `diff-coverage` 任务；CI `stable_check.yml` 新增 `diff-coverage` job（PR 以 origin/base_ref、push 以 HEAD~1 为基线）。
- **T2 持久化错误路径故障注入回归**（§8 反脆弱 / 定律7）：operator_store `validate_descriptor` 失败分支（line 141，合法 JSON 非法 descriptor）；worker_store `validate_worker_descriptor` 失败分支 + 重复条目；run_store 列表跳过损坏记录、created_at 同值按 id 排序、无 schema_version 的合法 JSON 对象判损坏。共 8 条真实断言回归（7 故障注入：错误码 + 消息 + .corrupt 备份 + 恢复；1 变异驱动：`resolve_data_dir` env 包装 + 反斜杠路径归一化，击杀首轮存活变异）。
- **T3 文档漂移收口**：roadmap.md:7 悬空链接（已删评估报告）改为有效链接；testing-system.md 基线同步（complexity max=13→15、业务覆盖 100%→约 82%、0.1.x/Sprint 1 叙述→0.2.x）、cΔ 门禁落地更新（§5.1/§5.2/§8/§9.1/§9.4/§9.5 + 新增 §9.6）、§9.3 变异中断安全纪律。
- **T4 版本/规格/质量/CHANGELOG/roadmap-0.2**：版本三处同步 0.2.4；roadmap-0.2 Sprint 13=加固 0.2.4、C2→Sprint 14/0.2.5；CHANGELOG [0.2.4]；质量报告。

## 关键决策

- **cΔ 而非存量覆盖率作为新门禁**：存量覆盖率是滞后量；变更行覆盖率直接约束新引入代码是否被测试约束（防 Goodhart，定律3/5）。coveralls 逐行 null 区分可执行/非可执行，避免注释/声明误判；`--self-test` 夹具固化解析正确性。
- **加固优先于 C2**：用户明确「先加固」，0.2.4 做测试系统加固，C2 顺延 0.2.5。加固零产品行为变更、零公开 API 变更。
- **难触达防御分支不强行补测**：executor spawn/poll catch、fs 失败分支等边际收益低，记录为已知限制；聚焦可测的持久化错误路径。
- **变异工具中断缺口**：外部 kill 不回写原文（曾残留 shared/log.mbt 变异，已恢复）；以运行纪律（干净树 + 运行后 git status 甄别）治理，记入 issue 与 §9.3。

## 验证

见 [verification.md](../specs/013-sprint-0.2.4-hardening/verification.md) 与 [质量报告](../docs/quality/sprint-0.2.4.md)。