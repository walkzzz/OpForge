# Sprint 23 Tasks

## Test List

- T-01 分块：多段落按空行/长度切分、长段落硬切、空内容返回空数组。
- T-02 分词与检索：英文大小写不敏感、中文单字/二元组、标题/标签加权、排序确定性、limit 截断、空查询返回空命中。
- T-03 文档构建校验：非法 ID、空/超长标题、空/超长正文、过多/非法标签、`chunk_count` 计算。
- T-04 runtime 入库/读取/列表/更新：自动 ID、保留 `created_at_ms`、schema_version 校验、损坏文件报错、锁内持久化。
- T-05 MCP 工具定义：13 个工具与四个新工具 JSON Schema；未知字段拒绝。
- T-06 MCP 往返：`knowledge_ingest` → `knowledge_search`（命中含引用片段）→ `knowledge_list` → `knowledge_get`；非法 ID/标题返回结构化错误。
- T-07 交付文件：Skill、Rules、MCP 配置与知识库文档内容一致。
- T-08 版本与文档：0.6.0 四处版本一致；README/CHANGELOG/docs 同步；既有 9 工具零回归。

## 任务

- [x] T01 写规格/计划/任务卡（本目录）
- [x] T02 先写 shared 测试（T-01..T-03）
- [x] T03 实现 `shared/knowledge.mbt`
- [x] T04 先写 runtime 测试（T-04）
- [x] T05 实现 `runtime/knowledge_store.mbt`
- [x] T06 先写 MCP 协议/工具测试（T-05/T-06）
- [x] T07 实现 MCP 四工具与 schema
- [x] T08 创建 `skills/opforge/` 与 `knowledge/` 交付文件（T-07）
- [x] T09 升版 0.6.0 并同步文档（T-08）
- [x] T10 全门禁、e2e、定向变异、CSIV 收口与发布