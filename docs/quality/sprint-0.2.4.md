# 质量报告 · Sprint 13（v0.2.4）测试系统全面加固（理论驱动）

- 任务号：`S13-0.2.4-hardening-2026-12-24`
- 基线：`v0.2.3`（`55d18d0` + 文档收口 `535805d`）
- 档位：M（受控增强；零产品行为变更、零公开 API 变更）
- 日期：2026-12-24
- 指导框架：《测试系统理论（完善版）》v1.2

## 1. 门禁结果（真实退出码，Git Bash 统一运行）

| 门禁 | 命令 | 结果 |
| --- | --- | --- |
| 格式 | `moon fmt` | exit 0 |
| 接口 | `moon info` | exit 0；`.mbti` 仅 `OPFORGE_VERSION` 0.2.3→0.2.4，无产品行为变更 |
| 静态检查 | `moon check --deny-warn --target all` | exit 0，无警告 |
| 测试 | `moon test --deny-warn --target <t>` | native **288/288**（+8）、wasm 98/98、wasm-gc 98/98、js 100/100，均 exit 0 |
| 业务覆盖率 | `scripts/coverage-gate.sh --min 80` | 3987/4841 = **82.36%**（基线 82.13%，+0.23pp）≥ 80%，PASS |
| 全仓覆盖率 | `moon coverage report -f summary` | 4916/5770（基线 4905/5770，+11 行） |
| 复杂度 | `tools/quality complexity --max 15` | 50 文件 / 692 函数，max=15（`runtime/executor.mbt:204 run_process_attempt`），违规 **0**，PASS |
| 变更覆盖率 cΔ | `scripts/diff-coverage-gate.py --self-test` | PASS（计算/阈值/diff 解析/排除规则夹具） |
| 变更覆盖率 cΔ（真实区间） | `--base v0.2.1 --head v0.2.2` | 261/304 = **85.86%** ≥ 80%，PASS |
| 变更覆盖率 cΔ（本 Sprint） | `--base v0.2.3 --head WORKTREE` | 仅 `shared/version.mbt` 变更（常量，非可执行）→ 无可执行产品变更，trivial PASS |
| 端到端 | `scripts/e2e.sh` | exit 0；全场景含「external Python adapter protocol (0.2.3)」通过 |
| 变异（定向样本） | `tools/quality mutation --max-mutants 6 --min-score 0 <三存储文件>` | 见 §3 |

## 2. 加固交付与事实证据

### 2.1 cΔ 变更覆盖率门禁（理论 §6.1/§11.1 最实用领先指标）

- `scripts/diff-coverage-gate.py` + `.sh`：基于 `moon coverage report -f coveralls` 逐行覆盖（null=非可执行 / 0=未覆盖 / ≥1=已覆盖）∩ `git diff --unified=0` 变更行；排除 `tools/*`、测试文件、`.mbti`、入口适配 `main.mbt`。
- `--self-test` 内建夹具断言：已覆盖/未覆盖/非可执行/缺文件/阈值边界/diff 解析/排除规则，全部通过（不依赖 moon/git）。
- 真实区间验证：v0.2.1..v0.2.2（Sprint 11 含大量可执行产品变更）= 85.86%（261/304），门禁正确区分可执行/非可执行并给出逐文件明细。
- 接线：Makefile `diff-coverage`（纳入 `gate`）、quality.sh/ps1/cmd `diff-coverage` 任务、CI `stable_check.yml` 新增 `diff-coverage` job（PR 以 `origin/<base_ref>`、push 以 `HEAD~1` 为基线）。

### 2.2 持久化错误路径故障注入回归（§8 反脆弱 / 定律7）

7 条真实断言回归（错误码 + 消息 + `.corrupt` 备份 + 恢复），目标行覆盖前后对比（coveralls 实测）：

| 文件:行 | 错误路径 | 加固前 | 加固后 |
| --- | --- | --- | --- |
| `runtime/operator_store.mbt:19` | `resolve_data_dir()` env 包装（变异存活补断言） | 0（未覆盖） | 3（已覆盖） |
| `runtime/operator_store.mbt:141` | `validate_snapshot` 中 `validate_descriptor` 失败分支 | 0（未覆盖） | 2（已覆盖） |
| `runtime/worker_store.mbt:61` | `validate_worker_snapshot` 中 `validate_worker_descriptor` 失败分支 | 0 | 1 |
| `runtime/worker_store.mbt:65` | 重复 worker 条目拒绝 | 0 | 1 |
| `runtime/run_store.mbt:228` | `list_run_records` 跳过损坏记录 | 0 | 1 |
| `runtime/run_store.mbt:233` | created_at 同值按 id 排序 | 0 | 1 |
| `runtime/run_store.mbt:185` | 无 schema_version 的合法 JSON 对象 | 0 | 1 |
| `runtime/run_store.mbt:188` | from_json 失败判损坏 | 0 | 1 |

### 2.3 文档漂移收口（L1 规范一致性）

- `roadmap.md:7`：移除指向已删除评估报告的悬空链接，改为有效文档链接。
- `docs/testing-system.md`：complexity 基线 max=13→15；业务覆盖「100%」→约 82%；0.1.x/Sprint 1 叙述→0.2.x 当前状态；cΔ 门禁落地更新（§5.1/§5.2/§8/§9.1/§9.4/§9.5 + 新增 §9.6）；§9.3 增补变异中断安全纪律；修正变异路径为位置参数（非 `--paths`）、默认范围补 `mcp`。

## 3. 变异测试（定向样本，反僵尸用例 + 定律7 闭环）

定向抽样三个加固存储文件（`runtime/operator_store.mbt`、`worker_store.mbt`、`run_store.mbt`），`--max-mutants 6 --min-score 0`（仅报告），每个变异体重跑完整 native 测试。

**首轮**（`.csiv/v-mutation2.txt`）：total_found=252，selected=6，killed=4，survived=2，errors=0，**score=66%**（≥ 理论 60% 断言有效阈值）。两个存活变异均为真实断言缺口（非等价变异）：

| 存活变异 | 根因 | 处置（定律7 补断言） |
| --- | --- | --- |
| `operator_store.mbt:19` `"OPFORGE_DATA_DIR"` → `"mutated"` | `resolve_data_dir()` env 包装无测试（line 19 原未覆盖） | 新增测试 `resolve_data_dir honors OPFORGE_DATA_DIR`：set/unset env 断言解析结果 |
| `operator_store.mbt:28` `"\\"` → `"mutated"` | `operator_file_path` 反斜杠后缀分支无测试 | 扩展断言 `operator_file_path("data\\") == "data\\operators.json"` |

**复跑**（`.csiv/v-mutation3.txt`，补断言后）：total_found=71（operator_store 单文件），selected=6，**killed=6，survived=0，errors=0，score=100%**。两个存活变异全部击杀，line 19 由未覆盖转为已覆盖（coveralls=3）。

结论：定向样本 MS 由 66% 经闭环补断言提升至 100%，验证新增回归断言有效（非僵尸用例）；运行后 `git diff --numstat` 为空，无变异残留。全量候选（约 2347）留周度/按需（成本高，每变异体重跑完整 native）。

## 4. 关键决策与风险

- **cΔ 而非存量覆盖率作为新门禁**：存量覆盖率是滞后量；变更行覆盖率直接约束新引入代码是否被测试约束（防 Goodhart，定律3/5）。coveralls 逐行 null 区分可执行性，避免注释/声明误判；`--self-test` 夹具固化解析正确性。
- **加固优先于 C2**：用户明确「先加固」，0.2.4 做测试系统加固，C2 顺延 0.2.5 / Sprint 14。
- **难触达防御分支不强行补测**：executor spawn/poll catch、fs 失败分支等边际收益低，记录为已知限制；聚焦可测的持久化错误路径。
- **变异工具中断缺口**（issue 已入账）：外部 kill 不回写原文（曾残留 `shared/log.mbt` 变异，已恢复）；以运行纪律（干净树 + 运行后 git status 甄别）治理，§9.3 明示。全量变异成本高（每变异体重跑完整 native），交互式发现用 `--list` 与小型定向样本。

## 5. 兼容性与回滚

零产品行为变更、零公开 API 变更：新增为门禁脚本/回归测试/文档/CI；`.mbti` 仅版本串变化。不引入新持久化格式，`schema_version` 策略不变。回滚即移除新增文件并还原版本串与文档，无持久化迁移。