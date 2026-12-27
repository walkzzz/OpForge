# 算子注册表 REST API（v0.1.3）

- 对应版本：`0.1.3`（Sprint 3）
- 规格包：[specs/003-sprint-0.1.3-operator-registry/spec.md](../specs/003-sprint-0.1.3-operator-registry/spec.md)
- 协议模型：[docs/protocol.md](protocol.md)
- 统一响应包装：`ApiResponse[T]`（成功 `{"ok":true,"data":...}`，失败 `{"ok":false,"error":{"code","message"}}`）

所有接口路径前缀为 `/api/v1`，JSON 字段使用 `snake_case`，时间戳为十进制字符串（`created_at`/`updated_at`），枚举为 MoonBit 派生 flat 风格（如 `"Draft"`、`"Builtin"`、`["IntValue", 1000]`）。

---

## 1. 路由总览

| 方法 | 路径 | 说明 | 成功状态 |
| --- | --- | --- | --- |
| `POST` | `/api/v1/operators` | 注册算子版本 | `201 Created` |
| `GET` | `/api/v1/operators` | 列表筛选与分页 | `200 OK` |
| `GET` | `/api/v1/operators/{id}` | 获取最新 `active` 版本 | `200 OK` |
| `GET` | `/api/v1/operators/{id}/versions/{ver}` | 获取指定版本 | `200 OK` |
| `PUT` | `/api/v1/operators/{id}/versions/{ver}` | 更新草稿版本 | `200 OK` |
| `POST` | `/api/v1/operators/{id}/versions/{ver}/activate` | 激活草稿 | `200 OK` |
| `POST` | `/api/v1/operators/{id}/versions/{ver}/deprecate` | 废弃 active 版本 | `200 OK` |
| `DELETE` | `/api/v1/operators/{id}/versions/{ver}` | 删除草稿 | `200 OK` |
| `POST` | `/api/v1/operators/generate` | 模板生成算子（v0.3.3；v0.5.0 支持可选 `output_name`）：预览 `200` / 注册 `201` | `200 OK` / `201 Created` |
| `POST` | `/api/v1/operators/batch` | 原子批量注册（v0.3.3） | `201 Created` |

既有接口保持不变：`GET /api/v1/health`、`GET /`、`GET /frontend.js`；未知路由返回 `404` 与 `ApiErrorEnvelope`（`{"error":{"code","message"}}`）。

`generate` 与 `batch` 为本路由族的保留路径段（不能作为算子 `id` 出现在 `{id}` 位）；`GET /api/v1/operators/generate` 与 `GET /api/v1/operators/batch` 返回 `405`。两个端点的请求/响应与语义详见 [operator-generation.md](operator-generation.md)。

---

## 2. 生命周期与规则

```text
Draft --activate--> Active --deprecate--> Deprecated
  |                    |
  +--update/delete     +--(不可更新/删除/再次激活)
```

- 同 `(id, version)` 唯一；重复注册返回 `409 CONFLICT`。
- 同 id 可注册多个版本，互不覆盖；缺省查询返回版本号最高的 `active`（点分数字版本语义，缺失段补 0，非数字回退字典序）。
- 每个 id 最多一个 `Active`：注册为 active 或激活某版本时，同 id 其他 active 自动降级为 `Deprecated`。
- 仅 `Draft` 可更新（`PUT`）、删除（`DELETE`）、激活（`activate`）；仅 `Active` 可废弃（`deprecate`）。非法迁移返回 `409 CONFLICT`。
- 更新草稿时请求体 `id`/`version` 必须与路径一致，`created_at` 保留原值。
- 校验失败（空 id/name/version、参数重名、空枚举、`min_value > max_value` 等）返回 `400 VALIDATION_ERROR`。

---

## 3. 注册算子

```http
POST /api/v1/operators
Content-Type: application/json
```

请求体为完整的 `OperatorDescriptor`：

```json
{
  "schema_version": "1.0",
  "id": "text.upper",
  "name": "Text Upper",
  "version": "1.0.0",
  "category": "text",
  "modalities": ["text"],
  "description": "Uppercase text",
  "tags": ["text"],
  "runtime_kind": "Builtin",
  "params": [
    {
      "name": "text",
      "param_type": "String",
      "required": true,
      "description": "Input text"
    }
  ],
  "capabilities": {"cpu": true, "gpu": false},
  "status": "Draft",
  "created_at": "1700000000000",
  "updated_at": "1700000000000"
}
```

成功响应（`201`）：

```json
{
  "ok": true,
  "data": {
    "schema_version": "1.0",
    "id": "text.upper",
    "name": "Text Upper",
    "version": "1.0.0",
    "category": "text",
    "modalities": ["text"],
    "description": "Uppercase text",
    "tags": ["text"],
    "runtime_kind": "Builtin",
    "params": [
      {
        "name": "text",
        "param_type": "String",
        "required": true,
        "description": "Input text"
      }
    ],
    "capabilities": {"cpu": true, "gpu": false},
    "status": "Draft",
    "created_at": "1700000000000",
    "updated_at": "1700000000000"
  }
}
```

错误示例：

- 非法 JSON / 缺字段 / 校验失败：`400`，`{"ok":false,"error":{"code":"VALIDATION_ERROR","message":"request body is not a valid operator descriptor"}}`
- 重复 id+version：`409`，`{"ok":false,"error":{"code":"CONFLICT","message":"operator 'text.upper' version '1.0.0' already exists"}}`

---

## 4. 列表筛选与分页

```http
GET /api/v1/operators?category=text&modality=text&tag=basic&status=active&keyword=length&page=1&page_size=20
```

| 参数 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `category` | string | 无 | 分类精确匹配 |
| `modality` | string | 无 | `modalities` 包含该值 |
| `tag` | string | 无 | `tags` 包含该值 |
| `status` | string | 无 | `Draft` / `Active` / `Deprecated`（大小写不敏感） |
| `keyword` | string | 无 | 匹配 `id` / `name` / `description` / `tags` 子串 |
| `page` | int | `1` | 必须 `>= 1` |
| `page_size` | int | `20` | 必须 `1..100` |

排序规则：`id` 字典序升序；同 `id` 版本号降序。`total` 为筛选后的总数；分页越界返回空 `items`，`total` 不变。

成功响应（`200`）：

```json
{
  "ok": true,
  "data": {
    "items": [
      {
        "schema_version": "1.0",
        "id": "text.length",
        "name": "Text Length",
        "version": "1.0.0",
        "status": "Active",
        "...": "其余 OperatorDescriptor 字段"
      }
    ],
    "total": 2,
    "page": 1,
    "page_size": 20
  }
}
```

非法分页/非法 `status` → `400 VALIDATION_ERROR`。

---

## 5. 详情、更新与生命周期操作

### 5.1 最新 active

```http
GET /api/v1/operators/text.length
```

返回 `{"ok":true,"data":{...}}`；无 active 版本或算子不存在返回 `404 NOT_FOUND`。

### 5.2 指定版本

```http
GET /api/v1/operators/text.length/versions/1.0.0
```

### 5.3 更新草稿

```http
PUT /api/v1/operators/text.upper/versions/1.0.0
Content-Type: application/json

{ ...完整 OperatorDescriptor，description 等字段可改，id/version 必须一致... }
```

仅 `Draft` 可更新；非 draft → `409 CONFLICT`；`id`/`version` 与路径不一致 → `400 VALIDATION_ERROR`；不存在 → `404 NOT_FOUND`。

### 5.4 激活 / 废弃

```http
POST /api/v1/operators/text.upper/versions/1.0.0/activate
POST /api/v1/operators/text.upper/versions/1.0.0/deprecate
```

- `activate`：仅 `Draft` 合法；激活后返回 `status="Active"`，同 id 旧 active 自动变为 `Deprecated`。
- `deprecate`：仅 `Active` 合法；返回 `status="Deprecated"`。
- 非法迁移返回 `409 CONFLICT`；版本不存在返回 `404 NOT_FOUND`。

### 5.5 删除草稿

```http
DELETE /api/v1/operators/text.trim/versions/1.0.0
```

仅 `Draft` 可物理删除；非 draft 返回 `409 CONFLICT`；不存在返回 `404 NOT_FOUND`。成功返回被删除的描述符。

---

## 6. 错误码与 HTTP 状态映射

| ErrorCode（`error.code`） | HTTP | 典型场景 |
| --- | --- | --- |
| `VALIDATION_ERROR` | `400` | JSON 非法、缺字段、描述符校验失败、分页/筛选非法 |
| `NOT_FOUND` | `404` | 算子/版本不存在、无 active 版本 |
| `CONFLICT` | `409` | 重复注册、非法状态迁移、非 draft 更新/删除 |
| `TIMEOUT` | `408` | 超时（后续执行相关接口） |
| `CANCELLED` | `409` | 取消（后续执行相关接口） |
| `EXECUTION_FAILED` | `500` | 执行失败（后续执行相关接口） |
| `INTERNAL_ERROR` | `500` | 数据文件读写失败等内部错误 |

失败响应统一为：

```json
{"ok": false, "error": {"code": "CONFLICT", "message": "..."}}
```

---

## 7. 持久化、种子与环境变量

- 数据文件：`{OPFORGE_DATA_DIR:-data}/operators.json`。
- 环境变量 `OPFORGE_DATA_DIR`：覆盖数据目录；为空/空白时使用默认 `data`。
- 写入流程：先写 `operators.json.tmp`，再原子 `rename` 替换 `operators.json`；单进程内写操作由异步互斥锁串行化。
- 加载：文件不存在视为空库；文件损坏/结构非法时，备份为 `operators.json.corrupt`，输出可读错误日志，并以空库继续启动（服务不崩溃）。
- 种子数据：位于 `examples/operators/`（`text.length` 为 `Builtin`，`echo` 为 `Process`）。仅当注册表为空且未设置 `OPFORGE_NO_SEED=1`（或 `true`）时写入。
- 重启后端后，已注册/激活/废弃的算子状态仍然保留。

示例：

```powershell
# Windows PowerShell
$env:OPFORGE_DATA_DIR = "data"
$env:OPFORGE_NO_SEED = "1"   # 可选：关闭首次空库种子
moon run backend --target native
```

```bash
# Linux / macOS
OPFORGE_DATA_DIR=data OPFORGE_NO_SEED=1 moon run backend --target native
```

---

## 8. 快速调用示例

```bash
# 查看列表（首次启动含 2 个种子算子）
curl http://127.0.0.1:8080/api/v1/operators

# 查看种子算子详情
curl http://127.0.0.1:8080/api/v1/operators/text.length
curl http://127.0.0.1:8080/api/v1/operators/echo

# 注册草稿
curl -X POST http://127.0.0.1:8080/api/v1/operators \
  -H "Content-Type: application/json" \
  --data @examples/operators/text_length.json

# 激活
curl -X POST http://127.0.0.1:8080/api/v1/operators/text.length/versions/1.0.0/activate

# 筛选列表
curl "http://127.0.0.1:8080/api/v1/operators?status=active&category=text&page=1&page_size=10"
```
