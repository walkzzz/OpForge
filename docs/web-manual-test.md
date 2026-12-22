# opforge Web 控制台手测清单（v0.1.7）

- 版本：`0.1.7`
- 范围：算子目录、流水线工作区、运行列表/详情/日志/取消、错误与空态、刷新恢复
- 规格：[specs/007-sprint-0.1.7-web-console/spec.md](../specs/007-sprint-0.1.7-web-console/spec.md)
- 全接口文档：[docs/api.md](api.md)

## 1. 准备

```bash
moon build frontend --target js
# 可选：使用独立数据目录，避免污染默认 data
OPFORGE_DATA_DIR=data-web moon run backend --target native
```

打开 <http://127.0.0.1:8080/>（首次启动空库会写入 `text.length`、`echo` 种子算子）。

可选配置 API 基地址：

```text
http://127.0.0.1:8080/?api=http://127.0.0.1:9090
```

或页面脚本运行前设置 `globalThis.OPFORGE_API_BASE = "http://127.0.0.1:9090"`。

## 2. 主流程验收

| # | 步骤 | 期望结果 |
| --- | --- | --- |
| 1 | 打开 `/` | 顶栏显示 `opforge Web console` 与后端健康状态（`backend ok · opforge 0.1.7`）；导航含 Operators / Pipelines / Runs |
| 2 | 默认进入 Operators 页 | 显示种子算子 `text.length@1.0.0`、`echo@1.0.0`，含名称/状态/分类/运行时/标签；显示 total |
| 3 | 在 Keyword 输入 `echo`，点击 Apply filters | 列表仅显示 `echo`；清空后刷新恢复两个算子 |
| 4 | 在 Status 选择 `active` 后刷新；再选 `draft` 后刷新 | active 显示种子；draft 显示“No operators match...”空态引导 |
| 5 | 点击 `text.length@1.0.0` | 详情卡片显示状态/分类/模态/能力/参数表（text 必填 String、max_chars 默认 1000 范围 1..100000）；Active 算子显示可用的 Deprecate 按钮，Activate 禁用 |
| 6 | 打开浏览器 DevTools Network，确认无外部 CDN 请求 | 仅同源请求 `/api/v1/...`、`/frontend.js` |
| 7 | 切到 Pipelines 页 | 左侧 Saved pipelines 为空态引导；右侧编辑器预填默认 `pipeline-web-demo` JSON 模板 |
| 8 | 点击 Validate | Validation 区域显示 `Pipeline valid`（若种子未激活/缺少算子则逐条显示 error 与 step/field 定位） |
| 9 | 将编辑器 JSON 改成非法内容（如 `not json`）后点击 Validate | Validation 区域显示 `INVALID_JSON: request body must be valid JSON`，页面可继续编辑不白屏 |
| 10 | 把 id 改为 `pipeline-web-demo`（或保留），点击 Save | 显示 `Saved pipeline ...`；左侧列表出现该流水线；再次点击 Save 时遇到 409 自动 PUT 更新仍成功 |
| 11 | 点击左侧已保存流水线的 Load | 编辑器文本替换为该流水线 JSON；Validation/Save 状态清空 |
| 12 | 点击 Run（保持默认模板，或自定义） | 页面跳到 Run detail，显示运行记录与步骤 `count`、状态/尝试次数/输出；Logs 区域显示日志（含 `counted ...`）并随轮询增量刷新（终态显示 `log complete`） |
| 13 | 点击 Pause polling | 日志标题显示 `polling paused`；再点 Resume polling 恢复 `polling every 1.2 s` |
| 14 | 点击 Copy logs | 若有授权，剪贴板得到当前日志文本（无权限时静默不崩溃） |
| 15 | 切到 Runs 页 | 列表出现 `run-...`/`run-e2e` 等记录，展示 pipeline/status/created/duration；total 与分页控件正确 |
| 16 | 在 Status 选择 `succeeded` 后 Apply filters | 列表仅保留成功运行；改回 All 后恢复 |
| 17 | 在 Pipeline id 输入部分 id 后刷新 | 列表按 pipeline 过滤；无匹配显示空态引导 |
| 18 | 点击某条运行 id | 跳转 Run detail 并拉取详情与日志；步骤错误摘要（若有）可见 |
| 19 | 刷新浏览器（F5） | 页面回到 Operators 并重新拉取健康/算子；再次进入 Runs/Run detail 能重新拉取持久化数据与日志（不依赖客户端缓存） |

## 3. 取消运行验收（可选慢算子）

1. 通过 CLI/API 注册一个慢进程算子（例如 `sleep`/`ping` 模板）并保存流水线，或使用支持长运行的算子。
2. 通过 Runs 或 API 启动运行后立即在 Run detail 观察 `status: running`。
3. 确认 `Cancel run` 可用；点击后显示 `Requesting cancellation...` → `Cancellation requested`。
4. 等待轮询刷新后运行/步骤状态变为 `cancelled`，日志包含 `cancelled`；`Cancel run` 按钮禁用。

也可直接用 Sprint 6 的 `scripts/e2e.sh` 验证取消 API，再回到页面打开该运行查看结果。

## 4. 错误与空态验收

| 场景 | 操作 | 期望 |
| --- | --- | --- |
| 后端不可达 | 停止后端后刷新页面或点 Check health | 健康 pill 显示 `Backend unreachable: request failed: ...`；各页面请求失败显示错误框，导航与已有内容仍可见 |
| 未知运行（404） | 通过 API 删除/访问不存在运行的路径或直接使用过期链接 | Run detail 显示 `NOT_FOUND: run '...' not found` 错误与 Back to runs 按钮 |
| 校验失败 | 构造缺少算子的流水线（如 `operator_ref.id = "missing.op"`）并 Validate | 逐条显示 `error: OPERATOR_NOT_FOUND (step=...)` 及 message；不触发保存/运行白屏 |
| 运行失败 | 运行引用不存在输入或失败进程的流水线 | Run detail 显示运行/步骤错误摘要，取消按钮禁用 |
| 空算子 | 使用 `OPFORGE_DATA_DIR` 新建空库并设置 `OPFORGE_NO_SEED=1` 启动 | Operators 显示空态引导，可刷新 |
| 空流水线/空运行 | 新数据目录首次进入 Pipelines/Runs | 分别显示 “No saved pipelines yet...” / “No runs yet...” 引导 |

## 5. 回归检查

```bash
moon check --deny-warn --target all
moon test --deny-warn --target native
moon test --deny-warn --target wasm
moon test --deny-warn --target wasm-gc
moon build frontend --target js
```

记录结果到 `specs/007-sprint-0.1.7-web-console/verification.md` 与 `docs/quality/sprint-0.1.7.md`。
