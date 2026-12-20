# 数据模型：Sprint 5 执行引擎

## 1. 共享模型新增（`shared/execution.mbt`、`shared/operator.mbt`）

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `ProcessCommand` | `program : String`、`args : Array[String]` | 子进程算子命令模板 |
| `OperatorDescriptor.process_command` | `ProcessCommand?` | 可选；旧 JSON 省略时为 `None` |
| `RunRequest` | `run_id?`、`pipeline_id?`、`pipeline?`、`timeout_ms?`、`run_timeout_ms?`、`max_retries?` | 运行提交包装请求（全部可选） |
| `LogChunk` | `run_id`、`offset`、`next_offset`、`content`、`eof` | 日志增量读取响应 |

既有运行模型复用：`RunRecord`（含 `schema_version`、`status`、`steps`、`error`）、`StepRun`（`attempts`、`output_refs`、`error`）、`ErrorSummary`、`RunStatus`。

## 2. 状态机（`core/run_state.mbt`）

### RunRecord 迁移

```text
Pending --start_run--> Running --finish_run_succeeded--> Succeeded
                         |--finish_run_failed--> Failed      (steps 全部 Succeeded 才可成功)
Pending/Running --finish_run_cancelled--> Cancelled
终态（Succeeded/Failed/Cancelled）不可再迁移
```

### StepRun 迁移

```text
Pending --start_step--> Running (attempts += 1)
Running --complete_step_succeeded--> Succeeded (output_refs/finished_at)
Running --complete_step_failed--> Failed (error/finished_at)
Pending/Running --complete_step_cancelled--> Cancelled
Failed --prepare_step_retry--> Pending (保留 attempts，清空 error/started_at/finished_at)
```

非法迁移返回 `CONFLICT`；未知步骤返回 `NOT_FOUND`。

## 3. 数据目录布局

```text
{data_dir}/
├── operators.json                      # Sprint 3 算子注册表
├── inputs/<name>                       # 外部输入文件（PipelineDefinition 输入源）
├── pipelines/<pipeline_id>.json        # 保存的流水线（可按 pipeline_id 提交）
└── runs/<run_id>/
    ├── run.json                        # RunRecord（原子写）
    ├── cancel                          # 取消标记文件
    ├── logs/<step_id>.log              # 步骤日志（追加写，stdout/stderr/事件分块）
    └── steps/<step_id>/
        ├── input/<input_name>          # 本步骤输入文件副本
        └── output/<output_name>        # 本步骤产出文件（必须存在且非空）
```

路径组件必须满足 `[A-Za-z0-9._-]+` 且不能是 `.`/`..`；否则校验失败（防路径穿越）。

## 4. 进程算子契约

`OperatorDescriptor.runtime_kind = Process` 且 `process_command` 提供：

- `program`：直接可执行程序（不得是 shell）；`args`：argv 模板数组。
- 占位符（逐参数替换，不经过 shell）：
  - `{data_dir}`：数据目录；
  - `{input_dir}`：本步骤输入目录；
  - `{output_dir}`：本步骤输出目录；
  - `{run_id}`、`{step_id}`；
  - `{param.<name>}`：步骤参数值字符串（String/Path/Enum 原文，Int/Float 十进制，Bool `true`/`false`，Json `stringify`）。
- 环境变量：`OPFORGE_RUN_ID`、`OPFORGE_STEP_ID`、`OPFORGE_INPUT_DIR`、`OPFORGE_OUTPUT_DIR`、`OPFORGE_DATA_DIR`、`OPFORGE_ATTEMPT`；继承父进程环境（PATH 等）。
- 工作目录：`{data_dir}/runs/<run_id>/steps/<step_id>`，必须位于 `{data_dir}` 内。
- stdout/stderr：重定向到临时文件后读取并追加到步骤日志，不通过管道。
- 退出码 0 成功；非 0 失败 `EXECUTION_FAILED`（消息含退出码与 stderr 摘要）。
- 成功时必须按流水线声明的 `outputs` 在 `{output_dir}` 产出非空文件，否则 `OUTPUT_EMPTY`/`OUTPUT_MISSING`。
- 未知占位符/缺失参数/未闭合占位符 → `PROCESS_TEMPLATE_ERROR`；shell 程序 → `PROCESS_SHELL_FORBIDDEN`；非法工作目录 → `PROCESS_CWD_FORBIDDEN`；命令缺失/非法 → `PROCESS_COMMAND_MISSING`/`PROCESS_COMMAND_INVALID`。

## 5. 内置算子

- `text.length`：读取步骤首个输入文件内容（若无输入则读取 `text` String 参数），字符数为结果，写入首个声明输出文件；日志记录计数信息。
- 客户端提交运行前会重新执行 Sprint 4 校验/计划；仅有效流水线可执行。

## 6. 错误码

| 错误码 | 场景 |
| --- | --- |
| `VALIDATION_ERROR` | 无效请求、路径组件不安全、选项非法、流水线校验失败 |
| `NOT_FOUND` | 运行/保存的流水线/步骤不存在 |
| `CONFLICT` | 重复 `run_id`、非法状态迁移 |
| `TIMEOUT` | 步骤/运行超时 |
| `CANCELLED` | 运行被取消 |
| `EXECUTION_FAILED` | 进程非零退出/启动失败/内置执行写入失败等 |
| `INPUT_MISSING` | 外部输入或步骤输入文件缺失 |
| `OUTPUT_EMPTY` | 未声明输出或输出文件为空 |
| `OUTPUT_MISSING` | 声明的输出文件未产出 |
| `PROCESS_COMMAND_MISSING` | 进程算子缺少 `process_command` |
| `PROCESS_COMMAND_INVALID` | 命令程序为空 |
| `PROCESS_SHELL_FORBIDDEN` | 程序名为 shell |
| `PROCESS_TEMPLATE_ERROR` | 占位符错误 |
| `PROCESS_CWD_FORBIDDEN` | 工作目录越界 |
| `BUILTIN_NOT_FOUND` | 未知内置算子 |
| `INTERNAL_ERROR` | 运行记录/存储读写失败或损坏 |
