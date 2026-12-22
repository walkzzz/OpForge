# 快速开始（Sprint 7：Rabbita Web 控制台）

## 1. 检查与测试

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native
moon test --deny-warn --target wasm
moon test --deny-warn --target wasm-gc
moon build frontend --target js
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

## 2. 启动后端并打开控制台

```bash
# 终端 1：可选临时数据目录
export OPFORGE_DATA_DIR=data
moon build frontend --target js
moon run backend --target native

# 浏览器打开
# http://127.0.0.1:8080/
```

控制台主流程：

1. 顶部确认健康状态与版本（`0.1.7`）。
2. 算子页查看/筛选算子（种子默认 `text.length`、`echo`），点击查看参数/能力，可对草稿激活或对 Active 废弃。
3. 流水线页：编辑 JSON（默认带简单示例）→ 校验查看 errors/warnings → 保存（同名自动更新）→ 加载已保存流水线。
4. 运行：在流水线页点击运行（内联定义），自动跳转运行详情；或从运行页选择已有运行。
5. 运行详情：查看步骤状态/错误/日志；轮询可暂停/恢复；运行中可取消，终态按钮禁用。
6. 刷新浏览器后列表/详情/日志通过后端重新拉取恢复。

详细手测步骤见 [docs/web-manual-test.md](../../../docs/web-manual-test.md)。

## 3. API 基地址覆盖（联调）

```text
http://127.0.0.1:8080/?api=http://127.0.0.1:9090
```

或页面加载前设置 `globalThis.OPFORGE_API_BASE = "http://127.0.0.1:9090"`；默认使用同源相对路径。

## 4. 质量观测

```bash
moon run tools/quality --target native -- complexity --max 15
moon coverage analyze -- -f summary
moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80
```

## 5. 文档

- 全接口文档：[docs/api.md](../../../docs/api.md)
- Web 手测清单：[docs/web-manual-test.md](../../../docs/web-manual-test.md)
- 质量报告：`docs/quality/sprint-0.1.7.md`
- 规格包：`specs/007-sprint-0.1.7-web-console/`
