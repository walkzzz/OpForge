# 规格：算子注册表与持久化（v0.1.3）

- 规格 ID：`003`
- 对应版本：`0.1.3`（Sprint 3）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.3.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[002 共享领域模型与协议](../002-sprint-0.1.2-domain-protocol/spec.md)
- 接口文档：[docs/api-operators.md](../../docs/api-operators.md)（实现后补齐）

---

## 1. 背景与问题

Sprint 2 冻结了算子描述符与统一响应协议，但算子仍没有可管理的注册表：没有版本与生命周期约束，没有本地持久化，也没有对外的 REST API。算子作者无法注册/演进算子，后续流水线规划与执行也无从引用稳定的 `active` 版本。

## 2. 目标

实现 `core` 注册表服务（依赖注入存储接口）、`runtime` JSON 文件持久化（原子写入、启动加载、损坏备份恢复）、内置种子算子与后端算子 REST API，并提供完整的单元测试、持久化测试、端到端测试和接口文档。

## 3. 非目标（Out of scope）

- 算子执行与运行时调度（Sprint 5）
- 算子自动生产、市场分发
- 复杂权限控制与多租户隔离
- 流水线规划与校验（Sprint 4）

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 算子作者 | 注册、更新草稿、激活或废弃算子版本 | 明确的状态机与冲突提示 |
| 平台使用者 | 查询算子列表与详情 | 稳定排序、筛选、分页、最新 active |
| 后端/CLI/MCP 开发者 | 通过 REST API 管理算子 | 统一 `ApiResponse` 与错误码 |
| 维护者 | 重启服务或遇到损坏数据文件 | 数据持久、损坏有备份与可读日志 |

## 5. 用户故事

### US-001 注册与版本管理（P0）

作为算子作者，我希望注册同一算子的多个版本且互不覆盖，重复注册同版本时得到冲突错误。

**验收场景**

- **AC-001**：Given 合法描述符，When 注册，Then 返回描述符并可按 `(id, version)` 查询。
- **AC-002**：Given 已存在的 `(id, version)`，When 再次注册，Then 返回 `CONFLICT`。
- **AC-003**：Given 同 id 的多个版本，When 查询缺省版本，Then 返回版本号最高的 `active` 版本。

### US-002 生命周期状态机（P0）

作为算子作者，我希望只有合法迁移被允许：`draft -> active -> deprecated`。

**验收场景**

- **AC-004**：Given draft 版本，When 激活，Then 状态变为 `active`；同 id 其他 active 自动降级为 `deprecated`。
- **AC-005**：Given 非 draft 版本，When 再次激活或更新，Then 返回 `CONFLICT`；Given 非 active，When 废弃，Then 返回 `CONFLICT`。
- **AC-006**：Given 仅 draft 版本，When 删除，Then 物理移除；Given active/deprecated，Then 返回 `CONFLICT`。

### US-003 列表筛选与分页（P0）

作为平台使用者，我希望按 category/modality/tag/status/keyword 筛选，并按稳定顺序分页。

**验收场景**

- **AC-007**：Given 多个算子版本，When 按条件筛选，Then 仅返回匹配项且 total 准确。
- **AC-008**：Given 默认排序，Then id 字典序升序、同 id 版本号降序；分页越界返回空 items 且 total 不变。

### US-004 本地持久化与损坏恢复（P0）

作为维护者，我希望注册表持久化到 `data/operators.json`（可用 `OPFORGE_DATA_DIR` 覆盖），原子写入，重启后数据仍在；数据损坏时不崩溃并保留备份。

**验收场景**

- **AC-009**：Given 重启/重新加载，Then 已注册算子与状态保持一致。
- **AC-010**：Given 损坏的 JSON 文件，When 加载，Then 文件被备份为 `.corrupt`，返回可读错误，服务可继续以空库启动。

### US-005 种子算子（P1）

作为新用户，我希望首次启动时有内置示例算子可直接查询。

**验收场景**

- **AC-011**：Given 空注册表且未禁用种子，Then 写入 `text.length`（Builtin）与 `echo`（Process）。
- **AC-012**：Given 非空注册表或 `OPFORGE_NO_SEED=1`，Then 不写入种子。

### US-006 REST API 与文档（P0）

作为 API 使用者，我希望通过 REST 管理算子，并得到统一 `ApiResponse` 包装与正确的 HTTP 状态码。

**验收场景**

- **AC-013**：Given 合法请求，When 调用注册/列表/详情/更新/激活/废弃/删除，Then 返回 `{"ok":true,"data":...}` 与 2xx。
- **AC-014**：Given 非法输入/不存在/冲突，Then 分别返回 400/404/409 与 `{"ok":false,"error":{"code","message"}}`。
- **AC-015**：`docs/api-operators.md` 与实现、测试一致。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | `core` 定义 `OperatorStore` 接口与 `MemoryOperatorStore`，注册表服务通过泛型约束依赖注入 | P0 | US-001 |
| FR-002 | 实现 `register_operator`：校验描述符、同 `(id, version)` 冲突、同 id 多版本共存 | P0 | US-001 |
| FR-003 | 实现 `get_operator`：指定版本查询或返回最高 active 版本 | P0 | US-001 |
| FR-004 | 实现 `list_operators`：category/modality/tag/status/keyword 筛选、稳定排序、分页与参数校验 | P0 | US-003 |
| FR-005 | 实现 `update_operator`：仅 draft 可更新，id/version 不可变，保留 `created_at` | P0 | US-002 |
| FR-006 | 实现 `activate_operator`/`deprecate_operator`/`delete_operator` 状态机与 active 唯一性 | P0 | US-002 |
| FR-007 | `runtime` 实现 `FileOperatorStore`：`data/operators.json`、`OPFORGE_DATA_DIR`、临时文件+原子 rename、加载校验、损坏备份与恢复 | P0 | US-004 |
| FR-008 | `examples/operators/*.json` 种子数据；空库启动写入，`OPFORGE_NO_SEED=1` 关闭 | P1 | US-005 |
| FR-009 | 后端 REST API：注册/列表/详情/版本详情/更新/激活/废弃/删除，统一 `ApiResponse` 与错误码到 HTTP 状态映射 | P0 | US-006 |
| FR-010 | `shared` 增加 `OperatorSnapshot`（持久化快照）与 `OperatorListResult` 契约测试 | P1 | US-004 |
| FR-011 | 提供 `docs/api-operators.md` 接口说明、示例与错误码 | P1 | US-006 |
| FR-012 | 单元测试、持久化往返/损坏测试、API 端到端测试 | P0 | US-001–006 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查与测试零警告 | `moon check/test --deny-warn --target all` 退出码 0（JS 测试需 Node） |
| NFR-002 | 现有 Sprint 1/2 契约不破坏 | 既有测试全部继续通过 |
| NFR-003 | 持久化原子性 | 写入临时文件后 rename，目标文件不出现半写入 |
| NFR-004 | 损坏文件不崩溃 | 备份为 `.corrupt` 并输出可读日志，服务以空库继续 |
| NFR-005 | 复杂度门禁 | `tools/quality complexity --max 15` 0 违规 |
| NFR-006 | 覆盖率与变异观测 | 新增核心逻辑有单测；变异抽样得分 ≥ 80 |
| NFR-007 | 排序分页确定性 | 相同输入多次调用结果一致 |

## 8. 边界与异常场景

- 描述符字段为空、参数重名、枚举值为空、`min_value > max_value` → `VALIDATION_ERROR`。
- 未知错误码/未知算子版本 → `NOT_FOUND`。
- 非法状态迁移、重复注册、非 draft 删除 → `CONFLICT`。
- 分页 `page < 1` 或 `page_size` 不在 1..100 → `VALIDATION_ERROR`；超出范围页返回空 items。
- 请求 JSON 非法或字段缺失 → `VALIDATION_ERROR`（400），不 panic。
- 数据文件不存在 → 空注册表；读取/解析失败 → 备份 `.corrupt`、日志报错、以空库继续。
- `OPFORGE_DATA_DIR` 为空或空白 → 使用默认 `data`。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-008 注册表单测全部通过
- [x] AC-009 ~ AC-012 持久化、损坏恢复与种子行为通过
- [x] AC-013 ~ AC-014 API 端到端测试通过
- [x] AC-015 `docs/api-operators.md` 与实现一致
- [x] 全 target check/test 通过、复杂度零违规、质量报告完成

## 10. 依赖与假设

- 依赖 Sprint 2 的 `OperatorDescriptor`、`OpforgeError`、`ApiResponse[T]` 协议。
- `backend`/`runtime` 仅支持 native；`shared`/`core` 保持 target 无关。
- 持久化在单进程内串行化写操作（异步互斥锁），存储接口为后续替换 SQLite 保留抽象。

## 11. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| “最新 active”如何判定？ | 按点分数字版本号语义比较（缺失段补 0，非数字回退字典序） | `compare_versions` 固定规则 |
| 写入 active 新版本是否自动废弃旧 active？ | 是，同 id 其他 active 自动降级 deprecated | 保证 active 唯一 |
| 数据文件损坏是否阻止启动？ | 不阻止：备份 `.corrupt`、输出错误日志、以空库继续 | 验收“服务不崩溃” |
| 种子如何关闭？ | 环境变量 `OPFORGE_NO_SEED=1`（或 `true`） | 不污染真实环境 |
| 错误码与 HTTP 映射？ | ValidationError→400、NotFound→404、Conflict→409，其余→500/408/409 | 统一响应契约 |
| 分页排序？ | id 字典序升序，同 id 版本号降序 | 保证稳定分页 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.3 实现 | 初版规格，核心注册表、持久化、种子与 API 落地 |
