# Data Model 010 · delta

## shared.ExecutionPlan（+1 字段）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| parallel_groups | Array[Array[String]] | 拓扑分层分组；组间层号升序、组内按 ordered_steps 相对序；不相交且覆盖全部步骤 |

其余字段不变；`new` 默认每步一组。

## runtime.RunOptions（+1 字段）

| 字段 | 类型 | 默认 | 校验 |
| --- | --- | --- | --- |
| max_parallel_steps | Int32 | 1 | 调用方（API/CLI/MCP）保证 ≥1；引擎对 ≤1 走串行路径 |

## shared.RunRequest（+1 可选字段）

| 字段 | 类型 | 默认 | 校验 |
| --- | --- | --- | --- |
| max_parallel_steps | Int32? | None→1 | Some(v) 且 v≤0 → 422 VALIDATION |

## cmd CliOperation.RunStart（+1 字段）

`max_parallel_steps : Int32?`（--max-parallel-steps）。

持久化数据：无变更（schema_version 策略不变）。