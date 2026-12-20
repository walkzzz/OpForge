# 数据模型：001 工程地基与全栈骨架

本文件描述 Sprint 1 的共享类型与前端状态模型。所有后端/前端共享类型必须定义在 `shared` 包，并实现 `Eq`、`Show`（或 Debug）与 `ToJson`/`FromJson`。

---

## 1. HealthResponse

| 字段 | 类型 | 必填 | 约束 | 说明 |
| --- | --- | --- | --- | --- |
| `status` | `String` | 是 | 本版本固定 `"ok"` | 服务状态 |
| `service` | `String` | 是 | 固定 `"opforge"` | 服务标识 |
| `version` | `String` | 是 | 非空，等于 `OPFORGE_VERSION` | 服务版本 |

JSON 示例：

```json
{
  "status": "ok",
  "service": "opforge",
  "version": "0.1.1"
}
```

不变量：

- 字段名与 JSON 键完全一致（由 `#derive(ToJson, FromJson)` 生成，字段顺序与声明一致）。
- 反序列化缺失必填字段必须失败，不得静默使用空字符串（若 derive 行为不满足，需自定义 `FromJson` 并补测试）。

## 2. ApiError

| 字段 | 类型 | 必填 | 约束 | 说明 |
| --- | --- | --- | --- | --- |
| `code` | `String` | 是 | 大写下划线枚举字符串 | 机器可读错误码 |
| `message` | `String` | 是 | 非空、面向用户可读 | 人类可读错误说明 |

错误码约定（Sprint 1）：

| code | HTTP 状态 | 场景 |
| --- | --- | --- |
| `NOT_FOUND` | 404 | 未知路由 |
| `METHOD_NOT_ALLOWED` | 405 | 路由存在但方法不支持（预留） |
| `FRONTEND_NOT_BUILT` | 503 | 请求 `/frontend.js` 但产物不存在 |
| `INTERNAL_ERROR` | 500 | 未预期内部错误（不泄露细节） |

## 3. ApiErrorEnvelope

JSON 形状：

```json
{
  "error": {
    "code": "NOT_FOUND",
    "message": "route not found: /api/v1/unknown"
  }
}
```

说明：

- 响应头 `Content-Type: application/json; charset=utf-8`。
- 错误消息可包含请求路径，但不得包含文件系统绝对路径、堆栈或环境变量。

## 4. 版本常量

- 名称：`OPFORGE_VERSION`
- 类型：`String`
- 位置：`shared/version.mbt`
- 初值：`"0.1.1"`（发布时与 `moon.mod` 同步）
- 用途：`HealthResponse.version`、CLI `opforge version` 输出。

## 5. 前端状态模型（Frontend Model）

概念状态（具体类型名实现时确定，但语义一致）：

| 状态 | 说明 | 视图表现 |
| --- | --- | --- |
| `Loading` | 初始/刷新中 | “正在检查服务状态……” |
| `Loaded(HealthResponse)` | 请求成功且响应可解析 | 展示 `status`、`service`、`version` |
| `Failed(String)` | 网络失败、非 2xx、非法 JSON | 展示错误文本与重试按钮 |

消息（Message）至少包含：

- `CheckHealth`：触发/重试健康检查（可携带请求 effect）
- `HealthLoaded(Result[HealthResponse, String])`：请求完成

不变量：

- 状态转换是纯函数，不直接执行 IO；HTTP 作为 Rabbita effect/命令返回。
- 错误文本必须可读，不包含未处理的异常对象调试输出。

## 6. 包依赖图

```text
shared (target 无关)
  ▲          ▲             ▲
  │          │             │
core       backend       cmd/main       frontend
  ▲          │             │             │
runtime      └── native ───┘             └── js
```

- `shared` 无包依赖。
- `core` 依赖 `shared`（Sprint 1 仅占位）。
- `runtime` 依赖 `shared`、`core`（Sprint 1 仅占位，native）。
- `backend` 依赖 `shared`（native）。
- `frontend` 依赖 `shared` 与 `rabbita`（js）。
- `cmd/main` 依赖 `shared`（native）。
