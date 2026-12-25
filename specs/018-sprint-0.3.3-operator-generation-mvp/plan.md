# Sprint 18 (v0.3.3) 计划

## How（实现要点）

### T1 `shared/opgen.mbt`（新文件，纯函数，全目标可编译）

- 类型（`#derive(Eq, Debug, ToJson, FromJson)` + 四条 `pub extend`）：
  - `OpGenParamDecl { name : String; default_value : ParamValue?; min_value : Double?; max_value : Double?; description : String? }`
  - `OpGenRequest { template; id; name; version; category?; modalities?; description?; tags?; status : OperatorStatus?; script_name?; program?; params : Array[OpGenParamDecl]?; timestamp_ms : Int64?; auto_register : Bool? }`
  - `GeneratedOperator { descriptor : OperatorDescriptor; template : String; script_name : String; script : String; script_path : String }`
- 模板表：`fn gen_template(template : String) -> GenTemplate?`，`GenTemplate { name, category, description, tags, modalities, slots : Array[ParamSpec], result_lines : Array[String] }`；`pub fn opgen_template_names() -> Array[String]`（排序：affix, case, repeat, replace）。
- `pub fn derive_param_specs(template, declarations) -> Result[Array[ParamSpec], OpforgeError]`：按 spec §3.2（未知模板/非槽位/重复/合并/required 推导/min≤max/默认值 validate_param_value）。
- `pub fn generate_operator(request, script_dir) -> Result[GeneratedOperator, OpforgeError]`：按 spec §3.3；校验 id/name/version/script_name/script_dir/program/status；`script_path = normalized_dir + "/" + script_name`；`process_command.args = [script_path, "--<p>", "{param.<p>}", ...]`。
- Python 渲染（私有）：`render_script`（骨架 + `python_add_argument(spec)` + `result_lines`）、`python_add_argument`、`py_literal(ParamValue)`、`py_quote(String)`。生成脚本全部用单引号 Python 字符串，避免转义噪声。
- 导出：`pub fn default_script_name(id : String) -> String`（便于测试与文档）。

### T2 `core/registry.mbt` 追加 `register_operators`

```
pub fn[T : OperatorStore] register_operators(store : T, descriptors : Array[@shared.OperatorDescriptor])
  -> Result[Array[@shared.OperatorDescriptor], @shared.OpforgeError]
```
两阶段：空数组→校验错；逐项 `validate_descriptor` + 批内/在库冲突检查（`store.get`）；全部通过后逐项按 `register_operator` 语义应用（Active 废弃同 id 其他 Active + put）；返回值用 `store.get` 取 store 最终状态（批内同 id 双 Active 时前者为 Deprecated）。

### T3 `runtime/opgen_store.mbt`（新文件）

- `pub fn generated_scripts_dir(data_dir : String) -> String`（空 → `generated`；去空后拼接 `/generated`，尾分隔符归一）。
- `pub fn generated_script_path(data_dir, script_name) -> String`。
- `pub async fn save_generated_script(data_dir, script_name, script) -> Result[String, @shared.OpforgeError]`：mkdir recursive（失败→INTERNAL_ERROR）→ 存在则读：相同→Ok；不同→CONFLICT；不存在→write_text（失败→INTERNAL_ERROR）。

### T4 后端

- `shared/registry.mbt` 追加 `OperatorBatchRequest { operators : Array[OperatorDescriptor] }`（ToJson/FromJson + Eq/Debug）。
- `backend/router.mbt`：`Route` 增加 `GenerateOperator`、`BatchRegisterOperator`；`resolve_operator_route` 在通用 id 路由前匹配 `["api","v1","operators","generate"]`/`["api","v1","operators","batch"]`（仅 POST）；id 路由排除这两个保留字；`is_known_path` 增加两段 → 非 POST 得 405。
- `backend/app.mbt`：`handle_api_route` 分发 → `handle_generate_operator(store, body)` / `handle_register_operators_batch(store, body)`；解码函数 `decode_opgen_request_from_text` / `decode_operator_batch_from_text`（复用 `parse_request_json`）。
- `handle_generate_operator`：decode → `ts = request.timestamp_ms ?? @async.now()` → `script_dir = @runtime.generated_scripts_dir(store.data_dir())` → `@shared.generate_operator` → `@core.validate_descriptor` → `@runtime.save_generated_script` → 若 `auto_register == Some(true)`：`@runtime.mutate_operator_store(store, s => @core.register_operator(s, descriptor))` → 201，否则 200。
- `handle_register_operators_batch`：decode → `@runtime.mutate_operator_store(store, s => @core.register_operators(s, req.operators))` → 201。

### T5 CLI（`cmd/main/cli.mbt`）

- `OperatorGenerateOptions { file : String; register : Bool }`；`CliOperation` 增 `OperatorGenerate(OperatorGenerateOptions)`、`OperatorRegisterBatch(String)`。
- `operator_command()` 增 `generate`（options: `--file` required；flags: `--register`）与 `register-batch`（`--file` required）子命令。
- `parse_operator_operation` 新增两分支；`operation_file_path` 新增两分支；`build_operator_http_request` 新增两分支（generate：解析 `OpGenRequest` → `auto_register = Some(options.register)` → 序列化 POST `/api/v1/operators/generate`；register-batch：原文 POST `/api/v1/operators/batch`）。
- `format_success_human` 新增：`format_generated_operator_body`（`generated operator <id>@<version> template=<t> script=<path>` + 可选 ` registered`）；`format_registered_batch_body`（`total: N registered` + 每项 `operator <id>@<version> status=<...>`，复用 `operator_line` 若存在）。

### T6 测试（先 RED）

- `shared/opgen_test.mbt`（blackbox：`@shared.`，新包测试文件自动属于 shared 包的黑盒测试 → 用 `@shared.*` 调用）。
- `shared/opgen_wbtest.mbt`（覆盖私有渲染分支：Int 默认值、Bool/Json/Path/Float 默认值落入 `_` 分支、引号转义、未知模板等）。
- `core/registry_wbtest.mbt` 追加批量注册用例（原子性/冲突/Activ e 废弃/空批/返回值一致性）。
- `runtime/opgen_store_wbtest.mbt`（目录/路径拼接、幂等保存、冲突、mkdir 失败用文件占位）。
- `backend/operator_api_wbtest.mbt` 追加 generate/batch 端点用例（复用 `with_api_server`）。
- `backend/router_wbtest.mbt` 追加两条路由与 405 用例。
- `cmd/main/cli_wbtest.mbt` 追加解析/请求体/格式化用例。

### T7 文档与版本

- 版本三处 → 0.3.3；`CHANGELOG.md` [0.3.3]；`roadmap-0.3.md` Sprint 18 链接；`docs/operator-generation.md`（新）；`docs/api.md`、`docs/api-operators.md`、`docs/persistence.md`（generated/ 布局）、`README.mbt.md` 摘要、`sprints-0.3/sprint-0.3.3.md`、`docs/quality/sprint-0.3.3.md`、`specs/018/verification.md`。
- e2e：`scripts/e2e.sh` 新增「operator generation MVP (0.3.3)」场景（generate+register、preview、双 backend 并发 register-batch、两步流水线运行与产物内容断言）。

## 验证顺序

1. RED：写 shared 测试 → 编译失败（缺文件/符号）记录 `.csiv/s18-red-out.txt` → 写 `shared/opgen.mbt` → GREEN（`moon test -p shared`）。
2. core/runtime/backend/CLI 逐层：测试先行 → 实现 → 单包 `moon test -p <pkg>` 绿。
3. `moon info && moon fmt` → `.mbti` diff 审查；`moon check --deny-warn --target all`。
4. 四目标 test（native `--enable-coverage`）+ `moon coverage analyze > .csiv/s18-cov-after.txt`；`moon coverage report -f summary`；coverage-gate；complexity；cΔ（self-test + WORKTREE + v0.2.4..v0.2.5）。
5. 定向变异：`moon run tools/quality --target native -- mutation --max-mutants N shared/opgen.mbt`（先 `--list`）。
6. e2e 全场景（`sh scripts/e2e.sh`）。
7. 复盘/自迭代/state 定稿；commit + tag v0.3.3 + Git Data API 外发 + `moon publish`；tasks 回写补提交；可视化交付。

## 顺序与依赖

T1 → (T2, T3) → T4 → T5 →（T6 随各层并行）→ T7 → 门禁 → 发布。