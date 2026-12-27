# 算子自动生成（v0.5.0：输出名可配置；0.3.3 MVP 起）

本文档描述模板驱动的算子生成契约：模板目录、参数 schema 推导、生成脚本与描述符、脚本落盘、HTTP API 与 CLI 形态，以及已知边界。对应规格包：0.3.3 为 `specs/018-sprint-0.3.3-operator-generation-mvp/`，0.5.0 输出名扩展为 `specs/022-sprint-0.5.0-opgen-output-name/`。生成的外部进程算子仍遵循 [external-adapter.md](external-adapter.md) 的进程边界协议。

## 1. 概览

```text
OpGenRequest ──derive_param_specs──▶ ParamSpec[]（类型/required/默认值/范围）
             ──resolve_output_name──▶ output_name（缺省 output.txt）
             ──generate_operator───▶ GeneratedOperator{ descriptor, script, script_path, output_name, ... }
             ──save_generated_script（幂等落盘）──▶ <data_dir>/generated/<script_name>
             ──（auto_register=true）@runtime.mutate_operator_store──▶ operators.json
```

- 生成是**纯函数**（`@shared.generate_operator(request, script_dir)`）：同请求两次生成的 `script`、`descriptor`、`script_path`、`output_name` 逐字节一致（除 `timestamp_ms` 由调用方给出）。
- 落盘与注册**非原子**：先幂等落盘脚本，再（可选）经 S16 RMW 入口注册；注册失败仅可能留下孤儿脚本（不影响注册表）。
- 批量注册（`@core.register_operators`）是**两阶段原子**的：先全量校验 + 批内/在库冲突检查，再统一应用；任一项失败零写入；经 `POST /api/v1/operators/batch` 走 RMW（锁内重读）后，跨进程并发批量注册不丢更新。

## 2. 模板目录（确定性顺序：`text.affix`, `text.case`, `text.repeat`, `text.replace`）

`@shared.opgen_template_names()` 返回上述四个名字。

| 模板 | 槽位（`ParamSpec`，`required` 由默认值推导） | 生成脚本行为（写入 `output_name`，默认 `output.txt`） |
| --- | --- | --- |
| `text.affix` | `prefix: String = ""`；`suffix: String = ""` | `prefix + text + suffix` |
| `text.case` | `mode: Enum([upper, lower, title]) = "upper"` | `upper` / `lower` / `title` |
| `text.repeat` | `times: Int`（无默认 → 必填；`1..100`）；`separator: String = "\n"` | `separator.join([text] * times)` |
| `text.replace` | `search: String`（无默认 → 必填）；`replacement: String = ""` | `text.replace(search, replacement)` |

模板元数据：`category = "text"`、`modalities = ["text"]`、`tags = ["text", "generated"]`、`description` 含模板名、`runtime_kind = Process`、`capabilities = {cpu: true, gpu: false}`。

生成脚本（仅 Python 3 标准库）：

- 从 `OPFORGE_INPUT_DIR` 读取首个普通文件（按文件名排序）作为输入文本；
- 把变换结果写入 `OPFORGE_OUTPUT_DIR/<output_name>`（默认 `output.txt`，可由请求 `output_name` 配置）；
- 参数经 `argparse` 接收，由描述符 `process_command.args` 中的 `{param.<name>}` 占位符传入：`args = [<script_path>, "--<p1>", "{param.<p1>}", ...]`；
- `OPFORGE_INPUT_DIR` / `OPFORGE_OUTPUT_DIR` 缺失时打印错误并退出码 2。

## 3. 参数 schema 推导（`derive_param_specs`）

`derive_param_specs(template, decls)` 按槽位顺序合并声明，返回 `Result[Array[ParamSpec], OpforgeError]`：

- 模板未知 → `VALIDATION_ERROR`（消息列出可用模板）；
- 声明非槽位参数 → `VALIDATION_ERROR: parameter '<name>' is not a slot of template '<template>'`；
- 重复声明 → `VALIDATION_ERROR: duplicate parameter declaration '<name>'`；
- `default_value` / `min_value` / `max_value` / `description` 取声明覆盖值（`description` 覆盖为空白视为未覆盖）；`param_type` 恒取槽位类型（声明不能改类型）；
- `required := (合并后 default_value 为 None)`；
- 合并后校验：`min > max` → 错；存在默认值时 `validate_param_value(merged, default)` 必须通过（类型 / 枚举 / 范围）。

## 4. 生成请求（`OpGenRequest`）

| 字段 | 说明 |
| --- | --- |
| `template` | 模板名，必填 |
| `id` / `name` / `version` | 必填；`id` 仅 `[A-Za-z0-9._-]` 且不含 `..`；`name`/`version` 去空白后非空 |
| `category` / `modalities` / `description` / `tags` | 可选覆盖 |
| `status` | 可选；缺省 `Active`；`Deprecated` 拒绝 |
| `script_name` | 可选；缺省由 id 推导：非 `[A-Za-z0-9]` 字符替换为 `_` 再加 `.py`（`@shared.default_script_name`）；显式值仅 `[A-Za-z0-9._-]`、以 `.py` 结尾、不含 `..` |
| `output_name` | 可选；生成脚本写入 `OPFORGE_OUTPUT_DIR` 的文件名，缺省 `output.txt`。显式值必须为 1..128 字符、仅 `[A-Za-z0-9._-]`、不以 `.` 开头且不含 `..`（拒绝路径分隔符、空白、占位符花括号）；非法值返回 `VALIDATION_ERROR` 且不落盘 |
| `program` | 可选；缺省 `python`；非空且不含 NUL / `{` / `}` |
| `params` | 可选（缺省 `[]`）；`OpGenParamDecl[]` 覆盖声明 |
| `timestamp_ms` | 可选；缺省 0（后端处理时填当前 `@async.now()`） |
| `auto_register` | 可选；缺省 `false` |

`script_dir`（后端传入 `<data_dir>/generated`）必须非空、不含 NUL / `{` / `}`、无 `..` 分量；`\` 规范为 `/` 并去尾 `/`。

`@shared.opgen_request_from_json(json)` 在解码时容忍缺失 `params`（注入空数组），非法 JSON 返回 `None`；CLI 与后端解码均使用它。

产物 `GeneratedOperator{ descriptor, template, script_name, output_name, script, script_path }`，其中 `script_path = <normalized script_dir>/<script_name>`，`output_name` 为解析后的最终输出文件名（未指定时 `output.txt`）。旧请求缺少 `output_name` 时 JSON 解码为 `None` 并按默认值生成，脚本内容与 0.4.0 默认脚本一致。

## 5. 脚本落盘（runtime）

| API | 语义 |
| --- | --- |
| `generated_scripts_dir(data_dir)` | `<data_dir>/generated`（输入路径的 `\` 归一为 `/` 并去尾分隔符） |
| `generated_script_path(data_dir, script_name)` | `<generated_scripts_dir>/<script_name>` |
| `async save_generated_script(data_dir, script_name, script)` | 递归建目录；文件已存在且内容相同 → `Ok`（幂等）；内容不同 → `CONFLICT`（两个算子不得静默共享同名脚本）；否则写入；IO 失败 → `INTERNAL_ERROR` |

`<data_dir>/generated/` 为**非 schema 制品目录**：不参与 `SCHEMA_VERSION` 迁移，可重建。

## 6. HTTP API

两个端点都挂在既有算子路由族下，`:id` 通用路由之前拦截保留段 `generate` / `batch`（不能作为算子 id 查询路径段）；`GET` 两者返回 `405`。

### 6.1 `POST /api/v1/operators/generate`

- 请求体：`OpGenRequest`。JSON 语法非法 → `400 INVALID_JSON`；结构不符合 `OpGenRequest` 或字段校验失败（含非法 `output_name`）→ `400 VALIDATION_ERROR` 且**无脚本落盘**。
- 响应 `data = GeneratedOperator` 携带解析后的 `output_name`（缺省 `output.txt`）；客户端可据此声明流水线步骤的输出名。
- 总是先落盘脚本（幂等，见 §5）。
- `auto_register=false` / 缺省 → `200 OK`，`data = GeneratedOperator`（脚本已落盘、**未注册**）。
- `auto_register=true` → 经 `@runtime.mutate_operator_store` 注册 → `201 Created`，`data = GeneratedOperator`；重复注册已存在 `id@version` → `409 CONFLICT`（已生成的脚本保留）。

```bash
curl -X POST http://127.0.0.1:8080/api/v1/operators/generate \
  -H "Content-Type: application/json" \
  -d '{"template":"text.affix","id":"gen.affix","name":"Generated Affix","version":"1.0.0","params":[{"name":"prefix","default_value":["StringValue","["]},{"name":"suffix","default_value":["StringValue","]"]}]}'
```

### 6.2 `POST /api/v1/operators/batch`

- 请求体：`{"operators": [OperatorDescriptor...]}`（`OperatorBatchRequest`）。
- 空数组 → `400 VALIDATION_ERROR`；任一描述符非法 → `400 VALIDATION_ERROR`；批内重复或与在库记录冲突 `id@version` → `409 CONFLICT`；以上均**原子零写入**。
- 成功 → `201 Created`，`data = Array[OperatorDescriptor]`（store 中最终状态；同批 Active 同 id 多版本时前者被废弃）。

## 7. CLI

| 命令 | 请求 | 说明 |
| --- | --- | --- |
| `opforge operator generate --file <spec.json> [--register] [--json]` | `POST /api/v1/operators/generate` | 读本地 spec → 解析 `OpGenRequest`（含可选 `output_name`）→ `--register` 覆盖 `auto_register=true`；`--json` 响应携带 `output_name`；人类可读输出保持 `generated operator <id>@<version> template=<t> script=<script_path>`（`--register` 时追加 ` registered`） |
| `opforge operator register-batch --file <batch.json> [--json]` | `POST /api/v1/operators/batch` | 文件内容原样提交；人类可读输出 `total: N registered` + 每行 `operator <算子行>` |

CLI 沿用纯 HTTP 形态，与既有 `operator` 命令一致。

## 8. 已知边界（诚实声明）

- **默认输出名与直接串联（v0.5.0 起支持配置）**：流水线 DSL 要求输出数据名在整条流水线内全局唯一（`DATA_OUTPUT_DUPLICATE`），而生成脚本默认写 `output.txt`。v0.5.0 新增可选 `output_name`：两个生成算子分别生成 `affix.txt` 与 `case.txt` 时，上游步骤 `outputs` 声明 `affix.txt`、下游 `inputs` 使用 `affix.txt` 并 `outputs` 声明 `case.txt`，即可直接串联（`scripts/e2e.sh` 的 `generated operator direct chaining (0.5.0)` 场景覆盖）。未指定 `output_name` 的旧生成算子仍写 `output.txt`，仍可与可自定义输出名的下游步骤接力，既有流水线无需修改。流水线级输出重命名与自动改名仍不在范围内。
- **脚本路径要求绝对 `OPFORGE_DATA_DIR`**：生成描述符的 `process_command.args[0]` 为后端视角的 `<data_dir>/generated/<script_name>`；若数据目录配置为相对路径（默认 `data`），子进程 cwd 为运行目录，可能找不到脚本。与既有外部算子对绝对脚本路径的要求一致。
- **落盘与注册非原子**：注册失败可能留下孤儿脚本；清理孤儿脚本不在 MVP 范围。
- **脚本同名冲突**：`a.b` 与 `a_b` 推导出同名脚本；内容相同则共享（幂等 `Ok`），内容不同则 `CONFLICT`，不静默覆盖。
- **`program` 无生成期白名单**：沿用运行时 `OPFORGE_ALLOWED_PROGRAMS` / `PROCESS_PROGRAM_FORBIDDEN`。
- **MCP 不暴露生成端点**：MCP 保持只读算子查询，见 [mcp.md](mcp.md)。