# Sprint 22 任务清单

## Test List（先写测试意图，再实现）

| 编号 | 测试意图 | 层级 | 对应用例 |
|---|---|---|---|
| T-01 | 默认 `output_name="output.txt"`、默认脚本兼容、既有生成行为不回归 | shared | `generate_operator builds descriptor script and process command`（扩展断言）、`generate_operator default script name derivation and JSON roundtrip`（既有往返） |
| T-02 | 显式输出名渲染脚本、返回字段与确定性 | shared | `generate operator honors explicit output name deterministically` |
| T-03 | 非法输出名全矩阵拒绝且错误消息含 output_name | shared | `generate operator rejects invalid output names` |
| T-04 | `OpGenRequest` JSON 缺失/存在 output_name 解码与往返 | shared | `opgen_request_from_json accepts optional output_name`、`generate_operator default script name derivation and JSON roundtrip`（扩展） |
| T-05 | HTTP generate 显式/缺省 output_name 响应与落盘脚本 | backend | `operator generate API supports configurable output name`、`operator generate API previews persists script and auto-registers`（默认断言扩展） |
| T-06 | HTTP generate 非法 output_name 返回 400 VALIDATION_ERROR 且不落盘 | backend | `operator generate API rejects invalid output name without writing script` |
| T-07 | 两个生成算子以不同输出名直接串联运行 | e2e | `scripts/e2e.sh` 场景 `generated operator direct chaining (0.5.0)` |
| T-08 | 版本 0.5.0 版本一致与文档同步 | build/docs | `shared/health_test.mbt`、`cmd/main/main_wbtest.mbt` 更新并通过 |

## 任务

- [x] T01 创建 `specs/022-sprint-0.5.0-opgen-output-name/{spec,plan,tasks}.md`
- [x] T02 先写 shared/backend 失败测试与 e2e 断言（T-01..T-08）
- [x] T03 实现 `shared/opgen.mbt` 的 `output_name` 解析、校验、脚本渲染与返回字段（T-01..T-04）
- [x] T04 扩展 backend 测试并确认 HTTP 透传行为（T-05/T-06）
- [x] T05 扩展 `scripts/e2e.sh` 直接串联场景（T-07）
- [x] T06 更新 `docs/operator-generation.md`、`docs/known-issues.md`、`docs/api.md`、README、CHANGELOG、roadmap-0.5、设计概要、Sprint 与质量文档，版本升至 0.5.0（T-08）
- [x] T07 运行 `moon info && moon fmt`，核对 `.mbti` additive
- [x] T08 运行 native/wasm/wasm-gc/js 测试、覆盖率、复杂度、cΔ、定向变异、e2e
- [x] T09 更新 `verification.md`，CSIV 复盘/台账/state/dashboard，提交、tag、外发与 `moon publish`