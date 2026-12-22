# 验证记录（Sprint 9 / v0.1.9）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 任务：[tasks.md](tasks.md)
- 质量报告：[docs/quality/sprint-0.1.9.md](../../docs/quality/sprint-0.1.9.md)
- 状态：`Released`
- 版本：`0.1.9`

## 1. 验收场景核对

| AC | 验证方式 | 结果 | 证据 |
| --- | --- | --- | --- |
| AC-001 | `moon test --deny-warn --target native runtime/process_worker_wbtest.mbt` | 通过 | 路径归一化/cwd 越界/程序穿越/NUL/空白程序用例；既有 shell 拒绝测试 |
| AC-002 | 同上 | 通过 | 白名单解析/大小写/`.exe`/空=不限制/禁止程序用例 |
| AC-003 | `moon test --deny-warn --target native backend/app_wbtest.mbt`；既有后端请求体上限测试 | 通过 | 超时/并发默认与非法回退；1 MiB 请求体 413 既有用例 |
| AC-004 | `moon test --deny-warn --target native`/`wasm`/`wasm-gc shared/log_test.mbt`；`backend/app_wbtest.mbt` | 通过 | JSON 大小/深度/字符串/结构；81 层与 1 MiB 请求 JSON 验证 |
| AC-005 | `moon test --deny-warn --target native backend/router_wbtest.mbt` | 通过 | `InternalError` 消息替换为 `internal server error` |
| AC-006 | 文档审阅 | 完成 | `docs/security.md` 审计表（实现/测试映射） |
| AC-007 | `shared/log_test.mbt` `"structured log line contains fields and escapes text"` | 通过 | 字段/转义/可选字段省略 |
| AC-008 | `shared/log_test.mbt` `"log level parsing and threshold"` | 通过 | 大小写/`warn`/`warning`/非法回退/全阈值组合 |
| AC-009 | native 测试输出 stderr 日志（runtime/backend/mcp）与代码审阅 | 完成 | 运行开始/结束/失败/取消、响应、持久化、校验失败、工具调用日志 |
| AC-010 | MCP 现有测试 + `docs/mcp.md` + `scripts/e2e.sh` 检查（脚本未在沙箱运行） | 部分沙箱验证 | 日志均 `eprintln`；e2e 校验 stdout 全 JSON（需本地/CI 复验） |
| AC-011 | `runtime/run_store_wbtest.mbt` `"schema version mismatch and oversized json are rejected"` | 通过 | 未来 schema 运行记录/流水线错误含 `schema_version` |
| AC-012 | `runtime/operator_store_wbtest.mbt` 新增不兼容/深 JSON 用例 | 通过 | 备份 `.corrupt` 并空库继续 |
| AC-013 | 同上 + run_store 深 JSON 用例 | 通过 | 受限解析拒绝 81 层 JSON |
| AC-014 | `moon check --deny-warn --target all`；既有 MCP schema/工具测试 | 通过 | 生成/校验 `.mbti`；MCP schema 由 ParamSpec 派生测试通过 |
| AC-015 | `moon run tools/perf --target native` | 通过 | 输出 JSON 基线（见性能文档） |
| AC-016 | 文档审阅 | 完成 | `docs/performance.md` 含命令/样例/实测/波动说明 |
| AC-017 | `sh scripts/e2e.sh` 脚本审阅 + CLI 退出码/参数检查 | 沙箱未执行 | 脚本新增校验失败/执行失败/超时/MCP 无效流水线；Makefile 接入；需本地/CI 复验 |
| AC-018 | 文档审阅 | 完成 | README/architecture/mcp/sdd/roadmap/CHANGELOG/security/performance/known-issues/adr/sprint 更新 |
| AC-019 | `.github/workflows/stable_check.yml` 审阅 | 完成（CI 未在当前环境运行） | 全 target check/test、前端构建、fmt、复杂度、覆盖率 + Ubuntu e2e job |
| AC-020 | 门禁命令实测 | 通过（JS 测试/e2e 说明见下） | 见第 2 节 |

## 2. 门禁实测记录

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（无差异） |
| `moon check --deny-warn --target all` | 通过（0 错误 0 警告） |
| `moon test --deny-warn --target native` | 178/178 通过 |
| `moon test --deny-warn --target wasm` | 74/74 通过 |
| `moon test --deny-warn --target wasm-gc` | 74/74 通过 |
| `moon build frontend --target js` | 通过 |
| `moon build mcp --target native` | 通过 |
| `moon coverage analyze -- -f summary` | 全仓 4136/5141（80.5%）；业务包 3903/4639（84.1%） |
| `moon run tools/quality --target native -- complexity --max 15` | 43 文件/636 函数，max=15，违规 0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 20/20（100%），`total_found=2109` |
| `moon run tools/perf --target native` | 通过（基线见 `docs/performance.md`） |

## 3. 未执行项与原因

- `moon test --deny-warn --target js`：当前沙箱无 Node；CI 配置 Node 20。
- `sh scripts/e2e.sh` / `make e2e`：沙箱不允许 `sh`，升级执行请求未获批准；脚本已完成并接入 CI Ubuntu e2e job，需在本地 Git Bash/CI 复验。
- GitHub Actions workflow 实际运行结果：当前环境未提供 workflow 运行日志查询；发布后查看 CI。
- 标准 MCP 客户端人工交互：沿用 Sprint 8 in-process/stdio 测试与 e2e 脚本，无桌面客户端环境。

## 4. 结论

Sprint 9 规格的 T001–T010 与 AC-001–AC-020 已实现/验证（沙箱限制项已明确记录并在质量报告列出复验行动）；版本号 `0.1.9`、CHANGELOG、质量报告与规格包齐备，具备打 tag `v0.1.9` 发布条件。
