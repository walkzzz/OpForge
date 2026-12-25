# Sprint 19 (v0.3.4) 规格：组合子挖掘首切片（既有流水线高频子图统计与组合推荐）

- task_id: S19-0.3.4-composition-mining-2026-12-25
- 档位：M（新功能跨包：shared/backend/cmd；只读分析、零执行行为变更、无持久化格式变更、无库包公开 API 破坏）
- 基线：0.3.3（`ad667fb` + 补 `a3deaa6`，tag `v0.3.3`，origin/main=`a3deaa6`）
- 来源：`roadmap-0.3.md` Sprint 19（里程碑 M14）；`docs/quality/0.2.x-closure.md` §4 候选方向 1（组合子挖掘）。

## 1. 目标（What/Why）

1. **高频子图统计（纯函数）**：`@shared.mine_compositions(pipelines, query)` 读取已保存流水线定义（只读），枚举每条流水线 DAG 中所有长度 `2..max_pattern_length` 的有向简单路径（按步骤的 `operator_ref.id` 序列），统计每个算子组合的：
   - `support`：包含该组合的不同流水线数量（按流水线 id 去重）；
   - `occurrences`：所有流水线中该组合的有向简单路径出现总次数（同一流水线内多次出现累加）；
   - `pipeline_ids`：包含该组合的流水线 id 列表（字典序升序）。
2. **确定性推荐排序**：按 `support` 降序 → `occurrences` 降序 → 组合长度降序 → 算子 id 序列字典序升序 排序；同一输入集合无论流水线给定顺序如何，报告逐字段一致；`max_results` 截断确定性（`total_patterns` = 满足 `min_support` 的组合总数（截断前），`truncated = total_patterns > recommendations.length()`）。
3. **只读 API**：`GET /api/v1/analytics/compositions`（查询参数 `min_support` 默认 1（1..1000）、`max_pattern_length` 默认 3（2..4）、`max_results` 默认 20（1..200）），读取 `<data_dir>/pipelines/*.json` 并返回 `CompositionReport`；非法查询参数 → `400 VALIDATION_ERROR`；非 GET → `405 METHOD_NOT_ALLOWED`。
4. **CLI 形态**：`opforge analytics compositions [--min-support N] [--max-pattern-length N] [--max-results N] [--json]`（纯 HTTP 客户端，与既有命令一致）；人类可读输出确定性摘要。
5. **零执行行为变更**：不修改流水线/运行/算子存储，不触碰执行器与校验语义；既有 API/CLI/MCP 契约与测试零回归；全门禁绿。

Why：0.3.x 生态主线第二切片。S18 完成了「模板 → 生成 → 注册 → 运行」的供给端；本期在**只读分析端**回答「既有流水线里哪些算子组合最常一起出现」，为后续组合子模板/推荐（以及生成算子串联等能力）提供可复算、确定性排序的观测基线，不引入执行语义风险。

## 2. 事实基础（DISCOVER）

- 流水线模型（`shared/pipeline.mbt`）：`PipelineDefinition{ schema_version, id, name, description, steps : Array[StepSpec], edges : Array[StepEdge] }`；`StepSpec{ id, operator_ref : OperatorRef{ id, version? }, params, inputs, outputs, required_capabilities? }`；`StepEdge{ from_step, to_step }`。
- 持久化（`runtime/run_store.mbt`）：`list_pipelines(data_dir)` 读取 `<data_dir>/pipelines/*.json`，按 id 字典序返回；损坏/不支持 schema 的文件跳过并写 stderr 日志；无 `pipelines/` 目录返回空数组。验证通过的已保存流水线：step id 唯一、edge 端点存在、无自环、无重复 edge、无环、无孤立 step（`core/validation.mbt`）。
- 后端路由：`backend/router.mbt` 纯函数 `resolve_route(method, raw_path)` + `is_known_path`（405/404 分界）；`backend/app.mbt` `query_string` / `parse_query_map` / `optional_query_value` / `parse_pagination_value`（整数解析先例）与 `handle_api_route` 分发；`success_response(200, "OK", data)` 包装 `ApiResponse[T]`。
- CLI：`cmd/main/cli.mbt` `@argparse` 命令树、`parse_optional_int`、`query_path(base, query)`、`build_http_request`、`format_success_human`；`CliOperation` 枚举新增分支为 additive。
- 基线测试（v0.3.3）：native 355 / wasm 118 / wasm-gc 118 / js 120；业务覆盖 4912/5789=84.85%；复杂度 56 文件/744 函数 max=15 违规 0；cΔ WORKTREE 94.29%、真实区间 93.64%；e2e exit 0。
- 无既有 analytics/composition 端点或 CLI 命令（全仓 grep 0 命中）。

## 3. 设计（What，非 How 细节）

### 3.1 共享模型与默认值（`shared/composition.mbt`，新文件）

- 常量：`COMPOSITION_MIN_SUPPORT_DEFAULT=1`、`COMPOSITION_MIN_SUPPORT_MAX=1000`、`COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT=3`、`COMPOSITION_MAX_PATTERN_LENGTH_MIN=2`、`COMPOSITION_MAX_PATTERN_LENGTH_MAX=4`、`COMPOSITION_MAX_RESULTS_DEFAULT=20`、`COMPOSITION_MAX_RESULTS_MAX=200`。
- `CompositionQuery{ min_support : Int; max_pattern_length : Int; max_results : Int }`（`new` / `default`）。
- `CompositionRecommendation{ operators : Array[String]; support : Int; occurrences : Int; pipeline_ids : Array[String] }`。
- `CompositionReport{ pipelines_analyzed : Int; total_patterns : Int; truncated : Bool; min_support : Int; max_pattern_length : Int; max_results : Int; recommendations : Array[CompositionRecommendation] }`。
- 全部类型 `#derive(Eq, Debug, ToJson, FromJson)` + 标准 `pub extend`。
- `validate_composition_query(query)`：范围校验，错误为 `VALIDATION_ERROR`，消息含字段与合法区间：
  - `min_support must be between 1 and 1000`
  - `max_pattern_length must be between 2 and 4`
  - `max_results must be between 1 and 200`
- `mine_compositions(pipelines, query)`：先校验查询；再按 §3.2 统计并按 §3.3 排序与截断，返回 `Ok(CompositionReport)`；查询非法返回对应 `Err`。

### 3.2 子图统计口径

- 组合是**算子 id 序列**（`operator_ref.id`），忽略版本、参数、输入输出数据名。
- 对每条流水线：step id → 算子 id 映射；邻接表由 `edges` 构成（忽略端点不存在的 edge；同 from→to 重复 edge 去重；邻接顺序字典序）；从每个 step 出发 DFS 枚举所有**有向简单路径**（访问集合防环，长度达到 `max_pattern_length` 即停止扩展；最大长度 4，路径数量受控），每条长度 `2..max_pattern_length` 的路径贡献一次 occurrence。
- 同一流水线内重复出现的同一组合：`occurrences` 逐次累加，`support` 只计 1 次（按流水线 id）。
- 流水线按 `id` 字典序排序后再处理（保证输出与输入顺序无关）；非法/含环/缺端点的定义安全容忍（visited 防环、缺端点 edge 忽略），不抛错。
- 统计后按 `support >= min_support` 过滤。

### 3.3 确定性排序与截断

- 推荐排序比较器（稳定全序）：
  1. `support` 大者在前；
  2. `occurrences` 大者在前；
  3. `operators.length()` 大者在前；
  4. `operators` 字典序小者在前（逐元素字符串字典序，前缀短者在前）。
- `total_patterns` = 通过 `min_support` 过滤后的组合总数（`max_results` 截断前）。
- `recommendations` = 排序后前 `min(max_results, total_patterns)` 条；`truncated = total_patterns > recommendations.length()`。

### 3.4 HTTP 端点（backend）

- `GET /api/v1/analytics/compositions`：查询参数 `min_support` / `max_pattern_length` / `max_results`（缺省或空白取默认值；非整数或越界 → `400 VALIDATION_ERROR`）→ `@runtime.list_pipelines(data_dir)`（失败 → 500 `INTERNAL_ERROR`）→ `@shared.mine_compositions` → `200 OK` `CompositionReport`。
- 只读：不写任何文件；不改变 store。
- `POST/PUT/DELETE /api/v1/analytics/compositions` → `405 METHOD_NOT_ALLOWED`；未知路径 `/api/v1/analytics/*` → 404。
- 路由枚举新增 `MineCompositions`（`resolve_analytics_route` 辅助函数）；`is_known_path` 增加该路径。

### 3.5 CLI（cmd/main）

- 新顶层命令组 `analytics`，子命令 `compositions`，选项 `--min-support`、`--max-pattern-length`、`--max-results`（整数解析失败 → 本地参数错误 exit 2，消息 `<label> must be an integer`；范围交由服务端校验并返回 400）。
- `CliOperation::AnalyticsCompositions(CompositionOptions)`（`min_support?: Int32`、`max_pattern_length?: Int32`、`max_results?: Int32`）。
- 请求：`GET /api/v1/analytics/compositions` + 仅携带用户显式给出的查询参数。
- 人类输出：
  - 第 1 行：`pipelines: N analyzed, total patterns: M, shown: K, truncated: <true|false>`
  - 每条推荐一行：`<i>. <op1> -> <op2> ... [support=S occurrences=O pipelines=p1,p2]`（下标从 1 开始；`pipeline_ids` 以逗号连接）。
  - 无法解析成功响应时回退原始 body（与既有格式化器一致）。

## 4. 不在范围（Out of Scope）

- 不做自动创建/注册组合算子，不做组合模板生成（仅统计与推荐）。
- 不分析运行历史/日志/参数取值；数据源仅 `<data_dir>/pipelines/` 已保存定义。
- 不做跨版本算子语义等价判断（同 id 不同版本视为同一算子 id；版本忽略）。
- 不做持久化缓存/索引/物化视图（每次请求实时计算，报告可复算）。
- 不增加 MCP 工具（MCP 保持既有只读工具集；文档注明）。
- 不改任何既有路由、CLI 命令、执行/校验/并行语义与持久化 schema（`SCHEMA_VERSION` 仍 1.0）。

## 5. 验收标准（AC，可证伪）

- AC1（统计口径）：线性链 `a→b→c` 产出 `[a,b]`、`[b,c]`、`[a,b,c]`；跨流水线重复支持度累加且 `pipeline_ids` 升序去重；DAG 菱形分支的同一组合 `occurrences` 按路径数累加、`support` 仍按流水线计 1；单步/空流水线无组合；版本/参数不同但算子 id 相同视为同一组合。
- AC2（确定性）：同一组流水线逆序输入得到逐字节相同的报告 JSON；推荐序满足比较器全序（构造 `support`/`occurrences`/长度/字典序四层平局用例）；`max_results` 截断返回前 K 条且 `truncated=true`、`total_patterns` 为过滤后总数。
- AC3（查询校验）：缺省值 = 1/3/20；`min_support` 0/1001、`max_pattern_length` 1/5、`max_results` 0/201 全部 `VALIDATION_ERROR` 且消息含字段名与区间；`min_support` 过滤生效。
- AC4（安全容忍）：含环（a→b→a）、自环、重复 edge、指向不存在 step 的 edge 的畸形定义不会死循环/抛错，统计结果符合 visited 防环与 edge 去重口径。
- AC5（HTTP 端点）：`GET /api/v1/analytics/compositions` 200 返回正确报告（含默认值与显式查询参数、支持度过滤与截断）；非整数/越界参数 400 `VALIDATION_ERROR`；`POST` 等 405 `METHOD_NOT_ALLOWED`；响应后数据目录文件集合与 mtime 不变（只读）；既有路由/API 测试零回归。
- AC6（CLI）：`analytics compositions` 解析默认/显式参数、整数错误本地报错；请求路径与查询串正确；人类输出格式逐行匹配、`--json` 透传；既有 CLI 测试零回归。
- AC7（端到端）：e2e 新增「composition mining (0.3.4)」场景：保存两条含 `python.word_count → text.length` 的专用流水线（受控修订：e2e 以 `OPFORGE_NO_SEED=1` 启动，未注册 `echo`，改用已注册的 `python.word_count`；见 verification） → `analytics compositions --min-support 2 --json` 命中该组合且 `pipeline_ids` 含两条 → 连续两次调用输出逐字节一致 → `--min-support 999` 返回空推荐且 `truncated=false` → 人类输出含摘要行与推荐行 → `POST` 端点 405。
- AC8（门禁不降）：`moon check --deny-warn --target all` exit 0；native ≥ 355、wasm ≥ 118、wasm-gc ≥ 118、js ≥ 120；业务覆盖 ≥ 84.85%（4912/5789）；复杂度 max ≤ 15 违规 0；cΔ self-test PASS / WORKTREE ≥ 80% / 真实区间无漂移；e2e exit 0；定向变异（`shared/composition.mbt`）100% 或存活逐条说明。
- AC9（版本/文档/发布）：版本 0.3.4 三处；`.mbti` diff 逐条列出（新增类型/函数/枚举项）；CHANGELOG [0.3.4]（Added/Compatibility/Known boundaries）；docs：新增 `docs/composition-mining.md`，更新 api.md、known-issues.md、README.mbt.md、roadmap-0.3 Sprint 19 链接、sprints-0.3/sprint-0.3.4.md、docs/quality/sprint-0.3.4.md、specs/019/verification.md；commit + tag v0.3.4 + 外发 + `moon publish` 200 OK；复盘/自迭代/state 收口。

## 6. 风险与回退

- **复杂度**：DFS 与排序比较器保持单函数低圈复杂度（拆分为 `build_step_ops` / `build_adjacency` / `collect_path_patterns` / `record_pattern` / `compare_recommendations`）；预计 max ≤ 15，门禁实测。
- **路径爆炸**：DAG 简单路径数量随分支指数增长，`max_pattern_length` 上限 4 且 `min_support` 有界 1..1000；对病态高分支流水线无额外限制（已知边界，文档声明；真实流水线规模小）。
- **畸形存储**：cycle/缺端点 edge/重复 edge 安全容忍，不崩溃；损坏 JSON 由 `list_pipelines` 跳过并写 stderr（既有行为）。
- **只读保证**：handler 仅调用 `list_pipelines` + 纯函数；不调用 `save_*`；测试断言数据目录快照不变。
- 回退：删除 `shared/composition.mbt`、新增路由/CLI 分支与 e2e 场景即回 0.3.3 行为；无数据格式变更。