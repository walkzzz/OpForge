# 研究记录（Sprint 9）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.9`

## 1. 现状审计结论

| 领域 | 现状（Sprint 8 结束） | 缺口 | 处理 |
| --- | --- | --- | --- |
| 子进程 | direct argv、无 shell、shell 程序拒绝、路径在数据目录内检查 | 路径未规范化，`..` 可绕过字符串前缀检查；程序/参数未拒绝 NUL 与程序路径 `..`；无白名单 | 增加词法规范化与程序策略/白名单 |
| HTTP | 请求体 1 MiB 上限、Content-Type 检查、统一错误映射 | 无请求超时与并发上限；`InternalError` 直接返回内部 message | 入口加信号量/超时；路由层脱敏 |
| JSON | 直接 `@json.parse` | 无深度/规模限制，深嵌套/超大文档可耗尽资源 | 共享预扫描限制并统一接入 backend/runtime/mcp |
| 日志 | backend 请求用 `println` 文本行；runtime 有零散 `eprintln` | 无统一字段、级别、请求/运行 id、错误码 | 共享结构化格式 + 各层日志适配 |
| 持久化 | 算子快照有基础解码；run/pipeline 直接解码 | 未统一校验 `schema_version`；深 JSON 未限制 | 加载前 schema 检查与受限解析；损坏备份 |
| 性能 | 无基线工具 | 无法重复观测注册表/规划/并发/日志性能 | 新增 `tools/perf` 与 `docs/performance.md` |
| e2e | 成功/取消/错误/MCP | 缺校验失败、执行失败、超时、MCP 无效流水线 | 扩展 `scripts/e2e.sh` 并接 `make e2e` |
| CI | check/frontend/fmt/test/complexity/coverage | 无 e2e job | 增加 Ubuntu e2e job |

## 2. 方案调研与选择

### 2.1 JSON 限制实现位置

- 备选 A：在各调用点分别检查。缺点：口径不一致、易遗漏。
- 备选 B：`shared/json_limits.mbt` 词法预扫描 + `parse_json_limited`。优点：target 无关、可单测、无外部依赖；字符串/转义处理简单明确；解析前拒绝避免资源耗尽。
- 结论：采用 B。预扫描只判断大小/深度/明显结构错误，最终合法性由 `@json.parse` 负责；对超限统一返回安全消息，不泄露解析器内部信息。

### 2.2 路径规范化

- 备选 A：调用操作系统 `realpath`。缺点：跨平台/异步 API 差异，且会触碰文件系统；项目要求词法判断即可防 `..`。
- 备选 B：纯词法 split/normalize（`shared` 无关，放在 `runtime/process_worker.mbt`）。优点：可单测、支持 POSIX 与 Windows 驱动器、无 IO。
- 结论：采用 B，并在文档/已知问题中说明不解析符号链接。

### 2.3 程序白名单策略

- 备选 A：默认严格白名单（只允许内置程序）。风险：破坏现有示例/自定义进程算子与既有测试（如 `/bin/sleep`、`ping.exe`、`git`），属于行为破坏。
- 备选 B：默认保持现状（无 shell + 路径/参数校验），通过 `OPFORGE_ALLOWED_PROGRAMS` 显式开启限制；匹配 basename、大小写不敏感、容忍 `.exe`。
- 结论：采用 B，兼顾兼容与可加固。

### 2.4 结构化日志格式

- 备选 A：文本 key=value。可读但难机器解析/嵌套字段。
- 备选 B：单行 JSON（`ts`/`level`/`component`/`message` + 可选 id/error_code）。与项目 JSON 契约一致，测试可用 `@json.parse` 断言字段。
- 结论：采用 B；输出统一走 stderr，避免污染 MCP stdout；级别通过 `OPFORGE_LOG_LEVEL` 配置。

### 2.5 schema_version 策略

- 备选 A：尝试忽略未知字段/版本。风险：静默误解数据。
- 备选 B：严格校验 `1.0`，不匹配明确错误；算子快照备份 `.corrupt` 后空库继续。0.1.9 不实现迁移框架。
- 结论：采用 B，符合 roadmap「提供迁移函数或明确错误，禁止静默损坏」，并在 ADR-0003/known-issues 记录未来迁移需求。

### 2.6 性能基线形式

- 备选 A：测试内断言绝对耗时。风险：机器噪声导致 flaky。
- 备选 B：独立 `tools/perf` 输出 JSON，文档记录固定样例与一次实测，不做阈值门禁。
- 结论：采用 B。

## 3. 实测发现（开发期）

- `normalize_fs_path` 与 `validate_json_limits` 初版圈复杂度分别为 23/17，超过 15 门禁；按职责拆分为路径拆分/归一化/拼接与字符串状态/深度跟踪/结构扫描辅助函数后满足 ≤15。
- 严格 schema 校验若在完整解码后才检查，缺少字段的未来数据会被误报为 corrupt；改为先从原始 JSON 提取 `schema_version` 再解码，使错误信息始终包含 `schema_version`。
- 白名单对 Windows 程序常见 `git.exe` 与配置 `GIT` 的匹配需要容忍 `.exe` 后缀，已在 `validate_program_allowlist` 处理并加测试。

## 4. 开放问题与结论

| 问题 | 结论 |
| --- | --- |
| 是否在 0.1.9 支持数据迁移？ | 否，仅拒绝并备份，迁移登记 known-issues/ADR |
| 日志是否可配置输出到文件？ | 否，保持 stderr；步骤日志已有独立文件 |
| 请求超时默认值？ | 30000ms，与本地演示体验平衡 |
| 并发默认值？ | 64，覆盖本地 HTTP 压测且限制资源 |
| e2e 是否在所有 CI OS 运行？ | 仅在 Ubuntu job 运行，Windows/macOS 保留本地 Git Bash 复验说明 |
