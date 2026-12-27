# Sprint 22（v0.5.0）：生成算子输出名可配置与直接串联

- 规格包：`specs/022-sprint-0.5.0-opgen-output-name/`
- 档位：M（跨包 shared/backend 扩展生成请求与返回模型；仅 additive 公开接口；可回滚；不改 DSL/执行引擎/`SCHEMA_VERSION`）
- 基线：v0.4.0（`2620f0e5f3f084bcbc57484239f0958d881d8d19`，tag `v0.4.0`）
- 路线图：`roadmap-0.5.md`（Sprint 22；里程碑 M17 输出名可配置）
- 收口日期：2026-12-27

## 交付

1. **模型与解析校验**（`shared/opgen.mbt`）：
   - `OpGenRequest` 新增可选字段 `output_name : String?`（`new` 默认 `None`）；JSON 解码兼容缺失字段。
   - `GeneratedOperator` 新增 `output_name : String`，返回解析后的输出文件名。
   - 新增 `resolve_output_name` 与校验辅助：`None` → `output.txt`；显式值须 1..128 字符、仅 `[A-Za-z0-9._-]`、不以 `.` 开头且不含 `..`；非法值返回 `OpforgeError::validation`，消息含 `output_name` 与允许字符说明。
   - `render_script` 按解析后的输出名生成写文件语句（`os.path.join(output_dir, <py_quote(output_name)>)`）；默认输出名的脚本文本与 0.4.0 一致。
2. **测试**：`shared/opgen_test.mbt` 扩展默认断言并新增显式输出名确定性、非法输出名矩阵、JSON 可选 `output_name` 用例；`backend/operator_api_wbtest.mbt` 扩展预览默认断言并新增 HTTP 可配置输出名与非法值零落盘用例。
3. **e2e**（`scripts/e2e.sh` 新场景「generated operator direct chaining (0.5.0)」）：
   - 生成并注册 `gen.chain_affix`（`output_name="affix.txt"`，prefix `[` suffix `]`）与 `gen.chain_case`（`output_name="case.txt"`，模板 `text.case`）；
   - 保存并运行流水线 `pipeline-gen-direct-chain`（`affix.txt` 作为上游输出与下游输入，`case.txt` 为最终输出）；
   - 断言运行 Succeeded、上游产物 `[hello]`、下游产物 `[HELLO]`、命名步骤未生成默认 `output.txt`；
   - 既有 0.3.3 默认 `output.txt` 场景（注释已更新为兼容回归说明）与 0.4.0 远程任务场景保持通过。
4. **文档与版本**：`docs/operator-generation.md` 更新至 v0.5.0（标题/模板表/字段表/请求响应/§8 直接串联）；`docs/external-adapter.md`、`docs/known-issues.md`、`docs/api.md`、`docs/api-operators.md`、`docs/architecture.md`、`docs/sdd.md`、`docs/design-process-overview.md`（新增 0.5.0 条目、覆盖 0.1.0–0.5.0 共 24 条、受控修订表）、`README.mbt.md`、`CHANGELOG.md`、`roadmap-0.5.md` 同步；版本四处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`shared/pkg.generated.mbti`）升至 `0.5.0`，`cmd/main/main_wbtest.mbt` 前缀调整为 `opforge 0.5.`；`moon info && moon fmt` 完成，`.mbti` 仅 additive。

## 验证（详见 specs/022 verification.md）

- `moon check --deny-warn --target all` exit 0；native **414/414**（基线 409，+5：shared +3、backend +2）；wasm 147/147（+3）；wasm-gc 147/147（+3）；js 149/149（+3）
- 业务覆盖 **5803/6732 = 86.20%**（基线 5773/6705 = 86.10%，+0.10pp；floor 80% PASS）；全仓 6519/7448
- 复杂度 60 文件/841 函数，max=15（shared/opgen.mbt:787 generate_operator），违规 **0**（首轮 `resolve_output_name` 16>15，拆分辅助函数后通过）
- cΔ：self-test PASS；WORKTREE **100.00%**（22/22，2 变更产品文件：shared/opgen.mbt、shared/version.mbt）PASS；真实区间 v0.2.4..v0.2.5 **93.64%**（103/110）无漂移 PASS
- e2e exit 0（含新场景 `gen chain ok: [HELLO]` 与既有全部场景；首轮在 cancel 场景出现一次共享负载瞬态失败，重跑两次均 exit 0，详见质量报告）
- 定向变异：对本期新增 output_name 逻辑手工定向变异 **4/4 KILLED**（默认值、长度上限、`..` 守卫、允许字符 `.`），恢复后 shared 86/86 绿；未跑 `shared/opgen.mbt` 全文件 329 候选穷尽变异（工具按文件 first-N 且单变异体需重跑全量 native，成本边界见质量报告）
- CSIV：`doctor.sh` DOCTOR PASS；成熟度 M1/gate_fit 有效；`sync_publish --mode auto` 1.48.0→1.50.0 返回 `verify-failed`（沿用本地 1.48.0，已知限制）；设计过程台账、复盘、度量与问题关闭见 `docs/quality/sprint-0.5.0.md` 与 `specs/022/verification.md`

## 发布

- 主提交 `fe4f2e5c22f610f30f4b1367fae90efc6e67037d`，tag `v0.5.0`（`bc779faa65939648a0ce76ba4d338aed25641c37` → `fe4f2e5c`）；GitHub Git Data API 外发并经 `origin/main` 同步；`moon publish` exit 0、`Server status: 200 OK`（详见 `specs/022-sprint-0.5.0-opgen-output-name/verification.md`）。

## 已知边界

- 流水线级输出重命名与自动改名仍不在范围；未设置 `output_name` 的两个生成算子仍因全局唯一输出名不能直接串联，需要显式配置不同输出名或接可自定义输出名的下游步骤。
- `output_name` 仅允许扁平安全文件名，不支持子目录输出；生成脚本落盘与注册非原子、孤儿脚本清理、MCP/Web 生成入口均未变化。
- 生成脚本的 `program` 白名单策略、模板数量与既有默认 `output.txt` 行为保持不变。