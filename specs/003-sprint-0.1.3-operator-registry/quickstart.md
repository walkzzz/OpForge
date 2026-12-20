# 快速开始（Sprint 3：算子注册表）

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

## 2. 运行后端并体验注册表 API

```bash
# 可选：指定数据目录（默认 data）
export OPFORGE_DATA_DIR=data        # PowerShell: $env:OPFORGE_DATA_DIR="data"
moon run backend --target native
```

首次启动空库会写入种子 `text.length` 与 `echo`（设置 `OPFORGE_NO_SEED=1` 可关闭）。

```bash
curl http://127.0.0.1:8080/api/v1/operators
curl http://127.0.0.1:8080/api/v1/operators/text.length
```

## 3. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 4. 文档

- 接口文档：[docs/api-operators.md](../../docs/api-operators.md)
- 协议文档：[docs/protocol.md](../../docs/protocol.md)
- 质量报告：`docs/quality/sprint-0.1.3.md`

## 5. 版本

- 目标版本：`0.1.3`
- 发布前：更新 `CHANGELOG.md`、将 `moon.mod` 与 `shared/version.mbt` 的 `OPFORGE_VERSION` 同步为 `0.1.3`，创建 tag `v0.1.3`。
