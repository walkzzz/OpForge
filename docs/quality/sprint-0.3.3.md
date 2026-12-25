# Sprint 18（v0.3.3）质量报告：算子自动生成 MVP

- 日期：2026-12-25
- 档位：M（新功能跨包 shared/core/runtime/backend/cmd；可回滚；无持久化格式变更）
- 基线：v0.3.2（origin/main=e543610，tag v0.3.2）
- 证据：`.csiv/s18-final-out.txt`、`.csiv/s18-f-*.txt`、`.csiv/s18-cov-after.txt`、`.csiv/s18-f-cov-summary.txt`、`.csiv/s18-complexity2.txt`、`.csiv/s18-mbti-diff.txt`、`.csiv/s18-mut-list.txt`、`.csiv/s18-mutation1.txt`、`.csiv/s18-e2e.txt`（gitignored）

## 1. 摘要

兑现 `roadmap-0.3.md` Sprint 18（里程碑 M13 算子自动生成）：模板驱动生成纯函数层（4 模板、参数 schema 推导、确定性 Python 脚本 + `Process` 描述符）、`@core.register_operators` 两阶段原子批量注册、`save_generated_script` 幂等落盘、两个 HTTP 端点（`generate` 预览/注册 + `batch` 原子批量）、两个 CLI 子命令。生成算子端到端可运行（generate → register → 流水线校验/保存/运行 Succeeded → 产物断言）；跨进程并发批量注册无丢失更新、无 `.corrupt`。无持久化 schema 变更（`SCHEMA_VERSION` 仍 `1.0`），既有 HTTP/CLI/DSL/执行契约零回归；公开接口仅 additive。

**过程纠偏（2 项）**：
- AC7 原「`gen.affix` → `gen.case` 两步流水线」与流水线 DSL 全局唯一输出数据名（`DATA_OUTPUT_DUPLICATE`）＋固定 `output.txt` 冲突，无法通过校验（台账 #47）。按受控修订：e2e 改为「`gen.affix` → 内置 `text.length`」两步串联（`[hello]` → `7`）＋独立 `gen.case` 流水线（`HELLO`）；缺口写入 CHANGELOG / `docs/operator-generation.md` §8 / `docs/known-issues.md` / `specs/018/spec.md` AC7 注记。
- 首轮复杂度门禁 3 处越界（`resolve_operator_route` 20、`handle_api_route` 18、`format_success_human` 16；台账 #48），已等价拆分辅助函数，复测 violations=0。

## 2. 质量度量（qsys 口径）

| 指标 | 本期实测 | 基线（0.3.2） | 阈值 | 判定 | 复算命令 |
| --- | --- | --- | --- | --- | --- |
| p 测试通过率 | native **355/355**；wasm 118/118；wasm-gc 118/118；js 120/120（均 100%） | native 327；wasm 98；wasm-gc 98；js 100 | 100% | 达标（+28：shared +14、runtime +3、core +6、backend +4、cmd/main +1） | `moon test --deny-warn --target <t>`（native 加 `--enable-coverage`） |
| cΔ 业务覆盖 | 4912/5789 = **84.85%** | 82.91%（4095/4939） | ≥80% 且不降 | 达标（**+1.94pp**） | `sh scripts/coverage-gate.sh` |
| 全仓覆盖 | 5628/6505 | 5077/5921 | 参考 | 覆盖行 +551 | `moon coverage report -f summary` |
| 复杂度 | 56 文件/744 函数，max=15（runtime/executor.mbt:204），违规 0 | 54/700，max=15，违规 0 | max≤15 | 达标（首轮 3 处越界已拆分） | `moon run tools/quality --target native -- complexity --max 15` |
| 静态检查 | `moon check --deny-warn --target all` exit 0；`moon fmt` 无差异 | 同左 | 零警告 | 达标 | 同左 |
| cΔ 变更覆盖（self-test） | PASS | PASS | 全断言 | 达标 | `python scripts/diff-coverage-gate.py --self-test` |
| cΔ WORKTREE | **94.29%**（462/490；changed_files=8）PASS | 100%（17/17） | ≥80% | 达标 | `sh scripts/diff-coverage-gate.sh --head WORKTREE` |
| cΔ 真实区间 | v0.2.4..v0.2.5 = **93.64%**（103/110）PASS | 93.64%（103/110） | ≥80% 且无漂移 | 无漂移 | `diff-coverage-gate.py --base v0.2.4 --head v0.2.5 --coverage-json .csiv/cov-coveralls.json` |
| 定向变异 | 见 §3 | 16/16=100% | 100% 或存活逐条说明 | 见 §3 | `moon run tools/quality --target native -- mutation --max-mutants 40 --min-score 100 shared/opgen.mbt` |
| e2e | exit 0（含新场景「operator generation MVP (0.3.3)」） | exit 0 | exit 0 | 达标 | `sh scripts/e2e.sh` |
| t_fb 反馈时长 | native 全覆盖 ~3–4 分钟；e2e ~2 分钟；complexity 秒级；变异每变异体一次完整 native 测试 | 同量级 | 本地 fast ≤2 分钟 | 可接受 | 执行记录 |

> 业务覆盖口径：`scripts/coverage-gate.sh` 排除 `tools/*`；本期新增可执行行集中在 `shared/opgen.mbt`（347/350）、`runtime/opgen_store.mbt`（38/45）、`backend/app.mbt`（630/689）、`backend/router.mbt`（189/195）、`cmd/main/cli.mbt`（720/846）与 `core/registry.mbt`（289/290）。cΔ WORKTREE 明细：`shared/opgen.mbt` 277/279、`runtime/opgen_store.mbt` 31/35、`backend/app.mbt`、`backend/router.mbt`、`core/registry.mbt`、`cmd/main/cli.mbt`、`shared/registry.mbt`、`shared/version.mbt`（逐文件 ok）。

## 3. 定向变异（本期核心）

标的：`shared/opgen.mbt`（新增核心纯文件；282 个候选变异体，工具按 first-N 抽样，见台账 #45 同类限制）。

| 轮次 | 采样 | 得分 | 存活 | 处置 |
| --- | --- | --- | --- | --- |
| 第一轮（工具，全量 native） | first-N **16 / 282**（`--max-mutants 16 --min-score 100`） | **14/16 = 87%**（0 错误） | 2：`:182` 默认描述 `"Generated text operator from template text.affix"`；`:190` 槽位默认描述 `"Text prepended to the input"` | 逐条判定：两处均为默认人类可读文案（元数据展示），不改变生成脚本行为与校验；测试此前未断言「affix 默认 descriptor.description」与「prefix 槽位默认 description」 |
| 第二轮（测试加固 + 单包定向复验） | 仅两条存活（`moon test --deny-warn --target native -p shared`，`.csiv/s18-mut-spot.py`） | **2/2 KILLED**（exit 2） | 0 | 在 `shared/opgen_test.mbt` 补齐两处断言（affix 槽位 description、默认 descriptor.description），两条变异体均被 shared 包测试杀死 |

- 证据：`.csiv/s18-mut-list.txt`（282 候选）、`.csiv/s18-mutation1.txt`（14 KILLED / 2 SURVIVED / 0 ERROR；`:100/:104` params 键、`:159/:160` 布尔、`:176` 关系与 `text.affix`、`:178/:179/:180/:181` 元数据字符串、`:185/:187/:193` 槽位名/默认值全部 KILLED）、`.csiv/s18-mut-spot-out.txt`（`:182 KILLED`、`:190 KILLED`）。
- 抽样边界（台账 #49）：mutation 工具对每个变异体运行一次完整 `moon test --deny-warn --target native`，实测约 3.2 分钟/变异体，282 候全量约 15 小时；首轮尝试 `--max-mutants 40` 运行 55 分钟仅到第 17 个变异体（已终止并逐字节恢复被临时改写的 `shared/opgen.mbt:195`，随后重跑最终电池）。本轮按 S17 同量级取 first-N=16；两条存活已逐条说明并经加固断言 + 单包定向复验杀死，工具口径 16 条全量重跑因 #49 成本未执行。

## 4. 变更清单

- `shared/opgen.mbt`（新，约 813 行）：模板目录、`derive_param_specs`、`generate_operator`、`default_script_name`、`opgen_request_from_json`、`py_quote`/`py_literal`/`render_script` 等；类型 `OpGenParamDecl`/`OpGenRequest`/`GeneratedOperator`
- `shared/opgen_test.mbt`（新，10 用例）、`shared/opgen_wbtest.mbt`（新，4 用例）
- `shared/registry.mbt`：`OperatorBatchRequest`
- `core/registry.mbt`：`register_operators` 两阶段原子批量注册；`core/registry_wbtest.mbt`（+6 用例）
- `runtime/opgen_store.mbt`（新）：`generated_scripts_dir`/`generated_script_path`/`save_generated_script`；`runtime/opgen_store_wbtest.mbt`（新，3 用例）
- `backend/router.mbt`：`GenerateOperator`/`BatchRegisterOperator` 路由 + 保留段；**等价重构**（`post_only_route`/`operators_collection_route`/`operator_version_route`/`operator_version_action_route`，`segments[3:]` 尾部模式分派，复杂度 20→≤15）
- `backend/app.mbt`：`decode_opgen_request_from_text`/`decode_operator_batch_from_text`/`dispatch_operator_body`/`handle_operator_route`/`handle_generate_operator`/`handle_register_operators_batch`；**等价重构** `handle_api_route`（18→≤15）
- `backend/router_wbtest.mbt`（+1）、`backend/operator_api_wbtest.mbt`（+3）
- `cmd/main/cli.mbt`：`OperatorGenerateOptions`、`OperatorGenerate`/`OperatorRegisterBatch` 解析/请求/格式化；**等价重构** `format_operator_success_human`（`format_success_human` 16→≤15）
- `cmd/main/cli_wbtest.mbt`（+1）
- `scripts/e2e.sh`：新增「operator generation MVP (0.3.3)」场景
- 文档：`docs/operator-generation.md`（新）、`docs/api.md`、`docs/api-operators.md`、`docs/persistence.md`、`docs/external-adapter.md`、`docs/mcp.md`、`docs/known-issues.md`、`README.mbt.md`、`CHANGELOG.md` [0.3.3]、`roadmap-0.3.md`、`sprints-0.3/sprint-0.3.3.md`、`specs/018/`
- 版本：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt` → 0.3.3；`.mbti` additive（见 verification.md）

## 5. 问题台账（本期相关）

| # | 问题 | 处置 | 状态 |
| --- | --- | --- | --- |
| 40 | CSIV sync verify-failed（第五次复发，S17 记录） | S18 第六次复发（远端 1.4.31 vs 活动根 1.4.27）；doctor PASS 不阻断 | open（minor） |
| 46 | CSIV sync verify-failed 第六次复发（远端 1.4.31 vs 活动根 1.4.27） | 沿用活动根 1.4.27 SKILL.md 完成本轮 | open（minor） |
| 47 | AC7 原「`gen.affix`→`gen.case` 两步流水线」与 DSL 全局唯一输出名规则冲突（`DATA_OUTPUT_DUPLICATE`） | AC7 受控修订：e2e 改为 affix→text.length 两步串联 + 独立 case 流水线；边界写入 CHANGELOG / docs / known-issues；串联能力待后续输出名重命名 | resolved（边界显式登记） |
| 48 | 新增路由/分发/格式化分支使 3 函数复杂度越界（20/18/16） | 等价拆分辅助函数；复测 files=56 functions=744 max=15 violations=0 | resolved |
| 49 | mutation 工具每变异体一次完整 native 测试（实测约 3.2 分钟），`shared/opgen.mbt` 282 候选无法全量 | first-N=16 抽样（与 S17 同量级）并在 verification 显式声明抽样边界；工具侧快测集留待后续 | open（minor） |

## 6. 结论

AC1–AC6、AC8、AC9（除发布结果见 verification）通过；AC7 受控修订通过并登记边界 #47。全门禁绿且相对 0.3.2 基线不降：native +28、业务覆盖 +1.94pp、复杂度违规 0（经拆分）、cΔ WORKTREE 94.29%、真实区间无漂移、e2e exit 0（含新场景）。RELEASE：commit + tag v0.3.3 + 外发 + moon publish（见 `specs/018/verification.md`）。