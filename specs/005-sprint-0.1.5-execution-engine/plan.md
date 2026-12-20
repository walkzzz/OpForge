# 技术方案：执行引擎 MVP 与 Worker 适配（v0.1.5）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.5`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.5.md](../../sprints/sprint-0.1.5.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`shared`（全 target）、`core`（全 target，状态机纯逻辑）、`runtime`（native：持久化、进程/内置执行）、`backend`（native API）
- 依赖：`moonbitlang/core/async`、`async/fs`、`async/process`、`json`、`env`
- 质量门禁：复杂度阈值 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 有规格与任务追溯（FR/AC ↔ 实现/测试）
- [x] 状态机位于 `core`（无 IO），持久化/执行位于 `runtime`
- [x] 运行/日志/请求模型位于 `shared`，协议向后兼容（可选字段）
- [x] 禁止 shell：进程适配只构造 argv 数组并拒绝 shell 程序名
- [x] 数据与工作目录校验路径组件，防止路径穿越
- [x] 测试覆盖成功/失败/超时/取消/重试/重启/日志增量
- [x] 文档 `docs/execution.md` 与质量报告任务齐备
- [x] 版本与发布动作符合 `0.1.x` 规则

## 3. 技术决策

### D-001 运行状态机采用纯函数迁移

- 选择：`core/run_state.mbt` 提供 `create_run_record`、`start_run`、`start_step`、`complete_step_*`、`prepare_step_retry`、`finish_run_*`，返回新 `RunRecord` 或 `Result`；非法迁移返回 `CONFLICT`。
- 理由：无 IO 可单测；运行时按迁移函数逐步持久化；终态防护明确。
- 影响：重试通过 `Failed -> Pending` 专用迁移表达，`attempts` 保留。

### D-002 运行持久化与日志布局

- 选择：`{data_dir}/runs/<run_id>/run.json`（临时文件+原子 rename）、`logs/<step_id>.log`（追加写）、`steps/<step_id>/{input,output}`、运行级取消标记 `runs/<run_id>/cancel`；外部输入 `{data_dir}/inputs/<name>`，保存流水线 `{data_dir}/pipelines/<id>.json`。
- 理由：结构清晰可人工检查；日志按步骤顺序拼接即可增量读取；取消标记使并发 HTTP 请求与执行器解耦。
- 影响：路径组件需通过 `is_safe_component` 校验；运行记录/日志损坏返回结构化错误不崩溃。

### D-003 执行器按 `RuntimeKind` 分发

- 选择：内置算子通过函数注册表 `text.length` 执行（读取输入文件或 `text` 参数，写首个输出文件）；`Process` 算子从描述符 `process_command` 解析 argv 并使用 `@process.spawn` 直接执行。
- 理由：满足进程内与子进程两类适配，接口简单；后续可扩展更多 builtin/并行。
- 影响：`OperatorDescriptor` 新增可选 `process_command` 字段，旧描述符缺失时执行失败并给出 `PROCESS_COMMAND_MISSING`。

### D-004 进程执行无 shell 与白名单

- 选择：`program + args` 作为 argv 直接 spawn；支持占位符 `{data_dir}/{input_dir}/{output_dir}/{run_id}/{step_id}/{param.<name>}` 逐参数展开；拒绝 `sh/bash/zsh/dash/cmd/powershell/pwsh` 等程序名；工作目录必须位于数据目录下；环境变量注入 `OPFORGE_RUN_ID/STEP_ID/INPUT_DIR/OUTPUT_DIR/DATA_DIR/ATTEMPT`。
- 理由：避免命令注入；跨平台参数传递稳定；测试可验证特殊字符/空白不被拆分。
- 影响：进程算子作者需通过占位符获取路径/参数，不能依赖 shell 语法。

### D-005 控制：超时/取消/重试

- 选择：进程运行采用 `try_wait` 轮询（10ms），同时检查取消标记与截止时间；超时/取消调用 `Process::cancel()` 并 `wait()` 回收；有效步骤超时取步骤 `timeout_ms` 与运行剩余 `run_timeout_ms` 的较小值；失败时 `attempts <= max_retries` 则进行重试迁移并记录日志。
- 理由：能可靠终止长进程且不阻塞事件循环；取消可通过另一 HTTP 连接写入标记完成。
- 影响：`POST /api/v1/runs` 同步执行返回最终记录；取消请求需在运行中并发发送（客户端可指定 `run_id`）。

### D-006 POST /api/v1/runs 兼容两种请求体与同步语义

- 选择：先尝试按 `PipelineDefinition` 解码，失败再按 `RunRequest` 解码；`RunRequest` 支持 `pipeline`/`pipeline_id`、`run_id`、`timeout_ms`、`run_timeout_ms`、`max_retries`；执行同步返回最终 `RunRecord`。
- 理由：直接提交 DSL 与包装请求均可用；保存的流水线支持按 id 提交；同步返回便于验收与测试。
- 影响：API 处理函数异步等待执行；并发请求由 async server 处理，取消通过文件标记生效。

### D-007 日志与输出校验

- 选择：进程 stdout/stderr 先重定向到步骤临时文件（避免管道阻塞），结束后读取并分块追加到 `logs/<step_id>.log`；输出校验要求声明输出非空、每个输出文件存在且大小 > 0。
- 理由：日志内容完整不丢；输出契约明确，失败可诊断。
- 影响：`GET /api/v1/runs/{id}/logs?offset=` 按步骤顺序拼接日志返回增量 `LogChunk`。

## 4. 项目结构（新增/修改）

```text
shared/execution.mbt          # RunRequest、LogChunk
shared/operator.mbt           # ProcessCommand + OperatorDescriptor.process_command
core/run_state.mbt            # 纯运行状态机
runtime/run_store.mbt         # 运行记录/日志/取消/流水线读取持久化
runtime/process_worker.mbt    # 命令模板解析、占位符、shell/cwd 校验
runtime/executor.mbt          # 顺序执行器、内置/process 适配、超时/取消/重试
backend/router.mbt / app.mbt  # /api/v1/runs* 路由与处理
examples/pipelines/count_text.json
examples/operators/git_bundle.json
docs/execution.md
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| shared | `ProcessCommand`/`RunRequest`/`LogChunk` JSON 往返与兼容 | 单元测试 |
| core | 状态机合法/非法迁移、重试、终态、未知步骤 | 白盒单元测试 |
| runtime | 运行存储往返/损坏/日志 offset/取消标记/流水线读取；命令模板占位符/特殊字符/shell/cwd 拒绝；内置与 git 子进程成功/失败/空输出/策略错误；超时/取消/重试/多步数据传递 | 白盒异步测试（临时目录） |
| backend | `/api/v1/runs` 提交/查询/日志/取消/错误/重启；路由解析与请求体解码 | 进程内 HTTP 集成测试 |
| 全局 | check/test/complexity/coverage/mutation | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| 子进程超时/取消后残留或阻塞测试 | 轮询 `try_wait` + `cancel()` + `wait()`；测试使用长睡眠命令并断言快速结束 |
| 进程管道阻塞 | stdout/stderr 重定向到文件而非管道，结束后读取 |
| 复杂度过高 | 执行循环拆分为 `step_loop_iteration`/`apply_attempt_outcome`/`mark_step_*`/`handle_failed_attempt`/`poll_process`；后端拆分 `handle_run_route` |
| 路径穿越/命令注入 | `is_safe_component` 校验路径组件、shell 程序名拒绝、cwd 白名单、argv 无 shell |
| 测试环境缺少 git 或平台命令 | 测试夹具统一使用 `git`（仓库开发必备）与平台长睡眠命令（Windows ping / Unix sleep），并分支 OS |
| API 同步运行阻塞取消 | async server 并发处理连接，取消通过文件标记与执行器轮询交互 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务文档
2. `shared` 执行模型与 `ProcessCommand` + 测试
3. `core` 状态机 + 测试
4. `runtime` 运行存储、进程模板、执行器 + 测试
5. 后端运行 API、路由与集成测试
6. 文档、质量门禁、质量报告与 v0.1.5 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
