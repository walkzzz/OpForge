# OpForge 算子与流水线指南

## 算子发现与校验

1. 使用 `list_operators` 按 `category`、`modality`、`status`、`tag`、`keyword` 过滤，并分页获取。
2. 使用 `get_operator` 获取指定 `id`（可带 `version`）的描述与参数 JSON Schema；参数名、类型、必填、默认值、范围与枚举以 Schema 为准。
3. 流水线提交前必须调用 `validate_pipeline` 校验内联对象或 `pipeline_id`。

## 模板生成算子（operator generation）

- 模板：`text.affix`、`text.case`、`text.repeat`、`text.replace`。
- v0.5.0 起 `OpGenRequest` 支持可选 `output_name`（字符串，默认 `output.txt`）：
  - 合法值：1..128 个字符，仅 `[A-Za-z0-9._-]`，首字符不能是 `.`，不能包含 `..`。
  - 生成脚本写入 `os.path.join(output_dir, <output_name>)`，并通过 `GeneratedOperator.output_name` 返回。
  - 两个生成算子使用不同输出名（如 `affix.txt`、`case.txt`）并在步骤 `outputs` 引用对应 `DataRef` 时，可直接串联。
- 旧请求缺失 `output_name`、默认脚本与旧流水线保持兼容；流水线级自动改名/输出重命名不在当前范围。

## 运行与观测

- `run_pipeline` 异步返回 `run_id`；用 `get_run` 轮询至终态。
- 失败时用 `get_run_logs`（可指定 `step_id` 与 `offset`）定位。
- 取消使用 `cancel_run`；运行中步骤会在安全边界响应取消。
- Worker 可通过 `worker_list` 查看存活状态、`worker_heartbeat` 刷新心跳；路由到离线/不存在 Worker 会返回冲突或未找到。

## 常见配方

- 文本清洗链：读取输入 → `text.replace` 替换噪声 → `text.case` 统一大小写 → 输出文件。
- 生成算子直接串联：生成 `gen.chain_affix`（输出 `affix.txt`）与 `gen.chain_case`（输出 `case.txt`），步骤边连接后运行，预期 `[hello]` 变为 `[HELLO]`。
- 参数不确定时先查 `get_operator`，不要猜测参数名或默认值；草案需经 `validate_pipeline` 通过后再运行。