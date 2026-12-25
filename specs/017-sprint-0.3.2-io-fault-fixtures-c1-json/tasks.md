# Sprint 17 (v0.3.2) 任务

- [x] T1 C1 收口：`pipeline_report_is_invalid -> Result[Bool, String]`；`format_http_response` 显式 `INVALID_RESPONSE`；两函数定稿于 `cmd/main/http_response_policy.mbt`
- [x] T2 C1 测试：`cli_wbtest.mbt` 旧契约三处更新 + 不可解码 2xx 显式错误用例 + 三态直测
- [x] T3 C1 台账：`docs/quality/silent-fallback-ledger.md`（31 站点逐项判决，语义性降级 = 0）
- [x] T4 A2 夹具：`runtime/io_failure_wbtest.mbt`（data_lock / operator_rmw / operator_store / executor 强制失败 8 项；allowlist 与 lock-open 两项经实测剔除并显式接受）
- [x] T5.1 版本三处 0.3.2
- [x] T5.2 CHANGELOG [0.3.2]（显式契约变更）+ roadmap-0.3 Sprint 17 链接 + 台账
- [x] T5.3 `sprints-0.3/sprint-0.3.2.md` + `docs/quality/sprint-0.3.2.md` + `verification.md`
- [x] V1 info/fmt/check + 四目标 test + coverage 对比 + complexity + cΔ 三口径
- [x] V2 定向变异（`cmd/main/http_response_policy.mbt` 16/16=100%）+ e2e
- [x] R1 commit `d3a2d2f` + tag v0.3.2 + Git Data API 外发 + moon publish 0.3.2 200 OK
- [x] R2 复盘 45 条（0 blocker/3 major 历史已解决/29 minor/13 nit）+ 自迭代 7 提案未 apply + state.json 定稿 + 可视化交付