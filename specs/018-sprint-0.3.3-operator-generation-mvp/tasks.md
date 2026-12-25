# Sprint 18 (v0.3.3) 任务

- [x] T1 `shared/opgen.mbt`：类型 + 4 模板目录 + `derive_param_specs` + `generate_operator` + Python 渲染
- [x] T2 `core/registry.mbt`：`register_operators` 两阶段原子批量注册
- [x] T3 `runtime/opgen_store.mbt`：`generated_scripts_dir` / `generated_script_path` / `save_generated_script`
- [x] T4 后端：`OperatorBatchRequest`、路由 `GenerateOperator` / `BatchRegisterOperator`、`handle_generate_operator` / `handle_register_operators_batch`
- [x] T5 CLI：`operator generate`、`operator register-batch`（解析/请求体/人类输出）
- [x] T6 测试：shared（blackbox + wbtest）、core、runtime、backend（API + router）、CLI wbtest
- [x] T7 文档与版本：0.3.3 三处、CHANGELOG、roadmap-0.3、`docs/operator-generation.md`、api.md、api-operators.md、persistence.md、README、sprint/quality/verification 文档、e2e 场景
- [x] V1 info/fmt/check + 四目标 test + coverage 对比 + complexity + cΔ 三口径
- [x] V2 定向变异（`shared/opgen.mbt`）+ e2e
- [ ] R1 commit + tag v0.3.3 + 外发 + moon publish
- [ ] R2 复盘 + 自迭代 + state 定稿 + 可视化交付