# opforge 外部算子适配协议（v0.2.3）

本协议定义非 MoonBit 编写的外部算子（Python、Node、原生可执行程序等）如何接入 opforge：注册为 `Process` 算子，经标准 I/O 契约由引擎以**直接 argv（无 shell）** spawning 执行，并参与流水线校验与并行调度。0.2.3 提供协议文档与首个 **Python 参考包装器**，端到端验证「注册 → 校验 → 并行运行」。

相关文档：执行模型见 [execution.md](execution.md)，REST 接口见 [api.md](api.md)，安全边界见 [security.md](security.md)，并行调度见 [roadmap-0.2.md](../roadmap-0.2.md)。

## 1. 接入模型

外部算子即 `runtime_kind="Process"` 的 `OperatorDescriptor`，其 `process_command` 声明程序与 argv 模板：

```json
{
  "runtime_kind": "Process",
  "process_command": {
    "program": "python",
    "args": ["<ABSOLUTE_PATH>/word_count.py"]
  }
}
```

引擎不关心程序内部用什么语言实现，只约定**进程边界契约**（输入目录、输出目录、环境变量、退出码）。任何遵守该契约的可执行程序都是合法外部算子。

## 2. 进程边界契约

### 2.1 环境变量

引擎为每个外部算子进程注入：

| 变量 | 含义 |
| --- | --- |
| `OPFORGE_INPUT_DIR` | 本步骤输入目录（已 staged 上游输出/数据输入文件） |
| `OPFORGE_OUTPUT_DIR` | 本步骤输出目录（须将声明的输出文件写入此处） |
| `OPFORGE_DATA_DIR` | 数据目录根 |
| `OPFORGE_RUN_ID` | 运行 id |
| `OPFORGE_STEP_ID` | 步骤 id |
| `OPFORGE_ATTEMPT` | 当前重试序号（从 1 起） |

### 2.2 argv 占位符

`process_command.args` 中的模板由运行时展开（`runtime/process_worker.mbt`）：

| 占位符 | 展开为 |
| --- | --- |
| `{data_dir}` / `{input_dir}` / `{output_dir}` | 对应目录路径 |
| `{run_id}` / `{step_id}` | 运行/步骤 id |
| `{param.<name>}` | 步骤参数值（字符串化） |

### 2.3 输入/输出与退出码

- **输入**：步骤 `inputs[].name` 声明的文件被 staged 到 `OPFORGE_INPUT_DIR`；包装器自行读取（参考实现取第一个常规文件）。
- **输出**：步骤 `outputs[].name` 声明的文件必须由包装器写入 `OPFORGE_OUTPUT_DIR`；引擎在执行后做**存在性校验**（`validate_step_outputs`），缺失即 `OUTPUT_MISSING` 失败。首个输出名作为下游可读文本输出。
- **退出码**：`0` = 成功；非 `0` = `EXECUTION_FAILED`（stderr 片段附入错误）。
- **日志**：进程 stdout/stderr 被捕获进运行日志（`run logs`/`get_run_logs` 可读）。
- **超时/取消/重试**：与内置算子一致——步骤级 `timeout_ms`、运行级 `run_timeout_ms`、`max_retries`、取消标记；语义见 [execution.md](execution.md)。

## 3. 安全约束（与内置 Process 算子一致）

- **直接 argv，无 shell**：`sh/bash/cmd/powershell/pwsh` 等被拒绝（`PROCESS_SHELL_FORBIDDEN`）。
- **cwd 限制**：进程工作目录为数据目录内的步骤目录，越界拒绝（`PROCESS_CWD_FORBIDDEN`）。
- **路径卫生**：程序与参数拒绝 NUL 与 `..` 分量（`PROCESS_COMMAND_INVALID`）。
- **可选白名单**：`OPFORGE_ALLOWED_PROGRAMS`（逗号分隔基名）限制可执行程序；缺省不限制。

## 4. 路径可移植性（重要）

`args` 中的脚本路径必须是**目标 OS 可解析的绝对路径**：

- **POSIX**：`/abs/path/word_count.py`。
- **Windows**：`D:/abs/path/word_count.py`（盘符 + 正斜杠）。在 Git Bash 中用 `cygpath -m` 转换；**不要**直接把 MSYS 风格 `/d/...` 传给原生 Windows 解释器——它会被当作相对当前盘符的路径而解析失败（实测 `python.exe: can't open file 'E:\d\...'`）。

示例描述符用 `@ADAPTER_DIR@` 占位符标注脚本目录，部署/e2e 时替换为真实绝对路径（见 `scripts/e2e.sh` 的 `sed` 替换与 `cygpath -m`）。

## 5. Python 参考包装器

`examples/external/python/` 提供仅依赖标准库的参考实现：

| 脚本 | 功能 | 输出 |
| --- | --- | --- |
| `word_count.py` | 词/字符/行统计 | `wc.json` `{words,chars,lines}` |
| `char_count.py` | 字符统计 | `cc.json` `{chars}` |
| `merge_stats.py` | 合并上游 JSON | `merged.json` |

对应算子描述符 `examples/operators/python_{word_count,char_count,merge_stats}.json`，示例流水线 `examples/pipelines/python_parallel.json`（菱形 DAG：`wc`/`cc` 独立并行 → `merge` 汇聚）。

包装器骨架：

```python
import os, sys, json
def main():
    in_dir = os.environ["OPFORGE_INPUT_DIR"]
    out_dir = os.environ["OPFORGE_OUTPUT_DIR"]
    # 1. 从 in_dir 读取输入文件
    # 2. 计算
    # 3. 将声明的输出文件写入 out_dir
    return 0  # 非 0 表示失败
if __name__ == "__main__":
    sys.exit(main())
```

## 6. 端到端流程

```bash
# 注册外部算子（脚本路径替换为绝对路径）
opforge operator register --file python_word_count.json
opforge operator register --file python_char_count.json
opforge operator register --file python_merge_stats.json
# 校验并保存流水线
opforge pipeline validate --file examples/pipelines/python_parallel.json
opforge pipeline save --file examples/pipelines/python_parallel.json
# 并行运行（wc/cc 同组并发，merge 汇聚）
opforge run start --pipeline-id pipeline-python-parallel --max-parallel-steps 2 --json
opforge run get <run_id>
```

`scripts/e2e.sh` 的「external Python adapter protocol」场景自动覆盖上述全流程并断言三个输出文件存在。

## 7. 约束与已知限制

- 流水线步骤须连通：孤立步骤（无入/出边）被校验拒绝（`STEP_ISOLATED`）；并行用菱形/多分量 DAG 表达。
- 外部算子须自行遵守输出契约；引擎只校验输出文件存在性，不校验内容 schema（内容由下游算子/用户负责）。
- 0.2.3 不引入新的持久化格式；`schema_version` 策略不变。跨进程数据目录锁与 schema 迁移框架（C2）见 0.2.4。
- 远程/分布式外部算子、GPU 真实调度仍推迟（见 roadmap-0.2.md Out of scope）。

## 8. 生成的外部算子（v0.3.3）

Sprint 18 起，模板生成的外部算子（`opforge operator generate` / `POST /api/v1/operators/generate`）遵循本节同一进程边界协议：生成脚本从 `OPFORGE_INPUT_DIR` 读首个普通文件、写 `OPFORGE_OUTPUT_DIR/<output_name>`（默认 `output.txt`，v0.5.0 起可配置），参数经 `process_command.args` 的 `{param.<name>}` 占位符传入，程序缺省 `python`。v0.5.0 起两个生成算子可通过不同 `output_name` 直接串联（流水线要求输出数据名全局唯一），未配置输出名的旧生成算子行为不变。详见 [operator-generation.md](operator-generation.md)。