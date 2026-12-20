# 规格：执行引擎 MVP 与 Worker 适配（v0.1.5）

- 规格 ID：`005`
- 对应版本：`0.1.5`（Sprint 5）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.5.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[004 流水线校验与执行计划](../004-sprint-0.1.4-pipeline-planning/spec.md)
- 执行文档：[docs/execution.md](../../docs/execution.md)（实现后补齐）

---

## 1. 背景与问题

Sprint 4 已能静态校验流水线并生成稳定执行计划，但流水线尚不能真正运行：没有运行状态机与持久化运行记录，没有顺序执行器、内置/子进程算子适配、数据文件传递、日志采集，也没有超时、取消与重试控制。运行时无法消费 `ExecutionPlan`。

## 2. 目标

实现运行状态机与持久化、顺序执行器、进程内内置算子（`text.length`）与子进程 Worker 适配（无 shell、argv 数组、占位符展开、环境变量注入、非零退出失败）、数据目录/file 传递与输出校验、日志增量读取、步骤/运行超时、取消与重试，以及运行 REST API 与文档。

## 3. 非目标（Out of scope）

- 并行执行与资源调度
- GPU 调用
- 分布式 Worker
- 跨步骤复杂数据推断

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 流水线使用者 | 提交流水线并查看运行结果 | 得到最终 `RunRecord` 与步骤输出/日志 |
| 算子作者 | 编写子进程算子命令模板 | argv 无 shell 执行，输入输出目录通过占位符/环境变量获得 |
| 运维/开发者 | 超时/取消/重试/重启后查询 | 控制生效、运行记录与日志持久化可查 |
| 维护者 | 排查失败 | 结构化错误码与可读日志 |

## 5. 用户故事

### US-001 运行状态机与持久化（P0）

作为开发者，我希望运行与步骤状态严格遵循迁移规则并持久化，服务重启后可查。

**验收场景**

- **AC-001**：Given `RunRecord`/`StepRun`，When 按合法顺序迁移，Then 状态、时间戳、attempts、输出引用与错误摘要正确写入；非法迁移返回 `CONFLICT`。
- **AC-002**：Given 已完成运行，When 重启服务或重新加载数据目录，Then `GET /api/v1/runs/{id}` 与日志仍可查询。
- **AC-003**：Given 运行记录文件损坏/不存在，Then 分别返回 `INTERNAL_ERROR` / `NOT_FOUND`，服务不崩溃。

### US-002 顺序执行与内置算子（P0）

作为流水线使用者，我希望合法流水线按计划顺序执行内置算子并传递数据文件。

**验收场景**

- **AC-004**：Given 单步骤 `text.length` 流水线，When 提交运行，Then 返回 `Succeeded` 记录，步骤输出文件内容为字符数，日志包含计数信息。
- **AC-005**：Given 两步内置流水线，Then 第一步输出文件被复制到第二步输入目录，第二步读取并产生输出。
- **AC-006**：Given 外部输入文件 `{data_dir}/inputs/<name>` 缺失，Then 步骤失败 `INPUT_MISSING`。
- **AC-007**：Given 步骤未声明输出或输出文件缺失/为空，Then 步骤失败 `OUTPUT_EMPTY`/`OUTPUT_MISSING`。

### US-003 子进程 Worker 适配（P0）

作为算子作者，我希望进程算子按命令模板直接构造 argv 执行，不使用 shell，并能捕获输出、映射非零退出码。

**验收场景**

- **AC-008**：Given 命令模板含占位符 `{data_dir}`/`{input_dir}`/`{output_dir}`/`{run_id}`/`{step_id}`/`{param.<name>}`，When 解析，Then 每个参数作为独立 argv 元素展开，特殊字符与空白不拆分。
- **AC-009**：Given 程序名为 `sh`/`bash`/`cmd.exe`/`powershell`，Then 拒绝执行并返回 `PROCESS_SHELL_FORBIDDEN`。
- **AC-010**：Given 未知占位符/缺失参数/未闭合占位符，Then 返回 `PROCESS_TEMPLATE_ERROR`；Given 工作目录不在数据目录下，Then `PROCESS_CWD_FORBIDDEN`。
- **AC-011**：Given 合法进程命令退出码 0 且产生非空输出文件，Then 步骤成功；Given 退出码非 0，Then 步骤/运行失败 `EXECUTION_FAILED` 且错误可读（含退出码/stderr 摘要）。
- **AC-012**：Given 进程 stdout/stderr，Then 分块追加到该步骤日志文件，可通过日志 API 读取。

### US-004 超时、取消与重试（P0）

作为使用者，我希望长任务可控。

**验收场景**

- **AC-013**：Given 步骤设置 `timeout_ms` 且进程超时，Then 终止子进程、步骤与运行失败，错误码 `TIMEOUT`。
- **AC-014**：Given 运行设置 `run_timeout_ms`，Then 整体运行受限于该时限，超时标记 `TIMEOUT`。
- **AC-015**：Given 运行进行中调用取消 API，Then 终止当前子进程，步骤与运行状态为 `Cancelled`，错误码 `CANCELLED`。
- **AC-016**：Given `max_retries=N` 且失败，Then 最多重试 N 次，`attempts` 记录总尝试次数，日志记录每次尝试与 retry 行。

### US-005 运行 REST API 与日志（P0）

作为 API 使用者，我希望通过 REST 提交/查询/取消运行并增量读取日志。

**验收场景**

- **AC-017**：`POST /api/v1/runs` 接受直接 `PipelineDefinition` 或 `RunRequest`（`pipeline_id`/`pipeline` + 可选 `run_id`/`timeout_ms`/`run_timeout_ms`/`max_retries`），返回最终 `RunRecord`。
- **AC-018**：`GET /api/v1/runs` 返回运行列表；`GET /api/v1/runs/{id}` 返回运行详情。
- **AC-019**：`GET /api/v1/runs/{id}/logs?offset=N` 返回 `LogChunk { content, offset, next_offset, eof }`，按 offset 增量读取。
- **AC-020**：`POST /api/v1/runs/{id}/cancel` 写入取消标记；非法请求体/参数/不存在运行分别返回 400/404；重复 run_id 返回 409。
- **AC-021**：`POST /api/v1/runs` 支持 `{data_dir}/pipelines/<id>.json` 保存的流水线 id。

### US-006 文档与确定性（P1）

作为维护者，我希望执行模型、数据布局、子进程契约与错误码有文档，并可回归验证。

**验收场景**

- **AC-022**：`docs/execution.md` 与实现/测试/示例一致。
- **AC-023**：运行/日志/取消测试稳定，无 Flaky；`moon test` 全 target 通过（JS 测试需 Node）。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | `shared` 增加 `ProcessCommand`/`OperatorDescriptor.process_command`、`RunRequest`、`LogChunk` | P0 | US-002/003/005 |
| FR-002 | `core` 运行状态机：创建记录、run/step 迁移、重试迁移、终态防护，非法迁移 `CONFLICT` | P0 | US-001 |
| FR-003 | `runtime` 运行存储：`runs/<id>/run.json` 原子写、加载/列表、损坏处理、日志追加/增量读取、取消标记、保存流水线加载 | P0 | US-001/005 |
| FR-004 | 顺序执行器：按 `ExecutionPlan.ordered_steps` 执行，准备输入/输出目录并复制 `DataBinding` 数据文件 | P0 | US-002 |
| FR-005 | 内置算子注册表与执行器：`text.length` 读取输入/`text` 参数并写入输出文件 | P0 | US-002 |
| FR-006 | 子进程 Worker：命令模板解析与占位符展开、argv 无 shell、环境变量注入、工作目录白名单、shell 禁止、stdout/stderr 重定向文件并追加日志、非零退出映射失败 | P0 | US-003 |
| FR-007 | 输出校验：空输出声明/缺失文件/空文件失败 `OUTPUT_EMPTY`/`OUTPUT_MISSING` | P0 | US-002 |
| FR-008 | 控制：步骤 `timeout_ms`、运行 `run_timeout_ms`、取消标记终止进程、`max_retries` 重试与日志记录 | P0 | US-004 |
| FR-009 | 后端 API：`POST/GET /api/v1/runs`、`GET /api/v1/runs/{id}`、`GET /api/v1/runs/{id}/logs`、`POST /api/v1/runs/{id}/cancel`，统一 `ApiResponse` 与错误映射 | P0 | US-005 |
| FR-010 | `docs/execution.md` 描述执行模型、数据目录布局、子进程算子契约、错误码与示例 | P1 | US-006 |
| FR-011 | 测试覆盖状态机、内置/子进程成功失败、超时/取消/重试、日志增量、重启恢复、API 端到端与 argv 特殊字符 | P0 | US-001–006 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查/测试零警告 | `moon check/test --deny-warn --target all` 退出码 0（JS 需 Node） |
| NFR-002 | 既有 Sprint 1–4 契约不破坏 | 既有测试继续通过 |
| NFR-003 | 无 shell 调用 | 进程适配仅使用 argv 数组；shell 程序名被拒绝；纯函数测试覆盖特殊字符/空白参数 |
| NFR-004 | 运行记录原子更新与持久化 | 临时文件 + rename；重启后记录/日志可查 |
| NFR-005 | 控制可靠 | 超时/取消在测试时限内终止长进程并结束运行 |
| NFR-006 | 复杂度门禁 | `tools/quality complexity --max 15` 0 违规 |
| NFR-007 | 覆盖率与变异观测 | 新增核心逻辑有单测；变异抽样得分 ≥ 80 |

## 8. 边界与异常场景

- 运行 id/步骤 id/数据名不是安全路径组件 → 校验失败，禁止路径穿越。
- 重复 run_id → `CONFLICT`；不存在的运行 → `NOT_FOUND`；损坏 `run.json` → `INTERNAL_ERROR`。
- 进程可执行文件不存在/启动失败 → 步骤失败 `EXECUTION_FAILED`。
- 进程超时/取消 → 调用进程取消并等待回收，避免残留；错误码 `TIMEOUT`/`CANCELLED`。
- 外部输入 `{data_dir}/inputs/<name>` 缺失 → `INPUT_MISSING`。
- 流程：仅 `Draft` 等算子不可用由 Sprint 4 校验阻止；运行前重新构建计划并校验，非法流水线返回 400 `VALIDATION_ERROR`。
- 日志 offset 非法/负数 → 400；offset 超过总长度返回空内容并 clamp `next_offset`。
- 取消标记在步骤前/运行中生效；运行已终态再取消为幂等写标记并返回当前记录。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-023 全部通过
- [x] 内置与子进程算子成功/失败、超时、取消、重试、日志增量、重启恢复、API 端到端测试通过
- [x] 无 shell 调用；argv 构造特殊字符/空白测试通过
- [x] 全 target check/test 通过、复杂度零违规、质量报告完成
- [x] `docs/execution.md` 与实现一致

## 10. 依赖与假设

- 依赖 Sprint 3 的 `OperatorStore`/`FileOperatorStore`、Sprint 4 的校验器/执行计划与 `shared` 模型。
- 外部输入文件从 `{data_dir}/inputs/<name>` 读取；保存的流水线从 `{data_dir}/pipelines/<id>.json` 读取。
- 子进程算子命令通过 `OperatorDescriptor.process_command` 可选字段声明（向后兼容旧 JSON）。
- 测试夹具使用跨平台可用命令（`git`、平台长睡眠命令），不依赖 shell。

## 11. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| 外部输入从哪里来？ | `{data_dir}/inputs/<name>` | 首步骤可消费外部文件，缺失即 `INPUT_MISSING` |
| 保存的流水线 id 如何解析？ | `{data_dir}/pipelines/<id>.json` | 支持 `pipeline_id` 提交，文件缺失 `NOT_FOUND` |
| 进程算子命令如何声明？ | `OperatorDescriptor.process_command { program, args }` 可选字段 | 旧描述符兼容；缺失时执行失败 `PROCESS_COMMAND_MISSING` |
| 占位符与转义规则？ | `{data_dir}`、`{input_dir}`、`{output_dir}`、`{run_id}`、`{step_id}`、`{param.<name>}`；参数直接作为 argv 元素，无 shell 拆分 | 特殊字符/空白天然安全 |
| 超时/取消如何终止子进程？ | 轮询 `try_wait` + 取消标记/截止时间，调用 `Process::cancel()` 并 `wait()` 回收 | 避免孤儿进程；测试覆盖 |
| 重试次数语义？ | `max_retries=N` 表示首次执行后再重试 N 次；`attempts` 记录总尝试 | 默认 0 表示只执行一次 |
| `POST /api/v1/runs` 同步还是异步？ | MVP 同步执行并返回最终 `RunRecord`；并发请求可取消正在执行的运行（取消标记文件） | API 简单且满足验收；异步队列留后续 |
| 空输出判定？ | 未声明输出、声明输出文件缺失或大小为 0 均失败 | 契约明确，测试覆盖 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.5 实现 | 初版规格，状态机、持久化、执行器、控制与运行 API 落地 |
