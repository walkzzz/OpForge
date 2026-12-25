# Sprint 19 (v0.3.4) 计划

## How（实现要点）

### T1 `shared/composition.mbt`（新文件，纯函数，全目标可编译）

- 常量 7 个（见 spec §3.1）。
- 类型 `CompositionQuery`、`CompositionRecommendation`、`CompositionReport`：`#derive(Eq, Debug, ToJson, FromJson)` + 四条 `pub extend`；`CompositionQuery::new/default`。
- `pub fn validate_composition_query(query) -> Result[Unit, OpforgeError]`：范围校验（消息与 spec §3.1 一致）。
- `pub fn mine_compositions(pipelines : Array[PipelineDefinition], query : CompositionQuery) -> Result[CompositionReport, OpforgeError]`：
  - 私有 `PatternAcc { operators : Array[String]; support : Int; occurrences : Int; pipeline_ids : Array[String] }`（或以 `Map[String, PatternAcc]` 存，key = 算子 id 用 `"\u{1F}"` 或 `"|"` 拼接；算子 id 按校验不含 `|`，用 `|`）。
  - 私有 `lex_compare_strings(a, b) -> Int`（逐字符 + 长度，String::compare 是 SHORTLEX 不用）。
  - 私有 `compare_operator_sequences(a, b) -> Int`。
  - 私有 `sorted_pipelines`：复制数组按 id 字典序排序。
  - 私有 `build_step_ops(pipeline)`：step id → operator_ref.id 的 `Map[String, String]`；`build_adjacency(pipeline, step_ops)`：`Map[String, Array[String]]`（忽略缺端点 edge、同 from→to 去重、目标列表字典序排序）。
  - 私有 `collect_path_patterns(adj, step_ops, node, max_len, visited, path, out : Array[Array[String]])`：DFS，将长度 2..max_len 的每条路径的算子 id 序列（复制的 `Array[String]`）追加到 `out`。
  - 私有 `record_pattern(acc_map, operators, pipeline_id)`：更新 occurrences/support/pipeline_ids（`contains` 判断当前流水线是否已计入；流水线按 id 处理，列表天然升序）。
  - 私有 `rank_recommendations(acc_map, query) -> (Int, Array[CompositionRecommendation])`：过滤 `support >= min_support`；计数 `total_patterns`；排序比较器（support desc → occurrences desc → length desc → operators lex asc）；截断 `max_results`。
  - 汇总 `CompositionReport`（字段见 spec）。
- 白盒辅助函数保持单函数低复杂度（目标 ≤ 12）。

### T2 后端

- `backend/router.mbt`：
  - `Route` 增加 `MineCompositions`。
  - 新私有 `resolve_analytics_route(http_method, segments) -> Route?`：`["api","v1","analytics","compositions"]` 且 `GET` → `Some(MineCompositions)`，其余方法/路径 `None`（由 `is_known_path` 决定 405）。
  - `is_known_path` 增加 `["api","v1","analytics","compositions"]`。
  - `resolve_route` 调用 `resolve_analytics_route`。
- `backend/app.mbt`：
  - 新私有 `parse_composition_query(raw_path) -> Result[@shared.CompositionQuery, @shared.OpforgeError]`：用 `parse_query_map` + `optional_query_value` + 私有 `parse_query_int(params, key, default)`（`@string.parse_int` 失败 → `<key> must be an integer`）；组装默认/显式值后调用 `@shared.validate_composition_query`。
  - 新私有 `async fn handle_composition_mining(store, raw_path)`：parse → `@runtime.list_pipelines(store.data_dir())` → `@shared.mine_compositions` → `success_response(200, "OK", report)`；错误 → `error_response`。
  - `handle_api_route` 增加分支 `MineCompositions => handle_composition_mining(store, raw_path)`。

### T3 CLI（`cmd/main/cli.mbt`）

- `CompositionOptions { min_support : Int32?; max_pattern_length : Int32?; max_results : Int32? }`；`CliOperation` 增 `AnalyticsCompositions(CompositionOptions)`。
- `analytics_command() -> @argparse.Command`：`analytics` 子命令 `compositions`，options `min_support`(long `min-support`)、`max_pattern_length`(long `max-pattern-length`)、`max_results`(long `max-results`)；`cli_command()` 的 subcommands 追加。
- `parse_analytics_operation(subcommand, leaf)`：`compositions` → 三次 `parse_optional_int`（label 用连字符形式）；`parse_operation` 增加 `["analytics", subcommand]`。
- `build_analytics_http_request(operation)`：构造 query 数组（仅 Some 项，顺序固定 `min_support`、`max_pattern_length`、`max_results`）→ `query_path("/api/v1/analytics/compositions", query)`；`build_http_request` 增加分支。
- `format_composition_report_body(body)`：解码 `ApiResponse[@shared.CompositionReport]`；首行 `pipelines: N analyzed, total patterns: M, shown: K, truncated: <true|false>`；每条 `\n<i>. <ops join " -> "> [support=S occurrences=O pipelines=<ids join ",">]`；解码失败回退 body。`format_success_human` 增加 `AnalyticsCompositions(_) => ...`。
- `CliOperation` 枚举匹配处（`operation_file_path`、`format_success_human` 等）补分支（`_ => None` 已覆盖的无需改）。

### T4 测试（先 RED）

- `shared/composition_test.mbt`（blackbox，`@shared.`）：AC1–AC4 全部场景 + JSON 往返。
- `shared/composition_wbtest.mbt`（whitebox）：私有比较器 `lex_compare_strings` / `compare_operator_sequences` 边界、构造辅助、畸形图安全容忍补充用例。
- `backend/analytics_api_wbtest.mbt`（新，复用 `with_api_server` 与 `api_descriptor` 等测试助手）：AC5 端点、参数校验、405、只读目录快照断言、空目录。
- `backend/router_wbtest.mbt` 追加 4 条路由用例。
- `cmd/main/cli_wbtest.mbt` 追加解析/错误/请求构建/人类格式化/默认无 query 用例。

### T5 文档、版本、e2e

- 版本三处 → 0.3.4（`moon.mod`、`shared/version.mbt`、`shared/health_test.mbt`）。
- `docs/composition-mining.md`（新）；`docs/api.md` 新增「分析 API」小节；`docs/known-issues.md` 追加边界；`README.mbt.md` 链接；`roadmap-0.3.md` Sprint 19 链接 `sprints-0.3/sprint-0.3.4.md`；`CHANGELOG.md` `[0.3.4]`；`sprints-0.3/sprint-0.3.4.md`；`docs/quality/sprint-0.3.4.md`；`specs/019/verification.md`。
- `scripts/e2e.sh`：在 MCP 段之后、最终删除流水线之前插入「composition mining (0.3.4)」场景（构造 `$DATA/e2e-mine-a.json`、`e2e-mine-b.json`：`python.word_count → text.length`（受控修订：e2e 环境未注册 `echo`），保存 → `--min-support 2 --json` 断言 → 两次输出 `cmp` 一致 → `--min-support 999` 空推荐 → 人类输出断言 → `POST` 405）。

## 验证顺序

1. RED：写 shared 测试 → 编译失败记录 `.csiv/s19-red-out.txt` → 写 `shared/composition.mbt` → GREEN（`moon test --deny-warn --target native -p shared`）。
2. backend/router/CLI 逐层：测试先行 → 实现 → 单包测试绿。
3. `moon info && moon fmt` → `.mbti` diff 审查；`moon check --deny-warn --target all`。
4. 四目标 test（native `--enable-coverage`）+ coverage-gate + summary + complexity + cΔ 三口径。
5. 定向变异：`moon run tools/quality --target native -- mutation --list --max-mutants 500 shared/composition.mbt`，再抽样 `--max-mutants N --min-score 100`；存活逐条说明并补测试。
6. e2e 全场景（`sh scripts/e2e.sh`）。
7. 复盘/自迭代/state 定稿；commit + tag v0.3.4 + Git Data API 外发 + `moon publish`；tasks 回写补提交；可视化交付。

## 顺序与依赖

T1 → T2、T3（测试随各层先行）→ T4 → T5 → 门禁 → 发布。