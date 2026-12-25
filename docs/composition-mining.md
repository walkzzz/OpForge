# 组合子挖掘（composition mining）

> 版本：0.3.4（Sprint 19 / 里程碑 M14）。只读分析：不修改任何已保存制品，不改变执行、校验与调度语义。

## 1. 目的

在已有流水线定义中统计「哪些算子经常按什么顺序一起出现」，输出可复算、确定性排序的组合推荐。数据源仅为数据目录下的已保存流水线（`<data_dir>/pipelines/*.json`），不读取运行历史、日志或参数取值。

## 2. 统计口径

- **组合**：算子 id（`operator_ref.id`）的有序序列，长度 `2..max_pattern_length`。忽略算子版本、参数、输入/输出数据名。
- **有向简单路径**：把流水线视为步骤 DAG（`edges` 为有向边），从每个步骤出发枚举所有不重复访问步骤的有向路径；每条长度 `L`（`2 ≤ L ≤ max_pattern_length`）的路径贡献该算子 id 序列的一次 occurrence。
  - 菱形/多分支 DAG 中同一算子序列经多条路径出现时按路径数累加 `occurrences`。
  - `support` 是包含该组合的**不同流水线 id 数量**（同一条流水线内出现多次只计 1 次支持度）。
- **`pipeline_ids`**：包含该组合的流水线 id 升序列表。
- **畸形定义容忍**：指向不存在步骤的 edge 被忽略；同 `from → to` 重复 edge 去重；自环与环由 visited 集合阻断（不会死循环）；损坏/不兼容 schema 的流水线文件由 `list_pipelines` 跳过并在 stderr 记录（既有行为）。

## 3. 确定性排序与截断

推荐按以下全序排序（与前序无关）：

1. `support` 降序；
2. `occurrences` 降序；
3. 组合长度（`operators.length()`）降序；
4. `operators` 字典序升序（逐算子 id 字典序，前缀短者在前）。

流水线输入先在纯函数内按 id 字典序排序，因此同一组流水线无论传入顺序如何，报告 JSON 逐字节一致。

- `total_patterns`：通过 `min_support` 过滤后的组合总数（`max_results` 截断前）；
- `recommendations`：排序后前 `min(max_results, total_patterns)` 条；
- `truncated = total_patterns > recommendations.length()`。

## 4. 查询参数与边界

| 参数 | 默认 | 合法范围 | 非法时 |
| --- | --- | --- | --- |
| `min_support` | `1` | `1..1000` | `400 VALIDATION_ERROR`：`min_support must be between 1 and 1000` |
| `max_pattern_length` | `3` | `2..4` | `400 VALIDATION_ERROR`：`max_pattern_length must be between 2 and 4` |
| `max_results` | `20` | `1..200` | `400 VALIDATION_ERROR`：`max_results must be between 1 and 200` |

- 查询参数为空/全空白按缺省值处理；非整数（如 `abc`、`1.5`）返回 `400 VALIDATION_ERROR`。
- 所有参数可省略；范围为显式校验（不做静默钳制）。

## 5. HTTP API

`GET /api/v1/analytics/compositions?min_support=2&max_pattern_length=3&max_results=20`

- 成功 `200 OK`，`ApiResponse<CompositionReport>`：

```json
{
  "ok": true,
  "data": {
    "pipelines_analyzed": 3,
    "total_patterns": 3,
    "truncated": false,
    "min_support": 1,
    "max_pattern_length": 3,
    "max_results": 20,
    "recommendations": [
      {
        "operators": ["a", "b"],
        "support": 2,
        "occurrences": 2,
        "pipeline_ids": ["p1", "p2"]
      }
    ]
  }
}
```

- 非 `GET` 方法（`POST`/`PUT`/`DELETE` 等）→ `405 METHOD_NOT_ALLOWED`（`{"ok":false,"error":{"code":"METHOD_NOT_ALLOWED",...}}`）。
- 未知路径（如 `/api/v1/analytics/other`）→ `404`。
- 读取 `list_pipelines` 失败（如目录不可读）→ `500 INTERNAL_ERROR`（消息脱敏为 `internal server error`）。

## 6. CLI

```bash
opforge analytics compositions
opforge analytics compositions --min-support 2 --max-pattern-length 3 --max-results 20
opforge analytics compositions --min-support 2 --json
```

- 仅携带显式给出的查询参数；整数解析失败在本地报错（exit 2，消息 `min-support must be an integer` 等）；范围校验由服务端返回 `400`。
- 人类可读输出：

```
pipelines: 3 analyzed, total patterns: 3, shown: 3, truncated: false
1. a -> b [support=2 occurrences=2 pipelines=p1,p2]
2. a -> b -> c [support=1 occurrences=1 pipelines=p1]
3. b -> c [support=1 occurrences=1 pipelines=p1]
```

- `--json` 输出原始 API JSON 响应。

## 7. 公开纯函数接口（`shared`）

- `validate_composition_query(query) -> Result[Unit, OpforgeError]`
- `mine_compositions(pipelines : Array[PipelineDefinition], query : CompositionQuery) -> Result[CompositionReport, OpforgeError]`
- 类型：`CompositionQuery`（`new` / `default`）、`CompositionRecommendation`、`CompositionReport`；常量 `COMPOSITION_MIN_SUPPORT_DEFAULT/MAX`、`COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT/MIN/MAX`、`COMPOSITION_MAX_RESULTS_DEFAULT/MAX`。

## 8. 已知边界

- 只统计**已保存**的流水线定义（`<data_dir>/pipelines/`）；不包含 `run start --file` 的临时内联定义或运行历史。
- 不分析参数取值/数据内容/运行结果；同 id 不同版本的算子视为同一算子 id。
- 不持久化缓存/索引/物化结果：每次请求实时计算（报告可复算）。
- 病态高分支 DAG 的简单路径数量随分支增长，`max_pattern_length` 上限 4 与 `max_results` 上限 200 限制了输出，但未对单条流水线路径枚举数设专门预算（真实流水线规模小；如需面向不可信大图请先设配额）。
- 未提供 MCP 工具；MCP 既有只读工具集不变。