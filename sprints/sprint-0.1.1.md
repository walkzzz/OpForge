# Sprint 1 — v0.1.1 工程地基与全栈骨架

- 周期：第 1–2 周（2 周）
- 前置版本：`v0.1.0`（空模板基线）
- 里程碑：M1 全栈可运行
- 状态：`Done`（已实现并完成 v0.1.1，验证记录见 SDD 规格包）
- 关联文档：[roadmap.md](../roadmap.md)
- SDD 规格：[spec.md](../specs/001-sprint-0.1.1-fullstack-skeleton/spec.md) ｜ [plan.md](../specs/001-sprint-0.1.1-fullstack-skeleton/plan.md) ｜ [tasks.md](../specs/001-sprint-0.1.1-fullstack-skeleton/tasks.md)
- 质量报告：[docs/quality/sprint-0.1.1.md](../docs/quality/sprint-0.1.1.md)

## 目标

建立 MoonBit 单模块全栈工程骨架，跑通「前端 JS → 后端 native HTTP」的最小链路，并固化开发、验证、发布的基础工具。

## 范围

### In scope

- `moon.mod` 多 target、依赖与目录包规划
- `shared` / `core` / `runtime` / `backend` / `frontend` / `cmd/main` 初始包
- 共享 `HealthResponse` 类型 + 后端 `GET /api/v1/health` + 前端 Rabbita 展示
- CLI 基础命令 `opforge version`
- `Makefile`、CI 更新、基础编码与目录规范
- 基线 tag `v0.1.0` 留档

### Out of scope

- 任何业务领域模型、算子、流水线逻辑
- 鉴权、数据库、部署

## 任务清单

- [x] **S1-T1** 调整 `moon.mod`：`preferred_target = "native"`、`supported_targets = "+wasm+wasm-gc+js+native"`，引入固定版本 `moonbit-community/rabbita`，补充 keywords/description。
- [x] **S1-T2** 建立目录与 `moon.pkg`：`shared`（target 无关）、`core`（依赖 shared）、`runtime`（native）、`backend`（native executable）、`frontend`（js executable）、`cmd/main`（native executable）。
- [x] **S1-T3** `shared`：定义 `HealthResponse { status, service, version, time? }`，实现 `#derive(Eq, ToJson, FromJson)` 与 JSON 往返测试。
- [x] **S1-T4** `backend`：基于 `moonbitlang/core/async/http` 启动服务，提供 `GET /api/v1/health`，返回 `shared.HealthResponse`；未知路由返回 404 JSON。
- [x] **S1-T5** `frontend`：Rabbita 应用，启动时请求 `/api/v1/health`，展示服务状态、版本与错误信息；`moon build frontend --target js` 产出 `frontend.js`。
- [x] **S1-T6** `backend` 托管前端静态文件：`GET /` 返回 `index.html`，`GET /frontend.js` 返回构建产物。
- [x] **S1-T7** `cmd/main`：接入 `argparse`，实现 `version` 子命令，打印 `moon.mod` 同步的版本号。
- [x] **S1-T8** 新增 `Makefile`：`build-frontend`、`run-backend`、`check`、`test`、`fmt`、`verify`、`e2e`、`clean`。
- [x] **S1-T9** 更新 `.github/workflows/stable_check.yml`：全 target `moon check --deny-warn --target all`、`moon test --deny-warn --target all`、前端构建。
- [x] **S1-T10** 文档：README 快速开始（构建/运行步骤）、架构总览与依赖规则（可先写入 `docs/architecture.md` 草稿）。

## 交付物

- 可构建运行的 `backend`、`frontend`、`cmd/main`
- `Makefile` 与更新的 CI 工作流
- `docs/architecture.md` 初稿

## 验收标准

- [x] `make verify` 通过（`moon check --deny-warn --target all` + `moon test --deny-warn --target all`）
- [x] `moon build frontend --target js` 成功产出 JS 文件
- [x] 启动 `moon run backend --target native` 后，`GET /api/v1/health` 返回 200 且 JSON 可被 `shared` 模型解析
- [x] 浏览器打开 `http://127.0.0.1:8080/`，页面显示后端返回的服务状态与版本
- [x] `moon run cmd/main --target native -- version` 输出版本号
- [x] 未知 API 路径返回 404 及统一 JSON 错误结构
- [x] 发布 checklist 完成，`v0.1.1` tag 与 `CHANGELOG.md` 建立

## 发布动作

- [x] `CHANGELOG.md` 新建并记录 `0.1.1`
- [x] `moon.mod` 版本更新为 `0.1.1`
- [x] 打 tag：`v0.1.1`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| Rabbita / async-http 版本 API 变化 | 锁定依赖版本，按官方 fullstack 教程接入，先最小可用再迭代 |
| native 构建耗时 | CI 缓存 `~/.moon` 与 `_build`；本地只针对变更包检查 |
