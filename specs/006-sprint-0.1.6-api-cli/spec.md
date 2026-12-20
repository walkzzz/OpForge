# 规格：完整 REST API 与 CLI（v0.1.6）

- 规格 ID：`006`
- 对应版本：`0.1.6`（Sprint 6）
- 状态：`Released`
- 关联文档：[roadmap.md](../../roadmap.md)、[Sprint 计划](../../sprints/sprint-0.1.6.md)、[SDD 流程](../../docs/sdd.md)
- 前置规格：[005 执行引擎](../005-sprint-0.1.5-execution-engine/spec.md)
- API 文档：[docs/api.md](../../docs/api.md)（实现后补齐）

---

## 1. 背景与问题

Sprint 5 已交付算子注册、流水线校验/计划与运行 API，但缺少流水线保存/管理 CRUD、运行列表分页与过滤、单步骤日志、统一请求体限制与状态码映射；同时只有最小 `version/help` CLI，用户无法仅通过命令行完成「注册算子 → 校验 → 保存 → 运行 → 查看状态/日志 → 取消」全流程。

## 2. 目标

补充流水线 CRUD 持久化 API 与运行 API 完整化（分页/过滤/单步骤日志），统一请求校验/错误响应/请求体大小限制/HTTP 状态码映射；实现基于 `argparse` 的完整 `opforge` CLI（全局 `--server`/`--json`、人类可读与 JSON 输出、退出码规范、`OPFORGE_SERVER` 环境变量）；提供 `docs/api.md`、CLI 快速开始与 `scripts/e2e.sh`。

## 3. 非目标（Out of scope）

- Web 页面（Sprint 7）
- MCP 服务端（Sprint 8）
- 鉴权与多租户
- 并行执行/分布式 Worker

## 4. 角色与使用场景

| 角色 | 场景 | 期望 |
| --- | --- | --- |
| 集成方 | 通过 REST 保存/管理流水线、查询运行 | 一致的状态码/错误码与文档 |
| CLI 用户 | 终端完成全流程 | 子命令齐全、帮助清晰、退出码可脚本判断 |
| 自动化脚本 | 使用 `--json` 管道消费 | 输出字段与 API 一致、错误可解析 |
| 维护者 | 边界请求/错误 | 请求体超限/非法 JSON/未知路由/方法错误有结构化响应 |

## 5. 用户故事

### US-001 流水线 CRUD API（P0）

作为集成方，我希望保存、列出、查看、更新、删除流水线定义。

**验收场景**

- **AC-001**：`POST /api/v1/pipelines` 保存前校验流水线，合法返回 201 与保存的定义；已存在返回 409；校验失败返回 422。
- **AC-002**：`GET /api/v1/pipelines` 返回全部流水线（按 id 升序）；`GET /api/v1/pipelines/{id}` 返回指定定义或 404。
- **AC-003**：`PUT /api/v1/pipelines/{id}` 要求路径 id 与定义 id 一致并重新校验；缺失 404；成功 200。
- **AC-004**：`DELETE /api/v1/pipelines/{id}` 删除并返回被删定义；缺失 404。
- **AC-005**：保存后的流水线可通过 `POST /api/v1/runs {"pipeline_id":"..."}` 运行。

### US-002 运行 API 完整化（P0）

作为集成方，我希望运行列表分页/过滤，并可按步骤读取日志。

**验收场景**

- **AC-006**：`GET /api/v1/runs?status=&pipeline_id=&page=&page_size=` 返回 `RunListResult { items, total, page, page_size }`；非法状态/分页返回 400。
- **AC-007**：`GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=N` 返回该步骤日志的 `LogChunk`；未知运行或步骤返回 404。
- **AC-008**：`POST /api/v1/runs` 支持内联定义或已保存 `pipeline_id`（既有行为保持）。

### US-003 统一请求校验与状态码（P0）

作为维护者，我希望所有 API 的请求体大小、JSON 错误与 HTTP 状态码一致。

**验收场景**

- **AC-009**：请求体超过限制（默认 1 MiB，`OPFORGE_MAX_BODY_BYTES` 可配置）返回 413 `PAYLOAD_TOO_LARGE`。
- **AC-010**：非法 JSON 请求体统一返回 400 `INVALID_JSON`；JSON 合法但模型/参数非法返回 400 `VALIDATION_ERROR`；流水线语义校验失败（创建/更新）返回 422 `UNPROCESSABLE_ENTITY`。
- **AC-011**：已知路径使用不支持的方法返回 405 `METHOD_NOT_ALLOWED`；未知路由返回 404 结构化错误。
- **AC-012**：不支持的 Content-Type（如 `application/xml`）返回 415 `UNSUPPORTED_MEDIA_TYPE`（无 Content-Type、`application/json`、`text/plain` 兼容接受）。
- **AC-013**：内部错误返回 500 `INTERNAL_ERROR`；错误响应形状统一为 `ApiResponse`（未知路由保留既有 `ApiErrorEnvelope` 兼容）。

### US-004 完整 CLI（P0）

作为 CLI 用户，我希望用 `opforge` 完成全流程。

**验收场景**

- **AC-014**：`opforge version`、`--help` 与全局 `--server <url>` / `--json` 可用；默认 server `http://127.0.0.1:8080`，可用 `OPFORGE_SERVER` 覆盖。
- **AC-015**：`operator list|get|register|activate|deprecate` 支持 `--file` 读取 JSON 客户端请求；输出人类可读或 `--json` 原始 API JSON。
- **AC-016**：`pipeline validate|save|list|get|delete` 可用；`save --file` 创建失败 409 时自动 PUT 更新。
- **AC-017**：`run start|list|get|logs|cancel` 可用；`run start` 支持 `--file`/`--pipeline-id`/`--run-id`/`--timeout-ms`/`--run-timeout-ms`/`--max-retries`；`run logs` 支持 `--offset`/`--step`。
- **AC-018**：退出码规范：0 成功；1 通用错误（本地文件错误、HTTP 4xx、`pipeline validate` 报告无效）；2 参数错误；3 服务端错误（HTTP 5xx 或连接失败）。参数错误与服务端错误可区分。
- **AC-019**：连接失败输出明确提示（含 server URL）；`--json` 模式输出结构化错误 JSON。
- **AC-020**：`--json` 输出字段与 API 响应一致。

### US-005 文档与端到端（P1）

作为维护者，我希望 API/CLI 文档齐全且端到端脚本可一键验证。

**验收场景**

- **AC-021**：`docs/api.md` 汇总全部接口（示例请求/响应、状态码、错误码）；README 增加 CLI 快速开始。
- **AC-022**：`scripts/e2e.sh` 自启停后端（临时数据目录与端口），用 CLI 完成注册 → 校验 → 保存 → 运行 → 状态/日志 → 取消，一键通过。
- **AC-023**：全 target check/test 通过、复杂度零违规、质量报告完成。

## 6. 功能需求

| 编号 | 需求 | 优先级 | 相关故事 |
| --- | --- | --- | --- |
| FR-001 | `shared` 扩展 `ErrorCode`：`InvalidJson`、`PayloadTooLarge`、`MethodNotAllowed`、`UnsupportedMediaType`、`UnprocessableEntity` 及构造器；`RunListResult` 模型 | P0 | US-003/002 |
| FR-002 | `runtime` 流水线持久化：保存（原子写）/读取/列表/删除，id 安全与保留字校验 | P0 | US-001 |
| FR-003 | 后端流水线 CRUD：`POST/GET/PUT/DELETE /api/v1/pipelines[/{id}]`，保存前校验与 422/409/404 映射 | P0 | US-001 |
| FR-004 | 运行列表分页/过滤（status、pipeline_id、page、page_size）返回 `RunListResult` | P0 | US-002 |
| FR-005 | 单步骤日志 `GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=` | P0 | US-002 |
| FR-006 | 请求体大小限制（默认 1 MiB，`OPFORGE_MAX_BODY_BYTES`）、非法 JSON `INVALID_JSON`、415/405/422/413 状态映射 | P0 | US-003 |
| FR-007 | CLI 使用 `argparse` 实现全局选项与全部子命令；`--server`/`--json`/`OPFORGE_SERVER` | P0 | US-004 |
| FR-008 | CLI HTTP 调用、响应解码、人类/JSON 输出、退出码 0/1/2/3 与连接失败提示 | P0 | US-004 |
| FR-009 | `docs/api.md`、README CLI 快速开始、`scripts/e2e.sh` | P1 | US-005 |
| FR-010 | 测试：CLI 解析/请求构建/格式化/退出码单测；API 边界与 CRUD/分页/步骤日志测试；e2e 脚本 | P0 | US-001–005 |

## 7. 非功能需求

| 编号 | 需求 | 可验证指标 |
| --- | --- | --- |
| NFR-001 | 全 target 检查/测试零警告 | `moon check/test --deny-warn --target all` 退出码 0（JS 需 Node） |
| NFR-002 | 既有 Sprint 1–5 功能不破坏（除明确的运行列表响应结构升级与错误码细分） | 回归测试通过并在 CHANGELOG/文档说明 |
| NFR-003 | 请求体限制可配置 | 环境变量生效并有测试 |
| NFR-004 | CLI 输出与 API 字段一致 | `--json` 原样输出 API JSON；单测覆盖格式与退出码 |
| NFR-005 | 复杂度门禁 | `tools/quality complexity --max 15` 0 违规 |
| NFR-006 | 覆盖率与变异观测 | 新增逻辑有测试；默认变异抽样得分 ≥ 80 |
| NFR-007 | 端到端脚本可移植 | 自启停、临时目录/端口、无外部服务依赖 |

## 8. 边界与异常场景

- 请求体超过 `OPFORGE_MAX_BODY_BYTES` → 413 `PAYLOAD_TOO_LARGE`；环境变量非法/非正数 → 回退默认 1 MiB。
- 非法 JSON → 400 `INVALID_JSON`；合法 JSON 但字段缺失/类型不符 → 400 `VALIDATION_ERROR`。
- 流水线创建/更新校验失败 → 422 `UNPROCESSABLE_ENTITY`；重复创建 → 409 `CONFLICT`；缺失 get/update/delete → 404。
- 流水线 id 为 `validate`/`plan` 或非安全路径组件 → 400 `VALIDATION_ERROR`。
- 运行列表 status 非法/分页非法 → 400；未知运行/步骤日志 → 404 `NOT_FOUND`。
- 已知路径错误方法 → 405 `METHOD_NOT_ALLOWED`；未知路径 → 404（结构化）。
- Content-Type 非空且不是 JSON（允许 `text/plain` 兼容）→ 415。
- CLI 参数缺失/未知/非法数字 → 退出码 2；文件读取失败 → 1；API 4xx → 1；API 5xx 或连接失败 → 3。
- `pipeline save --file` 创建冲突时自动更新；更新若仍需 id 一致。

## 9. 验收标准（汇总）

- [x] AC-001 ~ AC-023 全部通过
- [x] 流水线 CRUD、运行分页/过滤/步骤日志、请求体限制/状态码映射测试通过
- [x] CLI 单测与后端联调 e2e 脚本通过；退出码与 `--json` 可脚本消费
- [x] 全 target check/test 通过、复杂度零违规、质量报告完成
- [x] `docs/api.md` 与实现一致

## 10. 依赖与假设

- 依赖 Sprint 3–5 的算子/流水线/运行模型与持久化布局。
- 运行列表响应从 `Array[RunRecord]` 升级为 `RunListResult`（分页/过滤），相关测试/CLI/文档同步更新。
- CLI HTTP 使用 `moonbitlang/core/async/http`；测试以纯解析/构建/格式化单测 + `scripts/e2e.sh` 联调为主。

## 11. 澄清记录（Clarify）

| 问题 | 结论 | 影响 |
| --- | --- | --- |
| 流水线 POST 已存在如何处理？ | 409 `CONFLICT`；更新用 PUT | CLI save 自动回退 PUT |
| 流水线校验失败状态码？ | 创建/更新返回 422 `UNPROCESSABLE_ENTITY`；`/pipelines/validate` 仍 200 + 报告 | 区分语法/语义/业务校验 |
| 运行列表形状？ | `RunListResult { items, total, page, page_size }`，支持 status/pipeline_id 过滤 | 与算子列表风格一致 |
| 请求体大小默认与配置？ | 默认 1,048,576 字节，`OPFORGE_MAX_BODY_BYTES` 覆盖；超限 413 | 保护服务 |
| 415 判定？ | Content-Type 为空不拒绝；包含 `application/json` 或 `text/plain` 接受，其它拒绝 | 兼容既有测试/客户端 |
| 错误方法与未知路由？ | 已知路径错误方法 405；未知路径 404（保留既有 `ApiErrorEnvelope`） | 更新前序错误方法测试 |
| CLI 输出 JSON 形状？ | 原样输出 API 响应（`ApiResponse` 包装）；version 输出 `{"version":"0.1.6"}` 风格对象 | 脚本直接解析 |
| CLI 退出码映射？ | 0 成功；1 通用/4xx/校验无效；2 参数；3 5xx 或连接失败 | 文档与测试覆盖 |

## 12. 变更记录

| 日期 | 说明 |
| --- | --- |
| 0.1.6 实现 | 初版规格，流水线 CRUD、运行完整化、请求限制与 CLI 落地 |
| 0.1.6 发布 | 实现、测试、文档与质量报告完成，状态更新为 `Released` |
