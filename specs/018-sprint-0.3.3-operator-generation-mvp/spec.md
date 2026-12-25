# Sprint 18 (v0.3.3) 规格：算子自动生成 MVP（模板驱动 → schema 推导 → 校验 → RMW 注册）

- task_id: S18-0.3.3-operator-generation-mvp-2026-12-25
- 档位：M（新功能跨包：shared/core/runtime/backend/cmd；可回滚；无持久化格式变更；无库包公开 API 破坏）
- 基线：0.3.2（d3a2d2f + 补 e543610，tag v0.3.2，origin/main=e543610）
- 来源：`roadmap-0.3.md` Sprint 18（里程碑 M13）；`docs/quality/0.2.x-closure.md` §4 候选方向 1（算子自动生成 / 组合子挖掘）。

## 1. 目标（What/Why）

1. **模板驱动算子生成（参数 schema 推导）**：纯函数 `@shared.generate_operator(request, script_dir)`——请求给出模板名 + 元数据 + 参数声明（可只覆盖默认值/约束/描述）；**从模板槽位目录推导出完整 `ParamSpec[]`**（`required := 默认值缺失`；类型由槽位决定不可改；默认值按声明类型校验；`min ≤ max` 且默认值落在约束内；未知/重复参数声明报错），并**按模板生成可运行的 Python 外部算子脚本**（遵循 `docs/external-adapter.md` 进程边界契约：读 `OPFORGE_INPUT_DIR` 首个普通文件 → 写 `OPFORGE_OUTPUT_DIR/output.txt`；参数经 `{param.<name>}` argv 占位符传入），同时产出 `Process` 算子描述符（`process_command.args = [<script_path>, "--p1", "{param.p1}", ...]`）。
2. **校验 → 落盘 → 经 RMW 入口注册**：`POST /api/v1/operators/generate` 生成（纯）→ `@core.validate_descriptor` → 脚本幂等落盘到 `<data_dir>/generated/<script_name>` → 当 `auto_register=true` 时经 `@runtime.mutate_operator_store`（S16 RMW 入口）注册。
3. **批量注册（跨进程无损）**：`@core.register_operators(store, descriptors)` 两阶段原子批量注册（先全量校验 + 批内/在库冲突检查，再应用；任一项失败零写入）；`POST /api/v1/operators/batch` 经 RMW 入口调用；并发批量注册（双 backend、各自锁内重读）不丢更新。
4. **CLI 形态**：`opforge operator generate --file <spec.json> [--register] [--json]`、`opforge operator register-batch --file <batch.json> [--json]`（CLI 沿用纯 HTTP 形态，与既有命令一致）。
5. **端到端可运行**：生成 → 注册 → 流水线校验/保存 → 运行 → 产物内容断言；全门禁绿、四目标测试不降、覆盖不降。

Why：0.2.x 收官的生态主线是「算子自动生成 + 组合子挖掘」；S16 收口了 RMW（程序化批量注册的前置守卫），S17 补齐了 IO 故障传感器。本期交付主线的第一切片：把「手写算子描述符 JSON + 手写外部脚本」变成「模板 + 参数声明 → 推导 schema → 生成脚本与描述符 → 原子批量注册 → 直接可运行」。

## 2. 事实基础（DISCOVER）

- 算子模型（`shared/operator.mbt`）：`OperatorDescriptor{ schema_version, id, name, version, category, modalities, description, tags, runtime_kind, params, capabilities, status, created_at, updated_at, process_command : ProcessCommand? }`；`RuntimeKind::{Builtin, Process}`；`OperatorStatus::{Draft, Active, Deprecated}`；`ProcessCommand{ program, args }`。
- 参数模型（`shared/params.mbt`）：`ParamSpec{ name, param_type : ParamType(String|Int|Float|Bool|Enum([..])|Json|Path), required, default_value : ParamValue?, min_value : Double?, max_value : Double?, description }`；`validate_param_value(spec, value)` 做类型/枚举/数值范围校验；`validate_params` 在流水线校验时检查必填/类型/范围/未知参数，并对缺失参数回退 `default_value`。
- 注册规则（`core/registry.mbt`）：`validate_descriptor`（schema_version/id/name/version 非空；参数名非空、Enum 非空、min ≤ max、参数名不重复）；`register_operator`（校验 + 重复 id@version 冲突 409 + Active 注册时废弃同 id 其他 Active）。
- RMW 入口（S16）：`@runtime.mutate_operator_store(store, mutation : (FileOperatorStore) -> Result[T, OpforgeError])`——进程内锁 + 数据目录锁内重读磁盘 → 同步 closure → 原子写；closure 是**同步**函数（不能直接调用异步 `@fs`）。RMW 失败不落盘（存储内存态由下次 refresh 自愈）。
- 执行链：`build_execution_plan` 用 `fill_step_params` 把 `default_value` 填入计划步骤参数；`runtime/executor.mbt:688` 分流 Builtin/Process；Process 走 `process_worker.resolve_process_command` 展开 `{param.<name>}`（`param_value_to_arg`：String/Enum/Path 原样、Int/Float 十进制、Bool true/false、Json stringify）；**args 中任何 `{...}` 都会被当作占位符解析**；外部输入取自 `<data_dir>/inputs/<name>`（`external_input_path`）；步骤输出存在且非空（`validate_step_outputs`）；进程 cwd 为数据目录内步骤目录（故脚本路径必须可被目标进程直接解析）。
- 现有 Process 外部算子先例：`examples/operators/python_word_count.json`（`process_command.args=[<abs script>]`）+ `examples/external/python/*.py`；e2e 用 `cygpath -m` 转 Windows 绝对路径，并用 `OPFORGE_NO_SEED=1` + 绝对 `OPFORGE_DATA_DIR`（MINGW 下 mktemp `/tmp/...` 传给原生进程时被转换为 `E:/Temp/...` 形式，已实测）。
- HTTP 层：`backend/router.mbt` `resolve_operator_route` 按 `["api","v1","operators", ...]` 段匹配；保留字需在通用 id 路由前拦截（`pipelines` 的 `validate`/`plan` 为先例）；`is_known_path` 决定 405 与 404 的分界；`backend/app.mbt` `handle_api_route` 分发；`read_request_body`（`OPFORGE_MAX_BODY_BYTES` 上限）+ `parse_request_json`（JSON 字符/深度上限）。
- CLI 层（`cmd/main/cli.mbt`）：纯 HTTP 客户端（`CliOperation` → `CliHttpRequest`）；`operation_file_path` 读本地文件；`format_success_human` 人类可读输出；`http_response_policy.format_http_response` 统一 2xx/非 2xx 与 exit code。
- 后端 `FileOperatorStore::data_dir()` 可取数据目录；数据目录当前布局：`operators.json`、`pipelines/`、`runs/`、`workers.json`、`inputs/`、`.opforge.lock`；本期新增 `generated/`（生成脚本目录，非 schema 数据）。
- 种子：`OPFORGE_NO_SEED=1` 时不播种；`FileOperatorStore::empty(dir)` 用于测试。
- 测试助手：`backend/operator_api_wbtest.mbt` 的 `with_api_server(store, run)` 起真实本地 HTTP 服务；`cmd/main/cli_wbtest.mbt` 直接测 parse/request builder/formatter。

## 3. 设计（What，非 How 细节）

### 3.1 模板目录（4 个，确定性顺序：affix, case, repeat, replace）

| 模板 | 槽位（ParamSpec，`required` 由默认值推导） | 生成脚本行为（`output.txt`） |
| --- | --- | --- |
| `text.affix` | `prefix: String = ""`；`suffix: String = ""` | `prefix + text + suffix` |
| `text.case` | `mode: Enum([upper, lower, title]) = "upper"` | upper/lower/title |
| `text.repeat` | `times: Int`（无默认→必填，1..100）；`separator: String = "\n"` | `separator.join([text] * times)` |
| `text.replace` | `search: String`（无默认→必填）；`replacement: String = ""` | `text.replace(search, replacement)` |

模板元数据：category `text`、modalities `["text"]`、tags `["text","generated"]`、description 含模板名。

### 3.2 schema 推导规则（`derive_param_specs(template, declarations)`）

- 模板未知 → `VALIDATION_ERROR`（消息列出可用模板）。
- 声明了槽位目录之外的参数名 → `VALIDATION_ERROR: parameter '<name>' is not a slot of template '<template>'`。
- 重复声明 → `VALIDATION_ERROR: duplicate parameter declaration '<name>'`。
- 每个槽位（按槽位顺序）合并：`default_value / min_value / max_value / description` 取声明覆盖值（声明缺省则用槽位值；`description` 覆盖为空白视为未覆盖）；`param_type` 恒取槽位类型（声明不能改类型）；**`required := (合并后 default_value 为 None)`**。
- 合并后校验：`min > max` → 错；有默认值 → `validate_param_value(merged, default)` 必须通过（类型/枚举/范围）。

### 3.3 `generate_operator(request, script_dir)`

- 请求字段：`template`（必填）、`id`、`name`、`version`（必填）、`category?`、`modalities?`、`description?`、`tags?`、`status?`（缺省 `Active`；`Deprecated` 拒绝）、`script_name?`（缺省由 id 推导：非 `[A-Za-z0-9]` 字符替换为 `_` + `.py`）、`program?`（缺省 `python`）、`params?`（`OpGenParamDecl[]`）、`timestamp_ms?`（缺省 0；后端缺省填 `@async.now()`）、`auto_register?`（缺省 false）。
- 校验：`id` 只允许 `[A-Za-z0-9._-]` 且不含 `..`；`name`/`version` 去空白后非空；`script_name` 只允许 `[A-Za-z0-9._-]`、以 `.py` 结尾、不含 `..`；`script_dir` 非空、不含 NUL/`{`/`}`（占位符语法）、无 `..` 分量，`\` 规范为 `/` 且去尾 `/`；`program` 非空且不含 NUL/`{`/`}`。
- 产物 `GeneratedOperator{ descriptor, template, script_name, script, script_path }`：
  - `descriptor = { schema_version: SCHEMA_VERSION, id, name, version, category, modalities, description, tags, runtime_kind: Process, params: 推导结果, capabilities: {cpu:true,gpu:false}, status, created_at/updated_at: ts, process_command: { program, args: [script_path, "--<p>", "{param.<p>}", ...] } }`；
  - `script_path = <normalized script_dir>/<script_name>`；
  - `script` = Python 3 脚本（仅标准库）：`parser.add_argument('--<p>', ...)` 按推导后的 `ParamSpec` 生成（`type=int` / `choices=[...]` / `default=<py_literal>` 或 `required=True`），读 `OPFORGE_INPUT_DIR` 首个普通文件（按文件名排序），写 `OPFORGE_OUTPUT_DIR/output.txt`，退出码 0/2。

### 3.4 落盘（runtime）

- `generated_scripts_dir(data_dir)` → `<data_dir>/generated`；`generated_script_path(data_dir, script_name)`。
- `async save_generated_script(data_dir, script_name, script) -> Result[String, OpforgeError]`：mkdir recursive → 若文件已存在：内容相同 → `Ok`（幂等）；内容不同 → `CONFLICT`（两个算子不得静默共享同名脚本）；否则 write_text；IO 失败 → `INTERNAL_ERROR`。

### 3.5 API

- `POST /api/v1/operators/generate`：body `OpGenRequest`；**总是**落盘脚本（幂等）；`auto_register=false`/缺省 → `200 OK` `GeneratedOperator`（未注册）；`auto_register=true` → 经 RMW 注册 → `201 Created` `GeneratedOperator`（注册失败返回对应错误：409 冲突 / 400 校验）。请求体解码失败 400 `INVALID_JSON`/`VALIDATION_ERROR`。
- `POST /api/v1/operators/batch`：body `{"operators": [OperatorDescriptor...]}`；空数组 → 400 `VALIDATION_ERROR`；任一描述符非法或批内/在库重复 id@version → 400/409 且**零写入**；成功 → `201 Created` data=`Array[OperatorDescriptor]`（store 中最终状态）。
- 既有路由零变更；`GET /api/v1/operators/generate|batch` → 405。

### 3.6 CLI

- `opforge operator generate --file <spec.json> [--register] [--json]`：读 spec → 解析为 `OpGenRequest` → 以 `--register` 覆盖 `auto_register` → `POST /api/v1/operators/generate`；人类可读：`generated operator <id>@<version> template=<t> script=<script_path>`（`--register` 时追加 ` registered`）。
- `opforge operator register-batch --file <batch.json> [--json]`：文件内容原样 `POST /api/v1/operators/batch`；人类可读：`total: N registered` + 每行 `operator <id>@<version> ...`（复用既有算子行格式）。

## 4. 不在范围（Out of Scope）

- 不做任意代码模板（用户自定义脚本模板 / 代码注入面）；不做 AI 生成；不做模板参数外的自由 Python 表达式。
- 不做 MCP 新工具（`docs/mcp.md` 注明暂不暴露；MCP 只读契约不变）。
- 不做生成算子的 `output.txt` 文件名自定义（固定约定，写入文档）；不做 `program` 白名单校验（沿用运行时 `PROCESS_PROGRAM_FORBIDDEN`/`OPFORGE_ALLOWED_PROGRAMS`）。
- 不做批量「生成 + 注册」复合端点（批量注册接收已生成描述符；生成响应自带 descriptor 可拼批）。
- 不改持久化 schema（`operators.json` 不变，`SCHEMA_VERSION` 仍 1.0）；`generated/` 为非 schema 制品目录（可重建，不参与迁移）。
- 不改既有 `register_operator` 单条语义与既有 HTTP/CLI 契约。

## 5. 验收标准（AC，可证伪）

- AC1（模板与 schema 推导）：4 模板各自默认推导结果逐字段断言（类型/required/default/min/max/description）；覆盖声明生效（override default、override min/max、required 由无默认→有默认翻转）；错误族：未知模板、非槽位参数、重复声明、类型不匹配默认值、默认值越界、min>max、未知枚举默认值——全部 `VALIDATION_ERROR` 且消息可定位。
- AC2（生成确定性）：同请求两次生成字节相同（script/descriptor/script_path）；`id` 非法字符/`..`、`script_name` 非法、`script_dir` 含 `{`/`..`/空、`program` 空、`status=Deprecated` → `VALIDATION_ERROR`；生成脚本含推导后的 `add_argument` 行与模板行为行；`process_command.args` 与参数槽位一一对应。
- AC3（落盘幂等与冲突）：同内容重复保存 `Ok`；不同内容同名 → `CONFLICT`；目录不可建（占位）→ `INTERNAL_ERROR`（台账记录如不可稳定制造）。
- AC4（核心批量注册原子性）：`register_operators` 空批 → 校验错；含非法描述符 → 零写入；批内重复 id@version → 零写入；与库内已有冲突 → 零写入；Active 批内同 id 多版本 → 前者被废弃、返回值与 store 最终态一致；成功批 → 全部可见。
- AC5（后端端点）：`POST /api/v1/operators/generate` 预览 200（脚本已落盘、未注册）；`auto_register=true` 201（已注册且可在 `GET /api/v1/operators/{id}` 读到）；重复注册 409；非法 spec 400 且无脚本落盘；`POST /api/v1/operators/batch` 201/400/409 与原子性（失败后列表数量不变）；`GET generate|batch` 405；既有 operator API 测试全绿（零回归）。
- AC6（CLI）：`operator generate` 解析/请求体（`auto_register` 被 `--register` 覆盖为 true/false）/人类输出/`--json` 透传；`operator register-batch` 同上；既有 CLI 测试全绿。
- AC7（端到端）：e2e 新增场景：generate+register（affix）→ preview（case/repeat/replace/affix2，未注册）→ 拼批 → 双 backend 并发 `register-batch` 两批共 4 个生成算子全部在册且无 `.corrupt` → 两步流水线（affix→case，外部输入 `hello`）校验/保存/运行 Succeeded → 产物 `output.txt` 内容为 `[HELLO]`。
  - **受控修订（2026-12-25，台账 #47）**：原「affix→case 两步」与流水线 DSL 的全局唯一输出数据名规则（`DATA_OUTPUT_DUPLICATE`）冲突——生成脚本固定写 `output.txt`，两个生成算子无法直接串联。经实测定位后修订为：① 生成 `gen.affix` → 内置 `text.length` 两步串联（外部输入 `hello`，参数前缀 `[` / 后缀 `]`），校验/保存/运行 Succeeded，`steps/affix/output/output.txt = "[hello]"`、下游 `steps/count/output/stats.txt = "7"`；② 独立生成 `gen.case` 流水线（外部输入 `hello`）运行 Succeeded，`output.txt = "HELLO"`。串联能力缺口登记为已知边界并进入 CHANGELOG / `docs/operator-generation.md` §8 / `docs/known-issues.md`。
- AC8（门禁不降）：`moon check --deny-warn --target all` exit 0；native/wasm/wasm-gc/js 测试数不降（native ≥ 327、wasm ≥ 98、wasm-gc ≥ 98、js ≥ 100）；业务覆盖 ≥ 82.91%（4095/4939）；复杂度 max ≤ 15 违规 0；cΔ self-test PASS / WORKTREE ≥ 80% / 真实区间无漂移；e2e exit 0；定向变异（新增核心纯文件）100% 或存活逐条说明。
- AC9（版本/文档/发布）：版本 0.3.3 三处；`.mbti` diff 逐条列出（新增类型/函数）；CHANGELOG [0.3.3]（Added/Changed/Compatibility/Known boundaries）；docs：api.md、api-operators.md、persistence.md（generated/）、external-adapter.md 或新增 `docs/operator-generation.md`、roadmap-0.3 链接、sprints-0.3/sprint-0.3.3.md、docs/quality/sprint-0.3.3.md、specs/018/verification.md；commit + tag v0.3.3 + 外发 + `moon publish` 200 OK；复盘/自迭代/state 收口。

## 6. 风险与回退

- **生成脚本的路径与占位符**：`{`/`}`/`..`/NUL 在 `script_dir`/`program`/`script_name` 一律拒绝（运行时 `substitute_argument` 会把 `{...}` 当占位符；`validate_process_invocation` 拒 `..`）。脚本路径为相对（默认数据目录 `data`）时进程 cwd 不同导致找不到脚本——文档声明边界：生成算子请用绝对 `OPFORGE_DATA_DIR`（与既有外部算子对绝对脚本路径的要求一致）。
- **脚本落盘与注册非原子**：先落盘（幂等）后注册；注册失败仅留孤儿脚本，不影响注册表；文档声明。
- **Windows 路径**：`script_dir` 反斜杠规范为正斜杠；MINGW 下 `OPFORGE_DATA_DIR` 传入原生进程时自动转换为 `X:/...`（已实测）。
- **脚本同名冲突**：`a.b` 与 `a_b` 推导出同名脚本——内容相同（同模板同参数）则共享；不同则 `CONFLICT`（不静默覆盖）。
- **复杂度/覆盖**：生成器为纯函数、单模板表 + 通用 Python 参数行生成；新增文件均纳入定向变异与 cΔ WORKTREE 检查。
- 回退：删除 `shared/opgen.mbt`、`runtime/opgen_store.mbt`、新增 CLI/API 分支与路由即回 0.3.2 行为；无数据格式变更。