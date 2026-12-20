# 验证记录：005 执行引擎 MVP 与 Worker 适配（v0.1.5）

- 规格：[spec.md](spec.md)
- 任务：[tasks.md](tasks.md)
- 对应版本：`0.1.5`
- 质量报告：[docs/quality/sprint-0.1.5.md](../../docs/quality/sprint-0.1.5.md)

## 1. 执行命令与结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（exit 0） |
| `moon check --deny-warn --target all` | 通过（exit 0，零错误零警告） |
| `moon test --deny-warn --target native` | 通过：124/124 |
| `moon test --deny-warn --target wasm` | 通过：53/53 |
| `moon test --deny-warn --target wasm-gc` | 通过：53/53 |
| `moon coverage analyze -- -f summary` | 通过：`shared` 100%；产品包（不含 `tools/quality`）1890/2207（85.6%）；全仓 2123/2601（81.6%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：26 文件、338 函数、max=14、违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：候选 907、抽样 20、击杀 20/20（100%） |
| `moon build frontend --target js` | 通过（回归构建） |

说明：当前验证环境无 `node`，JS target 测试未在本机执行；CI 配置 Node 20。`runtime`/`backend` 仅 native。

## 2. 验收标准逐项核对

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| AC-001 状态机迁移与非法迁移防护 | 通过 | `core/run_state_wbtest.mbt` |
| AC-002 重启后运行记录/日志可查 | 通过 | `runtime/execution_wbtest.mbt`、`backend/run_api_wbtest.mbt` |
| AC-003 损坏/不存在记录错误 | 通过 | `runtime/run_store_wbtest.mbt`（`INTERNAL_ERROR`/`NOT_FOUND`） |
| AC-004 内置 `text.length` 执行与输出 | 通过 | 内置单步运行测试（输出 `5`、日志计数） |
| AC-005 多步数据文件传递 | 通过 | 双步骤链测试（`11` → `2`） |
| AC-006 外部输入缺失 `INPUT_MISSING` | 通过 | 缺失输入运行测试 |
| AC-007 输出空/缺失 `OUTPUT_EMPTY`/`OUTPUT_MISSING` | 通过 | 相同 `git diff` 空输出测试、输出校验代码 |
| AC-008 占位符 argv 展开与特殊字符 | 通过 | `runtime/process_worker_wbtest.mbt`（含 `{data_dir}`、引号/`$`/`;`/空格） |
| AC-009 shell 程序拒绝 | 通过 | `process_worker_wbtest.mbt` 与 `execution_wbtest.mbt`（`PROCESS_SHELL_FORBIDDEN`） |
| AC-010 模板错误与 cwd 白名单 | 通过 | `process_worker_wbtest.mbt`、`execution_wbtest.mbt` |
| AC-011 进程成功/非零退出失败 | 通过 | git bundle 成功、git fail `EXECUTION_FAILED`（含退出码） |
| AC-012 stdout/stderr 日志采集 | 通过 | 日志包含 `stdout:`/`stderr:`；API 日志读取 |
| AC-013 步骤超时 `TIMEOUT` | 通过 | `execution_wbtest.mbt`、API 超时测试 |
| AC-014 运行级超时 | 通过 | `RunOptions.run_timeout_ms` 与 `remaining_run_timeout` 逻辑 + 运行测试 |
| AC-015 取消终止进程并标记 Cancelled | 通过 | `execution_wbtest.mbt` 与 `backend/run_api_wbtest.mbt` 并发取消测试 |
| AC-016 重试次数与日志 | 通过 | `execution_wbtest.mbt`（attempts=3、attempt 日志）、API retry（attempts=2） |
| AC-017 POST `/api/v1/runs` 双形态请求体 | 通过 | 直接 DSL 与 `RunRequest`（含 `pipeline_id`）API 测试 |
| AC-018 运行列表/详情 | 通过 | `backend/run_api_wbtest.mbt` |
| AC-019 日志 offset 增量读取 | 通过 | 运行时与 API 日志 chunk/next_offset/eof 断言 |
| AC-020 取消/非法请求/404/409 | 通过 | API 错误路径测试与路由测试 |
| AC-021 保存的流水线 id | 通过 | `run_api_wbtest.mbt`（`{data_dir}/pipelines/saved-pipeline.json`） |
| AC-022 执行文档一致 | 通过 | `docs/execution.md`、`docs/protocol.md` |
| AC-023 测试稳定、全 target | 通过 | 见第 1 节 |

## 3. 版本与发布

- `moon.mod`：`0.1.5`
- `shared/version.mbt`：`OPFORGE_VERSION = "0.1.5"`、`SCHEMA_VERSION = "1.0"`
- `CHANGELOG.md`：`[0.1.5]` 条目完整
- Tag：`v0.1.5`
- 文档：`docs/execution.md`
- 规格包：`specs/005-sprint-0.1.5-execution-engine/`
