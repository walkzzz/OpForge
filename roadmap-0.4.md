# opforge 迭代路线图（0.4.x）

> 起始基线：`v0.3.5`（0.3.x 收官版：多进程一致性 + 算子生态 + 远程 Worker 协议骨架，已发布）
> 主题：**远程 Worker 任务生命周期可靠性**
> 前置文档：[roadmap-0.3.md](roadmap-0.3.md)（0.3.x）、[roadmap.md](roadmap.md)（0.1.x，SDD 流程 / 版本规范 / 质量门禁全部沿用）
> Sprint 文档目录：`sprints-0.4/`；规格包目录：`specs/021+`

---

## 1. 0.4.x 定位

0.3.5 固定了远程任务的消息格式、队列状态机、持久化与回环验证，但明确留下「Worker 领取后崩溃会使任务停留在 `Running`、无取消端点」的边界。0.4.x 从可靠性入手补齐任务生命周期闭环，同时继续保持 additive 与受信回环定位：

1. **租约与超时回收**：`Running` 任务带期限租约，支持显式续租；过期且未耗尽尝试的任务回到 `Pending`，耗尽则失败。
2. **取消**：`Pending` / `Running` 任务可取消为终态 `Cancelled`，记录可选原因，阻止后续完成/失败。
3. **兼容性**：`SCHEMA_VERSION` 保持 `1.0`，新增字段全部可选；0.3.5 旧 `remote-tasks.json` 可继续加载；既有端点、CLI/MCP、`worker_id` 本地执行语义不变。

### In scope（0.4.x）

- 任务租约（`lease_ms` / `lease_expires_at`）、续租端点、过期判定与显式/领取时自动回收
- 尝试上限（`max_attempts`）驱动的重排与失败
- 任务取消端点与 `Cancelled` 终态
- 协议/API/持久化/已知问题/README/CHANGELOG/设计过程概要同步

### Out of scope（明确推迟）

- 鉴权、授权、TLS、多租户、配额、跨主机服务发现
- 流水线步骤级远程调度、Worker 侧执行引擎与心跳驱动的后台自动重派
- 对显式 `fail` 回报的自动重试策略
- 生成算子输出名重命名/自由串联（仍登记在 `docs/known-issues.md`，后续按需立项）

---

## 2. Sprint 总览

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| [Sprint 21](sprints-0.4/sprint-0.4.0.md) | `0.4.0` | 远程任务租约、超时回收与取消 | 任务租约与续租、过期回收（重排/失败）、取消端点、兼容 0.3.5 快照 | 租约/回收/取消端到端通过；既有端点与回环场景零回归；全门禁绿 |

每个 Sprint 沿用 SDD 流程（Specify → Clarify → Plan → Tasks → RGR → Verify → Release）与质量门禁（`docs/sdd.md`、roadmap.md §3.4/§3.5）。

---

## 3. 兼容性约束（0.4.x 全程）

- 所有新增 API 字段必须可选且带默认值；缺省行为与 0.3.5 兼容，旧 `remote-tasks.json` 缺字段可解码。
- `SCHEMA_VERSION` 保持 `1.0`；新增字段全部可选，不触发迁移框架。若未来出现不兼容格式变更，必须经 `runtime/schema_migration.mbt`。
- 公共接口变更以 `moon info` 的 `.mbti` diff 为准，逐条进入 CHANGELOG；本 Sprint 仅 additive（`Cancelled` 枚举项、可选字段、新类型/函数/路由）。
- 跨进程状态写入继续走 `runtime.with_data_lock` 锁内 RMW；写盘保持 `tmp + rename` 与 `.corrupt` 备份。
- 远程任务协议仍定位受信回环；鉴权/TLS/多租户/真实远程调度不因本系列而默认具备。

---

## 4. 里程碑

- **M16 租约闭环（0.4.0）**：过期租约可回收重排/失败，显式续租与取消可用，旧快照兼容，回环 e2e 与全门禁通过。