# Sprint 18（v0.3.3）：算子自动生成 MVP

- 规格包：`specs/018-sprint-0.3.3-operator-generation-mvp/`
- 档位：M（新功能跨包 shared/core/runtime/backend/cmd；可回滚；无持久化格式变更；无库包公开 API 破坏）
- 基线：v0.3.2（`e543610`，tag `v0.3.2`，origin/main=`e543610`）
- 路线图：`roadmap-0.3.md`（Sprint 18；里程碑 M13 算子自动生成）
- 收口日期：2026-12-25

## 交付

1. **模板驱动生成纯函数层**（`shared/opgen.mbt`，新）：
   - 模板目录 `opgen_template_names()` = `text.affix` / `text.case` / `text.repeat` / `text.replace`（确定性顺序），每模板给出槽位 `ParamSpec`、元数据与 Python 行为行；
   - `derive_param_specs(template, decls)`：按槽位顺序合并声明覆盖（`default_value`/`min_value`/`max_value`/`description`），`param_type` 恒取槽位，`required := 默认值缺失`；未知模板 / 非槽位参数 / 重复声明 / 默认值非法 / `min>max` → `VALIDATION_ERROR`；
   - `generate_operator(request, script_dir)`：确定性产出 Python 3 标准库脚本（读 `OPFORGE_INPUT_DIR` 首个普通文件 → 写 `OPFORGE_OUTPUT_DIR/output.txt`）与 `Process` 描述符（`args = [script_path, "--<p>", "{param.<p>}", ...]`）；`id` / `script_name` / `script_dir` / `program` 做路径与占位符注入校验（拒 `..` / NUL / `{` / `}`）；`status=Deprecated` 拒绝；
   - `default_script_name(id)`、`opgen_request_from_json(json)`（容忍缺失 `params`）；新公开类型 `OpGenParamDecl` / `OpGenRequest`（`params` 为非 Optional 数组，`new` 默认 `[]`）/ `GeneratedOperator{ descriptor, template, script_name, script, script_path }`。
2. **原子批量注册**（`core/registry.mbt`）：`register_operators(store, descriptors)` 两阶段（全量校验 + 批内/在库 `id@version` 冲突检查 → 应用；任一失败零写入；Active 同 id 多版本前者废弃、返回 store 终态）；`shared/registry.mbt` 新增 `OperatorBatchRequest{ operators }`。
3. **生成脚本幂等落盘**（`runtime/opgen_store.mbt`，新）：`generated_scripts_dir` / `generated_script_path` / `async save_generated_script`——同内容 `Ok`、不同内容 `CONFLICT`、IO 失败 `INTERNAL_ERROR`；数据目录分隔符归一为 `/`。
4. **HTTP 端点**（`backend`）：
   - `POST /api/v1/operators/generate`：预览 `200 GeneratedOperator`（脚本已落盘、未注册）；`auto_register=true` 经 `mutate_operator_store` RMW 注册 `201`；重复注册 `409`；非法 spec `400` 且无脚本落盘；
   - `POST /api/v1/operators/batch`：成功 `201 Array[OperatorDescriptor]`；空/非法 `400`、冲突 `409` 且原子零写入；
   - `GET` 两者 `405`；保留段 `generate` / `batch` 不可作算子 id。
5. **CLI**（`cmd/main`）：`operator generate --file <spec> [--register] [--json]`（人类输出 `generated operator <id>@<version> template=<t> script=<script_path>`，`--register` 追加 ` registered`）；`operator register-batch --file <batch> [--json]`（`total: N registered` + 每行 `operator <行>`）。
6. **端到端**（`scripts/e2e.sh` 新场景「operator generation MVP (0.3.3)」）：generate+register（affix）→ preview（case/repeat/replace/affix2 未注册且脚本落盘）→ 拼批 → 双 backend 并发 `register-batch` 两批共 4 个生成算子全部在册且无 `.corrupt` → 生成算子流水线运行 Succeeded 与产物内容断言。
7. **收口**：版本三处 0.3.3；CHANGELOG [0.3.3]（Added / Changed / Compatibility / Known boundaries）；roadmap-0.3 Sprint 18 链接；`docs/operator-generation.md`（新）＋ api.md / api-operators.md / persistence.md / external-adapter.md / mcp.md / known-issues.md / README；质量报告；verification.md。

## 验证（详见 specs/018 verification.md）

- `moon check --deny-warn --target all` exit 0；native **355/355**（+28：shared +14、runtime +3、core +6、backend +4、cmd/main +1）；wasm 118/118、wasm-gc 118/118、js 120/120
- 业务覆盖 **84.85%**（4912/5789，+1.94pp）；全仓 5628/6505；复杂度 56 文件/744 函数 max=15 违规 0（首轮 3 处越界已等价拆分，台账 #48）
- cΔ：self-test PASS；WORKTREE **94.29%**（462/490，8 变更文件）PASS；真实区间 v0.2.4..v0.2.5 93.64%（103/110）无漂移 PASS
- e2e exit 0；`.mbti` 仅 additive（新类型/新函数/新 Route/CliOperation 枚举项 + 版本常量）
- 定向变异 `shared/opgen.mbt`：`--max-mutants 40` first-N 抽样（总 282 候选），见 verification.md §定向变异

## 已知边界

- **生成算子不能直接串联**（台账 #47，AC7 受控修订）：流水线 DSL 要求输出数据名全局唯一（`DATA_OUTPUT_DUPLICATE`）而生成脚本固定写 `output.txt`。e2e 以「gen.affix → 内置 text.length」两步串联 + 独立 gen.case 流水线覆盖生成算子端到端与跨步数据绑定；自由串联待后续输出名重命名 / 可配置输出名。
- 生成描述符脚本路径为后端视角的 `<data_dir>/generated/<script_name>`，需绝对 `OPFORGE_DATA_DIR`（与既有外部算子一致）。
- 落盘与注册非原子：注册失败可能留下孤儿脚本；不影响注册表一致性。
- 脚本同名冲突（`a.b` vs `a_b`）内容不同 → `CONFLICT`，不静默覆盖。
- `program` 无生成期白名单，沿用运行时 `OPFORGE_ALLOWED_PROGRAMS`；MCP 不暴露生成端点。