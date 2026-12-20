# 快速开始（Sprint 6：完整 REST API 与 CLI）

在仓库根目录执行：

## 1. 检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native backend
moon test --deny-warn --target native cmd/main
```

Windows 本地：

```powershell
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd gate
```

Linux / macOS：

```bash
sh scripts/quality.sh test-fast
sh scripts/quality.sh gate
```

## 2. 启动后端并体验 CLI

```bash
# 可选：临时数据目录
export OPFORGE_DATA_DIR=data
moon run backend --target native
```

另开终端：

```bash
# 版本/帮助
moon run cmd/main --target native -- version
moon run cmd/main --target native -- --help

# 默认 server 为 http://127.0.0.1:8080，可用 --server 或 OPFORGE_SERVER 覆盖
moon run cmd/main --target native -- operator list --json
moon run cmd/main --target native -- --json operator get text.length

# 注册示例算子（种子已有 text.length 时可用其他描述符文件）
moon run cmd/main --target native -- operator register --file examples/operators/git_bundle.json

# 流水线校验/保存/列表
moon run cmd/main --target native -- pipeline validate --file examples/pipelines/count_text.json
moon run cmd/main --target native -- pipeline save --file examples/pipelines/count_text.json
moon run cmd/main --target native -- pipeline list --json

# 运行（准备外部输入 data/inputs/raw_text）
printf 'hello world' > data/inputs/raw_text
moon run cmd/main --target native -- run start --pipeline-id pipeline-count-text --run-id demo-run --json
moon run cmd/main --target native -- run get demo-run
moon run cmd/main --target native -- run logs demo-run --offset 0
moon run cmd/main --target native -- run cancel demo-run
```

## 3. 端到端脚本

```bash
sh scripts/e2e.sh
```

脚本会在临时数据目录与临时端口启动后端，使用 CLI 完成注册算子 → 校验 → 保存 → 运行 → 查看状态/日志 → 取消，并在结束时清理。

## 4. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 5. 文档

- 全接口文档：[docs/api.md](../../docs/api.md)
- 执行文档：[docs/execution.md](../../docs/execution.md)
- DSL 文档：[docs/pipeline-dsl.md](../../docs/pipeline-dsl.md)
- 质量报告：`docs/quality/sprint-0.1.6.md`

## 6. 版本

- 目标版本：`0.1.6`
- 发布前：更新 `CHANGELOG.md`、将 `moon.mod` 与 `shared/version.mbt` 的 `OPFORGE_VERSION` 同步为 `0.1.6`，创建 tag `v0.1.6`。
