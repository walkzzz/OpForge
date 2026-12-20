# Sprint 6 — v0.1.6 完整 REST API 与 CLI

- 周期：第 11–12 周（2 周）
- 前置版本：`v0.1.5`
- 里程碑：M4 多形态交付贯通
- 关联文档：[roadmap.md](../roadmap.md)

## 目标

补齐面向用户与集成方的完整 REST API，并交付可独立使用的 `opforge` CLI，使「注册算子 → 校验流水线 → 执行 → 查看结果与日志」全流程可通过命令行完成。

## 范围

### In scope

- 流水线保存与管理 API（CRUD）
- 运行列表/详情/日志/取消 API 完整化与分页
- 统一请求校验、错误响应、请求体大小与超时限制
- CLI 全命令集与 `--json` 输出、退出码规范
- API 文档与 CLI 帮助

### Out of scope

- Web 页面（Sprint 7）
- MCP（Sprint 8）
- 鉴权与多租户

## 任务清单

- [ ] **S6-T1** 流水线持久化与 API：
  - `POST /api/v1/pipelines` 创建（保存前先校验）
  - `GET /api/v1/pipelines`、`GET /api/v1/pipelines/{id}`
  - `PUT /api/v1/pipelines/{id}` 更新（重新校验）
  - `DELETE /api/v1/pipelines/{id}`
- [ ] **S6-T2** 运行 API 完整化：分页/过滤（状态、流水线 id）、`GET /api/v1/runs/{id}/steps/{step_id}/logs`、统一错误码；运行提交支持引用已保存流水线 id 或内联定义。
- [ ] **S6-T3** API 请求体限制（如默认 1 MB，可配置）、JSON 解析失败统一 `InvalidJson` 响应、404/405/415/422/500 状态码映射清单与测试。
- [ ] **S6-T4** CLI（`cmd/main`，使用 `argparse`）：
  - `opforge version`
  - `opforge operator list|get|register|activate|deprecate`（支持 `--file` 读取 JSON）
  - `opforge pipeline validate|save|list|get|delete`
  - `opforge run start|list|get|logs|cancel`
  - 全局 `--server <url>`、`--json`；人类可读与 JSON 两种输出；统一退出码（0 成功、1 通用错误、2 参数错误、3 服务端错误）。
- [ ] **S6-T5** CLI 配置：默认服务地址 `http://127.0.0.1:8080`，支持环境变量 `OPFORGE_SERVER`；连接失败给出明确提示。
- [ ] **S6-T6** 测试：CLI 参数解析单元测试；启动后端后的 CLI 全流程端到端脚本（注册示例算子 → 校验 → 运行 → 查日志 → 取消）；API 边界用例测试。
- [ ] **S6-T7** 文档：`docs/api.md` 汇总全部接口（示例请求/响应、状态码、错误码）；README 增加 CLI 快速开始。

## 交付物

- 完整 REST API（算子/流水线/运行）
- 功能完整的 `opforge` CLI
- API 与 CLI 文档、端到端脚本 `scripts/e2e.sh`（或 MoonBit 脚本）

## 验收标准

- [ ] 所有约定 API 可调用，状态码、错误码与文档一致
- [ ] CLI 能完成全流程：注册算子 → 校验流水线 → 保存 → 运行 → 查看状态/日志 → 取消
- [ ] `--json` 输出可被脚本管道消费，字段与 API 一致
- [ ] 退出码符合规范；参数错误与服务端错误可区分
- [ ] 请求体超限、非法 JSON、未知 id、未知路由均返回结构化错误
- [ ] 端到端脚本一键通过；`make verify` 全绿

## 发布动作

- [ ] `CHANGELOG.md` 更新 `0.1.6`
- [ ] `moon.mod` 版本更新为 `0.1.6`
- [ ] 打 tag：`v0.1.6`

## 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| API 与 CLI 行为不一致 | CLI 复用 `shared` 模型；端到端脚本同时校验 API 与 CLI 输出 |
| 破坏前序版本协议 | 保持字段兼容，变更走废弃流程并记入 Breaking |
| 端到端脚本环境依赖 | 脚本内自启停后端、使用临时数据目录与随机端口 |
