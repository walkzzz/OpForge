# Sprint 13 (v0.2.4) 计划：测试系统全面加固

## 设计依据（理论映射）

| 理论要素 | 本轮落地 |
| --- | --- |
| §6.1/§11.1 cΔ 最实用领先指标 | T1 自动化变更覆盖率门禁（L2 观测 → L3 门禁） |
| §8 反脆弱 / 定律7 闭环增值 | T2 故障注入回归，每错误路径一条真实断言 |
| 定律3 覆盖必要不充分 / §6.2 MS | T2 真实断言 + 定向变异样本验击杀（反僵尸） |
| 定律4 门禁适配 / 定律5 信噪比 | cΔ 阈值 80%（B2B 中风险），排除 tools/生成文件降噪 |
| L1 规范一致性 | T3 文档漂移收口 |
| 工具健壮性（反馈环可信） | T4 变异中断纪律 |

## T1 cΔ 门禁实现要点

- 数据源：`moon coverage report -f coveralls -o <json>`（先 `moon test --target native` 产生 trace；门禁脚本内部按需触发或复用现有 trace）。
- coveralls `source_files[]`：`name`（Windows 反斜杠路径，归一化为 `/`）、`coverage[]`（1-based 行 → idx0；null 非可执行、0 未覆盖、≥1 已覆盖）。
- 变更行：`git diff --unified=0 <base> <head> -- <files>`，解析 `@@ -a,b +c,d @@` 取新侧 `+` 行号集合（仅新增/修改，删除不计）。
- 计算：对每个变更 MoonBit 文件（排除 `tools/`、`*.mbti`、`*_test.mbt`/`*_wbtest.mbt` 测试文件不计入产品变更覆盖），逐变更行查 coverage；可执行=非 null；cΔ=covered/executable。
- 输出：`Diff coverage: changed_files=… executable_changed=… covered=… score=…% (threshold=…%)`；score<threshold → exit 1；executable=0 → exit 0（无产品变更，注明）。
- `--self-test`：内建 coveralls 夹具 + 变更行夹具，断言 covered/uncovered/non-exec/missing/threshold 各情形，退出 0。
- 参数：`--base`（默认 origin/main，回退 HEAD~1）、`--head`（默认 HEAD）、`--threshold`（默认 80）、`--coverage-json`（可选复用）、`--self-test`。
- 接线：Makefile `diff-coverage`；scripts/quality.{sh,ps1,cmd} `diff-coverage`；.github/workflows stable_check 增 step（alerting，非阻断首版，避免误杀；文档说明升阻断条件）。

## T2 故障注入回归定位

- operator_store.mbt:141 `validate_descriptor` Err 分支：构造合法 JSON snapshot（schema_version=SCHEMA_VERSION）含一个 from_json 成功但 validate_descriptor 失败的 descriptor（如 name 空 / version 非法）→ load_operator_store 返回 Err + .corrupt。
- worker_store / run_store：读未覆盖明细（.csiv/uncovered-harden.log）定位同构可测分支后补测；难触达分支不强行补。

## 验证顺序

moon fmt/info/check → 四目标 test → coverage report（业务≥基线）→ complexity → diff-coverage --self-test + 真实区间 → 定向变异小样本 → e2e。

## 发布

版本三处同步 0.2.4 → commit（-F）→ tag v0.2.4 → github-push-api.py（tag 名改 v0.2.4）→ moon publish 0.2.4 → 复盘/自迭代。