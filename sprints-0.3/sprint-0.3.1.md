# Sprint 16（v0.3.1）：算子注册表跨进程一致性（RMW 变更入口，L1 收口）

- 规格包：`specs/016-sprint-0.3.1-operator-registry-rmw/`
- 档位：M（跨进程行为变更，可回滚；无持久化格式变更）
- 基线：v0.2.6（aa8d23f + 补 7b002ed）
- 路线图：`roadmap-0.3.md`（0.3.x 首期；L1 先于自动生成主线的依赖排序）
- 收口日期：2026-12-25（实现与首轮验证 2026-12-24）

## 交付

1. **RMW 变更入口**（`runtime/operator_rmw.mbt`，新文件；REFACTOR 阶段自 operator_store.mbt 抽出以便定向变异）：`mutate_operator_store[T]`——进程内锁 + 数据目录锁内重读磁盘 → 应用同步 mutation 闭包 → `save_operator_store_unlocked` 原子写。损坏盘直接报错（不备份不清空）；mutation 失败不写盘；可选 migrations 透传。`exists` 采用错误传播（stat 失败 → Err，不猜缺文件）。
2. **backend 五 handler 接入**：register/update/activate/deprecate/delete 全部经 RMW；`respond_operator_result` 仅日志+响应。HTTP 契约零回归。
3. **9 项双 store 并发回归**（`operator_rmw_wbtest.mbt`）：含旧式整体快照写丢失更新的证伪对照（证明测试族对缺陷敏感）；缺文件清空陈旧内存夹具为变异闭环新增。
4. **e2e 并发算子增删场景**：双 backend 并行注册 + 跨进程 HTTP DELETE draft，终态断言无丢失、不复活、无 `.corrupt`。
5. **收口**：版本三处 0.3.1 + cmd 前缀黄金串；persistence.md §2.3 L1 升为保证；roadmap-0.3；CHANGELOG [0.3.1]；质量报告；verification.md。

## 验证（详见 specs/016 verification.md）

- native **318/318**（+9）；wasm 98/98、wasm-gc 98/98、js 100/100；check --deny-warn 全 target 绿
- 业务覆盖 **82.47%**（4089/4958，+0.06pp）；全仓 5048/5917；复杂度 53 文件/699 函数 max=15 违规 0
- cΔ：self-test PASS；WORKTREE **86.96%**（40/46）PASS；真实区间 v0.2.4..v0.2.5 90.91% 无漂移
- e2e exit 0 含新并发算子场景；`.mbti` 仅新增 `mutate_operator_store` + 版本常量
- 定向变异：`runtime/operator_rmw.mbt` 首轮 **5/8=62% FAIL** → 硬化 exists + 新夹具 → 第二轮 **8/8=100%**

## 已知边界

- `save_operator_store` 整体快照仍为单写者批量接口（分叉覆盖边界，文档声明）；离线分叉合并（tombstone/版本向量）推迟。
- 跨进程读新鲜度：读路径走进程内快照，可见性以下一次 RMW 重读/重新加载为准。
- CSIV sync verify-failed 第四次复发（远端 1.4.18，活动根 1.4.14），doctor PASS 不阻断，台账 #40 open。
- 2026-12-24 晚间会话环境写入权限突变（次晨恢复，台账 #42 resolved），未影响任何已落盘产物。