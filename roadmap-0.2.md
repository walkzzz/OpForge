# opforge 迭代路线图（0.2.x）

> 起始基线：`v0.1.10`（0.1.x 稳定版 + 覆盖率/前端测试加固，已发布）
> 主题：**并行调度与外部算子生态地基**
> 前置文档：[roadmap.md](roadmap.md)（0.1.x，SDD 流程 / 版本规范 / 质量门禁全部沿用）
> Sprint 文档目录：`sprints-0.2/`；规格包目录：`specs/010+`

---

## 1. 0.2.x 定位

0.1.x 已打通「算子注册 → 流水线校验 → 顺序执行 → API/CLI/Web/MCP 四形态」最小闭环。
0.2.x 在不破坏既有契约的前提下：

1. 让独立步骤**并行执行**，把 DAG 的结构并行性兑现为真实吞吐。
2. 建立 **Worker 注册与健康检查**模型，为外部执行体接入做准备。
3. 定义**外部算子适配协议**（Python 等包装器的首个参考实现）。

### In scope（0.2.x）

- 执行计划并行分组（拓扑分层）与引擎按层并行执行（并发上限可配）
- API / CLI / MCP 可选 `max_parallel_steps` 参数（向后兼容，默认串行）
- Worker 描述模型、注册/心跳/健康检查（本地进程 Worker 优先）
- 外部算子适配协议文档 + Python 包装器参考实现与端到端示例
- 跨进程数据目录锁与 `schema_version` 迁移框架（0.1.x backlog C2）

### Out of scope（明确推迟）

- CUDA / GPU 真实调度与加速（仅保留 `RuntimeKind` 扩展点）
- 远程 Worker / 分布式集群、多租户、鉴权、计费
- 算子自动生成、组合子挖掘（0.3.x）
- 可视化 DAG 拖拽编辑器

---

## 2. Sprint 总览

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| [Sprint 10](sprints-0.2/sprint-0.2.1.md) | `0.2.1` | 并行调度 MVP | `ExecutionPlan.parallel_groups`、引擎按层并行（`max_parallel_steps`）、三形态参数接入 | 菱形 DAG 并行运行可复现；默认串行行为零回归；全门禁绿 |
| [Sprint 11](sprints-0.2/sprint-0.2.2.md) | `0.2.2` | Worker 注册与健康检查 | Worker 描述/注册/心跳/读时派生健康/超时摘除，运行准入路由（`worker_id`，准入与执行分离） | Worker 生命周期 API/CLI/MCP + 心跳超时/准入回归测试全绿；不传 worker_id 零回归 |
| [Sprint 12](sprints-0.2/sprint-0.2.3.md) | `0.2.3` | 外部算子适配协议 | 适配协议文档（`docs/external-adapter.md`）、Python 包装器参考实现、示例算子/菱形流水线、e2e 端到端场景 | Python 算子经注册→校验→并行运行端到端通过 |
| [Sprint 13](sprints-0.2/sprint-0.2.4.md) | `0.2.4` | 测试系统全面加固 | 变更覆盖率 cΔ 自动门禁（coveralls ∩ git diff）、持久化错误路径故障注入回归、文档漂移收口、变异中断纪律 | cΔ 门禁自证 + 真实区间接入 CI；新增回归全绿；业务覆盖不降；全门禁绿 |
| [Sprint 14](sprints-0.2/sprint-0.2.5.md) | `0.2.5` | C2 数据目录锁与迁移框架 | 跨进程数据目录锁（OS 级 `.opforge.lock`，四个写边界 + worker RMW 整体持锁）、`schema_version` 迁移框架（BFS 链 + 终态校验，四加载路径可选接入）、`docs/persistence.md`、e2e 双 backend 并发场景 | 并发写数据目录无损坏；格式变更经迁移框架而非静默改格式 |
| [Sprint 15](sprints-0.2/sprint-0.2.6.md) | `0.2.6` | cΔ 盲区修复 + 0.2.x 收官 | WORKTREE 模式纳入未跟踪产品 `.mbt` 新文件（`git add -N` + finally 还原，index 无损）、self-test 新文件夹具、`docs/quality/0.2.x-closure.md` 收官复盘 | 探针证伪（修复前不可见→修复后可见）；真实区间回归不漂移；全门禁绿；0.2.x 退出标志矩阵全 ✅ |

> 排序说明（Sprint 13 决策）：用户要求「先全面再次加固已有代码」，故 0.2.4 先做测试系统加固（理论驱动：cΔ 领先指标落地 + 反脆弱故障注入），C2 顺延至 0.2.5 / Sprint 14。加固不改产品行为与公开 API；0.2.4 不引入新持久化格式，`schema_version` 策略不变。（Sprint 12 决策保留：C2 是未来持久化格式变更的前置守卫，非外部算子接入前置。）
>
> Sprint 14 收口说明：锁保证写串行化与 worker RMW 跨进程一致（e2e 双 backend 实证）；算子注册表跨进程快照复制（含删除语义）需 tombstone/版本向量，明确列为已知边界（`docs/persistence.md` §2.3），不在 C2 范围。迁移框架默认空注册表，`SCHEMA_VERSION` 仍为 `1.0`，本期不改格式；四个加载入口新增可选 `migrations` 参数（additive，缺省行为零回归）。
>
> Sprint 15 收口说明：修复 Sprint 14 发现的 cΔ 传感器盲区（`git diff` 不含未跟踪新文件，曾致首轮虚高/漏判）；仅改质量工具与文档，无 MoonBit 产品行为变更。0.2.x 六个 Sprint 退出标志逐条核验通过，累计指标与已知限制台账见 `docs/quality/0.2.x-closure.md`；0.2.x 主题闭环，进入 0.3.x 规划。

每个 Sprint 沿用 0.1.x 的 SDD 流程（Specify → Clarify → Plan → Tasks → RGR → Verify → Release）与质量门禁（`docs/sdd.md`、roadmap.md §3.4/§3.5）。

---

## 3. 兼容性约束（0.2.x 全程）

- 所有新增 API/MCP/CLI 字段必须可选且带默认值；缺省行为与 0.1.x 完全一致。
- `ExecutionPlan` 不持久化，新增输出字段（如 `parallel_groups`）属 additive 变更；持久化数据（operators/runs/pipelines）`schema_version` 策略不变，迁移框架落地前禁止静默改格式。
- 公共接口变更以 `moon info` 的 `.mbti` diff 为准，逐条进入 CHANGELOG。
- 并行路径不得改变运行状态机语义：失败即停（同组已启动步骤允许跑完）、重试上限、取消、超时语义与串行一致。

---

## 4. 里程碑

- **M6 并行可用（0.2.1）**：独立步骤真实并发，四形态可提交并行运行。
- **M7 Worker 可管理（0.2.2）**：Worker 注册/心跳/摘除闭环。
- **M8 外部生态起步（0.2.3）**：首个非 MoonBit 算子经标准协议接入并并行运行。
- **M9 测试传感器受控（0.2.4–0.2.6）**：cΔ 领先指标 + 故障注入 + 变异闭环，盲区清零。
- **M10 持久化并发安全（0.2.5）**：跨进程写串行化 + 迁移框架守卫。
- **0.2.x 收官（0.2.6）**：退出标志矩阵全 ✅，见 `docs/quality/0.2.x-closure.md`。