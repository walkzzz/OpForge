# walkzzz/opforge

opforge 是一个使用 MoonBit 全栈开发的通用异构数据处理算子库与智能编排平台（`0.1.x` 迭代中）。

当前版本（`0.1.5`）：在 `0.1.4` 流水线校验与执行计划基础上实现执行引擎 MVP（运行状态机、顺序执行、内置 `text.length` 与无 shell 子进程 Worker、数据文件传递、超时/取消/重试、日志增量读取）及运行 REST API，执行模型与子进程契约见 [docs/execution.md](docs/execution.md)，DSL 规则见 [docs/pipeline-dsl.md](docs/pipeline-dsl.md)，算子接口见 [docs/api-operators.md](docs/api-operators.md)。

## 快速开始

```bash
# 检查与测试（全 target）
moon check --deny-warn --target all
moon test --deny-warn --target all

# 构建前端并启动后端
moon build frontend --target js
moon run backend --target native

# 浏览器打开 http://127.0.0.1:8080/
# 健康检查：http://127.0.0.1:8080/api/v1/health
# 算子列表（首次启动含内置种子）：http://127.0.0.1:8080/api/v1/operators
# 流水线校验/计划：POST /api/v1/pipelines/validate、/api/v1/pipelines/plan
# 运行流水线：POST /api/v1/runs（外部输入放 data/inputs/，日志 GET /api/v1/runs/{id}/logs）

# CLI 版本
moon run cmd/main --target native -- version
```

也可以使用 Makefile：

```bash
make verify          # check + test
make test-fast       # check + native tests（快速内环）
make coverage        # 覆盖率观测
make complexity      # 圈复杂度门禁（单函数 ≤ 15）
make mutation        # 变异测试（默认 native 路径，前 20 个变异体）
make gate            # verify + coverage + complexity
make build-frontend
make run-backend
make dev             # build frontend + run backend
```

质量工具可以独立运行：

```bash
moon run tools/quality --target native -- complexity --max 15
moon run tools/quality --target native -- mutation --list
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 60
```

## 本地终端脚本

Windows（在项目根目录 PowerShell 或 cmd 执行）：

```powershell
.\scripts\quality.cmd complexity
.\scripts\quality.cmd mutation
.\scripts\quality.cmd mutation --list
.\scripts\quality.cmd coverage
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd gate
.\scripts\quality.cmd all
```

也可以直接运行 PowerShell 脚本（如执行策略受限，使用 `.cmd` 包装即可）：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\quality.ps1 complexity
```

Linux / macOS / Git Bash：

```bash
sh scripts/quality.sh complexity
sh scripts/quality.sh mutation
sh scripts/quality.sh mutation --list
sh scripts/quality.sh coverage
sh scripts/quality.sh test-fast
sh scripts/quality.sh gate
sh scripts/quality.sh all
```

常用参数：

- `--max 15` / `-MaxComplexity 15`：圈复杂度阈值
- `--max-mutants 20` / `-MaxMutants 20`：变异测试抽样数量
- `--min-score 80` / `-MinScore 80`：变异测试最低得分
- `--list` / `-ListMutants`：仅列出变异候选
- `--detailed` / `-DetailedCoverage`：覆盖率输出逐行明细（默认 summary）

## 推送提交与标签

Windows 本地终端（项目根目录）：

```powershell
.\scripts\push.cmd --dry-run   # 先预览待推送提交、标签和 git push --dry-run 结果
.\scripts\push.cmd             # 一次性推送 main 与全部标签（git push origin main --tags）
```

Linux / macOS / Git Bash：

```bash
sh scripts/push.sh --dry-run
sh scripts/push.sh
```

脚本会校验当前分支/远端/工作区，`git fetch` 并检查是否落后远端；落后时会提示先 `git pull --rebase`，不会强推。可用 `--allow-dirty`（需谨慎）、`--remote <name>`、`--branch <name>` 调整行为。

环境变量：

- `OPFORGE_ADDR`：后端监听地址，默认 `127.0.0.1:8080`，示例 `OPFORGE_ADDR=127.0.0.1:9090`。
- `OPFORGE_DATA_DIR`：算子注册表数据目录，默认 `data`（数据文件 `data/operators.json`）。
- `OPFORGE_NO_SEED`：设为 `1`/`true` 时禁止首次空库写入 `examples/operators/` 种子算子。

详细命令见 [quickstart](specs/001-sprint-0.1.1-fullstack-skeleton/quickstart.md)。

## 目录结构

| 目录 | 说明 |
| --- | --- |
| `shared/` | 共享领域模型、协议与版本常量（target 无关） |
| `core/` | 核心业务逻辑：算子注册表、流水线校验与执行计划、运行状态机（纯逻辑，存储接口可注入） |
| `runtime/` | native 运行时适配：注册表/运行记录/日志持久化、内置与子进程执行器、超时/取消/重试 |
| `backend/` | native HTTP API 与静态资源服务 |
| `frontend/` | JS Rabbita Web 界面 |
| `cmd/main/` | 命令行工具 |
| `tools/quality/` | 质量工具：圈复杂度统计与变异测试 |
| `specs/` | SDD 规格包（spec / plan / tasks / contracts） |
| `sprints/` | 各 Sprint 迭代计划 |
| `docs/` | 架构、开发流程、测试系统与质量报告 |

## 开发流程与计划

- 迭代路线图：[roadmap.md](roadmap.md)
- SDD 开发流程：[docs/sdd.md](docs/sdd.md)
- 共享协议文档：[docs/protocol.md](docs/protocol.md)
- 算子 API 文档：[docs/api-operators.md](docs/api-operators.md)
- 流水线 DSL 与校验规则：[docs/pipeline-dsl.md](docs/pipeline-dsl.md)
- 执行模型与子进程契约：[docs/execution.md](docs/execution.md)
- 测试系统规范：[docs/testing-system.md](docs/testing-system.md)
- 架构说明：[docs/architecture.md](docs/architecture.md)
- 当前迭代规格：[specs/005-sprint-0.1.5-execution-engine/spec.md](specs/005-sprint-0.1.5-execution-engine/spec.md)
- 当前质量报告：[docs/quality/sprint-0.1.5.md](docs/quality/sprint-0.1.5.md)
- 变更记录：[CHANGELOG.md](CHANGELOG.md)

## 版本与质量门禁

- 版本节奏：每个 Sprint 对应一个 `0.1.N` 版本（见 [roadmap.md](roadmap.md)）
- 合并/发布门禁：`moon check --deny-warn --target all`、`moon test --deny-warn --target all`、`moon fmt` 无差异
- 质量度量：`moon coverage analyze`、`tools/quality complexity`（单函数 ≤ 15）、`tools/quality mutation`；每 Sprint 产出质量报告