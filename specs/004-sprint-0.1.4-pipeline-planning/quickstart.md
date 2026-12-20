# 快速开始（Sprint 4：流水线校验与执行计划）

在仓库根目录执行：

## 1. 类型检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native core
moon test --deny-warn --target native backend
```

Windows 本地终端：

```powershell
.\scripts\quality.cmd test-fast
.\scripts\quality.cmd complexity
```

Linux / macOS：

```bash
sh scripts/quality.sh test-fast
sh scripts/quality.sh complexity
```

## 2. 调用校验与计划 API

```bash
# 启动后端（默认 127.0.0.1:8080，首次空库含种子算子）
moon run backend --target native
```

```bash
curl -X POST http://127.0.0.1:8080/api/v1/pipelines/validate \
  -H "Content-Type: application/json" \
  --data @examples/pipelines/echo_and_count.json

curl -X POST http://127.0.0.1:8080/api/v1/pipelines/plan \
  -H "Content-Type: application/json" \
  --data @examples/pipelines/echo_and_count.json
```

示例流水线位于 `examples/pipelines/echo_and_count.json`，仅使用首次启动的种子算子 `echo` 与 `text.length`。

## 3. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 4. 文档

- 流水线 DSL 与错误码：[docs/pipeline-dsl.md](../../docs/pipeline-dsl.md)
- 协议文档：[docs/protocol.md](../../docs/protocol.md)
- 质量报告：`docs/quality/sprint-0.1.4.md`

## 5. 版本

- 目标版本：`0.1.4`
- 发布前：更新 `CHANGELOG.md`、将 `moon.mod` 与 `shared/version.mbt` 的 `OPFORGE_VERSION` 同步为 `0.1.4`，创建 tag `v0.1.4`。
