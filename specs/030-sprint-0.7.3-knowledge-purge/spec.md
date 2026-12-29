# Sprint 30 (v0.7.3) 规格：知识库按标签清理与清空

## 背景与现行事实

- 0.7.0/0.7.1/0.7.2 已交付知识列表分页/标签过滤、单条删除、批量删除（显式 id 列表）、统计与可移植文档包导入导出。
- 现有批量删除只接收最多 100 个显式 id；要清理某个标签下的全部文档或清空整个知识库，客户端必须先分页遍历再分批删，期间缺少统一的“预览命中 → 显式确认 → 一次锁内删除”语义，也缺少对损坏文件的统一跳过口径。
- 既有 `GET /api/v1/knowledge`、`GET /api/v1/knowledge/page`、单条删除/批量删除/统计/导出/导入、`SCHEMA_VERSION="1.0"` 与 21 个 MCP 工具必须保持兼容。

## 本次变更（delta）

### R1 shared 清理请求/结果模型与校验（additive）

- 新增 `KnowledgePurgeRequest { tag : String?, dry_run : Bool?, confirm : Bool? }`（Eq/Debug/ToJson/FromJson）。
- 新增 `KnowledgePurgeOptions { tag : String?, dry_run : Bool }`（Eq/Debug，仅内部规范化结果）。
- 新增 `validate_knowledge_purge_request(request : KnowledgePurgeRequest) -> Result[KnowledgePurgeOptions, OpforgeError]`：
  - `tag` 复用 `normalize_knowledge_tag_filter`：省略/null 匹配全部文档；否则 trim 后 1..64 字符，非法返回 `VALIDATION_ERROR`；
  - `dry_run` 缺省 false；`confirm` 缺省 false；
  - 当 `dry_run=false` 时要求 `confirm=true`，否则返回 `VALIDATION_ERROR`；`dry_run=true` 时允许省略 `confirm`，不执行删除。
- 新增 `KnowledgePurgeResult { dry_run : Bool, tag : String?, matched_ids : Array[String], deleted_ids : Array[String], deleted_count : Int32, skipped_corrupt_count : Int32 }`（Eq/Debug/ToJson/FromJson）：
  - `matched_ids` 为按 id 升序的可读命中文档 id；
  - `dry_run=true` 时 `deleted_ids=[]`、`deleted_count=0`；实际删除时 `deleted_ids` 与 `matched_ids` 顺序一致，`deleted_count == deleted_ids.length()`；
  - `skipped_corrupt_count` 为扫描期间因读取/解析/schema 校验失败而跳过的 `.json` 条目数，与列表/统计一致不删除损坏文件。

### R2 runtime 清理与清空（additive）

- runtime 新增 `purge_knowledge_documents(data_dir, request : KnowledgePurgeRequest) -> Result[KnowledgePurgeResult, OpforgeError]`：
  - 先调用 shared 校验（非法 tag 或未确认删除时立即返回错误，不扫描、不加锁、不写盘）；
  - 扫描 `knowledge/` 下 `.json` 文档，按 id 升序返回可读文档，损坏条目跳过并计入 `skipped_corrupt_count`；
  - 按规范化 `tag` 精确过滤（文档 tags 包含该 tag 即命中；`tag=None` 命中全部可读文档）；
  - `dry_run=true`：不获取数据目录锁、不删除任何文件，返回命中 id 与 `deleted_count=0`；
  - `dry_run=false`（必须已确认）：在单次 `with_data_lock` 内重新扫描并计算命中，逐项删除 `knowledge/<id>.json`（`allow_missing=true`）；任一删除失败返回 `INTERNAL_ERROR`；成功返回全部 `matched_ids`/`deleted_ids` 与计数；
  - 损坏文件保持原样，不因清空操作删除不可读条目；空知识库返回空结果且不报错。

### R3 REST / MCP / CLI（additive）

- REST：
  - `POST /api/v1/knowledge/purge`：请求体 `KnowledgePurgeRequest`；成功 200 `ApiResponse[KnowledgePurgeResult]`；非法 JSON 400 `INVALID_JSON`；结构/校验失败（含未确认实际删除）400 `VALIDATION_ERROR`；非 POST 405；
  - `purge` 加入知识路由保留字，不作文档 id。
- MCP：
  - 新增第 22 个工具 `knowledge_purge(tag?, dry_run?, confirm?)`（全部为可选参数：`tag` 字符串、`dry_run` 布尔、`confirm` 布尔；未知参数/类型错误返回校验错误）；
  - 工具面 21 → 22（9 平台 + 12 知识：ingest/search/answer/hybrid_search/list/get/delete/batch_delete/stats/export/import/purge + `suggest_pipeline`）。
- CLI：
  - 新增 `opforge knowledge purge [--tag tag] [--dry-run] [--confirm]`：构造 `POST /api/v1/knowledge/purge` 请求；
  - 本地用 shared 校验提前拒绝非法 tag 或未带 `--dry-run`/`--confirm` 的调用；
  - 人类输出首行 `knowledge purge: dry_run=<bool> matched=<n> deleted=<n> skipped_corrupt=<n>`，随后 `target: <id>` 与 `deleted: <id>` 行；`--json` 原样输出 API JSON；
  - 保留既有 `knowledge` 子命令行为不变。

### R4 一致性与安全

- 预览（`dry_run=true`）不改变任何文档或数据目录状态；未确认的实际删除被 API/MCP/CLI 拒绝且零删除。
- 实际删除后，被删文档在 `list/page/get/stats/search/answer/hybrid-search`、MCP Resources 与导出结果中一致移除；未命中标签的文档保持不变。
- 损坏文件不被扫描结果删除且被计入 `skipped_corrupt_count`；删除失败返回结构化错误。
- 已保存流水线与运行记录不因清理变化；`SCHEMA_VERSION="1.0"` 与 `<data_dir>/knowledge/<id>.json` 布局保持兼容。

## 验收标准（Given/When/Then）

- AC1 Given 合法/非法请求，When 调用 shared `validate_knowledge_purge_request`，Then 规范化 tag/dry_run；未确认实际删除、空 tag 或超长 tag 返回 `VALIDATION_ERROR`；`dry_run=true` 无 confirm 也可通过。
- AC2 Given 知识库含多个标签文档与一个损坏 `.json`，When 以 `tag` 过滤调用 `dry_run=true`，Then 返回按 id 升序的命中 id、`deleted_count=0`、`deleted_ids=[]`、`skipped_corrupt_count=1`，且文件全部保留；无 tag 预览命中全部可读文档。
- AC3 Given 已确认实际清理，When `tag` 命中部分文档，Then 仅命中可读文档被删除，未命中与损坏文件保留，`deleted_count == deleted_ids.length() == matched_ids.length()`；当 `tag=None` 且确认，Then 清空全部可读文档；空库结果全零且不报错；未确认调用零删除。
- AC4 Given REST，When `POST /api/v1/knowledge/purge`，Then 成功 200 `ApiResponse[KnowledgePurgeResult]`；非法 JSON 400 `INVALID_JSON`；校验/确认错误 400 `VALIDATION_ERROR`；非 POST 405；`purge` 为保留字拒绝作为文档 id。
- AC5 Given MCP，When `tools/list`，Then 返回 22 个工具且包含 `knowledge_purge`；参数白名单/类型/确认语义/预览与清理 roundtrip 与 REST 一致。
- AC6 Given CLI，When `knowledge purge [--tag] [--dry-run] [--confirm]`，Then 构造正确 HTTP 请求并格式化人类输出；本地拒绝非法 tag、缺确认非 dry-run 调用；JSON 模式原样输出。
- AC7 Given e2e，When 执行预览、未确认拒绝、按标签清理、清空全部、stats/list/search/MCP Resources 一致性检查，Then 跨入口闭环一致；全量测试、覆盖率、复杂度、diff coverage、定向变异与发布门禁通过。

## 非目标

- 回收站/恢复、更新历史/版本、全文过滤、配额管理、定时清理策略。
- 删除损坏文件或自动修复损坏文件；压缩导出/多文件分片；鉴权/TLS、MCP 传输扩展。
- 改变旧知识路由、工具与 `SCHEMA_VERSION="1.0"` 行为。
