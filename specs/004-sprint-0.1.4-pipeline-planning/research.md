# 调研记录：Sprint 4 流水线校验与执行计划

## 1. 现有实现调研

- `shared/pipeline.mbt` 已定义 `OperatorRef`、`DataRef`、`StepSpec`、`StepEdge`、`PipelineDefinition` 及 `linear` 构造；缺少校验报告与执行计划类型，`StepSpec` 尚无能力要求字段。
- `shared/params.mbt` 的 `validate_params` 已覆盖必填/类型/枚举/范围/未知/路径并一次返回全部错误，可直接映射为校验问题。
- `core/registry.mbt` 提供 `OperatorStore` trait、`compare_versions`、`latest_active_descriptor` 与版本语义；可在同一包内复用。
- `backend/router.mbt` 与 `app.mbt` 已支持算子 API；`handle_request` 复杂度已达 14，新增路由需拆分分发函数避免超阈值。

## 2. 设计要点

- DAG：Kahn 算法 + 声明索引次级排序；端点缺失/自环/重复边/环/孤立节点分别报错或警告；孤立步骤可配置忽略且单步骤不判孤立。
- 数据绑定：以输出名建立产出表，输入匹配产出步骤时要求其为祖先，否则报错；无产出视为外部输入；重复输出名报错；媒体类型不一致给警告。
- 算子解析：指定版本使用 `store.get`；无版本取最高 active；状态 Draft 报错、Deprecated 给警告。
- 参数：复用 `validate_params` 并映射错误码；默认值填充进 `ExecutionPlan.step_params`。
- 能力：`StepSpec.required_capabilities` 可选字段，与算子 `Capabilities` 对照。

## 3. 复杂度控制

- 校验入口只负责编排；算子解析、参数检查、边图构建、拓扑排序、数据引用/绑定、能力检查分别放在独立 helper，单函数目标 ≤ 12。
- 后端路由将 pipeline 路径解析拆为独立函数，`handle_request` 拆为静态/API 分发。

## 4. 未决/后续

- 运行时实际执行与并发调度由 Sprint 5 实现；本 Sprint 的 `ExecutionPlan` 只包含声明式绑定。
- 跨步骤数据推断与复杂媒体类型兼容矩阵留待 0.2.x。
