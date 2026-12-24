# Quickstart 010 · 并行运行演示

```bash
# 1. 启动服务（数据目录临时）
moon run cmd/main --target native -- --help   # 构建 CLI
moon run backend --target native              # 默认端口见 docs/api.md

# 2. 宽并行流水线：两个独立 text.length 步骤 + 汇聚（示例见 examples/）
curl -s -X POST http://127.0.0.1:8080/api/v1/runs \
  -H "Content-Type: application/json" \
  -d '{"pipeline": {...宽并行定义...}, "max_parallel_steps": 2}'

# 3. CLI 等价
opforge run start --file pipeline.json --max-parallel-steps 2

# 4. MCP run_pipeline  arguments: {"pipeline_id": "p", "max_parallel_steps": 2}

# 5. 查看计划分层
curl -s -X POST http://127.0.0.1:8080/api/v1/pipelines/validate -d ...
# 返回 plan.parallel_groups: [["len_a","len_b"],["join"]]
```

验收：并行运行时两个独立步骤的日志时间区间重叠；缺省（不传参数）行为与 0.1.x 相同。