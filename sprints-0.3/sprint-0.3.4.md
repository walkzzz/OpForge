# Sprint 19（v0.3.4）：组合子挖掘首切片

- 规格包：`specs/019-sprint-0.3.4-composition-mining/`
- 档位：M（新功能跨包 shared/backend/cmd；只读分析、可回滚；无持久化格式变更；无库包公开 API 破坏）
- 基线：v0.3.3（`ad667fb` + 补 `a3deaa6`，tag `v0.3.3`，origin/main=`a3deaa6`）
- 路线图：`roadmap-0.3.md`（Sprint 19；里程碑 M14 组合子挖掘）
- 收口日期：2026-12-25

## 交付

1. **组合子挖掘纯函数层**（`shared/composition.mbt`，新，435 行）：
   - 常量：`COMPOSITION_MIN_SUPPORT_DEFAULT=1`、`COMPOSITION_MIN_SUPPORT_MAX=1000`、`COMPOSITION_MAX_PATTERN_LENGTH_DEFAULT=3`、`COMPOSITION_MAX_PATTERN_LENGTH_MIN=2`、`COMPOSITION_MAX_PATTERN_LENGTH_MAX=4`、`COMPOSITION_MAX_RESULTS_DEFAULT=20`、`COMPOSITION_MAX_RESULTS_MAX=200`；
   - 模型：`CompositionQuery{min_support, max_pattern_length, max_results}`（`new`/`default`）、`CompositionRecommendation{operators, support, occurrences, pipeline_ids}`、`CompositionReport{pipelines_analyzed, total_patterns, truncated, min_support, max_pattern_length, max_results, recommendations}`（`Eq`/`Debug`/`FromJson`/`ToJson`）；
   - `validate_composition_query`：范围校验，错误 `VALIDATION_ERROR`，消息 `min_support must be between 1 and 1000` / `max_pattern_length must be between 2 and 4` / `max_results must be between 1 and 200`；
   - `mine_compositions(pipelines, query)`：仅统计已保存流水线 DAG 中长度 `2..max_pattern_length` 的有向简单路径，组合为 `operator_ref.id` 序列（忽略版本/参数/数据名）；`support` = 不同流水线数，`occurrences` = 有向简单路径出现总次数，`pipeline_ids` 升序去重；流水线按 id 排序保证输入顺序无关；排序 `support desc → occurrences desc → 长度 desc → operators 字典序 asc`；`total_patterns` = min_support 过滤后总数（截断前），`truncated = total_patterns > recommendations.length()`；容忍环/自环/重复 edge/缺端点 edge。
2. **只读 HTTP 端点**（`backend`）：
   - `Route::MineCompositions` + `resolve_analytics_route` + `is_known_path`；
   - `GET /api/v1/analytics/compositions`：空白/缺省取默认，非整数或越界 `400 VALIDATION_ERROR`，成功 `200` 返回 `CompositionReport`；非 GET `405 METHOD_NOT_ALLOWED`；未知 `/api/v1/analytics/*` 404；仅调用 `list_pipelines` + 纯函数，不落盘。
3. **CLI**（`cmd/main`）：新顶层 `analytics`，子命令 `compositions`，选项 `--min-support` / `--max-pattern-length` / `--max-results` / `--json`；整数解析失败本地报错 `<label> must be an integer`（exit 2），范围交服务端校验；人类输出首行 `pipelines: N analyzed, total patterns: M, shown: K, truncated: <true|false>`，推荐行 `<i>. <ops join " -> "> [support=S occurrences=O pipelines=<ids join ",">]`，无法解析成功响应时回退原始 body。
4. **端到端**（`scripts/e2e.sh` 新场景「composition mining (0.3.4)」）：保存两条 `python.word_count → text.length` 专用流水线 → `analytics compositions --min-support 2 --json` 两次输出逐字节一致（`cmp`）→ 报告命中组合且 `pipeline_ids` 含两条 → `--min-support 999` 返回空推荐 → 人类输出断言 → `POST` 端点 405。
5. **收口**：版本三处 0.3.4；CHANGELOG [0.3.4]（Added / Changed / Compatibility / Known boundaries）；roadmap-0.3 Sprint 19 链接；`docs/composition-mining.md`（新）＋ api.md / known-issues.md / README；质量报告；verification.md。

## 验证（详见 specs/019 verification.md）

- `moon check --deny-warn --target all` exit 0；native **380/380**（+25：shared +20、backend +4、cmd/main +1）；wasm 138/138、wasm-gc 138/138、js 140/140
- 业务覆盖 **85.40%**（5175/6060，+1.55pp）；全仓 5891/6776；复杂度 57 文件/767 函数 max=15 违规 0
- cΔ：self-test PASS；WORKTREE **96.43%**（189/196，5 变更文件）PASS；真实区间 v0.2.4..v0.2.5 93.64%（103/110）无漂移 PASS
- e2e exit 0；`.mbti` 仅 additive（新常量/类型/函数/Route/CliOperation 枚举项 + 版本常量）
- 定向变异 `shared/composition.mbt`：94 候选，first-N=16 抽样，见 verification.md §定向变异

## 已知边界

- 只读分析：不生成/注册组合算子，不做运行历史/参数取值分析，不做跨版本语义等价判断，不缓存/物化视图。
- 路径枚举无额外爆炸保护：高分支流水线的简单路径数随分支指数增长，受 `max_pattern_length ≤ 4` 约束；真实流水线规模小。
- 数据源仅 `<data_dir>/pipelines/*.json` 已保存定义；损坏 JSON 由 `list_pipelines` 跳过并写 stderr（既有行为）。
- 组合键以 `operator_ref.id` 序列标识，忽略版本与参数；不同参数配置的同一算子序列视为同一组合。
- 畸形定义（环、自环、重复 edge、缺端点 edge）安全容忍并按 visited/去重口径统计；不校验输入定义合法性。
- MCP 不暴露分析端点（MCP 保持既有只读工具集）。