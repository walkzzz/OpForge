# 任务清单：加固与 0.1.x 稳定版（v0.1.9）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 对应版本：`0.1.9`
- 状态：`Released`

## 追溯矩阵

| 需求 | 用户故事 | 验收场景 | 任务 | Sprint 任务 |
| --- | --- | --- | --- | --- |
| FR-001 | US-001 | AC-001–AC-002, AC-006 | T001, T009 | S9-T1 |
| FR-002 | US-001 | AC-003, AC-005, AC-006 | T002, T009 | S9-T1 |
| FR-003 | US-001 | AC-004, AC-006 | T002, T009 | S9-T1 |
| FR-004 | US-002 | AC-007–AC-010 | T003 | S9-T2 |
| FR-005 | US-003 | AC-011–AC-014 | T004 | S9-T3 |
| FR-006 | US-004 | AC-015–AC-016 | T005 | S9-T4 |
| FR-007 | US-004 | AC-017 | T006 | S9-T5 |
| FR-008 | US-004 | AC-018 | T007, T008 | S9-T6 |
| FR-009 | US-004 | AC-019–AC-020 | T008, T010 | S9-T7/T8 |

## Phase 1：安全边界

- [x] **T001** 进程调用安全策略与测试
  - 文件：`runtime/process_worker.mbt`、`runtime/process_worker_wbtest.mbt`、`runtime/executor.mbt`
  - 验收：`normalize_fs_path` 归一化；`validate_process_cwd` 防 `..`/前缀绕过/驱动器切换；程序空/NUL/`..` 与参数 NUL 拒绝；shell 拒绝；`OPFORGE_ALLOWED_PROGRAMS` 解析与 basename 大小写不敏感匹配（容忍 `.exe`）；测试 `"process cwd normalization and program allowlist"` 通过
  - 映射：FR-001 / AC-001, AC-002

- [x] **T002** JSON 限制与 HTTP 超时/并发/脱敏
  - 文件：`shared/json_limits.mbt`、`shared/log_test.mbt`、`backend/log.mbt`、`backend/app.mbt`、`backend/router.mbt`、`backend/app_wbtest.mbt`、`backend/router_wbtest.mbt`
  - 验收：`validate_json_limits` 处理大小/深度/字符串/转义/结构；backend 请求与 MCP 协议行受限；请求超时 `OPFORGE_REQUEST_TIMEOUT_MS`、并发信号量 `OPFORGE_MAX_CONCURRENCY`；`InternalError` 响应脱敏为 `internal server error`；新增测试通过
  - 映射：FR-002, FR-003 / AC-003–AC-005

## Phase 2：可观测性与兼容性

- [x] **T003** 统一结构化日志与关键操作接入
  - 文件：`shared/log.mbt`、`shared/log_test.mbt`、`runtime/log.mbt`、`runtime/executor.mbt`、`backend/log.mbt`、`backend/app.mbt`、`mcp/log.mbt`、`mcp/server.mbt`
  - 验收：`LogEntry`/`format_log_line` 字段与转义；`OPFORGE_LOG_LEVEL` 大小写不敏感与回退；runtime 运行开始/结束/失败/取消、backend 响应/持久化/校验失败/取消、MCP 工具调用日志；日志仅 stderr
  - 映射：FR-004 / AC-007–AC-010

- [x] **T004** schema_version 校验与数据文件限制
  - 文件：`runtime/operator_store.mbt`、`runtime/run_store.mbt`、`runtime/operator_store_wbtest.mbt`、`runtime/run_store_wbtest.mbt`
  - 验收：不兼容 `schema_version` 被拒绝且错误含 `schema_version`；深/超大 JSON 被拒绝；算子快照损坏备份 `.corrupt`；既有损坏测试保持通过
  - 映射：FR-005 / AC-011–AC-014

## Phase 3：性能、e2e 与文档

- [x] **T005** 性能基线工具与稳态优化
  - 文件：`tools/perf/moon.pkg`、`tools/perf/main.mbt`、`docs/performance.md`
  - 验收：固定样例输出注册表 1000 list/query、100 步计划、4 并发运行、日志追加吞吐 JSON；在临时目录运行可重复；基线数字记录到文档
  - 映射：FR-006 / AC-015, AC-016

- [x] **T006** 端到端脚本、Makefile 与 CI e2e
  - 文件：`scripts/e2e.sh`、`Makefile`、`.github/workflows/stable_check.yml`
  - 验收：e2e 增加校验失败/执行失败/超时与 MCP 无效流水线；`make e2e` 真正运行脚本；CI 新增 Ubuntu e2e job
  - 映射：FR-007 / AC-017, AC-019

- [x] **T007** 文档收口
  - 文件：`docs/security.md`、`docs/performance.md`、`docs/known-issues.md`、`docs/adr/0001-json-depth-size-limits.md`、`docs/adr/0002-structured-logging.md`、`docs/adr/0003-schema-version-policy.md`、`README.mbt.md`、`docs/architecture.md`、`docs/sdd.md`、`roadmap.md`、`sprints/sprint-0.1.9.md`
  - 验收：安全审计项映射测试；性能命令/样例/数据记录；已知问题与 ADR 完整；入口文档和环境变量更新
  - 映射：FR-008 / AC-018

- [x] **T008** 版本提升与变更记录
  - 文件：`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`、`CHANGELOG.md`、`docs/quality/sprint-0.1.9.md`
  - 验收：版本 `0.1.9` 与健康检查黄金串同步；CHANGELOG `[0.1.9]` 覆盖 Added/Changed/Fixed；质量报告含状态向量/门禁/覆盖率/复杂度/变异/缺陷闭环
  - 映射：FR-008, FR-009 / AC-018, AC-020

- [x] **T009** 安全审计清单核对与回归测试补齐
  - 文件：`docs/security.md`、对应测试文件
  - 验收：每项审计项有策略、错误码与测试映射；无未关闭高危项
  - 映射：FR-001–FR-003 / AC-006

- [x] **T010** 缺陷收敛、全量门禁与 v0.1.9 发布
  - 文件：仓库提交与 tag `v0.1.9`
  - 验收：`moon fmt`、`moon check --deny-warn --target all`、native/wasm/wasm-gc 测试、前端/MCP 构建、覆盖率、复杂度 0 违规、变异 ≥80%、性能基线、提交与附注 tag 完成
  - 映射：FR-009 / AC-019, AC-020

## 完成情况

- 全部 T001–T010 完成；详细门禁实测与沙箱限制说明见 [verification.md](verification.md) 与 [docs/quality/sprint-0.1.9.md](../../docs/quality/sprint-0.1.9.md)。
