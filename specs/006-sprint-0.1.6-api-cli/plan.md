# 技术方案：完整 REST API 与 CLI（v0.1.6）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.6`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.6.md](../../sprints/sprint-0.1.6.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`shared`（错误码/模型）、`runtime`（流水线/运行存储）、`backend`（REST API）、`cmd/main`（CLI，native）
- 依赖：`moonbitlang/core/argparse`、`moonbitlang/core/async/http`、`async/fs`、`json`、`string`、`env`、`encoding/utf8`
- 质量门禁：复杂度阈值 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 有规格与任务追溯（FR/AC ↔ 实现/测试）
- [x] 流水线存储位于 `runtime`，API 校验复用 `core` 校验器
- [x] 错误码/响应模型位于 `shared`，协议向后兼容说明清晰
- [x] 请求体限制与 Content-Type/方法/状态码统一映射
- [x] CLI 复用 `shared` 模型解码响应，输出与 API 字段一致
- [x] 测试覆盖 CRUD/分页/步骤日志/边界状态码/CLI 单测
- [x] 文档 `docs/api.md`、README CLI 快速开始与 e2e 脚本任务齐备
- [x] 版本与发布动作符合 `0.1.x` 规则

## 3. 技术决策

### D-001 扩展 ErrorCode 并集中 HTTP 状态映射

- 选择：`shared/error.mbt` 新增 `InvalidJson`、`PayloadTooLarge`、`MethodNotAllowed`、`UnsupportedMediaType`、`UnprocessableEntity` 及构造函数；`backend/router.mbt` 的 `status_reason_for_error` 统一映射：
  400（ValidationError/InvalidJson）、404、405、408、409、413、415、422、500。
- 理由：统一错误形状与状态码，便于 API/CLI/文档一致。
- 影响：`shared` 错误码表、协议文档与路由测试同步更新；未知路由保留 `ApiErrorEnvelope` 兼容。

### D-002 流水线 CRUD 与持久化

- 选择：`runtime` 增加 `save_pipeline`（原子写 `pipelines/<id>.json`）、`pipeline_exists`、`list_pipelines`、`delete_pipeline`；拒绝保留 id `validate`/`plan` 与不安全 id；POST 已存在 409；PUT 需存在且 id 一致；创建/更新保存前用 `build_execution_plan` 校验，失败返回 422。
- 理由：复用现有文件持久化和校验器；保存的流水线可被运行 API 通过 `pipeline_id` 引用。
- 影响：GET/DELETE 缺失返回 404；POST 201、PUT/DELETE 200。

### D-003 运行列表分页/过滤与步骤日志

- 选择：新增 `shared.RunListResult { items, total, page, page_size }`；`GET /api/v1/runs` 支持 `status`/`pipeline_id`/`page`/`page_size`；`runtime.read_step_logs` 提供单步骤日志；新增 `GET /api/v1/runs/{id}/steps/{step_id}/logs?offset=`。
- 理由：与算子列表接口风格统一；支持前端/CLI 分页与定位失败步骤。
- 影响：运行列表响应从数组升级为对象，更新既有测试、文档与 CLI。

### D-004 请求体限制、JSON/Content-Type/方法状态码

- 选择：`read_request_body` 读取后按 UTF-8 字节数检查，上限默认 1,048,576，`OPFORGE_MAX_BODY_BYTES` 覆盖（非法回退默认）；超限 413。JSON 解析失败返回 `INVALID_JSON`，模型/参数错误返回 `VALIDATION_ERROR`。Content-Type 非空且不包含 `application/json`/`text/plain` 返回 415。路由解析后若路径已知但方法不匹配返回 405 `METHOD_NOT_ALLOWED`，未知路径 404。
- 理由：统一边界行为；保留前序客户端兼容（无 Content-Type/text/plain）。
- 影响：前序错误方法测试与非法 JSON 断言同步更新；文档列出状态码映射清单。

### D-005 CLI 使用 argparse 与可测分层

- 选择：`cmd/main` 用 `@argparse` 定义全局 `--server`/`--json` 与 `operator`/`pipeline`/`run` 子命令；解析结果为纯 `CliInvocation`；`build_request`、`format_response`、`exit_code_for_status`、URL 配置解析均为纯函数并单测；`main` 负责 argparse 结果处理、文件读取、HTTP 调用与输出。
- 理由：纯函数覆盖参数解析/请求构建/输出格式/退出码，避免测试依赖真实网络；真实联调由 `scripts/e2e.sh` 覆盖。
- 影响：保留旧 `CliCommand`/`run_cli` 以兼容既有测试；新增 CLI 文档与帮助。

### D-006 CLI 输出与退出码

- 选择：`--json` 原样输出 API 响应体（本地/连接错误输出结构化 JSON）；人类输出解码 `shared` 模型打印摘要。退出码：0 成功；1 通用错误/本地文件失败/API 4xx/`pipeline validate` 报告无效；2 参数错误；3 HTTP 5xx 或连接失败。
- 理由：脚本可区分参数错误与服务端错误；JSON 字段与 API 一致。
- 影响：`pipeline validate` 对 `valid=false` 返回 1；`pipeline save` 先 POST，遇 409 自动 PUT。

## 4. 项目结构（新增/修改）

```text
shared/error.mbt / execution.mbt    # 新错误码、RunListResult
runtime/run_store.mbt               # 流水线 CRUD 存储、单步骤日志
backend/router.mbt / app.mbt        # 流水线 CRUD、运行分页/步骤日志、请求限制/状态码
cmd/main/*.mbt                      # argparse CLI、请求构建、格式化、HTTP 执行
docs/api.md                         # 全接口汇总
scripts/e2e.sh                      # CLI 全流程端到端脚本
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| shared | 新错误码映射/JSON、`RunListResult` 往返 | 单元测试 |
| runtime | 流水线保存/加载/列表/删除/保留字、单步骤日志、过滤分页辅助 | 白盒测试 |
| backend | 流水线 CRUD/422/409/404、运行分页/过滤/步骤日志、413/415/405/400/422/500、非法 JSON、步骤日志 | 进程内 HTTP 测试 |
| cmd/main | argparse 解析（全局选项位置/子命令/必填/非法数字）、请求构建（含 run request）、输出格式化、退出码、server 配置 | 白盒单元测试 |
| 端到端 | `scripts/e2e.sh` 自启后端 + CLI 全流程 | 脚本验证 |
| 全局 | check/test/complexity/coverage/mutation | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| 运行列表形状升级破坏旧测试/客户端 | 更新测试/文档/CLI；CHANGELOG 说明；保持字段命名一致 |
| 405 改变旧错误方法行为 | 更新旧测试与文档状态码清单；未知路径仍 404 |
| argparse 全局选项在子命令前后的存储差异 | 解析 helper 同时从顶层与子命令 Matches 读取选项/flag，并加测试 |
| CLI 网络失败/JSON 解码异常 | 统一 catch 映射到退出码 3/1，输出明确错误并支持 `--json` |
| 请求体限制读取后判断占用内存 | `OPFORGE_MAX_BODY_BYTES` 可调；默认 1 MiB；文档说明 |
| 复杂度超阈值 | 拆分请求处理、流水线/运行路由、CLI 请求/格式化 helper；复用 complexity 门禁 |

## 7. 实施阶段

1. SDD 规格/方案/数据模型/契约/任务文档
2. `shared` 错误码/RunListResult + `runtime` 流水线存储/步骤日志
3. 后端流水线 CRUD、运行分页/步骤日志、请求限制与状态码映射
4. CLI argparse 解析/请求/格式化/HTTP 执行 + 单测
5. `docs/api.md`、README、`scripts/e2e.sh`、质量门禁与 v0.1.6 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
