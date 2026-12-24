# Verification 012 · Sprint 12（v0.2.3）外部算子适配协议

独立验证（真实退出码；Git Bash 统一运行）。证据回填于 VERIFY 后。

| ID | 验证项 | 命令/方法 | 通过判据 | 结果 |
| --- | --- | --- | --- | --- |
| V1 | 格式与静态检查 | `moon fmt` + `moon check --deny-warn --target all` | 退出 0，无警告 | ✅ fmt/info/check exit 0 |
| V2 | 全 target 测试 | `moon test --deny-warn --target all` | 全通过（wasm/wasm-gc/js/native） | ✅ 98/98/100/280 全过，exit 0 |
| V3 | 业务覆盖率 | `scripts/coverage-gate.sh` | ≥80% | ✅ 3976/4841=82.13% PASS |
| V4 | 复杂度门禁 | `tools/quality complexity --max 15` | 每函数 ≤15，违规 0 | ✅ 50 文件/692 函数 max=15 违规 0 |
| V5 | 端到端（含 Python） | `scripts/e2e.sh` | 退出 0；Python 场景注册/校验/并行运行/三输出断言通过 | ✅ e2e_exit=0，含「external Python adapter protocol」场景 |
| V6 | 退出标志事实 | spike + e2e | Python 菱形 `--max-parallel-steps 2` Succeeded，wc/cc 并发、merge 汇聚，输出正确 | ✅ spike + e2e 均通过 |
| V7 | 版本一致 | grep 0.2.3 三处 | moon.mod/version.mbt/health 黄金串一致 | ✅ 三处均 0.2.3 |
| V8 | 接口稳定 | `moon info` + .mbti diff | 无产品行为变更（仅版本串） | ✅ .mbti 仅 OPFORGE_VERSION 0.2.2→0.2.3 |

## 事实 spike 证据（DISCOVER）

`.csiv/py-spike-out.txt`：run-py Succeeded；wc/cc started_at 重叠（355401/355964）、merge 在后（358473）；wc.json{words:4,chars:19,lines:1}、cc.json{chars:19}、merged.json 合并。两次失败（STEP_ISOLATED、MSYS 路径）已修复。

## 备注

本 Sprint 无 `.mbt` 产品行为变更，V2/V3/V4 预期与 0.2.2 基线一致（仅版本黄金串随 0.2.3 更新）；新增验证重心在 V5/V6（Python 外部算子端到端）。