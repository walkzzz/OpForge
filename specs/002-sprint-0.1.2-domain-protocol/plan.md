# 技术方案：共享领域模型与协议（v0.1.2）

- 规格：[spec.md](spec.md)
- 对应版本：`0.1.2`
- 状态：`Verified`
- 关联 Sprint：[sprint-0.1.2.md](../../sprints/sprint-0.1.2.md)

## 1. 技术上下文

- MoonBit 工具链：`moon 0.1.20261207`
- 包：`shared`（target 无关），依赖 `moonbitlang/core/json`
- 校验：`moon check --deny-warn --target all`
- 质量门禁：复杂度阈值 15、覆盖率观测、变异抽样 20（≥80）

## 2. Constitution Check

- [x] 有规格与任务追溯（FR/AC ↔ 模型/测试）
- [x] 共享契约全部位于 `shared`，各端共享
- [x] `shared` 保持 target 无关，不引入 IO 依赖
- [x] 测试与门禁命令可执行
- [x] 输入校验结构化，错误不泄露内部信息
- [x] 纯逻辑单元测试 + 黄金样例可验证
- [x] 无持久化/日志副作用
- [x] 文档 `docs/protocol.md` 与规格、质量报告任务齐备
- [x] 版本与发布动作符合 `0.1.x` 规则

## 3. 技术决策

### D-001 JSON 编码采用 MoonBit 派生规则并冻结为协议

- 选择：结构体字段名 `snake_case`；`None` 可选字段省略；枚举 flat（unit → 字符串，payload → 数组）；Int64 → 十进制字符串。
- 理由：与编译器派生一致，减少手写编解码分歧；差分测试与黄金样例固定形状。
- 影响：跨语言调用方需按文档处理枚举数组和 Int64 字符串。

### D-002 错误码使用手动 `ToJson`/`FromJson` 映射大写字符串

- 选择：`ErrorCode` 手动实现 `ToJson` 与 `FromJson`，`as_code`/`from_code` 为唯一映射表；保留 Sprint 1 `ApiErrorEnvelope` 兼容。
- 理由：与既有 REST 错误字符串风格一致，非法错误码可明确拒绝。
- 影响：新增错误码须同步 `as_code`、`from_code`、`docs/protocol.md` 与测试。

### D-003 `ApiResponse[T]` 使用泛型派生

- 选择：`#derive(Eq, Debug, ToJson, FromJson)`，构造器 `success`/`failure`。
- 理由：类型安全且零重复；`None` 字段省略得到简洁形状。
- 影响：泛型类型无法用 `extend` 暴露方法风格 `to_json`，调用使用 `ToJson::to_json(resp)` 或字段；文档记录。

### D-004 参数校验为纯函数、一次返回全部错误

- 选择：`validate_param_value` + `validate_params`，返回 `Array[ParamValidationError]`，错误分类用 `ParamErrorKind`。
- 理由：Sprint 4 流水线校验可直接复用；一次报告全部问题提升可用性。
- 影响：默认值缺失时自动校验默认值，保证 schema 自洽。

### D-005 黄金样例放 `shared/testdata/`，由 native 测试校验

- 选择：`backend/golden_wbtest.mbt` 读取文件并解码比对模型。
- 理由：`shared` 保持跨 target 无文件 IO 依赖；native 测试在根目录运行可访问样例。
- 影响：修改协议字段需同步更新黄金样例与说明。

## 4. 项目结构（新增/修改）

```text
shared/version.mbt        # 增加 SCHEMA_VERSION
shared/params.mbt         # ParamType/ParamValue/ParamSpec/校验
shared/operator.mbt       # OperatorDescriptor 等
shared/pipeline.mbt       # OperatorRef/DataRef/StepSpec/StepEdge/PipelineDefinition
shared/run.mbt            # RunStatus/StepRun/RunRecord/LogEvent 等
shared/error.mbt          # ErrorCode/OpforgeError/ApiResponse
shared/*_test.mbt         # 契约、校验、失败用例
shared/testdata/*.json    # 5 份黄金样例
backend/golden_wbtest.mbt # 黄金样例核对
docs/protocol.md          # 协议与错误码文档
```

## 5. 测试策略

| 层 | 内容 | 方式 |
| --- | --- | --- |
| shared | 所有模型 JSON 往返、`schema_version`、缺字段/非法枚举失败 | 黑盒单元测试 |
| shared | 参数校验矩阵（必填/类型/枚举/范围/未知/路径/默认值） | 黑盒单元测试 |
| shared | `ErrorCode` 全部映射与非法值、`OpforgeError`、`ApiResponse` 形状 | 黑盒单元测试 |
| backend | 读取 `shared/testdata/` 解码比对 | native 集成测试 |
| 全局 | check/test/complexity/coverage/mutation | 质量脚本与门禁 |

## 6. 风险与回退

| 风险 | 缓解 |
| --- | --- |
| MoonBit 派生 JSON 行为变化 | 黄金样例与固定 JSON 形状测试锁定；升级时先跑契约测试 |
| Int64/枚举表示与调用方预期不一致 | `docs/protocol.md` 明确编码约定并提供黄金样例 |
| 模型过早复杂化 | 只实现 0.1.x 必需字段，Sprint 3–5 按需扩展可选字段 |
| 破坏 Sprint 1 契约 | 保留 `HealthResponse`/`ApiErrorEnvelope`，回归测试保护 |

## 7. 实施阶段

1. 定义常量与参数模型 + 校验函数
2. 算子、流水线、运行模型
3. 统一错误码、`OpforgeError`、`ApiResponse`
4. 契约测试与黄金样例
5. 协议文档、质量门禁与 v0.1.2 发布

## 8. 快速开始

见 [quickstart.md](quickstart.md)。
