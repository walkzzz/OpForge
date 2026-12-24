# Contracts 010 · 并行调度契约 delta

## ExecutionPlan（shared，输出 additive）

```json
{
  "schema_version": "1.0",
  "pipeline_id": "p",
  "ordered_steps": [ ... ],
  "step_params": { ... },
  "data_bindings": [ ... ],
  "parallel_groups": [["a", "b"], ["c"]]
}
```

- `parallel_groups`：拓扑分层；组间按层号、组内按 ordered_steps 相对序；两两不相交、并集为全部步骤。
- `ordered_steps` 语义不变；按旧方式顺序消费仍然正确。
- `ExecutionPlan::new`（4 参）默认每步一组（保守顺序分组）。

## RunRequest / run API（additive 可选字段）

- `POST /api/v1/runs` body 新增 `max_parallel_steps?: int`（≥1；缺省 1=串行）。
- ≤0 或非整数 → 422 `VALIDATION`（"max_parallel_steps must be a positive integer"）。

## CLI

- `opforge run start --max-parallel-steps <n>`：正整数；非法 → 退出码 2；缺省不传字段。

## MCP run_pipeline

- inputSchema 新增 `max_parallel_steps: {type: integer, minimum: 1}`；参数白名单同步。
- ≤0 → 工具参数错误（isError:true，VALIDATION 形状）。

## 运行语义（并行路径与串行一致）

- 层间串行、层内并发（上限 max_parallel_steps）；同层已启动步骤允许跑完。
- 失败：重试耗尽后 run Failed（组内顺序首个终态失败），后续层不启动。
- 取消/超时：与串行相同（CANCELLED / TIMEOUT）。
- 状态可见性：批内步骤在批结束前保持 Running（层尾屏障，已知限制）。