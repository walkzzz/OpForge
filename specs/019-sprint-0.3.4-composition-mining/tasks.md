# Sprint 19 (v0.3.4) 任务卡

- task_id: S19-0.3.4-composition-mining-2026-12-25
- 基线：v0.3.3（`ad667fb` + 补 `a3deaa6`，tag `v0.3.3`）

## 执行任务（实现）

- [ ] T1 `shared/composition.mbt`：常量/模型/`validate_composition_query`/`mine_compositions`（纯函数、确定性排序与截断）
- [ ] T2 后端：`Route.MineCompositions` + `resolve_analytics_route` + `is_known_path`；`parse_composition_query` + `handle_composition_mining` + `handle_api_route` 分支
- [ ] T3 CLI：`CompositionOptions` + `CliOperation::AnalyticsCompositions` + `analytics_command` + `parse_analytics_operation` + `build_analytics_http_request` + `format_composition_report_body`
- [ ] T4 测试：`shared/composition_test.mbt`、`shared/composition_wbtest.mbt`、`backend/analytics_api_wbtest.mbt`、`backend/router_wbtest.mbt` 追加、`cmd/main/cli_wbtest.mbt` 追加（TDD 先 RED）
- [ ] T5 e2e：`scripts/e2e.sh` 新增「composition mining (0.3.4)」场景
- [ ] T6 文档与版本：0.3.4 三处、`docs/composition-mining.md`、api.md、known-issues.md、README.mbt.md、roadmap-0.3.md、CHANGELOG `[0.3.4]`、sprint 0.3.4、quality sprint-0.3.4

## 验证任务

- [ ] V1 info/fmt/check + 四目标 test + coverage 对比 + complexity + cΔ 三口径
- [ ] V2 定向变异（`shared/composition.mbt`）+ e2e 全场景
- [ ] V3 复盘 + 自迭代 + state 定稿 + 可视化仪表盘

## 发布任务

- [ ] R1 commit + tag v0.3.4 + Git Data API 外发 + `moon publish`
- [ ] R2 发布后回写（verification/tasks/sprint/quality）+ 补提交外发 + 最终交付