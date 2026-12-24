# Quickstart 011 · Worker 生命周期

```bash
# 注册（descriptor JSON 见 docs/workers.md）
opforge worker register --file examples/workers/local.json
opforge worker list --json
opforge worker heartbeat local-1
# 带 worker 运行（准入：未知 404 / Offline 409）
opforge run start --pipeline-id pipeline-count-text --worker-id local-1
# 超时后（heartbeat_timeout_ms 过期未心跳）再提交 → 409
opforge worker remove local-1
```

验证命令：`moon test -p walkzzz/opforge/shared -p walkzzz/opforge/core -p walkzzz/opforge/runtime --target native`；全量 `moon test --deny-warn --target all`；e2e `bash scripts/e2e.sh`。