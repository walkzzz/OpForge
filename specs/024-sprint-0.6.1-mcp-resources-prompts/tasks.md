# Sprint 24 Tasks（v0.6.1 MCP Resources & Prompts）

## Test List

- T-01 initialize capabilities：tools/resources/prompts 同时声明，协议版本协商保持。
- T-02 resources/list：持久化知识 + 随包 `knowledge/*.md`，排序/字段/MIME/title 正确；空目录与缺失目录可用；非法参数报错。
- T-03 resources/read：两类 URI 返回标准 `contents` 原文；缺参数/未知 URI/路径穿越/缺失资源错误码正确。
- T-04 prompts/list：固定两项 `opforge-skill`、`opforge-rules`；非法参数报错。
- T-05 prompts/get：返回 Skill/Rules 原文消息；参数为空对象可接受；未知/非空参数/缺失文件错误正确。
- T-06 agent root：`OPFORGE_AGENT_ROOT` 优先（trim），否则 cwd；不合法/缺失路径不影响既有工具。
- T-07 交付一致性：`skills/opforge/mcp.json`、Skill/Rules、`knowledge/*.md`、`docs/agent.md`、`docs/mcp.md`、`known-issues`、README/CHANGELOG 同步 0.6.1。
- T-08 版本与回归：四处版本为 0.6.1；既有 13 工具/知识闭环/e2e 零回归。
- T-09 质量门禁与发布：覆盖率/复杂度/cΔ/e2e/定向变异/CSIV 收口/提交/tag/GitHub/`moon publish`/回写。

## 任务

- [x] T01 写规格/计划/任务卡
- [x] T02 先写 MCP 白盒失败测试（T-01..T-06）
- [x] T03 实现协议能力、resources/prompts 模块与 dispatch
- [x] T04 更新 e2e MCP 场景
- [x] T05 更新交付包与文档（T-07），升版 0.6.1（T-08）
- [x] T06 全量门禁、覆盖率、复杂度、cΔ、e2e
- [x] T07 定向变异并恢复复绿
- [x] T08 CSIV 台账/复盘/度量/成熟度
- [x] T09 提交、tag、GitHub 外发、`moon publish`、发布后回写