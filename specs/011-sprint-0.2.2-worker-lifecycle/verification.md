# Verification 011 · 验证矩阵

| # | 验证点 | 方式 | 命令/夹具 | 结果 |
| --- | --- | --- | --- | --- |
| V1 | 模型 JSON 往返/默认值 | shared 黑盒 | `moon test -p walkzzz/opforge/shared --target all` | 通过（worker_test 4 测试；shared/worker.mbt 100% 覆盖） |
| V2 | 校验与健康派生边界 | core 白盒黄金用例（==阈值 Active、>阈值 Offline、heartbeat 复活） | `moon test -p walkzzz/opforge/core --target native` | 通过（worker_wbtest 4 测试；core/worker.mbt 100% 覆盖） |
| V3 | 存储生命周期/损坏备份/schema | runtime wbtest + 临时目录 | `moon test -p walkzzz/opforge/runtime --target native` | 通过（worker_store_wbtest 9 测试；worker_store 102/130） |
| V4 | 运行准入三态 + 归属 stamp（串行/并行） | runtime/backend 测试 | 同上 + backend wbtest | 通过（worker_routing_wbtest 3 + worker_api_wbtest 准入三态） |
| V5 | 三形态契约 | router/API/CLI/MCP 测试 | backend/cmd/mcp 包测试 | 通过（backend 51/51、cmd 32/32、mcp 19/19） |
| V6 | 默认零回归 | 既有断言不修改通过 | `moon test --deny-warn --target all` | 通过（wasm 98、wasm-gc 98、js 100、native 280；既有断言仅 additive 快照增补） |
| V7 | e2e worker 场景 | 注册→心跳→带 worker 运行→超时拒绝→删除 | `bash scripts/e2e.sh` | 通过（Windows Git Bash；注册/列表/心跳/重复 409/带 worker stamp/未知 404/Offline 409/摘除 404；e2e completed successfully） |
| V8 | 门禁 | check/test 全 target、coverage ≥80%、complexity 0 违规 | Makefile 目标 | 通过（check 零警告；业务覆盖率 82.13%≥80%；复杂度 50 文件/692 函数 max=15 违规 0） |

Flaky 策略：健康派生用注入 now 的纯函数断言，不用 wall-clock；e2e 超时场景用短 heartbeat_timeout_ms + 轮询宽松预算。