# 已知问题与限制（0.1.x / v0.1.9 起，持续更新）

本文档登记 0.1.x 稳定版已知的限制、非目标与后续计划。修复或变更状态时同步更新 [CHANGELOG.md](../CHANGELOG.md)。

## 1. 运行与部署

| 问题 | 影响 | 当前缓解/说明 | 计划 |
| --- | --- | --- | --- |
| 单写入进程约定 | 多个 backend/mcp/CLI 进程同时写同一数据目录可能互相覆盖 | 原子临时文件+重命名保证单文件不撕裂；文档约定同一数据目录同一时间只有一个写入进程 | 0.2.x 跨进程锁/存储引擎 |
| 无鉴权与 TLS | HTTP API/MCP 无身份认证与加密，任何能访问端口者可读/写/运行 | 后端默认绑定 `127.0.0.1:8080`；MCP 仅 stdio；对外部署需前置代理与访问控制 | 0.2.x |
| 无多租户/配额 | 无用户隔离与资源配额 | 请求并发/超时/请求体与 JSON 限制提供基础保护 | 0.2.x |
| 分布式/远程 Worker | 仅本机顺序执行与本地进程 Worker；0.4.0 在回环任务协议骨架上补齐租约/回收/取消，仍不含真实远程执行 | `0.4.0` 的远程任务协议见 [remote-worker-protocol.md](remote-worker-protocol.md)：租约过期可回收重排/失败，支持续租与取消；无鉴权/TLS、无流水线步骤远程调度；`worker_id` 运行提交仍本地执行 | 鉴权、多租户与真实远程调度推迟到后续版本 |
| GPU/CUDA | 不支持 GPU 调度与加速 | 算子能力字段可声明 `gpu`，执行忽略 | 0.2.x |
| 250+ 算子接入 | 仅内置 `text.length` 与示例/自定义进程算子 | 注册表与进程算子协议已就绪 | 0.2.x |

## 2. 安全边界限制

| 问题 | 影响 | 当前缓解/说明 |
| --- | --- | --- |
| 程序白名单非默认开启 | 未设置 `OPFORGE_ALLOWED_PROGRAMS` 时，注册的进程算子可启动任意非 shell 程序（受路径/cwd 校验） | 受信环境建议显式配置白名单；API 无鉴权时不要对不可信用户开放算子注册 |
| 路径检查为词法判断 | `normalize_fs_path`/`validate_process_cwd` 不解析符号链接、8.3 短路径或文件系统大小写别名 | 数据目录内不要放置指向外部的符号链接；运行账号应限制目录权限 |
| HTTP 请求超时与副效应 | 请求超时返回 `TIMEOUT`，但已开始的执行/文件写入可能继续完成 | 运行类请求通过运行记录/日志查询最终状态；超时默认 30s 可调 |
| 无请求体内容日志 | 日志只记录方法/路径/状态/错误码与 id，不含请求体 | 排障需结合业务日志/运行步骤日志 |
| 日志无轮转 | 结构化日志写 stderr，步骤日志写文件且不自动清理 | 由部署方重定向/轮转；手动清理数据目录 |

## 3. 数据与兼容性

| 问题 | 影响 | 当前缓解/说明 |
| --- | --- | --- |
| 无自动数据迁移 | 仅支持 `schema_version = "1.0"`；未来/旧版本会被严格拒绝（见 ADR-0003） | 算子快照备份 `.corrupt` 后空库继续；运行/流水线返回含 `schema_version` 的错误；未来版本需实现迁移函数 |
| 算子 ID/版本不可变路径 | 算子文件集中在 `operators.json`，无分片/索引持久化 | 1000 算子基线可接受；更大规模需持久化索引 |
| 运行记录/日志无清理策略 | `runs/` 持续增长 | 手动删除旧运行目录；后续提供保留策略 |
| JSON 限制为常量 | 1 MiB / 64 层限制不可通过环境变量覆盖 | 常量集中在 `shared/json_limits.mbt`；如需可配置在后续版本引入 |
| 无 schema 字段向前兼容扩展承诺 | MCP 工具参数新增可选字段保持兼容，破坏性变更需新版本说明 | 遵循 roadmap 版本与 CHANGELOG 约束 |

## 4. 功能与形态

| 问题 | 影响 | 当前缓解/说明 |
| --- | --- | --- |
| MCP 仅 stdio（v0.1.8；v0.6.0 工具面 13 个；v0.6.1 增 Resources/Prompts；v0.6.2 工具面 14 个；v0.6.3 工具面 16 个；v0.7.0 工具面 17 个；v0.7.1 工具面 19 个；v0.7.2 工具面 21 个；v0.7.3 工具面 22 个） | 不支持 HTTP/SSE 传输、Resource 订阅/通知与分页、Sampling/Elicitation；`resources/list` 仍无 cursor 分页 | 客户端以 stdio 启动 `mcp`；工具覆盖 9 个平台工具 + 12 个知识工具（含 `knowledge_answer`/`knowledge_hybrid_search`/`knowledge_delete`/`knowledge_batch_delete`/`knowledge_stats`/`knowledge_export`/`knowledge_import`/`knowledge_purge`）+ `suggest_pipeline`；`knowledge_list` 已支持可选 page/page_size/tag 但 Resources 列表仍全量；协议方法支持 initialize/ping/tools/resources/prompts；Resources 仅 `list`/`read`，Prompts 仅 `list`/`get`（无参数） |
| MCP Resources/Prompts 依赖 Agent 根目录（v0.6.1） | 未配置 `OPFORGE_AGENT_ROOT` 且 cwd 不是 OpForge 仓库根时，随包 `knowledge/*.md` 资源列表为空、`prompts/get` 返回 `-32603`；持久化知识资源不受影响 | 在客户端配置 `env.OPFORGE_AGENT_ROOT`（或 `cwd`）为 OpForge 仓库根；`skills/opforge/mcp.json` 与 [mcp.md](mcp.md) §2 已给出示例 |
| MCP Resources/Prompts 无缓存与分页（v0.6.1） | `resources/list` 每次扫描 `<agent_root>/knowledge/` 与 `<data_dir>/knowledge/` 并实时读文件；文档很多时列表/读取成本随数量增长，无 cursor 分页 | 单机小规模语料可接受；资源变更跨进程即时可见；分页/订阅/变更通知推迟到后续版本 |
| MCP Prompts 固定且无参数（v0.6.1） | 仅 `opforge-skill` 与 `opforge-rules` 两个提示词，不接受 `arguments`；不能按流水线/算子参数化注入 | 提示词原文直接取自 `skills/opforge/`，避免第二事实源；参数化模板与生成式采样不在本版范围 |
| MCP 不提供算子/流水线写入（v0.1.8；v0.6.0 新增知识写入；v0.6.2 新增只读建议） | 只能查询算子、校验/运行/建议流水线；可通过 `knowledge_ingest` 或 HTTP/CLI 写知识库 | 算子/流水线/Worker 写入走 REST/CLI/Web；知识文档写入走 `knowledge_ingest`、`POST /api/v1/knowledge` 或 `opforge knowledge ingest` |
| Web 控制台无自动浏览器 E2E | 仅手测清单与状态机单测 | 手测见 [web-manual-test.md](web-manual-test.md) |
| JS target 测试依赖 Node | 沙箱/无 Node 环境无法运行 JS 测试 | CI 配置 Node 20；本地未安装 Node 时可运行 native/wasm 测试与前端构建 |
| e2e 脚本依赖 POSIX `sh` 与 FIFO | Windows 原生 cmd/PowerShell 不能直接运行 | 使用 Git Bash/WSL 或 CI Ubuntu job；Windows 本地有 `scripts/push.cmd`/`quality.cmd` |
| 日志时间戳为墙钟毫秒 | 时钟回拨可能导致时间戳不单调 | 仅用于排障关联，不用于排序推断；运行记录有独立状态/时间字段 |
| 生成算子默认输出名（v0.3.3；v0.5.0 提供配置入口） | 未设置 `output_name` 的生成算子仍写 `output.txt`，两个都用默认值的生成算子仍因全局唯一输出名无法直接串联 | v0.5.0 起在生成请求中指定不同 `output_name`（如 `affix.txt` / `case.txt`）并同步流水线步骤 `outputs` 即可直接串联；旧请求与旧流水线保持兼容（见 [operator-generation.md](operator-generation.md) §4/§8）；流水线级输出重命名/自动改名仍不在范围 |
| 生成脚本路径要求绝对数据目录（v0.3.3） | 相对 `OPFORGE_DATA_DIR` 下子进程 cwd 不同可能找不到 `<data_dir>/generated/<script>` | 使用绝对数据目录（与既有外部算子对绝对脚本路径要求一致）；生成逻辑在预览响应中返回 `script_path` 可核对 |
| 生成落盘与注册非原子（v0.3.3） | 注册失败（如 409）时脚本已落盘，留下孤儿脚本 | 幂等落盘；孤儿脚本不影响注册表一致性，可手动清理 `<data_dir>/generated/` |
| 组合子挖掘仅统计已保存流水线（v0.3.4） | 数据源仅 `<data_dir>/pipelines/*.json`，不包含 `run start --file` 临时定义、运行历史、参数取值或日志 | 只读实时计算、无缓存；统计口径见 [composition-mining.md](composition-mining.md) §2/§8 |
| 组合子挖掘忽略版本与参数（v0.3.4） | 组合作算子 id 序列，同 id 不同版本视为同一算子；参数差异不区分 | 组合推荐用于结构发现；精确版本/参数差异请结合流水线定义查看 |
| 病态高分支 DAG 路径枚举（v0.3.4） | `max_pattern_length` 上限 4，但简单路径数量随分支指数增长，单条极端流水线可能枚举较多路径 | 真实流水线规模小；未设单流水线路径预算；不可信大图场景需先设配额（见 [composition-mining.md](composition-mining.md) §8） |
| 远程任务协议无鉴权/TLS（v0.3.5，v0.4.0 仍适用） | 任何能访问后端端口者可注册 Worker、投递/领取/续租/取消/完成/失败任务 | 明确限定受信 127.0.0.1 回环骨架；不得暴露公网；鉴权/TLS/多租户推迟（见 [remote-worker-protocol.md](remote-worker-protocol.md) §8） |
| 远程任务回收为显式/领取时触发（v0.4.0） | 无后台定时扫描进程；无人投递或调用 reclaim/claim 时，已过期 `Running` 任务会保持原状直到下一次触发 | 调用 `POST /api/v1/remote-tasks/reclaim` 或任意 Worker `claim` 即可回收；任务结果仍可按 GET/JSON 查询；后台自动重派推迟 |
| 显式 fail 不自动重试（v0.4.0） | Worker 回报的业务失败直接终态，不因 `max_attempts` 重排；自动重排只针对租约过期 | 如需重试由调用方重新投递；租约过期回收路径已按尝试上限重排或失败（见 [remote-worker-protocol.md](remote-worker-protocol.md) §5） |
| 远程任务仅 `echo` 参考实现（v0.3.5，v0.4.0 未变） | 不加载流水线执行引擎，无法把步骤真正派发到远端；未知 `kind` 仅回报 Failed | 参考 Worker 用于验证协议回环；真实远程执行与步骤调度推迟 |
| RAG 为本地词法检索（v0.6.0；v0.6.3 提供独立混合检索） | 默认 `knowledge_search` 仍无外部 Embedding/向量库，中文按单字+相邻二元组、英文数字按小写词切分；`knowledge_hybrid_search` 使用确定性 64 维 hashed embedding（词 token + ASCII 3-gram），不是语义模型，语义近义召回仍有限 | 离线可复现、无外部依赖；结果带 `document_id`/`chunk_index`/`source`/`snippet` 引用；混合检索由显式路由/工具/CLI 选择，`alpha=0` 退化为纯词法 |
| 可选 LLM 适配器边界（v0.6.3） | 仅支持显式配置的 OpenAI-compatible `/chat/completions` 非流式 HTTP 端点；无流式、工具调用、自动重试、多 Provider SDK；外部请求或响应错误返回 `INTERNAL_ERROR`，不静默降级到本地回答 | 默认不配置 `OPFORGE_LLM_PROVIDER`，纯本地 `local-extractive` 行为不变；配置错误可通过 `warnings`/错误码定位，外部密钥仅经环境变量注入且不落日志 |
| 知识库治理边界（v0.6.0；v0.7.0 增分页/标签过滤/单条删除；v0.7.1 增批量删除与统计；v0.7.2 增导出与导入；v0.7.3 增按标签清理/清空） | 已提供 `knowledge_list` 可选分页/标签过滤（`GET /api/v1/knowledge/page`、CLI `knowledge list --page/--page-size/--tag`）、`knowledge_delete` / `DELETE /api/v1/knowledge/{id}` / CLI `knowledge delete`、`knowledge_batch_delete` / `POST /api/v1/knowledge/batch-delete` / CLI `knowledge batch-delete --ids`（1..100，唯一 id，部分缺失报告）、`knowledge_stats` / `GET /api/v1/knowledge/stats` / CLI `knowledge stats`、`knowledge_export` / `GET /api/v1/knowledge/export[?tag=]` / CLI `knowledge export [--tag]`（按 id 升序可移植文档包，可选标签精确过滤）与 `knowledge_import` / `POST /api/v1/knowledge/import` / CLI `knowledge import --file [--overwrite]`（整包校验、1..100 篇、默认跳过/可选覆盖，非法整包零写入）与 `knowledge_purge` / `POST /api/v1/knowledge/purge` / CLI `knowledge purge [--tag] [--dry-run] [--confirm]`（按标签清理或清空全部可读文档，dry-run 预览零写入、实际删除必须 confirm=true，损坏文件跳过并计数、不被删除）；仍无回收站/恢复、更新历史/版本、全文过滤、配额管理、压缩/加密导出与多文件分片 | 分页在内存中按标签过滤后按 id 升序切片；单条删除在数据目录锁内移除单条 `knowledge/<id>.json`，批量删除在同一把锁内按请求顺序处理并报告缺失，已保存流水线/运行记录不回溯修改；统计实时读盘并跳过损坏项、同文档重复 tag 只计一次；导包跳过损坏项，超过 100 篇需按 tag 分组；导入先整包校验且失败不进入锁不写盘，校验后在单次锁内按包顺序原子写入/覆盖，恢复/跳过保持确定性；清理预览不获取数据目录锁/不写盘，实际清空在单次锁内重扫并逐项删除可读命中项，损坏文件保留并计入 `skipped_corrupt_count`；`page`/`stats`/`batch-delete`/`export`/`import`/`purge` 保留为路由字不可作文档 id |
| 知识搜索每次读盘重建分块（v0.6.0；v0.7.0 未变） | 无持久化倒排索引或缓存，分页/删除/检索均实时扫描 `knowledge/` 目录，文档量大时单次成本上升 | 适合文档级本地 RAG；后续需要时引入索引缓存；当前无后台索引线程 |
| 工作流建议器为本地启发式（v0.6.2） | 目标匹配基于词法命中与 id/name/description 规则，不做语义理解/LLM 规划；必填无默认参数由目标文本/保守默认值合成，可能不符合真实业务约束 | 建议结果附带算子/组合/RAG 证据与 warnings；草案不自动保存，运行前必须审阅、校验并按需修改参数 |

## 5. 质量与测试

| 问题 | 说明 |
| --- | --- |
| 变异测试为抽样 | 默认前 20 个变异体，非全量；本轮 20/20，后续可按范围扩大 |
| 覆盖率未强制 JS 前端 | native 覆盖率统计不包含 `frontend/*.mbt`（js-only） |
| 沙箱未执行 e2e/CI | e2e 脚本更新与 CI 配置已完成，需本地/CI 环境复验（质量报告已注明） |
| 性能基线为单机观测 | 不同机器/调试/发布构建差异较大，仅对比本机基线 |
