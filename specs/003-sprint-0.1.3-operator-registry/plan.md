# 技术方案：算子注册表与持久化（v0.1.3）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.3`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.3.md](../../sprints/sprint-0.1.3.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`shared`（全 target）、`core`（全 target，纯逻辑）、`runtime`（native）、`backend`（native）
- 依赖：`moonbitlang/core/async/fs`、`moonbitlang/core/async/http`、`moonbitlang/core/json`、`moonbitlang/core/environment`
- 质量门禁：复杂度阈值 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 有规格与任务追溯（FR/AC ↔ 实现/测试）
- [x] 存储通过 `OperatorStore` trait 注入，`core` 不依赖具体 IO
- [x] `shared` 协议类型保持 target 无关
- [x] 持久化写入采用临时文件 + 原子 rename
- [x] 损坏文件备份并输出可读日志，不 panic
- [x] API 统一 `ApiResponse` 与错误码
- [x] 测试覆盖单测/持久化/端到端
- [x] 文档 `docs/api-operators.md` 与质量报告任务齐备
- [x] 版本与发布动作符合 `0.1.x` 规则

## 3. 技术决策

### D-001 注册表以 `OperatorStore` trait 依赖注入

- 选择：`core` 定义 `pub(open) trait OperatorStore { list/get/put/remove }`，服务函数为 `pub fn[T : OperatorStore] ...`；测试使用 `MemoryOperatorStore`，运行时使用 `FileOperatorStore`。
- 理由：核心逻辑纯化、易测，后续可替换 SQLite/远端存储。
- 影响：trait 方法需通过泛型约束调用（具体类型上不能直接以方法语法调用）。

### D-002 版本比较采用点分数字语义

- 选择：`compare_versions` 将版本按 `.` 分段解析为整数，缺失段补 0；任一段非数字时回退到字典序比较（显式逐字符，不依赖 MoonBit SHORTLEX 的“长度优先”顺序）。
- 理由：`1.10.0 > 1.2.0` 符合直觉；字典序回退可预测。
- 影响：版本号建议使用 `major.minor.patch` 数字格式。

### D-003 生命周期与唯一性

- 选择：状态仅允许 `draft -> active -> deprecated`；`register` 或 `activate` 产生 active 时，将同 id 其他 active 自动降级；仅 draft 可更新/删除；`activate` 仅允许 draft。
- 理由：保证每个 id 最多一个 active，规则简单可审计。
- 影响：重复注册同 `(id, version)` 返回 `CONFLICT`；同 id 多版本独立存储。

### D-004 持久化为单快照 JSON + 原子写

- 选择：`shared.OperatorSnapshot { schema_version, operators }` 写入 `{OPFORGE_DATA_DIR:-data}/operators.json`；先写 `operators.json.tmp`，再 `rename(replace=true)`；加载时校验 snapshot 与每个描述符。
- 理由：结构简单、可读、跨平台；rename 保证目标文件原子替换。
- 影响：单进程内通过 `@async.Mutex` 串行化写操作。

### D-005 损坏恢复策略

- 选择：读取或解码失败时，将原文件重命名为 `operators.json.corrupt`（已存在则替换），输出可读错误日志，并返回空注册表；`load_operator_store` 同时提供错误结果供测试与调用方断言。
- 理由：满足“服务不崩溃、保留备份、可读日志”。
- 影响：损坏数据不会静默覆盖；恢复后可重新注册或导入种子。

### D-006 种子数据

- 选择：`examples/operators/text_length.json`（Builtin）与 `examples/operators/echo.json`（Process）；启动时仅当注册表为空且未设置 `OPFORGE_NO_SEED=1/true` 时加载注册。
- 理由：数据文件可独立演进，避免硬编码；空库才写，避免污染真实数据。
- 影响：种子加载失败只输出警告，不阻止启动。

### D-007 路由与 API 处理

- 选择：扩展纯路由层支持方法 + 路径模式匹配（`/api/v1/operators`、`/{id}`、`/{id}/versions/{ver}`、`.../activate`、`.../deprecate`），query 解析筛选与分页参数；`handle_request` 读取请求体并解码 JSON；错误码统一映射 HTTP 状态。
- 理由：保持路由纯函数可单测；HTTP 适配层只做 IO 与编解码。
- 影响：保留 `/`、`/frontend.js`、`/api/v1/health` 与 404 契约；`backend` 需持有 `FileOperatorStore`。

## 4. 项目结构（新增/修改）

```text
shared/registry.mbt            # OperatorListResult、OperatorSnapshot
core/registry.mbt              # OperatorStore/MemoryOperatorStore/过滤/服务/生命周期/版本比较
core/registry_wbtest.mbt       # 注册表单元测试
runtime/operator_store.mbt     # FileOperatorStore、加载/保存、种子、损坏恢复
runtime/operator_store_wbtest.mbt
backend/router.mbt             # 算子路由与 query 解析
backend/app.mbt / main.mbt     # 算子 API 处理、store 注入、种子启动
backend/operator_api_wbtest.mbt
examples/operators/*.json      # 种子算子
docs/api-operators.md
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| core | 注册/重复冲突/多版本/生命周期/更新/删除/校验/筛选分页/版本比较 | 白盒单元测试 |
| shared | `OperatorListResult`、`OperatorSnapshot` JSON 往返与失败路径 | 黑盒单元测试 |
| runtime | 保存加载往返、重启加载、损坏备份恢复、空目录、原子写 | 白盒异步测试（临时目录） |
| backend | 路由解析、错误码映射、API 端到端（成功/非法/不存在/冲突） | 白盒 + 进程内 HTTP 集成测试 |
| 全局 | check/test/complexity/coverage/mutation | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| 并发写导致丢更新 | `@async.Mutex` 串行化 mutating API + 保存；原子 rename 防半写 |
| MoonBit SHORTLEX 排序导致顺序非直觉 | 显式字典序比较函数，测试固定排序 |
| 损坏文件覆盖数据 | 先备份 `.corrupt` 再继续；保留可读日志 |
| 路由扩展破坏旧接口 | 保留旧路由测试并新增算子路由测试 |
| 测试写文件污染仓库 | 使用 `@fs.tmpdir` 临时目录并在结束时清理 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务文档
2. `core` 注册表服务与单元测试
3. `shared` 快照类型与测试
4. `runtime` 持久化、损坏恢复与种子
5. 后端 API 与端到端测试
6. 文档、质量门禁、质量报告与 v0.1.3 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
