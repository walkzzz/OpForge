# Sprint 30 Tasks (v0.7.3)

- [x] 1. shared: 新增清理请求/选项/结果模型与 `validate_knowledge_purge_request`，补单测。
- [x] 2. runtime: 新增 `purge_knowledge_documents`（预览扫描、损坏计数、标签/全量、锁内删除），补白盒测试。
- [x] 3. backend: 新增 `PurgeKnowledge` 路由、`purge` 保留字与 REST handler，补路由/网关测试。
- [x] 4. MCP: 新增 `knowledge_purge` 工具（工具面 21→22）与参数校验/往返测试。
- [x] 5. CLI: 新增 `knowledge purge [--tag] [--dry-run] [--confirm]` 与输出格式/测试。
- [x] 6. e2e: 扩展预览、拒绝未确认、按标签清理、清空全部、跨入口一致性。
- [x] 7. 版本 0.7.3、文档与质量报告、全门禁、变异验证、提交/标签/推送/发布。