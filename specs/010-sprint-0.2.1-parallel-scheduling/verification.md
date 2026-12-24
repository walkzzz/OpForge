# Verification 010 · 验证矩阵

| # | 验证点 | 方式 | 命令/夹具 | 结果 |
| --- | --- | --- | --- | --- |
| V1 | 分层正确性与确定性（6 类 DAG） | core 白盒黄金用例 | `moon test -p walkzzz/opforge/core --target native` | 通过（线性/菱形/宽并行/孤立/单步/多分量黄金断言全绿） |
| V2 | ExecutionPlan JSON 往返 + 默认保守分组 | shared 黑盒 | `moon test -p walkzzz/opforge/shared --target all` | 通过（往返 + 每步一组默认断言全绿） |
| V3 | 真实并行重叠（串行必失败） | 双进程互等夹具：各自写 started 标记后轮询对方标记（宽松上限），互见后写输出 | runtime wbtest | 通过（互等确定性证明；串行下互等超时必失败） |
| V4 | 并发上限 ≤ max_parallel_steps | 每步起止时间戳文件，断言最大重叠数 | runtime wbtest | 通过（overlap ≤2；`--wait-ms 30000` 宽松裕量） |
| V5 | 失败停止/重试/取消/超时语义 | 失败夹具 + 重试计数 + cancel 文件 + 短超时 | runtime wbtest | 通过（失败层后步骤保持 Pending；重试后成功；批中取消；超时接受 run 级/步骤级双路径；cancel 轮询预算 3000×10ms 以适配插桩拥塞） |
| V6 | 默认串行零回归 | 既有全部测试断言零修改通过 | `moon test --deny-warn --target all` | 通过（wasm 88/88、wasm-gc 88/88、js 90/90、native 251/251；既有断言仅版本黄金串与 additive 快照按契约更新） |
| V7 | 三形态参数契约 | 解析/校验/透传测试 | backend/cmd/mcp/shared 测试 | 通过（API ≤0→422、CLI 非法→退出码 2、MCP schema integer minimum 1 + 白名单） |
| V8 | 端到端并行场景 | e2e 脚本新增宽并行运行 | `bash scripts/e2e.sh` | 通过（Windows Git Bash；`--max-parallel-steps 2` 成功 + `0` 退出码 2；全场景 `e2e completed successfully`） |
| V9 | 门禁 | check/test 全 target、coverage-gate ≥80%、complexity 0 违规 | Makefile 目标 | 通过（check 零警告；业务覆盖率 81.80%（3667/4483）；复杂度 46 文件/655 函数 max=15 违规 0） |

Flaky 策略：时序断言只用「互等 + 宽松超时」与时间戳区间重叠，不用裸 wall-clock 差值；出现 Flaky 立即隔离登记。

Flaky 记录：覆盖率插桩重跑曾出现 1 例 cancel 轮询预算不足（`parallel_wbtest.mbt:524`），已修复（预算 800→3000、夹具 sleep 30s→60s）并插桩复验 0 失败；详见 `.csiv/issues.jsonl` 与 docs/quality/sprint-0.2.1.md §6-7。