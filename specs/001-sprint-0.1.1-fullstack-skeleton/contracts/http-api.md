# 契约：HTTP API（v0.1.1）

- 基础地址：默认 `http://127.0.0.1:8080`（由 `OPFORGE_ADDR` 配置）
- 字符编码：UTF-8
- JSON 响应统一 `Content-Type: application/json; charset=utf-8`

---

## 1. GET /api/v1/health

成功响应：

- 状态码：`200`
- Body：`HealthResponse`

```json
{
  "status": "ok",
  "service": "opforge",
  "version": "0.1.1"
}
```

字段语义见 [data-model.md](../data-model.md)。

其他方法：

- `POST /api/v1/health` 等未定义方法：返回 `404`（Sprint 1 统一按未知路由处理；后续可细化 405）。

---

## 2. 静态资源

### GET /

成功响应：

- 状态码：`200`
- `Content-Type: text/html; charset=utf-8`
- Body：`backend/index.html` 内容，包含 `<div id="app"></div>` 与 `<script src="/frontend.js"></script>`

### GET /frontend.js

成功响应：

- 状态码：`200`
- `Content-Type: application/javascript; charset=utf-8`
- Body：`moon build frontend --target js` 构建产物

产物缺失：

- 状态码：`503`
- Body：

```json
{
  "error": {
    "code": "FRONTEND_NOT_BUILT",
    "message": "frontend bundle missing; run `moon build frontend --target js`"
  }
}
```

### 其他路径

- 状态码：`404`
- Body：

```json
{
  "error": {
    "code": "NOT_FOUND",
    "message": "route not found: /api/v1/unknown"
  }
}
```

---

## 3. 通用错误响应

```json
{
  "error": {
    "code": "ERROR_CODE",
    "message": "human readable message"
  }
}
```

约束：

- 错误字段固定为 `error.code`、`error.message`。
- 不包含内部绝对路径、堆栈信息或环境变量。
- `message` 可被前端直接展示。

---

## 4. 前端请求约定

- 请求地址：`/api/v1/health`（同源相对路径）。
- 可接受响应：HTTP 2xx 且 Body 可被 `shared.HealthResponse` 解析。
- 失败分类：网络错误、非 2xx 状态、JSON 解析失败、类型不匹配，均映射为前端 `Failed` 状态与可读文本。
