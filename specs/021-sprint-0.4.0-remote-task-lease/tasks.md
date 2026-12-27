# Sprint 21 任务清单

## Test List（先写测试意图，再实现）

| 编号 | 测试意图 | 层级 | 对应用例 |
|---|---|---|---|
| T-01 | 新 `Cancelled` 终态、默认租约配置、新类型 JSON 往返、旧任务 JSON 兼容 | shared | `remote task types roundtrip and default fields`、`remote task lease cancel and reclaim types`、`remote task legacy snapshot decodes optional lease fields` |
| T-02 | 请求可选 `lease_ms` / `max_attempts` 缺省与非法缺失字段拒绝 | shared | `remote task request and reports decode with defaults`、`remote task rejects invalid status and missing required fields` |
| T-03 | 创建任务配置默认值/自定义值/范围校验 | runtime | `create remote task persists lease configuration` |
| T-04 | 领取写租约、续租成功/过期/错 Worker/非 Running/旧任务兼容 | runtime | `claim and renew remote task leases`、`renew rejects expired wrong worker and non-running tasks` |
| T-05 | 完成/失败在租约过期后 409，正常转换清租约 | runtime | `complete and fail reject expired leases and clear lease fields` |
| T-06 | 回收重排/耗尽失败/无变化；claim 自动回收；失败后无待领取仍持久化 | runtime | `reclaim expired remote tasks requeues or fails`、`claim auto reclaims expired tasks` |
| T-07 | 取消 Pending/Running、终态冲突、空原因校验、取消后不可完成/失败/领取 | runtime | `cancel remote task transitions and validation` |
| T-08 | 持久化快照新增租约/取消字段不变量 | runtime | `remote task store validates persisted snapshot invariants` |
| T-09 | HTTP 新端点生命周期：续租、回收、取消 | backend | `remote task API lease renewal reclaim and cancel` |
| T-10 | HTTP 新端点错误：非法体、过期 409、终态取消 409、404、405 | backend | `remote task API lease and cancel errors` |
| T-11 | e2e 租约重试、耗尽失败、续租完成、Pending/Running 取消 | e2e | `scripts/e2e.sh` 场景 `remote task leases and cancel (0.4.0)` |
| T-12 | 版本 0.4.0 三处一致与文档同步 | build/docs | `shared/health_test.mbt` 更新并通过 |

## 任务

- [x] T01 创建 `specs/021-sprint-0.4.0-remote-task-lease/{spec,plan,tasks}.md`
- [x] T02 先写 shared/runtime/backend 失败测试与 e2e 断言（T-01..T-12）
- [x] T03 实现 `shared/remote_worker.mbt` 协议扩展（T-01/T-02）
- [x] T04 实现 `runtime/remote_task_store.mbt` 租约/回收/取消（T-03..T-08）
- [x] T05 实现 backend 路由与 API 端点（T-09/T-10）
- [x] T06 扩展 `scripts/e2e.sh` 并验证参考 Worker 回归（T-11）
- [x] T07 更新协议/API/持久化/已知问题/README/CHANGELOG/roadmap-0.4/设计概要/Sprint 与质量文档，版本升至 0.4.0（T-12）
- [x] T08 运行 `moon info && moon fmt`，核对 `.mbti` additive
- [x] T09 运行 native/wasm/wasm-gc/js 测试、覆盖率、复杂度、cΔ、定向变异、e2e
- [x] T10 更新 `verification.md`，CSIV 复盘/台账/state/dashboard，提交、tag、外发与 `moon publish`