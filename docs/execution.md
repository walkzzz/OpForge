# 执行引擎、数据目录与子进程算子契约（v0.1.5，0.2.1 增补并行调度）

- 对应版本：`0.1.5`（Sprint 5）；并行调度增补：`0.2.1`（Sprint 10）
- 规格包：[specs/005-sprint-0.1.5-execution-engine/spec.md](../specs/005-sprint-0.1.5-execution-engine/spec.md)
- 并行调度规格包：[specs/010-sprint-0.2.1-parallel-scheduling/spec.md](../specs/010-sprint-0.2.1-parallel-scheduling/spec.md)
- 运行 API 契约：[specs/005-sprint-0.1.5-execution-engine/contracts/run-api.md](../specs/005-sprint-0.1.5-execution-engine/contracts/run-api.md)
- 流水线校验与计划：[docs/pipeline-dsl.md](pipeline-dsl.md)

---

## 1. 执行模型

`POST /api/v1/runs` 会：

1. 解析请求体（直接 `PipelineDefinition` 或 `RunRequest` 包装）；
2. 解析流水线（内联 `pipeline` 或从 `{data_dir}/pipelines/<id>.json` 读取 `pipeline_id`）；
3. 使用 Sprint 4 校验器重新校验并生成 `ExecutionPlan`（非法流水线返回 400）；
4. 创建 `RunRecord`（状态 `Pending`）并持久化，随后迁移为 `Running`；
5. 按 `ExecutionPlan.ordered_steps` 顺序执行每个步骤（默认）；当请求携带 `max_parallel_steps > 1` 时按 `parallel_groups` 分层并行执行（见 §1.2）；
6. 每个步骤：准备输入/输出目录并复制数据、执行步骤（内置或子进程）、校验输出、更新 `StepRun` 与 `RunRecord`、追加日志；
7. 全部步骤成功后运行 `Succeeded`；任何不可重试失败标记 `Failed` 并返回记录；取消标记 `Cancelled`。

MVP 为**同步执行**：`POST /api/v1/runs` 等待运行结束后返回最终 `RunRecord`。服务端 async HTTP 可并发处理其他连接，因此另一连接可以在运行期间调用取消 API。

### 1.1 状态机

RunRecord：

```text
Pending --start_run--> Running --finish_run_succeeded--> Succeeded
                         |--finish_run_failed--> Failed
Pending/Running --finish_run_cancelled--> Cancelled
终态（Succeeded/Failed/Cancelled）不可再迁移（返回 CONFLICT）
```

StepRun：

```text
Pending --start_step--> Running (attempts += 1)
Running --complete_step_succeeded--> Succeeded (output_refs, finished_at)
Running --complete_step_failed--> Failed (error, finished_at)
Pending/Running --complete_step_cancelled--> Cancelled
Failed --prepare_step_retry--> Pending (保留 attempts，清空 error/started_at/finished_at)
```

实现见 `core/run_state.mbt`；状态机为纯函数，不进行 IO。

### 1.2 并行分组与并行执行（0.2.1）

`ExecutionPlan.parallel_groups` 是确定性的拓扑分层：group 0 为无上游步骤依赖的步骤，group k 的全部依赖位于更小的层且至少一个依赖位于 k-1 层。组间按层号升序、组内按 `ordered_steps` 相对序；各组两两不相交并覆盖全部步骤。分层由 `core/parallel.mbt` 的最长路径算法计算；`ExecutionPlan::new` 直接构造时默认每步一组（保守顺序分组）。

运行请求可选 `max_parallel_steps`（正整数，默认 1）：

- `<= 1`：走既有串行路径，行为与 0.1.x 完全一致。
- `> 1`：层同步并行执行（`runtime/parallel_executor.mbt`）——层间串行，层内按 `max_parallel_steps` 分批并发（async TaskGroup）。批内任务只做 IO（目录准备、进程/内置执行、日志追加）；**全部 RunRecord 状态迁移由单一所有者在批间顺序应用**（单写者不变量）。

语义与串行一致：

- 失败：层结束后按组内顺序处理失败步骤；可重试（≤`max_retries`）则顺序重试，重试耗尽则运行 `Failed`（取组内顺序首个终态失败），后续层不再启动；同批已启动的步骤允许跑完。
- 取消：进程等待内轮询取消标记，批内运行中的进程都会被终止；运行 `Cancelled`。
- 超时：步骤有效超时 = min(步骤超时, 剩余运行超时)；批前剩余运行超时 ≤0 直接 `Failed(TIMEOUT)`。

已知限制：层尾屏障——批内步骤的状态迁移在整批结束后才落盘，批执行期间轮询看到的批内步骤均为 `Running`；完全异步的事件驱动调度留待后续版本。

---

## 2. 数据目录布局

默认数据目录 `data`（`OPFORGE_DATA_DIR` 可覆盖）：

```text
{data_dir}/
├── operators.json                      # 算子注册表（Sprint 3）
├── inputs/<name>                       # 外部输入文件（流水线步骤的外部输入源）
├── pipelines/<pipeline_id>.json        # 保存的流水线定义（可按 pipeline_id 提交）
└── runs/<run_id>/
    ├── run.json                        # RunRecord（临时文件 + 原子 rename）
    ├── cancel                          # 取消标记文件（存在即请求取消）
    ├── logs/<step_id>.log              # 步骤日志（追加写）
    └── steps/<step_id>/
        ├── input/<input_name>          # 输入文件副本（外部或上游输出）
        └── output/<output_name>        # 输出文件（必须存在且非空）
```

路径组件约束：

- `run_id`、`step_id`、输入/输出数据名、`pipeline_id` 必须是安全组件：非空且仅包含 `[A-Za-z0-9._-]`，不能是 `.` 或 `..`；否则返回 `VALIDATION_ERROR`，防止路径穿越。
- 步骤输入：
  - 数据绑定 `source_step=None` → 从 `{data_dir}/inputs/<input_name>` 读取；
  - `source_step=Some(producer)` → 从上游步骤输出目录 `runs/<run_id>/steps/<producer>/output/<input_name>` 复制。
  - 来源文件不存在 → 步骤失败 `INPUT_MISSING`。
- 步骤输出：每个流水线声明的输出 `<name>` 必须在 `output/` 下存在且大小 > 0，否则 `OUTPUT_EMPTY`（未声明输出或空文件）或 `OUTPUT_MISSING`（文件缺失）。

---

## 3. 内置算子（进程内）

当前内置注册表：

| operator id | 行为 |
| --- | --- |
| `text.length` | 读取步骤第一个输入文件内容（若无输入则读取 `text` String 参数），计算字符数并写入第一个声明的输出文件（十进制字符串） |

- 未注册的内置算子 → `BUILTIN_NOT_FOUND`。
- 内置执行成功/失败日志追加到步骤日志（`builtin text.length: counted N character(s) ...`）。

---

## 4. 子进程算子契约（Process Worker）

`OperatorDescriptor` 可选字段 `process_command`：

```json
{
  "runtime_kind": "Process",
  "process_command": {
    "program": "git",
    "args": ["-C", "{data_dir}/repo", "bundle", "create", "{output_dir}/out.bundle", "--all"]
  }
}
```

`examples/operators/git_bundle.json` 为跨平台示例（不自动种子，需注册）。

### 4.1 无 shell 与 argv

- 执行时只使用 `program + args` 的 argv 数组直接 spawn，**不经过任何 shell**。
- 每个参数独占一个 argv 元素，特殊字符（引号、`$`、`;`、空格等）不会被拆分或解释。
- 程序名若是 shell（`sh`、`bash`、`zsh`、`dash`、`cmd`、`cmd.exe`、`powershell`、`powershell.exe`、`pwsh`、`pwsh.exe`，按路径 base name 大小写不敏感判断）→ 拒绝执行 `PROCESS_SHELL_FORBIDDEN`。
- 工作目录为 `{data_dir}/runs/<run_id>/steps/<step_id>`，必须位于数据目录内：双方经词法规范化（`./`/`.`/`..`/重复分隔符、POSIX 或 Windows 分隔符与驱动器前缀）后比较，`..` 不能逃逸且前缀相似目录（如 `/data2` vs `/data`）不视为子目录，否则 `PROCESS_CWD_FORBIDDEN`。
- 程序为空、含 NUL 或含 `..` 路径组件 → `PROCESS_COMMAND_INVALID`；参数在占位符替换后含 NUL → `PROCESS_COMMAND_INVALID`；描述符缺少 `process_command` → `PROCESS_COMMAND_MISSING`。
- 若设置 `OPFORGE_ALLOWED_PROGRAMS`（逗号分隔 basename，空/未设置不限制），程序 basename 必须在列表中（大小写不敏感并容忍可选 `.exe`），否则 `PROCESS_PROGRAM_FORBIDDEN`。
- 运行失败/取消/开始/结束会输出 stderr 结构化 JSON 日志（`component="runtime"`，含 `run_id` 与错误码），受 `OPFORGE_LOG_LEVEL` 控制。

### 4.2 占位符

对每个参数模板进行占位符替换（不递归替换，只替换模板里的 `{...}`）：

| 占位符 | 值 |
| --- | --- |
| `{data_dir}` | 数据目录 |
| `{input_dir}` | 本步骤输入目录 |
| `{output_dir}` | 本步骤输出目录 |
| `{run_id}` | 运行 id |
| `{step_id}` | 步骤 id |
| `{param.<name>}` | 步骤参数值：String/Path/Enum 原文；Int/Float 十进制；Bool `true`/`false`；Json `stringify` |

- 未知占位符、缺失参数占位符、未闭合 `{` → `PROCESS_TEMPLATE_ERROR`。

### 4.3 环境变量

子进程继承父进程环境（保留 `PATH` 等），并注入：

| 变量 | 含义 |
| --- | --- |
| `OPFORGE_RUN_ID` | 运行 id |
| `OPFORGE_STEP_ID` | 步骤 id |
| `OPFORGE_INPUT_DIR` | 输入目录绝对/数据目录路径 |
| `OPFORGE_OUTPUT_DIR` | 输出目录 |
| `OPFORGE_DATA_DIR` | 数据目录 |
| `OPFORGE_ATTEMPT` | 当前尝试序号（从 1 开始） |

### 4.4 stdout / stderr 与退出码

- stdout 与 stderr 分别重定向到临时文件（避免管道阻塞），进程结束后读取并分块追加到 `logs/<step_id>.log`（标记 `stdout:`/`stderr:`）。
- 退出码 `0` → 步骤进入输出校验；非 `0` → 步骤失败 `EXECUTION_FAILED`，错误消息包含退出码与 stderr 摘要（截断至 200 字符）。
- 进程启动失败（可执行文件不存在等）→ `EXECUTION_FAILED`。

### 4.5 示例：跨平台 git 夹具

`examples/operators/git_bundle.json`：

```json
{
  "program": "git",
  "args": ["-C", "{data_dir}/repo", "bundle", "create", "{output_dir}/out.bundle", "--all"]
}
```

准备：

```bash
mkdir -p data/repo
cd data/repo
git init -q
echo hello > file.txt
git add file.txt
GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@e \
GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@e \
git commit -qm init
cd -
```

失败路径可使用 `git rev-parse --verify definitely-not-a-ref`（非零退出）。

---

## 5. 超时、取消与重试

### 5.1 超时

- `RunRequest.timeout_ms`：步骤级超时（毫秒，> 0）。
- `RunRequest.run_timeout_ms`：运行级总超时（毫秒，> 0）。
- 每个步骤的有效超时 = `min(timeout_ms, 运行剩余时间)`；超时后终止子进程并回收，步骤/运行失败，错误码 `TIMEOUT`。

### 5.2 取消

- `POST /api/v1/runs/{id}/cancel` 在 `{data_dir}/runs/<id>/cancel` 写入标记并返回当前 `RunRecord`。
- 执行器在步骤前和进程轮询（约 10ms）期间检查标记；发现后调用 `Process::cancel()` 并 `wait()` 回收，步骤 `Cancelled`，运行 `Cancelled`，错误码 `CANCELLED`。
- 未开始执行前取消也会在启动检查时生效；已终态运行再次取消为幂等（写入标记并返回当前记录）。

### 5.3 重试

- `RunRequest.max_retries`：首次执行失败后的最大重试次数，默认 0（只执行一次）。
- 每次尝试 `attempts` 递增；失败后若 `attempts <= max_retries`，执行重试迁移并记录 `[attempt N] retrying step '...'` 日志；否则运行失败。
- 取消不会触发重试。

---

## 6. 运行 API 摘要

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| `POST` | `/api/v1/runs` | 提交 `PipelineDefinition` 或 `RunRequest`，同步执行并返回最终 `RunRecord`（200） |
| `GET` | `/api/v1/runs` | 运行列表（按 `created_at` 降序、id 升序） |
| `GET` | `/api/v1/runs/{id}` | 运行详情 |
| `GET` | `/api/v1/runs/{id}/logs?offset=N` | 日志增量 `LogChunk { content, offset, next_offset, eof }` |
| `POST` | `/api/v1/runs/{id}/cancel` | 写入取消标记并返回当前记录 |

`RunRequest` 字段（全部可选）：

```json
{
  "run_id": "run-1",
  "pipeline_id": "saved-pipeline",
  "pipeline": { ... },
  "timeout_ms": 1000,
  "run_timeout_ms": 5000,
  "max_retries": 2
}
```

- `pipeline` 与 `pipeline_id` 至少一个；`pipeline_id` 对应 `{data_dir}/pipelines/<id>.json`。
- `run_id` 省略时自动生成；显式指定且已存在返回 `409 CONFLICT`。
- 无效 JSON / 缺少 pipeline / 选项非法 / 流水线校验失败 → `400 VALIDATION_ERROR`。
- 执行期失败记录在返回的 `RunRecord` 中（仍为 200）。

示例（先准备 `data/inputs/raw_text`）：

```bash
printf 'hello world' > data/inputs/raw_text
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  --data @examples/pipelines/count_text.json
```

---

## 7. 错误码

| 错误码 | 场景 |
| --- | --- |
| `VALIDATION_ERROR` | 请求/选项非法、路径组件不安全、流水线校验失败 |
| `NOT_FOUND` | 运行或保存的流水线/步骤不存在 |
| `CONFLICT` | 重复 `run_id`、非法状态迁移 |
| `TIMEOUT` | 步骤或运行超时 |
| `CANCELLED` | 运行被取消 |
| `EXECUTION_FAILED` | 进程非零退出/启动失败/内置执行失败等 |
| `INPUT_MISSING` | 外部输入或步骤输入文件缺失/读取失败 |
| `OUTPUT_EMPTY` | 步骤未声明输出或输出文件为空 |
| `OUTPUT_MISSING` | 声明的输出文件未产出 |
| `PROCESS_COMMAND_MISSING` | Process 算子缺少 `process_command` |
| `PROCESS_COMMAND_INVALID` | 程序为空/含 NUL/含 `..` 路径组件，或参数含 NUL |
| `PROCESS_SHELL_FORBIDDEN` | 程序名为 shell |
| `PROCESS_PROGRAM_FORBIDDEN` | 程序不在 `OPFORGE_ALLOWED_PROGRAMS` 白名单中 |
| `PROCESS_TEMPLATE_ERROR` | 占位符未知/参数缺失/未闭合 |
| `PROCESS_CWD_FORBIDDEN` | 工作目录不在数据目录下（词法规范化后比较） |
| `BUILTIN_NOT_FOUND` | 未知内置算子 |
| `INTERNAL_ERROR` | 运行记录/存储读写失败或损坏 |

---

## 8. 已知限制与后续

- 0.2.1 起支持层同步并行调度（`max_parallel_steps`，见 §1.2）；完全异步事件驱动调度、异步运行队列与分布式 Worker 留待后续版本。
- 日志目前完整保留在步骤日志文件中；单步骤日志大小上限与截断标记尚未实现。
- 内置算子仅有 `text.length`；更多内置算子与 GPU 能力在后续迭代扩展。
- 进程算子依赖可执行文件存在于 PATH 或显式路径；跨平台命令需按平台提供（例如测试中使用 `git` 与平台长睡眠命令）。
