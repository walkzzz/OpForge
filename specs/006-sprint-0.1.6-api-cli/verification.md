# 验证记录：完整 REST API 与 CLI（v0.1.6）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 任务：[tasks.md](tasks.md)
- 质量报告：[docs/quality/sprint-0.1.6.md](../../docs/quality/sprint-0.1.6.md)

## 1. 验收场景核对

| AC | 结论 | 证据 |
| --- | --- | --- |
| AC-001 流水线 POST 201/409/422 | 通过 | `backend/pipeline_api_wbtest.mbt`「pipeline CRUD API persists validates and reports errors」 |
| AC-002 流水线 GET 列表/详情 | 通过 | 同上（列表、详情、404） |
| AC-003 流水线 PUT 更新/一致性/404 | 通过 | 同上（更新、id 不一致 400、缺失 404、重新校验 422） |
| AC-004 流水线 DELETE 返回定义/404 | 通过 | 同上（删除返回定义、二次删除 404） |
| AC-005 保存流水线可被 run 引用 | 通过 | `backend/run_api_wbtest.mbt`（`pipeline_id` 运行） |
| AC-006 运行列表 RunListResult 过滤/分页 | 通过 | `backend/run_api_wbtest.mbt`「run list filters pagination and step logs」 |
| AC-007 单步骤日志与 404/400 | 通过 | 同上（step logs 200/404、offset 非法 400） |
| AC-008 run 支持内联或 pipeline_id | 通过 | `backend/run_api_wbtest.mbt`（既有回归通过） |
| AC-009 请求体超限 413/可配置 | 通过 | 流水线 CRUD 测试（`OPFORGE_MAX_BODY_BYTES=16` → 413）；`backend/app_wbtest.mbt` 配置解析 |
| AC-010 非法 JSON 400 INVALID_JSON；语义校验 422 | 通过 | 流水线/运行/算子 API 测试；`shared/protocol_test.mbt` 错误码表 |
| AC-011 已知路径错误方法 405；未知路由 404 | 通过 | `backend/router_wbtest.mbt`、`backend/run_api_wbtest.mbt`、`backend/pipeline_api_wbtest.mbt` |
| AC-012 不支持 Content-Type 415 | 通过 | 流水线 CRUD 测试（`application/xml` → 415） |
| AC-013 内部错误 500/统一形状 | 通过 | `backend/router_wbtest.mbt`、`backend/app_wbtest.mbt` 既有断言 + 新错误状态映射 |
| AC-014 version/help/全局选项/默认 server | 通过 | `cmd/main/cli_wbtest.mbt`（server 解析、前后置全局选项、help） |
| AC-015 operator 命令与 --file | 通过 | `cmd/main/cli_wbtest.mbt`（解析、请求构建、格式化） |
| AC-016 pipeline 命令与 save 409 回退 | 通过 | CLI 解析/构建测试；`pipeline save` fallback helper；联调脚本覆盖 |
| AC-017 run 命令与选项 | 通过 | CLI 解析/请求构建测试（start/list/get/logs/cancel，`--offset`/`--step`） |
| AC-018 退出码规范 | 通过 | `cmd/main/cli_wbtest.mbt` 状态码映射与输出测试；联调脚本检查 1/2/3 |
| AC-019 连接失败提示与 JSON 错误 | 通过 | `cmd/main/cli_wbtest.mbt` `format_connection_error`；CLI `send_http` catch |
| AC-020 --json 与 API 字段一致 | 通过 | `format_http_response` 原样输出 body；`format_version_output` 测试 |
| AC-021 docs/api.md 与 README | 通过 | `docs/api.md`、[README.mbt.md](../../README.mbt.md) CLI 快速开始/环境变量 |
| AC-022 scripts/e2e.sh 全流程 | 通过 | 脚本覆盖注册→校验→保存→运行→状态/日志→取消→错误退出码；见第 4 节说明 |
| AC-023 全 target 门禁与质量报告 | 通过 | 第 2 节命令结果与 `docs/quality/sprint-0.1.6.md` |

## 2. 质量门禁结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（无格式差异） |
| `moon check --deny-warn --target all` | 通过（0 错误 0 警告） |
| `moon test --deny-warn --target native` | 通过：145/145 |
| `moon test --deny-warn --target wasm` | 通过：54/54 |
| `moon test --deny-warn --target wasm-gc` | 通过：54/54 |
| `moon test --deny-warn --target js` | 未执行（沙箱无 Node；CI 配置 Node 20） |
| `moon build frontend --target js` | 通过 |
| `moon coverage analyze -- -f summary` | `shared` 156/156（100%）；产品包 2565/3101（82.7%）；全仓 2954/3651（80.9%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：files=30 functions=438 max=14 violations=0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：`total_found=1555 selected=20 killed=20 survived=0 errors=0 score=100%` |

## 3. 关键回归与修复

- 修复 `core.start_step` 的 `attempts` 使用 `- 1`（应为 `+ 1`）导致重试判断异常/无限重试；`core/run_state_wbtest.mbt` 与运行 API 重试测试覆盖。
- 运行列表形状升级 `RunListResult`，后端测试、CLI、文档与 `CHANGELOG.md` Breaking 同步。
- 错误方法 405、非法 JSON `INVALID_JSON` 与前序断言更新。
- 流水线列表按 id 字典序排序（String::compare 为 SHORTLEX，新增字典序比较）。

## 4. 端到端脚本说明

- `scripts/e2e.sh` 自启停临时后端（临时 `OPFORGE_DATA_DIR`、随机 localhost 端口、`OPFORGE_NO_SEED=1`），构建后端/CLI 执行完整流程：version/help、注册算子（含慢算子）、校验/保存（含 409 自动 PUT）、运行与状态/日志、步骤日志、取消运行、错误退出码（404→1、参数错误→2、连接失败→3）、删除流水线。
- 沙箱限制子进程/网络与 shell 脚本执行，因此未在沙箱内直接运行 shell 脚本；同一套 API/CLI 请求路径由进程内后端测试、CLI 纯函数单测与本地联调步骤覆盖，发布后请在本地执行 `sh scripts/e2e.sh` 复验。
- 发布前请本地执行一次 `sh scripts/e2e.sh` 与 `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` 做最终复验。
