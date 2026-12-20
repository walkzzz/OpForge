# 快速开始（Sprint 5：执行引擎 MVP）

在仓库根目录执行：

## 1. 类型检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native core
moon test --deny-warn --target native runtime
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

## 2. 通过 API 运行示例流水线

示例流水线 `examples/pipelines/count_text.json` 使用种子算子 `text.length`，需要外部输入文件 `data/inputs/raw_text`：

```bash
mkdir -p data/inputs
printf 'hello world' > data/inputs/raw_text

moon run backend --target native
```

```bash
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  --data @examples/pipelines/count_text.json

# 使用返回的运行 id 查询
curl http://127.0.0.1:8080/api/v1/runs
curl http://127.0.0.1:8080/api/v1/runs/<run_id>
curl "http://127.0.0.1:8080/api/v1/runs/<run_id>/logs?offset=0"

# 可选：提交包装请求并指定 run_id / 超时 / 重试
curl -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  -d '{"run_id":"run-demo","pipeline_id":"saved-pipeline","timeout_ms":1000,"max_retries":1}'

# 取消运行（另一个终端/连接）
curl -X POST http://127.0.0.1:8080/api/v1/runs/<run_id>/cancel
```

数据目录默认 `data`，可用 `OPFORGE_DATA_DIR` 覆盖。

## 3. 子进程算子示例

`examples/operators/git_bundle.json` 为跨平台进程算子示例（使用 `git bundle` 在数据目录 `{data_dir}/repo` 创建 bundle 输出）。注册后，可用声明 `{data_dir}/repo` 仓库的流水线运行：

```bash
# 准备一个带提交的仓库
mkdir -p data/repo && cd data/repo && git init -q && echo hello > file.txt \
  && git add file.txt && GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@e GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@e git commit -qm init && cd -
```

## 4. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 5. 文档

- 执行模型与子进程契约：[docs/execution.md](../../docs/execution.md)
- 协议文档：[docs/protocol.md](../../docs/protocol.md)
- 质量报告：`docs/quality/sprint-0.1.5.md`

## 6. 版本

- 目标版本：`0.1.5`
- 发布前：更新 `CHANGELOG.md`、将 `moon.mod` 与 `shared/version.mbt` 的 `OPFORGE_VERSION` 同步为 `0.1.5`，创建 tag `v0.1.5`。
