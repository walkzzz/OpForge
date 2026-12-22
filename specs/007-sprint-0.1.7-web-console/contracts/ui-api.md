# 契约：Web 控制台与 REST API 映射（v0.1.7）

- 全接口文档：[docs/api.md](../../../docs/api.md)
- 手测清单：[docs/web-manual-test.md](../../../docs/web-manual-test.md)

## 1. 页面与导航

| 页面 | 触发 | 加载/刷新行为 |
| --- | --- | --- |
| 算子（默认） | 初始加载 / 导航 | 初始 `FetchOperators`；筛选后点击刷新 |
| 流水线 | 导航 | 首次进入 `FetchPipelines`；可加载保存项到编辑器 |
| 运行 | 导航 / 返回 | 首次进入 `FetchRuns`；过滤/分页刷新 |
| 运行详情 | 列表点击运行 / 提交运行成功 | 拉取详情 + 日志（offset=0）；运行中按 1.2s 轮询 |

## 2. API 调用与状态映射

| 操作 | 请求 | 成功处理 | 失败处理 |
| --- | --- | --- | --- |
| 健康检查 | `GET /api/v1/health` | 顶部显示 status/service/version | 显示离线提示，其余导航仍可用 |
| 算子列表 | `GET /api/v1/operators?page=&page_size=&status=&category=&modality=&tag=&keyword=` | 更新 items/total/page/page_size | 列表错误区显示；保留导航 |
| 算子激活/废弃 | `POST /api/v1/operators/{id}/versions/{ver}/activate|deprecate` | 更新详情并刷新列表 | 操作区错误提示 |
| 流水线列表 | `GET /api/v1/pipelines` | 更新保存列表 | 列表错误区 |
| 校验 | `POST /api/v1/pipelines/validate` body=编辑器文本 | 展示报告（valid、errors、warnings；逐条 code/step/field/message） | 展示 `INVALID_JSON`/`VALIDATION_ERROR` 消息 |
| 保存 | 先 `POST /api/v1/pipelines`；若错误码 `CONFLICT` 且可解析 id，则 `PUT /api/v1/pipelines/{id}` | 保存成功提示并刷新列表 | 错误提示；保留编辑器内容 |
| 运行 | `POST /api/v1/runs` body=编辑器文本（内联流水线） | 切换运行详情，加载日志；若记录仍活动则轮询 | 运行错误区 |
| 运行详情 | `GET /api/v1/runs/{id}` | 更新运行/步骤/错误；活动且轮询开启则安排 `PollRun` | 404/网络错误显示并保留返回列表 |
| 全运行日志 | `GET /api/v1/runs/{id}/logs?offset=N` | 按 offset 追加；`eof` 标记；继续按需轮询 | 日志区错误，不覆盖步骤信息 |
| 取消运行 | `POST /api/v1/runs/{id}/cancel` | 更新记录并提示；终态禁用按钮 | 取消错误提示 |

## 3. 状态显示约定

- 按钮在请求进行中显示 loading 文案或禁用；终态运行（Succeeded/Failed/Cancelled）禁用取消。
- 算子操作按钮：仅 Draft 显示可用激活；仅 Active 显示可用废弃；Deprecated 显示无可执行操作。
- 空态：无算子匹配显示筛选/刷新引导；无保存流水线显示“No saved pipelines”；无运行显示“No runs yet”。
- 日志空态：未加载/无输出显示提示；`eof=true` 显示 “log complete”；暂停轮询显示可恢复按钮。
- 错误文本优先使用 `ApiResponse.error` 的 `CODE: message`；网络/解析失败显示 `request failed: ...`。

## 4. 基地址配置

- 默认：同源相对路径（请求 `/api/v1/...`）。
- 覆盖顺序：`?api=<base>` 查询参数 > `globalThis.OPFORGE_API_BASE` > 默认。
- 拼接规则：去掉 base 末尾 `/`，以 `/api/...` 开头；空 base 保持相对路径。

## 5. 手工验证入口

```bash
moon build frontend --target js
moon run backend --target native
# 打开 http://127.0.0.1:8080/
```
