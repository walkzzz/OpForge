# 契约：CLI（v0.1.1）

- 入口：`moon run cmd/main --target native -- <args>`
- 可执行名：`opforge`（构建后的可执行文件）

---

## 1. opforge version

输出：

```text
opforge 0.1.1
```

约定：

- 输出到 stdout，末尾换行。
- 退出码：`0`
- 版本号来自 `shared.OPFORGE_VERSION`，与 `moon.mod` 发布版本保持一致（发布清单校验）。

---

## 2. 未知子命令 / 非法参数

示例：`opforge unknown`

约定：

- stdout 无输出。
- stderr 输出用法提示（包含可用命令 `version`）。
- 退出码：`2`

---

## 3. 无参数 / 帮助

约定（Sprint 1 最小实现）：

- 无参数：输出用法到 stderr，退出码 `2`（或按 argparse 默认行为输出帮助）。
- `--help` / `-h`：输出帮助到 stdout，退出码 `0`。

---

## 4. 退出码汇总

| 退出码 | 含义 |
| --- | --- |
| `0` | 成功 |
| `2` | 参数错误/未知子命令 |
| `1` | 其他运行错误（Sprint 1 暂未使用，预留给后续版本） |
