# Checklist 011 · 需求就绪

- [x] 每条 FR 有验证方法（见 verification.md 追溯）
- [x] 兼容性约束明确（additive、默认零回归、schema 不变）
- [x] 非目标显式（外部派发/后台线程/远程/前端）
- [x] 错误语义固定（404/409/400；CLI 2/1）
- [x] 回滚路径定义（worker_id=None 旧行为；新文件可 revert）
- [x] 健康边界定义（==阈值 Active，>阈值 Offline；注入 now 测试）