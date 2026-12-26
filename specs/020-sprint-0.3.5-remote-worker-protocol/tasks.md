# Sprint 20 任务清单

## Test List（先写测试意图，再实现）

| 编号 | 测试意图 | 层级 | 对应用例 |
|---|---|---|---|
| T-01 | 协议类型默认值与 JSON 往返稳定（PascalCase 状态） | shared | `remote task types roundtrip and default fields` |
| T-02 | 快照构造器填充 `schema_version` 且保留任务顺序；请求/回报可选字段与非法输入拒绝 | shared | `remote task snapshot preserves schema and order`、`remote task request and reports decode with defaults`、`remote task rejects invalid status and missing required fields` |
| T-03 | 创建任务：缺省 id 生成、payload 默认空、时间戳与 Pending 状态 | runtime | `remote_task_file_path joins data dir`、`create remote task generates id and persists` |
| T-04 | 创建任务：未知/离线 worker 被准入拒绝，非法字段 400，重复 id 409 | runtime | `create remote task enforces admission and validation`、`remote task store rejects duplicate persisted ids` |
| T-05 | 领取任务：仅最早 Pending 被领取、attempts=1、无任务/未知/离线错误 | runtime | `claim remote task lifecycle and errors` |
| T-06 | 完成/失败：仅 Running 且匹配 worker，结果/错误持久化，非法转换 409 | runtime | `complete and fail remote task state machine` |
| T-07 | 损坏快照备份 `.corrupt` 并返回 INTERNAL_ERROR；缺失文件为空；快照不变量校验 | runtime | `remote task store recovers corrupt file`、`remote task store validates persisted snapshot invariants` |
| T-08 | 并发领取同一 Pending 仅一个成功 | runtime | `concurrent claim yields single winner` |
| T-09 | HTTP 全生命周期：投递 201、列表/查询、领取、完成、失败 | backend | `remote task API loopback lifecycle` |
| T-10 | HTTP 错误：无效 JSON/字段 400、未知 worker 404/离线 409、重复 409、错状态 409、无任务 404、损坏文件 500 | backend | `remote task API rejects invalid requests and transitions` |
| T-11 | HTTP 方法与未知路径：405/404，既有 worker API 不回归 | backend | `remote task API method and path boundaries` |
| T-12 | 参考 worker 回环：注册→心跳→领取 echo→完成，退出码 0 | e2e | `scripts/e2e.sh` 场景 `remote worker loopback (0.3.5)` |
| T-13 | 参考 worker 未知 kind 回报 Failed | e2e | 同上场景（`loopback unsupported kind failed cleanly`） |
| T-14 | 版本 0.3.5 健康检查与三处版本一致 | shared/build | `shared/health_test.mbt` 更新并通过 |

## 任务

- [x] T01 创建 `specs/020-sprint-0.3.5-remote-worker-protocol/{spec,plan,tasks}.md`
- [x] T02 新增 `shared/remote_worker.mbt` 与 `shared/remote_worker_test.mbt`（T-01/T-02）
- [x] T03 新增 `runtime/remote_task_store.mbt` 与 `runtime/remote_task_store_wbtest.mbt`（T-03..T-08）
- [x] T04 扩展 `backend/router.mbt`、新增 `backend/remote_task_api.mbt`、`backend/app.mbt` 分派与 `backend/remote_task_api_wbtest.mbt`（T-09..T-11）
- [x] T05 新增 `examples/remote_worker/loopback_worker.py` 与 `scripts/e2e.sh` 回环场景（T-12/T-13）
- [x] T06 新增 `docs/remote-worker-protocol.md`，更新 `docs/workers.md`、`docs/api.md`、`docs/persistence.md`、`docs/known-issues.md`、`README.mbt.md`
- [x] T07 版本升至 0.3.5（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`），更新 `CHANGELOG.md`、`roadmap-0.3.md`、`sprints-0.3/sprint-0.3.5.md`、`docs/quality/sprint-0.3.5.md`
- [x] T08 运行 `moon info && moon fmt`，核对 `.mbti` additive
- [x] T09 运行 native/wasm/wasm-gc/js 测试、覆盖率、复杂度、cΔ、定向变异、e2e
- [x] T10 更新 `specs/020-.../verification.md`，CSIV 复盘/台账/state/dashboard，提交、tag、外发与 `moon publish`