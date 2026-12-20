# Sprint 3 — v0.1.3 算子注册表

- 周期：第 5–6 周（2 周）
- 前置版本：`v0.1.2`
- 里程碑：M2 领域核心可用
- 状态：`Done`（`v0.1.3` 已发布，规格包 [specs/003-sprint-0.1.3-operator-registry/](../specs/003-sprint-0.1.3-operator-registry/spec.md)，接口文档 [docs/api-operators.md](../docs/api-operators.md)，质量报告 [docs/quality/sprint-0.1.3.md](../docs/quality/sprint-0.1.3.md)）
- 关联文档：[roadmap.md](../roadmap.md)

## 目标

实现算子的注册、查询、版本与生命周期管理，具备本地持久化能力，并通过 REST API 暴露。

## 范围

### In scope

- `core` 注册表服务：增删改查、版本、生命周期、筛选、唯一性约束
- 存储接口抽象 + `runtime` JSON 文件持久化（原子写入、启动加载）
- 内置示例算子种子数据（进程内 + 子进程各至少 1 个）
- 后端算子 API
- 单元测试与 API 端到端测试

### Out of scope

- 算子执行（Sprint 5）
- 算子自动生产、市场分发
- 复杂权限控制

## 任务清单

- [x] **S3-T1** `core` 定义 `OperatorStore` 接口（按 id/version 读写、列举、删除），以依赖注入方式供注册表使用，便于测试替换内存实现。
- [x] **S3-T2** 注册表服务：`register`（校验 `OperatorDescriptor` 合法性、处理同 id 多版本）、`get(id, version?)`（缺省取最新 active）、`list(filter)`（category/modality/tag/status、关键字、分页排序）、`update`、`deprecate`、`delete`（仅 draft 可物理删除）。
- [x] **S3-T3** 生命周期状态机：`draft -> active -> deprecated`，非法迁移返回冲突错误；`active` 版本唯一性规则与版本号比较策略。
- [x] **S3-T4** `runtime` JSON 持久化：数据目录约定（`data/operators.json`，支持 `OPFORGE_DATA_DIR` 覆盖）、临时文件 + 原子 rename、加载校验、损坏文件备份与明确报错。
- [x] **S3-T5** 种子数据：启动时若注册表为空，写入内置示例算子（如 `text.length` 进程内、`echo` 子进程），数据放入 `examples/`。
- [x] **S3-T6** 后端 API：
  - `POST /api/v1/operators` 注册
  - `GET /api/v1/operators` 列表筛选
  - `GET /api/v1/operators/{id}`、`GET /api/v1/operators/{id}/versions/{ver}`
  - `PUT /api/v1/operators/{id}/versions/{ver}` 更新草稿
  - `POST /api/v1/operators/{id}/versions/{ver}/activate|deprecate`
  - `DELETE /api/v1/operators/{id}/versions/{ver}`
  - 统一 `ApiResponse` 包装、错误码映射 HTTP 状态码。
- [x] **S3-T7** 测试：注册表单元测试（版本、状态迁移、筛选、重复注册、并发写保护）；持久化往返与损坏恢复测试；API 端到端测试（合法/非法/不存在/冲突）。
- [x] **S3-T8** 文档：`docs/api-operators.md` 接口说明与示例请求/响应。

## 交付物

- 算子注册表核心逻辑与持久化实现
- 算子 REST API 与种子算子
- 测试与 `docs/api-operators.md`

## 验收标准

- [x] 可注册新算子、激活、废弃、查询列表与详情，操作结果重启后端后仍存在
- [x] 同 id 多版本互不覆盖；重复注册同版本返回冲突错误
- [x] 非法生命周期迁移返回 409 并带明确错误码
- [x] 筛选与分页结果正确、排序稳定
- [x] 数据文件损坏时服务不崩溃，保留备份并返回可读日志
- [x] 端到端测试通过；`make verify` 全绿

## 发布动作

- [x] `CHANGELOG.md` 更新 `0.1.3`
- [x] `moon.mod` 版本更新为 `0.1.3`
- [x] 打 tag：`v0.1.3`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| 文件存储并发写冲突 | 单进程串行化写队列 + 原子 rename；接口层保留更换 SQLite 的抽象 |
| 版本语义不清 | 复用 `OperatorDescriptor.version`，文档固定「最新 active」选择规则 |
| 种子数据污染真实环境 | 提供 `--no-seed` / 环境变量开关，仅空库时写入 |
