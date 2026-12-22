# 性能基线（0.1.9）

本文档记录 Sprint 9 的可重复性能基线。对应工具：`tools/perf/main.mbt`。

## 1. 如何复现

```bash
moon run tools/perf --target native
```

- 运行在 `@fs.tmpdir(prefix="opforge-perf-")` 临时目录，结束后 best-effort 清理；
- 不依赖网络与外部数据；
- 输出为单个 JSON 对象（stdout），运行/完成日志为 stderr 结构化 JSON 行；
- 结果为单次运行观测值，受机器负载/文件系统影响，仅作基线与回归对比，不做硬阈值门禁。

## 2. 固定样例

| 场景 | 样例 | 迭代 | 指标 |
| --- | --- | --- | --- |
| 注册表列表 | 内存注册表 1000 个算子（category=`bench`），过滤 category=`bench`、`page_size=100` | 50 | 总耗时/平均毫秒 |
| 注册表关键词查询 | 同一注册表 `keyword="op-500"` | 100 | 总耗时/平均毫秒 |
| 100 步流水线计划 | 100 个 `text.length@1.0.0` 步骤线性流水线（`build_execution_plan`） | 20 | 总耗时/平均毫秒 |
| 4 并发运行 | 临时目录 `FileOperatorStore` + 单步 `text.length` 流水线，4 个并发 `execute_pipeline_run` | 1 组（4 运行） | 墙钟毫秒/成功数 |
| 日志追加吞吐 | `append_step_log` 300 次，每行 257 字节（256 `x` + 换行），共 77100 字节 | 300 | 总毫秒/字节每秒 |

## 3. 实测基线（native，调试构建）

环境：当前开发沙箱（native debug target，Linux 容器，单次运行）。命令与样例同上。

```json
{
  "registry_list_1000_iterations": 50,
  "registry_list_1000_total_ms": 51,
  "registry_list_1000_avg_ms": 1.02,
  "registry_query_keyword_iterations": 100,
  "registry_query_keyword_total_ms": 49,
  "registry_query_keyword_avg_ms": 0.49,
  "pipeline_100_plan_iterations": 20,
  "pipeline_100_plan_total_ms": 158,
  "pipeline_100_plan_avg_ms": 7.9,
  "concurrent_runs_4_ms": 81,
  "concurrent_runs_succeeded": 4,
  "log_append_iterations": 300,
  "log_append_ms": 1120,
  "log_append_bytes": 77100,
  "log_append_bytes_per_sec": 68839
}
```

另一次相邻运行参考：list 130ms/2.6ms、query 49ms/0.49ms、plan 115ms/5.75ms、并发 70ms、日志 1154ms/66811 B/s，说明该量级下波动主要来自调度与文件系统。

## 4. 观察与结论

- 1000 算子内存过滤列表在 1–3ms/次量级，关键词查询 <1ms/次，无严重瓶颈；
- 100 步流水线计划生成约 6–8ms/次，满足本地交互式编辑/校验体验；
- 4 个并发简单运行约 70–81ms 完成，文件存储串行写与日志追加是主要成本；
- 日志追加约 66–69 KB/s（调试构建，每次小写入 + 文件系统打开/追加开销），演示与本地使用可接受。
- 未做低风险优化以外的改动（按 Sprint 9 风险约束）；后续如需提升日志吞吐，可考虑批量写入或在内存中聚合后落盘（登记为 0.2.x 候选）。

## 5. 回归对比建议

在发布前或性能相关改动后重复运行上述命令，比较：

1. `registry_list_1000_avg_ms`、`registry_query_keyword_avg_ms`、`pipeline_100_plan_avg_ms` 是否出现数量级退化；
2. `concurrent_runs_4_ms` 与 `concurrent_runs_succeeded`（应为 4）；
3. `log_append_bytes_per_sec` 是否在同一数量级。

本基线同时作为 `docs/quality/sprint-0.1.9.md` 的实测记录来源。
