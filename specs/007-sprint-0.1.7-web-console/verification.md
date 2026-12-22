# 验证记录：Rabbita Web 控制台（v0.1.7）

- 规格：[spec.md](spec.md)
- 方案：[plan.md](plan.md)
- 任务：[tasks.md](tasks.md)
- 手测清单：[docs/web-manual-test.md](../../docs/web-manual-test.md)
- 质量报告：[docs/quality/sprint-0.1.7.md](../../docs/quality/sprint-0.1.7.md)

## 1. 验收场景核对

| AC | 结论 | 证据 |
| --- | --- | --- |
| AC-001 导航/健康状态/错误提示 | 通过 | `console/model_wbtest.mbt` health/navigation 测试；`frontend/view.mbt` header/nav；`docs/web-manual-test.md` 第 1、4 节 |
| AC-002 统一 API 封装/加载错误/空态 | 通过 | `frontend/api.mbt` Effect→@rhttp 映射与 `wrap_result`；`console/model.mbt` LoadState/error 处理；单测覆盖成功/失败/传输错误/空列表 |
| AC-003 API 基地址可配置/无 CDN | 通过 | `frontend/api.mbt` `api_url`（?api > OPFORGE_API_BASE > 同源）；`backend/index.html` 内联 CSS 无外部链接 |
| AC-004 算子列表筛选/搜索/刷新 | 通过 | `operator_query_path` 单测；`console/model.mbt` Filter/Refresh；`view_operators` 筛选表单与表格 |
| AC-005 算子详情参数/能力/进程命令 | 通过 | `view_operator_detail`/`view_param_table`；`OperatorDescriptor` shared 类型字段渲染 |
| AC-006 激活/废弃/反馈/空态 | 通过 | 单测 activate/deprecate 生命周期校验、ActionResult 成功/失败；`view_operator_detail` 按钮禁用与空态 |
| AC-007 JSON 编辑器/加载保存流水线 | 通过 | 单测 Load 编辑器文本、EditorInput；`view_pipeline_editor` textarea 与 Reset template |
| AC-008 校验报告逐条定位/错误提示 | 通过 | `validation_issue_location` 单测；Validated 成功/失败单测；`view_validation_panel` 显示 code/step/field/message |
| AC-009 保存 409 自动 PUT/刷新反馈 | 通过 | 单测 conflict→SavePipelineUpdate(id,text)、二次冲突不循环、成功刷新列表、错误映射；`cmd_save_pipeline_create/update` |
| AC-010 运行提交并跳转详情/日志 | 通过 | 单测 Run→RunPipeline effect、RunDone 跳转 PageRunDetail/FetchRunLogs/PollRun；`cmd_run_pipeline` |
| AC-011 保存列表/空态 | 通过 | 单测 Pipelines Loaded/失败；`view_pipeline_list` 空态文案 |
| AC-012 运行列表/过滤/分页/空态 | 通过 | 单测 Runs Refresh/FilterStatus/FilterPipelineId/PageDelta/Loaded/失败；`view_runs` 表格与 pager |
| AC-013 运行详情/步骤/终态禁用/取消 | 通过 | 单测 DetailLoaded/取消条件/终态禁用/CancelDone；`view_run_detail`/`view_run_steps` |
| AC-014 日志 offset 去重/eof/暂停/复制 | 通过 | `append_log_chunk` 单测重复/顺序/eof；TogglePolling 单测；`view_run_logs` Copy logs/自动滚动命令 |
| AC-015 刷新恢复/过期响应忽略 | 通过 | 单测 `DetailLoaded`/`LogsLoaded`/`CancelDone` 错 run_id 忽略；页面刷新由后端重新拉取 |
| AC-016 纯状态机 target 无关测试 | 通过 | `console/model_wbtest.mbt` 17 组测试在 native/wasm/wasm-gc 通过（367/388 行覆盖 94.6%） |
| AC-017 全 target 检查/测试/构建/复杂度/变异 | 通过 | 第 2 节结果 |
| AC-018 手测清单与文档 | 通过 | `docs/web-manual-test.md`、README/架构/SDD/路线图更新 |

## 2. 质量门禁结果

| 命令 | 结果 |
| --- | --- |
| `moon fmt` | 通过（无格式差异） |
| `moon check --deny-warn --target all` | 通过（0 错误 0 警告） |
| `moon test --deny-warn --target native` | 通过：162/162 |
| `moon test --deny-warn --target wasm` | 通过：71/71 |
| `moon test --deny-warn --target wasm-gc` | 通过：71/71 |
| `moon test --deny-warn --target js` | 未执行（沙箱无 Node；CI 配置 Node 20） |
| `moon build frontend --target js` | 通过 |
| `moon coverage analyze -- -f summary` | `shared` 156/156（100%）；`console/model.mbt` 367/388（94.6%）；产品包 2932/3489（84.0%）；全仓 3321/4039（82.2%） |
| `moon run tools/quality --target native -- complexity --max 15` | 通过：files=32 functions=538 max=14 violations=0 |
| `moon run tools/quality --target native -- mutation --max-mutants 20 --min-score 80` | 通过：`total_found=1555 selected=20 killed=20 survived=0 errors=0 score=100%` |

## 3. 关键回归与修复

- 抽出 target 无关 `console` 包解决 js-only 前端逻辑无法在沙箱运行测试的问题；`frontend` 仅保留视图与 @rhttp 映射。
- 修复后端 413 测试通过环境变量 `OPFORGE_MAX_BODY_BYTES=16` 并发影响其他测试的竞态：改为超过默认 1 MiB 的大请求体验证 413，并保留 `resolve_max_body_bytes_from` 纯函数单测。
- `console` 公共枚举改为 `pub(all)` 以允许外部包构造/匹配（消除 unused_constructor 警告）。
- 复杂度默认扫描路径加入 `console`；视图/状态机按页面/消息组拆分，复杂度 0 违规。

## 4. 未在沙箱执行项

- 浏览器端交互/视觉手测：沙箱无浏览器与 Node，按 [docs/web-manual-test.md](../../docs/web-manual-test.md) 清单在本地 `moon build frontend --target js` + `moon run backend --target native` 后执行。
- JS target 测试：沙箱无 Node；CI 配置 Node 20。
- 发布后请在本地复验 `sh scripts/e2e.sh` 与手测清单主流程。
