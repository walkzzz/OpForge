# Sprint 18 (v0.3.3) 独立验证记录

- 日期：2026-12-25
- 环境：Windows + Git Bash；moon 工具链；证据文件 `.csiv/s18-*.txt`（gitignored）
- 基线：origin/main = e543610（v0.3.2 发布 + S17 tasks 补提交，tag `v0.3.2`）
- 最终门禁电池：`.csiv/s18-final-out.txt`；分项 `.csiv/s18-f-*.txt`；复杂度复测 `.csiv/s18-complexity2.txt`；覆盖率 `.csiv/s18-cov-after.txt` / `.csiv/s18-f-cov-summary.txt`；`.mbti` diff `.csiv/s18-mbti-diff.txt`

## AC 判定

| AC | 判定 | 证据 |
| --- | --- | --- |
| AC1 模板与 schema 推导 | ✅ | `shared/opgen_test.mbt`：`opgen template catalog is deterministic`（4 模板确定性顺序）；`derive_param_specs derives slots and required from defaults`（affix/replace/repeat/case 逐字段类型、required、default、min/max、description）；`derive_param_specs applies declaration overrides`（override default、min/max、`description` 空白视为未覆盖、显式默认使 required 翻转、声明顺序不影响槽位顺序）；`derive_param_specs rejects invalid declarations`（未知模板、非槽位参数、重复声明、默认值类型不匹配/越界、未知枚举、min>max 全部 `VALIDATION_ERROR` 且消息可定位）；`shared/opgen_wbtest.mbt` 私有渲染辅助 4 用例 |
| AC2 生成确定性 | ✅ | `generate_operator builds descriptor script and process command`（descriptor 字段、Process、args 与槽位一一对应、脚本含 `add_argument` 与模板行为行）；`generate_operator is deterministic and honors explicit options`（同请求两次 `script`/`descriptor`/`script_path` 相等、显式 category/modalities/description/tags/script_name/program/timestamp/status 生效）；`generate_operator renders each template`（4 模板渲染）；`generate_operator rejects invalid requests`（id/script_name/script_dir/program/status=Deprecated 等）；`generate_operator default script name derivation and JSON roundtrip`（`default_script_name`、JSON 往返） |
| AC3 落盘幂等与冲突 | ✅ | `runtime/opgen_store_wbtest.mbt`：`generated script path helpers normalize trailing separators`（`data\`→`data/generated`、`\data\ops\`→`/data/ops/generated`、`/`→`/generated`）；`save_generated_script writes then is idempotent and conflicts`（首次写入、同内容 `Ok` 幂等、不同内容 `CONFLICT` 且原文件保留）；`save_generated_script reports mkdir failure as internal error`（目录路径被普通文件占位 → `INTERNAL_ERROR`） |
| AC4 批量注册原子性 | ✅ | `core/registry_wbtest.mbt` 追加 6 用例：`register_operators rejects empty batch`、`is atomic on invalid descriptor`、`is atomic on duplicate inside batch`、`is atomic on conflict with existing store`（均零写入）、`reports final store state for active versions`（同批 Active 同 id 多版本前者废弃、返回终态与 store 一致）、`makes every descriptor visible on success` |
| AC5 后端端点 | ✅ | `backend/router_wbtest.mbt`：`operator generate and batch routes resolve and reject other methods`（POST 解析、GET/PUT/DELETE 405/`is_known_path`、保留段不可作 id）；`backend/operator_api_wbtest.mbt`：`operator generate API previews persists script and auto-registers`（预览 200 未注册、`auto_register=true` 201 且 `GET /operators/{id}` 可读、重复 409、脚本落盘）、`operator generate API rejects invalid specs without writing scripts`（400 且 generated 目录无脚本、非法 JSON）、`operator batch API registers atomically`（201 数组、空/非法 400、冲突 409 且列表数量不变、GET 405）；既有 operator API 测试全绿（backend 55/55） |
| AC6 CLI | ✅ | `cmd/main/cli_wbtest.mbt`：`cli operator generate and register-batch parse build and format`（`operator generate` 解析 `--file`/`--register`/`--json`、请求体 `auto_register` 被 `--register` 覆盖 true/false、人类输出 `generated operator gen.affix@1.0.0 template=text.affix script=…` 与 ` registered` 后缀、`--json` 透传；`operator register-batch` 解析/请求体/人类输出 `total: N registered` + `operator <行>`）；既有 CLI 测试全绿（cmd/main 34/34） |
| AC7 端到端 | ✅（受控修订，台账 #47） | `scripts/e2e.sh` 新场景「operator generation MVP (0.3.3)」：generate+register（`gen.affix` 人类输出断言含 `generated operator gen.affix@1.0.0 template=text.affix` + ` registered`、脚本 `$DATA/generated/gen_affix.py` 落盘、`operator get` 可读 `Process` 与 `{param.prefix}`）；preview（case/repeat/replace/affix2 脚本落盘且 `operator get gen.case` 返回 NOT_FOUND/exit 1）；拼批；双 backend 并发 `register-batch`（A 批人类输出 `total: 2 registered` + 两行，B 批 `--json`）→ 终态 5 个 `gen.*` 全部在册且无 `.corrupt`；流水线：**原 affix→case 两步被 DSL `DATA_OUTPUT_DUPLICATE` 拒绝（实测 valid=false，见 §受控修订）**，改为 `pipeline-gen-affix-count`（`gen.affix` → 内置 `text.length`，外部输入 `hello`，affix 默认 `[`/`]`）校验/保存/运行 Succeeded，`steps/affix/output/output.txt = "[hello]"`、`steps/count/output/stats.txt = "7"`；`pipeline-gen-case`（`gen.case`，默认 `upper`）校验/保存/运行 Succeeded，`output.txt = "HELLO"`；e2e 全程 exit 0（`.csiv/s18-e2e.txt`） |
| AC8 门禁不降 | ✅ | `.csiv/s18-final-out.txt`（最终电池，重构后）：`moon info`/`moon fmt` exit 0；`moon check --deny-warn --target all` exit 0；native **355/355**（基线 327，+28）；wasm **118/118**（基线 98）；wasm-gc **118/118**（基线 98）；js **120/120**（基线 100）；业务覆盖 **4912/5789 = 84.85%** PASS（floor 80；基线 82.91% = 4095/4939，**+1.94pp**）；全仓 **5628/6505**（基线 5077/5921）；复杂度 **56 文件/744 函数 max=15**（runtime/executor.mbt:204）违规 **0**；cΔ self-test PASS、WORKTREE **94.29%（462/490，changed_files=8）** PASS、真实区间 v0.2.4..v0.2.5 **93.64%（103/110）** PASS（无漂移）；e2e exit 0；定向变异见 §定向变异 |
| AC9 版本/文档/发布 | ✅ | 版本 0.3.3 三处（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）；`.mbti` diff 逐条见 §公开接口 diff（additive）；CHANGELOG [0.3.3]（Added/Changed/Compatibility/Known boundaries）；`docs/operator-generation.md`（新）+ api.md / api-operators.md / persistence.md / external-adapter.md / mcp.md / known-issues.md / README；roadmap-0.3 链接；`sprints-0.3/sprint-0.3.3.md`；`docs/quality/sprint-0.3.3.md`；本文件；RELEASE 见 §RELEASE 结果 |

## 受控修订（AC7，台账 #47）

- 现象：首版 e2e 的 `pipeline-gen-affix-case`（`gen.affix` 输出 `output.txt` → `gen.case` 输入 `output.txt`、输出 `output.txt`）在 `pipeline validate` 返回 `valid=false`，错误 `DATA_OUTPUT_DUPLICATE`（step `case`，`outputs.output.txt`: duplicate output data name）。
- 根因：`core/validation.mbt` `collect_output_producers` 要求输出数据名在整条流水线内全局唯一（既有 DSL 契约，`core/validation_wbtest.mbt:528` 钉住），而 `specs/018/spec.md` §4 明确生成脚本固定写 `output.txt`、不做可配置输出名。两者叠加使两个生成算子不可能直接首尾相接。
- 处置（经复核后受控修订，不改 DSL 契约、不扩大本期范围）：e2e 以「生成 `gen.affix` → 内置 `text.length`」两步串联验证生成算子输出被下游消费与值传播（`[hello]` → 7 字符）；独立 `gen.case` 流水线验证值变换（`hello` → `HELLO`）。缺口写入 `specs/018/spec.md` AC7 注记、`CHANGELOG.md`（Changed / Known boundaries）、`docs/operator-generation.md` §8、`docs/known-issues.md`、`sprints-0.3/sprint-0.3.3.md`、本文件。
- 后继：输出名重命名 / 可配置输出名进入 `roadmap-0.3.md` 后续方向（Unreleased Planned），不属于 0.3.3 承诺。

## 过程纠偏（复杂度，台账 #48）

- 首轮电池（重构前）`.csiv/s18-f-complexity.txt`：`backend/router.mbt:94 resolve_operator_route = 20`、`backend/app.mbt:170 handle_api_route = 18`、`cmd/main/cli.mbt:1581 format_success_human = 16`，violations=3。
- 等价拆分（无行为变更，既有 + 新增测试全绿）：`router.mbt` 拆 `post_only_route` / `operators_collection_route` / `operator_version_route` / `operator_version_action_route`，按 `segments[3:]` 尾部模式分派；`app.mbt` 拆 `dispatch_operator_body` / `handle_operator_route`；`cli.mbt` 拆 `format_operator_success_human`。
- 复测 `.csiv/s18-complexity2.txt` 与最终电池：files=56 functions=744 max=15 violations=0。

## 定向变异（`shared/opgen.mbt`）

命令：`moon run tools/quality --target native -- mutation --max-mutants 16 --min-score 100 shared/opgen.mbt`；证据 `.csiv/s18-mut-list.txt`、`.csiv/s18-mutation1.txt`、`.csiv/s18-mut-spot-out.txt`。

| 轮次 | 结果 | 证据 |
| --- | --- | --- |
| 第一轮（工具抽样 first-N 16 / 282） | **14/16 KILLED，2 SURVIVED，0 ERROR，score 87%** | `.csiv/s18-mutation1.txt`：KILLED `:100/:104` `"params"` 键、`:159/:160` 布尔常量、`:176` `== -> !=` 与 `"text.affix"`、`:178/:179/:180/:181` 类别/模态/标签/`"generated"` 字符串、`:185/:187/:193` `prefix`/`""`/`suffix` 槽位常量。SURVIVED：`:182` 默认描述 `"Generated text operator from template text.affix"`、`:190` 槽位默认描述 `"Text prepended to the input"`——均为默认人类可读文案，此前测试未断言这两处默认值（自定义 description 覆盖与 suffix 默认描述已有断言） |
| 第二轮（加固断言 + 单包定向复验） | **2/2 KILLED** | 在 `shared/opgen_test.mbt` 补断言：`derive_param_specs derives slots...` 增加 `affix[0].description == "Text prepended to the input"` / `affix[1].description == "Text appended to the input"`；`generate_operator builds descriptor...` 增加 `descriptor.description == "Generated text operator from template text.affix"`。用 `.csiv/s18-mut-spot.py` 逐条临时改写 `:182`/`:190` 后运行 `moon test --deny-warn --target native -p shared`：两条均 exit 2（KILLED），并逐字节恢复原文件（`.csiv/s18-mut-spot-out.txt`） |

- 抽样边界（台账 #49）：每个变异体需一次完整 native 测试，实测约 3.2 分钟/变异体；282 候选全量约 15 小时。首轮尝试 `--max-mutants 40` 运行 55 分钟仅执行到第 17 个变异体（`:195`），终止后按 `.csiv/s18-mut-list.txt` 恢复该行 `""` 并确认 `grep -c mutated shared/opgen.mbt == 0`，随后以 16 重跑并重跑最终电池。官方工具口径 16 条全量在加固后未再重跑（同 #49 成本）；两条存活已逐条说明并通过加固断言 + 单包定向复验杀死。

## 公开接口 diff（`.csiv/s18-mbti-diff.txt`，全部 additive）

- `shared`：`OPFORGE_VERSION = "0.3.3"`；新增 `default_script_name(String) -> String`、`derive_param_specs(String, Array[OpGenParamDecl]) -> Result[Array[ParamSpec], OpforgeError]`、`generate_operator(OpGenRequest, String) -> Result[GeneratedOperator, OpforgeError]`、`opgen_request_from_json(@json.Json) -> OpGenRequest?`、`opgen_template_names() -> Array[String]`；新增类型 `GeneratedOperator{descriptor, template, script_name, script, script_path}`、`OpGenParamDecl{name, default_value?, min_value?, max_value?, description?}`（`new(String)`）、`OpGenRequest{template, id, name, version, category?, modalities?, description?, tags?, status?, script_name?, program?, params: Array[OpGenParamDecl], timestamp_ms?, auto_register?}`（`new(String, String, String, String)`）、`OperatorBatchRequest{ operators: Array[OperatorDescriptor] }`（`new(Array[OperatorDescriptor])`），均派生 `Eq`/`Debug`/`FromJson`/`ToJson`
- `core`：新增 `register_operators[T : OperatorStore](T, Array[OperatorDescriptor]) -> Result[Array[OperatorDescriptor], OpforgeError]`
- `runtime`：新增 `generated_script_path(String, String) -> String`、`generated_scripts_dir(String) -> String`、`async save_generated_script(String, String, String) -> Result[String, OpforgeError]`
- `backend`：`Route` 新增 `GenerateOperator`、`BatchRegisterOperator`（枚举项 additive）
- `cmd/main`：`CliOperation` 新增 `OperatorGenerate(OperatorGenerateOptions)`、`OperatorRegisterBatch(String)`；新增 `OperatorGenerateOptions{ file: String, register: Bool }`（派生 `Eq`/`Debug`）
- 其余 `.mbti` 无变化；既有公开签名零破坏

## 与 plan 的已知差异

- `specs/018/plan.md` 将 `OpGenRequest.params` 记为 Optional；实现与测试契约为非 Optional `Array[OpGenParamDecl]`（`new` 默认 `[]`），HTTP/CLI 的 JSON 缺失 `params` 由 `@shared.opgen_request_from_json` 注入空数组（测试 `opgen_request_from_json fills missing params and rejects invalid JSON`）。以实现为准，记为受控计划偏差（不改公开类型，避免 Optional 双重空值语义）。

## 硬门与台账

- CSIV 硬门（2026-12-25，`.csiv/s18-gate-out.txt`）：doctor **PASS**（exit 0）；sync_publish auto 第六次 **verify-failed**（远端 1.4.31，活动根 1.4.27，install 落命名空间子目录 `@user_c9c99682/...`）——台账 #46 open（minor，不阻断），本轮流程依据活动根 1.4.27 SKILL.md。
- 本轮新增台账：`.csiv/issues.jsonl` #47（AC7 与 DSL 全局唯一输出名冲突，resolved/受控修订+边界登记）、#48（新增分支致 3 函数复杂度越界，resolved/等价拆分）、#49（mutation 单变异体 ~3.2 分钟致 282 候选无法全量，open/minor，本轮 first-N=16 + 两条存活单包复验）。

## RELEASE 结果

- commit `ad667fbe715c228037c903c450da7edd2ec2c855`（39 文件，parent `e543610`，+3411/-49），tree `92126e25497d9056ec8ac24dc6c2ea4bf4bbef67`；tag `v0.3.3` 指向该提交（`.csiv/s18-commit-out.txt`）。
- 外发（Git Data API，`.csiv/s18-push-out.txt`）：remote main `e543610` == local parent；39 blobs 上传；tree / commit SHA 逐字节一致（`match: True`）；`main -> ad667fb`；`tag v0.3.3 created -> ad667fb`；本地 `origin/main` 同步至 `ad667fb`。首轮外发在 blob 上传遇 `RemoteDisconnected`（网络抖动，无副作用），重试成功。
- `moon publish`（`.csiv/s18-publish-out.txt`）：`Check passed` → 打包校验 → 解包 `moon check` 通过，`Server status: 200 OK`（版本 0.3.3）。
- 复盘（`.csiv/复盘报告.md` / `retro-s18-out.txt`）与自迭代（`.csiv/selfiter-s18-out.txt`）见 §复盘摘要；`state.json` 定稿 S18 DONE / G5_pass / converged。

## 复盘摘要

- `事后复盘.py`（`retro-s18-out.txt`，exit 1 属存在未关问题之正常返回）：49 条 — 0 blocker / **4 major** / 32 minor / 13 nit。4 major = 3 项 S13 历史项（native 408 超时 ×2、GitHub OAuth workflow scope；S14 已判定解决，本期 native 355/355 全绿、Git Data API 外发成功、`moon publish` 200 OK 实证仍在）+ 1 项本期 #47（AC7 与 DSL 全局唯一输出名冲突，已受控修订并登记边界，resolved）。G5 偏差闭环。
- `自我迭代.py`（`selfiter-s18-out.txt`，exit 0）：8 提案（PROP-001..008：经验库 5 条 + doctor guard 2 条 + PowerShell brace group 1 条），**未 `--apply`**，留待用户决定。
- `state.json` 定稿：`current_state=DONE` / `gate=G5_pass` / `retrospective=converged` / `historical_major_resolved=true`；`release.commit=ad667fb…`、`moon_publish=0.3.3 Server status 200 OK`。

## 结论

AC1–AC6、AC8、AC9 全部通过；AC7 按受控修订（#47）通过并登记边界。两轮完整门禁电池（首轮暴露复杂度越界 → 拆分 → 最终电池）全绿；最终值：native 355/355、wasm 118/118、wasm-gc 118/118、js 120/120；业务覆盖 4912/5789=84.85%；复杂度 56 文件/744 函数 max=15 违规 0；cΔ WORKTREE 94.29%、真实区间 93.64% 无漂移；e2e exit 0。