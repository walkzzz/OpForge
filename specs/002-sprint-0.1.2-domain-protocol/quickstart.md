# 快速开始（Sprint 2：共享领域模型与协议）

在仓库根目录执行：

## 1. 类型检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native shared
moon test --deny-warn --target native backend --filter "golden"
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

## 2. 查看协议与黄金样例

- 协议文档：[docs/protocol.md](../../docs/protocol.md)
- 黄金样例：`shared/testdata/*.json`

## 3. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 4. 版本

- 目标版本：`0.1.2`
- 发布前：更新 `CHANGELOG.md`、将 `moon.mod` 与 `shared/version.mbt` 的 `OPFORGE_VERSION` 同步为 `0.1.2`，创建 tag `v0.1.2`。
