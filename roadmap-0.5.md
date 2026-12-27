# opforge 迭代路线图（0.5.x）

> 起始基线：`v0.4.0`（0.4.x 收官版：远程任务租约、超时回收与取消，已发布）
> 主题：**生成算子输出名可配置与直接串联**
> 前置文档：[roadmap-0.4.md](roadmap-0.4.md)（0.4.x）、[roadmap-0.3.md](roadmap-0.3.md)（0.3.x）、[roadmap.md](roadmap.md)（0.1.x，SDD 流程 / 版本规范 / 质量门禁全部沿用）
> Sprint 文档目录：`sprints-0.5/`；规格包目录：`specs/022+`

---

## 1. 0.5.x 定位

0.3.3 的算子自动生成 MVP 留下了明确缺口：生成脚本固定写 `output.txt`，而流水线 DSL 要求输出数据名全局唯一，因此两个生成算子无法直接串联（`docs/known-issues.md` #47）。0.5.x 从最小可配置输出名入手，让生成算子在不改变执行引擎与 DSL 规则的前提下自由串联，并保持旧请求、旧脚本与旧流水线零变化。

1. **可配置输出名**：`OpGenRequest` 可选 `output_name`；缺省 `output.txt`；显式值严格文件名校验并写入生成脚本与 `GeneratedOperator.output_name`。
2. **直接串联**：生成算子用不同输出名声明步骤 `outputs`，可上游 → 下游直接连接。
3. **兼容性**：`SCHEMA_VERSION` 保持 `1.0`；默认输出名脚本逐字节不变；旧请求无需修改。

### In scope（0.5.x）

- `output_name` 可选字段、默认值、白名单校验、脚本渲染与响应字段
- HTTP/CLI 透传与错误码（非法值 `400 VALIDATION_ERROR` 且不落盘）
- e2e 直接串联两个生成算子
- 文档、版本与质量门禁同步

### Out of scope（明确推迟）

- 流水线级输出重命名或执行器自动改名
- 可配置输入名、多输出生成算子、新模板
- 生成脚本落盘/注册原子性、孤儿脚本清理
- MCP 暴露生成端点、Web 控制台生成表单

---

## 2. Sprint 总览

| Sprint | 版本 | 主题 | 核心交付 | 退出标志 |
| --- | --- | --- | --- | --- |
| [Sprint 22](sprints-0.5/sprint-0.5.0.md) | `0.5.0` | 生成算子输出名可配置与直接串联 | `OpGenRequest.output_name`（默认 `output.txt`）、`GeneratedOperator.output_name`、脚本按配置名写入、HTTP 透传与校验、生成算子直接串联 e2e | 两个生成算子直接串联端到端成功；默认行为零回归；全门禁绿 |

每个 Sprint 沿用 SDD 流程（Specify → Clarify → Plan → Tasks → RGR → Verify → Release）与质量门禁（`docs/sdd.md`、roadmap.md §3.4/§3.5）。

---

## 3. 兼容性约束（0.5.x 全程）

- 默认 `output_name = "output.txt"`；缺省请求生成的脚本与 0.4.0 逐字节一致。
- `SCHEMA_VERSION` 保持 `1.0`；不改流水线 DSL、执行器、既有生成描述符结构。
- 新增字段为可选；公共接口变更以 `moon info` 的 `.mbti` diff 为准，仅 additive。
- 非法输出名必须在生成前拒绝且不产生任何文件。

---

## 4. 里程碑

- **M17 输出名可配置（0.5.0）**：生成算子可指定安全文件名并直接串联，旧默认行为保持不变，回环与全门禁通过。