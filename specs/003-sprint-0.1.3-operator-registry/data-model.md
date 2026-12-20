# 数据模型：Sprint 3 算子注册表

## 1. 类型清单

| 包/文件 | 类型/接口 | 说明 |
| --- | --- | --- |
| `shared/registry.mbt` | `OperatorListResult` | 列表分页结果：`items`、`total`、`page`、`page_size` |
| `shared/registry.mbt` | `OperatorSnapshot` | 持久化快照：`schema_version`、`operators` |
| `core/registry.mbt` | `OperatorStore`（trait） | `list()`、`get(id, ver)`、`put(descriptor)`、`remove(id, ver)` |
| `core/registry.mbt` | `MemoryOperatorStore` | 内存实现，测试/注入使用 |
| `core/registry.mbt` | `OperatorFilter` | 筛选条件与分页：`category`、`modality`、`tag`、`status`、`keyword`、`page`、`page_size` |
| `runtime/operator_store.mbt` | `FileOperatorStore` | 文件存储实现，持有数据目录、算子内存数组与异步互斥锁 |
| `backend/router.mbt` | `OperatorRoute`/`Route` | 算子 API 路由决策 |

## 2. 持久化结构

文件：`{OPFORGE_DATA_DIR:-data}/operators.json`

```json
{
  "schema_version": "1.0",
  "operators": [
    {
      "schema_version": "1.0",
      "id": "text.length",
      "name": "Text Length",
      "version": "1.0.0",
      "category": "text",
      "modalities": ["text"],
      "description": "Count characters in text",
      "tags": ["text", "basic"],
      "runtime_kind": "Builtin",
      "params": [],
      "capabilities": {"cpu": true, "gpu": false},
      "status": "Active",
      "created_at": "1700000000000",
      "updated_at": "1700000001000"
    }
  ]
}
```

原子写流程：

1. 确保数据目录存在（`mkdir recursive allow_existing`）。
2. 序列化 `OperatorSnapshot` 写入 `operators.json.tmp`。
3. `rename(tmp, operators.json, replace=true)`。
4. 任一步失败返回 `INTERNAL_ERROR`，保留原目标文件。

加载流程：

1. 文件不存在 → 空注册表。
2. 读取失败/JSON 解析失败/字段校验失败 → 原文件重命名为 `operators.json.corrupt`（已存在则替换）、输出可读错误日志、以空库继续（`load_operator_store` 返回 `Err`，后端捕获后继续）。
3. 成功 → 校验 `schema_version` 与每个算子描述符，然后装载。

## 3. 关键不变量

- `OperatorDescriptor`：`schema_version`/`id`/`name`/`version` 非空；参数名唯一且非空；`Enum` 值非空；`min_value <= max_value`。
- 同 `(id, version)` 唯一；同 id 可有多个版本，互不覆盖。
- 每个 id 最多一个 `Active` 版本；新 active 产生时同 id 旧 active 自动变为 `Deprecated`。
- 状态机：`Draft -> Active -> Deprecated`；仅 `Draft` 可更新/删除/激活；仅 `Active` 可废弃。
- 缺省查询（无版本）返回同 id 版本号最高的 `Active`；不存在返回 `NotFound`。
- 列表排序：`id` 字典序升序，同 `id` 版本号降序；`total` 为筛选后总数；分页参数 `page >= 1`、`1 <= page_size <= 100`。

## 4. 种子数据

| 文件 | 算子 |
| --- | --- |
| `examples/operators/text_length.json` | `text.length`，`Builtin`，`category=text`，active |
| `examples/operators/echo.json` | `echo`，`Process`，`category=text`，active |

仅当注册表为空且未设置 `OPFORGE_NO_SEED=1/true` 时加载。
